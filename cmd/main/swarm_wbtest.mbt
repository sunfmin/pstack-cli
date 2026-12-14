///|
async test "models resolve reads the role's line or its default, and picks a cross-judge from another vendor" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = scratch.dir("pstack-models-")
  let resolve = async fn(args : Array[String]) {
    run_isolated(["models", "resolve"] + args, home)
  }
  // no settings file: the defaults
  let (code, out, err) = resolve([
    "--role", "arena-runners", "--harness", "codex",
  ])
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("from"), Some(Json::string("default")))
  guard a.get("entries") is Some(Array(entries)) else { fail(out) }
  assert_eq(entries.length(), 3)
  // Claude Code falls back to ~/.agents
  put(
    "\{home}/.agents/pstack-models.md",
    "# pstack model configuration.\n# defaults: 3\narena cross-judge pool: claude-fable-5-2-high, cursor-claude-opus-5-5-high-fast, gemini-4-neon-xhigh\nswarm workers: inherit-parent\n",
  )
  let (_, out, _) = resolve([
    "--role", "arena-cross-judge", "--harness", "claude-code", "--parent", "claude-opus-5-5-high-fast",
  ])
  let a = answer_of(out)
  assert_eq(a.get("from"), Some(Json::string("settings")))
  assert_eq(a.get("pick"), Some(Json::string("gemini-4-neon-xhigh")))
  assert_eq(a.get("vendor_check"), Some(Json::boolean(true)))
  // no parent: the first real entry, the vendor check not run
  let (_, out, _) = resolve(["--role", "arena-cross-judge", "--harness", "pi"])
  let a = answer_of(out)
  assert_eq(a.get("pick"), Some(Json::string("claude-fable-5-2-high")))
  assert_eq(a.get("vendor_check"), Some(Json::boolean(false)))
  let (_, out, _) = resolve(["--role", "swarm-workers", "--harness", "pi"])
  guard answer_of(out).get("entries") is Some(Array([Object(e)])) else {
    fail(out)
  }
  assert_eq(e.get("alias"), Some(Json::boolean(true)))
  let (code, _, _) = resolve(["--role", "nope", "--harness", "pi"])
  assert_eq(code, 2)
  let (code, _, _) = resolve(["--role", "swarm-workers"])
  assert_eq(code, 2)
}

///|
async test "swarm check counts a result only with its brief's SHAs, method and one status; a missing result is a gap" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-swarm-")
  let brief = "Measure 3a9f1c2 against b4e5d6f7.\n- sample count: 5\n- order: alternate A B\n"
  put("\{dir}/briefs/parser.md", brief)
  put("\{dir}/briefs/lexer.md", brief)
  put("\{dir}/briefs/emit.md", "Verify 3a9f1c2.\n")
  put(
    "\{dir}/results/parser.md",
    "PASS. Measured 3a9f1c2d against b4e5d6f7; sample count: 5, order: alternate A B.\n",
  )
  put("\{dir}/results/lexer.md", "ISSUES at 3a9f1c2: sample count: 5\n")
  let (code, out, err) = run_isolated(
    ["swarm", "check", "--brief", "\{dir}/briefs", "--result", "\{dir}/results"],
    dir,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("covered"), Some(Json::array([Json::string("parser")])))
  assert_eq(
    a.get("gaps"),
    Some(Json::array([Json::string("emit"), Json::string("lexer")])),
  )
  // one pair
  let (code, out, _) = run_isolated(
    [
      "swarm",
      "check",
      "--brief",
      "\{dir}/briefs/lexer.md",
      "--result",
      "\{dir}/results/lexer.md",
    ],
    dir,
  )
  assert_eq(code, 0)
  guard answer_of(out).get("slices") is Some(Array([Object(s)])) else {
    fail(out)
  }
  assert_eq(
    s.get("shas_missing"),
    Some(Json::array([Json::string("b4e5d6f7")])),
  )
  assert_eq(s.get("method_missing"), Some(Json::array([Json::string("order")])))
  let (code, _, _) = run_isolated(
    ["swarm", "check", "--brief", "\{dir}/none.md", "--result", "x"],
    dir,
  )
  assert_eq(code, 6)
}
