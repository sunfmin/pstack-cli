///|
/// One run's grade: its condition, its score, and its probes.
#derive(Eq, Debug)
pub(all) struct Graded {
  condition : String
  score : Double
  probes_passed : Int32
  probes : Int32
}

///|
/// A condition's line of the scorecard.
#derive(Eq, Debug, ToJson)
pub(all) struct Line {
  condition : String
  runs : Int32
  median : Double
  min : Double
  max : Double
  spread : Double
  probe_pass_rate : Double?
  bytes_before : Int64?
  bytes_after : Int64?
}

///|
/// One pre-registered rule: `candidate`'s text set is kept only when its
/// median beats `baseline`'s by at least `min_margin`, and, with
/// `no_probe_regression`, its probe pass rate is no lower.
#derive(Eq, Debug)
pub(all) struct Rule {
  candidate : String
  baseline : String
  min_margin : Double
  no_probe_regression : Bool
}

///|
/// A rule applied.
#derive(Eq, Debug, ToJson)
pub(all) struct Verdict {
  candidate : String
  baseline : String
  margin : Double
  probe_regression : Bool
  keep : Bool
  why : String
}

///|
/// The scores file: `{"runs": [{"condition", "score", "probes_passed",
/// "probes"}], "bytes": {"<condition>": {"before", "after"}}}`.
pub fn graded(
  json : Json,
) -> Result[(Array[Graded], Map[String, (Int64, Int64)]), String] {
  guard json is Object(o) && o.get("runs") is Some(Array(runs)) else {
    return Err(
      "scores are `{\"runs\": [{\"condition\", \"score\", \"probes_passed\", \"probes\"}], \"bytes\": {…}}`",
    )
  }
  let out = []
  for r in runs {
    guard r is Object(r) &&
      r.get("condition") is Some(String(condition)) &&
      r.get("score") is Some(Number(score, ..)) else {
      return Err("each run names its `condition` and its `score`, a number")
    }
    let int = fn(key : String) {
      match r.get(key) {
        Some(Number(n, ..)) => n.to_int()
        _ => 0
      }
    }
    let probes_passed = int("probes_passed")
    let probes = int("probes")
    if probes < 0 || probes_passed < 0 || probes_passed > probes {
      return Err("`\{condition}`: `probes_passed` is between 0 and `probes`")
    }
    out.push({ condition, score, probes_passed, probes, })
  }
  if out.is_empty() {
    return Err("there are no runs")
  }
  let bytes : Map[String, (Int64, Int64)] = Map([])
  if o.get("bytes") is Some(Object(b)) {
    for k, v in b {
      guard v is Object(v) &&
        v.get("before") is Some(Number(before, ..)) &&
        v.get("after") is Some(Number(after, ..)) else {
        return Err("`bytes.\{k}` is `{\"before\", \"after\"}`")
      }
      bytes[k] = (before.to_int64(), after.to_int64())
    }
  }
  Ok((out, bytes))
}

///|
/// The rule file: one rule, or `{"rules": [...]}`, each `{"candidate",
/// "baseline", "min_margin", "no_probe_regression"}`.
pub fn rules(json : Json) -> Result[Array[Rule], String] {
  let items = match json {
    Object(o) if o.get("rules") is Some(Array(items)) => items
    Object(_) => [json]
    _ => return Err("a rule is an object, or `{\"rules\": [...]}`")
  }
  let out = []
  for item in items {
    guard item is Object(r) &&
      r.get("candidate") is Some(String(candidate)) &&
      r.get("baseline") is Some(String(baseline)) &&
      r.get("min_margin") is Some(Number(min_margin, ..)) else {
      return Err(
        "a rule is `{\"candidate\", \"baseline\", \"min_margin\", \"no_probe_regression\"}`",
      )
    }
    out.push({
      candidate,
      baseline,
      min_margin,
      no_probe_regression: r.get("no_probe_regression") is Some(True),
    })
  }
  if out.is_empty() {
    return Err("there is no rule")
  }
  Ok(out)
}

///|
/// The scorecard: one line a condition, in the order first graded.
pub fn scorecard(
  runs : Array[Graded],
  bytes : Map[String, (Int64, Int64)],
) -> Array[Line] {
  let order = []
  for r in runs {
    if !order.contains(r.condition) {
      order.push(r.condition)
    }
  }
  order.map(c => {
    let mine = runs.filter(r => r.condition == c)
    let s = @bench.spread(mine.map(r => r.score))
    let probes = mine.fold(init=0, (n, r) => n + r.probes)
    let passed = mine.fold(init=0, (n, r) => n + r.probes_passed)
    {
      condition: c,
      runs: s.n,
      median: s.median,
      min: s.min,
      max: s.max,
      spread: s.max - s.min,
      probe_pass_rate: if probes > 0 {
        Some(passed.to_double() / probes.to_double())
      } else {
        None
      },
      bytes_before: bytes.get(c).map(b => b.0),
      bytes_after: bytes.get(c).map(b => b.1),
    }
  })
}

///|
/// Each rule applied to the scorecard; a rule naming a condition with no
/// runs fails, saying so.
pub fn apply(lines : Array[Line], rules : Array[Rule]) -> Array[Verdict] {
  rules.map(rule => {
    let find = fn(c : String) { lines.iter().find_first(l => l.condition == c) }
    match (find(rule.candidate), find(rule.baseline)) {
      (Some(a), Some(b)) => {
        let margin = a.median - b.median
        let regression = rule.no_probe_regression &&
          (match (a.probe_pass_rate, b.probe_pass_rate) {
            (Some(x), Some(y)) => x < y
            _ => false
          })
        let beats = margin >= rule.min_margin
        let keep = beats && !regression
        let why = if keep {
          "its median beats \{rule.baseline}'s by \{margin}, at least \{rule.min_margin}, with no probe regression"
        } else if !beats {
          "its median beats \{rule.baseline}'s by \{margin}, under \{rule.min_margin}: prune it"
        } else {
          "its probe pass rate is below \{rule.baseline}'s: prune it"
        }
        {
          candidate: rule.candidate,
          baseline: rule.baseline,
          margin,
          probe_regression: regression,
          keep,
          why,
        }
      }
      _ =>
        {
          candidate: rule.candidate,
          baseline: rule.baseline,
          margin: 0.0,
          probe_regression: false,
          keep: false,
          why: "the scores hold no run of `\{rule.candidate}` or `\{rule.baseline}`: the rule cannot pass",
        }
    }
  })
}
