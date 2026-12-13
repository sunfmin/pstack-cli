///|
/// The separator of the fields of one commit `history` asks `git log` for,
/// and of the commits.
pub let field : String = "\u{1f}"

///|
/// The format `history` passes to `git log --format`: hash, date, subject,
/// body, each commit ended by a record separator.
pub let log_format : String = "%H%x1f%as%x1f%s%x1f%b%x1e"

///|
/// One commit of the log: its hash, date, subject, and the pull request its
/// subject names (`(#12)`, `Merge pull request #12`), 0 for none, and its
/// body.
#derive(Eq, Debug)
pub(all) struct Commit {
  sha : String
  date : String
  subject : String
  pr : Int32
  body : String
}

///|
/// The commits `git log --format=<log_format>` printed, in its order.
pub fn commits(log : String) -> Array[Commit] {
  let out = []
  for raw in log.split("\u{1e}") {
    let rec = raw.to_owned().trim(chars="\n").to_owned()
    let parts = rec.split(field).map(s => s.to_owned()).collect()
    if parts.length() < 4 {
      continue
    }
    out.push({
      sha: parts[0],
      date: parts[1],
      subject: parts[2],
      pr: pr_of(parts[2]),
      body: parts[3:].to_owned().join(field),
    })
  }
  out
}

///|
/// The pull request a subject names: `(#12)` at its end, or `Merge pull
/// request #12`; 0 for none.
pub fn pr_of(subject : String) -> Int32 {
  let at = if subject.has_prefix("Merge pull request #") {
    Some(20)
  } else {
    match subject.rev_find("(#") {
      Some(i) if subject.has_suffix(")") => Some(i + 2)
      _ => None
    }
  }
  guard at is Some(start) else { return 0 }
  let digits = StringBuilder()
  for c in subject[start:] {
    if c >= '0' && c <= '9' {
      digits.write_char(c)
    } else {
      break
    }
  }
  int(digits.to_string())
}

///|
/// A commit that undoes or amends another: the one that does it, what kind
/// (`revert`, `fixup`, `squash`, `amend`), and the commit it names, empty
/// when that commit is not in the log read.
#derive(Eq, Debug, ToJson)
pub(all) struct Pair {
  sha : String
  subject : String
  kind : String
  target : String
  target_subject : String
}

///|
/// Each revert in `commits` paired with the commit its body names ("This
/// reverts commit <sha>."), and each `fixup!`, `squash!` or `amend!` with
/// the commit whose subject it repeats.
pub fn pairs(commits : Array[Commit]) -> Array[Pair] {
  let out = []
  for c in commits {
    if c.subject.has_prefix("Revert \"") {
      let target = match c.body.find("This reverts commit ") {
        Some(i) => {
          let rest = c.body[i + 20:].to_owned()
          let sha = StringBuilder()
          for ch in rest {
            if is_word(ch) {
              sha.write_char(ch)
            } else {
              break
            }
          }
          sha.to_string()
        }
        None => ""
      }
      let found = commits
        .iter()
        .find_first(t => t.sha == target && target != "")
      out.push({
        sha: c.sha,
        subject: c.subject,
        kind: "revert",
        target,
        target_subject: match found {
          Some(t) => t.subject
          None => ""
        },
      })
      continue
    }
    for kind in ["fixup", "squash", "amend"] {
      let prefix = kind + "! "
      if c.subject.has_prefix(prefix) {
        let wanted = c.subject[prefix.length():].to_owned()
        let found = commits
          .iter()
          .find_first(t => t.sha != c.sha && t.subject == wanted)
        out.push({
          sha: c.sha,
          subject: c.subject,
          kind,
          target: match found {
            Some(t) => t.sha
            None => ""
          },
          target_subject: wanted,
        })
        break
      }
    }
  }
  out
}
