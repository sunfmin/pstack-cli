///|
/// The statechart engine's programs on the host running the tests: the
/// folder of a real `node` to put alone on PATH, the TLC jar, java and the
/// Lean root, each from its environment variable or else where upstream's
/// `mise` installs puts it. The test fails, naming the fix, when one is not
/// there: the engine's tests prove it present, not only absent.
async fn host_engine(scratch : Scratch) -> (String, Map[String, String]) {
  let env = @env.get_env_vars()
  let home = env.get("HOME").unwrap_or("")
  let mise = "\{home}/.local/share/mise/installs"
  let found = fn(name : String, fallback : String) {
    match env.get(name) {
      Some(v) if v != "" => v
      _ => fallback
    }
  }
  let tla2tools = found(
    "TLA2TOOLS",
    "\{mise}/http-tla2tools/1.7.4/tla2tools.jar",
  )
  let java = found("JAVA", "\{mise}/java/temurin-25/bin/java")
  let lean = found("LEAN_SYSROOT", "\{mise}/http-lean/4.34.1")
  let pele = found("PELE", "\{mise}/npm-pele/1.9.0/node_modules/pele")
  for path in [tla2tools, java, "\{lean}/bin/lean", "\{pele}/package.json"] {
    if !@fs.exists(path) {
      fail(
        "the statechart engine is not on this host: no `\{path}`. Run `pstack-cli statechart doctor` and install what it names, or set TLA2TOOLS, JAVA, LEAN_SYSROOT and PELE",
      )
    }
  }
  let node = sh(".", "node -p process.execPath").trim(chars="\n").to_owned()
  let bin = scratch.dir("pstack-sc-bin-")
  @fs.symlink(target=node, "\{bin}/node")
  (
    bin,
    { "TLA2TOOLS": tla2tools, "JAVA": java, "LEAN_SYSROOT": lean, "PELE": pele },
  )
}

///|
/// The real binary run with `HOME` the fixture's, `PATH` only `bin`, and
/// `env` beside them.
async fn run_engine(
  exe : String,
  args : Array[String],
  home : String,
  bin : String,
  env : Map[String, String],
) -> (Int32, String, String) {
  let all = { "HOME": home, "PATH": bin }
  for k, v in env {
    all[k] = v
  }
  let ran = @process.run(
    exe,
    args,
    inherit_env=false,
    extra_env=all,
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  (ran.exit_code, ran.stdout_text(), ran.stderr_text())
}

///|
/// Writes each fixture of upstream's corpus `corpus` (`corpus` or
/// `lean-corpus`), as the catalog carries it, under `dir`: one folder per
/// fixture. Answers the fixtures' names.
async fn fixtures(corpus : String, dir : String) -> Array[String] {
  let prefix = "\{@statechart.engine_dir}test/\{corpus}/"
  let names = []
  for f in @catalog.files() {
    guard f.path().has_prefix(prefix) && f.text() is Some(text) else {
      continue
    }
    let rel = f.path()[prefix.length():].to_owned()
    put("\{dir}/\{rel}", text)
    guard rel.find("/") is Some(slash) else { continue }
    let name = rel[:slash].to_owned()
    if !names.contains(name) {
      names.push(name)
    }
  }
  names
}

///|
/// The text at `path`; empty when there is none.
async fn text_or_empty(path : String) -> String {
  @fs.read_text(path) catch {
    _ => ""
  }
}

///|
/// The text upstream recorded for an exit, as a number; `when_absent` when
/// there is no such file.
async fn recorded_exit(path : String, when_absent : Int32) -> Int32 {
  let text = text_or_empty(path).trim(chars=" \n").to_owned()
  if text == "" {
    when_absent
  } else {
    @string.parse_int(text)
  }
}

///|
async test "statechart doctor names each missing program with its fix, and finds the engine present" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = scratch.dir("pstack-sc-doc-")
  let exe = binary()
  let (code, out, err) = run_engine(
    exe,
    ["statechart", "doctor"],
    home,
    "/nonexistent",
    {},
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("findings") is Some(Array(findings)) else { fail(out) }
  let said = findings.map(f => f.stringify()).join("\n")
  assert_eq(findings.length(), 4, msg=said)
  for name in ["JavaScript runtime", "java", "TLC jar", "Lean"] {
    assert_true(said.contains(name), msg="\{name} in \{said}")
  }
  assert_true(said.contains("mise install 'http:tla2tools["), msg=said)
  assert_eq(
    a.get("engine").map(e => e.stringify()),
    Some("{\"runtime\":null,\"java\":null,\"tlc\":null,\"lean\":null}"),
  )
  let (bin, env) = host_engine(scratch)
  let (code, out, err) = run_engine(
    exe,
    ["statechart", "doctor"],
    home,
    bin,
    env,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("findings"), Some(Json::array([])), msg=out)
  guard a.get("engine") is Some(Object(engine)) else { fail(out) }
  for part in ["tlc", "lean"] {
    guard engine.get(part) is Some(Object(found)) else { fail(out) }
    assert_eq(found.get("pinned"), Some(Json::boolean(true)), msg=out)
  }
}

///|
async test "statechart run refuses: usage, not_found, bad_input, and missing_tool with the engine absent" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-sc-refuse-")
  let home = scratch.dir("pstack-sc-home-")
  let exe = binary()
  let spec = "\{dir}/Spec.tla"
  put(
    spec, "---- MODULE Spec ----\nVARIABLE x\nInit == x = 0\nNext == x' = x\n====\n",
  )
  let none = async fn(args : Array[String]) {
    run_engine(exe, ["statechart", "run"] + args, home, "/nonexistent", {})
  }
  for
    args in [
      [spec, "--tactics", "--out", "\{dir}/o"],
      [spec, "Thm", "--out", "\{dir}/o"],
      ["\{dir}/X.lean", "--out", "\{dir}/o"],
      ["\{dir}/X.lean", "T", "--config", "c.cfg", "--out", "\{dir}/o"],
      [spec],
      ["\{dir}/notes.txt", "--out", "\{dir}/o"],
    ] {
    let (code, out, _) = none(args)
    assert_eq(code, 2, msg=out)
  }
  // no config beside the spec
  let (code, out, _) = none([spec, "--out", "\{dir}/o"])
  assert_eq(code, 6, msg=out)
  assert_true(out.contains("Spec.cfg"), msg=out)
  put("\{dir}/Spec.cfg", "INIT Init\nNEXT Next\n")
  // an --out that is not empty
  put("\{dir}/full/kept", "x")
  let (code, out, _) = none([spec, "--out", "\{dir}/full"])
  assert_eq(code, 3, msg=out)
  // the engine absent: each missing program, nothing written
  let (code, out, _) = none([spec, "--out", "\{dir}/o", "--write"])
  assert_eq(code, 7, msg=out)
  let a = answer_of(out)
  guard a.get("faults") is Some(Array(faults)) else { fail(out) }
  assert_eq(faults.length(), 3, msg=out)
  assert_false(@fs.exists("\{dir}/o"))
}

///|
async test "statechart run previews without --write, then runs a spec and its undo takes it back" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-sc-run-")
  let home = scratch.dir("pstack-sc-home-")
  let exe = binary()
  let (bin, env) = host_engine(scratch)
  let names = fixtures("corpus", dir)
  assert_true(names.contains("MediaPlayer"))
  let spec = "\{dir}/MediaPlayer/MediaPlayer.tla"
  let view = "\{dir}/MediaPlayer/view.mjs"
  let out = "\{dir}/chart"
  let args = ["statechart", "run", spec, "--view", view, "--out", out]
  let (code, said, err) = run_engine(exe, args, home, bin, env)
  assert_eq((code, err), (0, ""), msg=said)
  let a = answer_of(said)
  assert_eq(a.get("written"), Some(Json::boolean(false)))
  assert_false(@fs.exists(out))
  let (code, said, err) = run_engine(exe, args + ["--write"], home, bin, env)
  assert_eq((code, err), (0, ""), msg=said)
  let a = answer_of(said)
  assert_eq(a.get("verdict"), Some(Json::string("breaks")), msg=said)
  assert_eq(
    a.get("files"),
    Some(
      Json::array(
        ["chart.mmd", "pstack-cli-run.json", "report.md", "tlc.out"].map(
          Json::string,
        ),
      ),
    ),
  )
  guard a.get("undo") is Some(Array([String(undo)])) else { fail(said) }
  let _ = sh(dir, undo)
  assert_false(@fs.exists(out))
}

///|
async test "statechart run gives upstream's recorded verdict, chart and report for each TLA+ fixture" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-sc-corpus-")
  let home = scratch.dir("pstack-sc-home-")
  let exe = binary()
  let (bin, env) = host_engine(scratch)
  let names = fixtures("corpus", dir)
  assert_eq(names.length(), 33)
  let runs = names.map(name => {
    async fn() -> String {
      let fixture = "\{dir}/\{name}"
      let args = ["statechart", "run", "\{fixture}/\{name}.tla"]
      if @fs.exists("\{fixture}/view.mjs") {
        args.push("--view")
        args.push("\{fixture}/view.mjs")
      }
      let out = "\{dir}/out-\{name}"
      let (code, said, err) = run_engine(
        exe,
        args + ["--out", out, "--write"],
        home,
        bin,
        env,
      )
      let want = @statechart.tlc_verdict(
        recorded_exit("\{fixture}/verdict-1.exit", 0),
      )
      let got = answer_of(said).get("verdict")
      let wrong = []
      if code != 0 || err != "" || got != Some(ToJson::to_json(want)) {
        wrong.push(
          "exit \{code}, verdict \{got.map(g => g.stringify()).unwrap_or("none")}, want \{ToJson::to_json(want).stringify()}: \{said}\{err}",
        )
      }
      for file in ["report.md", "chart.mmd"] {
        let recorded = text_or_empty("\{fixture}/\{file}")
        if recorded == "" && file == "report.md" {
          // upstream's report is carried with the skill's documents
          continue
        }
        if text_or_empty("\{out}/\{file}") != recorded {
          wrong.push("\{file} differs from upstream's")
        }
      }
      if wrong.length() > 0 {
        "\{name}: \{wrong.join("; ")}"
      } else {
        ""
      }
    }
  })
  let failed = @async.all(runs, max_concurrency=8).filter(s => s != "")
  assert_eq(failed, [])
}

///|
async test "statechart run gives upstream's recorded verdict and charts for each Lean fixture, and --isolate keeps a package clean" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-sc-lean-")
  let home = scratch.dir("pstack-sc-home-")
  let exe = binary()
  let (bin, env) = host_engine(scratch)
  let names = fixtures("lean-corpus", dir)
  assert_eq(names.length(), 10)
  let runs = names.map(name => {
    async fn() -> String {
      let fixture = "\{dir}/\{name}"
      let out = "\{dir}/out-\{name}"
      let (code, said, err) = run_engine(
        exe,
        [
          "statechart",
          "run",
          "\{fixture}/\{name}.lean",
          "main",
          "--out",
          out,
          "--write",
        ],
        home,
        bin,
        env,
      )
      let want = @statechart.verdict(
        Lean,
        recorded_exit("\{fixture}/expected.exit", -1),
      )
      let got = answer_of(said).get("verdict")
      let wrong = []
      if code != 0 || err != "" || got != Some(ToJson::to_json(want)) {
        wrong.push(
          "exit \{code}, verdict \{got.map(g => g.stringify()).unwrap_or("none")}, want \{ToJson::to_json(want).stringify()}: \{said}\{err}",
        )
      }
      for file in ["lemmas.mmd", "proof.mmd"] {
        if text_or_empty("\{out}/\{file}") !=
          text_or_empty("\{fixture}/\{file}") {
          wrong.push("\{file} differs from upstream's")
        }
      }
      if wrong.length() > 0 {
        "\{name}: \{wrong.join("; ")}"
      } else {
        ""
      }
    }
  })
  let failed = @async.all(runs, max_concurrency=4).filter(s => s != "")
  assert_eq(failed, [])
  // a Lake package, run with --isolate: nothing written beside it
  let pkg = "\{dir}/pkg"
  put(
    "\{pkg}/lakefile.toml",
    "name = \"pkg\"\n\n[[lean_lib]]\nname = \"Clean\"\n",
  )
  put("\{pkg}/lean-toolchain", "leanprover/lean4:\{@statechart.lean_release}\n")
  put("\{pkg}/Clean.lean", text_or_empty("\{dir}/Clean/Clean.lean"))
  let (code, said, err) = run_engine(
    exe,
    [
      "statechart",
      "run",
      "\{pkg}/Clean.lean",
      "main",
      "--isolate",
      "--out",
      "\{dir}/isolated",
      "--write",
    ],
    home,
    bin,
    env,
  )
  assert_eq((code, err), (0, ""), msg=said)
  assert_eq(
    answer_of(said).get("verdict"),
    Some(Json::string("clean")),
    msg=said,
  )
  let left = @fs.readdir(pkg)
  left.sort()
  assert_eq(
    left,
    ["Clean.lean", "lake-manifest.json", "lakefile.toml", "lean-toolchain"].filter(n => {
        n != "lake-manifest.json"
      },
    ),
  )
}

///|
async test "statechart run stopped by SIGTERM exits 143, its engine gone and nothing written" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-sc-signal-")
  let home = scratch.dir("pstack-sc-home-")
  let exe = binary()
  let (bin, env) = host_engine(scratch)
  // a model TLC takes minutes over
  put(
    "\{dir}/Big.tla",
    "---- MODULE Big ----\nEXTENDS Naturals\nVARIABLES x, y\nInit == x = 0 /\\ y = 0\nNext == \\/ x < 3000 /\\ x' = x + 1 /\\ UNCHANGED y\n        \\/ y < 3000 /\\ y' = y + 1 /\\ UNCHANGED x\n====\n",
  )
  put("\{dir}/Big.cfg", "INIT Init\nNEXT Next\n")
  let vars = env.iter().map(kv => "\{kv.0}='\{kv.1}'").collect().join(" ")
  let said = sh(
    dir,
    "env -i HOME='\{home}' PATH='\{bin}' \{vars} '\{exe}' statechart run Big.tla --out out --write >answer 2>&1 & p=$!; sleep 3; kill -TERM $p; wait $p; echo $?",
  )
  assert_eq(said.trim(chars="\n").to_owned(), "143")
  @async.sleep(500)
  assert_eq(
    @fs.readdir(dir, include_hidden=true).filter(n => {
      n != "Big.tla" && n != "Big.cfg" && n != "answer"
    }),
    [],
  )
  let left = sh(dir, "ps -A -o command= | grep -c '[t]lc2.TLC.*Big' || true")
  assert_eq(left.trim(chars="\n").to_owned(), "0")
}

///|
async test "statechart handoff answers a run's charts, bugs, marks and the command that runs it again" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-sc-handoff-")
  let home = scratch.dir("pstack-sc-home-")
  let exe = binary()
  let _ = fixtures("corpus", "\{dir}/tla")
  let _ = fixtures("lean-corpus", "\{dir}/lean")
  // what a TLA+ run of MediaPlayer wrote, with its record
  let out = "\{dir}/chart"
  for f in ["report.md", "chart.mmd"] {
    put("\{out}/\{f}", text_or_empty("\{dir}/tla/MediaPlayer/\{f}"))
  }
  put(
    "\{out}/pstack-cli-run.json",
    "{\"verb\":\"run\",\"input\":\"MediaPlayer.tla\",\"theorem\":\"\",\"config\":\"\",\"view\":\"view.mjs\",\"tactics\":false,\"isolate\":false,\"out\":\"\{out}\",\"file\":\"\",\"tlc_jar\":\"\",\"java\":\"\",\"lean_sysroot\":\"\",\"pele\":\"\",\"write\":true}",
  )
  put("\{out}-2/kept", "")
  let (code, said, err) = run_engine(
    exe,
    ["statechart", "handoff", "--out", out],
    home,
    "/nonexistent",
    {},
  )
  assert_eq((code, err), (0, ""), msg=said)
  let a = answer_of(said)
  assert_eq(a.get("mode"), Some(Json::string("tla")))
  guard a.get("charts") is Some(Array([Object(chart)])) else { fail(said) }
  guard chart.get("mermaid") is Some(String(block)) else { fail(said) }
  assert_true(block.has_prefix("```mermaid\nstateDiagram-v2\n"), msg=block)
  guard a.get("bugs") is Some(Array([Object(bug)])) else { fail(said) }
  assert_eq(bug.get("rule"), Some(Json::string("LoudWhenStopped")))
  assert_eq(
    bug.get("ends_in"),
    Some(Json::string("Playback Stopped, Volume Loud")),
  )
  assert_eq(
    a.get("holds"),
    Some(
      Json::array(["TypeOK", "NoDeadlock", "EventuallyStops"].map(Json::string)),
    ),
  )
  assert_eq(
    a.get("regenerate"),
    Some(
      Json::string(
        "pstack-cli statechart run 'MediaPlayer.tla' --view 'view.mjs' --out '\{out}-3' --write",
      ),
    ),
  )
  // what a Lean run of WithSorry wrote, without a record
  let lean = "\{dir}/proof"
  for f in ["report.md", "lemmas.mmd", "proof.mmd"] {
    put("\{lean}/\{f}", text_or_empty("\{dir}/lean/WithSorry/\{f}"))
  }
  let (code, said, _) = run_engine(
    exe,
    ["statechart", "handoff", "--out", lean],
    home,
    "/nonexistent",
    {},
  )
  assert_eq(code, 0, msg=said)
  let a = answer_of(said)
  guard a.get("charts") is Some(Array([Object(first), _])) else { fail(said) }
  assert_eq(first.get("file"), Some(Json::string("lemmas.mmd")))
  guard a.get("unproven") is Some(Array(unproven)) else { fail(said) }
  assert_eq(unproven.length(), 2)
  assert_eq(a.get("regenerate"), Some(Json::null()))
  // a folder no run wrote
  let (code, _, _) = run_engine(
    exe,
    ["statechart", "handoff", "--out", "\{dir}/none"],
    home,
    "/nonexistent",
    {},
  )
  assert_eq(code, 6)
  let (code, _, _) = run_engine(
    exe,
    ["statechart", "handoff"],
    home,
    "/nonexistent",
    {},
  )
  assert_eq(code, 2)
}

///|
async test "statechart view-check finds what a hiding view breaks and lists the steps it hides" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-sc-view-")
  let home = scratch.dir("pstack-sc-home-")
  let exe = binary()
  let (bin, env) = host_engine(scratch)
  let _ = fixtures("corpus", dir)
  let spec = "\{dir}/MediaPlayer/MediaPlayer.tla"
  // upstream's view hides nothing: every check passes
  let plain = "\{dir}/plain"
  let (code, said, _) = run_engine(
    exe,
    [
      "statechart",
      "run",
      spec,
      "--view",
      "\{dir}/MediaPlayer/view.mjs",
      "--out",
      plain,
      "--write",
    ],
    home,
    bin,
    env,
  )
  assert_eq(code, 0, msg=said)
  let (code, said, err) = run_engine(
    exe,
    ["statechart", "view-check", "--out", plain],
    home,
    bin,
    env,
  )
  assert_eq((code, err), (0, ""), msg=said)
  let a = answer_of(said)
  assert_eq(a.get("arrows"), Some(Json::number(13.0)))
  assert_eq(a.get("findings"), Some(Json::array([])))
  assert_eq(a.get("hidden"), Some(Json::array([])))
  // a view that hides pressing play and stop
  put(
    "\{dir}/hide.mjs",
    "export const state = (v) => ({ Playback: v.playback, Volume: v.volume });\nexport const step = (a) => (a === \"YouPressStop\" || a === \"YouPressPlay\" ? null : a);\n",
  )
  let hiding = "\{dir}/hiding"
  let (code, said, _) = run_engine(
    exe,
    [
      "statechart",
      "run",
      spec,
      "--view",
      "\{dir}/hide.mjs",
      "--out",
      hiding,
      "--write",
    ],
    home,
    bin,
    env,
  )
  assert_eq(code, 0, msg=said)
  let (code, said, err) = run_engine(
    exe,
    ["statechart", "view-check", "--out", hiding],
    home,
    bin,
    env,
  )
  assert_eq((code, err), (0, ""), msg=said)
  let a = answer_of(said)
  guard a.get("findings") is Some(Array(findings)) &&
    a.get("hidden") is Some(Array(hidden)) else {
    fail(said)
  }
  let checks = findings.map(f => f.stringify())
  for check in ["\"reachable\"", "\"outgoing\"", "\"all_or_none\""] {
    assert_true(checks.iter().any(c => c.contains(check)), msg=said)
  }
  let mut steps = 0
  for h in hidden {
    guard h is Object(h) && h.get("steps") is Some(Number(n, ..)) else {
      fail(said)
    }
    steps += n.to_int()
  }
  // as many as the report says the view hides
  assert_true(
    text_or_empty("\{hiding}/report.md").contains(
      "The view hides \{steps} steps",
    ),
    msg="\{steps}",
  )
  // the engine absent, and a folder no run wrote
  let (code, _, _) = run_engine(
    exe,
    ["statechart", "view-check", "--out", hiding],
    home,
    "/nonexistent",
    {},
  )
  assert_eq(code, 7)
  let (code, _, _) = run_engine(
    exe,
    ["statechart", "view-check", "--out", "\{dir}/none"],
    home,
    bin,
    env,
  )
  assert_eq(code, 6)
}

///|
async test "statechart render writes each chart's SVG with upstream's style, answers what Pele refuses, and its undo takes it back" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-sc-render-")
  let home = scratch.dir("pstack-sc-home-")
  let exe = binary()
  let (bin, env) = host_engine(scratch)
  let _ = fixtures("lean-corpus", "\{dir}/lean")
  let out = "\{dir}/proof"
  for f in ["report.md", "lemmas.mmd", "proof.mmd"] {
    put("\{out}/\{f}", text_or_empty("\{dir}/lean/WithSorry/\{f}"))
  }
  put("\{out}/broken.mmd", "stateDiagram-v2\n  s0 --> \n")
  let args = ["statechart", "render", "--out", out]
  let (code, said, err) = run_engine(exe, args, home, bin, env)
  assert_eq((code, err), (0, ""), msg=said)
  assert_eq(answer_of(said).get("written"), Some(Json::boolean(false)))
  assert_false(@fs.exists("\{out}/lemmas.svg"))
  let (code, said, err) = run_engine(exe, args + ["--write"], home, bin, env)
  assert_eq((code, err), (0, ""), msg=said)
  let a = answer_of(said)
  assert_eq(
    a.get("svgs"),
    Some(
      Json::array(["\{out}/lemmas.svg", "\{out}/proof.svg"].map(Json::string)),
    ),
  )
  let svg = text_or_empty("\{out}/lemmas.svg")
  guard svg.find(">") is Some(open) else { fail(svg) }
  assert_true(svg[open + 1:].has_prefix("<style>\n.pele {"), msg=svg)
  assert_true(svg.contains("@media (prefers-color-scheme: dark)"))
  // again: an SVG already there is not replaced
  let (code, _, _) = run_engine(exe, args + ["--write"], home, bin, env)
  assert_eq(code, 4)
  guard a.get("undo") is Some(Array([String(undo)])) else { fail(said) }
  let _ = sh(dir, undo)
  assert_false(@fs.exists("\{out}/lemmas.svg"))
  // a chart Pele refuses: its Mermaid text and Pele's error
  let (code, said, _) = run_engine(
    exe,
    args + ["--file", "broken.mmd", "--write"],
    home,
    bin,
    env,
  )
  assert_eq(code, 0, msg=said)
  guard answer_of(said).get("refused") is Some(Array([Object(refused)])) else {
    fail(said)
  }
  guard refused.get("mermaid") is Some(String(block)) else { fail(said) }
  assert_true(block.has_prefix("```mermaid\n"), msg=block)
  // no Pele: missing_tool
  let (code, _, _) = run_engine(exe, args, home, bin, {})
  assert_eq(code, 7)
}
