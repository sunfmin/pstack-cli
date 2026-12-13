///|
/// The directories each harness reads its rules and skills from, relative
/// to the root: every file under one is agent-facing.
pub let harness_dirs : Array[String] = [
  ".cursor/rules", ".cursor/skills", ".claude/rules", ".claude/skills", ".agents/skills",
]

///|
/// The files every harness reads at a root or any directory below it.
pub let root_files : Array[String] = ["AGENTS.md", "CLAUDE.md"]

///|
/// Whether `path`, relative to the root, is an agent-facing file: an
/// `AGENTS.md` or `CLAUDE.md` at any depth, or a file under a harness's
/// rules or skills directory at the root.
pub fn agent_facing(path : String) -> Bool {
  let name = match path.rev_find("/") {
    Some(i) => path[i + 1:].to_owned()
    None => path
  }
  root_files.contains(name) ||
  harness_dirs.iter().any(d => path.has_prefix(d + "/"))
}

///|
/// One file of an inventory: its path and size, and with `--against` its
/// size before.
#derive(Eq, Debug)
pub(all) struct Sized {
  path : String
  bytes : Int64
}

///|
/// The inventory's answer: each file's bytes and the total; with `before`,
/// the sizes an earlier answer recorded, each file's before, after and
/// delta (a file gone has after 0, a file new before 0).
pub fn inventory(files : Array[Sized], before : Array[Sized]?) -> Json {
  let mut total = 0L
  for f in files {
    total += f.bytes
  }
  let rows = files.map(f => {
    Json::object({ "path": Json::string(f.path), "bytes": num(f.bytes) })
  })
  let out : Map[String, Json] = {
    "files": Json::array(rows),
    "total": num(total),
  }
  guard before is Some(before) else { return Json::object(out) }
  let paths = []
  for f in before {
    if !paths.contains(f.path) {
      paths.push(f.path)
    }
  }
  for f in files {
    if !paths.contains(f.path) {
      paths.push(f.path)
    }
  }
  paths.sort()
  let size = fn(list : Array[Sized], p : String) {
    match list.iter().find_first(f => f.path == p) {
      Some(f) => f.bytes
      None => 0L
    }
  }
  let mut was = 0L
  for f in before {
    was += f.bytes
  }
  out["against"] = Json::object({
    "files": Json::array(
      paths.map(p => {
        let b = size(before, p)
        let a = size(files, p)
        Json::object({
          "path": Json::string(p),
          "before": num(b),
          "after": num(a),
          "delta": num(a - b),
        })
      }),
    ),
    "before": num(was),
    "after": num(total),
    "delta": num(total - was),
  })
  Json::object(out)
}

///|
fn num(n : Int64) -> Json {
  Json::number(n.to_double())
}

///|
/// The files an earlier inventory's answer records, its `files`; none when
/// it is no such answer.
pub fn recorded(json : Json) -> Array[Sized]? {
  guard json is Object(o) && o.get("files") is Some(Array(rows)) else {
    return None
  }
  let out = []
  for r in rows {
    guard r is Object(r) &&
      r.get("path") is Some(String(path)) &&
      r.get("bytes") is Some(Number(bytes, ..)) else {
      return None
    }
    out.push({ path, bytes: bytes.to_int64(), })
  }
  Some(out)
}
