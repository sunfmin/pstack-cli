///|
/// One row of an instruction file's rule table: its line, the rule, what
/// enforces it as the row says, each file or name it gives, and what of it
/// was not found.
#derive(Eq, Debug)
pub(all) struct RuleRow {
  line : Int32
  rule : String
  enforcer : String
  names : FixedArray[String]
}

///|
/// The cells of a Markdown table row; none for a line that is no row.
fn cells(line : String) -> Array[String]? {
  let t = line.trim(chars=" \t").to_owned()
  if !t.has_prefix("|") {
    return None
  }
  let inner = t.trim(chars="|").to_owned()
  Some(
    inner.split("|").map(c => c.to_owned().trim(chars=" ").to_owned()).collect(),
  )
}

///|
/// Whether `cells` are a table's separator row, `|---|:--|`.
fn separator(cells : Array[String]) -> Bool {
  cells
  .iter()
  .all(c => c != "" && c.to_array().iter().all(ch => ch == '-' || ch == ':'))
}

///|
/// The rows of every table in `text` whose header names a rule column
/// (`rule`) and an enforcer column (`enforced by`, `enforcer`, `check`,
/// `guard`); none when it has no such table.
pub fn rule_table(text : String) -> Array[RuleRow]? {
  let lines = text.split("\n").map(s => s.to_owned()).collect()
  let out = []
  let mut found = false
  let mut i = 0
  while i + 1 < lines.length() {
    guard cells(lines[i]) is Some(head) &&
      cells(lines[i + 1]) is Some(sep) &&
      separator(sep) else {
      i += 1
      continue
    }
    let lower = head.map(h => h.to_lower())
    let rule_col = lower.search_by(h => h.contains("rule"))
    let enf_col = lower.search_by(h => {
      h.contains("enforc") || h.contains("check") || h.contains("guard")
    })
    guard rule_col is Some(rc) && enf_col is Some(ec) && rc != ec else {
      i += 2
      continue
    }
    found = true
    let mut j = i + 2
    while j < lines.length() {
      guard cells(lines[j]) is Some(row) else { break }
      let enforcer = row.get(ec).unwrap_or("")
      out.push({
        line: j + 1,
        rule: row.get(rc).unwrap_or(""),
        enforcer,
        names: FixedArray::from_array(code_spans(enforcer)),
      })
      j += 1
    }
    i = j
  }
  if found {
    Some(out)
  } else {
    None
  }
}

///|
/// The code spans of `text`, in order.
pub fn code_spans(text : String) -> Array[String] {
  let parts = text.split("`").map(s => s.to_owned()).collect()
  let out = []
  for i, p in parts {
    if i % 2 == 1 && i < parts.length() - 1 && p != "" {
      out.push(p)
    }
  }
  out
}

///|
/// Whether an enforcer cell names nothing: empty, or a word that says none.
pub fn unenforced(cell : String) -> Bool {
  let c = cell.trim(chars=" *_").to_owned().to_lower()
  ["", "-", "—", "none", "n/a", "todo", "tbd", "nothing", "manual", "review"].contains(
    c,
  )
}

///|
/// Whether an enforcer's name is a path: it holds a `/`, or ends in a
/// file's extension.
pub fn is_path(name : String) -> Bool {
  if name.contains(" ") {
    return false
  }
  name.contains("/") ||
  (match name.rev_find(".") {
    Some(i) => i > 0 && i < name.length() - 1 && name.length() - i <= 6
    None => false
  })
}

///|
/// The markers of an inline exception to a check, as `rules check
/// --exceptions` finds them with `git grep -E`.
pub let exception_pattern : String = "eslint-disable|@ts-ignore|@ts-expect-error|@ts-nocheck|biome-ignore|oxlint-disable|noqa|nolint|pylint: ?disable|rubocop:disable|swiftlint:disable|NOSONAR|type: ?ignore|#\\[allow\\(|@SuppressWarnings|shellcheck disable"

///|
/// One inline exception: where, its text, and what it lacks: a `reason:`
/// (or the text after ` -- `), an `expires: YYYY-MM-DD` (or any such date),
/// an `approved-by:`; and whether its date is past.
#derive(Eq, Debug, ToJson)
pub(all) struct Exception {
  path : String
  line : Int32
  text : String
  lacks : FixedArray[String]
  expired : Bool
}

///|
/// `git grep -z -n`'s line read as an exception, judged against `today`
/// (`YYYY-MM-DD`).
pub fn exception(
  path : String,
  line : Int32,
  text : String,
  today : String,
) -> Exception {
  let lower = text.to_lower()
  let lacks = []
  let reason = lower.contains("reason:") ||
    lower.contains("because") ||
    (match text.find(" -- ") {
      Some(i) => text[i + 4:].trim(chars=" */>-").length() > 0
      None => false
    })
  if !reason {
    lacks.push("reason")
  }
  let date = date_in(text)
  if date == "" {
    lacks.push("expiry")
  }
  if !(lower.contains("approved-by:") || lower.contains("approved by")) {
    lacks.push("approver")
  }
  {
    path,
    line,
    text: text.trim(chars=" \t").to_owned(),
    lacks: FixedArray::from_array(lacks),
    expired: date != "" && date < today,
  }
}

///|
/// The first `YYYY-MM-DD` in `text`; empty for none.
pub fn date_in(text : String) -> String {
  let cs = text.to_array()
  let digit = fn(i : Int32) { i < cs.length() && cs[i] >= '0' && cs[i] <= '9' }
  for i in 0..<cs.length() {
    if digit(i) &&
      digit(i + 1) &&
      digit(i + 2) &&
      digit(i + 3) &&
      i + 4 < cs.length() &&
      cs[i + 4] == '-' &&
      digit(i + 5) &&
      digit(i + 6) &&
      i + 7 < cs.length() &&
      cs[i + 7] == '-' &&
      digit(i + 8) &&
      digit(i + 9) &&
      (i == 0 || !digit(i - 1)) &&
      !digit(i + 10) {
      return String::from_array(cs[i:i + 10].to_owned())
    }
  }
  ""
}
