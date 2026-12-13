///|
/// The fenced block's info string: a coverage record is the one block of a
/// verify skill's `SKILL.md` that opens with it.
pub let fence : String = "```pstack-cli-coverage"

///|
/// A verify skill's coverage record: the commit the check was last synced
/// to, the code it covers (files and function names), the verification's
/// own files outside the skill folder, and why the check is blocked, when it
/// is.
#derive(Eq, Debug, ToJson)
pub(all) struct Coverage {
  sync : String
  files : FixedArray[String]
  symbols : FixedArray[String]
  verification : FixedArray[String]
  blocked : String
}

///|
/// The record in `skill_md`, and where its block starts and ends (the
/// character after its closing fence's line); `None` when it has none.
fn find(skill_md : String) -> (Coverage, Int32, Int32)? {
  guard skill_md.find(fence + "\n") is Some(start) else { return None }
  let body_at = start + fence.length() + 1
  guard skill_md[body_at:].find("```") is Some(rel) else { return None }
  let body = skill_md[body_at:body_at + rel].to_owned()
  let mut end = body_at + rel + 3
  if end < skill_md.length() && skill_md[end] == '\n' {
    end += 1
  }
  let mut sync = ""
  let mut blocked = ""
  let files = []
  let symbols = []
  let verification = []
  for raw in body.split("\n") {
    let line = raw.trim(chars=" \t\r").to_owned()
    guard line.find(" ") is Some(sp) else { continue }
    let value = line[sp + 1:].trim(chars=" ").to_owned()
    match line[:sp] {
      "sync" => sync = value
      "file" => files.push(value)
      "symbol" => symbols.push(value)
      "verification" => verification.push(value)
      "blocked" => blocked = value
      _ => ()
    }
  }
  Some(
    (
      {
        sync,
        files: FixedArray::from_array(files),
        symbols: FixedArray::from_array(symbols),
        verification: FixedArray::from_array(verification),
        blocked,
      },
      start,
      end,
    ),
  )
}

///|
/// The coverage record `skill_md` holds; `None` when it holds none.
pub fn read(skill_md : String) -> Coverage? {
  find(skill_md).map(found => found.0)
}

///|
/// The record's three ordered lists, in the order its block writes them:
/// each with its block key and the `--record` flag that gives it.
fn Coverage::lists(
  self : Coverage,
) -> FixedArray[(String, String, FixedArray[String])] {
  [
    ("file", "--files", self.files),
    ("symbol", "--symbols", self.symbols),
    ("verification", "--verification", self.verification),
  ]
}

///|
/// The record as its block: one `<key> <value>` line each.
pub fn Coverage::block(self : Coverage) -> String {
  let out = StringBuilder()
  out.write_string(fence + "\n")
  if self.sync != "" {
    out.write_string("sync \{self.sync}\n")
  }
  for list in self.lists() {
    for value in list.2 {
      out.write_string("\{list.0} \{value}\n")
    }
  }
  if self.blocked != "" {
    out.write_string("blocked \{self.blocked}\n")
  }
  out.write_string("```\n")
  out.to_string()
}

///|
/// `skill_md` with `coverage` as its record: in place of the block it
/// holds, or at its end, under a heading, when it holds none.
pub fn write(skill_md : String, coverage : Coverage) -> String {
  match find(skill_md) {
    Some((_, start, end)) =>
      skill_md[:start].to_owned() + coverage.block() + skill_md[end:].to_owned()
    None => {
      let sep = if skill_md.has_suffix("\n") { "\n" } else { "\n\n" }
      skill_md + sep + intro + coverage.block()
    }
  }
}

///|
/// What heads a record `write` adds to a skill that had none; `remove` takes
/// it back with the block.
let intro : String = "## Coverage\n\nRecorded by `pstack-cli verify coverage`; `pstack-cli verify sync-diff` reads it.\n\n"

///|
/// `skill_md` without its record's block; unchanged when it holds none.
pub fn remove(skill_md : String) -> String {
  match find(skill_md) {
    Some((_, start, end)) => {
      let before = skill_md[:start].to_owned()
      let after = skill_md[end:].to_owned()
      if after == "" && before.has_suffix("\n" + intro) {
        before[:before.length() - intro.length() - 1].to_owned()
      } else {
        before + after
      }
    }
    None => skill_md
  }
}

///|
/// What `verify coverage --record` is given: each list replaces the old
/// one when given, and is kept from the old record otherwise (`clear`
/// empties those not given); `blocked` marks the check blocked, `unblock`
/// clears it.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Change {
  files : Array[String]
  symbols : Array[String]
  verification : Array[String]
  commit : String
  blocked : String
  unblock : Bool
  clear : Bool
}

///|
/// The record `change` makes of `old`, the commit resolved to `sync`; an
/// `Err` naming why when it would move the sync commit of a blocked check.
pub fn record(
  old : Coverage?,
  change : Change,
  sync : String,
) -> Result[Coverage, String] {
  let base = old.unwrap_or({
    sync: "",
    files: [],
    symbols: [],
    verification: [],
    blocked: "",
  })
  let pick = fn(given : Array[String], kept : FixedArray[String]) {
    if given.length() > 0 || change.clear {
      FixedArray::from_array(given)
    } else {
      kept
    }
  }
  let blocked = if change.unblock {
    ""
  } else if change.blocked != "" {
    change.blocked
  } else {
    base.blocked
  }
  if base.blocked != "" &&
    blocked != "" &&
    sync != "" &&
    base.sync != "" &&
    sync != base.sync {
    return Err(
      "the check is blocked (\{base.blocked}): its sync commit stays \{base.sync} until it runs",
    )
  }
  Ok({
    sync: if sync != "" {
      sync
    } else {
      base.sync
    },
    files: pick(change.files, base.files),
    symbols: pick(change.symbols, base.symbols),
    verification: pick(change.verification, base.verification),
    blocked,
  })
}

///|
/// The command that writes `old` back over a record `skill` holds: every
/// field given, the rest cleared; or the removal of the block when there was
/// none.
pub fn undo(binary : String, skill : String, old : Coverage?) -> String {
  let q = @decisions.shell_quote
  match old {
    None => "\{binary} verify coverage --skill \{q(skill)} --remove --write"
    Some(c) => {
      let words = [
        binary,
        "verify",
        "coverage",
        "--skill",
        q(skill),
        "--record",
        "--clear",
      ]
      for list in c.lists() {
        for value in list.2 {
          words.push(list.1)
          words.push(q(value))
        }
      }
      if c.sync != "" {
        words.push("--commit")
        words.push(q(c.sync))
      }
      if c.blocked != "" {
        words.push("--blocked")
        words.push(q(c.blocked))
      } else {
        words.push("--unblock")
      }
      words.push("--write")
      words.join(" ")
    }
  }
}

///|
/// Whether `path` lies at or under `owned`, both relative to the
/// repository's root.
fn under(path : String, owned : String) -> Bool {
  let owned = owned.trim_end(chars="/").to_owned()
  owned == "" || path == owned || path.has_prefix(owned + "/")
}

///|
/// Each changed path, sorted into those the verification owns (under one
/// of `owned`) and those outside it: product code a verification change
/// must not touch.
pub fn scope(
  changed : Array[String],
  owned : Array[String],
) -> (Array[String], Array[String]) {
  let inside = []
  let outside = []
  for p in changed {
    if p == "" {
      continue
    }
    if owned.iter().any(o => under(p, o)) {
      inside.push(p)
    } else {
      outside.push(p)
    }
  }
  (inside, outside)
}

///|
/// A covered file git saw renamed or copied since the sync commit.
#derive(Eq, Debug, ToJson)
pub(all) struct Moved {
  status : String
  from : String
  to : String
}

///|
/// The renames and copies of covered `files` in `git diff --name-status -M
/// -C` output.
pub fn moved(name_status : String, files : Array[String]) -> Array[Moved] {
  let out = []
  for line in name_status.split("\n") {
    let cells = line.split("\t").map(c => c.to_owned()).collect()
    if cells.length() == 3 &&
      (cells[0].has_prefix("R") || cells[0].has_prefix("C")) &&
      files.contains(cells[1]) {
      out.push({ status: cells[0], from: cells[1], to: cells[2], })
    }
  }
  out
}

///|
/// A covered function's name found outside the covered files.
#derive(Eq, Debug, ToJson)
pub(all) struct Found {
  symbol : String
  path : String
  line : Int32
}

///|
/// The hits of `git grep -n -w -F <symbol> <rev> --` outside the covered
/// `files` and the verification's `owned` paths: each
/// `<rev>:<path>:<line>:<text>` line.
pub fn found_outside(
  symbol : String,
  grep : String,
  rev : String,
  files : Array[String],
  owned : Array[String],
) -> Array[Found] {
  let out = []
  for line in grep.split("\n") {
    let line = line.to_owned()
    guard line.has_prefix(rev + ":") else { continue }
    let rest = line[rev.length() + 1:].to_owned()
    guard rest.find(":") is Some(c1) else { continue }
    let path = rest[:c1].to_owned()
    let after_path = rest[c1 + 1:].to_owned()
    guard after_path.find(":") is Some(c2) else { continue }
    let n = @string.parse_int(after_path[:c2]) catch { _ => continue }
    if !files.contains(path) && !owned.iter().any(o => under(path, o)) {
      out.push({ symbol, path, line: n, })
    }
  }
  out
}

///|
/// A commit in `git log --format=%H%x09%s` output.
#derive(Eq, Debug, ToJson)
pub(all) struct Commit {
  sha : String
  subject : String
}

///|
/// The commits of `git log --format=%H%x09%s` output, newest first.
pub fn commits(log : String) -> Array[Commit] {
  let out = []
  for line in log.split("\n") {
    let line = line.to_owned()
    match line.find("\t") {
      Some(tab) =>
        out.push({
          sha: line[:tab].to_owned(),
          subject: line[tab + 1:].to_owned(),
        })
      None => if line != "" { out.push({ sha: line, subject: "", }) }
    }
  }
  out
}

///|
/// What `verify` is asked: one of its verbs, on one skill folder, with the
/// arguments each takes (empty or false when not given).
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Ask {
  verb : String
  skill : String
  change : Change
  record : Bool
  remove : Bool
  to : String
  follow : Bool
  diff : String
  write : Bool
}

///|
/// Why `ask` cannot run, before anything is read; empty when it can.
pub fn Ask::usage(self : Ask) -> Array[String] {
  let out = []
  if self.skill == "" {
    out.push(
      "`verify \{self.verb}` takes `--skill <dir>`, the verify skill's folder",
    )
  }
  if self.verb == "scope" && !self.diff.contains("..") {
    out.push("`verify scope` takes `--diff <base>..<head>`")
  }
  if self.verb == "coverage" && self.record && self.remove {
    out.push("`--record` and `--remove` are two edits: give one")
  }
  if self.change.unblock && self.change.blocked != "" {
    out.push("`--blocked` and `--unblock` contradict each other: give one")
  }
  out
}
