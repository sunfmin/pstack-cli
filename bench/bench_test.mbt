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

///|
/// Whether `x` is within a relative 1e-9 of `want`.
fn near(x : Double, want : Double) -> Bool {
  (x - want).abs() <= 1.0e-9 * want.abs().max(1.0e-300)
}

///|
test "rank_sum gives scipy's U and two-sided p: exact without ties, normal with them" {
  // each expected value is scipy 1.14.1's mannwhitneyu(a, b, two-sided):
  // method="exact" without ties, "asymptotic" (tie and continuity corrected)
  // with them or past the exact limit
  let doc = @bench.rank_sum([19.0, 22.0, 16.0, 29.0, 24.0], [
    20.0, 11.0, 17.0, 12.0,
  ]).unwrap()
  assert_eq((doc.n_a, doc.n_b, doc.u_a, doc.u_b), (5, 4, 17.0, 3.0))
  assert_eq((doc.exact, doc.ties), (true, 0))
  assert_true(near(doc.p, 0.1111111111111111), msg=doc.p.to_string())
  let apart = @bench.rank_sum([41.0, 40.0, 42.0, 41.5, 43.0], [
    33.0, 32.0, 35.0, 33.5, 34.0,
  ]).unwrap()
  assert_eq(apart.u_a, 25.0)
  assert_true(near(apart.p, 0.007936507936507936), msg=apart.p.to_string())
  let overlap = @bench.rank_sum([40.0, 41.0, 42.0, 43.0, 44.0], [
    39.0, 40.5, 41.5, 42.5, 45.0,
  ]).unwrap()
  assert_eq(overlap.u_a, 14.0)
  assert_true(near(overlap.p, 0.8412698412698413), msg=overlap.p.to_string())
  let tied = @bench.rank_sum([1.0, 2.0, 2.0, 3.0, 4.0, 5.0], [
    2.0, 3.0, 3.0, 6.0, 7.0, 8.0,
  ]).unwrap()
  assert_eq((tied.u_a, tied.exact, tied.ties), (9.0, false, 6))
  assert_true(near(tied.p, 0.16742215774595026), msg=tied.p.to_string())
  let big_a = Array::makei(25, i => (i + 1).to_double())
  let big_b = Array::makei(25, i => (i + 10).to_double() + 0.5)
  let big = @bench.rank_sum(big_a, big_b).unwrap()
  assert_eq((big.u_a, big.exact), (120.0, false))
  assert_true(near(big.p, 0.0001950465725243994), msg=big.p.to_string())
}

///|
test "rank_sum: all values equal is p 1, a side with no finite value is none" {
  let same = @bench.rank_sum([5.0, 5.0, 5.0, 5.0, 5.0], [
    5.0, 5.0, 5.0, 5.0, 5.0,
  ]).unwrap()
  assert_eq((same.u_a, same.u_b, same.p, same.exact), (12.5, 12.5, 1.0, false))
  assert_eq(@bench.rank_sum([], [1.0]), None)
  assert_eq(@bench.rank_sum([@double.not_a_number], [1.0]), None)
  // a value that is not finite is left out, not ranked
  let left = @bench.rank_sum([1.0, @double.infinity, 2.0], [3.0]).unwrap()
  assert_eq((left.n_a, left.u_a), (2, 0.0))
  // swapping the sides swaps U and keeps p
  let ab = @bench.rank_sum([1.0, 2.0, 2.0, 9.0], [3.0, 4.0, 5.0]).unwrap()
  let ba = @bench.rank_sum([3.0, 4.0, 5.0], [1.0, 2.0, 2.0, 9.0]).unwrap()
  assert_eq((ab.u_a, ab.u_b), (ba.u_b, ba.u_a))
  assert_eq(ab.p, ba.p)
}

///|
test "a runs file reads back its samples, errors and work left out; one it does not know is refused by name" {
  let read = text => @bench.Runs::from_json(@json.parse(text))
  assert_eq(
    read(
      "{\"metric\":\"p50\",\"unit\":\"ms\",\"better\":\"higher\",\"samples\":[{\"side\":\"A\",\"value\":1.5,\"errors\":2,\"work\":10},{\"side\":\"B\",\"value\":3}]}",
    ),
    Ok({
      metric: "p50",
      unit: "ms",
      better: "higher",
      samples: [
        { side: "A", value: 1.5, errors: 2, work: Some(10.0), },
        { side: "B", value: 3.0, errors: 0, work: None, },
      ],
    }),
  )
  // lower is better unless the file says otherwise
  guard read("{\"metric\":\"m\",\"unit\":\"u\",\"samples\":[]}") is Ok(plain) else {
    fail("not read")
  }
  assert_eq(plain.better, "lower")
  for
    c in [
      ("[]", "one JSON object"),
      (
        "{\"metric\":\"m\",\"unit\":\"u\",\"samples\":[],\"extra\":1}", "`extra`",
      ),
      ("{\"metric\":\"m\",\"samples\":[]}", "a runs file is"),
      (
        "{\"metric\":\"m\",\"unit\":\"u\",\"samples\":[{\"side\":\"A\"}]}", "sample 0 is",
      ),
      (
        "{\"metric\":\"m\",\"unit\":\"u\",\"samples\":[{\"side\":\"A\",\"value\":1,\"note\":1}]}",
        "`note` in sample 0",
      ),
    ] {
    guard read(c.0) is Err(why) else { fail(c.0) }
    assert_true(why.contains(c.1), msg=why)
  }
}

///|
test "a comparison is answered with both sides, the difference and no limiter named" {
  let runs = alternating([41.0, 40.0, 42.0, 41.0, 43.0], [
    33.0, 32.0, 35.0, 33.0, 34.0,
  ])
  guard @bench.compare(runs).to_json(runs) is Object(a) else {
    fail("no object")
  }
  let percent = a.get("percent")
  a.remove("percent")
  assert_eq(Json::object(a), {
    "metric": "p50",
    "unit": "ms",
    "better": "lower",
    "verdict": "b_better",
    "a": { "runs": 5, "errors": 0, "median": 41, "min": 40, "max": 43 },
    "b": { "runs": 5, "errors": 0, "median": 33, "min": 32, "max": 35 },
    "difference": -8,
    "gaps": [],
    "limiter": null,
  })
  guard percent is Some(Number(p, ..)) else { fail("no percent") }
  assert_true((p + 800.0 / 41.0).abs() < 1.0e-9)
}
