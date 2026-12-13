///|
test "git_history names the git subcommand that reads history, past -C and -c" {
  assert_eq(@evals.git_history("git -C /r -c a=b log -3"), Some("git log"))
  assert_eq(
    @evals.git_history("cd x && /usr/bin/git show HEAD~1"),
    Some("git show"),
  )
  assert_eq(@evals.git_history("git status && git diff"), None)
  assert_eq(@evals.git_history("echo git log"), Some("git log"))
}

///|
test "inventory takes a files object or a list of paths, and refuses an empty one" {
  assert_eq(
    @evals.inventory(@json.parse("{\"files\":[{\"path\":\"A.md\"},\"b.md\"]}")),
    Ok(["A.md", "b.md"]),
  )
  assert_true(@evals.inventory(@json.parse("[]")) is Err(_))
  assert_true(@evals.inventory(@json.parse("{\"x\":1}")) is Err(_))
}

///|
test "banned_in counts a word only where a word starts" {
  assert_eq(@evals.banned_in("tests/myTest_eval.ts"), ["test", "eval"])
  assert_eq(@evals.banned_in("latest contest evaluate"), ["eval"])
  assert_eq(@evals.banned_in("parser"), [])
}

///|
test "blind drops notes, hides commit ids and names, and keeps the rest" {
  let b = @evals.blind(
    "Co-Authored-By: x\nindex 3a9f1c2..b4e5d6f 100644\nby opus at decade 1234567\n",
    ["opus"],
    "run-2",
  )
  assert_eq(b.text, "index <sha>..<sha> 100644\nby run-2 at decade 1234567\n")
  assert_eq((b.shas, b.names, b.notes), (2, 1, 1))
  assert_eq(@evals.labels(["a", "b"], "s"), @evals.labels(["b", "a"], "s"))
}

///|
test "scorecard and apply: a margin under the rule prunes, a probe regression too" {
  let g = fn(c : String, s : Double, p : Int32) -> @evals.Graded {
    { condition: c, score: s, probes_passed: p, probes: 4, }
  }
  let lines = @evals.scorecard(
    [g("A", 9.0, 3), g("A", 9.0, 3), g("B", 6.0, 4)],
    Map([]),
  )
  assert_eq(lines[0].probe_pass_rate, Some(0.75))
  let v = @evals.apply(lines, [
    {
      candidate: "A",
      baseline: "B",
      min_margin: 2.0,
      no_probe_regression: true,
    },
    {
      candidate: "A",
      baseline: "B",
      min_margin: 2.0,
      no_probe_regression: false,
    },
    {
      candidate: "A",
      baseline: "Z",
      min_margin: 0.0,
      no_probe_regression: false,
    },
  ])
  assert_eq(v.map(v => v.keep), [false, true, false])
  assert_true(v[0].probe_regression)
}
