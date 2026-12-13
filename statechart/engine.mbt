///|
/// The TLC release upstream's statechart pins: its `tla2tools.jar`.
pub let tlc_release : String = "v1.7.4"

///|
/// The revision TLC prints of itself (`TLC2 Version 2.19 … (rev: 5a47802)`)
/// when it is that release.
pub let tlc_revision : String = "5a47802"

///|
/// The Lean release upstream's statechart pins; every `lean` and `lake` must
/// report it.
pub let lean_release : String = "v4.34.1"

///|
/// The most arrows a chart should draw: past it, the skill asks to coarsen
/// the view's labels, then hide steps.
pub let arrow_budget : Int32 = 20

///|
/// The oldest Java TLC runs on.
pub let java_floor : Int32 = 11

///|
/// What a run checks: a TLA+ spec with TLC, or a Lean 4 theorem.
#derive(Eq, Debug)
pub(all) enum Mode {
  Tla
  Lean
}

///|
pub impl ToJson for Mode with fn to_json(self) {
  match self {
    Tla => "tla"
    Lean => "lean"
  }
}

///|
/// The mode a run's first argument picks, by its extension; `None` for
/// neither.
pub fn mode_of(input : String) -> Mode? {
  if input.has_suffix(".tla") {
    Some(Tla)
  } else if input.has_suffix(".lean") {
    Some(Lean)
  } else {
    None
  }
}

///|
/// What `statechart` is asked: one of its verbs, with the arguments each
/// takes (empty when not given). The engine's programs come from flags or
/// their environment variables: `TLA2TOOLS`, `JAVA`, `LEAN_SYSROOT`, `PELE`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Ask {
  verb : String
  input : String
  theorem : String
  config : String
  view : String
  tactics : Bool
  isolate : Bool
  out : String
  file : String
  tlc_jar : String
  java : String
  lean_sysroot : String
  pele : String
  write : Bool
}

///|
/// Why `ask` cannot run, before anything is read: a missing `--out`, and
/// for `run` a flag the input's mode does not take or a missing input or
/// theorem. Empty when it can.
pub fn Ask::usage(self : Ask) -> Array[String] {
  let out = []
  if self.verb != "run" {
    if self.verb != "doctor" && self.out == "" {
      out.push(
        "`statechart \{self.verb}` takes `--out <dir>`, the folder a run wrote",
      )
    }
    return out
  }
  if self.input == "" {
    out.push("`statechart run` takes SPEC.tla, or FILE.lean and THEOREM")
  }
  if self.out == "" {
    out.push("`statechart run` takes `--out <dir>`, a new or empty folder")
  }
  match mode_of(self.input) {
    None if self.input != "" =>
      out.push("`\{self.input}` is neither a `.tla` spec nor a `.lean` file")
    Some(Tla) => {
      if self.theorem != "" {
        out.push(
          "a `.tla` spec takes no THEOREM, and `\{self.theorem}` was given",
        )
      }
      if self.tactics {
        out.push("`--tactics` applies only to `.lean` files")
      }
      if self.isolate {
        out.push("`--isolate` applies only to `.lean` files")
      }
    }
    Some(Lean) => {
      if self.theorem == "" {
        out.push(
          "`\{self.input}` takes THEOREM: a full declaration name or a unique dotted suffix",
        )
      }
      if self.config != "" {
        out.push("`--config` applies only to `.tla` specs")
      }
    }
    None => ()
  }
  out
}

///|
/// The TLC config a TLA+ run reads: `--config`, else `SPEC.cfg` beside the
/// spec.
pub fn Ask::config_file(self : Ask) -> String {
  if self.config != "" {
    self.config
  } else if self.input.has_suffix(".tla") {
    self.input[:self.input.length() - 4].to_owned() + ".cfg"
  } else {
    ""
  }
}

///|
/// The engine's arguments after its entry script, for a run of `input`
/// (the `.lean` file, or its copy under `--isolate`) into `out`.
pub fn Ask::engine_args(
  self : Ask,
  input : String,
  out : String,
) -> Array[String] {
  let args = [input]
  match mode_of(self.input) {
    Some(Lean) => {
      args.push(self.theorem)
      if self.view != "" {
        args.push("--view")
        args.push(self.view)
      }
      if self.tactics {
        args.push("--tactics")
      }
    }
    _ => {
      args.push("--config")
      args.push(self.config_file())
      if self.view != "" {
        args.push("--view")
        args.push(self.view)
      }
    }
  }
  args.push("--out")
  args.push(out)
  args
}

///|
/// The command line that runs `ask` again into `out`: what a hand-off
/// gives the operator.
pub fn Ask::command(self : Ask, binary : String, out : String) -> String {
  let words = [binary, "statechart", "run", @decisions.shell_quote(self.input)]
  if self.theorem != "" {
    words.push(@decisions.shell_quote(self.theorem))
  }
  if self.config != "" {
    words.push("--config")
    words.push(@decisions.shell_quote(self.config))
  }
  if self.view != "" {
    words.push("--view")
    words.push(@decisions.shell_quote(self.view))
  }
  if self.tactics {
    words.push("--tactics")
  }
  if self.isolate {
    words.push("--isolate")
  }
  words.push("--out")
  words.push(@decisions.shell_quote(out))
  words.push("--write")
  words.join(" ")
}

///|
/// What an engine run's exit says.
#derive(Eq, Debug)
pub(all) enum Verdict {
  /// TLA+: every rule holds.
  Holds
  /// TLA+: a rule breaks; `report.md` gives each bug path.
  Breaks
  /// Lean: a closed proof on standard axioms at most.
  Clean
  /// Lean: an audit finding (sorry, a failing step, an open goal, native
  /// code, a custom axiom).
  Findings
  /// The engine refused: a bad spec, view or theorem, or a tool error.
  Invalid
  /// SIGINT or SIGTERM stopped it; it wrote nothing.
  Stopped
}

///|
pub impl ToJson for Verdict with fn to_json(self) {
  match self {
    Holds => "holds"
    Breaks => "breaks"
    Clean => "clean"
    Findings => "findings"
    Invalid => "invalid"
    Stopped => "stopped"
  }
}

///|
/// The verdict of an engine exit: 0 and 1 wrote output, 130 and 143 are
/// the signals that stopped it, anything else is invalid.
pub fn verdict(mode : Mode, exit : Int32) -> Verdict {
  match (exit, mode) {
    (0, Tla) => Holds
    (0, Lean) => Clean
    (1, Tla) => Breaks
    (1, Lean) => Findings
    (130, _) | (143, _) => Stopped
    _ => Invalid
  }
}

///|
/// The verdict upstream's corpus records for a fixture: TLC's own exit on
/// the config as written (`verdict-1.exit`, 0 when absent), as the engine
/// maps it, 11 to 13 being a rule that breaks.
pub fn tlc_verdict(tlc_exit : Int32) -> Verdict {
  match tlc_exit {
    0 => Holds
    11 | 12 | 13 => Breaks
    _ => Invalid
  }
}

///|
/// A JavaScript runtime the engine runs on.
#derive(Eq, Debug)
pub(all) enum Runtime {
  Node
  Bun
  Deno
}

///|
/// Every runtime, in the order upstream's `scripts/statechart` tries them.
pub fn Runtime::all() -> Array[Runtime] {
  [Node, Bun, Deno]
}

///|
/// The program's name on `PATH`.
pub fn Runtime::program(self : Runtime) -> String {
  match self {
    Node => "node"
    Bun => "bun"
    Deno => "deno"
  }
}

///|
/// The versions the engine runs on, as upstream says them.
pub fn Runtime::wants(self : Runtime) -> String {
  match self {
    Node => "Node 22.18 to 22.x, or 23.6 or later"
    Bun => "Bun 1.1.5 or later"
    Deno => "Deno 2.0 or later"
  }
}

///|
/// Whether `version` (what `<program> --version` printed) is one the engine
/// runs on.
pub fn Runtime::fits(self : Runtime, version : String) -> Bool {
  guard version_of(version) is Some((major, minor, patch)) else { return false }
  let v = major * 1_000_000 + minor * 1000 + patch
  match self {
    Node => v >= 23_006_000 || (v >= 22_018_000 && v < 23_000_000)
    Bun => v >= 1_001_005
    Deno => v >= 2_000_000
  }
}

///|
/// The arguments that run `entry` on this runtime, as upstream's
/// `scripts/statechart` gives them.
pub fn Runtime::args(self : Runtime, entry : String) -> Array[String] {
  match self {
    Node => ["--disable-warning=ExperimentalWarning", entry]
    Bun => [entry]
    Deno =>
      [
        "run", "--quiet", "--no-prompt", "--allow-read", "--allow-write", "--allow-run",
        "--allow-env", entry,
      ]
  }
}

///|
/// The first `major.minor.patch` in `text`, as upstream's wrapper reads a
/// version line.
pub fn version_of(text : String) -> (Int32, Int32, Int32)? {
  let line = match text.split("\n").next() {
    Some(line) => line.to_owned()
    None => ""
  }
  let numbers = []
  let current = StringBuilder()
  let mut started = false
  for c in line {
    if c >= '0' && c <= '9' {
      current.write_char(c)
      started = true
    } else if started && c == '.' && numbers.length() < 2 {
      numbers.push(current.to_string())
      current.reset()
    } else if started {
      break
    }
  }
  if started {
    numbers.push(current.to_string())
  }
  guard numbers.length() == 3 else { return None }
  let ints = numbers.map(n => @string.parse_int(n) catch { _ => -1 })
  if ints.iter().any(n => n < 0) {
    None
  } else {
    Some((ints[0], ints[1], ints[2]))
  }
}

///|
/// The Java major version `java -version` printed (`version "25.0.5"`,
/// `version "1.8.0_402"` is 8); `None` when it printed none.
pub fn java_major(text : String) -> Int32? {
  guard text.find("version \"") is Some(at) else { return None }
  let rest = text[at + 9:].to_owned()
  let digits = fn(s : String) -> Int32? {
    let b = StringBuilder()
    for c in s {
      if c >= '0' && c <= '9' {
        b.write_char(c)
      } else {
        break
      }
    }
    try @string.parse_int(b.to_string()) catch {
      _ => None
    } noraise {
      n => Some(n)
    }
  }
  if rest.has_prefix("1.") {
    digits(rest[2:].to_owned())
  } else {
    digits(rest)
  }
}

///|
/// Whether TLC's banner (`java -cp <jar> tlc2.TLC -version`) names the
/// pinned release's revision.
pub fn tlc_fits(banner : String) -> Bool {
  banner.contains("rev: \{tlc_revision}")
}

///|
/// Whether `lean --version` or `lake --version` reports the pinned release.
pub fn lean_fits(version : String) -> Bool {
  version.contains("version \{lean_release[1:]}")
}

///|
/// Where the carried engine lives in upstream's tree.
pub let engine_dir : String = "skills/statechart/scripts/"

///|
/// The engine pstack-cli runs: each file of upstream's statechart scripts
/// but its tests, by its path under the scripts folder, with its text.
pub fn engine_files() -> Array[(String, String)] {
  let out = []
  for f in @catalog.files() {
    let path = f.path()
    if path.has_prefix(engine_dir) &&
      !path.has_prefix(engine_dir + "test/") &&
      f.text() is Some(text) {
      out.push((path[engine_dir.length():].to_owned(), text))
    }
  }
  out
}

///|
/// The text of an engine file, by its path under the scripts folder.
fn engine_text(rel : String) -> String {
  match @catalog.file(engine_dir + rel) {
    Some(f) => f.text().unwrap_or("")
    None => ""
  }
}

///|
/// The `mise` tool spec upstream's engine installs TLC with
/// (`http:tla2tools[url=…,checksum=sha256:…]@1.7.4`), read from its
/// `run.ts`: the one place the jar's URL and checksum are written.
pub fn tlc_tool() -> String {
  let text = engine_text("run.ts")
  guard text.find("\"http:tla2tools[") is Some(start) else { return "" }
  let rest = text[start + 1:].to_owned()
  match rest.find("\"") {
    Some(end) => rest[:end].to_owned()
    None => ""
  }
}
