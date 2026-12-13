///|
/// One line of TypeScript split: its code with every string's and comment's
/// contents blanked (quotes kept), and its comments' text.
#derive(Eq, Debug)
pub(all) struct Split {
  code : String
  comment : String
}

///|
/// `text`'s lines, split into code and comment. Strings, template literals
/// and block comments may run across lines.
pub fn split(text : String) -> Array[Split] {
  let out = []
  let code = StringBuilder()
  let comment = StringBuilder()
  let mut state = 0 // 0 code, 1 '…', 2 "…", 3 `…`, 4 /* */
  let cs = text.to_array()
  let mut i = 0
  while i < cs.length() {
    let c = cs[i]
    let next = if i + 1 < cs.length() { cs[i + 1] } else { '\u{0}' }
    if c == '\n' {
      out.push({ code: code.to_string(), comment: comment.to_string(), })
      code.reset()
      comment.reset()
      if state == 1 || state == 2 {
        state = 0
      }
      i += 1
      continue
    }
    match state {
      0 =>
        if c == '/' && next == '/' {
          while i < cs.length() && cs[i] != '\n' {
            comment.write_char(cs[i])
            i += 1
          }
          continue
        } else if c == '/' && next == '*' {
          state = 4
          comment.write_string("/*")
          i += 2
          continue
        } else if c == '\'' {
          state = 1
          code.write_char(c)
        } else if c == '"' {
          state = 2
          code.write_char(c)
        } else if c == '`' {
          state = 3
          code.write_char(c)
        } else {
          code.write_char(c)
        }
      4 =>
        if c == '*' && next == '/' {
          state = 0
          comment.write_string("*/")
          i += 2
          continue
        } else {
          comment.write_char(c)
        }
      _ => {
        let quote = match state {
          1 => '\''
          2 => '"'
          _ => '`'
        }
        if c == '\\' {
          code.write_string("  ")
          i += 2
          continue
        }
        if c == quote {
          state = 0
          code.write_char(c)
        } else {
          code.write_char(' ')
        }
      }
    }
    i += 1
  }
  out.push({ code: code.to_string(), comment: comment.to_string(), })
  out
}

///|
/// One tell: its kind, its line, and the line's text.
#derive(Eq, Debug, ToJson)
pub(all) struct Tell {
  kind : String
  line : Int32
  text : String
}

///|
/// Whether `path` is a test, where `console.log` is no shipped code.
pub fn is_test_path(path : String) -> Bool {
  path.contains(".test.") ||
  path.contains(".spec.") ||
  path.contains("__tests__/") ||
  path.has_prefix("test/") ||
  path.contains("/test/")
}

///|
fn word_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_' ||
  c == '$'
}

///|
/// The start of each whole word `w` in `cs`.
fn word_at(cs : Array[Char], w : String) -> Array[Int32] {
  let wc = w.to_array()
  let out = []
  let mut i = 0
  while i + wc.length() <= cs.length() {
    let mut ok = true
    for k in 0..<wc.length() {
      if cs[i + k] != wc[k] {
        ok = false
        break
      }
    }
    if ok &&
      (i == 0 || !word_char(cs[i - 1])) &&
      (i + wc.length() == cs.length() || !word_char(cs[i + wc.length()])) {
      out.push(i)
    }
    i += 1
  }
  out
}

///|
/// The first character at or after `i` that is no blank; NUL past the end.
fn next_solid(cs : Array[Char], i : Int32) -> Char {
  let mut j = i
  while j < cs.length() && (cs[j] == ' ' || cs[j] == '\t') {
    j += 1
  }
  if j < cs.length() {
    cs[j]
  } else {
    '\u{0}'
  }
}

///|
/// The last character before `i` that is no blank; NUL before the start.
fn prev_solid(cs : Array[Char], i : Int32) -> Char {
  let mut j = i - 1
  while j >= 0 && (cs[j] == ' ' || cs[j] == '\t') {
    j -= 1
  }
  if j >= 0 {
    cs[j]
  } else {
    '\u{0}'
  }
}

///|
/// The tells in one TypeScript file: each `as` cast but `as const` (an
/// import's or export's rename aside), each non-null `!`, each `any` in a
/// type, each `@ts-ignore`, `@ts-expect-error` or `@ts-nocheck`, and each
/// `console.log` outside a test.
pub fn tells(path : String, text : String) -> Array[Tell] {
  let out = []
  let lines = text.split("\n").map(s => s.to_owned()).collect()
  let mut in_import = false
  for i, s in split(text) {
    let n = i + 1
    let original = lines.get(i).unwrap_or("").trim(chars=" \t").to_owned()
    let add = fn(kind : String) { out.push({ kind, line: n, text: original, }) }
    let t = s.code.trim(chars=" \t").to_owned()
    let renaming = in_import ||
      t.has_prefix("import ") ||
      t.has_prefix("export {") ||
      t.has_prefix("export *")
    if (t.has_prefix("import ") || t.has_prefix("export {")) &&
      t.contains("{") &&
      !t.contains("}") {
      in_import = true
    } else if in_import && t.contains("}") {
      in_import = false
    }
    let cs = s.code.to_array()
    if !renaming {
      for at in word_at(cs, "as") {
        let rest = String::from_array(cs[at + 2:].to_owned())
          .trim(chars=" ")
          .to_owned()
        if rest != "" &&
          !rest.has_prefix("const") &&
          prev_solid(cs, at) != '\u{0}' {
          add("as-cast")
        }
      }
    }
    for j, c in cs {
      if c == '!' &&
        j > 0 &&
        (word_char(cs[j - 1]) || cs[j - 1] == ')' || cs[j - 1] == ']') {
        let after = if j + 1 < cs.length() { cs[j + 1] } else { '\u{0}' }
        if after != '=' {
          add("non-null")
        }
      }
    }
    for at in word_at(cs, "any") {
      let before = prev_solid(cs, at)
      let as_before = at >= 3 &&
        word_at(cs[:at].to_owned(), "as")
        .iter()
        .any(k => {
          String::from_array(cs[k + 2:at].to_owned()).trim(chars=" ") == ""
        })
      if [':', '<', ',', '|', '&'].contains(before) || as_before {
        add("any")
      }
    }
    for m in ["@ts-ignore", "@ts-expect-error", "@ts-nocheck"] {
      if s.comment.contains(m) {
        add("ts-suppression")
      }
    }
    if !is_test_path(path) {
      let code = s.code
      match code.find("console.log") {
        Some(at) if next_solid(cs, at + 11) == '(' => add("console-log")
        _ => ()
      }
    }
  }
  out
}

///|
/// One switch whose default arm puts no value in a `never`: its line, its
/// case labels, and whether it has a `default` at all.
#derive(Eq, Debug, ToJson)
pub(all) struct Switch {
  line : Int32
  cases : Int32
  default : String
}

///|
/// Each switch in `text` whose every case label is a literal or a member
/// (`"a"`, `1`, `Kind.A`), as a union's are, and whose default arm is
/// missing or holds no `never`. Whether the discriminant is a union stays
/// with the agent: no types are read.
pub fn unexhaustive(text : String) -> Array[Switch] {
  let parts = split(text)
  let code = parts.map(p => p.code).join("\n").to_array()
  let line_of = fn(at : Int32) {
    let mut n = 1
    for k in 0..<at {
      if code[k] == '\n' {
        n += 1
      }
    }
    n
  }
  let out = []
  for at in word_at(code, "switch") {
    let mut j = at + 6
    while j < code.length() && code[j] != '{' {
      j += 1
    }
    let open = j
    let mut depth = 0
    let mut close = open
    for k = open; k < code.length(); k = k + 1 {
      if code[k] == '{' {
        depth += 1
      } else if code[k] == '}' {
        depth -= 1
        if depth == 0 {
          close = k
          break
        }
      }
    }
    if close <= open {
      continue
    }
    let body = code[open + 1:close].to_owned()
    // the arms at the switch's own depth
    let mut d = 0
    let labels = []
    let mut default_at = -1
    for k, c in body {
      if c == '{' {
        d += 1
      } else if c == '}' {
        d -= 1
      }
      if d != 0 {
        continue
      }
      let starts = k == 0 || !word_char(body[k - 1])
      let rest = String::from_array(
        body[k:if k + 8 < body.length() { k + 8 } else { body.length() }].to_owned(),
      )
      if starts &&
        rest.has_prefix("case") &&
        (k + 4 >= body.length() || !word_char(body[k + 4])) {
        let mut e = k + 4
        while e < body.length() && body[e] != ':' {
          e += 1
        }
        labels.push(
          String::from_array(body[k + 4:e].to_owned())
          .trim(chars=" \t\n")
          .to_owned(),
        )
      } else if starts && rest.has_prefix("default") {
        default_at = k
      }
    }
    if labels.length() == 0 || !labels.iter().all(literal_label) {
      continue
    }
    let default = if default_at < 0 {
      "missing"
    } else {
      let arm = String::from_array(body[default_at:].to_owned())
      if arm.contains("never") {
        ""
      } else {
        "without never"
      }
    }
    if default != "" {
      out.push({ line: line_of(at), cases: labels.length(), default, })
    }
  }
  out
}

///|
/// Whether a case label is a literal or a member, as a union's labels are.
fn literal_label(label : String) -> Bool {
  if label.has_prefix("'") || label.has_prefix("\"") || label.has_prefix("`") {
    return true
  }
  let cs = label.to_array()
  cs.length() > 0 &&
  cs.iter().all(c => word_char(c) || c == '.' || c == '-') &&
  ((cs[0] >= '0' && cs[0] <= '9') || cs[0] == '-' || label.contains("."))
}
