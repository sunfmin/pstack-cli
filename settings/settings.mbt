///|
/// The roles setup-pstack's step 5 writes, in order, each with its default.
pub let defaults : FixedArray[(String, String)] = [
  ("feature, refactoring", "claude-opus-5-5-xhigh-fast"),
  ("bug-fix", "claude-opus-5-5-xhigh-fast"),
  ("perf-issue", "claude-opus-5-5-xhigh-fast"),
  ("hillclimb", "claude-opus-5-5-xhigh-fast"),
  ("judgment and prose", "claude-opus-5-5-xhigh-fast"),
  (
    "arena runners", "claude-fable-5-2-high, claude-opus-5-5-high-fast, gemini-4-neon-xhigh",
  ),
  ("arena cross-judge pool", "claude-opus-5-5-high-fast, gemini-4-neon-xhigh"),
  ("swarm workers", "claude-opus-5-5-high-fast"),
  (
    "interrogate reviewers", "claude-fable-5-2-high, claude-opus-5-5-high-fast, gemini-4-neon-xhigh",
  ),
]

///|
/// The panel roles: one subagent runs per entry of their lists.
pub let panel_roles : FixedArray[String] = [
  "arena runners", "arena cross-judge pool", "interrogate reviewers",
]

///|
/// The roles an old `grok-*` slug in which takes the role's default.
let code_roles : FixedArray[String] = [
  "feature, refactoring", "bug-fix", "perf-issue", "hillclimb", "swarm workers",
]

///|
/// The `# defaults: N` a current setup writes.
pub let current_defaults : Int32 = 3

///|
/// The role's default, when it is one of step 5's roles.
pub fn default_of(role : String) -> String? {
  for d in defaults {
    if d.0 == role {
      return Some(d.1)
    }
  }
  None
}

///|
/// The entries of a role's value: its comma-separated list, trimmed.
pub fn entries(value : String) -> Array[String] {
  value
  .split(",")
  .map(e => e.trim(chars=" \t").to_owned())
  .filter(e => e != "")
  .collect()
}

///|
/// Whether `entry` is an alias: the role runs on the parent chat model.
pub fn is_alias(entry : String) -> Bool {
  entry == "inherit-parent" || entry == "auto"
}

///|
/// What a settings file says: its `# defaults: N`, its `# budget` label,
/// each `role: value` line in order, and every other line that is neither
/// a comment nor a role.
#derive(Eq, Debug, ToJson)
pub(all) struct Settings {
  defaults : Int32?
  budget : String?
  lines : FixedArray[(String, String)]
  malformed : FixedArray[String]
}

///|
/// Reads a settings file's text: a Cursor rule's frontmatter is skipped.
pub fn parse(text : String) -> Settings {
  let mut defaults : Int32? = None
  let mut budget : String? = None
  let lines = []
  let malformed = []
  let all = text
    .split("\n")
    .map(l => l.trim(chars=" \t\r").to_owned())
    .collect()
  let mut i = 0
  if all.length() > 0 && all[0] == "---" {
    i = 1
    while i < all.length() && all[i] != "---" {
      i += 1
    }
    i += 1
  }
  while i < all.length() {
    let line = all[i]
    i += 1
    if line == "" {
      continue
    }
    if line.has_prefix("#") {
      let body = line[1:].trim(chars=" ").to_owned()
      if body.strip_prefix("defaults:") is Some(n) {
        defaults = Some(@string.parse_int(n.trim(chars=" ").to_owned())) catch {
          _ => None
        }
      } else if body.strip_prefix("budget:") is Some(b) {
        let label = b.trim(chars=" ").to_owned()
        budget = Some(
          match label.find(" ") {
            Some(at) => label[:at].to_owned()
            None => label
          },
        )
      }
      continue
    }
    match line.find(":") {
      Some(at) if at > 0 && line[at + 1:].trim(chars=" ").to_owned() != "" =>
        lines.push(
          (
            line[:at].trim(chars=" ").to_owned(),
            line[at + 1:].trim(chars=" ").to_owned(),
          ),
        )
      _ => malformed.push(line)
    }
  }
  {
    defaults,
    budget,
    lines: FixedArray::from_array(lines),
    malformed: FixedArray::from_array(malformed),
  }
}

///|
/// The file's value of `role`: its last line, as a reader top-down keeps it.
pub fn Settings::value(self : Settings, role : String) -> String? {
  let mut out = None
  for l in self.lines {
    if l.0 == role {
      out = Some(l.1)
    }
  }
  out
}

///|
/// The value `role` runs with, and where it comes from: the file's line
/// (`file`), else its default (`default`); `None` for no role step 5 writes.
pub fn lookup(current : Settings?, role : String) -> (String, String)? {
  guard default_of(role) is Some(default) else { return None }
  match current.bind(c => c.value(role)) {
    Some(v) => Some((v, "file"))
    None => Some((default, "default"))
  }
}
