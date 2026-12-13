///|
/// One place a symbol is named: its file, line, text, and whether the file
/// is `code`, a `test` or a `doc`.
#derive(Eq, Debug, ToJson)
pub(all) struct Ref {
  path : String
  line : Int32
  text : String
  kind : String
}

///|
/// Whether `path` is a test, a document or code, by its name.
pub fn kind_of(path : String) -> String {
  let p = path.to_lower()
  if p.contains("test") || p.contains("spec") || p.contains("__tests__") {
    "test"
  } else if p.has_suffix(".md") ||
    p.has_suffix(".mdx") ||
    p.has_suffix(".rst") ||
    p.has_suffix(".txt") ||
    p.has_suffix(".adoc") ||
    p.has_prefix("docs/") ||
    p.contains("/docs/") {
    "doc"
  } else {
    "code"
  }
}

///|
/// The places `git grep -z -n` printed: `path\0line\0text` a line.
pub fn refs(grep : String) -> Array[Ref] {
  let out = []
  for raw in grep.split("\n") {
    let parts = raw.split("\u{0}").map(s => s.to_owned()).collect()
    if parts.length() < 3 {
      continue
    }
    let text = parts[2:].to_owned().join("\u{0}")
    out.push({
      path: parts[0],
      line: int(parts[1]),
      text: text.trim(chars=" \t").to_owned(),
      kind: kind_of(parts[0]),
    })
  }
  out
}
