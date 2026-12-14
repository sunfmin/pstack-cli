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
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = scratch.dir("pstack-help-")
  for skill in @catalog.skills() {
    let (code, out, _) = run_isolated(["help", skill.name()], home)
    assert_eq(code, 0, msg=skill.name())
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
  let scratch = Scratch::new()
  defer scratch.remove()
  let tests = test_names()
  assert_true(tests.length() > 40)
  assert_eq(coverage_faults(manual(), Some(tests)), [])
  let (code, out, err) = run_isolated(["coverage"], scratch.dir("pstack-cov-"))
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
  // the accepted suite is whole: no step left planned
  assert_eq(p, 0.0)
  assert_eq(@audit.planned(@audit.audits), [])
  assert_eq(a.get("planned_commands"), Some(Json::array([])))
  assert_eq(a.get("complete"), Some(Json::boolean(true)))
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
  let base = @audit.audits
  let faults = fn(audits : Array[@audit.Audit], tests : Array[String]) {
    @audit.faults(
      FixedArray::from_array(audits),
      @catalog.skills(),
      Some(tests),
      parses,
      topic,
    )
  }
  let all = base.iter().collect()
  assert_eq(faults(all, tests), [])
  let first = all[0]
  let one = fn(kind : @audit.Kind) -> @audit.Audit {
    { ..first, steps: [{ step: "an injected step", kind, }], }
  }
  let found = fn(
    audits : Array[@audit.Audit],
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

///|
test "a step left planned is caught though the counts add up and the audit has no fault" {
  let all = @audit.audits.iter().collect()
  assert_eq(@audit.planned(FixedArray::from_array(all)), [])
  let first = all[0]
  let steps = first.steps.iter().collect()
  // an injected regression: a fixed step turned back to planned, its reason
  // long enough, its command one the binary takes
  let injected = {
    ..first,
    steps: FixedArray::from_array(
      steps +
      [
        {
          step: "an injected planned step",
          kind: Planned(
            "pstack-cli bench compare --runs <runs.json>", "A computation no command does yet, injected to show the check finds it.",
          ),
        },
      ],
    ),
  }
  let audits = FixedArray::from_array([injected] + all[1:].to_owned())
  let m = manual()
  let faults = @audit.faults(
    audits,
    @catalog.skills(),
    None,
    words => {
      m.parse(words.map(w => if w.contains("<") { "x" } else { w }))
      is Run(_, _)
    },
    _ => true,
  )
  assert_eq(faults, [])
  assert_eq(@audit.planned(audits), ["\{first.path}: an injected planned step"])
}
