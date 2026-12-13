///|
/// What `recall search` is asked: whose transcripts, which harnesses, how far
/// back, about what, and which sessions to leave out.
#derive(Eq, Debug)
pub(all) struct Query {
  workspace : String
  harnesses : FixedArray[Harness]
  days : Int32
  topic : String
  exclude : FixedArray[String]
  limit : Int32
}

///|
/// The most sessions a search answers, unless `--limit` says otherwise; past
/// it the answer says `truncated`, never quietly fewer.
pub let default_limit : Int32 = 20

///|
/// A transcript found under a harness's root, sorted before any of it but a
/// Codex first record is read.
#derive(Eq, Debug)
pub(all) struct Entry {
  harness : Harness
  path : String
  mtime_ms : Int64
  /// For Codex its first record's verdict; for the others, whose directory
  /// is the workspace's own, `Ours` with the file's name as its id.
  meta : CodexMeta
}

///|
/// Why transcripts found were not searched, by count: never their paths or
/// content, since another workspace's are not this search's to name.
#derive(Eq, Debug)
pub(all) struct Skipped {
  other_workspace : Int32
  outside_window : Int32
  subagent : Int32
  excluded : Int32
  malformed : Int32
}

///|
/// The transcripts to read, newest first, at most `limit`; what was left out
/// and why; and how many were in scope before the limit.
#derive(Eq, Debug)
pub(all) struct Plan {
  read : FixedArray[Candidate]
  skipped : Skipped
  in_scope : Int32
}

///|
/// Decides which entries a search reads: in the window, the workspace's own,
/// no subagent's, none excluded, newest first, the first `limit`.
pub fn plan(entries : Array[Entry], query : Query, now_ms : Int64) -> Plan {
  let window = match Window::new(query.days) {
    Some(w) => w
    None => { days: 1, }
  }
  let kept = []
  let mut other_workspace = 0
  let mut outside_window = 0
  let mut subagent = 0
  let mut excluded = 0
  let mut malformed = 0
  for e in entries {
    if !window.holds(e.mtime_ms, now_ms) {
      outside_window += 1
      continue
    }
    match e.meta {
      Elsewhere => other_workspace += 1
      Malformed => malformed += 1
      Subagent(..) => subagent += 1
      Ours(id~) =>
        if query.exclude.iter().any(x => x == id || stem(e.path) == x) {
          excluded += 1
        } else {
          kept.push({
            harness: e.harness,
            id,
            path: e.path,
            mtime_ms: e.mtime_ms,
          })
        }
    }
  }
  let sorted = newest_first(kept)
  let n = if sorted.length() > query.limit {
    query.limit
  } else {
    sorted.length()
  }
  {
    read: FixedArray::from_array(sorted[:n].to_owned()),
    skipped: { other_workspace, outside_window, subagent, excluded, malformed, },
    in_scope: sorted.length(),
  }
}

///|
/// A file's name without its directory and its `.jsonl`.
pub fn stem(path : String) -> String {
  let name = match path.rev_find("/") {
    Some(i) => path[i + 1:].to_owned()
    None => path
  }
  match name.strip_suffix(".jsonl") {
    Some(s) => s.to_owned()
    None => name
  }
}

///|
/// A harness's root, as the search found it.
#derive(Eq, Debug)
pub(all) struct Source {
  harness : Harness
  root : String
  present : Bool
}

///|
/// One session searched: where it is, when it last changed, and what it
/// holds of the topic.
#derive(Eq, Debug)
pub(all) struct Session {
  candidate : Candidate
  scan : Scan
}

///|
/// `recall search`'s answer.
#derive(Eq, Debug)
pub(all) struct Found {
  query : Query
  sources : FixedArray[Source]
  plan : Plan
  sessions : FixedArray[Session]
}

///|
pub impl ToJson for Harness with fn to_json(self) {
  Json::string(self.name())
}

///|
pub impl ToJson for Found with fn to_json(self) {
  let q = self.query
  let sessions = self.sessions
    .iter()
    .filter(s => q.topic == "" || s.scan.matches > 0)
    .map(s => {
      let c = s.candidate
      let snippets : Array[Json] = s.scan.snippets
        .iter()
        .map(n => {
          Json::object({
            "record": js(n.record),
            "role": js(n.role),
            "text": js(n.text),
          })
        })
        .collect()
      Json::object({
        "harness": js(c.harness),
        "id": js(c.id),
        "path": js(c.path),
        "mtime": js(@clock.iso(c.mtime_ms)),
        "records": js(s.scan.records),
        "malformed_records": js(s.scan.malformed),
        "matches": js(s.scan.matches),
        "snippets": Json::array(snippets),
      })
    })
    .collect()
  let no_match = self.sessions
    .iter()
    .filter(s => q.topic != "" && s.scan.matches == 0)
    .count()
  let k = self.plan.skipped
  {
    "scope": {
      "workspace": js(q.workspace),
      "harnesses": Json::array(q.harnesses.iter().map(h => js(h)).collect()),
      "days": js(q.days),
      "topic": js(q.topic),
      "excluded_sessions": Json::array(
        q.exclude.iter().map(x => js(x)).collect(),
      ),
      "limit": js(q.limit),
    },
    "sources": Json::array(
      self.sources
      .iter()
      .map(s => {
        Json::object({
          "harness": js(s.harness),
          "root": js(s.root),
          "present": js(s.present),
        })
      })
      .collect(),
    ),
    "sessions": Json::array(sessions),
    "in_scope": js(self.plan.in_scope),
    "truncated": js(self.plan.in_scope > self.plan.read.length()),
    "skipped": {
      "other_workspace": js(k.other_workspace),
      "outside_window": js(k.outside_window),
      "subagent": js(k.subagent),
      "excluded": js(k.excluded),
      "malformed": js(k.malformed),
      "no_match": js(no_match),
    },
  }
}

///|
/// `value` as JSON.
fn[T : ToJson] js(value : T) -> Json {
  ToJson::to_json(value)
}

///|
pub impl ToJson for Query with fn to_json(self) {
  {
    "workspace": js(self.workspace),
    "harnesses": Json::array(self.harnesses.iter().map(h => js(h)).collect()),
    "days": js(self.days),
    "topic": js(self.topic),
    "exclude": Json::array(self.exclude.iter().map(x => js(x)).collect()),
    "limit": js(self.limit),
  }
}

///|
/// Reads a query back, refusing a field it does not know.
pub impl @json.FromJson for Query with fn from_json(json, path) {
  guard json is Object(o) &&
    o.get("workspace") is Some(String(workspace)) &&
    o.get("harnesses") is Some(Array(harnesses)) &&
    o.get("days") is Some(Number(days, ..)) &&
    o.get("topic") is Some(String(topic)) &&
    o.get("exclude") is Some(Array(exclude)) &&
    o.get("limit") is Some(Number(limit, ..)) else {
    raise path.error(
      "a recall query is `{\"workspace\", \"harnesses\", \"days\", \"topic\", \"exclude\", \"limit\"}`",
    )
  }
  for key in o.keys() {
    guard ["workspace", "harnesses", "days", "topic", "exclude", "limit"].contains(
      key,
    ) else {
      raise path.error("no field `\{key}` in a recall query")
    }
  }
  let hs = []
  for h in harnesses {
    guard h is String(name) && Harness::parse(name) is Some(harness) else {
      raise path.error("no harness \{h.stringify()}")
    }
    hs.push(harness)
  }
  let xs = []
  for x in exclude {
    guard x is String(x) else {
      raise path.error("an excluded session is a string")
    }
    xs.push(x)
  }
  {
    workspace,
    harnesses: FixedArray::from_array(hs),
    days: days.to_int(),
    topic,
    exclude: FixedArray::from_array(xs),
    limit: limit.to_int(),
  }
}
