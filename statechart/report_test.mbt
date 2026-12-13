///|
/// The text upstream's corpus records at `path` under the engine's tests.
fn recorded(path : String) -> String {
  match @catalog.file(@statechart.engine_dir + "test/" + path) {
    Some(f) => f.text().unwrap_or("")
    None => ""
  }
}

///|
test "a TLA+ report is read: each bug's path and end, the rules that hold and those not checked" {
  let r = @statechart.tla_report(recorded("corpus/CounterRules/report.md"))
  assert_eq(r.title, "CounterRules")
  assert_eq(r.states, 2)
  assert_eq(r.bugs.map(b => b.rule), ["NotThree", "AtMostTwo", "NotTwo"])
  assert_eq(r.bugs[2].path.length(), 3)
  assert_eq(r.bugs[2].path[2], { n: 2, step: "Step", state: "2", })
  assert_eq(r.bugs[0].ends_in, "3")
  assert_eq(r.holds, ["NoDeadlock"])
  let guard_ = @statechart.tla_report(recorded("corpus/TypeGuard/report.md"))
  assert_eq(guard_.not_checked, ["NeedsTypeOK", "NoDeadlock"])
  assert_true(guard_.not_checked_why.has_prefix("TLC stopped with exit 76"))
  let loop_ = @statechart.tla_report(recorded("corpus/CounterLoop/report.md"))
  assert_eq(loop_.bugs[0].counterexample, "tlc-ReachesThree.out")
  assert_eq(
    loop_.bugs[0].forever,
    "The run loops through \"1\" and \"2\" forever.",
  )
  assert_false(loop_.over_budget)
}

///|
test "a chart's marks are read by state label, the legend by mark" {
  let (marks, legend) = @statechart.chart_marks(
    recorded("corpus/MediaPlayer/chart.mmd"),
  )
  assert_eq(marks[0], { state: "Stopped", marks: ["mayBreak", "bugPath"], })
  assert_true(
    marks.contains({ state: "Loud", marks: ["mayBreak", "bugPath"], }),
  )
  assert_eq(legend, [
    ("mayBreak", "Breaks LoudWhenStopped in some cases"),
    ("bugPath", "Path to the LoudWhenStopped bug"),
  ])
}

///|
test "a Lean report is read: target, verdict line, unproven paths" {
  let r = @statechart.lean_report(recorded("lean-corpus/WithSorry/report.md"))
  assert_eq(r.target, "WithSorry.main")
  assert_eq(r.verdict, "Audit findings: 2 unproven paths.")
  assert_eq(r.unproven, [
    "unproven gap (sorry) in WithSorry.main (12:4): WithSorry.main", "unproven gap (sorry) in WithSorry.bad_helper (5:2): WithSorry.main -> WithSorry.bad_helper",
  ])
  assert_eq(r.hidden_lemmas, 0)
  let clean = @statechart.lean_report(recorded("lean-corpus/Clean/report.md"))
  assert_true(clean.verdict.has_prefix("Clean."))
  assert_eq(clean.unproven, [])
}

///|
test "a hand-off shows chart.mmd for TLA+, lemmas.mmd before proof.mmd for Lean" {
  assert_eq(@statechart.charts(Tla, ["report.md", "chart.mmd"]), ["chart.mmd"])
  assert_eq(@statechart.charts(Lean, ["proof.mmd", "lemmas.mmd"]), [
    "lemmas.mmd", "proof.mmd",
  ])
  assert_eq(@statechart.charts(Tla, ["report.md"]), [])
  assert_eq(@statechart.mermaid_block("a\nb\n"), "```mermaid\na\nb\n```")
}
