///|
/// A V8 cpuprofile: `main` calls `hot`, which takes `hot_ms` of four
/// samples' time and `main` the rest.
fn cpuprofile(hot_ms : Int32) -> String {
  let d = hot_ms * 1000
  "{\"nodes\":[{\"id\":1,\"callFrame\":{\"functionName\":\"main\",\"url\":\"app.js\",\"lineNumber\":0},\"children\":[2]},{\"id\":2,\"callFrame\":{\"functionName\":\"hot\",\"url\":\"app.js\",\"lineNumber\":9}}],\"samples\":[1,2,2,1],\"timeDeltas\":[0,1000,\{d},1000],\"startTime\":0,\"endTime\":1}"
}

///|
async test "trace load tells a capture by content and writes one row per node and sample, then trace diff compares two" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-trace-")
  let bin = bin_with(scratch, ["sqlite3", "gzip"])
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
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-image-")
  let bin = bin_with(scratch, ["ffmpeg", "ffprobe"])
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

///|
async test "video render holds each slide for its words, and video check measures each hold from the frames" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-video-")
  // the host's own PATH: the render needs an ffmpeg that draws text, found
  // there (Homebrew's ffmpeg-full beside Homebrew's bin, or ffmpeg on PATH);
  // a host without one is refused `missing_tool`, naming how to get one
  let bin = @env.get_env_var("PATH").unwrap_or("")
  let _ = sh(
    dir, "ffmpeg -v error -f lavfi -i color=c=red:s=320x180 -vf drawbox=x=20:y=20:w=100:h=60:color=white:t=fill -frames:v 1 1.png && ffmpeg -v error -f lavfi -i color=c=blue:s=320x180 -vf drawbox=x=150:y=90:w=100:h=60:color=yellow:t=fill -frames:v 1 2.png",
  )
  let deck = fn(first : String) {
    "{\"width\":320,\"height\":180,\"strip\":30,\"fade\":0.4,\"fps\":20,\"slides\":[{\"image\":\"1.png\",\"subtitle\":\"\{first}\",\"labels\":[\"parser\"]},{\"image\":\"2.png\",\"subtitle\":\"Tests pass now\",\"labels\":[\"parser\",\"green\"],\"hold\":1.5}]}"
  }
  put("\{dir}/slides.json", deck("The parser fix landed today"))
  let render = [
    "video",
    "render",
    "--slides",
    "\{dir}/slides.json",
    "--out",
    "\{dir}/out.mp4",
  ]
  let (code, out, err) = run_with_path(render, dir, bin)
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  // 5 subtitle words and the label: 2 s; then 3 words and `green`: 1.33 s, asked 1.5
  guard a.get("holds") is Some(Array([Object(h1), Object(h2)])) else {
    fail(out)
  }
  assert_eq(h1.get("added_words"), Some(Json::number(6.0)))
  assert_eq(h1.get("hold"), Some(Json::number(2.0)))
  assert_eq(h2.get("hold"), Some(Json::number(1.5)))
  assert_false(@fs.exists("\{dir}/out.mp4"))
  let (code, out, _) = run_with_path(render + ["--write"], dir, bin)
  assert_eq(code, 0, msg=out)
  let (code, _, _) = run_with_path(render + ["--write"], dir, bin)
  assert_eq(code, 4)
  let check = [
    "video",
    "check",
    "--video",
    "\{dir}/out.mp4",
    "--slides",
    "\{dir}/slides.json",
    "--frames",
    "\{dir}/frames",
  ]
  let (code, out, err) = run_with_path(check + ["--write"], dir, bin)
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("short"), Some(Json::array([])))
  guard a.get("slides") is Some(Array([Object(s1), _])) &&
    s1.get("measured_hold") is Some(Number(m, ..)) else {
    fail(out)
  }
  assert_true(m >= 1.9 && m <= 2.2, msg=out)
  assert_true(@fs.exists("\{dir}/frames/slide-2.png"))
  // the same video against longer words: slide 1 is too short to read
  put(
    "\{dir}/longer.json",
    deck("The parser fix landed today after three tries and one revert"),
  )
  let (_, out, _) = run_with_path(
    [
      "video",
      "check",
      "--video",
      "\{dir}/out.mp4",
      "--slides",
      "\{dir}/longer.json",
    ],
    dir,
    bin,
  )
  assert_eq(answer_of(out).get("short"), Some(Json::array([Json::number(1.0)])))
  // without ffmpeg: missing_tool; a slide image not there: not_found
  let (code, _, _) = run_isolated(
    render[:4].to_owned() + ["--out", "\{dir}/o2.mp4", "--write"],
    dir,
  )
  assert_eq(code, 7)
  put("\{dir}/gone.json", "{\"slides\":[{\"image\":\"none.png\"}]}")
  let (code, _, _) = run_isolated(
    ["video", "render", "--slides", "\{dir}/gone.json", "--out", "\{dir}/o.mp4"],
    dir,
  )
  assert_eq(code, 6)
}

///|
/// A stand-in `ffmpeg` at `path`: it lists its filters, `drawtext` among
/// them when `draws`, and for any other call writes an empty file at its
/// last argument.
async fn fake_ffmpeg(path : String, draws : Bool) -> Unit {
  let filters = if draws {
    " T.C drawtext          V->V       Draw text on top of video frames using libfreetype library."
  } else {
    " T.C drawbox           V->V       Draw a colored box on the input video."
  }
  put(
    path,
    "#!/bin/sh\ncase \"$*\" in *-filters*) echo \"\{filters}\" ;; *) for a; do last=$a; done; : > \"$last\" ;; esac\n",
  )
  let _ = sh(".", "chmod +x '\{path}'")
}

///|
async test "video render --write refuses missing_tool when no ffmpeg draws text, and renders with Homebrew's ffmpeg-full beside its bin" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-drawtext-")
  let brew = scratch.dir("pstack-brew-")
  let _ = sh(dir, "printf x > 1.png")
  put(
    "\{dir}/slides.json",
    "{\"slides\":[{\"image\":\"1.png\",\"subtitle\":\"hi\"}]}",
  )
  let render = [
    "video",
    "render",
    "--slides",
    "\{dir}/slides.json",
    "--out",
    "\{dir}/out.mp4",
    "--write",
  ]
  // Homebrew's ffmpeg: no drawtext, so nothing is run and nothing written
  fake_ffmpeg("\{brew}/bin/ffmpeg", false)
  let (code, out, _) = run_with_path(render, dir, "\{brew}/bin")
  assert_eq(code, 7, msg=out)
  assert_true(out.contains("drawtext"), msg=out)
  assert_true(out.contains("brew install ffmpeg-full"), msg=out)
  assert_false(@fs.exists("\{dir}/out.mp4"))
  // its ffmpeg-full keg draws text: the render runs it
  fake_ffmpeg("\{brew}/opt/ffmpeg-full/bin/ffmpeg", true)
  let (code, out, _) = run_with_path(render, dir, "\{brew}/bin")
  assert_eq(code, 0, msg=out)
  assert_true(@fs.exists("\{dir}/out.mp4"))
  assert_eq(
    answer_of(out)
    .get("command")
    .map(c => {
      c is Array([String(p), ..]) && p == "\{brew}/opt/ffmpeg-full/bin/ffmpeg"
    }),
    Some(true),
    msg=out,
  )
}
