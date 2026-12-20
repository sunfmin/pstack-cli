///|
test "slugs: Claude Code turns each non-alphanumeric into -, Pi and Cursor each /" {
  assert_eq(@recall.claude_slug("/Users/you/my.proj"), "-Users-you-my-proj")
  assert_eq(@recall.dash_slug("/Users/you/proj"), "Users-you-proj")
  assert_eq(
    @recall.Harness::Pi.root("/h", "/Users/you/proj"),
    "/h/.pi/agent/sessions/--Users-you-proj--",
  )
}

///|
test "codex: only a first record whose payload.cwd is exactly the workspace is ours" {
  let meta = fn(cwd : String) {
    @recall.codex_meta(
      "{\"type\":\"session_meta\",\"payload\":{\"id\":\"s1\",\"cwd\":\"\{cwd}\",\"thread_source\":\"user\"}}",
      "/w/proj",
    )
  }
  assert_eq(meta("/w/proj"), Ours(id="s1"))
  // a sibling, a child, a parent and a trailing slash are all elsewhere
  assert_eq(meta("/w/proj-2"), Elsewhere)
  assert_eq(meta("/w/proj/sub"), Elsewhere)
  assert_eq(meta("/w"), Elsewhere)
  assert_eq(meta("/w/proj/"), Elsewhere)
  assert_eq(@recall.codex_meta("not json", "/w/proj"), Malformed)
  assert_eq(@recall.codex_meta("\"text\"", "/w/proj"), Malformed)
  assert_eq(@recall.codex_meta("{\"payload\":{}}", "/w/proj"), Elsewhere)
  assert_eq(
    @recall.codex_meta(
      "{\"payload\":{\"id\":\"s2\",\"cwd\":\"/w/proj\",\"thread_source\":\"subagent\"}}",
      "/w/proj",
    ),
    Subagent(id="s2"),
  )
}

///|
test "a window holds 1 to 3650 days, its edge inside" {
  assert_eq(@recall.Window::new(0), None)
  assert_eq(@recall.Window::new(3651), None)
  guard @recall.Window::new(7) is Some(week) else { fail("no week") }
  let day = 86_400_000L
  assert_true(week.holds(100L * day - 7L * day, 100L * day))
  assert_false(week.holds(100L * day - 7L * day - 1L, 100L * day))
  assert_true(week.holds(101L * day, 100L * day))
}

///|
test "newest first by mtime, never by name; ties by path" {
  let c = fn(path : String, mtime_ms : Int64) -> @recall.Candidate {
    { harness: Codex, id: path, path, mtime_ms, }
  }
  let sorted = @recall.newest_first([c("a", 1L), c("z", 3L), c("m", 3L)])
  assert_eq(sorted.map(c => c.path), ["m", "z", "a"])
}

///|
test "scan: case-insensitive, bounded snippets, malformed lines counted" {
  let long = String::make(1000, 'x')
  let lines = [
    "{\"payload\":{\"role\":\"user\",\"content\":[{\"text\":\"fix the Auth flow\"}]}}",
    "not json",
    "",
    "{\"message\":{\"role\":\"assistant\",\"content\":\"\{long}auth\{long}\"}}",
    "{\"type\":\"session_meta\",\"base_instructions\":\"auth everywhere\"}",
  ]
  let scan = @recall.scan(lines, "AUTH")
  assert_eq((scan.records, scan.malformed, scan.matches), (4, 1, 2))
  assert_eq(scan.snippets[0], {
    record: 1,
    role: "user",
    text: "fix the Auth flow",
  })
  assert_eq(scan.snippets[1].record, 4)
  assert_eq(scan.snippets[1].role, "assistant")
  assert_true(scan.snippets[1].text.contains("auth"))
  assert_true(scan.snippets[1].text.length() <= @recall.snippet_width + 2)
  let many = Array::make(9, "{\"text\":\"auth\"}")
  assert_eq(@recall.scan(many, "auth").snippets.length(), @recall.max_snippets)
  assert_eq(@recall.scan(many, "").matches, 0)
}

///|
test "a query reads back as written, and refuses a field, harness or session it does not know" {
  let query : @recall.Query = {
    workspace: "/w/proj",
    harnesses: [Codex, ClaudeCode],
    days: 7,
    topic: "auth",
    exclude: ["s1"],
    limit: 20,
  }
  let written = ToJson::to_json(query)
  assert_eq((@json.from_json(written) : @recall.Query), query)
  guard written is Object(fields) else { fail(written.stringify()) }
  let refused = fn(key : String, value : Json) -> String {
    let changed = fields.copy()
    changed[key] = value
    try {
      let read : @recall.Query = @json.from_json(Json::object(changed))
      "read: \{ToJson::to_json(read).stringify()}"
    } catch {
      JsonDecodeError((_, why)) => why
    }
  }
  assert_eq(refused("since", "x"), "no field `since` in a recall query")
  assert_eq(refused("harnesses", ["vim"]), "no harness \"vim\"")
  assert_eq(refused("exclude", [1]), "an excluded session is a string")
  assert_true(refused("days", "7").has_prefix("a recall query is `{"))
}
