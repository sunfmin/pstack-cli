///|
async test "bench compare answers a verdict from a runs file, and insufficient with its gaps" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-bench-")
  let sample = fn(side : String, value : Double) {
    "{\"side\":\"\{side}\",\"value\":\{value},\"errors\":0,\"work\":100}"
  }
  let samples = []
  for i, a in [41.0, 40.0, 42.0, 41.0, 43.0] {
    samples.push(sample("A", a))
    samples.push(sample("B", [33.0, 32.0, 35.0, 33.0, 34.0][i]))
  }
  let good = "\{dir}/good.json"
  @fs.write_text(
    good,
    "{\"metric\":\"p50\",\"unit\":\"ms\",\"samples\":[\{samples.join(",")}]}",
  )
  let (code, out, err) = run_isolated(["bench", "compare", "--runs", good], dir)
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("verdict"), Some(Json::string("b_better")))
  assert_eq(a.get("limiter"), Some(Json::null()))
  let few = "\{dir}/few.json"
  @fs.write_text(
    few,
    "{\"metric\":\"p50\",\"unit\":\"ms\",\"samples\":[\{samples[:4].join(",")}]}",
  )
  let (code, out, _) = run_isolated(["bench", "compare", "--runs", few], dir)
  assert_eq(code, 0)
  assert_eq(answer_of(out).get("verdict"), Some(Json::string("insufficient")))
}

///|
async test "bench compare refuses a missing file (not_found, 6) and a bad one (bad_input, 3)" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-bench-bad-")
  let (code, _, _) = run_isolated(
    ["bench", "compare", "--runs", "\{dir}/none.json"],
    dir,
  )
  assert_eq(code, 6)
  @fs.write_text(
    "\{dir}/bad.json",
    "{\"metric\":\"m\",\"unit\":\"ms\",\"samples\":[],\"extra\":1}",
  )
  let (code, out, _) = run_isolated(
    ["bench", "compare", "--runs", "\{dir}/bad.json"],
    dir,
  )
  assert_eq(code, 3)
  assert_true(out.contains("extra"), msg=out)
  let (code, _, _) = run_isolated(["bench", "compare"], dir)
  assert_eq(code, 2)
}

///|
async test "bench host reads the load and cores and names the busiest processes; without ps it says so" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = scratch.dir("pstack-host-")
  let (code, out, err) = run_with_path(
    ["bench", "host"],
    home,
    bin_with(scratch, ["sysctl", "ps"]),
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("load") is Some(Array([Number(_, ..), _, _])) &&
    a.get("cores") is Some(Number(cores, ..)) &&
    a.get("busy") is Some(True | False) &&
    a.get("top") is Some(Array(top)) else {
    fail(out)
  }
  assert_true(cores >= 1.0)
  assert_true(top.length() > 0 && top.length() <= 5)
  let (code, out, _) = run_with_path(
    ["bench", "host"],
    home,
    bin_with(scratch, ["sysctl"]),
  )
  assert_eq(code, 0)
  let a = answer_of(out)
  assert_eq(a.get("top"), Some(Json::null()))
  guard a.get("unchecked") is Some(Array([_])) else { fail(out) }
  // with neither /proc nor sysctl there is no load to read
  if !@fs.exists("/proc/loadavg") {
    let (code, out, _) = run_isolated(["bench", "host"], home)
    assert_eq(code, 7)
    assert_true(out.contains("sysctl"), msg=out)
  }
}

///|
async test "bench bound answers Amdahl's ceiling and a rate's share of its limit, and refuses bad values" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = scratch.dir("pstack-bound-")
  let (code, out, err) = run_isolated(
    [
      "bench", "bound", "--share", "0.5", "--speedup", "3", "--rate", "12", "--limit",
      "10",
    ],
    home,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("ceiling"), Some(Json::number(2.0)))
  assert_eq(a.get("breaks_ceiling"), Some(Json::boolean(true)))
  assert_eq(a.get("of_limit"), Some(Json::number(1.2)))
  assert_eq(a.get("breaks_limit"), Some(Json::boolean(true)))
  let (code, out, _) = run_isolated(["bench", "bound", "--share", "0.2"], home)
  assert_eq(code, 0)
  assert_eq(answer_of(out).get("rate"), Some(Json::null()))
  let (code, _, _) = run_isolated(["bench", "bound"], home)
  assert_eq(code, 2)
  let (code, out, _) = run_isolated(
    ["bench", "bound", "--share", "1.5", "--rate", "x", "--limit", "0"],
    home,
  )
  assert_eq(code, 3)
  guard answer_of(out).get("faults") is Some(Array(faults)) else { fail(out) }
  assert_eq(faults.length(), 3)
}

///|
async test "bench compare --test rank-sum adds the Mann-Whitney U test, the rest unchanged; another test is bad_input" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-ranksum-")
  let write = async fn(name : String, a : Array[Double], b : Array[Double]) {
    let samples = []
    for i, x in a {
      samples.push("{\"side\":\"A\",\"value\":\{x},\"errors\":0,\"work\":1}")
      if i < b.length() {
        samples.push(
          "{\"side\":\"B\",\"value\":\{b[i]},\"errors\":0,\"work\":1}",
        )
      }
    }
    let path = "\{dir}/\{name}.json"
    @fs.write_text(
      path,
      "{\"metric\":\"p50\",\"unit\":\"ms\",\"samples\":[\{samples.join(",")}]}",
    )
    path
  }
  // scipy 1.14.1's mannwhitneyu(a, b, method="exact"): U 25, p 2/252
  let apart = write("apart", [41.0, 40.0, 42.0, 41.5, 43.0], [
    33.0, 32.0, 35.0, 33.5, 34.0,
  ])
  let (code, plain, err) = run_isolated(
    ["bench", "compare", "--runs", apart],
    dir,
  )
  assert_eq((code, err), (0, ""))
  assert_eq(answer_of(plain).get("rank_sum"), None)
  let (code, out, err) = run_isolated(
    ["bench", "compare", "--runs", apart, "--test", "rank-sum"],
    dir,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("rank_sum") is Some(Object(r)) &&
    r.get("p") is Some(Number(p, ..)) else {
    fail(out)
  }
  assert_eq(r.get("method"), Some(Json::string("exact")))
  assert_eq(r.get("u_a"), Some(Json::number(25.0)))
  assert_eq(r.get("ties"), Some(Json::number(0.0)))
  assert_true((p - 2.0 / 252.0).abs() < 1.0e-12, msg=out)
  // the ordinary answer is the same, key for key
  let without = a.copy()
  without.remove("rank_sum")
  assert_eq(Json::object(without), Json::object(answer_of(plain)))
  // ties, and four runs a side: insufficient still, the test still answered
  let tied = write("tied", [1.0, 2.0, 2.0, 3.0], [2.0, 3.0, 3.0, 6.0])
  let (code, out, _) = run_isolated(
    ["bench", "compare", "--runs", tied, "--test", "rank-sum"],
    dir,
  )
  assert_eq(code, 0)
  let a = answer_of(out)
  assert_eq(a.get("verdict"), Some(Json::string("insufficient")))
  guard a.get("rank_sum") is Some(Object(r)) else { fail(out) }
  assert_eq(r.get("method"), Some(Json::string("normal")))
  // a side with no run: null
  let one_sided = write("one", [1.0, 2.0], [])
  let (code, out, _) = run_isolated(
    ["bench", "compare", "--runs", one_sided, "--test", "rank-sum"],
    dir,
  )
  assert_eq(code, 0)
  assert_eq(answer_of(out).get("rank_sum"), Some(Json::null()))
  let (code, out, _) = run_isolated(
    ["bench", "compare", "--runs", apart, "--test", "t-test"],
    dir,
  )
  assert_eq(code, 3)
  assert_true(out.contains("rank-sum"), msg=out)
}
