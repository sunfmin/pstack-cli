///|
/// `{"command": "doctor"}`: the command's name in snake case under
/// `command`, its fields beside it.
pub impl ToJson for Request with fn to_json(self) {
  match self {
    Doctor => { "command": "doctor" }
    RecallSearch(query) =>
      with_command("recall", "search", ToJson::to_json(query))
    Decision(ask) => with_command("decision", ask.verb, ToJson::to_json(ask))
    Transcript(ask) =>
      with_command("transcript", ask.verb, ToJson::to_json(ask))
    Eval(ask) => with_command("eval", ask.verb, ToJson::to_json(ask))
    BenchHost => { "command": "bench", "verb": "host" }
    BenchBound(b) => with_command("bench", "bound", ToJson::to_json(b))
    ModelsResolve(role~, harness~, parent~) =>
      {
        "command": "models",
        "verb": "resolve",
        "role": ToJson::to_json(role),
        "harness": ToJson::to_json(harness),
        "parent": ToJson::to_json(parent),
      }
    WorktreeAlloc(repo~, name~, count~, write~) =>
      {
        "command": "worktree",
        "verb": "alloc",
        "repo": ToJson::to_json(repo),
        "name": ToJson::to_json(name),
        "count": ToJson::to_json(count),
        "write": ToJson::to_json(write),
      }
    DiskSnapshot(path~, save~, against~, write~) =>
      {
        "command": "disk",
        "verb": "snapshot",
        "path": ToJson::to_json(path),
        "save": ToJson::to_json(save),
        "against": ToJson::to_json(against),
        "write": ToJson::to_json(write),
      }
    Trace(ask) => with_command("trace", ask.verb, ToJson::to_json(ask))
    Video(ask) => with_command("video", ask.verb, ToJson::to_json(ask))
    ImageDiff(a~, b~, out~, tolerance~, write~) =>
      {
        "command": "image",
        "verb": "diff",
        "a": ToJson::to_json(a),
        "b": ToJson::to_json(b),
        "out": ToJson::to_json(out),
        "tolerance": ToJson::to_json(tolerance),
        "write": ToJson::to_json(write),
      }
    SwarmCheck(brief~, result~) =>
      {
        "command": "swarm",
        "verb": "check",
        "brief": ToJson::to_json(brief),
        "result": ToJson::to_json(result),
      }
    BenchCompare(runs~) =>
      { "command": "bench", "verb": "compare", "runs": ToJson::to_json(runs) }
    WorktreeInventory(repo~, base~, prs~) =>
      {
        "command": "worktree",
        "verb": "inventory",
        "repo": ToJson::to_json(repo),
        "base": ToJson::to_json(base),
        "prs": ToJson::to_json(prs),
      }
    UpstreamDiff(checkout~, rev~) =>
      {
        "command": "upstream",
        "verb": "diff",
        "checkout": ToJson::to_json(checkout),
        "rev": ToJson::to_json(rev),
      }
  }
}

///|
pub impl @json.FromJson for Request with fn from_json(json, path) {
  guard json is Object(object) && object.get("command") is Some(String(command)) else {
    raise path.error("a request is an object naming its `command`")
  }
  match command {
    "doctor" => Doctor
    "recall" if object.get("verb") is Some(String("search")) =>
      RecallSearch(
        @json.from_json(Json::object(without_command(object)), path~),
      )
    "bench" if object.get("verb") is Some(String("host")) => BenchHost
    "bench" if object.get("verb") is Some(String("bound")) =>
      BenchBound(ask_of(object, path))
    "bench" if object.get("runs") is Some(String(runs)) => BenchCompare(runs~)
    "models" if object.get("role") is Some(String(role)) &&
      object.get("harness") is Some(String(harness)) &&
      object.get("parent") is Some(String(parent)) =>
      ModelsResolve(role~, harness~, parent~)
    "swarm" if object.get("brief") is Some(String(brief)) &&
      object.get("result") is Some(String(result)) =>
      SwarmCheck(brief~, result~)
    "worktree" if object.get("verb") is Some(String("alloc")) &&
      object.get("repo") is Some(String(repo)) &&
      object.get("name") is Some(String(name)) &&
      object.get("count") is Some(Number(count, ..)) &&
      object.get("write") is Some(True | False as write) =>
      WorktreeAlloc(repo~, name~, count=count.to_int(), write=write is True)
    "disk" if object.get("path") is Some(String(p)) &&
      object.get("save") is Some(String(save)) &&
      object.get("against") is Some(String(against)) &&
      object.get("write") is Some(True | False as write) =>
      DiskSnapshot(path=p, save~, against~, write=write is True)
    "worktree" if object.get("repo") is Some(String(repo)) &&
      object.get("base") is Some(String(base)) &&
      object.get("prs") is Some(String(prs)) =>
      WorktreeInventory(repo~, base~, prs~)
    "upstream" if object.get("checkout") is Some(String(checkout)) &&
      object.get("rev") is Some(String(rev)) => UpstreamDiff(checkout~, rev~)
    "decision" => Decision(ask_of(object, path))
    "trace" => Trace(ask_of(object, path))
    "video" => Video(ask_of(object, path))
    "image" if object.get("a") is Some(String(a)) &&
      object.get("b") is Some(String(b)) &&
      object.get("out") is Some(String(out)) &&
      object.get("tolerance") is Some(Number(tolerance, ..)) &&
      object.get("write") is Some(True | False as write) =>
      ImageDiff(a~, b~, out~, tolerance=tolerance.to_int(), write=write is True)
    "transcript" => Transcript(ask_of(object, path))
    "eval" => Eval(ask_of(object, path))
    _ => raise path.error("no command `\{command}`")
  }
}

///|
pub impl ToJson for Finding with fn to_json(self) {
  { "finding": ToJson::to_json(self.finding), "fix": ToJson::to_json(self.fix) }
}

///|
pub impl @json.FromJson for Finding with fn from_json(json, path) {
  guard json is Object(object) &&
    object.get("finding") is Some(String(finding)) &&
    object.get("fix") is Some(String(fix)) else {
    raise path.error("a finding is `{\"finding\", \"fix\"}`")
  }
  { finding, fix, }
}

///|
pub impl ToJson for Refusal with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for Refusal with fn from_json(json, path) {
  guard json is String(code) else { raise path.error("a code is a string") }
  match
    Refusal::all().search_by(refusal => @help.Table::code(refusal) == code) {
    Some(i) => Refusal::all()[i]
    None => raise path.error("no refusal `\{code}`")
  }
}

///|
pub impl ToJson for Fault with fn to_json(self) {
  {
    "code": ToJson::to_json(self.code),
    "message": ToJson::to_json(self.message),
    "fix": ToJson::to_json(self.fix),
  }
}

///|
pub impl @json.FromJson for Fault with fn from_json(json, path) {
  guard json is Object(object) &&
    object.get("code") is Some(code) &&
    object.get("message") is Some(String(message)) &&
    object.get("fix") is Some(String(fix)) else {
    raise path.error("a fault is `{\"code\", \"message\", \"fix\"}`")
  }
  { code: @json.from_json(code, path~), message, fix, }
}

///|
/// An answer prints its fields alone, with no tag naming it.
pub impl ToJson for Answer with fn to_json(self) {
  match self {
    Doctor(findings~) => { "findings": ToJson::to_json(findings) }
    Refused(error~, faults~) =>
      { "error": ToJson::to_json(error), "faults": ToJson::to_json(faults) }
    Report(json~) => @json.parse(json) catch { _ => Json::null() }
  }
}

///|
/// Reads the first variant whose fields fit.
pub impl @json.FromJson for Answer with fn from_json(json, path) {
  guard json is Object(object) else {
    raise path.error("an answer is an object")
  }
  if object.get("findings") is Some(findings) {
    Doctor(findings=@json.from_json(findings, path~))
  } else if object.get("error") is Some(String(error)) &&
    object.get("faults") is Some(faults) {
    Refused(error~, faults=@json.from_json(faults, path~))
  } else {
    Report(json=json.stringify())
  }
}

///|
/// An optional field, as JSON: its value, or `null`. `ToJson::to_json` on
/// the option itself writes MoonBit's own form, an array: `[4]`, `[]`.
pub fn[T : ToJson] optional_json(value : T?) -> Json {
  match value {
    Some(value) => ToJson::to_json(value)
    None => Json::null()
  }
}

///|
/// An optional field read back from `optional_json`: its value, or `None`
/// for `null` or no field at all. `json` is the object's field, as `get`
/// answers it.
pub fn[T : @json.FromJson] optional_from(
  json : Json?,
  path : @json.JsonPath,
) -> T? raise @json.JsonDecodeError {
  match json {
    None | Some(Null) => None
    Some(json) => Some(@json.from_json(json, path~))
  }
}

///|
/// A request's JSON: `command` and `verb` beside the fields of `fields`.
fn with_command(command : String, verb : String, fields : Json) -> Json {
  let out : Map[String, Json] = {
    "command": Json::string(command),
    "verb": Json::string(verb),
  }
  if fields is Object(object) {
    for key, value in object {
      out[key] = value
    }
  }
  Json::object(out)
}

///|
/// A request's fields, its `command` and `verb` taken off.
fn without_command(object : Map[String, Json]) -> Map[String, Json] {
  let out : Map[String, Json] = Map([])
  for key, value in object {
    if key != "command" && key != "verb" {
      out[key] = value
    }
  }
  out
}

///|
/// A command's `Ask` read back: its fields, `verb` among them.
fn[T : @json.FromJson] ask_of(
  object : Map[String, Json],
  path : @json.JsonPath,
) -> T raise @json.JsonDecodeError {
  let fields = without_command(object)
  if object.get("verb") is Some(verb) {
    fields["verb"] = verb
  }
  @json.from_json(Json::object(fields), path~)
}
