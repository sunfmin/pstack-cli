///|
/// The fewest runs a side needs: benchmark-checklist's question 5.
pub let min_runs : Int32 = 5

///|
/// Whether `n` runs a side are enough to compare: at least five.
pub fn enough_runs(
  n : Int32,
) -> Bool where {
  proof_ensure: result => result == (n >= 5),
} {
  n >= 5
}

///|
/// One timed run, in the order it ran: its side, its value, the errors it
/// counted, and the work it did (rows written, requests served), so a run
/// that did no work is seen.
#derive(Eq, Debug)
pub(all) struct Sample {
  side : String
  value : Double
  errors : Int32
  work : Double?
}

///|
/// What `bench compare` reads: the claim's metric, its unit, which way is
/// better, and the runs in the order they ran.
#derive(Eq, Debug)
pub(all) struct Runs {
  metric : String
  unit : String
  better : String
  samples : FixedArray[Sample]
}

///|
/// One side's summary: its runs, the errors among them, its median and
/// range.
#derive(Eq, Debug)
pub(all) struct Side {
  name : String
  runs : Int32
  errors : Int32
  median : Double
  min : Double
  max : Double
}

///|
/// What the runs say: a verdict, each side's summary, the difference of the
/// medians, and every reason the evidence falls short.
#derive(Eq, Debug)
pub(all) struct Compared {
  verdict : String
  a : Side
  b : Side
  difference : Double
  percent : Double
  gaps : FixedArray[String]
}

///|
/// Compares side `A` with side `B`: `insufficient` when a side has fewer
/// than five runs, the sides did not alternate, a run errored, the work
/// differs or is missing, or a value is not a number; else `no_measurable_difference`
/// when the ranges overlap; else `b_better` or `a_better` by `better`.
/// Every run is kept, an errored one too.
pub fn compare(runs : Runs) -> Compared {
  let gaps = []
  let a_values = []
  let b_values = []
  let mut a_errors = 0
  let mut b_errors = 0
  let works = []
  for s in runs.samples {
    if s.side == "A" {
      a_values.push(s.value)
      a_errors += s.errors
    } else if s.side == "B" {
      b_values.push(s.value)
      b_errors += s.errors
    } else {
      gaps.push("a run's side is `\{s.side}`, not `A` or `B`")
    }
    if s.value.is_nan() || s.value.is_inf() {
      gaps.push("a run's value is not a finite number")
    }
    match s.work {
      Some(w) => works.push(w)
      None => ()
    }
  }
  if !enough_runs(a_values.length()) || !enough_runs(b_values.length()) {
    gaps.push(
      "\{a_values.length()} runs of A and \{b_values.length()} of B: each side needs at least \{min_runs}",
    )
  }
  if !alternated(runs.samples) {
    gaps.push(
      "the sides did not alternate (A, B, A, B, …), so warmup, caches and drift may favour one",
    )
  }
  if a_errors + b_errors > 0 {
    gaps.push(
      "\{a_errors} errors in A's runs and \{b_errors} in B's: errors are often fast or slow, so the numbers measured something else",
    )
  }
  if works.length() < runs.samples.length() {
    gaps.push(
      "\{runs.samples.length() - works.length()} runs record no `work`: nothing shows the work happened in the timed region",
    )
  } else if works.length() > 0 && works.iter().any(w => w != works[0]) {
    gaps.push("the runs did different amounts of work")
  }
  if runs.better != "lower" && runs.better != "higher" {
    gaps.push("`better` is `\{runs.better}`, not `lower` or `higher`")
  }
  let a = side("A", a_values, a_errors)
  let b = side("B", b_values, b_errors)
  let difference = b.median - a.median
  let percent = if a.median != 0.0 {
    difference / a.median * 100.0
  } else {
    0.0
  }
  let verdict = if gaps.length() > 0 {
    "insufficient"
  } else if a.min <= b.max && b.min <= a.max {
    "no_measurable_difference"
  } else if (runs.better == "lower") == (b.median < a.median) {
    "b_better"
  } else {
    "a_better"
  }
  { verdict, a, b, difference, percent, gaps: FixedArray::from_array(gaps), }
}

///|
/// Whether the runs alternate sides: no side runs twice in a row.
fn alternated(samples : FixedArray[Sample]) -> Bool {
  for i in 1..<samples.length() {
    if samples[i].side == samples[i - 1].side {
      return false
    }
  }
  true
}

///|
/// A side's summary from its values.
fn side(name : String, values : Array[Double], errors : Int32) -> Side {
  let s = spread(values)
  { name, runs: s.n, errors, median: s.median, min: s.min, max: s.max, }
}

///|
/// How many values, their median, and their range; all 0 when there are
/// none.
#derive(Eq, Debug)
pub(all) struct Spread {
  n : Int32
  median : Double
  min : Double
  max : Double
}

///|
/// The spread of `values`: the median of an even count is the mean of the
/// middle two.
pub fn spread(values : Array[Double]) -> Spread {
  let sorted = values.copy()
  sorted.sort_by((x, y) => x.compare(y))
  let n = sorted.length()
  if n == 0 {
    return { n: 0, median: 0.0, min: 0.0, max: 0.0, }
  }
  let median = if n % 2 == 1 {
    sorted[n / 2]
  } else {
    (sorted[n / 2 - 1] + sorted[n / 2]) / 2.0
  }
  { n, median, min: sorted[0], max: sorted[n - 1], }
}

///|
/// Reads the runs file, refusing a field it does not know.
pub fn Runs::from_json(json : Json) -> Result[Runs, String] {
  guard json is Object(o) else {
    return Err("the runs file is one JSON object")
  }
  for key in o.keys() {
    guard ["metric", "unit", "better", "samples"].contains(key) else {
      return Err("no field `\{key}` in a runs file")
    }
  }
  guard o.get("metric") is Some(String(metric)) &&
    o.get("unit") is Some(String(unit)) &&
    o.get("samples") is Some(Array(items)) else {
    return Err(
      "a runs file is `{\"metric\", \"unit\", \"better\", \"samples\": [...]}`",
    )
  }
  let better = match o.get("better") {
    Some(String(b)) => b
    _ => "lower"
  }
  let samples = []
  for i, item in items {
    guard item is Object(s) &&
      s.get("side") is Some(String(side)) &&
      s.get("value") is Some(Number(value, ..)) else {
      return Err(
        "sample \{i} is `{\"side\": \"A\"|\"B\", \"value\": <number>, \"errors\": <n>, \"work\": <n>}`",
      )
    }
    for key in s.keys() {
      guard ["side", "value", "errors", "work"].contains(key) else {
        return Err("no field `\{key}` in sample \{i}")
      }
    }
    let errors = match s.get("errors") {
      Some(Number(e, ..)) => e.to_int()
      _ => 0
    }
    let work = match s.get("work") {
      Some(Number(w, ..)) => Some(w)
      _ => None
    }
    samples.push({ side, value, errors, work, })
  }
  Ok({ metric, unit, better, samples: FixedArray::from_array(samples), })
}

///|
/// The comparison as `bench compare` answers it.
pub fn Compared::to_json(self : Compared, runs : Runs) -> Json {
  let s = fn(x : Side) -> Json {
    {
      "runs": Json::number(x.runs.to_double()),
      "errors": Json::number(x.errors.to_double()),
      "median": Json::number(x.median),
      "min": Json::number(x.min),
      "max": Json::number(x.max),
    }
  }
  {
    "metric": Json::string(runs.metric),
    "unit": Json::string(runs.unit),
    "better": Json::string(runs.better),
    "verdict": Json::string(self.verdict),
    "a": s(self.a),
    "b": s(self.b),
    "difference": Json::number(self.difference),
    "percent": Json::number(self.percent),
    "gaps": Json::array(self.gaps.iter().map(Json::string).collect()),
    "limiter": Json::null(),
  }
}
