///|
/// Model checkers, provers and verifiers a formal verification skill runs,
/// as maintain-formal-verification-skill names them and their kin.
pub let verifiers : FixedArray[String] = [
  "tlc", "apalache", "tla+", "tlaplus", "lean", "kani", "dafny", "coq", "isabelle",
  "alloy", "z3", "cbmc", "prusti", "creusot", "verus", "flux", "spin", "nusmv", "cvc5",
  "why3", "fstar",
]

///|
/// Each verifier `text` names as a word, lowercase, once.
pub fn verifiers_in(text : String) -> Array[String] {
  let out = []
  let word = StringBuilder()
  let flush = fn() {
    let w = word.to_string().to_lower()
    word.reset()
    if verifiers.contains(w) && !out.contains(w) {
      out.push(w)
    }
  }
  for c in text {
    if (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '+' {
      word.write_char(c)
    } else {
      flush()
    }
  }
  flush()
  out
}

///|
/// Whether `token` reads as a commit id: 7 to 40 hex digits, a digit and a
/// letter among them.
fn is_commit(token : String) -> Bool {
  token.length() >= 7 &&
  token.length() <= 40 &&
  token.iter().all(c => (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')) &&
  token.iter().any(c => c >= '0' && c <= '9') &&
  token.iter().any(c => c >= 'a' && c <= 'f')
}

///|
/// The sync commit a formal verification skill records: the first commit id
/// on a line that says `sync`.
pub fn sync_commit(text : String) -> String? {
  for line in lines_of(text) {
    if !line.to_lower().contains("sync") {
      continue
    }
    let token = StringBuilder()
    for c in line + " " {
      if (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') {
        token.write_char(c)
      } else {
        let t = token.to_string()
        token.reset()
        if is_commit(t) {
          return Some(t)
        }
      }
    }
  }
  None
}

///|
/// Whether `text` keeps a coverage record: a line that says `coverage`.
pub fn has_coverage(text : String) -> Bool {
  text.to_lower().contains("coverage")
}

///|
/// create-formal-verification-skill's record check: a coverage record, and
/// a sync commit (`resolves` says whether it names a commit; `None` when it
/// could not be asked).
pub fn formal(text : String, resolves : Bool?) -> Array[Finding] {
  let out = []
  if !has_coverage(text) {
    out.push({
      file: "SKILL.md",
      finding: "no coverage record: which files and functions each check covers",
      fix: "add a coverage section naming them",
    })
  }
  match sync_commit(text) {
    None =>
      out.push({
        file: "SKILL.md",
        finding: "no sync commit: the commit at which the verification was last confirmed",
        fix: "record it on a line such as `Sync commit: <sha>`",
      })
    Some(sha) =>
      if resolves == Some(false) {
        out.push({
          file: "SKILL.md",
          finding: "the sync commit `\{sha}` is no commit of this repository",
          fix: "record a commit `git cat-file -e <sha>^{commit}` finds",
        })
      }
  }
  out
}

///|
/// What an evidence location holds against what it must: each `expect`
/// glob matched by a file (its path relative to the location, or its name)
/// that is not empty. `files` are each path and size.
pub fn evidence(
  files : Array[(String, Int64)],
  expect : Array[String],
) -> Array[Finding] {
  let out = []
  if files.length() == 0 {
    out.push({
      file: ".",
      finding: "the location holds no file",
      fix: "capture the evidence again; a cleanup must leave it",
    })
  }
  for f in files {
    if f.1 == 0L {
      out.push({
        file: f.0,
        finding: "the file is empty",
        fix: "capture it again",
      })
    }
  }
  for e in expect {
    let name = fn(path : String) {
      match path.rev_find("/") {
        Some(i) => path[i + 1:].to_owned()
        None => path
      }
    }
    if !files.iter().any(f => glob(e, f.0) || glob(e, name(f.0))) {
      out.push({
        file: e,
        finding: "no file matches `\{e}`",
        fix: "capture it, at the location the skill names",
      })
    }
  }
  out
}
