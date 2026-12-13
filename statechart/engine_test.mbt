///|
/// A `run` ask of `input`, everything else empty.
fn ask(input : String) -> @statechart.Ask {
  {
    verb: "run",
    input,
    theorem: "",
    config: "",
    view: "",
    tactics: false,
    isolate: false,
    out: "out",
    file: "",
    tlc_jar: "",
    java: "",
    lean_sysroot: "",
    pele: "",
    write: false,
  }
}

///|
test "a run refuses a flag its input's mode does not take" {
  assert_eq(ask("Spec.tla").usage(), [])
  assert_eq({ ..ask("Spec.tla"), tactics: true, }.usage().length(), 1)
  assert_eq({ ..ask("Spec.tla"), isolate: true, }.usage().length(), 1)
  assert_eq({ ..ask("Spec.tla"), theorem: "T", }.usage().length(), 1)
  assert_eq(ask("Proof.lean").usage().length(), 1)
  assert_eq({ ..ask("Proof.lean"), theorem: "T", }.usage(), [])
  assert_eq(
    { ..ask("Proof.lean"), theorem: "T", config: "c.cfg", }.usage().length(),
    1,
  )
  assert_eq(ask("notes.txt").usage().length(), 1)
  assert_eq({ ..ask("Spec.tla"), out: "", }.usage().length(), 1)
  assert_eq({ ..ask(""), verb: "handoff", out: "", }.usage().length(), 1)
  assert_eq({ ..ask(""), verb: "doctor", out: "", }.usage(), [])
}

///|
test "the engine is called as upstream's wrapper calls it, the config beside the spec" {
  let tla = { ..ask("m/Spec.tla"), view: "v.mjs", }
  assert_eq(tla.config_file(), "m/Spec.cfg")
  assert_eq(tla.engine_args("m/Spec.tla", "o"), [
    "m/Spec.tla", "--config", "m/Spec.cfg", "--view", "v.mjs", "--out", "o",
  ])
  let lean = { ..ask("P.lean"), theorem: "main", tactics: true, }
  assert_eq(lean.engine_args("/tmp/x/P.lean", "o"), [
    "/tmp/x/P.lean", "main", "--tactics", "--out", "o",
  ])
  assert_eq(
    lean.command("pstack-cli", "o2"),
    "pstack-cli statechart run 'P.lean' 'main' --tactics --out 'o2' --write",
  )
  assert_eq(@statechart.Node.args("e.ts"), [
    "--disable-warning=ExperimentalWarning", "e.ts",
  ])
}

///|
test "an engine exit is a verdict; 2 is invalid, 130 and 143 stopped" {
  assert_eq(@statechart.verdict(Tla, 0), Holds)
  assert_eq(@statechart.verdict(Tla, 1), Breaks)
  assert_eq(@statechart.verdict(Lean, 0), Clean)
  assert_eq(@statechart.verdict(Lean, 1), Findings)
  assert_eq(@statechart.verdict(Lean, 2), Invalid)
  assert_eq(@statechart.verdict(Tla, 143), Stopped)
  assert_eq(@statechart.tlc_verdict(12), Breaks)
  assert_eq(@statechart.tlc_verdict(75), Invalid)
}

///|
test "versions are read as upstream's wrapper reads them" {
  assert_true(@statechart.Node.fits("v22.18.0"))
  assert_false(@statechart.Node.fits("v22.17.9"))
  assert_false(@statechart.Node.fits("v23.5.0"))
  assert_true(@statechart.Node.fits("v26.13.0"))
  assert_true(@statechart.Bun.fits("1.1.5"))
  assert_true(
    @statechart.Deno.fits("deno 2.0.0 (stable, release, aarch64-apple-darwin)"),
  )
  assert_false(@statechart.Deno.fits("deno 1.46.3"))
  assert_false(@statechart.Node.fits(""))
  assert_eq(
    @statechart.java_major("openjdk version \"25.0.5.1\" 2026-11-17 LTS"),
    Some(25),
  )
  assert_eq(@statechart.java_major("java version \"1.8.0_402\""), Some(8))
  assert_eq(@statechart.java_major("command not found"), None)
  assert_true(
    @statechart.tlc_fits("TLC2 Version 2.19 of 08 August 2024 (rev: 5a47802)"),
  )
  assert_true(
    @statechart.lean_fits(
      "Lake version 5.0.0-src+5045d00 (Lean version 4.34.1)",
    ),
  )
  assert_false(@statechart.lean_fits("Lean (version 4.33.0, Release)"))
}

///|
test "the pins are the carried engine's own, and the engine carries every source file" {
  let tool = @statechart.tlc_tool()
  assert_true(tool.has_prefix("http:tla2tools[url="), msg=tool)
  assert_true(
    tool.contains("/\{@statechart.tlc_release}/tla2tools.jar"),
    msg=tool,
  )
  assert_true(tool.has_suffix("@\{@statechart.tlc_release[1:]}"), msg=tool)
  let files = @statechart.engine_files()
  let lean_ir = files.iter().find_first(f => f.0 == "lean/ir.ts")
  guard lean_ir is Some((_, text)) else { fail("no lean/ir.ts") }
  assert_true(text.contains("SUPPORTED_LEAN = \"\{@statechart.lean_release}\""))
  for name in ["statechart.ts", "worker.ts", "janitor.ts", "lean/Extract.lean"] {
    assert_true(files.iter().any(f => f.0 == name), msg=name)
  }
  assert_false(files.iter().any(f => f.0.has_prefix("test/")))
}
