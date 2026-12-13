///|
/// One row of a log, by its line counted from 1, its six cells named.
#derive(Eq, Debug, ToJson)
pub(all) struct Row {
  line : Int32
  ts : String
  phase : String
  decision : String
  why : String
  evidence : String
  result : String
}

///|
/// The rows of a log's text that have six cells, in order; the header, a
/// stray header and a row of other than six cells (`check` names it) left
/// out.
pub fn rows(text : String) -> Array[Row] {
  let out = []
  for i, line in text.split("\n").collect() {
    let line = line.to_owned()
    if i == 0 || line == header || line == "" {
      continue
    }
    let c = line.split("\t").map(c => c.to_owned()).collect()
    if c.length() != columns {
      continue
    }
    out.push({
      line: i + 1,
      ts: c[0],
      phase: c[1],
      decision: c[2],
      why: c[3],
      evidence: c[4],
      result: c[5],
    })
  }
  out
}

///|
/// The rows from line `first` to line `last`, the ends kept.
fn between(rows : Array[Row], first : Int32, last : Int32) -> Array[Row] {
  rows.filter(r => r.line >= first && r.line <= last)
}

///|
/// What `decision runs` answers of a log for one run, `who`: the runs whose
/// `start` row's evidence names it, and the stretch of rows this run did not
/// write that its next `start` row names.
#derive(Eq, Debug)
pub(all) struct Mine {
  /// The runs `who` owns: each from one of its `start` rows to the row before
  /// the next run's.
  owned : Array[Run]
  /// The rows since this run's last row, written by others: what its next
  /// `start` row names; every row when it owns none; `None` when there are
  /// none.
  since : Run?
}

///|
/// The runs of `runs` that `who` owns, and the stretch since its last row.
/// A run is `who`'s when its `start` evidence contains `who`, whole.
pub fn mine(runs : FixedArray[Run], rows : Array[Row], who : String) -> Mine {
  let owned = runs.iter().filter(r => who != "" && r.by.contains(who)).collect()
  let after = match owned.last() {
    Some(r) => r.last_line
    None => 0
  }
  let rest = rows.filter(r => r.line > after)
  let since = match (rest.get(0), rest.last()) {
    (Some(a), Some(b)) =>
      Some({
        first_line: a.line,
        last_line: b.line,
        first_ts: a.ts,
        last_ts: b.ts,
        by: "",
      })
    _ => None
  }
  { owned, since, }
}

///|
/// The text a `start` row's decision gives for the rows this run did not
/// write: their `ts` range and lines.
pub fn start_text(since : Run) -> String {
  "picked up after rows \{since.first_line}-\{since.last_line} (\{since.first_ts} to \{since.last_ts}) written by other runs"
}

///|
/// The last `n` rows of `rows`, or all of them when there are fewer.
pub fn last_rows(rows : Array[Row], n : Int32) -> Array[Row] {
  if n <= 0 {
    []
  } else if rows.length() <= n {
    rows
  } else {
    rows[rows.length() - n:].to_owned()
  }
}

///|
/// The rows `runs` cover, each run's stretch.
pub fn rows_of(rows : Array[Row], runs : Array[Run]) -> Array[Row] {
  let out = []
  for r in runs {
    out.append(between(rows, r.first_line, r.last_line))
  }
  out
}

///|
/// What an evidence pointer is, by its shape: what can be resolved on this
/// machine, and what cannot.
#derive(Eq, Debug)
pub(all) enum Pointer {
  /// A commit: 7 to 40 hex digits, with or without `commit ` before them.
  Commit(String)
  /// A file and a line in it, `path:line`.
  FileLine(String, Int32)
  /// A path: a word with a `/` or a `.` in it.
  Path(String)
  /// What cannot be resolved here: a PR, an issue, a URL, a phrase.
  Other(String)
}

///|
/// The kind of a pointer, as the answer names it.
pub fn Pointer::kind(self : Pointer) -> String {
  match self {
    Commit(_) => "commit"
    FileLine(_, _) => "file_line"
    Path(_) => "path"
    Other(_) => "other"
  }
}

///|
/// An evidence cell's pointers: its pieces between `,` and `;`, each
/// trimmed and sorted by shape. An empty cell has none.
pub fn pointers(evidence : String) -> Array[(String, Pointer)] {
  let out = []
  for piece in evidence.split(",").flat_map(p => p.split(";")) {
    let text = piece.trim(chars=" ").to_owned()
    if text != "" {
      out.push((text, pointer(text)))
    }
  }
  out
}

///|
/// One piece of evidence, sorted by shape.
pub fn pointer(text : String) -> Pointer {
  let bare = match text.strip_prefix("commit ") {
    Some(rest) => rest.trim(chars=" ").to_owned()
    None => text
  }
  if is_sha(bare) {
    return Commit(bare)
  }
  if text.contains(" ") || text.contains("://") || text.has_prefix("#") {
    return Other(text)
  }
  if text.rev_find(":") is Some(i) && i > 0 {
    let line = text[i + 1:].to_owned()
    let n = @string.parse_int(line) catch { _ => -1 }
    if n > 0 {
      return FileLine(text[:i].to_owned(), n)
    }
  }
  if text.contains("/") || text.contains(".") {
    Path(text)
  } else {
    Other(text)
  }
}

///|
/// Whether `text` is 7 to 40 hex digits, lowercase: an abbreviated or full
/// commit id.
fn is_sha(text : String) -> Bool {
  text.length() >= 7 &&
  text.length() <= 40 &&
  text.iter().all(c => (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'))
}

///|
/// Whether a file of `text` reaches line `n`.
pub fn has_line(text : String, n : Int32) -> Bool {
  let lines = text.split("\n").count()
  let lines = if text.has_suffix("\n") { lines - 1 } else { lines }
  n >= 1 && n <= lines
}

///|
/// How many of a log's last rows `decision runs` answers, unless `--last`
/// says otherwise.
pub let default_last : Int32 = 5
