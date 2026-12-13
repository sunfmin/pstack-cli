///|
/// Where upstream pstack lives, credited in every skill's help.
pub let repository : String = "https://github.com/backnotprop/pstack"

///|
/// One tracked upstream path: its git blob id, and its text when it is a
/// document this build carries (Markdown, YAML, TSV, shell, the licence).
pub struct UpstreamFile {
  path : String
  blob : String
  text : String?
}

///|
/// The path, as upstream's tree names it.
pub fn UpstreamFile::path(self : UpstreamFile) -> String {
  self.path
}

///|
/// The git blob id upstream's tree records for the path.
pub fn UpstreamFile::blob(self : UpstreamFile) -> String {
  self.blob
}

///|
/// The text, for a document this build carries; `None` for code it only
/// tracks (TypeScript, Lean, test corpora).
pub fn UpstreamFile::text(self : UpstreamFile) -> String? {
  self.text
}

///|
/// Every tracked path, sorted as `git ls-tree` sorts them.
pub fn files() -> FixedArray[UpstreamFile] {
  upstream_files
}

///|
/// The tracked file at `path`.
pub fn file(path : String) -> UpstreamFile? {
  for f in upstream_files {
    if f.path == path {
      return Some(f)
    }
  }
  None
}

///|
/// One upstream skill: a `SKILL.md`, the directory it heads, and what its
/// front matter says.
pub struct Skill {
  name : String
  path : String
  description : String
  body : String
}

///|
/// The skill's name, as its front matter gives it: the help topic.
pub fn Skill::name(self : Skill) -> String {
  self.name
}

///|
/// The upstream path of its `SKILL.md`.
pub fn Skill::path(self : Skill) -> String {
  self.path
}

///|
/// Its front matter's `description`, unquoted and unfolded.
pub fn Skill::description(self : Skill) -> String {
  self.description
}

///|
/// The text after its front matter.
pub fn Skill::body(self : Skill) -> String {
  self.body
}

///|
/// Its directory, with a trailing `/`: every tracked path under it is its
/// supporting material.
pub fn Skill::dir(self : Skill) -> String {
  let cut = self.path.length() - "SKILL.md".length()
  self.path[:cut].to_owned()
}

///|
/// The tracked paths under the skill's directory but its `SKILL.md`, in
/// tree order.
pub fn Skill::supporting(self : Skill) -> Array[UpstreamFile] {
  let dir = self.dir()
  upstream_files
  .iter()
  .filter(f => f.path.has_prefix(dir) && f.path != self.path)
  .collect()
}

///|
/// Every upstream skill: each tracked path ending in `SKILL.md`, in tree
/// order.
pub fn skills() -> Array[Skill] {
  let out = []
  for f in upstream_files {
    if (f.path == "SKILL.md" || f.path.has_suffix("/SKILL.md")) &&
      f.text is Some(text) {
      out.push(parse_skill(f.path, text))
    }
  }
  out
}

///|
/// The skill named `name`.
pub fn skill(name : String) -> Skill? {
  for s in skills() {
    if s.name == name {
      return Some(s)
    }
  }
  None
}

///|
/// A skill from its `SKILL.md`: the `name` and `description` of its front
/// matter (the directory's name where it has none), and the text after it.
pub fn parse_skill(path : String, text : String) -> Skill {
  let lines = text.split("\n").map(l => l.to_owned()).collect()
  let dir_name = match path.rev_find("/") {
    Some(slash) => {
      let parent = path[:slash].to_owned()
      match parent.rev_find("/") {
        Some(p) => parent[p + 1:].to_owned()
        None => parent
      }
    }
    None => path
  }
  guard lines.length() > 0 && lines[0] == "---" else {
    return { name: dir_name, path, description: "", body: text, }
  }
  let mut end = -1
  for i in 1..<lines.length() {
    if lines[i] == "---" {
      end = i
      break
    }
  }
  guard end > 0 else {
    return { name: dir_name, path, description: "", body: text, }
  }
  let front = lines[1:end].to_owned()
  let name = match front_value(front, "name") {
    Some(name) if name != "" => name
    _ => dir_name
  }
  let description = front_value(front, "description").unwrap_or("")
  let body = lines[end + 1:]
    .to_owned()
    .join("\n")
    .trim_start(chars="\n")
    .to_owned()
  { name, path, description, body, }
}

///|
/// The value of `key` in YAML front matter: plain, quoted, or a folded or
/// literal block, its lines joined by spaces.
fn front_value(front : Array[String], key : String) -> String? {
  let prefix = key + ":"
  for i, line in front {
    guard line.has_prefix(prefix) else { continue }
    let value = line[prefix.length():].trim(chars=" ").to_owned()
    if value == ">" || value == ">-" || value == "|" || value == "|-" {
      let parts = []
      for j in (i + 1)..<front.length() {
        let next = front[j]
        guard next.has_prefix(" ") else { break }
        parts.push(next.trim(chars=" ").to_owned())
      }
      return Some(parts.join(" "))
    }
    if value.has_prefix("\"") && value.has_suffix("\"") && value.length() >= 2 {
      return Some(unescape_double(value[1:value.length() - 1]))
    }
    if value.has_prefix("'") && value.has_suffix("'") && value.length() >= 2 {
      return Some(
        value[1:value.length() - 1].to_owned().replace_all(old="''", new="'"),
      )
    }
    return Some(value)
  }
  None
}

///|
/// A YAML double-quoted scalar's text, its `\"` and `\\` read.
fn unescape_double(s : StringView) -> String {
  let out = StringBuilder()
  let mut escaped = false
  for c in s {
    if escaped {
      out.write_char(c)
      escaped = false
    } else if c == '\\' {
      escaped = true
    } else {
      out.write_char(c)
    }
  }
  out.to_string()
}
