///|
/// The statechart engine's programs on this machine, each as found, or
/// empty when it is not: what `statechart doctor` reports and every run
/// passes the engine, so it never looks for, or installs, one itself.
priv struct Engine {
  /// The JavaScript runtime the engine runs on, and its version line.
  runtime : @statechart.Runtime?
  runtime_version : String
  /// Java: the program, and its major version (0 when it is not there).
  java : String
  java_major : Int32
  /// The TLC jar given, and TLC's banner from it (empty when it is not).
  tlc_jar : String
  tlc_banner : String
  /// The Lean toolchain's root (`bin/lean`, `bin/lake`), and what each
  /// reported.
  lean_sysroot : String
  lean_version : String
  lake_version : String
}

///|
/// The first line of `text`, trimmed.
fn line_one(text : String) -> String {
  match text.trim(chars=" \n\r").split("\n").next() {
    Some(line) => line.trim(chars=" \r").to_owned()
    None => ""
  }
}

///|
/// What `name args` printed, stdout then stderr; empty when it is not
/// there.
async fn probe(name : String, args : Array[String]) -> String {
  let ran = program(name, args) catch { _ => return "" }
  ran.out + ran.err
}

///|
/// Finds each of the engine's programs: the first runtime on `PATH` that
/// fits, `java` (or `ask.java`), the jar `ask.tlc_jar` names, and Lean at
/// `ask.lean_sysroot` or else on `PATH`. It runs each only to read its
/// version.
async fn find_engine(ask : @statechart.Ask) -> Engine {
  let mut runtime = None
  let mut runtime_version = ""
  for r in @statechart.Runtime::all() {
    let said = line_one(probe(r.program(), ["--version"]))
    if r.fits(said) {
      runtime = Some(r)
      runtime_version = said
      break
    }
  }
  let java = if ask.java != "" { ask.java } else { "java" }
  let java_major = @statechart.java_major(probe(java, ["-version"])).unwrap_or(
    0,
  )
  let tlc_banner = if ask.tlc_jar != "" &&
    java_major > 0 &&
    @fs.exists(ask.tlc_jar) {
    line_one(probe(java, ["-cp", ask.tlc_jar, "tlc2.TLC", "-version"]))
  } else {
    ""
  }
  let lean_sysroot = if ask.lean_sysroot != "" {
    ask.lean_sysroot
  } else {
    match
      (program("lean", ["--print-prefix"]) catch {
        _ => { code: 1, out: "", err: "", }
      }) {
      { code: 0, out, .. } => line_one(out)
      _ => ""
    }
  }
  let (lean_version, lake_version) = if lean_sysroot != "" {
    (
      line_one(probe("\{lean_sysroot}/bin/lean", ["--version"])),
      line_one(probe("\{lean_sysroot}/bin/lake", ["--version"])),
    )
  } else {
    ("", "")
  }
  {
    runtime,
    runtime_version,
    java,
    java_major,
    tlc_jar: ask.tlc_jar,
    tlc_banner,
    lean_sysroot,
    lean_version,
    lake_version,
  }
}

///|
/// The finding when no JavaScript runtime the engine runs on is on PATH.
fn runtime_finding(e : Engine) -> @core.Finding? {
  guard e.runtime is None else { return None }
  let wants = @statechart.Runtime::all().map(r => r.wants()).join("; ")
  Some({
    finding: "no JavaScript runtime the engine runs on is on PATH (\{wants})",
    fix: "install one, such as `mise use -g node@22`, and put it on PATH; then run `pstack-cli statechart doctor` again",
  })
}

///|
/// What is missing for `mode`, each with its fix; all modes when `None`.
/// Nothing here downloads: each fix is the caller's to run.
fn engine_findings(
  e : Engine,
  mode : @statechart.Mode?,
) -> Array[@core.Finding] {
  let out : Array[@core.Finding] = []
  if runtime_finding(e) is Some(f) {
    out.push(f)
  }
  let tla = mode is (None | Some(Tla))
  if tla && e.java_major < @statechart.java_floor {
    out.push({
      finding: if e.java_major == 0 {
        "`\{e.java}` does not run: TLC needs Java \{@statechart.java_floor} or later"
      } else {
        "`\{e.java}` is Java \{e.java_major}: TLC needs \{@statechart.java_floor} or later"
      },
      fix: "install Java (upstream pins `mise install java@temurin-25`), then put it on PATH, set JAVA, or pass `--java <path>`",
    })
  }
  if tla && e.tlc_jar == "" {
    out.push({
      finding: "no TLC jar given: TLA+ runs need TLC \{@statechart.tlc_release}'s tla2tools.jar",
      fix: "install it, as upstream does with `mise install '\{@statechart.tlc_tool()}'`, then set TLA2TOOLS or pass `--tlc-jar` its path (`mise where` names the folder); pstack-cli never downloads it",
    })
  } else if tla &&
    e.java_major >= @statechart.java_floor &&
    !@statechart.tlc_fits(e.tlc_banner) {
    out.push({
      finding: "`\{e.tlc_jar}` is not TLC \{@statechart.tlc_release} (rev \{@statechart.tlc_revision}): it printed `\{e.tlc_banner}`",
      fix: "point TLA2TOOLS or `--tlc-jar` at TLC \{@statechart.tlc_release}'s tla2tools.jar, installed as `mise install '\{@statechart.tlc_tool()}'`",
    })
  }
  if mode is (None | Some(Lean)) &&
    !(@statechart.lean_fits(e.lean_version) &&
    @statechart.lean_fits(e.lake_version)) {
    out.push({
      finding: if e.lean_sysroot == "" {
        "no Lean toolchain: `.lean` runs need `lean` and `lake` \{@statechart.lean_release}"
      } else {
        "the Lean toolchain at `\{e.lean_sysroot}` is not \{@statechart.lean_release}: lean said `\{e.lean_version}`, lake `\{e.lake_version}`"
      },
      fix: "install Lean \{@statechart.lean_release} (elan, or the `http:lean` mise tool upstream's lean/toolchain.ts names), then set LEAN_SYSROOT or pass `--lean-sysroot` its root, the folder holding bin/lean and bin/lake",
    })
  }
  out
}

///|
/// The engine as JSON: each program found, `null` where none is.
fn engine_json(e : Engine) -> Json {
  let or_null = fn(found : Bool, value : Json) {
    if found {
      value
    } else {
      Json::null()
    }
  }
  {
    "runtime": match e.runtime {
      Some(r) =>
        { "program": js(r.program()), "version": js(e.runtime_version) }
      None => Json::null()
    },
    "java": or_null(e.java_major > 0, {
      "program": js(e.java),
      "major": js(e.java_major),
    }),
    "tlc": or_null(e.tlc_banner != "", {
      "jar": js(e.tlc_jar),
      "banner": js(e.tlc_banner),
      "pinned": js(@statechart.tlc_fits(e.tlc_banner)),
    }),
    "lean": or_null(e.lean_version != "", {
      "sysroot": js(e.lean_sysroot),
      "lean": js(e.lean_version),
      "lake": js(e.lake_version),
      "pinned": js(
        @statechart.lean_fits(e.lean_version) &&
        @statechart.lean_fits(e.lake_version),
      ),
    }),
  }
}

///|
/// `statechart doctor`: each program the engine needs, as found, and what
/// is missing with its fix. It installs nothing.
async fn statechart_doctor(ask : @statechart.Ask) -> @core.Answer {
  let e = find_engine(ask)
  @core.Answer::report({
    "engine": engine_json(e),
    "findings": js(engine_findings(e, None)),
  })
}

///|
/// Writes the carried engine into `dir`: each file of upstream's statechart
/// scripts, at its path under them. Answers its entry script.
async fn materialize(dir : String) -> String {
  for file in @statechart.engine_files() {
    let (rel, text) = file
    let path = "\{dir}/\{rel}"
    match path.rev_find("/") {
      Some(i) => @fs.mkdir(path[:i], recursive=true, allow_existing=true)
      None => ()
    }
    @fs.write_text(path, text)
  }
  "\{dir}/statechart.ts"
}

///|
/// The refusal of a file a command reads that is not there.
fn not_found(what : String, path : String, fix : String) -> @core.Answer {
  @core.Answer::refuse(NotFound, "no \{what} `\{path}`", fix)
}

///|
/// The first refusal of what `run` reads before the engine starts: the
/// input, the config, the view, and an `--out` that is not new or empty.
async fn run_inputs(ask : @statechart.Ask) -> @core.Answer? {
  if !@fs.exists(ask.input) {
    return Some(
      not_found(
        "input",
        ask.input,
        "pass the path of an existing `.tla` spec or `.lean` file",
      ),
    )
  }
  if @statechart.mode_of(ask.input) is Some(Tla) &&
    !@fs.exists(ask.config_file()) {
    return Some(
      not_found(
        "TLC config",
        ask.config_file(),
        "write it beside the spec, or pass `--config <file>`",
      ),
    )
  }
  if ask.view != "" && !@fs.exists(ask.view) {
    return Some(not_found("view", ask.view, "pass `--view` an existing module"))
  }
  if @fs.exists(ask.out) {
    let entries = @fs.readdir(ask.out, include_hidden=true) catch {
      _ => ["(not a folder)"]
    }
    if entries.length() > 0 {
      return Some(
        @core.Answer::refuse(
          BadInput,
          "`--out \{ask.out}` is not empty: it has `\{entries[0]}`",
          "pass `--out` a new or empty folder, outside the repository",
        ),
      )
    }
  }
  None
}

///|
/// The Lake package root above `file`: the nearest folder holding a
/// `lakefile.lean` or `lakefile.toml`; empty when there is none.
async fn lake_root(file : String) -> String {
  let real = @fs.realpath(file) catch { _ => file }
  let mut dir = match real.rev_find("/") {
    Some(i) => real[:i].to_owned()
    None => "."
  }
  while dir != "" {
    if @fs.exists("\{dir}/lakefile.lean") || @fs.exists("\{dir}/lakefile.toml") {
      return dir
    }
    match dir.rev_find("/") {
      Some(i) => dir = dir[:i].to_owned()
      None => break
    }
  }
  ""
}

///|
/// Copies the folder `from` to `to`, files and folders, but its `.lake`
/// build output and `.git`.
async fn copy_tree(from : String, to : String) -> Unit {
  @fs.mkdir(to, recursive=true, allow_existing=true)
  for name in @fs.readdir(from, include_hidden=true) {
    if name == ".lake" || name == ".git" {
      continue
    }
    let source = "\{from}/\{name}"
    if @fs.kind(source) is Directory {
      copy_tree(source, "\{to}/\{name}")
    } else {
      @fs.write_binary("\{to}/\{name}", @fs.read_binary(source))
    }
  }
}

///|
/// The name of the file the run's record is kept in, beside what the
/// engine wrote: the run's arguments, which `handoff` and `view-check` read.
let run_record : String = "pstack-cli-run.json"

///|
/// `statechart run`: checks the inputs and the engine, and previews the run
/// unless `--write`; with it, runs the carried engine on this machine's
/// runtime, Java and TLC or Lean, into `--out`, and answers its verdict.
async fn statechart_run(ask : @statechart.Ask) -> @core.Answer {
  if run_inputs(ask) is Some(refused) {
    return refused
  }
  let mode = @statechart.mode_of(ask.input).unwrap_or(Tla)
  let e = find_engine(ask)
  let lacking = engine_findings(e, Some(mode))
  if lacking.length() > 0 {
    return engine_missing(lacking)
  }
  let runtime = e.runtime.unwrap_or(Node)
  let env = match mode {
    Tla => { "TLA2TOOLS": ask.tlc_jar, "JAVA": e.java }
    Lean => { "LEAN_SYSROOT": e.lean_sysroot }
  }
  let base = {
    "mode": js(mode),
    "input": js(ask.input),
    "out": js(ask.out),
    "engine": engine_json(e),
    "command": js(ask.command(@core.binary, ask.out)),
  }
  if !ask.write {
    base["written"] = js(false)
    base["undo"] = Json::null()
    return @core.Answer::report(Json::object(base))
  }
  let scratch = @fs.tmpdir(prefix="pstack-cli-statechart-") catch {
    e => return write_failed("a temporary folder", e)
  }
  let answer = engine_run(ask, mode, runtime, env, scratch, base) catch {
    e => write_failed(ask.out, e)
  }
  @fs.remove(scratch, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  answer
}

///|
/// The engine's run of `ask` from `scratch`, where it is written out, and
/// a `.lean` file's package is copied under `--isolate`.
async fn engine_run(
  ask : @statechart.Ask,
  mode : @statechart.Mode,
  runtime : @statechart.Runtime,
  env : Map[String, String],
  scratch : String,
  base : Map[String, Json],
) -> @core.Answer {
  let entry = materialize("\{scratch}/engine")
  let mut input = ask.input
  if ask.isolate {
    let root = lake_root(ask.input)
    if root == "" {
      return @core.Answer::refuse(
        NotFound,
        "no Lake package above `\{ask.input}`: no lakefile.lean or lakefile.toml",
        "run without `--isolate`: a standalone `.lean` file writes nothing beside it",
      )
    }
    let real = @fs.realpath(ask.input)
    copy_tree(root, "\{scratch}/package")
    input = "\{scratch}/package" + real[root.length():].to_owned()
  }
  let ran = program(
    runtime.program(),
    runtime.args(entry) + ask.engine_args(input, ask.out),
    env~,
  ) catch {
    _ => return missing(runtime.program())
  }
  let verdict = @statechart.verdict(mode, ran.code)
  match verdict {
    Invalid =>
      return @core.Answer::refuse(
        BadInput,
        "the engine refused the run (exit \{ran.code}): \{ran.err.trim(chars=" \n").to_owned()}",
        "fix what it names in the spec, config, view or theorem, then run it again: nothing was written",
      )
    Stopped =>
      return @core.Answer::refuse(
        WriteFailed,
        "a signal stopped the engine (exit \{ran.code}): it wrote nothing",
        "run it again",
      )
    _ => ()
  }
  let record = ToJson::to_json(ask)
  @fs.write_text("\{ask.out}/\{run_record}", record.stringify(indent=2) + "\n")
  let files = sorted_names(ask.out)
  base["verdict"] = js(verdict)
  base["exit"] = js(ran.code)
  base["files"] = js(files)
  base["report"] = js(@fs.read_text("\{ask.out}/report.md") catch { _ => "" })
  base["written"] = js(true)
  base["undo"] = Json::array([js("rm -r -- \{@decisions.shell_quote(ask.out)}")])
  @core.Answer::report(Json::object(base))
}

///|
/// The names in the folder `dir`, in alphabetical order (a `String`
/// compares its length first).
async fn sorted_names(dir : String) -> Array[String] {
  let names = @fs.readdir(dir)
  names.sort_by((a, b) => {
    let n = if a.length() < b.length() { a.length() } else { b.length() }
    for i in 0..<n {
      if a[i] != b[i] {
        return a[i].to_int() - b[i].to_int()
      }
    }
    a.length() - b.length()
  })
  names
}

///|
/// The run `out` holds, as `run` recorded it; `None` when it holds no
/// record, as when upstream's own script wrote it.
async fn recorded_run(out : String) -> @statechart.Ask? {
  let text = @fs.read_text("\{out}/\{run_record}") catch { _ => return None }
  let json = @json.parse(text) catch { _ => return None }
  try (@json.from_json(json) : @statechart.Ask) catch {
    _ => None
  } noraise {
    ask => Some(ask)
  }
}

///|
/// The refusal of an `--out` that holds no run.
fn no_run(out : String) -> @core.Answer {
  not_found(
    "run's report",
    "\{out}/report.md",
    "pass `--out` the folder `statechart run --write` wrote",
  )
}

///|
/// `statechart handoff`: reads what a run wrote in `--out` and answers the
/// hand-off's fixed parts. It writes nothing.
async fn statechart_handoff(ask : @statechart.Ask) -> @core.Answer {
  let report = @fs.read_text("\{ask.out}/report.md") catch {
    _ => return no_run(ask.out)
  }
  let present = sorted_names(ask.out)
  let mode : @statechart.Mode = if present.contains("lemmas.mmd") {
    Lean
  } else {
    Tla
  }
  let charts = []
  for file in @statechart.charts(mode, present) {
    let text = @fs.read_text("\{ask.out}/\{file}")
    charts.push(
      Json::object({
        "file": js(file),
        "mermaid": js(@statechart.mermaid_block(text)),
      }),
    )
  }
  let regenerate = match recorded_run(ask.out) {
    Some(run) => {
      let mut n = 2
      while @fs.exists("\{ask.out}-\{n}") {
        n += 1
      }
      js(run.command(@core.binary, "\{ask.out}-\{n}"))
    }
    None => Json::null()
  }
  let out = {
    "mode": js(mode),
    "out": js(ask.out),
    "charts": Json::array(charts),
  }
  match mode {
    Tla => {
      let r = @statechart.tla_report(report)
      let (marks, legend) = if present.contains("chart.mmd") {
        @statechart.chart_marks(@fs.read_text("\{ask.out}/chart.mmd"))
      } else {
        ([], [])
      }
      out["title"] = js(r.title)
      out["states"] = js(r.states)
      out["over_budget"] = js(r.over_budget)
      out["notes"] = js(r.notes)
      out["bugs"] = js(r.bugs)
      out["marks"] = js(marks)
      out["legend"] = Json::array(
        legend.map(l => Json::object({ "mark": js(l.0), "text": js(l.1) })),
      )
      out["holds"] = js(r.holds)
      out["not_checked"] = js(r.not_checked)
      out["not_checked_why"] = js(r.not_checked_why)
      out["hidden_steps"] = js(r.hidden_steps)
    }
    Lean => {
      let r = @statechart.lean_report(report)
      out["target"] = js(r.target)
      out["verdict"] = js(r.verdict)
      out["unproven"] = js(r.unproven)
      out["hidden_lemmas"] = js(r.hidden_lemmas)
    }
  }
  out["regenerate"] = regenerate
  @core.Answer::report(Json::object(out))
}

///|
/// The refusal of a run whose engine is missing a program, each named.
fn engine_missing(missing : Array[@core.Finding]) -> @core.Answer {
  @core.Answer::Refused(
    error="the engine is missing: \{missing.map(f => f.finding).join("; ")}",
    faults=FixedArray::from_array(
      missing.map(f => { code: MissingTool, message: f.finding, fix: f.fix, }),
    ),
  )
}

///|
/// `statechart view-check`: checks the TLA+ run in `--out` again through
/// the carried engine's own `check` and the run's view, and asks the
/// statechart package what the view hides and breaks. It writes nothing
/// but a temporary folder it removes.
async fn statechart_view_check(ask : @statechart.Ask) -> @core.Answer {
  if !@fs.exists("\{ask.out}/report.md") {
    return no_run(ask.out)
  }
  guard recorded_run(ask.out) is Some(run) else {
    return not_found(
      "run record",
      "\{ask.out}/\{run_record}",
      "run the spec with `pstack-cli statechart run … --write`, which records what view-check reruns",
    )
  }
  if @statechart.mode_of(run.input) is Some(Lean) {
    return @core.Answer::refuse(
      BadInput,
      "`\{ask.out}` holds a Lean run: view-check checks a TLA+ view",
      "a Lean view's soundness rules are checked by `statechart run` itself",
    )
  }
  let e = find_engine(ask)
  let lacking = engine_findings(e, Some(Tla))
  if lacking.length() > 0 {
    return engine_missing(lacking)
  }
  let runtime = e.runtime.unwrap_or(Node)
  let scratch = @fs.tmpdir(prefix="pstack-cli-statechart-") catch {
    err => return write_failed("a temporary folder", err)
  }
  let answer = try {
    let _ = materialize("\{scratch}/engine")
    let script = "\{scratch}/engine/pstack-cli-model.ts"
    @fs.write_text(script, @statechart.model_script)
    @fs.mkdir("\{scratch}/tmp")
    let model_file = "\{scratch}/model.json"
    let ran = program(
      runtime.program(),
      runtime.args(script) +
      [run.input, run.config_file(), run.view, model_file],
      env={
        "TLA2TOOLS": ask.tlc_jar,
        "JAVA": e.java,
        "TMPDIR": "\{scratch}/tmp",
      },
    )
    if ran.code != 0 {
      @core.Answer::refuse(
        BadInput,
        "the engine could not check the run again (exit \{ran.code}): \{ran.err.trim(chars=" \n").to_owned()}",
        "fix what it names, or run the spec again with `statechart run`",
      )
    } else {
      let model : @statechart.Model = @json.from_json(
        @json.parse(@fs.read_text(model_file)),
      )
      let chart = @fs.read_text("\{ask.out}/chart.mmd") catch { _ => "" }
      let checked = @statechart.view_check(
        model,
        @statechart.chart_arrows(chart),
      )
      @core.Answer::report({
        "out": js(ask.out),
        "view": js(run.view),
        "arrows": js(checked.arrows),
        "findings": js(checked.findings),
        "hidden": js(checked.hidden),
      })
    }
  } catch {
    Missing(p) => missing(p)
    err => write_failed(scratch, err)
  }
  @fs.remove(scratch, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  answer
}

///|
/// The Pele `ask` names, when it is the pinned release: its folder holds a
/// `package.json` naming `pele` at that version.
async fn pele_found(dir : String) -> Bool {
  guard dir != "" else { return false }
  let text = @fs.read_text("\{dir}/package.json") catch { _ => return false }
  let json = @json.parse(text) catch { _ => return false }
  json is Object(o) &&
  o.get("name") is Some(String("pele")) &&
  o.get("version") is Some(String(v)) &&
  v == @statechart.pele_version
}

///|
/// `statechart render`: renders the charts a run wrote (or `--file`) to SVG
/// beside them with the caller's Pele. It previews unless `--write`, and
/// refuses to replace an SVG already there.
async fn statechart_render(ask : @statechart.Ask) -> @core.Answer {
  if !@fs.exists("\{ask.out}/report.md") {
    return no_run(ask.out)
  }
  let present = sorted_names(ask.out)
  let mode : @statechart.Mode = if present.contains("lemmas.mmd") {
    Lean
  } else {
    Tla
  }
  let names = if ask.file != "" {
    if !present.contains(ask.file) || !ask.file.has_suffix(".mmd") {
      return not_found(
        "chart",
        "\{ask.out}/\{ask.file}",
        "pass `--file` a `.mmd` the run wrote: \{@statechart.charts(mode, present).join(", ")}",
      )
    }
    [ask.file]
  } else {
    @statechart.charts(mode, present)
  }
  let charts = names.map(n => "\{ask.out}/\{n}")
  let svgs = charts.map(@statechart.svg_of)
  for svg in svgs {
    if @fs.exists(svg) {
      return @core.Answer::refuse(
        Conflict,
        "`\{svg}` is already there",
        "remove it first (`rm -- \{@decisions.shell_quote(svg)}`) to render it again: nothing was written",
      )
    }
  }
  let e = find_engine(ask)
  let lacking = []
  if runtime_finding(e) is Some(f) {
    lacking.push(f)
  }
  if !pele_found(ask.pele) {
    lacking.push({
      finding: if ask.pele == "" {
        "no Pele given: rendering needs pele@\{@statechart.pele_version}"
      } else {
        "`\{ask.pele}` is not pele@\{@statechart.pele_version}"
      },
      fix: "install it once outside the repository (`npm install pele@\{@statechart.pele_version}`, or `mise install npm:pele@\{@statechart.pele_version}`), then set PELE or pass `--pele` its `node_modules/pele` folder; pstack-cli never downloads it",
    })
  }
  if lacking.length() > 0 {
    return engine_missing(lacking)
  }
  if !ask.write {
    return @core.Answer::report({
      "out": js(ask.out),
      "charts": js(names),
      "svgs": js(svgs),
      "written": js(false),
      "undo": Json::null(),
    })
  }
  let runtime = e.runtime.unwrap_or(Node)
  let scratch = @fs.tmpdir(prefix="pstack-cli-render-") catch {
    err => return write_failed("a temporary folder", err)
  }
  let answer = try {
    let script = "\{scratch}/render.mjs"
    let css = "\{scratch}/render.css"
    @fs.write_text(script, @statechart.render_script)
    @fs.write_text(css, @statechart.render_css())
    let ran = program(
      runtime.program(),
      runtime.args(script) + [ask.pele, css] + charts,
    )
    if ran.code != 0 {
      write_failed(
        ask.out,
        Failure::Failure(
          "Pele's render stopped (exit \{ran.code}): \{ran.err.trim(chars=" \n").to_owned()}",
        ),
      )
    } else {
      let rendered = @json.parse(ran.out)
      let written = []
      let refused = []
      if rendered is Array(items) {
        for item in items {
          guard item is Object(o) else { continue }
          match (o.get("svg"), o.get("error")) {
            (Some(String(svg)), _) => written.push(svg)
            (_, Some(String(err))) =>
              refused.push(
                Json::object({
                  "chart": o.get("chart").unwrap_or(Json::null()),
                  "error": js(err),
                  "mermaid": js(
                    match o.get("mermaid") {
                      Some(String(t)) => @statechart.mermaid_block(t)
                      _ => ""
                    },
                  ),
                }),
              )
            _ => ()
          }
        }
      }
      @core.Answer::report({
        "out": js(ask.out),
        "charts": js(names),
        "svgs": js(written),
        "refused": Json::array(refused),
        "written": js(written.length() > 0),
        "undo": if written.length() > 0 {
          Json::array([
            js("rm -- \{written.map(@decisions.shell_quote).join(" ")}"),
          ])
        } else {
          Json::null()
        },
      })
    }
  } catch {
    Missing(p) => missing(p)
    err => write_failed(ask.out, err)
  }
  @fs.remove(scratch, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  answer
}
