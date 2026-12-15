///|
async test "commits check runs the check at each commit in a scratch copy and names the first red" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-commits-")
  let _ = sh(
    dir,
    (
      #|git init -q -b main repo && cd repo && echo base > t && git add t && git commit -qm base &&
      #|echo red > t && git commit -qam 'Add a failing test' &&
      #|echo green > t && git commit -qam 'Fix it' && echo wip > untracked
    ),
  )
  let repo = "\{dir}/repo"
  let head = sh(repo, "git rev-parse HEAD")
  let home = scratch.dir("pstack-commits-home-")
  let (code, out, err) = run_with_path(
    [
      "commits", "check", "--repo", repo, "--base", "main~2", "--run", "read x < t; [ \"$x\" = green ] && [ ! -e untracked ] && [ -n \"$PSTACK_COMMIT\" ]",
    ],
    home,
    bin_with(scratch, ["git", "sh"]),
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("commits") is Some(Array(commits)) else { fail(out) }
  let passed = commits.map(c => {
    guard c is Object(c) && c.get("passed") is Some(p) else {
      return Json::null()
    }
    p
  })
  assert_eq(passed, [Json::boolean(false), Json::boolean(true)])
  guard commits[0] is Object(first) else { fail(out) }
  assert_eq(a.get("first_red"), first.get("sha"))
  assert_eq(a.get("head_passed"), Some(Json::boolean(true)))
  // the repository is as it was: HEAD, index and working tree
  assert_eq(sh(repo, "git rev-parse HEAD"), head)
  assert_eq(sh(repo, "git status --porcelain"), "?? untracked\n")
}

///|
async test "idempotence check names each file the second run changed, and never writes the state" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-idem-")
  put("\{dir}/state/log", "start\n")
  put("\{dir}/state/.hidden/conf", "x\n")
  let home = scratch.dir("pstack-idem-home-")
  let bin = bin_with(scratch, ["sh"])
  let (code, out, err) = run_with_path(
    [
      "idempotence",
      "check",
      "--run",
      "echo again >> log; [ -f .hidden/conf ]",
      "--state",
      "\{dir}/state",
    ],
    home,
    bin,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("unchanged"), Some(Json::boolean(false)))
  assert_eq(
    a.get("second_run"),
    Some(
      Json::object({
        "changed": Json::array([Json::string("log")]),
        "added": Json::array([]),
        "removed": Json::array([]),
      }),
    ),
  )
  assert_true(out.contains("\"exit_code\":0"), msg=out)
  assert_eq(@fs.read_text("\{dir}/state/log"), "start\n")
  let (_, out, _) = run_with_path(
    [
      "idempotence",
      "check",
      "--run",
      "echo set > log",
      "--state",
      "\{dir}/state",
    ],
    home,
    bin,
  )
  assert_eq(answer_of(out).get("unchanged"), Some(Json::boolean(true)))
}

///|
async test "help temporary-files names the directory a command works in, gone when it ends" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let state = scratch.dir("pstack-state-")
  let (_, out, _) = run([
    "idempotence", "check", "--run", "pwd", "--state", state,
  ])
  guard answer_of(out).get("runs") is Some(Array([Object(first), ..])) &&
    first.get("output") is Some(String(copy)) else {
    fail(out)
  }
  let parts = copy.split("/").filter(part => part.has_prefix("pstack-"))
  guard parts.next() is Some(name) else { fail(copy) }
  assert_false(@fs.exists("/tmp/\{name}"), msg=copy)
  guard name.split(".").to_array() is [prefix, _, _] else { fail(copy) }
  let (code, page, _) = run(["help", "temporary-files"])
  assert_eq(code, 0)
  assert_true(page.contains("`/tmp/\{prefix}.<pid>.<hex>`"), msg=page)
}

///|
async test "findings rerun answers each finding's fresh output beside the reported one" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-findings-")
  @fs.mkdir("\{dir}/wt")
  put("\{dir}/wt/input", "boom\n")
  put(
    "\{dir}/findings.json",
    (
      #|{"findings": [
      #|  {"title": "crashes", "worktree": "WT", "command": "read x < input; echo $x; exit 1", "output": "boom\n"},
      #|  {"title": "stale", "worktree": "WT", "command": "echo now", "output": "then"},
      #|  {"title": "gone", "worktree": "WT/none", "command": "echo x"},
      #|  {"title": "hangs", "worktree": "WT", "command": "sleep 5"}
      #|]}
    ).replace_all(old="WT", new="\{dir}/wt"),
  )
  let home = scratch.dir("pstack-findings-home-")
  let (code, out, err) = run_with_path(
    ["findings", "rerun", "--file", "\{dir}/findings.json", "--timeout", "1"],
    home,
    bin_with(scratch, ["sh", "sleep"]),
  )
  assert_eq((code, err), (0, ""))
  guard answer_of(out).get("findings") is Some(Array(rows)) else { fail(out) }
  assert_eq(rows.length(), 4)
  guard rows[0] is Object(crashes) &&
    rows[1] is Object(stale) &&
    rows[2] is Object(gone) &&
    rows[3] is Object(hangs) else {
    fail(out)
  }
  assert_eq(crashes.get("exit_code"), Some(Json::number(1.0)))
  assert_eq(crashes.get("same"), Some(Json::boolean(true)))
  assert_eq(stale.get("same"), Some(Json::boolean(false)))
  assert_eq(stale.get("output"), Some(Json::string("now\n")))
  assert_true(gone.get("error") is Some(String(_)), msg=out)
  assert_eq(hangs.get("timed_out"), Some(Json::boolean(true)))
}

///|
async test "the commands that run a check refuse: usage, bad_input, not_found, missing_tool" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-runs-bad-")
  let _ = sh(
    dir, "git init -q -b main repo && cd repo && git commit -q --allow-empty -m a && git commit -q --allow-empty -m b",
  )
  @fs.mkdir("\{dir}/state")
  put("\{dir}/one.json", "[{\"worktree\": \"\{dir}\", \"command\": \"true\"}]")
  put("\{dir}/bad.json", "[{\"command\": \"true\"}]")
  let repo = "\{dir}/repo"
  let git_sh = bin_with(scratch, ["git", "sh"])
  for
    case in [
      (["commits", "check", "--repo", repo, "--base", "main"], git_sh, 2),
      (["idempotence", "check", "--run", "true"], git_sh, 2),
      (["findings", "rerun"], git_sh, 2),
      (
        ["findings", "rerun", "--file", "\{dir}/one.json", "--timeout", "0"],
        git_sh,
        3,
      ),
      (["findings", "rerun", "--file", "\{dir}/bad.json"], git_sh, 3),
      (
        ["commits", "check", "--repo", repo, "--base", "nope", "--run", "true"],
        git_sh,
        6,
      ),
      (
        ["idempotence", "check", "--run", "true", "--state", "\{dir}/none"],
        git_sh,
        6,
      ),
      (["findings", "rerun", "--file", "\{dir}/none.json"], git_sh, 6),
      (
        [
          "commits", "check", "--repo", repo, "--base", "main~1", "--run", "true",
        ],
        bin_with(scratch, []),
        7,
      ),
      (
        [
          "commits", "check", "--repo", repo, "--base", "main~1", "--run", "true",
        ],
        bin_with(scratch, ["git"]),
        7,
      ),
      (
        ["idempotence", "check", "--run", "true", "--state", "\{dir}/state"],
        bin_with(scratch, []),
        7,
      ),
      (
        ["findings", "rerun", "--file", "\{dir}/one.json"],
        bin_with(scratch, []),
        7,
      ),
    ] {
    let (args, bin, want) = case
    let (code, out, _) = run_with_path(args, dir, bin)
    assert_eq(code, want, msg="\{args.join(" ")}: \{out}")
  }
}
