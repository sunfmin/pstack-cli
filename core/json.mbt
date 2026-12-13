///|
/// `{"command": "doctor"}`: the command's name in snake case under
/// `command`, its fields beside it.
pub impl ToJson for Request with fn to_json(self) {
  match self {
    Doctor => { "command": "doctor" }
    RecallSearch(query) =>
      with_command("recall", "search", ToJson::to_json(query))
    Decision(ask) => with_command("decision", ask.verb, ToJson::to_json(ask))
    Statechart(ask) =>
      with_command("statechart", ask.verb, ToJson::to_json(ask))
    Verify(ask) => with_command("verify", ask.verb, ToJson::to_json(ask))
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
    BenchCompare(runs~, rank_sum~) =>
      {
        "command": "bench",
        "verb": "compare",
        "runs": ToJson::to_json(runs),
        "rank_sum": ToJson::to_json(rank_sum),
      }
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
    Settings(ask) => with_command("settings", ask.verb, ToJson::to_json(ask))
    Skill(ask) =>
      with_command(
        if ask.verb == "find" {
          "skills"
        } else {
          "skill"
        },
        ask.verb,
        ToJson::to_json(ask),
      )
    HarnessDetect(workspace~, home~) =>
      {
        "command": "harness",
        "verb": "detect",
        "workspace": ToJson::to_json(workspace),
        "home": ToJson::to_json(home),
      }
    FeaturemapCheck(path~, shape~) =>
      {
        "command": "featuremap",
        "verb": "check",
        "path": ToJson::to_json(path),
        "shape": ToJson::to_json(shape),
      }
    EvidenceCheck(dir~, expect~, each~) =>
      {
        "command": "evidence",
        "verb": "check",
        "dir": ToJson::to_json(dir),
        "expect": ToJson::to_json(expect),
        "each": ToJson::to_json(each),
      }
    Benny(ask) => with_command("benny", ask.verb, ToJson::to_json(ask))
    FixRevisions(repo~, commit~, base~, head~) =>
      {
        "command": "fix",
        "verb": "revisions",
        "repo": ToJson::to_json(repo),
        "commit": ToJson::to_json(commit),
        "base": ToJson::to_json(base),
        "head": ToJson::to_json(head),
      }
    PrSnapshot(view~, pr~, trunk~) =>
      with_command("pr", "snapshot", {
        "view": ToJson::to_json(view),
        "pr": ToJson::to_json(pr),
        "trunk": ToJson::to_json(trunk),
      })
    PrWatch(w) => with_command("pr", "watch", ToJson::to_json(w))
    PrLint(title~, body~) =>
      with_command("pr", "lint", {
        "title": ToJson::to_json(title),
        "body": ToJson::to_json(body),
      })
    ForgeResolve(repo~) =>
      with_command("forge", "resolve", { "repo": ToJson::to_json(repo) })
    BranchState(repo~, base~) =>
      with_command("branch", "state", {
        "repo": ToJson::to_json(repo),
        "base": ToJson::to_json(base),
      })
    PatchCompare(repo~, a~, b~, a_base~, b_base~) =>
      with_command("patch", "compare", {
        "repo": ToJson::to_json(repo),
        "a": ToJson::to_json(a),
        "b": ToJson::to_json(b),
        "a_base": ToJson::to_json(a_base),
        "b_base": ToJson::to_json(b_base),
      })
    BotuiSlug(name~) =>
      with_command("botui", "slug", { "name": ToJson::to_json(name) })
    BotuiCheckUrl(url~) =>
      with_command("botui", "check-url", { "url": ToJson::to_json(url) })
    BotuiConfig(dir~, url~, key_file~, write~) =>
      with_command("botui", "config", {
        "dir": ToJson::to_json(dir),
        "url": ToJson::to_json(url),
        "key_file": ToJson::to_json(key_file),
        "write": ToJson::to_json(write),
      })
    BotuiWake(event~) =>
      with_command("botui", "wake", { "event": ToJson::to_json(event) })
    TailnetUrls(port~, probe~) =>
      with_command("tailnet", "urls", {
        "port": ToJson::to_json(port),
        "probe": ToJson::to_json(probe),
      })
    DiffStat(repo~, base~) =>
      fields("diff", "stat", [("repo", j(repo)), ("base", j(base))])
    ScopeDiff(repo~, base~, symbols~, patch~, write~) =>
      fields("scope", "diff", [
        ("repo", j(repo)),
        ("base", j(base)),
        ("patch", j(patch)),
        ("symbols", j(symbols)),
        ("write", j(write)),
      ])
    CommentsScan(repo~, base~, since~) =>
      fields("comments", "scan", [
        ("repo", j(repo)),
        ("base", j(base)),
        ("since", j(since)),
      ])
    RefsCount(repo~, symbol~) =>
      fields("refs", "count", [("repo", j(repo)), ("symbol", j(symbol))])
    HistoryLog(repo~, since~, reverts~, path~, symbol~) =>
      fields("history", "log", [
        ("repo", j(repo)),
        ("since", j(since)),
        ("reverts", j(reverts)),
        ("path", j(path)),
        ("symbol", j(symbol)),
      ])
    ProseLint(file~, rules~, root~) =>
      fields("prose", "lint", [
        ("file", j(file)),
        ("rules", j(rules)),
        ("root", j(root)),
      ])
    ProseInventory(root~, against~, paths~) =>
      fields("prose", "inventory", [
        ("root", j(root)),
        ("against", j(against)),
        ("paths", j(paths)),
      ])
    TextRepeats(root~, files~) =>
      fields("text", "repeats", [("root", j(root)), ("files", j(files))])
    TsScan(root~, paths~, exhaustive~) =>
      fields("ts", "scan", [
        ("root", j(root)),
        ("paths", j(paths)),
        ("exhaustive", j(exhaustive)),
      ])
    RulesCheck(file~, root~, exceptions~) =>
      fields("rules", "check", [
        ("file", j(file)),
        ("root", j(root)),
        ("exceptions", j(exceptions)),
      ])
    DepsPin(root~, name~) =>
      fields("deps", "pin", [("root", j(root)), ("package", j(name))])
    CommitsCheck(repo~, base~, run~, timeout~) =>
      fields("commits", "check", [
        ("repo", j(repo)),
        ("base", j(base)),
        ("run", j(run)),
        ("timeout", j(timeout)),
      ])
    IdempotenceCheck(run~, state~, timeout~) =>
      fields("idempotence", "check", [
        ("run", j(run)),
        ("state", j(state)),
        ("timeout", j(timeout)),
      ])
    FindingsRerun(file~, timeout~) =>
      fields("findings", "rerun", [("file", j(file)), ("timeout", j(timeout))])
  }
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
/// `value` as JSON.
fn[T : ToJson] j(value : T) -> Json {
  ToJson::to_json(value)
}

///|
/// A request's JSON: its command and verb, and each field.
fn fields(
  command : String,
  verb : String,
  values : Array[(String, Json)],
) -> Json {
  let out : Map[String, Json] = {
    "command": Json::string(command),
    "verb": Json::string(verb),
  }
  for v in values {
    out[v.0] = v.1
  }
  Json::object(out)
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
    "bench" if object.get("verb") is Some(String("host")) => BenchHost
    "bench" if object.get("verb") is Some(String("bound")) =>
      BenchBound(@json.from_json(with_verb(object), path~))
    "bench" if object.get("runs") is Some(String(runs)) =>
      BenchCompare(runs~, rank_sum=object.get("rank_sum") is Some(True))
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
    "verify" => Verify(@json.from_json(with_verb(object), path~))
    "statechart" => Statechart(@json.from_json(with_verb(object), path~))
    "trace" => Trace(@json.from_json(with_verb(object), path~))
    "video" => Video(@json.from_json(with_verb(object), path~))
    "image" if object.get("a") is Some(String(a)) &&
      object.get("b") is Some(String(b)) &&
      object.get("out") is Some(String(out)) &&
      object.get("tolerance") is Some(Number(tolerance, ..)) &&
      object.get("write") is Some(True | False as write) =>
      ImageDiff(a~, b~, out~, tolerance=tolerance.to_int(), write=write is True)
    "transcript" => Transcript(@json.from_json(with_verb(object), path~))
    "eval" => Eval(@json.from_json(with_verb(object), path~))
    "decision" => Decision(@json.from_json(with_verb(object), path~))
    "settings" => Settings(@json.from_json(with_verb(object), path~))
    "skills" | "skill" => Skill(@json.from_json(with_verb(object), path~))
    "harness" if object.get("workspace") is Some(String(workspace)) &&
      object.get("home") is Some(String(home)) =>
      HarnessDetect(workspace~, home~)
    "featuremap" if object.get("path") is Some(String(path)) &&
      object.get("shape") is Some(String(shape)) =>
      FeaturemapCheck(path~, shape~)
    "evidence" if object.get("dir") is Some(String(dir)) &&
      object.get("each") is Some(String(each)) &&
      object.get("expect") is Some(expect) =>
      EvidenceCheck(dir~, expect=@json.from_json(expect, path~), each~)
    "fix" if object.get("repo") is Some(String(repo)) &&
      object.get("commit") is Some(String(commit)) &&
      object.get("base") is Some(String(base)) &&
      object.get("head") is Some(String(head)) =>
      FixRevisions(repo~, commit~, base~, head~)
    "benny" => Benny(@json.from_json(with_verb(object), path~))
    "pr" if object.get("verb") is Some(String("watch")) =>
      PrWatch(@json.from_json(Json::object(without_command(object)), path~))
    "pr" if object.get("verb") is Some(String("snapshot")) =>
      PrSnapshot(
        view=field(object, "view", path),
        pr=@json.from_json(object.get("pr").unwrap_or(Json::null()), path~),
        trunk=field(object, "trunk", path),
      )
    "pr" if object.get("verb") is Some(String("lint")) =>
      PrLint(
        title=field(object, "title", path),
        body=field(object, "body", path),
      )
    "forge" => ForgeResolve(repo=field(object, "repo", path))
    "branch" =>
      BranchState(
        repo=field(object, "repo", path),
        base=field(object, "base", path),
      )
    "patch" =>
      PatchCompare(
        repo=field(object, "repo", path),
        a=field(object, "a", path),
        b=field(object, "b", path),
        a_base=field(object, "a_base", path),
        b_base=field(object, "b_base", path),
      )
    "botui" if object.get("verb") is Some(String("slug")) =>
      BotuiSlug(name=field(object, "name", path))
    "botui" if object.get("verb") is Some(String("check-url")) =>
      BotuiCheckUrl(url=field(object, "url", path))
    "botui" if object.get("verb") is Some(String("config")) =>
      BotuiConfig(
        dir=field(object, "dir", path),
        url=field(object, "url", path),
        key_file=field(object, "key_file", path),
        write=object.get("write") is Some(True),
      )
    "botui" if object.get("verb") is Some(String("wake")) =>
      BotuiWake(event=field(object, "event", path))
    "tailnet" =>
      TailnetUrls(
        port=@json.from_json(object.get("port").unwrap_or(Json::null()), path~),
        probe=object.get("probe") is Some(True),
      )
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

///|
/// `object`'s fields without `command`, its `verb` kept: a request whose
/// struct holds its verb.
fn with_verb(object : Map[String, Json]) -> Json {
  let fields = without_command(object)
  if object.get("verb") is Some(verb) {
    fields["verb"] = verb
  }
  Json::object(fields)
}

///|
/// The string field `key` of a request's object.
fn field(
  object : Map[String, Json],
  key : String,
  path : @json.JsonPath,
) -> String raise @json.JsonDecodeError {
  match object.get(key) {
    Some(String(s)) => s
    _ => raise path.error("the request has no string `\{key}`")
  }
}
