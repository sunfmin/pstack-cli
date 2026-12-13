///|
/// One token of JSONC: a punctuation mark, a string or a bare literal, by
/// its first and past-last character. Blanks and comments are no token.
priv struct Token {
  kind : Char
  start : Int32
  end : Int32
}

///|
/// The tokens of JSONC `chars`: `{ } [ ] : ,` as themselves, `"` for a
/// string, `a` for a literal (number, `true`, `false`, `null`).
fn tokens(chars : Array[Char]) -> Array[Token] raise Bad {
  let out = []
  let n = chars.length()
  let mut i = 0
  while i < n {
    let c = chars[i]
    if c == ' ' || c == '\t' || c == '\n' || c == '\r' {
      i += 1
    } else if c == '/' && i + 1 < n && chars[i + 1] == '/' {
      while i < n && chars[i] != '\n' {
        i += 1
      }
    } else if c == '/' && i + 1 < n && chars[i + 1] == '*' {
      i += 2
      while i + 1 < n && !(chars[i] == '*' && chars[i + 1] == '/') {
        i += 1
      }
      if i + 1 >= n {
        raise Bad("a `/*` comment is never closed")
      }
      i += 2
    } else if c == '{' ||
      c == '}' ||
      c == '[' ||
      c == ']' ||
      c == ':' ||
      c == ',' {
      out.push({ kind: c, start: i, end: i + 1, })
      i += 1
    } else if c == '"' {
      let start = i
      i += 1
      while i < n && chars[i] != '"' {
        if chars[i] == '\\' {
          i += 1
        }
        i += 1
      }
      if i >= n {
        raise Bad("a string is never closed")
      }
      i += 1
      out.push({ kind: '"', start, end: i, })
    } else {
      let start = i
      while i < n && !" \t\n\r{}[]:,/\"".contains_char(chars[i]) {
        i += 1
      }
      out.push({ kind: 'a', start, end: i, })
    }
  }
  out
}

///|
/// The token past the value that starts at `at`.
fn skip(toks : Array[Token], at : Int32) -> Int32 raise Bad {
  guard at < toks.length() else { raise Bad("a value is missing at the end") }
  match toks[at].kind {
    '{' | '[' => {
      let mut depth = 0
      let mut i = at
      while i < toks.length() {
        match toks[i].kind {
          '{' | '[' => depth += 1
          '}' | ']' => {
            depth -= 1
            if depth == 0 {
              return i + 1
            }
          }
          _ => ()
        }
        i += 1
      }
      raise Bad("a `{` or `[` is never closed")
    }
    '"' | 'a' => at + 1
    _ => raise Bad("a value is missing")
  }
}

///|
/// The members of the object whose `{` is token `open`: each key and the
/// token its value starts at.
fn members(
  chars : Array[Char],
  toks : Array[Token],
  open : Int32,
) -> Array[(String, Int32)] raise Bad {
  let out = []
  let mut i = open + 1
  while i < toks.length() && toks[i].kind != '}' {
    if toks[i].kind == ',' {
      i += 1
      continue
    }
    guard toks[i].kind == '"' &&
      i + 2 < toks.length() &&
      toks[i + 1].kind == ':' else {
      raise Bad("an object member is not `\"key\": value`")
    }
    let raw = String::from_array(chars[toks[i].start:toks[i].end].to_owned())
    let parsed = Some(@json.parse(raw)) catch { _ => None }
    guard parsed is Some(String(key)) else {
      raise Bad("the key \{raw} is no JSON string")
    }
    out.push((key, i + 2))
    i = skip(toks, i + 2)
  }
  out
}

///|
/// What merging `plugins.pstack.enabled: true` into a settings file does:
/// the text after, and whether it changed.
#derive(Eq, Debug)
pub(all) struct Merge {
  after : String
  changed : Bool
}

///|
/// The settings `before` (JSON or JSONC; empty for a file not there) with
/// `plugins.pstack.enabled` true, as setup-benny asks: each other setting,
/// plugin, comment and trailing comma kept as it was, only the one key
/// inserted or its value replaced. Raises `Bad` for text that is not
/// JSONC, a top level or `plugins` or `plugins.pstack` that is not an
/// object, or a result that does not parse back with the key true.
pub fn enable_pstack(before : String) -> Merge raise Bad {
  let chars = before.iter().collect()
  let toks = tokens(chars)
  let after = if toks.is_empty() {
    "{\n\t\"plugins\": {\n\t\t\"pstack\": { \"enabled\": true }\n\t}\n}\n"
  } else {
    if toks[0].kind != '{' || skip(toks, 0) != toks.length() {
      raise Bad("the settings are not one JSON object")
    }
    let splice = fn(at : Int32, end : Int32, text : String) {
      String::from_array(chars[:at]) + text + String::from_array(chars[end:])
    }
    let insert = fn(
      open : Int32,
      entries : Array[(String, Int32)],
      text : String,
    ) {
      let at = toks[open].end
      splice(at, at, if entries.is_empty() { text } else { text + "," })
    }
    let top = members(chars, toks, 0)
    match top.search_by(m => m.0 == "plugins") {
      None =>
        insert(0, top, "\n\t\"plugins\": { \"pstack\": { \"enabled\": true } }")
      Some(p) => {
        let open = top[p].1
        if toks[open].kind != '{' {
          raise Bad("`plugins` is not an object")
        }
        let plugins = members(chars, toks, open)
        match plugins.search_by(m => m.0 == "pstack") {
          None => insert(open, plugins, " \"pstack\": { \"enabled\": true }")
          Some(q) => {
            let open = plugins[q].1
            if toks[open].kind != '{' {
              raise Bad("`plugins.pstack` is not an object")
            }
            let pstack = members(chars, toks, open)
            match pstack.search_by(m => m.0 == "enabled") {
              None => insert(open, pstack, " \"enabled\": true")
              Some(e) => {
                let v = pstack[e].1
                let end = toks[skip(toks, v) - 1].end
                splice(toks[v].start, end, "true")
              }
            }
          }
        }
      }
    }
  }
  if !(lookup(strict(after), "plugins.pstack.enabled") is Some(True)) {
    raise Bad("the merged settings do not hold `plugins.pstack.enabled: true`")
  }
  { after, changed: after != before, }
}

///|
/// JSONC `text` as JSON: its comments and trailing commas dropped, then
/// parsed. Raises `Bad` when it does not parse.
pub fn strict(text : String) -> Json raise Bad {
  let chars = text.iter().collect()
  let toks = tokens(chars)
  let out = StringBuilder()
  for i, t in toks {
    if t.kind == ',' &&
      i + 1 < toks.length() &&
      (toks[i + 1].kind == '}' || toks[i + 1].kind == ']') {
      continue
    }
    out.write_string(String::from_array(chars[t.start:t.end]))
    out.write_char(' ')
  }
  @json.parse(out.to_string()) catch {
    e => raise Bad("not JSON once comments are dropped: \{e}")
  }
}
