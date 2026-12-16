///|
/// The binary built for native: the path of its executable.
async fn binary() -> String {
  let built = @process.run(
    "moon",
    ["build", "--target", "native", "cmd/main"],
    stdout=Collect,
    stderr=Collect,
  )
  let path = built
    .stdout_text()
    .split("\n")
    .filter_map(line => {
      let line = line.trim()
      if line.has_suffix("main.exe") {
        line.split(" ").to_array().last().map(path => path.to_owned())
      } else {
        None
      }
    })
  guard path.next() is Some(path) else {
    fail("`moon build` named no main.exe: \{built.stdout_text()}")
  }
  path
}

///|
/// What the real binary answers `args`: its exit code, stdout and stderr.
/// `exe` is the binary already built, when a test has it.
async fn run(args : Array[String], exe? : String) -> (Int32, String, String) {
  let exe = match exe {
    Some(exe) => exe
    None => binary()
  }
  let ran = @process.run(
    exe,
    args,
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  (ran.exit_code, ran.stdout_text(), ran.stderr_text())
}

///|
async test "doctor answers its findings, exit 0" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let (code, out, err) = run(["doctor"])
  assert_eq((code, err), (0, ""))
  assert_eq(@json.parse(out), { "findings": [] })
  // with nothing on PATH, it names git and du, each with its fix
  let (code, out, _) = run_isolated(["doctor"], scratch.dir("pstack-doc-"))
  assert_eq(code, 0)
  let answer : @core.Answer = @json.from_json(@json.parse(out))
  guard answer is Doctor(findings~) else { fail(out) }
  let named = findings.map(f => f.finding)
  assert_true(named.length() >= 8, msg=named.join("; "))
  assert_true(named[0].contains("`git`"))
  assert_true(named.iter().any(f => f.contains("`ffmpeg`")))
  assert_true(named.iter().any(f => f.contains("`drawtext`")))
  // each missing program is one finding, however many commands lose by it
  assert_eq(
    named.iter().filter(f => f.has_prefix("`sh` is not on PATH")).count(),
    1,
  )
}

///|
async test "--version names the binary and its stamped version" {
  let (code, out, err) = run(["--version"])
  assert_eq((code, err), (0, ""))
  assert_true(out.has_prefix("\{@core.binary} 0.1.0"), msg=out)
}

///|
async test "--help answers the manual's index" {
  let (code, out, err) = run(["--help"])
  assert_eq((code, err), (0, ""))
  assert_eq(out, manual().index())
}

///|
async test "a command there is not is refused: usage, exit 2" {
  let (code, out, err) = run(["nosuch"])
  assert_eq((code, err), (2, ""))
  let answer : @core.Answer = @json.from_json(@json.parse(out))
  guard answer is Refused(faults~, ..) && faults.length() == 1 else {
    fail("not one fault: \{out}")
  }
  assert_eq(faults[0].code, Usage)
  assert_eq(
    faults[0].fix,
    "run `\{@core.binary} --help`, then the command with what it takes",
  )
}

///|
test "the manual is whole" {
  @help.check(manual())
}

///|
async test "every command refuses an option it does not take, exit 2" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = scratch.dir("pstack-usage-")
  for
    words in [
      ["doctor"],
      ["coverage"],
      ["help"],
      ["recall", "search"],
      ["decision", "log"],
      ["decision", "check"],
      ["decision", "unlog"],
      ["decision", "runs"],
      ["decision", "evidence"],
      ["transcript", "actions"],
      ["eval", "opens"],
      ["eval", "blind"],
      ["eval", "blind-check"],
      ["eval", "scorecard"],
      ["bench", "compare"],
      ["bench", "host"],
      ["bench", "bound"],
      ["models", "resolve"],
      ["swarm", "check"],
      ["worktree", "inventory"],
      ["worktree", "alloc"],
      ["disk", "snapshot"],
      ["trace", "load"],
      ["trace", "diff"],
      ["image", "diff"],
      ["video", "render"],
      ["video", "check"],
      ["upstream", "diff"],
      ["settings", "show"],
      ["settings", "get"],
      ["settings", "apply"],
      ["skills", "find"],
      ["skill", "check"],
      ["skill", "lint"],
      ["skill", "locate"],
      ["skill", "fork"],
      ["harness", "detect"],
      ["featuremap", "check"],
      ["evidence", "check"],
      ["benny", "config", "check"],
      ["benny", "config", "init"],
      ["benny", "coords"],
      ["benny", "verdict"],
      ["benny", "marker"],
      ["benny", "pack", "sync"],
      ["benny", "settings", "enable"],
      ["benny", "prompt", "render"],
      ["benny", "committed"],
      ["benny", "artifacts", "prune"],
      ["benny", "artifacts", "check"],
      ["fix", "revisions"],
      ["pr", "snapshot"],
      ["pr", "watch"],
      ["pr", "lint"],
      ["forge", "resolve"],
      ["branch", "state"],
      ["patch", "compare"],
      ["botui", "slug"],
      ["botui", "check-url"],
      ["botui", "config"],
      ["botui", "wake"],
      ["tailnet", "urls"],
      ["diff", "stat"],
      ["scope", "diff"],
      ["comments", "scan"],
      ["refs", "count"],
      ["history", "log"],
      ["prose", "lint"],
      ["prose", "inventory"],
      ["text", "repeats"],
      ["ts", "scan"],
      ["rules", "check"],
      ["deps", "pin"],
      ["commits", "check"],
      ["idempotence", "check"],
      ["findings", "rerun"],
    ] {
    let (code, out, _) = run_isolated(words + ["--no-such-option"], home)
    assert_eq(code, 2, msg=words.join(" "))
    assert_true(out.contains("\"code\":\"usage\""), msg=out)
  }
}
