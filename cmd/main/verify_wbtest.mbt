///|
/// A repository holding product code and a verify skill, one commit.
async fn verify_repo(scratch : Scratch) -> String {
  let dir = scratch.dir("pstack-verify-")
  let _ = sh(
    dir,
    (
      #|git init -q -b main repo && cd repo &&
      #|mkdir -p src specs .claude/skills/verify-lease &&
      #|printf 'fn acquire() {\n  take();\n  hold();\n  log();\n}\n' > src/lease.rs &&
      #|printf 'MODULE Lease\n' > specs/Lease.tla &&
      #|printf -- '---\nname: verify-lease\ndescription: Checks the lease.\n---\n\n# Verify lease\n' > .claude/skills/verify-lease/SKILL.md &&
      #|git add -A && git commit -qm base
    ),
  )
  "\{dir}/repo"
}

///|
async test "verify coverage records the block with --write, its undo takes it back, and a blocked check keeps its sync" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = verify_repo(scratch)
  let home = scratch.dir("pstack-verify-home-")
  let bin = bin_with(scratch, ["git"])
  let skill = "\{repo}/.claude/skills/verify-lease"
  let original = @fs.read_text("\{skill}/SKILL.md")
  let cov = async fn(args : Array[String]) {
    run_with_path(["verify", "coverage", "--skill", skill] + args, home, bin)
  }
  let (code, out, err) = cov([])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(answer_of(out).get("coverage"), Some(Json::null()))
  let record = [
    "--record", "--files", "src/lease.rs", "--symbols", "acquire", "--verification",
    "specs/Lease.tla", "--commit", "HEAD",
  ]
  let (code, out, _) = cov(record)
  assert_eq(code, 0, msg=out)
  assert_eq(answer_of(out).get("written"), Some(Json::boolean(false)))
  assert_eq(@fs.read_text("\{skill}/SKILL.md"), original)
  let (code, out, _) = cov(record + ["--write"])
  assert_eq(code, 0, msg=out)
  let head = sh(repo, "git rev-parse HEAD").trim(chars="\n").to_owned()
  let written = @fs.read_text("\{skill}/SKILL.md")
  assert_true(
    written.contains(
      "```pstack-cli-coverage\nsync \{head}\nfile src/lease.rs\nsymbol acquire\nverification specs/Lease.tla\n```\n",
    ),
    msg=written,
  )
  guard answer_of(out).get("undo") is Some(Array([String(undo)])) else {
    fail(out)
  }
  let _ = sh(
    repo,
    "env -u GIT_CEILING_DIRECTORIES PATH='\{bin}' \{undo}".replace(
      old="pstack-cli",
      new=binary(),
    ),
  )
  assert_eq(@fs.read_text("\{skill}/SKILL.md"), original)
  // blocked: the sync commit stays until the check runs
  let (code, out, _) = cov(
    record + ["--blocked", "TLC ran out of memory", "--write"],
  )
  assert_eq(code, 0, msg=out)
  let _ = sh(
    repo, "git add -A && git commit -qm record && echo x >> src/lease.rs && git commit -qam change",
  )
  let (code, out, _) = cov(["--record", "--commit", "HEAD", "--write"])
  assert_eq(code, 4, msg=out)
  let blocked = @fs.read_text("\{skill}/SKILL.md")
  let (code, out, _) = cov([
    "--record", "--commit", "HEAD", "--unblock", "--write",
  ])
  assert_eq(code, 0, msg=out)
  guard answer_of(out).get("undo") is Some(Array([String(undo)])) else {
    fail(out)
  }
  let _ = sh(
    repo,
    "env -u GIT_CEILING_DIRECTORIES PATH='\{bin}' \{undo}".replace(
      old="pstack-cli",
      new=binary(),
    ),
  )
  assert_eq(@fs.read_text("\{skill}/SKILL.md"), blocked)
}

///|
async test "verify sync-diff answers the covered code's commits and diff since the sync commit, falls back, and --follow finds moved code" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = verify_repo(scratch)
  let home = scratch.dir("pstack-verify-home-")
  let bin = bin_with(scratch, ["git"])
  let skill = "\{repo}/.claude/skills/verify-lease"
  let base = sh(repo, "git rev-parse HEAD").trim(chars="\n").to_owned()
  // no sync commit recorded: the last commit that changed the skill
  let (code, out, _) = run_with_path(
    [
      "verify", "coverage", "--skill", skill, "--record", "--files", "src/lease.rs",
      "--symbols", "acquire", "--write",
    ],
    home,
    bin,
  )
  assert_eq(code, 0, msg=out)
  let _ = sh(
    repo, "git add -A && git commit -qm 'record coverage' && git mv src/lease.rs src/leases.rs && git commit -qm 'move the lease' && printf 'fn renew() { acquire(); }\\n' > src/renew.rs && git add -A && git commit -qm 'renew calls acquire'",
  )
  let recorded = sh(repo, "git rev-parse HEAD~2").trim(chars="\n").to_owned()
  let (code, out, err) = run_with_path(
    ["verify", "sync-diff", "--skill", skill, "--follow"],
    home,
    bin,
  )
  assert_eq((code, err), (0, ""), msg=out)
  let a = answer_of(out)
  assert_eq(a.get("sync"), Some(Json::string(recorded)))
  guard a.get("sync_source") is Some(String(source)) else { fail(out) }
  assert_true(source.has_prefix("the skill records no sync commit"), msg=source)
  guard a.get("commits") is Some(Array([Object(c)])) else { fail(out) }
  assert_eq(c.get("subject"), Some(Json::string("move the lease")))
  guard a.get("moved") is Some(Array([Object(m)])) else { fail(out) }
  assert_eq(m.get("to"), Some(Json::string("src/leases.rs")))
  guard a.get("found") is Some(Array(found)) else { fail(out) }
  let paths = found.map(f => f.stringify())
  assert_true(paths.iter().any(p => p.contains("src/renew.rs")), msg=out)
  assert_false(paths.iter().any(p => p.contains("SKILL.md")), msg=out)
  // the recorded sync commit, up to --to
  let (code, out, _) = run_with_path(
    [
      "verify", "coverage", "--skill", skill, "--record", "--commit", base, "--write",
    ],
    home,
    bin,
  )
  assert_eq(code, 0, msg=out)
  let (code, out, _) = run_with_path(
    ["verify", "sync-diff", "--skill", skill, "--to", recorded],
    home,
    bin,
  )
  assert_eq(code, 0, msg=out)
  let a = answer_of(out)
  assert_eq(a.get("sync_source"), Some(Json::string("recorded")))
  assert_eq(a.get("commits"), Some(Json::array([])))
}

///|
async test "verify scope sorts a diff's paths inside and outside the verification's files; refusals" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = verify_repo(scratch)
  let home = scratch.dir("pstack-verify-home-")
  let bin = bin_with(scratch, ["git"])
  let skill = "\{repo}/.claude/skills/verify-lease"
  let (code, out, _) = run_with_path(
    [
      "verify", "coverage", "--skill", skill, "--record", "--verification", "specs/Lease.tla",
      "--write",
    ],
    home,
    bin,
  )
  assert_eq(code, 0, msg=out)
  let _ = sh(
    repo, "git add -A && git commit -qm record && echo next >> specs/Lease.tla && git commit -qam model && echo fix >> src/lease.rs && git commit -qam product",
  )
  let (code, out, err) = run_with_path(
    ["verify", "scope", "--skill", skill, "--diff", "HEAD~2..HEAD~1"],
    home,
    bin,
  )
  assert_eq((code, err), (0, ""), msg=out)
  let a = answer_of(out)
  assert_eq(a.get("ok"), Some(Json::boolean(true)))
  assert_eq(
    a.get("inside"),
    Some(Json::array([Json::string("specs/Lease.tla")])),
  )
  let (code, out, _) = run_with_path(
    ["verify", "scope", "--skill", skill, "--diff", "HEAD~3..HEAD"],
    home,
    bin,
  )
  assert_eq(code, 0, msg=out)
  let a = answer_of(out)
  assert_eq(a.get("ok"), Some(Json::boolean(false)))
  assert_eq(a.get("outside"), Some(Json::array([Json::string("src/lease.rs")])))
  // refusals: no --diff (usage), no SKILL.md (not_found), no git (missing_tool)
  let (code, _, _) = run_with_path(
    ["verify", "scope", "--skill", skill],
    home,
    bin,
  )
  assert_eq(code, 2)
  let (code, _, _) = run_with_path(
    ["verify", "sync-diff", "--skill", "\{repo}/src"],
    home,
    bin,
  )
  assert_eq(code, 6)
  let (code, _, _) = run_isolated(
    ["verify", "scope", "--skill", skill, "--diff", "HEAD~1..HEAD"],
    home,
  )
  assert_eq(code, 7)
}
