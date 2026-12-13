///|
/// Every test's name, as truefit reads them: scripts/test-names.sh, run from
/// the repository's root.
async fn test_names() -> Array[String] {
  let root = @process.run(
    "git",
    ["rev-parse", "--show-toplevel"],
    stdout=Collect,
    stderr=Collect,
  )
  let root = root.stdout_text().trim(chars="\n").to_owned()
  let listed = @process.run(
    "/bin/sh",
    ["\{root}/scripts/test-names.sh"],
    stdout=Collect,
    stderr=Collect,
  )
  listed
  .stdout_text()
  .split("\n")
  .map(l => l.to_owned())
  .filter(l => l != "")
  .collect()
}

///|
async test "help answers every skill as a topic, and each supporting document, offline" {
  let home = @fs.tmpdir(prefix="pstack-help-")
  let exe = binary()
  for skill in @catalog.skills() {
    let ran = @process.run(
      exe,
      ["help", skill.name()],
      inherit_env=false,
      extra_env={ "HOME": home, "PATH": "/nonexistent" },
      stdout=Collect,
      stderr=Collect,
      accepted_exit_code=_ => true,
    )
    assert_eq(ran.exit_code, 0, msg=skill.name())
    let out = ran.stdout_text()
    assert_true(
      out.has_prefix("# `pstack-cli help \{skill.name()}`"),
      msg=skill.name(),
    )
    assert_true(out.contains(skill.path()), msg=skill.name())
    assert_true(out.contains("## The skill"), msg=skill.name())
  }
  let (code, out, _) = run_isolated(
    ["help", "poteto-mode/playbooks/bug-fix.md"],
    home,
  )
  assert_eq(code, 0)
  assert_true(out.contains("Bug fix"), msg=out)
  let (code, out, _) = run_isolated(
    ["help", "show-me-your-work/scripts/log.sh"],
    home,
  )
  assert_eq(code, 0)
  assert_true(out.contains("clean()"), msg=out)
  let (code, _, _) = run_isolated(["help", "no-such-skill"], home)
  assert_eq(code, 2)
  let (code, out, _) = run_isolated(["help", "recall"], home)
  assert_eq(code, 0)
  assert_true(out.contains("## What pstack-cli runs"), msg=out)
  assert_true(out.contains("## What stays with the agent"), msg=out)
}

///|
async test "coverage reports every skill's steps, and the audit has no fault" {
  let tests = test_names()
  assert_true(tests.length() > 40)
  assert_eq(coverage_faults(manual(), tests), [])
  let (code, out, err) = run_isolated(
    ["coverage"],
    @fs.tmpdir(prefix="pstack-cov-"),
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("skills") is Some(Array(skills)) &&
    a.get("counts") is Some(Object(counts)) else {
    fail(out)
  }
  assert_eq(skills.length(), 63)
  assert_eq(counts.get("skills"), Some(Json::number(63.0)))
  assert_eq(a.get("faults"), Some(Json::array([])))
  guard counts.get("steps") is Some(Number(steps, ..)) &&
    counts.get("runs") is Some(Number(r, ..)) &&
    counts.get("judgment") is Some(Number(j, ..)) &&
    counts.get("planned") is Some(Number(p, ..)) else {
    fail(out)
  }
  assert_eq(steps, r + j + p)
  // every skill has steps, and none is stale
  for s in skills {
    guard s is Object(s) && s.get("steps") is Some(Array(st)) else { fail(out) }
    assert_true(st.length() > 0)
    assert_eq(s.get("stale"), Some(Json::boolean(false)))
  }
}

///|
async test "a fault introduced into the inventory is found" {
  let tests = test_names()
  let m = manual()
  let topic = fn(name : String) {
    (Some(m.topic_help(name)) catch { _ => None }) is Some(_)
  }
  let parses = fn(words : Array[String]) {
    m.parse(words.map(w => if w.contains("<") { "x" } else { w })) is Run(_, _)
  }
  let base = @coverage.audits
  let faults = fn(audits : Array[@coverage.Audit], tests : Array[String]) {
    @coverage.faults(
      FixedArray::from_array(audits),
      @catalog.skills(),
      tests,
      parses,
      topic,
    )
  }
  let all = base.iter().collect()
  assert_eq(faults(all, tests), [])
  let first = all[0]
  let one = fn(kind : @coverage.Kind) -> @coverage.Audit {
    { ..first, steps: [{ step: "an injected step", kind, }], }
  }
  let found = fn(
    audits : Array[@coverage.Audit],
    tests : Array[String],
    prefix : String,
  ) {
    faults(audits, tests).iter().any(f => f.has_prefix(prefix))
  }
  // missing
  assert_true(found(all[1:].to_owned(), tests, "missing:"))
  // duplicate audit
  assert_true(found(all + [first], tests, "duplicate:"))
  // stale
  assert_true(
    found([{ ..first, tree: "0000", }] + all[1:].to_owned(), tests, "stale:"),
  )
  // dangling command, help topic, path, test
  assert_true(
    found(
      [one(Runs("pstack-cli nosuch thing"))] + all[1:].to_owned(),
      tests,
      "dangling:",
    ),
  )
  assert_true(
    found(
      [one(Runs("pstack-cli help nosuchtopic"))] + all[1:].to_owned(),
      tests,
      "dangling:",
    ),
  )
  assert_true(
    found(
      all + [{ ..first, path: "skills/gone/SKILL.md", }],
      tests,
      "dangling:",
    ),
  )
  assert_true(
    found(all, tests.filter(t => t != "the manual is whole"), "dangling:"),
  )
  // untested: a command the binary takes, that no test holds
  assert_true(
    found(
      [one(Runs("pstack-cli doctor"))] + all[1:].to_owned(),
      tests,
      "untested:",
    ),
  )
  // empty: no step, or a blanket reason
  assert_true(
    found([{ ..first, steps: [], }] + all[1:].to_owned(), tests, "empty:"),
  )
  assert_true(
    found(
      [one(Judgment("needs judgment"))] + all[1:].to_owned(),
      tests,
      "empty:",
    ),
  )
}
