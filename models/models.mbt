///|
/// A role whose model the settings file picks, with its line's label and
/// its default when the file or the line is missing.
#derive(Eq, Debug)
pub(all) enum Role {
  ArenaRunners
  ArenaCrossJudge
  SwarmWorkers
}

///|
/// Every role, in the order the manual lists them.
pub fn Role::all() -> Array[Role] {
  [ArenaRunners, ArenaCrossJudge, SwarmWorkers]
}

///|
/// The role's name, as `--role` takes it.
pub fn Role::name(self : Role) -> String {
  match self {
    ArenaRunners => "arena-runners"
    ArenaCrossJudge => "arena-cross-judge"
    SwarmWorkers => "swarm-workers"
  }
}

///|
/// The role's label in the settings file.
pub fn Role::label(self : Role) -> String {
  match self {
    ArenaRunners => "arena runners"
    ArenaCrossJudge => "arena cross-judge pool"
    SwarmWorkers => "swarm workers"
  }
}

///|
/// The role's default, as `arena` and `swarm` name it.
pub fn Role::default(self : Role) -> Array[String] {
  match self {
    ArenaRunners =>
      [
        "claude-fable-5-2-high", "claude-opus-5-5-high-fast", "gemini-4-neon-xhigh",
      ]
    ArenaCrossJudge => ["claude-opus-5-5-high-fast", "gemini-4-neon-xhigh"]
    SwarmWorkers => ["claude-opus-5-5-high-fast"]
  }
}

///|
/// The role named `name`.
pub fn Role::parse(name : String) -> Role? {
  Role::all().iter().find_first(r => r.name() == name)
}

///|

///|
/// The settings files a harness reads under `home`, in order: Claude Code
/// falls back to `~/.agents/pstack-models.md`, where older setups wrote it.
pub fn settings_paths(harness : String, home : String) -> Array[String] {
  match harness {
    "cursor" => ["\{home}/.cursor/rules/pstack-models.mdc"]
    "claude-code" =>
      [
        "\{home}/.claude/rules/pstack-models.md",
        "\{home}/.agents/pstack-models.md",
      ]
    _ => ["\{home}/.agents/pstack-models.md"]
  }
}

///|
/// The entries of `label`'s line in the settings `text`, `None` when no
/// line names it. Frontmatter and `#` comment lines are no role lines.
pub fn line_of(text : String, label : String) -> Array[String]? {
  for line in text.split("\n") {
    let line = line.trim(chars=" \t\r").to_owned()
    if line.has_prefix("#") || line == "---" {
      continue
    }
    guard line.find(":") is Some(i) else { continue }
    if line[:i].trim(chars=" ").to_owned() != label {
      continue
    }
    return Some(
      line[i + 1:]
      .to_owned()
      .split(",")
      .map(e => e.trim(chars=" ").to_owned())
      .filter(e => e != "")
      .collect(),
    )
  }
  None
}

///|
/// Whether an entry is an alias of the parent model: `auto` or
/// `inherit-parent`, which omit `model` when spawning.
pub fn is_alias(slug : String) -> Bool {
  slug == "auto" || slug == "inherit-parent"
}

///|
/// A slug's family: after a leading `cursor-` is dropped, the longest of
/// `claude-fable`, `claude` and `gemini` it starts with, else its text
/// before the first hyphen.
pub fn family(slug : String) -> String {
  let s = match slug.strip_prefix("cursor-") {
    Some(rest) => rest.to_owned()
    None => slug
  }
  for f in ["claude-fable", "claude", "gemini"] {
    if s.has_prefix(f + "-") || s == f {
      return f
    }
  }
  match s.find("-") {
    Some(i) => s[:i].to_owned()
    None => s
  }
}

///|
/// A slug's vendor, for the cross-judge's check: Fable counts as Claude.
pub fn vendor(slug : String) -> String {
  match family(slug) {
    "claude-fable" | "claude" => "claude"
    f => f
  }
}

///|
/// The cross-judge: the first real entry of the pool from another vendor
/// than `parent`'s; with no parent known, the first real entry, the vendor
/// check not run. `None` when no entry fits.
pub fn cross_judge(pool : Array[String], parent : String) -> String? {
  pool
  .iter()
  .find_first(e => !is_alias(e) && (parent == "" || vendor(e) != vendor(parent)))
}
