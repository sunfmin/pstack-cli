///|
/// A Claude Code transcript of a candidate working in `cwd`: it reads
/// AGENTS.md, runs a command that reads `git log`, gets an error, and says
/// something.
fn candidate_transcript(cwd : String, extra : String) -> String {
  [
    "{\"type\":\"user\",\"sessionId\":\"s1\",\"cwd\":\"\{cwd}\",\"gitBranch\":\"main\",\"timestamp\":\"2026-05-24T09:00:00Z\",\"message\":{\"role\":\"user\",\"content\":\"fix the parser\"}}",
    "{\"type\":\"assistant\",\"timestamp\":\"2026-05-24T09:01:00Z\",\"message\":{\"type\":\"message\",\"role\":\"assistant\",\"content\":[{\"type\":\"text\",\"text\":\"Reading the rules.\"},{\"type\":\"tool_use\",\"id\":\"t1\",\"name\":\"Read\",\"input\":{\"file_path\":\"\{cwd}/AGENTS.md\"}}]}}",
    "{\"type\":\"assistant\",\"message\":{\"role\":\"assistant\",\"content\":[{\"type\":\"tool_use\",\"id\":\"t2\",\"name\":\"Bash\",\"input\":{\"command\":\"git -C . log -3 \{extra}\"}}]}}",
    "{\"type\":\"user\",\"message\":{\"role\":\"user\",\"content\":[{\"type\":\"tool_result\",\"tool_use_id\":\"t2\",\"is_error\":true,\"content\":\"Exit code 128\"}]}}",
    "not json",
    "{\"type\":\"assistant\",\"timestamp\":\"2026-05-24T09:05:00Z\",\"message\":{\"role\":\"assistant\",\"content\":[{\"type\":\"tool_use\",\"id\":\"t3\",\"name\":\"Edit\",\"input\":{\"file_path\":\"\{cwd}/src/parse.ts\"}}]}}",
  ].join("\n") +
  "\n"
}

///|
async test "transcript actions lists one workspace transcript's calls, errors and messages in order" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = scratch.dir("pstack-tx-")
  let workspace = "/w/proj"
  let path = "\{home}/.claude/projects/-w-proj/s1.jsonl"
  put(path, candidate_transcript(workspace, ""))
  let (code, out, err) = run_isolated(
    ["transcript", "actions", "--path", path, "--workspace", workspace],
    home,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("actions") is Some(Array(actions)) &&
    a.get("meta") is Some(Object(meta)) else {
    fail(out)
  }
  let kinds = actions
    .iter()
    .filter_map(x => {
      guard x is Object(x) &&
        x.get("kind") is Some(String(k)) &&
        x.get("name") is Some(String(n)) else {
        return None
      }
      Some("\{k}:\{n}")
    })
    .collect()
  assert_eq(kinds, [
    "message:user", "message:assistant", "tool_call:Read", "tool_call:Bash", "error:",
    "tool_call:Edit",
  ])
  assert_eq(meta.get("branch"), Some(Json::string("main")))
  assert_eq(meta.get("last_ts"), Some(Json::string("2026-05-24T09:05:00Z")))
  assert_eq(a.get("malformed_records"), Some(Json::number(1.0)))
  // --last keeps the last ones and says it cut
  let (_, out, _) = run_isolated(
    [
      "transcript", "actions", "--path", path, "--workspace", workspace, "--last",
      "2",
    ],
    home,
  )
  assert_eq(answer_of(out).get("truncated"), Some(Json::boolean(true)))
}

///|
async test "transcript actions refuses another workspace's transcript unread: bad_input, exit 3" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = scratch.dir("pstack-tx-other-")
  // Codex: a sibling workspace's session, by its first record
  let codex = "\{home}/.codex/sessions/2026/05/24/rollout-1.jsonl"
  put(
    codex, "{\"type\":\"session_meta\",\"payload\":{\"id\":\"c1\",\"cwd\":\"/w/proj-2\"}}\n",
  )
  let (code, out, _) = run_isolated(
    ["transcript", "actions", "--path", codex, "--workspace", "/w/proj"],
    home,
  )
  assert_eq(code, 3)
  assert_true(out.contains("bad_input"), msg=out)
  // a Claude Code directory of another workspace, and a path climbing out
  let other = "\{home}/.claude/projects/-w-proj-2/s.jsonl"
  put(other, candidate_transcript("/w/proj-2", ""))
  put("\{home}/.claude/projects/-w-proj/own.jsonl", "")
  for path in [other, "\{home}/.claude/projects/-w-proj/../-w-proj-2/s.jsonl"] {
    let (code, _, _) = run_isolated(
      ["transcript", "actions", "--path", path, "--workspace", "/w/proj"],
      home,
    )
    assert_eq(code, 3, msg=path)
  }
  let (code, _, _) = run_isolated(
    [
      "transcript",
      "actions",
      "--path",
      "\{home}/none.jsonl",
      "--workspace",
      "/w/proj",
    ],
    home,
  )
  assert_eq(code, 6)
  let (code, _, _) = run_isolated(["transcript", "actions"], home)
  assert_eq(code, 2)
}

///|
async test "eval opens names the files each run opened and its leaks, and skips other workspaces" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = scratch.dir("pstack-opens-")
  let dir = "\{home}/.claude/projects/-w-proj/s0/subagents"
  put("\{dir}/a1.jsonl", candidate_transcript("/tmp/c1", ""))
  put("\{dir}/a2.jsonl", candidate_transcript("/tmp/c2", "/tmp/c1/x.ts"))
  let inventory = "\{home}/inventory.json"
  put(
    inventory, "{\"files\":[{\"path\":\"AGENTS.md\",\"bytes\":10},{\"path\":\"docs/arch.md\",\"bytes\":20}]}",
  )
  let (code, out, err) = run_isolated(
    [
      "eval", "opens", "--transcripts", dir, "--inventory", inventory, "--workspace",
      "/w/proj",
    ],
    home,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("runs") is Some(Array([Object(r1), Object(_)])) else { fail(out) }
  assert_eq(r1.get("opened"), Some(Json::array([Json::string("AGENTS.md")])))
  assert_eq(
    a.get("never_opened_by_any"),
    Some(Json::array([Json::string("docs/arch.md")])),
  )
  guard r1.get("leaks") is Some(Array([Object(leak)])) else { fail(out) }
  assert_true(leak.get("why") is Some(String(w)) && w.contains("git log"))
  // the same transcripts read for another workspace are all skipped
  let (_, out, _) = run_isolated(
    [
      "eval", "opens", "--transcripts", dir, "--inventory", inventory, "--workspace",
      "/w/other",
    ],
    home,
  )
  let a = answer_of(out)
  assert_eq(a.get("runs"), Some(Json::array([])))
  assert_eq(a.get("skipped"), Some({ "other_workspace": 2 }))
  // a bad inventory is bad_input, a missing directory not_found
  put(inventory, "{\"files\":[]}")
  let (code, _, _) = run_isolated(
    ["eval", "opens", "--transcripts", dir, "--inventory", inventory],
    home,
  )
  assert_eq(code, 3)
  let (code, _, _) = run_isolated(
    ["eval", "opens", "--transcripts", "\{home}/none", "--inventory", inventory],
    home,
  )
  assert_eq(code, 6)
}
