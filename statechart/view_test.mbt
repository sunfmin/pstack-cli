///|
/// A flat model state labelled `label`.
fn at(
  label : String,
  start~ : Bool = false,
  breaks~ : Array[String] = [],
) -> @statechart.ModelState {
  { start, shape: { "": [label] }, breaks, }
}

///|
test "a view that hides steps is checked: reach, outgoing, all or none, and marks" {
  let model : @statechart.Model = {
    regions: [""],
    states: [
      at("Idle", start=true),
      at("Busy"),
      at("Done", breaks=["NeverDone"]),
      at("Busy"),
    ],
    steps: [
      { from: 0, to: 1, action: "Go", label: Some("you start"), },
      { from: 3, to: 0, action: "Stop", label: Some("you stop"), },
      { from: 1, to: 0, action: "Reset", label: None, },
      { from: 1, to: 2, action: "Finish", label: None, },
      { from: 1, to: 1, action: "Tick", label: None, },
    ],
    paths: [{ rule: "NeverDone", states: [0, 1, 2], }],
  }
  let checked = @statechart.view_check(model, 21)
  let checks = checked.findings.map(f => f.check)
  assert_eq(checks, ["arrows", "marks", "all_or_none"])
  assert_true(checked.findings[1].finding.contains("`Done`"))
  assert_true(checked.findings[2].finding.contains("hides 1 of its 2 steps"))
  // a step inside one chart state is not hidden by the view
  assert_eq(checked.hidden.map(h => h.action), ["Reset", "Finish"])
}

///|
test "a chart's arrows are its lines between states, a start's not counted" {
  assert_eq(
    @statechart.chart_arrows(
      "stateDiagram-v2\n  [*] --> s0\n  s0 --> s1: go\n  s1 --> s0: back\n",
    ),
    2,
  )
}
