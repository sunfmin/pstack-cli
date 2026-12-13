///|
/// `{"command": "doctor"}`: the command's name in snake case under
/// `command`, its fields beside it.
pub impl ToJson for Request with fn to_json(self) {
  match self {
    Doctor => { "command": "doctor" }
    RecallSearch(query) =>
      with_command("recall", "search", ToJson::to_json(query))
    Decision(ask) => with_command("decision", ask.verb, ToJson::to_json(ask))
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
    DiffStat(repo~, base~) =>
      fields("diff", "stat", [("repo", repo), ("base", base)])
    ScopeDiff(repo~, base~, symbols~, patch~, write~) =>
      with_flags(
        fields("scope", "diff", [
          ("repo", repo),
          ("base", base),
          ("patch", patch),
        ]),
        [("symbols", symbols), ("write", write)],
      )
    CommentsScan(repo~, base~, since~) =>
      fields("comments", "scan", [
        ("repo", repo),
        ("base", base),
        ("since", since),
      ])
    RefsCount(repo~, symbol~) =>
      fields("refs", "count", [("repo", repo), ("symbol", symbol)])
    HistoryLog(repo~, since~, reverts~, path~, symbol~) =>
      with_flags(
        fields("history", "log", [
          ("repo", repo),
          ("since", since),
          ("path", path),
          ("symbol", symbol),
        ]),
        [("reverts", reverts)],
      )
    ProseLint(file~, rules~, root~) =>
      with_lists(fields("prose", "lint", [("file", file), ("root", root)]), [
        ("rules", rules),
      ])
    ProseInventory(root~, against~, paths~) =>
      with_lists(
        fields("prose", "inventory", [("root", root), ("against", against)]),
        [("paths", paths)],
      )
    TextRepeats(root~, files~) =>
      with_lists(fields("text", "repeats", [("root", root)]), [("files", files)])
    TsScan(root~, paths~, exhaustive~) =>
      with_flags(
        with_lists(fields("ts", "scan", [("root", root)]), [("paths", paths)]),
        [("exhaustive", exhaustive)],
      )
    RulesCheck(file~, root~, exceptions~) =>
      with_flags(fields("rules", "check", [("file", file), ("root", root)]), [
        ("exceptions", exceptions),
      ])
    DepsPin(root~, name~) =>
      fields("deps", "pin", [("root", root), ("package", name)])
    CommitsCheck(repo~, base~, run~, timeout~) =>
      with_number(
        fields("commits", "check", [
          ("repo", repo),
          ("base", base),
          ("run", run),
        ]),
        timeout,
      )
    IdempotenceCheck(run~, state~, timeout~) =>
      with_number(
        fields("idempotence", "check", [("run", run), ("state", state)]),
        timeout,
      )
    FindingsRerun(file~, timeout~) =>
      with_number(fields("findings", "rerun", [("file", file)]), timeout)
  }
}

///|
/// `json`, a request's, with its `timeout` added.
fn with_number(json : Json, timeout : Int32) -> Json {
  guard json is Object(object) else { return json }
  object["timeout"] = Json::number(timeout.to_double())
  Json::object(object)
}

///|
/// The `timeout` of a request's JSON; 0 when it has none.
fn timeout_of(object : Map[String, Json]) -> Int32 {
  match object.get("timeout") {
    Some(Number(n, ..)) => n.to_int()
    _ => 0
  }
}

///|
/// `json`, a request's, with each list of texts added.
fn with_lists(json : Json, lists : Array[(String, FixedArray[String])]) -> Json {
  guard json is Object(object) else { return json }
  for l in lists {
    object[l.0] = Json::array(l.1.iter().map(Json::string).collect())
  }
  Json::object(object)
}

///|
/// The list of texts `key` of a request's JSON; none when it has none.
fn list(object : Map[String, Json], key : String) -> FixedArray[String] {
  guard object.get(key) is Some(Array(items)) else { return [] }
  let out = []
  for item in items {
    if item is String(s) {
      out.push(s)
    }
  }
  FixedArray::from_array(out)
}

///|
/// A request's JSON: its command and verb, and each text field.
fn fields(
  command : String,
  verb : String,
  texts : Array[(String, String)],
) -> Json {
  let out : Map[String, Json] = {
    "command": Json::string(command),
    "verb": Json::string(verb),
  }
  for t in texts {
    out[t.0] = Json::string(t.1)
  }
  Json::object(out)
}

///|
/// `json`, a request's, with each flag added.
fn with_flags(json : Json, flags : Array[(String, Bool)]) -> Json {
  guard json is Object(object) else { return json }
  for f in flags {
    object[f.0] = Json::boolean(f.1)
  }
  Json::object(object)
}

///|
/// The text field `key` of a request's JSON; empty when it has none.
fn text(object : Map[String, Json], key : String) -> String {
  match object.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
/// The flag `key` of a request's JSON; false when it has none.
fn flag(object : Map[String, Json], key : String) -> Bool {
  object.get(key) is Some(True)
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
    "bench" if object.get("runs") is Some(String(runs)) => BenchCompare(runs~)
    "worktree" if object.get("repo") is Some(String(repo)) &&
      object.get("base") is Some(String(base)) &&
      object.get("prs") is Some(String(prs)) =>
      WorktreeInventory(repo~, base~, prs~)
    "upstream" if object.get("checkout") is Some(String(checkout)) &&
      object.get("rev") is Some(String(rev)) => UpstreamDiff(checkout~, rev~)
    "decision" => {
      let fields = without_command(object)
      if object.get("verb") is Some(verb) {
        fields["verb"] = verb
      }
      Decision(@json.from_json(Json::object(fields), path~))
    }
    "diff" => DiffStat(repo=text(object, "repo"), base=text(object, "base"))
    "scope" =>
      ScopeDiff(
        repo=text(object, "repo"),
        base=text(object, "base"),
        symbols=flag(object, "symbols"),
        patch=text(object, "patch"),
        write=flag(object, "write"),
      )
    "comments" =>
      CommentsScan(
        repo=text(object, "repo"),
        base=text(object, "base"),
        since=text(object, "since"),
      )
    "refs" =>
      RefsCount(repo=text(object, "repo"), symbol=text(object, "symbol"))
    "history" =>
      HistoryLog(
        repo=text(object, "repo"),
        since=text(object, "since"),
        reverts=flag(object, "reverts"),
        path=text(object, "path"),
        symbol=text(object, "symbol"),
      )
    "prose" if object.get("verb") is Some(String("lint")) =>
      ProseLint(
        file=text(object, "file"),
        rules=list(object, "rules"),
        root=text(object, "root"),
      )
    "prose" =>
      ProseInventory(
        root=text(object, "root"),
        against=text(object, "against"),
        paths=list(object, "paths"),
      )
    "text" =>
      TextRepeats(root=text(object, "root"), files=list(object, "files"))
    "ts" =>
      TsScan(
        root=text(object, "root"),
        paths=list(object, "paths"),
        exhaustive=flag(object, "exhaustive"),
      )
    "rules" =>
      RulesCheck(
        file=text(object, "file"),
        root=text(object, "root"),
        exceptions=flag(object, "exceptions"),
      )
    "deps" => DepsPin(root=text(object, "root"), name=text(object, "package"))
    "commits" =>
      CommitsCheck(
        repo=text(object, "repo"),
        base=text(object, "base"),
        run=text(object, "run"),
        timeout=timeout_of(object),
      )
    "idempotence" =>
      IdempotenceCheck(
        run=text(object, "run"),
        state=text(object, "state"),
        timeout=timeout_of(object),
      )
    "findings" =>
      FindingsRerun(file=text(object, "file"), timeout=timeout_of(object))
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
