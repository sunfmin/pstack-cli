///|
/// `value` written as JSON, then read back.
fn[T : ToJson + @json.FromJson] round_trip(value : T) -> T raise {
  @json.from_json(@json.parse(ToJson::to_json(value).stringify()))
}

///|
test "a request is its command under `command`" {
  let doctor = @core.Request::Doctor
  assert_eq(ToJson::to_json(doctor).stringify(), "{\"command\":\"doctor\"}")
  assert_eq(round_trip(doctor), doctor)
}

///|
test "an answer is its fields alone, and reads back" {
  let found = @core.Answer::Doctor(findings=[{ finding: "f", fix: "x", }])
  assert_eq(
    ToJson::to_json(found).stringify(),
    "{\"findings\":[{\"finding\":\"f\",\"fix\":\"x\"}]}",
  )
  assert_eq(round_trip(found), found)
  let refused = @core.Answer::usage("no command `x`")
  assert_eq(
    ToJson::to_json(refused).stringify(),
    "{\"error\":\"no command `x`\",\"faults\":[{\"code\":\"usage\",\"message\":\"no command `x`\",\"fix\":\"run `pstack-cli --help`, then the command with what it takes\"}]}",
  )
  assert_eq(round_trip(refused), refused)
}

///|
test "a refusal exits with its code, an answer 0" {
  assert_eq(@core.Answer::usage("x").exit_code().get(), 2)
  assert_eq(@core.Answer::Doctor(findings=[]).exit_code().get(), 0)
}

///|
/// A variant with an optional field, its JSON written as `Request` and
/// `Answer` write theirs: by `@core.optional_json` and
/// `@core.optional_from`.
#derive(Eq, Debug)
enum Shape {
  Add(text~ : String, id~ : Int32?)
}

///|
impl ToJson for Shape with fn to_json(self) {
  match self {
    Add(text~, id~) =>
      { "text": ToJson::to_json(text), "id": @core.optional_json(id) }
  }
}

///|
impl @json.FromJson for Shape with fn from_json(json, path) {
  guard json is Object(object) && object.get("text") is Some(String(text)) else {
    raise path.error("an add is `{\"text\", \"id\"}`")
  }
  Add(text~, id=@core.optional_from(object.get("id"), path))
}

///|
test "an optional field is its value or null, never MoonBit's array" {
  let set = Shape::Add(text="t", id=Some(4))
  assert_eq(ToJson::to_json(set).stringify(), "{\"text\":\"t\",\"id\":4}")
  assert_eq(round_trip(set), set)
  let unset = Shape::Add(text="t", id=None)
  assert_eq(ToJson::to_json(unset).stringify(), "{\"text\":\"t\",\"id\":null}")
  assert_eq(round_trip(unset), unset)
}

///|
test "the agent settings and skill requests read back" {
  let settings = @core.Request::Settings({
    verb: "apply",
    harness: "cursor",
    home: "/h",
    key: "",
    budget: "small",
    detected: "s.txt",
    set: [("bug-fix", "auto")],
    write: true,
  })
  assert_eq(round_trip(settings), settings)
  let skills = @core.Request::Skill({
    verb: "find",
    dir: "",
    name: "*-mode",
    kind: "",
    workspace: "/w",
    home: "/h",
    harness: "claude-code",
    repo: "/w",
    to: "",
    write: false,
  })
  assert_true(
    ToJson::to_json(skills).stringify().has_prefix("{\"command\":\"skills\""),
  )
  assert_eq(round_trip(skills), skills)
  for
    r in [
      @core.Request::HarnessDetect(workspace="/w", home="/h"),
      FeaturemapCheck(path="/f", shape="verify"),
      EvidenceCheck(dir="/e", expect=["*.png"], each=""),
    ] {
    assert_eq(round_trip(r), r)
  }
}

///|
test "make-bot-ui's requests read back as written" {
  for
    request in [
      @core.Request::BotuiSlug(name="Kitchen Lights"),
      BotuiCheckUrl(url="https://x"),
      BotuiConfig(dir="ui", url="https://x", key_file="k", write=true),
      BotuiWake(event="e.txt"),
      TailnetUrls(port=8080, probe=false),
    ] {
    assert_eq(round_trip(request), request)
  }
}

///|
test "the change, prose, code and run requests are written under their command and verb, and read back" {
  let requests : Array[(@core.Request, String, String)] = [
    (DiffStat(repo="/r", base="main"), "diff", "stat"),
    (
      ScopeDiff(repo="/r", base="main", symbols=true, patch="p", write=false),
      "scope",
      "diff",
    ),
    (
      ScopeDiff(repo="/r", base="main", symbols=false, patch="p", write=true),
      "scope",
      "diff",
    ),
    (CommentsScan(repo="/r", base="main", since="v1"), "comments", "scan"),
    (RefsCount(repo="/r", symbol="f"), "refs", "count"),
    (
      HistoryLog(repo="/r", since="v1", reverts=true, path="p", symbol="f"),
      "history",
      "log",
    ),
    (ProseLint(file="a.md", rules=["slop", "len"], root="/r"), "prose", "lint"),
    (
      ProseInventory(root="/r", against="b.json", paths=["*.md"]),
      "prose",
      "inventory",
    ),
    (TextRepeats(root="/r", files=["a", "b"]), "text", "repeats"),
    (TsScan(root="/r", paths=["*.ts"], exhaustive=true), "ts", "scan"),
    (RulesCheck(file="a.md", root="/r", exceptions=true), "rules", "check"),
    (DepsPin(root="/r", name="left-pad"), "deps", "pin"),
    (
      CommitsCheck(repo="/r", base="main", run="make", timeout=5),
      "commits",
      "check",
    ),
    (
      IdempotenceCheck(run="make", state="/s", timeout=6),
      "idempotence",
      "check",
    ),
    (FindingsRerun(file="f.json", timeout=7), "findings", "rerun"),
  ]
  for r in requests {
    let (request, command, verb) = r
    guard ToJson::to_json(request) is Object(written) else { fail(command) }
    assert_eq(
      (written.get("command"), written.get("verb")),
      (Some(Json::string(command)), Some(Json::string(verb))),
    )
    assert_eq(round_trip(request), request)
  }
}
