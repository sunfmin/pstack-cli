///|
async test "bench compare answers a verdict from a runs file, and insufficient with its gaps" {
  let dir = @fs.tmpdir(prefix="pstack-bench-")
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
  let dir = @fs.tmpdir(prefix="pstack-bench-bad-")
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
  let home = @fs.tmpdir(prefix="pstack-host-")
  let (code, out, err) = run_with_path(
    ["bench", "host"],
    home,
    bin_with(["sysctl", "ps"]),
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
    bin_with(["sysctl"]),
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
  let home = @fs.tmpdir(prefix="pstack-bound-")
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
