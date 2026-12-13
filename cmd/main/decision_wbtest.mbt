///|
/// The answer `out` holds, as JSON.
fn answer_of(out : String) -> Map[String, Json] raise {
  guard @json.parse(out) is Object(a) else { fail("not an object: \{out}") }
  a
}

///|
async test "decision log previews, writes once with --write, and its undo takes it back" {
  let dir = @fs.tmpdir(prefix="pstack-decision-")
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
  let dir = @fs.tmpdir(prefix="pstack-unlog-")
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
  let dir = @fs.tmpdir(prefix="pstack-dbad-")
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
