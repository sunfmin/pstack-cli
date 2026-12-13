///|
/// Alternating runs A, B, … of `a` and `b`, each doing `work` with no error.
fn alternating(a : Array[Double], b : Array[Double]) -> @bench.Runs {
  let samples = []
  for i in 0..<a.length() {
    samples.push(
      ({ side: "A", value: a[i], errors: 0, work: Some(100.0), } : @bench.Sample),
    )
    if i < b.length() {
      samples.push({ side: "B", value: b[i], errors: 0, work: Some(100.0), })
    }
  }
  {
    metric: "p50",
    unit: "ms",
    better: "lower",
    samples: FixedArray::from_array(samples),
  }
}

///|
test "five alternating runs a side with ranges apart: B better, median and range" {
  let c = @bench.compare(
    alternating([41.0, 40.0, 42.0, 41.0, 43.0], [33.0, 32.0, 35.0, 33.0, 34.0]),
  )
  assert_eq(c.verdict, "b_better")
  assert_eq((c.a.median, c.a.min, c.a.max), (41.0, 40.0, 43.0))
  assert_eq((c.b.median, c.b.min, c.b.max), (33.0, 32.0, 35.0))
  assert_eq(c.difference, -8.0)
  assert_eq(c.gaps.length(), 0)
}

///|
test "overlapping ranges are no measurable difference" {
  let c = @bench.compare(
    alternating([40.0, 41.0, 42.0, 43.0, 44.0], [39.0, 40.5, 41.0, 41.5, 42.0]),
  )
  assert_eq(c.verdict, "no_measurable_difference")
}

///|
test "four runs, no alternation, an error, unequal or missing work: insufficient, each named" {
  let few = @bench.compare(
    alternating([1.0, 1.0, 1.0, 1.0], [2.0, 2.0, 2.0, 2.0]),
  )
  assert_eq(few.verdict, "insufficient")
  let samples : Array[@bench.Sample] = [
    { side: "A", value: 1.0, errors: 0, work: Some(1.0), },
    { side: "A", value: 1.0, errors: 2, work: Some(1.0), },
    { side: "B", value: 2.0, errors: 0, work: Some(2.0), },
    { side: "B", value: 2.0, errors: 0, work: None, },
  ]
  let c = @bench.compare({
    metric: "m",
    unit: "ms",
    better: "lower",
    samples: FixedArray::from_array(samples),
  })
  assert_eq(c.verdict, "insufficient")
  // too few runs, not alternated, errors, a run with no work
  assert_eq(c.gaps.length(), 4)
  // the errored run is kept in A's summary
  assert_eq((c.a.runs, c.a.errors), (2, 2))
}

///|
test "higher is better flips the verdict" {
  let runs = alternating([10.0, 11.0, 10.0, 11.0, 10.0], [
    20.0, 21.0, 20.0, 21.0, 20.0,
  ])
  assert_eq(@bench.compare({ ..runs, better: "higher", }).verdict, "b_better")
  assert_eq(@bench.compare(runs).verdict, "a_better")
}

///|
test "load_average reads /proc's and sysctl's shapes; busiest sorts by cpu" {
  assert_eq(
    @bench.load_average("0.52 0.48 0.40 1/123 4567\n"),
    Some((0.52, 0.48, 0.40)),
  )
  assert_eq(@bench.load_average("{ 2.5 1.0 0.5 }\n"), Some((2.5, 1.0, 0.5)))
  assert_eq(@bench.load_average("nope"), None)
  let top = @bench.busiest(" 1.0 a\n 50.5 /usr/bin/b c\nbad\n", 1)
  assert_eq(top, [{ cpu: 50.5, command: "/usr/bin/b c", }])
  assert_true(@bench.busy(5.0, 8))
  assert_false(@bench.busy(1.0, 8))
  assert_eq(@bench.ceiling(0.75), Some(4.0))
  assert_eq(@bench.ceiling(1.0), None)
}
