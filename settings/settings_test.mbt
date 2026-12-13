///|
/// Every slug the step 5 defaults name, at every rung, as a harness that
/// offers them all would detect them.
fn all_detected() -> Array[String] {
  let out = []
  for e in @settings.ladder {
    out.push("claude-opus-5-5-\{e}-fast")
    out.push("claude-fable-5-2-\{e}")
    out.push("gemini-4-neon-\{e}")
  }
  out
}

///|
fn value_of(plan : @settings.Plan, role : String) -> String {
  plan.rows.iter().find_first(r => r.role == role).unwrap().value
}

///|
test "a settings file reads its defaults line, budget, roles, and what is neither" {
  let s = @settings.parse(
    "---\ndescription: x\nalwaysApply: true\n---\n# defaults: 3\n# budget: medium (high)\nbug-fix: claude-opus-5-5-high-fast\nnot a role line\n",
  )
  assert_eq(s.defaults, Some(3))
  assert_eq(s.budget, Some("medium"))
  assert_eq(s.lines, [("bug-fix", "claude-opus-5-5-high-fast")])
  assert_eq(s.malformed, ["not a role line"])
}

///|
test "the budget lowers each default on the ladder, never below low" {
  assert_eq(@settings.lower(3, 1), 2)
  assert_eq(@settings.lower(1, 2), 0)
  assert_eq(@settings.Budget::Small.effort(), "medium")
  assert_eq(@settings.Slug::parse("claude-opus-5-5-xhigh-fast"), {
    family: "claude-opus-5-5",
    effort: Some("xhigh"),
    fast: true,
  })
  assert_eq(@settings.Slug::parse("gpt-5").effort, None)
}

///|
test "medium and small move Opus as setup-pstack's examples say, Gemini panel seats too" {
  let medium = @settings.plan(None, Some(Medium), all_detected(), [], false).unwrap()
  assert_eq(value_of(medium, "bug-fix"), "claude-opus-5-5-high-fast")
  assert_eq(value_of(medium, "swarm workers"), "claude-opus-5-5-medium-fast")
  assert_eq(
    value_of(medium, "arena runners"),
    "claude-fable-5-2-medium, claude-opus-5-5-medium-fast, gemini-4-neon-high",
  )
  let small = @settings.plan(None, Some(Small), all_detected(), [], false).unwrap()
  assert_eq(value_of(small, "bug-fix"), "claude-opus-5-5-medium-fast")
  assert_eq(value_of(small, "swarm workers"), "claude-opus-5-5-low-fast")
  assert_true(small.text.contains("# defaults: 3\n# budget: small (medium)\n"))
  assert_true(small.valid())
}

///|
test "large writes step 5's shape, with Cursor's frontmatter only in Cursor" {
  let large = @settings.plan(None, None, all_detected(), [], true).unwrap()
  assert_true(large.text.has_prefix("---\ndescription: pstack per-role"))
  assert_true(
    large.text.has_suffix(
      "# defaults: 3\n# budget: large (xhigh)\nfeature, refactoring: claude-opus-5-5-xhigh-fast\nbug-fix: claude-opus-5-5-xhigh-fast\nperf-issue: claude-opus-5-5-xhigh-fast\nhillclimb: claude-opus-5-5-xhigh-fast\njudgment and prose: claude-opus-5-5-xhigh-fast\narena runners: claude-fable-5-2-high, claude-opus-5-5-high-fast, gemini-4-neon-xhigh\narena cross-judge pool: claude-opus-5-5-high-fast, gemini-4-neon-xhigh\nswarm workers: claude-opus-5-5-high-fast\ninterrogate reviewers: claude-fable-5-2-high, claude-opus-5-5-high-fast, gemini-4-neon-xhigh\n",
    ),
  )
  let plain = @settings.plan(None, None, all_detected(), [], false).unwrap()
  assert_true(plain.text.has_prefix("# pstack model configuration."))
}

///|
test "an undetected target falls back within its family, else needs a choice" {
  let detected = ["claude-opus-5-5-medium-fast", "gemini-4-neon-xhigh"]
  let p = @settings.plan(None, Some(Large), detected, [], false).unwrap()
  assert_eq(value_of(p, "bug-fix"), "claude-opus-5-5-medium-fast")
  let runners = p.rows
    .iter()
    .find_first(r => r.role == "arena runners")
    .unwrap()
  assert_eq(runners.needs_choice, ["claude-fable-5-2-high"])
  assert_false(p.valid())
}

///|
test "step 2 drops retired roles and replaces old defaults, and keeps choices" {
  let old = @settings.parse(
    "# budget: unlimited\nhardest tasks: claude-opus-5-5-xhigh-fast\narena cross-judge pool: claude-fable-5-2-high, claude-opus-5-5-high-fast, gemini-3-pro\nbug-fix: grok-4\njudgment and prose: grok-4\narena runners: claude-opus-5-5-high-fast, grok-4\ninterrogate reviewers: auto, grok-4, gemini-4-neon-high\n",
  )
  let p = @settings.plan(
    Some(old),
    None,
    all_detected() + ["grok-4"],
    [],
    false,
  ).unwrap()
  assert_eq(p.dropped, ["hardest tasks: claude-opus-5-5-xhigh-fast"])
  assert_eq(p.budget, Large)
  assert_eq(
    value_of(p, "arena cross-judge pool"),
    "claude-opus-5-5-high-fast, gemini-4-neon-xhigh",
  )
  assert_eq(value_of(p, "bug-fix"), "claude-opus-5-5-xhigh-fast")
  assert_eq(value_of(p, "judgment and prose"), "grok-4")
  assert_eq(
    value_of(p, "arena runners"),
    "claude-fable-5-2-high, claude-opus-5-5-high-fast, gemini-4-neon-xhigh",
  )
  assert_eq(
    value_of(p, "interrogate reviewers"),
    "auto, claude-opus-5-5-high-fast, gemini-4-neon-xhigh",
  )
  assert_true(p.replaced.iter().any(r => r.role == "# budget"))
  // a current file keeps a grok slug: it is the user's choice
  let current = @settings.parse("# defaults: 3\nbug-fix: grok-4\n")
  let q = @settings.plan(Some(current), None, ["grok-4"], [], false).unwrap()
  assert_eq(value_of(q, "bug-fix"), "grok-4")
}

///|
test "--set refuses an unknown role, an undetected slug and one above xhigh" {
  let detected = all_detected() + ["claude-opus-5-5-max-fast"]
  guard @settings.plan(
      None,
      None,
      detected,
      [
        ("nope", "auto"),
        ("bug-fix", "gpt-9"),
        ("hillclimb", "claude-opus-5-5-max-fast"),
      ],
      false,
    )
    is Err(faults) else {
    fail("accepted")
  }
  assert_eq(faults.length(), 3)
  let ok = @settings.plan(
    None,
    None,
    detected,
    [("bug-fix", "inherit-parent")],
    false,
  ).unwrap()
  assert_eq(value_of(ok, "bug-fix"), "inherit-parent")
}
