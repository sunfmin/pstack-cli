///|
/// A V8 cpuprofile: `main` calls `hot`, which takes `hot_ms` of four
/// samples' time and `main` the rest.
fn cpuprofile(hot_ms : Int32) -> String {
  let d = hot_ms * 1000
  "{\"nodes\":[{\"id\":1,\"callFrame\":{\"functionName\":\"main\",\"url\":\"app.js\",\"lineNumber\":0},\"children\":[2]},{\"id\":2,\"callFrame\":{\"functionName\":\"hot\",\"url\":\"app.js\",\"lineNumber\":9}}],\"samples\":[1,2,2,1],\"timeDeltas\":[0,1000,\{d},1000],\"startTime\":0,\"endTime\":1}"
}

///|
async test "trace load tells a capture by content and writes one row per node and sample, then trace diff compares two" {
  let dir = @fs.tmpdir(prefix="pstack-trace-")
  let bin = bin_with(["sqlite3", "gzip"])
  put("\{dir}/before.cpuprofile", cpuprofile(9))
  put("\{dir}/after.cpuprofile", cpuprofile(2))
  let load = async fn(name : String, db : String, write : Bool) {
    run_with_path(
      ["trace", "load", "--artifact", "\{dir}/\{name}", "--db", "\{dir}/\{db}"] +
      (if write { ["--write"] } else { [] }),
      dir,
      bin,
    )
  }
  let (code, out, err) = load("before.cpuprofile", "before.db", false)
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("format"), Some(Json::string("cpuprofile")))
  assert_eq(a.get("rows"), Some({ "nodes": 2, "samples": 4, "frame_time": 2 }))
  assert_false(@fs.exists("\{dir}/before.db"))
  let (code, _, _) = load("before.cpuprofile", "before.db", true)
  assert_eq(code, 0)
  let (code, _, _) = load("after.cpuprofile", "after.db", true)
  assert_eq(code, 0)
  let rows = sh(
    dir, "sqlite3 before.db 'select function, self_ms from nodes order by id'",
  )
  assert_eq(rows, "main|1.0\nhot|10.0\n")
  // never over a database
  let (code, _, _) = load("before.cpuprofile", "before.db", true)
  assert_eq(code, 4)
  let (code, out, err) = run_with_path(
    ["trace", "diff", "--a", "\{dir}/before.db", "--b", "\{dir}/after.db"],
    dir,
    bin,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("total_delta"), Some(Json::number(-7.0)))
  guard a.get("changes") is Some(Array([Object(c), ..])) else { fail(out) }
  assert_eq(c.get("frame"), Some(Json::string("hot (app.js:10)")))
  // a gzipped Chrome trace, told by its bytes
  put(
    "\{dir}/t.json",
    "{\"traceEvents\":[{\"name\":\"Layout\",\"ph\":\"X\",\"ts\":1,\"dur\":3000,\"pid\":1,\"tid\":2}]}",
  )
  let _ = sh(dir, "gzip -c t.json > t.json.gz")
  let (code, out, _) = load("t.json.gz", "t.db", false)
  assert_eq(code, 0, msg=out)
  assert_eq(answer_of(out).get("format"), Some(Json::string("trace")))
  // without sqlite3, a write is missing_tool; a non-capture is bad_input
  let (code, _, _) = run_isolated(
    [
      "trace",
      "load",
      "--artifact",
      "\{dir}/before.cpuprofile",
      "--db",
      "\{dir}/x.db",
      "--write",
    ],
    dir,
  )
  assert_eq(code, 7)
  put("\{dir}/no.json", "{\"x\":1}")
  let (code, _, _) = load("no.json", "no.db", false)
  assert_eq(code, 3)
  let (code, _, _) = run_isolated(["trace", "diff", "--a", "x"], dir)
  assert_eq(code, 2)
}

///|
async test "image diff counts differing pixels and writes the diff image; without ffmpeg it is missing_tool" {
  let dir = @fs.tmpdir(prefix="pstack-image-")
  let bin = bin_with(["ffmpeg", "ffprobe"])
  let _ = sh(
    dir, "ffmpeg -v error -f lavfi -i color=c=white:s=8x8 -frames:v 1 a.png && ffmpeg -v error -i a.png -vf drawbox=x=0:y=0:w=2:h=2:color=black:t=fill b.png && cp a.png same.png",
  )
  let (code, out, err) = run_with_path(
    ["image", "diff", "--a", "\{dir}/a.png", "--b", "\{dir}/same.png"],
    dir,
    bin,
  )
  assert_eq((code, err), (0, ""))
  assert_eq(answer_of(out).get("same"), Some(Json::boolean(true)))
  let args = [
    "image",
    "diff",
    "--a",
    "\{dir}/a.png",
    "--b",
    "\{dir}/b.png",
    "--out",
    "\{dir}/diff.png",
  ]
  let (code, out, _) = run_with_path(args, dir, bin)
  assert_eq(code, 0)
  let a = answer_of(out)
  assert_eq(a.get("differing"), Some(Json::number(4.0)))
  assert_eq(a.get("pixels"), Some(Json::number(64.0)))
  assert_false(@fs.exists("\{dir}/diff.png"))
  let (code, _, _) = run_with_path(args + ["--write"], dir, bin)
  assert_eq(code, 0)
  assert_true(@fs.exists("\{dir}/diff.png"))
  let (code, _, _) = run_with_path(args + ["--write"], dir, bin)
  assert_eq(code, 4)
  let (code, out, _) = run_isolated(
    ["image", "diff", "--a", "\{dir}/a.png", "--b", "\{dir}/b.png"],
    dir,
  )
  assert_eq(code, 7)
  assert_true(out.contains("ffprobe"), msg=out)
  let (code, _, _) = run_isolated(
    [
      "image",
      "diff",
      "--a",
      "\{dir}/a.png",
      "--b",
      "\{dir}/b.png",
      "--tolerance",
      "300",
    ],
    dir,
  )
  assert_eq(code, 3)
}
