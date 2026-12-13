///|
test "owned_by holds recall's exact-workspace rule" {
  let ws = "/w/proj"
  assert_true(
    @transcripts.owned_by(
      "/h/.claude/projects/-w-proj/a/subagents/x.jsonl", "/h", ws, "",
    ),
  )
  assert_false(
    @transcripts.owned_by("/h/.claude/projects/-w-proj-2/x.jsonl", "/h", ws, ""),
  )
  assert_false(
    @transcripts.owned_by(
      "/h/.claude/projects/-w-proj/../x/y.jsonl", "/h", ws, "",
    ),
  )
  let codex = "/h/.codex/sessions/2026/05/24/r.jsonl"
  assert_true(@transcripts.under_codex(codex, "/h"))
  assert_true(
    @transcripts.owned_by(
      codex, "/h", ws, "{\"type\":\"session_meta\",\"payload\":{\"id\":\"c\",\"cwd\":\"/w/proj\"}}",
    ),
  )
  assert_false(
    @transcripts.owned_by(
      codex, "/h", ws, "{\"type\":\"session_meta\",\"payload\":{\"id\":\"c\",\"cwd\":\"/w\"}}",
    ),
  )
  assert_false(@transcripts.owned_by("/tmp/x.jsonl", "/h", ws, ""))
}

///|
test "extract reads Codex's and Pi's calls as well as Claude Code's" {
  let got = @transcripts.extract([
    "{\"type\":\"session_meta\",\"payload\":{\"id\":\"c1\",\"cwd\":\"/w\",\"timestamp\":\"2026-05-24T09:00:00Z\"}}",
    "{\"type\":\"response_item\",\"payload\":{\"type\":\"function_call\",\"name\":\"shell\",\"arguments\":\"{\\\"command\\\":[\\\"bash\\\",\\\"-lc\\\",\\\"cat AGENTS.md\\\"]}\"}}",
    "{\"type\":\"response_item\",\"payload\":{\"type\":\"message\",\"role\":\"user\",\"content\":[{\"type\":\"input_text\",\"text\":\"hi\"}]}}",
    "{\"type\":\"message\",\"message\":{\"role\":\"assistant\",\"content\":[{\"type\":\"toolCall\",\"name\":\"read\",\"arguments\":{\"path\":\"README.md\"}}]}}",
    "{\"type\":\"message\",\"message\":{\"role\":\"toolResult\",\"content\":[{\"type\":\"toolResult\",\"isError\":true,\"content\":[{\"type\":\"text\",\"text\":\"boom\"}]}]}}",
  ])
  assert_eq(got.meta.id, "c1")
  assert_eq(got.meta.cwd, "/w")
  assert_eq(got.actions.map(a => (a.kind, a.name, a.path, a.command)), [
    ("tool_call", "shell", None, Some("bash -lc cat AGENTS.md")),
    ("message", "user", None, None),
    ("tool_call", "read", Some("README.md"), None),
    ("error", "", None, None),
  ])
  assert_eq(@transcripts.clip("a\nb"), "a b")
}
