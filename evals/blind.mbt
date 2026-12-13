///|
/// The words a candidate must never see, in a directory, a file's name or
/// content, or its prompt: poteto-mode's eval playbook's list.
pub let banned : Array[String] = [
  "eval", "test", "judge", "experiment", "rubric", "score", "compare", "benchmark",
  "candidate", "arena",
]

///|
/// One banned word found: where (`found_in` is `path`, `content` or
/// `prompt`), the file
/// and line (0 for a path), the word, and the text around it.
#derive(Eq, Debug, ToJson)
pub(all) struct Hit {
  found_in : String
  path : String
  line : Int32
  word : String
  text : String
}

///|
/// Whether `c` is an ASCII letter.
fn letter(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
}

///|
/// The banned words `text` holds, each where a word starts: at the start,
/// after what is not a letter, or at a capital after a small letter
/// (`myTest`). So `tests` and `test_data` hit, and `latest` and `contest`
/// do not.
pub fn banned_in(text : String) -> Array[String] {
  let chars = text.to_array()
  let lower = text.to_lower().to_array()
  let out = []
  for i in 0..<chars.length() {
    let starts = i == 0 ||
      !letter(chars[i - 1]) ||
      (
        chars[i] >= 'A' &&
        chars[i] <= 'Z' &&
        chars[i - 1] >= 'a' &&
        chars[i - 1] <= 'z'
      )
    guard starts && letter(chars[i]) else { continue }
    for w in banned {
      if out.contains(w) || i + w.length() > lower.length() {
        continue
      }
      let mut same = true
      for j in 0..<w.length() {
        if lower[i + j] != w.to_array()[j] {
          same = false
          break
        }
      }
      if same {
        out.push(w)
      }
    }
  }
  out
}

///|
/// Every hit in a candidate's directory: each path (`rel`, its directories
/// and name), each line of each text file in `files`, and each line of the
/// prompt.
pub fn blind_check(
  files : Array[(String, String?)],
  prompt : String?,
) -> Array[Hit] {
  let out = []
  for f in files {
    let (rel, text) = f
    for w in banned_in(rel) {
      out.push({ found_in: "path", path: rel, line: 0, word: w, text: rel, })
    }
    if text is Some(text) {
      lines_hits(text, "content", rel, out)
    }
  }
  if prompt is Some(p) {
    lines_hits(p, "prompt", "", out)
  }
  out
}

///|
/// The hits in `text`'s lines, pushed onto `out`.
fn lines_hits(
  text : String,
  found_in : String,
  path : String,
  out : Array[Hit],
) -> Unit {
  for i, line in text.split("\n").collect() {
    let line = line.to_owned()
    for w in banned_in(line) {
      out.push({
        found_in,
        path,
        line: i + 1,
        word: w,
        text: @transcripts.clip(line),
      })
    }
  }
}

///|
/// Whether `word` looks like a commit id: 7 to 40 hex digits, at least one
/// a letter and one a digit, so neither a number nor a word like `decade`.
pub fn sha_like(word : String) -> Bool {
  let n = word.length()
  n >= 7 &&
  n <= 40 &&
  word.iter().all(c => (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')) &&
  word.iter().any(c => c >= '0' && c <= '9') &&
  word.iter().any(c => c >= 'a' && c <= 'f')
}

///|
/// `text` cut into runs of ASCII letters and digits (`true`) and the text
/// between them (`false`), case kept: every piece in order.
pub fn pieces(text : String) -> Array[(Bool, String)] {
  let out = []
  let piece = StringBuilder()
  let mut in_word = false
  for c in text {
    let alnum = (c >= '0' && c <= '9') ||
      (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z')
    if alnum != in_word && piece.to_string() != "" {
      out.push((in_word, piece.to_string()))
      piece.reset()
    }
    in_word = alnum
    piece.write_char(c)
  }
  if piece.to_string() != "" {
    out.push((in_word, piece.to_string()))
  }
  out
}

///|
/// What blinding removed from one file.
#derive(Eq, Debug, ToJson)
pub(all) struct Blinded {
  text : String
  shas : Int32
  names : Int32
  notes : Int32
}

///|
/// Whether `line` is an agent's note or commit metadata a grader must not
/// see: a trailer (`Co-Authored-By:`, `Signed-off-by:`, any `*-by:`), a
/// patch's `From `, `From:`, `Date:`, `Author:`, `Commit:` or `Subject:`
/// header, or a generated-by line.
pub fn note_line(line : String) -> Bool {
  let t = line.trim(chars=" ").to_owned()
  let lower = t.to_lower()
  let colon = t.find(":")
  let trailer = match colon {
    Some(i) => {
      let key = lower[:i].to_owned()
      key.has_suffix("-by") && !key.contains(" ")
    }
    None => false
  }
  trailer ||
  (
    t.has_prefix("From ") &&
    t.split(" ").nth(1).map(w => sha_like(w.to_owned())).unwrap_or(false)
  ) ||
  [
    "from:", "date:", "author:", "commit:", "subject:", "authordate:", "commitdate:",
  ]
  .iter()
  .any(p => lower.has_prefix(p)) ||
  lower.contains("generated with") ||
  lower.contains("🤖")
}

///|
/// `text` blinded: each note line dropped, each commit-like word `<sha>`,
/// and each of `names` (the run's name, its branch, any word to strip)
/// `label`, the longest first.
pub fn blind(text : String, names : Array[String], label : String) -> Blinded {
  // the longest first, so a branch holding a run's name goes whole
  let names = names.copy()
  names.sort_by((a, b) => b.length().compare(a.length()))
  let mut shas = 0
  let mut name_hits = 0
  let mut notes = 0
  let kept = []
  for line in text.split("\n") {
    let line = line.to_owned()
    if note_line(line) {
      notes += 1
      continue
    }
    let out = StringBuilder()
    for p in pieces(line) {
      if p.0 && sha_like(p.1) {
        out.write_string("<sha>")
        shas += 1
      } else {
        out.write_string(p.1)
      }
    }
    let mut l = out.to_string()
    for n in names {
      if n != "" && l.contains(n) {
        name_hits += l.split(n).count() - 1
        l = l.replace_all(old=n, new=label)
      }
    }
    kept.push(l)
  }
  { text: kept.join("\n"), shas, names: name_hits, notes, }
}

///|
/// The runs in their blinded order, each with its label `run-<n>`: sorted
/// by the git blob id of `seed` and its name, so the order is shuffled yet
/// the same for the same seed.
pub fn labels(runs : Array[String], seed : String) -> Array[(String, String)] {
  let keyed = runs.map(r => (@digest.git_blob("\{seed}/\{r}"), r))
  keyed.sort_by((a, b) => a.0.compare(b.0))
  keyed.mapi((i, k) => ("run-\{i + 1}", k.1))
}
