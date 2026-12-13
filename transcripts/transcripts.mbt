///|
/// Whether the transcript at `path` is the workspace's own, by recall's
/// rule: under Claude Code's, Pi's or Cursor's directory of the workspace,
/// at any depth (a subagent's included); or under Codex's sessions with a
/// first record whose `payload.cwd` is exactly the workspace. `first_line`
/// is read only for a Codex path; `path` is absolute, with no `..`.
pub fn owned_by(
  path : String,
  home : String,
  workspace : String,
  first_line : String,
) -> Bool {
  if path.contains("/../") || path.has_suffix("/..") || !path.has_prefix("/") {
    return false
  }
  for h in @recall.Harness::all() {
    let root = h.root(home, workspace)
    guard path.has_prefix(root + "/") else { continue }
    return match h {
      Codex =>
        match @recall.codex_meta(first_line, workspace) {
          Ours(..) | Subagent(..) => true
          _ => false
        }
      _ => true
    }
  }
  false
}

///|
/// Whether `path` lies under Codex's sessions, so that its first line says
/// whose it is.
pub fn under_codex(path : String, home : String) -> Bool {
  path.has_prefix(@recall.Harness::Codex.root(home, "") + "/")
}

///|
/// One thing a transcript records, in order: a tool call, an error a tool
/// answered, or a message. `record` is its line, counted from 1.
#derive(Eq, Debug, ToJson)
pub(all) struct Action {
  record : Int32
  kind : String
  /// Who wrote a message (`user`, `assistant`); the tool's name for a call.
  name : String
  /// The file a call reads or writes, when its input names one.
  path : String?
  /// The command a call runs, when it runs one.
  command : String?
  /// The call's input, a message's or an error's text: at most
  /// `@recall.snippet_width` characters.
  text : String
}

///|
/// What a transcript says of itself: its session id, working directory,
/// branch, and first and last timestamps, each empty when no record names it.
#derive(Eq, Debug, ToJson)
pub(all) struct Meta {
  id : String
  cwd : String
  branch : String
  first_ts : String
  last_ts : String
}

///|
/// A transcript's lines read: records and malformed lines counted, its
/// meta, and its actions in order.
#derive(Eq, Debug, ToJson)
pub(all) struct Extracted {
  records : Int32
  malformed : Int32
  meta : Meta
  actions : FixedArray[Action]
}

///|
/// The actions of a transcript's `lines`, in any harness's shape: Claude
/// Code's `tool_use` and `tool_result`, Codex's `function_call` and
/// `custom_tool_call`, Pi's `toolCall` and `toolResult`, and the messages of
/// each. A line that is not JSON is counted, never read.
pub fn extract(lines : Array[String]) -> Extracted {
  let actions = []
  let mut records = 0
  let mut malformed = 0
  let meta = { id: "", cwd: "", branch: "", first_ts: "", last_ts: "", }
  let mut meta = meta
  for i, line in lines {
    if line.trim(chars=" \t\r").length() == 0 {
      continue
    }
    records += 1
    let json = @json.parse(line) catch {
      _ => {
        malformed += 1
        continue
      }
    }
    meta = read_meta(json, meta)
    walk(json, i + 1, actions)
  }
  { records, malformed, meta, actions: FixedArray::from_array(actions), }
}

///|
/// `meta` with what `json` adds: the first id, cwd and branch named, and
/// the timestamps.
fn read_meta(json : Json, meta : Meta) -> Meta {
  guard json is Object(r) else { return meta }
  let fields = match r.get("payload") {
    Some(Object(p)) if r.get("type") is Some(String("session_meta")) => p
    _ => r
  }
  let pick = fn(now : String, keys : Array[String]) {
    if now != "" {
      return now
    }
    for k in keys {
      if fields.get(k) is Some(String(v)) {
        return v
      }
    }
    ""
  }
  let ts = match (r.get("timestamp"), fields.get("timestamp")) {
    (Some(String(t)), _) | (_, Some(String(t))) => t
    _ => ""
  }
  {
    id: pick(meta.id, ["sessionId", "session_id", "id"]),
    cwd: pick(meta.cwd, ["cwd"]),
    branch: pick(meta.branch, ["gitBranch", "branch"]),
    first_ts: if meta.first_ts == "" {
      ts
    } else {
      meta.first_ts
    },
    last_ts: if ts == "" {
      meta.last_ts
    } else {
      ts
    },
  }
}

///|
/// Every action under `json`, in the order the record holds them.
fn walk(json : Json, record : Int32, out : Array[Action]) -> Unit {
  match json {
    Array(items) =>
      for item in items {
        walk(item, record, out)
      }
    Object(o) => {
      let kind = match o.get("type") {
        Some(String(t)) => t
        _ => ""
      }
      match kind {
        "tool_use"
        | "toolCall"
        | "function_call"
        | "custom_tool_call"
        | "tool_call" => {
          out.push(call(o, record))
          return
        }
        "tool_result" | "toolResult" =>
          if o.get("is_error") is Some(True) || o.get("isError") is Some(True) {
            out.push({
              record,
              kind: "error",
              name: "",
              path: None,
              command: None,
              text: clip(texts(o.get("content").unwrap_or(Json::null()))),
            })
            return
          }
        "message" | "user" | "assistant" =>
          if message(o, record) is Some(m) {
            out.push(m)
          }
        _ => ()
      }
      for key, value in o {
        match value {
          // a record's message was read above: only its content holds calls
          Object(inner) if key == "message" =>
            walk(inner.get("content").unwrap_or(Json::null()), record, out)
          _ => walk(value, record, out)
        }
      }
    }
    _ => ()
  }
}

///|
/// A message's text, when `o` is one with a role and text of its own.
fn message(o : Map[String, Json], record : Int32) -> Action? {
  let m = match o.get("message") {
    Some(Object(m)) => m
    _ => o
  }
  guard m.get("role") is Some(String(role)) &&
    (role == "user" || role == "assistant") else {
    return None
  }
  let text = match m.get("content") {
    Some(String(s)) => s
    Some(Array(parts)) =>
      parts
      .iter()
      .filter_map(p => {
        guard p is Object(p) &&
          p.get("type") is Some(String("text" | "input_text" | "output_text")) &&
          p.get("text") is Some(String(t)) else {
          return None
        }
        Some(t)
      })
      .collect()
      .join(" ")
    _ => ""
  }
  if text.trim(chars=" \n").length() == 0 {
    return None
  }
  Some({
    record,
    kind: "message",
    name: role,
    path: None,
    command: None,
    text: clip(text),
  })
}

///|
/// A tool call: its name, and the file and command its input names.
fn call(o : Map[String, Json], record : Int32) -> Action {
  let name = match o.get("name") {
    Some(String(n)) => n
    _ => ""
  }
  let input = match (o.get("input"), o.get("arguments"), o.get("args")) {
    (Some(v), _, _) | (_, Some(v), _) | (_, _, Some(v)) => v
    _ => Json::null()
  }
  let input = match input {
    String(s) => @json.parse(s) catch { _ => Json::string(s) }
    v => v
  }
  let path = match input {
    Object(i) => {
      let mut found = None
      for
        k in [
          "file_path", "path", "notebook_path", "target_file", "filePath", "file",
        ] {
        if found is None && i.get(k) is Some(String(p)) {
          found = Some(p)
        }
      }
      found
    }
    _ => None
  }
  let command = match input {
    Object(i) =>
      match (i.get("command"), i.get("cmd")) {
        (Some(String(c)), _) | (_, Some(String(c))) => Some(c)
        (Some(Array(words)), _) | (_, Some(Array(words))) =>
          Some(
            words
            .iter()
            .filter_map(w => if w is String(w) { Some(w) } else { None })
            .collect()
            .join(" "),
          )
        _ => None
      }
    String(s) if name == "shell" || name == "exec_command" || name == "Bash" =>
      Some(s)
    _ => None
  }
  let text = match input {
    String(s) => s
    Null => ""
    v => v.stringify()
  }
  { record, kind: "tool_call", name, path, command, text: clip(text), }
}

///|
/// Every string under `json`, joined by spaces.
fn texts(json : Json) -> String {
  match json {
    String(s) => s
    Array(items) =>
      items.iter().map(texts).filter(s => s != "").collect().join(" ")
    Object(o) =>
      match o.get("text") {
        Some(String(t)) => t
        _ => o.values().map(texts).filter(s => s != "").collect().join(" ")
      }
    _ => ""
  }
}

///|
/// `text` cut to `@recall.snippet_width` characters, each line break a
/// space, `…` where it was cut.
pub fn clip(text : String) -> String {
  let out = StringBuilder()
  let mut n = 0
  for c in text {
    if n >= @recall.snippet_width {
      out.write_char('…')
      break
    }
    out.write_char(if c == '\n' || c == '\r' || c == '\t' { ' ' } else { c })
    n += 1
  }
  out.to_string()
}

///|
/// What `transcript` is asked: one verb, on one transcript of a workspace,
/// its last `last` actions (all when 0).
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Ask {
  verb : String
  path : String
  workspace : String
  last : Int32
}
