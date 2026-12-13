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
