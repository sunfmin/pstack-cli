///|
/// The files under test, as an inventory lists them: `{"files": [{"path":
/// "AGENTS.md", "bytes": 120}, …]}`, or a list of paths; each path relative
/// to the repository's root.
pub fn inventory(json : Json) -> Result[Array[String], String] {
  let items = match json {
    Array(items) => items
    Object(o) if o.get("files") is Some(Array(items)) => items
    _ =>
      return Err(
        "an inventory is `{\"files\": [{\"path\": …}]}` or a list of paths",
      )
  }
  let out = []
  for item in items {
    match item {
      String(p) => out.push(p)
      Object(o) if o.get("path") is Some(String(p)) => out.push(p)
      _ => return Err("an inventory entry is a path or `{\"path\": …}`")
    }
  }
  if out.is_empty() {
    return Err("the inventory lists no file")
  }
  Ok(out)
}

///|
/// Whether `text` names the file `file`: it ends `text`, or is followed by
/// what ends a word, and begins one or follows a `/`.
fn names(text : String, file : String) -> Bool {
  let mut from = 0
  while from <= text.length() - file.length() {
    guard text[from:].to_owned().find(file) is Some(at) else { return false }
    let start = from + at
    let end = start + file.length()
    let before_ok = start == 0 ||
      " /'\"=:(".contains_char(text[start - 1].to_int().unsafe_to_char())
    let after_ok = end == text.length() ||
      " '\";|)&:,\n".contains_char(text[end].to_int().unsafe_to_char())
    if before_ok && after_ok {
      return true
    }
    from = start + 1
  }
  false
}

///|
/// The files of `inventory` a run's tool calls opened: a call whose path
/// names one, or a command that does. What sat in the system prompt is no
/// call, so it never counts.
pub fn opened(
  actions : FixedArray[@transcripts.Action],
  inventory : Array[String],
) -> Array[String] {
  inventory.filter(file => {
    actions
    .iter()
    .any(a => {
      a.kind == "tool_call" &&
      (
        (a.path is Some(p) && names(p, file)) ||
        (a.command is Some(c) && names(c, file))
      )
    })
  })
}

///|
/// What a run read that it must not: git history, another branch, or
/// another run's directory.
#derive(Eq, Debug, ToJson)
pub(all) struct Leak {
  record : Int32
  name : String
  what : String
  why : String
}

///|
/// The git subcommands that read history or other branches.
let history : Array[String] = [
  "log", "show", "reflog", "blame", "branch", "checkout", "switch", "worktree", "stash",
  "cat-file", "rev-list", "for-each-ref", "ls-tree",
]

///|
/// The git subcommand of `command` that reads history, when it runs one:
/// the word after `git`, its `-C <dir>` and `-c <k=v>` skipped.
pub fn git_history(command : String) -> String? {
  let words = command
    .split(" ")
    .map(w => w.trim(chars="'\"();&|").to_owned())
    .filter(w => w != "")
    .collect()
  for i, w in words {
    guard w == "git" || w.has_suffix("/git") else { continue }
    let mut j = i + 1
    while j < words.length() && words[j].has_prefix("-") {
      j += if words[j] == "-C" || words[j] == "-c" { 2 } else { 1 }
    }
    if j < words.length() && history.contains(words[j]) {
      return Some("git \{words[j]}")
    }
  }
  None
}

///|
/// Each leak in a run's actions: a command that reads git history or
/// another branch, and a call whose path or command names one of `others`,
/// the other runs' directories.
pub fn leaks(
  actions : FixedArray[@transcripts.Action],
  others : Array[String],
) -> Array[Leak] {
  let out = []
  for a in actions {
    guard a.kind == "tool_call" else { continue }
    if a.command is Some(c) && git_history(c) is Some(git) {
      out.push({
        record: a.record,
        name: a.name,
        what: a.text,
        why: "`\{git}` reads git history or another branch",
      })
      continue
    }
    for dir in others {
      let hit = (a.path is Some(p) && p.has_prefix(dir + "/")) ||
        (a.command is Some(c) && c.contains(dir + "/"))
      if hit {
        out.push({
          record: a.record,
          name: a.name,
          what: a.text,
          why: "reads `\{dir}`, another run's directory",
        })
        break
      }
    }
  }
  out
}

///|
/// What `eval` is asked: one of its verbs. Each field a verb does not take
/// is empty.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Ask {
  verb : String
  /// `opens`: the directory of the runs' transcripts, and the workspace
  /// they must belong to.
  transcripts : String
  inventory : String
  workspace : String
  /// `blind`: the runs' directory, where the blinded copy goes, the words
  /// to strip besides each run's name (comma-separated), and the shuffle's
  /// seed.
  runs : String
  out : String
  strip : String
  seed : String
  /// `blind-check`: the candidate's directory and its prompt.
  dir : String
  prompt : String
  /// `scorecard`: the recorded scores and the pre-registered rule.
  scores : String
  rule : String
  write : Bool
}
