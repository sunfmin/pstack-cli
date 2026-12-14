///|
/// The answer `out` holds, as JSON.
fn answer_of(out : String) -> Map[String, Json] raise {
  guard @json.parse(out) is Object(a) else { fail("not an object: \{out}") }
  a
}

///|
async test "decision log previews, writes once with --write, and its undo takes it back" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-decision-")
  let log = "\{dir}/audit/run.tsv"
  let args = [
    "decision", "log", "--log", log, "--ts", "2026-05-24T09:02:00Z", "--phase", "frame",
    "--decision", "=HYPERLINK(\"x\")", "--why", "tab\there\nnewline", "--evidence",
    "commit 3a9f1c2", "--result=-1 failing",
  ]
  let (code, out, err) = run_isolated(args, dir)
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(
    a.get("row"),
    Some(
      Json::string(
        "2026-05-24T09:02:00Z\tframe\t'=HYPERLINK(\"x\")\ttab here newline\tcommit 3a9f1c2\t'-1 failing\n",
      ),
    ),
  )
  assert_eq(a.get("written"), Some(Json::boolean(false)))
  assert_false(@fs.exists(log))
  let (code, out, _) = run_isolated(args + ["--write"], dir)
  assert_eq(code, 0)
  let written = @fs.read_text(log)
  assert_true(
    written.has_prefix("ts\tphase\tdecision\twhy\tevidence\tresult\n"),
  )
  guard answer_of(out).get("undo") is Some(Array([String(undo)])) else {
    fail(out)
  }
  // the same append again changes nothing
  let (_, again, _) = run_isolated(args + ["--write"], dir)
  assert_eq(answer_of(again).get("changed"), Some(Json::boolean(false)))
  assert_eq(@fs.read_text(log), written)
  // check finds no fault in what it wrote
  let (_, checked, _) = run_isolated(["decision", "check", "--log", log], dir)
  assert_eq(answer_of(checked).get("findings"), Some(Json::array([])))
  // the undo line, run as written by a shell, removes the log it created
  let ran = @process.run(
    "/bin/sh",
    ["-c", undo.replace(old="pstack-cli", new=binary())],
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  assert_eq(ran.exit_code, 0)
  assert_false(@fs.exists(log))
}

///|
async test "decision unlog refuses a log grown past the append: conflict, exit 4" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-unlog-")
  let log = "\{dir}/d.tsv"
  let row = fn(ts : String) {
    [
      "decision", "log", "--log", log, "--ts", ts, "--phase", "p", "--decision",
      "d", "--write",
    ]
  }
  let (_, first, _) = run_isolated(row("2026-05-24T09:02:00Z"), dir)
  guard answer_of(first).get("undo") is Some(Array([String(undo)])) else {
    fail(first)
  }
  let _ = run_isolated(row("2026-05-24T09:03:00Z"), dir)
  let before = @fs.read_text(log)
  let parts = undo
    .split(" ")
    .map(p => p.to_owned().replace_all(old="'", new=""))
    .collect()
  let (code, out, _) = run_isolated(parts[1:].to_owned(), dir)
  assert_eq(code, 4)
  assert_true(out.contains("\"conflict\""), msg=out)
  assert_eq(@fs.read_text(log), before)
}

///|
async test "decision refuses a missing --log (usage) and a bad --ts (bad_input)" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-dbad-")
  let (code, _, _) = run_isolated(
    ["decision", "log", "--phase", "p", "--decision", "d"],
    dir,
  )
  assert_eq(code, 2)
  let (code, _, _) = run_isolated(
    [
      "decision", "log", "--log", "x.tsv", "--phase", "p", "--decision", "d", "--ts",
      "today",
    ],
    dir,
  )
  assert_eq(code, 3)
  let (code, out, _) = run_isolated(
    [
      "decision", "log", "--log", "/dev/null/nope/x.tsv", "--phase", "p", "--decision",
      "d", "--write",
    ],
    dir,
  )
  assert_eq(code, 5)
  assert_true(out.contains("write_failed"), msg=out)
}

///|
/// A log of two runs: one with no `start` row, then agent `b7`'s.
fn two_runs_log() -> String {
  [
    "ts\tphase\tdecision\twhy\tevidence\tresult", "2026-05-24T09:02:00Z\tframe\tcounted\tsize\tcommit HEADSHA\tok",
    "2026-05-24T09:40:00Z\tharness\tsnapshots\tcompare\tnotes.md:2, missing/dir\tok",
    "2026-05-24T10:00:00Z\tstart\tpicked up\tnew chat\tagent b7\topen", "2026-05-24T10:05:00Z\tbuild\tbuilt\tneeded\tPR #41; deadbeef1\tgreen",
    "2026-05-24T11:00:00Z\tstart\tother run\tnew chat\tagent c9\topen",
  ].join("\n") +
  "\n"
}

///|
async test "decision runs splits a log into runs, and answers this run's rows and the rows since" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-runs-")
  let log = "\{dir}/decisions.tsv"
  @fs.write_text(log, two_runs_log())
  let (code, out, err) = run_isolated(
    ["decision", "runs", "--log", log, "--run", "b7", "--last", "2"],
    dir,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("runs") is Some(Array(runs)) &&
    a.get("owned") is Some(Array([Object(owned)])) &&
    a.get("last_rows") is Some(Array(last)) &&
    a.get("since") is Some(Object(since)) else {
    fail(out)
  }
  assert_eq(runs.length(), 3)
  assert_eq(owned.get("first_line"), Some(Json::number(4.0)))
  assert_eq(owned.get("last_line"), Some(Json::number(5.0)))
  assert_eq(last.length(), 2)
  // the rows since b7's last row are c9's line 6
  assert_eq(since.get("first_line"), Some(Json::number(6.0)))
  assert_eq(since.get("last_ts"), Some(Json::string("2026-05-24T11:00:00Z")))
  guard a.get("start_decision") is Some(String(text)) else { fail(out) }
  assert_true(text.contains("rows 6-6"), msg=text)
  // a run that owns none picks up after every row
  let (_, out, _) = run_isolated(
    ["decision", "runs", "--log", log, "--run", "z1"],
    dir,
  )
  guard answer_of(out).get("since") is Some(Object(since)) else { fail(out) }
  assert_eq(since.get("first_line"), Some(Json::number(2.0)))
  // a negative --last is bad_input
  let (code, _, _) = run_isolated(
    ["decision", "runs", "--log", log, "--last=-1"],
    dir,
  )
  assert_eq(code, 3)
}

///|
async test "decision evidence resolves commits, paths and file:line, and names the rest" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-evidence-")
  let _ = sh(
    dir, "git init -q -b main . && printf 'a\\nb\\n' > notes.md && git add notes.md && git commit -qm a",
  )
  let head = sh(dir, "git rev-parse HEAD").trim(chars="\n").to_owned()
  let log = "\{dir}/decisions.tsv"
  @fs.write_text(log, two_runs_log().replace(old="HEADSHA", new=head))
  let bin = bin_with(scratch, ["git"])
  let (code, out, err) = run_with_path(
    ["decision", "evidence", "--log", log, "--repo", dir],
    dir,
    bin,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  let pointers = fn(key : String) -> Array[String] {
    guard a.get(key) is Some(Array(xs)) else { return [] }
    xs
    .iter()
    .filter_map(x => {
      guard x is Object(x) && x.get("pointer") is Some(String(p)) else {
        return None
      }
      Some(p)
    })
    .collect()
  }
  assert_eq(pointers("resolved"), ["commit \{head}", "notes.md:2"])
  assert_eq(pointers("unresolved"), ["missing/dir", "deadbeef1"])
  assert_eq(pointers("by_hand"), ["agent b7", "PR #41", "agent c9"])
  // only b7's stretch with --run
  let (_, out, _) = run_with_path(
    ["decision", "evidence", "--log", log, "--repo", dir, "--run", "b7"],
    dir,
    bin,
  )
  assert_eq(answer_of(out).get("rows"), Some(Json::number(2.0)))
  // without git, a commit to resolve is missing_tool
  let (code, out, _) = run_isolated(
    ["decision", "evidence", "--log", log, "--repo", dir],
    dir,
  )
  assert_eq(code, 7)
  assert_true(out.contains("missing_tool"), msg=out)
}
