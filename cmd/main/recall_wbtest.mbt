///|
/// The real binary run with `HOME` the fixture's and nothing else of the
/// caller's environment: no installed skills, no clone, no PATH.
async fn run_isolated(
  args : Array[String],
  home : String,
  cwd? : StringView,
) -> (Int32, String, String) {
  let ran = @process.run(
    binary(),
    args,
    inherit_env=false,
    extra_env={ "HOME": home, "PATH": "/nonexistent" },
    cwd?,
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  (ran.exit_code, ran.stdout_text(), ran.stderr_text())
}

///|
/// Writes `text` at `path`, its directory made first.
async fn put(path : String, text : String) -> Unit {
  let dir = match path.rev_find("/") {
    Some(i) => path[:i].to_owned()
    None => "."
  }
  @fs.mkdir(dir, recursive=true, allow_existing=true)
  @fs.write_text(path, text)
}

///|
/// Sets `path`'s modification time to `stamp`, `touch -t`'s form.
async fn age(path : String, stamp : String) -> Unit {
  let _ = @process.run("/usr/bin/touch", ["-t", stamp, path])
}

///|
/// A Codex rollout's first record for `cwd`.
fn codex_first(id : String, cwd : String, source~ : String = "user") -> String {
  "{\"type\":\"session_meta\",\"payload\":{\"id\":\"\{id}\",\"cwd\":\"\{cwd}\",\"source\":\"cli\",\"thread_source\":\"\{source}\",\"base_instructions\":\"auth in instructions is not conversation\"}}"
}

///|
/// A transcript record of `role` saying `text`.
fn said(role : String, text : String) -> String {
  "{\"type\":\"response_item\",\"payload\":{\"type\":\"message\",\"role\":\"\{role}\",\"content\":[{\"type\":\"input_text\",\"text\":\"\{text}\"}]}}"
}

///|
/// A fixture home: the workspace `/w/proj`'s own transcripts, and others a
/// search must never name: a sibling, a child, a malformed log, a subagent,
/// an old session, and Claude Code's sibling slug and subagent directory.
async fn recall_home(scratch : Scratch) -> String {
  let home = scratch.dir("pstack-recall-")
  let day = "\{home}/.codex/sessions/2026/05/24"
  put(
    "\{day}/rollout-ours.jsonl",
    [
      codex_first("ours", "/w/proj"),
      said("user", "fix the Auth flow"),
      "{broken",
      said("assistant", "auth fixed in login.ts"),
    ].join("\n") +
    "\n",
  )
  put(
    "\{day}/rollout-sibling.jsonl",
    [codex_first("sibling", "/w/proj-2"), said("user", "SIBLING-SECRET auth")].join(
      "\n",
    ),
  )
  put(
    "\{day}/rollout-child.jsonl",
    [codex_first("child", "/w/proj/sub"), said("user", "CHILD-SECRET auth")].join(
      "\n",
    ),
  )
  put(
    "\{day}/rollout-malformed.jsonl",
    ["MALFORMED-SECRET auth /w/proj", said("user", "auth")].join("\n"),
  )
  put(
    "\{day}/rollout-sub.jsonl",
    [
      codex_first("sub", "/w/proj", source="subagent"),
      said("user", "SUBAGENT-SECRET auth"),
    ].join("\n"),
  )
  put(
    "\{day}/rollout-old.jsonl",
    [codex_first("old", "/w/proj"), said("user", "OLD-SECRET auth")].join("\n"),
  )
  age("\{day}/rollout-old.jsonl", "202001010000")
  put(
    "\{day}/rollout-quiet.jsonl",
    [codex_first("quiet", "/w/proj"), said("user", "nothing on topic")].join(
      "\n",
    ),
  )
  let claude = "\{home}/.claude/projects"
  put(
    "\{claude}/-w-proj/c1.jsonl",
    "{\"type\":\"user\",\"message\":{\"role\":\"user\",\"content\":\"auth again\"}}\n",
  )
  put(
    "\{claude}/-w-proj/c1/subagents/agent-x.jsonl",
    "{\"type\":\"user\",\"message\":{\"role\":\"user\",\"content\":\"CLAUDE-SUBAGENT-SECRET auth\"}}\n",
  )
  put(
    "\{claude}/-w-proj-2/c2.jsonl",
    "{\"type\":\"user\",\"message\":{\"role\":\"user\",\"content\":\"CLAUDE-SIBLING-SECRET auth\"}}\n",
  )
  home
}

///|
async test "recall search reads only the workspace's own transcripts, newest first" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = recall_home(scratch)
  let (code, out, err) = run_isolated(
    ["recall", "search", "--workspace", "/w/proj", "--topic", "auth"],
    home,
  )
  assert_eq((code, err), (0, ""))
  for
    secret in [
      "SIBLING-SECRET", "CHILD-SECRET", "MALFORMED-SECRET", "SUBAGENT-SECRET", "OLD-SECRET",
      "CLAUDE-SUBAGENT-SECRET", "CLAUDE-SIBLING-SECRET", "proj-2", "auth in instructions",
    ] {
    assert_false(out.contains(secret), msg=secret)
  }
  let json = @json.parse(out)
  guard json is Object(answer) &&
    answer.get("sessions") is Some(Array(sessions)) else {
    fail(out)
  }
  let ids = sessions.map(s => {
    match s {
      Object(s) =>
        match s.get("id") {
          Some(String(id)) => id
          _ => ""
        }
      _ => ""
    }
  })
  ids.sort()
  assert_eq(ids, ["c1", "ours"])
  guard answer.get("skipped") is Some(skipped) else { fail(out) }
  assert_eq(skipped, {
    "other_workspace": 2,
    "outside_window": 1,
    "subagent": 1,
    "excluded": 0,
    "malformed": 1,
    "no_match": 1,
  })
  guard sessions
    .iter()
    .find_first(s => s is Object(s) && s.get("id") == Some(Json::string("ours")))
    is Some(Object(ours)) else {
    fail(out)
  }
  assert_eq(ours.get("matches"), Some(Json::number(2.0)))
  assert_eq(ours.get("malformed_records"), Some(Json::number(1.0)))
  guard ours.get("snippets") is Some(Array(snippets)) else { fail(out) }
  assert_eq(snippets[0], {
    "record": 2,
    "role": "user",
    "text": "fix the Auth flow",
  })
}

///|
async test "recall search leaves out the current session, and says truncated past --limit" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = recall_home(scratch)
  let (code, out, _) = run_isolated(
    [
      "recall", "search", "--workspace", "/w/proj", "--harness", "codex", "--exclude-session",
      "ours",
    ],
    home,
  )
  assert_eq(code, 0)
  let json = @json.parse(out)
  guard json is Object(a) && a.get("skipped") is Some(Object(skipped)) else {
    fail(out)
  }
  assert_eq(skipped.get("excluded"), Some(Json::number(1.0)))
  assert_eq(a.get("in_scope"), Some(Json::number(1.0)))
  let (_, out, _) = run_isolated(
    ["recall", "search", "--workspace", "/w/proj", "--limit", "1"],
    home,
  )
  guard @json.parse(out) is Object(a) else { fail(out) }
  assert_eq(
    (a.get("in_scope"), a.get("truncated")),
    (Some(Json::number(3.0)), Some(Json::boolean(true))),
  )
}

///|
async test "recall search with no transcripts answers none, each source absent" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = scratch.dir("pstack-empty-")
  let (code, out, err) = run_isolated(
    ["recall", "search", "--workspace", "/w/proj"],
    home,
  )
  assert_eq((code, err), (0, ""))
  guard @json.parse(out) is Object(a) &&
    a.get("sources") is Some(Array(sources)) else {
    fail(out)
  }
  assert_eq(a.get("sessions"), Some(Json::array([])))
  assert_true(
    sources
    .iter()
    .all(s => s is Object(s) && s.get("present") == Some(Json::boolean(false))),
  )
}

///|
async test "recall search refuses bad values, every one at once: bad_input, exit 3" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = scratch.dir("pstack-bad-")
  let (code, out, _) = run_isolated(
    [
      "recall", "search", "--workspace", "rel/dir", "--days", "0", "--harness", "vim",
      "--limit", "0",
    ],
    home,
  )
  assert_eq(code, 3)
  let answer : @core.Answer = @json.from_json(@json.parse(out))
  guard answer is Refused(faults~, ..) else { fail(out) }
  assert_eq(faults.length(), 4)
  assert_true(faults.iter().all(f => f.code == BadInput))
  let (code, _, _) = run_isolated(["recall", "search", "--days", "x"], home)
  assert_eq(code, 3)
  let (code, _, _) = run_isolated(["recall", "find"], home)
  assert_eq(code, 2)
}
