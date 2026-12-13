///|
/// One thing wrong in a skill's files, and the line that fixes it.
#derive(Eq, Debug, ToJson)
pub(all) struct Finding {
  file : String
  finding : String
  fix : String
}

///|
/// A SKILL.md's frontmatter: whether it has one, and each top-level key with
/// its value, `None` for a value that is not one scalar (a list or a map).
#derive(Eq, Debug)
pub(all) struct Front {
  present : Bool
  fields : FixedArray[(String, String?)]
}

///|
/// The value of `key`: `Some(None)` when it is there but not one scalar.
pub fn Front::get(self : Front, key : String) -> String?? {
  for f in self.fields {
    if f.0 == key {
      return Some(f.1)
    }
  }
  None
}

///|
/// `text` split into lines, each without its line end.
fn lines_of(text : String) -> Array[String] {
  text.split("\n").map(l => l.trim_end(chars="\r").to_owned()).collect()
}

///|
/// `value` without the quotes YAML allows around a scalar.
fn unquote(value : String) -> String {
  if value.length() >= 2 &&
    (
      (value.has_prefix("\"") && value.has_suffix("\"")) ||
      (value.has_prefix("'") && value.has_suffix("'"))
    ) {
    value[1:value.length() - 1].to_owned()
  } else {
    value
  }
}

///|
/// Reads SKILL.md's YAML frontmatter as setup checks need it: each
/// top-level `key: value`; a `>` or `|` block, or a plain value continued on
/// indented lines, is one scalar; a key whose indented lines are a list or
/// a map is not.
pub fn front(text : String) -> Front {
  let lines = lines_of(text)
  if lines.length() == 0 || lines[0] != "---" {
    return { present: false, fields: [], }
  }
  let mut end = 1
  while end < lines.length() && lines[end] != "---" {
    end += 1
  }
  if end >= lines.length() {
    return { present: false, fields: [], }
  }
  let fields : Array[(String, String?)] = []
  let mut i = 1
  while i < end {
    let line = lines[i]
    i += 1
    if line == "" || line.has_prefix(" ") || line.has_prefix("#") {
      continue
    }
    guard line.find(":") is Some(at) else { continue }
    let key = line[:at].trim(chars=" ").to_owned()
    let value = line[at + 1:].trim(chars=" ").to_owned()
    let more = []
    while i < end && (lines[i].has_prefix(" ") || lines[i] == "") {
      more.push(lines[i].trim(chars=" ").to_owned())
      i += 1
    }
    let more = more.filter(m => m != "")
    let block = value.has_prefix(">") || value.has_prefix("|")
    let nested = more.iter().any(m => m.has_prefix("- ") || m == "-") ||
      (value == "" && more.iter().any(m => m.contains(": ")))
    let scalar = if nested {
      None
    } else if block {
      Some(more.join(" "))
    } else {
      Some(([unquote(value)] + more).join(" ").trim(chars=" ").to_owned())
    }
    fields.push((key, scalar))
  }
  { present: true, fields: FixedArray::from_array(fields), }
}

///|
/// The relative links in markdown `text`, outside fenced code: each
/// `[label](target)` whose target is not a URL, a mail address or an
/// anchor, its own anchor taken off.
pub fn links(text : String) -> Array[String] {
  let out = []
  for line in prose_lines(text) {
    let mut rest = line
    while rest.find("](") is Some(at) {
      let after = rest[at + 2:].to_owned()
      let stop = match after.find(")") {
        Some(s) => s
        None => break
      }
      let target = after[:stop].trim(chars=" ").to_owned()
      let target = match target.find(" ") {
        Some(sp) => target[:sp].to_owned()
        None => target
      }
      let target = match target.find("#") {
        Some(h) => target[:h].to_owned()
        None => target
      }
      if target != "" &&
        !target.contains("://") &&
        !target.has_prefix("mailto:") &&
        !target.has_prefix("<") {
        out.push(target)
      }
      rest = after[stop + 1:].to_owned()
    }
  }
  out
}

///|
/// The lines of `text` outside fenced code blocks.
fn prose_lines(text : String) -> Array[String] {
  let out = []
  let mut fenced = false
  for line in lines_of(text) {
    let t = line.trim(chars=" ").to_owned()
    if t.has_prefix("```") || t.has_prefix("~~~") {
      fenced = !fenced
      continue
    }
    if !fenced {
      out.push(line)
    }
  }
  out
}

///|
/// `line` with each inline code span blanked.
fn without_code(line : String) -> String {
  let out = StringBuilder()
  let mut code = false
  for c in line {
    if c == '`' {
      code = !code
    } else if !code {
      out.write_char(c)
    }
  }
  out.to_string()
}

///|
/// The inline code spans of `line`, each trimmed.
fn spans(line : String) -> Array[String] {
  let out = []
  let parts = line.split("`").map(p => p.trim(chars=" ").to_owned()).collect()
  let mut i = 1
  while i < parts.length() - 1 {
    out.push(parts[i])
    i += 2
  }
  out
}

///|
/// HTML elements a skill may write, never a placeholder.
let html : FixedArray[String] = [
  "br", "details", "summary", "kbd", "sub", "sup", "img", "a", "p", "div", "span",
  "code", "pre", "b", "i", "em", "strong", "table", "tr", "td", "th",
]

///|
/// Words a draft leaves for later.
let markers : FixedArray[String] = ["TODO", "TBD", "FIXME", "XXX"]

///|
/// Each placeholder left in markdown `text`, outside fenced code: a
/// `<word …>` that is no HTML element or link, and `TODO`, `TBD`, `FIXME`,
/// `XXX`. With `in_code`, an inline code span that is all one `<…>`
/// counts too, as a template that puts each placeholder in backticks asks;
/// a `<…>` inside a longer span is a command's parameter, as in `run <x>`.
pub fn placeholders(text : String, in_code~ : Bool) -> Array[String] {
  let out = []
  for line in prose_lines(text) {
    let line = if in_code {
      without_code(line) +
      " " +
      spans(line).filter(s => s.has_prefix("<") && s.has_suffix(">")).join(" ")
    } else {
      without_code(line)
    }
    let mut rest = line
    while rest.find("<") is Some(at) {
      let after = rest[at + 1:].to_owned()
      guard after.find(">") is Some(stop) else { break }
      let inside = after[:stop].to_owned()
      let word = inside.trim_start(chars="/").to_owned()
      let first = word.split(" ").next().map(w => w.to_owned()).unwrap_or("")
      if inside != "" &&
        (
          (inside[0] >= 'a' && inside[0] <= 'z') ||
          (inside[0] >= 'A' && inside[0] <= 'Z')
        ) &&
        !html.contains(first.to_lower()) &&
        !inside.contains("://") &&
        !inside.contains("=") &&
        !out.contains("<\{inside}>") {
        out.push("<\{inside}>")
      }
      rest = after[stop + 1:].to_owned()
    }
    for word in line.split(" ") {
      let w = word.trim(chars=".,:;()*_").to_owned()
      if markers.contains(w) && !out.contains(w) {
        out.push(w)
      }
    }
  }
  out
}

///|
/// What setup checks of a skill's SKILL.md: a frontmatter with a `name` and
/// a `description` that is one scalar, `disable-model-invocation` set on a
/// `-mode` skill (automate-me's default), and each relative link that does
/// not resolve: `f` is its frontmatter, `links` its relative links, and `exists`
/// answers a link's path relative to the skill.
pub fn check(
  dir_name : String,
  f : Front,
  links : Array[String],
  exists : (String) -> Bool,
) -> Array[Finding] {
  let out = []
  let at = "SKILL.md"
  if !f.present {
    out.push({
      file: at,
      finding: "no YAML frontmatter: the skill never registers",
      fix: "open SKILL.md with `---`, `name: \{dir_name}`, `description: …`, `---`",
    })
  } else {
    match f.get("name") {
      Some(Some(n)) if n != "" => ()
      _ =>
        out.push({
          file: at,
          finding: "the frontmatter has no `name`",
          fix: "add `name: \{dir_name}`",
        })
    }
    match f.get("description") {
      Some(Some(d)) if d != "" => ()
      Some(Some(_)) | None =>
        out.push({
          file: at,
          finding: "the frontmatter has no `description`",
          fix: "add a `description` that says what the skill does and when to use it",
        })
      Some(None) =>
        out.push({
          file: at,
          finding: "`description` is not one YAML scalar",
          fix: "write it as one string, or a `>` block",
        })
    }
    if dir_name.has_suffix("-mode") {
      match f.get("disable-model-invocation") {
        Some(Some("true")) | Some(Some("false")) => ()
        _ =>
          out.push({
            file: at,
            finding: "a `-mode` skill without `disable-model-invocation`",
            fix: "add `disable-model-invocation: true`, or `false` only when the user wants the mode on every turn",
          })
      }
    }
  }
  for link in links {
    if !exists(link) {
      out.push({
        file: at,
        finding: "the link `\{link}` resolves to nothing",
        fix: "point it at a file that exists, relative to the skill",
      })
    }
  }
  out
}

///|
/// A file the skill ships and runs: under `scripts/` or `bin/`, or one that
/// starts with `#!`.
pub fn is_helper(rel : String, first_line : String) -> Bool {
  rel.has_prefix("scripts/") ||
  rel.has_prefix("bin/") ||
  first_line.has_prefix("#!")
}

///|
/// create-verification-skill's helpers rule: each helper (its path relative
/// to the skill, and whether it can be run) is executable, and SKILL.md
/// shows its invocation, naming it.
pub fn helpers(body : String, found : Array[(String, Bool)]) -> Array[Finding] {
  let out = []
  for h in found {
    let name = base_name(h.0)
    if !h.1 {
      out.push({
        file: h.0,
        finding: "the helper is not executable",
        fix: "chmod +x \{h.0}",
      })
    }
    if !body.contains(name) {
      out.push({
        file: h.0,
        finding: "SKILL.md never shows how to run `\{name}`",
        fix: "show its invocation in the skill body",
      })
    }
  }
  out
}

///|
/// Whether `name` matches `pattern`, where `*` stands for any run of
/// characters and `?` for one.
pub fn glob(pattern : String, name : String) -> Bool {
  let p = pattern.to_array()
  let n = name.to_array()
  let mut pi = 0
  let mut ni = 0
  let mut star = -1
  let mut mark = 0
  while ni < n.length() {
    if pi < p.length() && (p[pi] == '?' || p[pi] == n[ni]) {
      pi += 1
      ni += 1
    } else if pi < p.length() && p[pi] == '*' {
      star = pi
      mark = ni
      pi += 1
    } else if star >= 0 {
      pi = star + 1
      mark += 1
      ni = mark
    } else {
      return false
    }
  }
  while pi < p.length() && p[pi] == '*' {
    pi += 1
  }
  pi == p.length()
}

///|
/// The last part of `path`, after its last `/`.
pub fn base_name(path : String) -> String {
  match path.rev_find("/") {
    Some(i) => path[i + 1:].to_owned()
    None => path
  }
}
