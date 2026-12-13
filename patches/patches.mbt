///|
/// Each file a `git diff` touches, by its path after the change, with its
/// patch normalized as `git patch-id` reads one: no `index` line, hunk
/// headers without line numbers, no whitespace.
pub fn per_file(diff : String) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  let mut path = ""
  let body = StringBuilder()
  let flush = fn(path : String) {
    if path != "" {
      out[path] = body.to_string()
    }
    body.reset()
  }
  for line in diff.split("\n") {
    let line = line.to_owned()
    if line.strip_prefix("diff --git ") is Some(rest) {
      flush(path)
      path = match rest.rev_find(" b/") {
        Some(i) => rest[i + 3:].to_owned()
        None => rest.to_owned()
      }
      continue
    }
    // every line of a diff has a prefix: an empty one is the text's end
    if line.has_prefix("index ") || line == "" {
      continue
    }
    let kept = if line.has_prefix("@@") { "@@" } else { line }
    for c in kept {
      if c != ' ' && c != '\t' && c != '\r' {
        body.write_char(c)
      }
    }
    body.write_char('\n')
  }
  flush(path)
  out
}

///|
/// The paths whose normalized patch differs between `a` and `b`, or that
/// only one of them touches, in lexical order.
pub fn differing(
  a : Map[String, String],
  b : Map[String, String],
) -> Array[String] {
  let out = []
  for path, patch in a {
    if b.get(path) != Some(patch) {
      out.push(path)
    }
  }
  for path, _ in b {
    if !a.contains(path) {
      out.push(path)
    }
  }
  out.sort_by(lexical)
  out
}

///|
/// `git diff --numstat`'s rows: the path, lines added and deleted; a
/// binary file's counts are -1.
pub fn numstat(text : String) -> Array[(String, Int32, Int32)] {
  let out = []
  for line in text.split("\n") {
    let cols = line.split("\t").map(c => c.to_owned()).collect()
    if cols.length() < 3 {
      continue
    }
    let n = fn(s : String) { @string.parse_int(s) catch { _ => -1 } }
    out.push((cols[2:].to_owned().join("\t"), n(cols[0]), n(cols[1])))
  }
  out
}

///|
/// `git log --format=%H%x09%s`'s commits: each oid and subject.
pub fn commits(text : String) -> Array[(String, String)] {
  let out = []
  for line in text.split("\n") {
    guard line.find("\t") is Some(i) else { continue }
    out.push((line[:i].to_owned(), line[i + 1:].to_owned()))
  }
  out
}

///|
/// `a` against `b` letter by letter, as `git` orders paths; a `String`'s own
/// `compare` puts the shorter first.
fn lexical(a : String, b : String) -> Int32 {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  for i in 0..<n {
    if a[i] != b[i] {
      return a[i].compare(b[i])
    }
  }
  a.length().compare(b.length())
}
