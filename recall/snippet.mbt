///|
/// The longest snippet `recall search` answers, in characters, around its
/// match: the bound that keeps a transcript's bulk out of the answer.
pub let snippet_width : Int32 = 240

///|
/// The most snippets one session answers.
pub let max_snippets : Int32 = 5

///|
/// One place a transcript names the topic: the record's line number from 1,
/// who wrote it where the record says, and the text around the match.
#derive(Eq, Debug, ToJson)
pub(all) struct Snippet {
  record : Int32
  role : String
  text : String
}

///|
/// What one transcript holds of the topic: its records read, the matches
/// found, and the first `max_snippets` of them, each at most
/// `snippet_width` characters long, `…` marking each cut. Lines that are
/// not JSON are counted, never read.
#derive(Eq, Debug)
pub(all) struct Scan {
  records : Int32
  malformed : Int32
  matches : Int32
  snippets : FixedArray[Snippet]
}

///|
/// Scans a transcript's `lines` for `topic`, case ignored; an empty topic
/// matches no record and the scan only counts them.
pub fn scan(lines : Array[String], topic : String) -> Scan {
  let needle = topic.to_lower()
  let snippets = []
  let mut records = 0
  let mut malformed = 0
  let mut matches = 0
  for i, line in lines {
    if line.trim(chars=" \t\r").length() == 0 {
      continue
    }
    records += 1
    let json = @json.parse(line) catch {
      _ => {
        malformed += 1
        continue
      }
    }
    if needle.length() == 0 {
      continue
    }
    let texts = []
    collect_text(json, texts)
    for text in texts {
      match text.to_lower().find(needle) {
        Some(at) => {
          matches += 1
          if snippets.length() < max_snippets {
            snippets.push({
              record: i + 1,
              role: role_of(json),
              text: around(text, at, needle.length()),
            })
          }
          break
        }
        None => ()
      }
    }
  }
  { records, malformed, matches, snippets: FixedArray::from_array(snippets), }
}

///|
/// Every string a record holds, the keys that carry no conversation aside
/// (the harness's own instructions, ids, signatures).
fn collect_text(json : Json, out : Array[String]) -> Unit {
  match json {
    String(s) => out.push(s)
    Array(items) =>
      for item in items {
        collect_text(item, out)
      }
    Object(fields) =>
      for key, value in fields {
        if !skipped_key(key) {
          collect_text(value, out)
        }
      }
    _ => ()
  }
}

///|
/// Keys whose values are not what anyone said.
fn skipped_key(key : String) -> Bool {
  match key {
    "base_instructions"
    | "instructions"
    | "id"
    | "session_id"
    | "sessionId"
    | "uuid"
    | "parentUuid"
    | "leafUuid"
    | "signature"
    | "encrypted_content"
    | "cwd"
    | "timestamp"
    | "type" => true
    _ => false
  }
}

///|
/// Who wrote a record, where it says: its `role` (Codex's under `payload`,
/// Claude Code's under `message`), else its `type`.
fn role_of(json : Json) -> String {
  guard json is Object(record) else { return "" }
  match record.get("payload") {
    Some(Object(p)) if p.get("role") is Some(String(role)) => return role
    _ => ()
  }
  match record.get("message") {
    Some(Object(m)) if m.get("role") is Some(String(role)) => return role
    _ => ()
  }
  match record.get("role") {
    Some(String(role)) => role
    _ =>
      match record.get("type") {
        Some(String(t)) => t
        _ => ""
      }
  }
}

///|
/// At most `snippet_width` characters of `text` around the match at `at`
/// of `length`, each line break a space, `…` where it was cut.
fn around(text : String, at : Int32, length : Int32) -> String {
  let chars = text.to_array()
  // `at` counts UTF-16 units; find the character it starts at.
  let mut units = 0
  let mut start_char = 0
  while start_char < chars.length() && units < at {
    units += chars[start_char].utf16_len()
    start_char += 1
  }
  let room = snippet_width - length
  let before = if room > 0 { room / 2 } else { 0 }
  let from = if start_char > before { start_char - before } else { 0 }
  let to = if from + snippet_width < chars.length() {
    from + snippet_width
  } else {
    chars.length()
  }
  let out = StringBuilder()
  if from > 0 {
    out.write_char('…')
  }
  for i in from..<to {
    let c = chars[i]
    out.write_char(if c == '\n' || c == '\r' || c == '\t' { ' ' } else { c })
  }
  if to < chars.length() {
    out.write_char('…')
  }
  out.to_string()
}
