///|
/// The most characters of one run's output an answer keeps: its end, where
/// a failure prints.
pub let max_output : Int32 = 4000

///|
/// The seconds a run may take, unless `--timeout` says otherwise.
pub let default_timeout : Int32 = 600

///|
/// `output`'s last `max_output` characters, `…` marking a cut.
pub fn tail(output : String) -> String {
  if output.length() <= max_output {
    output
  } else {
    "…" + output[output.length() - max_output:].to_owned()
  }
}

///|
/// One finding to rerun: its title, the worktree it ran in, the exact
/// command, and the output the adversary reported.
#derive(Eq, Debug)
pub(all) struct Finding {
  title : String
  worktree : String
  command : String
  reported : String
}

///|
/// The findings a findings file holds: a list, or an object holding one
/// under `findings`, each with `command` and `worktree`, and `title` and
/// `output` when it has them; or why it holds none, naming each bad entry.
pub fn findings(json : Json) -> Result[Array[Finding], String] {
  let items = match json {
    Array(items) => items
    Object(o) =>
      match o.get("findings") {
        Some(Array(items)) => items
        _ => return Err("an object with no `findings` list")
      }
    _ => return Err("neither a list nor an object with `findings`")
  }
  let out = []
  let bad = []
  for i, item in items {
    guard item is Object(o) &&
      o.get("command") is Some(String(command)) &&
      o.get("worktree") is Some(String(worktree)) &&
      command != "" &&
      worktree != "" else {
      bad.push(i.to_string())
      continue
    }
    let text = fn(key : String) {
      match o.get(key) {
        Some(String(s)) => s
        _ => ""
      }
    }
    out.push({
      title: text("title"),
      worktree,
      command,
      reported: text("output"),
    })
  }
  if bad.length() > 0 {
    return Err(
      "entries \{bad.join(", ")} lack a `command` or a `worktree`, each a nonempty string",
    )
  }
  Ok(out)
}

///|
/// Whether a fresh output says what the reported one did: equal once each
/// line's trailing blanks and the ends' blank lines are taken off.
pub fn same(fresh : String, reported : String) -> Bool {
  let norm = fn(s : String) {
    s
    .split("\n")
    .map(l => l.trim_end(chars=" \t\r").to_owned())
    .collect()
    .join("\n")
    .trim(chars="\n")
    .to_owned()
  }
  norm(fresh) == norm(reported)
}

///|
/// How a tree changed between two snapshots, each its files' paths and
/// digests: the files whose digest changed, the files added, the files
/// removed, each sorted.
#derive(Eq, Debug, ToJson)
pub(all) struct TreeDiff {
  changed : FixedArray[String]
  added : FixedArray[String]
  removed : FixedArray[String]
}

///|
/// How `after` differs from `before`.
pub fn tree_diff(
  before : Array[(String, String)],
  after : Array[(String, String)],
) -> TreeDiff {
  let b = Map::from_array(before)
  let a = Map::from_array(after)
  let changed = []
  let added = []
  let removed = []
  for p, d in a {
    match b.get(p) {
      Some(was) => if was != d { changed.push(p) }
      None => added.push(p)
    }
  }
  for p, _ in b {
    if !a.contains(p) {
      removed.push(p)
    }
  }
  changed.sort()
  added.sort()
  removed.sort()
  {
    changed: FixedArray::from_array(changed),
    added: FixedArray::from_array(added),
    removed: FixedArray::from_array(removed),
  }
}

///|
/// Whether a tree diff changed nothing.
pub fn TreeDiff::none(self : TreeDiff) -> Bool {
  self.changed.length() + self.added.length() + self.removed.length() == 0
}
