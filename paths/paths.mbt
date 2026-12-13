///|
/// Whether `path`, relative and `/`-separated, matches `glob`: `*` any run
/// of characters but `/`, `?` one character but `/`, `**` a whole segment
/// that matches any number of segments, none included, and `{a,b}` either
/// alternative. A glob with no `/` matches a path's last segment at any
/// depth, as a shell's `**/` would.
pub fn matches(glob : String, path : String) -> Bool {
  let glob = if glob.has_prefix("./") { glob[2:].to_owned() } else { glob }
  let path = if path.has_prefix("./") { path[2:].to_owned() } else { path }
  for g in expand(glob) {
    let g = if g.contains("/") { g } else { "**/" + g }
    if segments(split(g), 0, split(path), 0) {
      return true
    }
  }
  false
}

///|
/// The directory every match of `glob` lies under: its segments before the
/// first with a wildcard; empty for the root.
pub fn stem(glob : String) -> String {
  let glob = if glob.has_prefix("./") { glob[2:].to_owned() } else { glob }
  if !glob.contains("/") {
    return ""
  }
  let out = []
  for s in split(glob) {
    if s.contains("*") || s.contains("?") || s.contains("{") {
      break
    }
    out.push(s)
  }
  if out.length() == split(glob).length() {
    let _ = out.pop()
  }
  out.join("/")
}

///|
fn split(text : String) -> Array[String] {
  text.split("/").map(s => s.to_owned()).filter(s => s != "").collect()
}

///|
/// `glob` with each `{a,b}` expanded: every alternative it names.
fn expand(glob : String) -> Array[String] {
  guard glob.find("{") is Some(open) else { return [glob] }
  guard glob[open:].to_owned().find("}") is Some(len) else { return [glob] }
  let close = open + len
  let head = glob[:open].to_owned()
  let tail = glob[close + 1:].to_owned()
  let out = []
  for alt in glob[open + 1:close].split(",") {
    out.append(expand(head + alt.to_owned() + tail))
  }
  out
}

///|
fn segments(
  g : Array[String],
  gi : Int32,
  p : Array[String],
  pi : Int32,
) -> Bool {
  if gi == g.length() {
    return pi == p.length()
  }
  if g[gi] == "**" {
    for k = pi; k <= p.length(); k = k + 1 {
      if segments(g, gi + 1, p, k) {
        return true
      }
    }
    return false
  }
  pi < p.length() &&
  segment(g[gi].to_array(), 0, p[pi].to_array(), 0) &&
  segments(g, gi + 1, p, pi + 1)
}

///|
fn segment(g : Array[Char], gi : Int32, s : Array[Char], si : Int32) -> Bool {
  if gi == g.length() {
    return si == s.length()
  }
  match g[gi] {
    '*' => {
      for k = si; k <= s.length(); k = k + 1 {
        if segment(g, gi + 1, s, k) {
          return true
        }
      }
      false
    }
    '?' => si < s.length() && segment(g, gi + 1, s, si + 1)
    c => si < s.length() && s[si] == c && segment(g, gi + 1, s, si + 1)
  }
}
