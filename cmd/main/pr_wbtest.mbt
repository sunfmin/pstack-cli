///|
/// One PR as `gh pr view --json` writes it: `state` OPEN, MERGED or CLOSED,
/// `check` a CheckRun's status and conclusion.
fn gh_pr(
  number : Int32,
  state~ : String = "OPEN",
  base~ : String = "main",
  head~ : String = "feat",
  draft~ : Bool = false,
  status~ : String = "COMPLETED",
  conclusion~ : String = "SUCCESS",
  decision~ : String = "APPROVED",
  comment~ : String = "",
) -> String {
  let comments = if comment == "" {
    "[]"
  } else {
    "[{\"author\":{\"login\":\"verifier\"},\"body\":\"\{comment}\",\"createdAt\":\"2026-12-01T00:00:00Z\"}]"
  }
  "{\"number\":\{number},\"title\":\"fix(watch): stop\",\"state\":\"\{state}\",\"isDraft\":\{draft},\"mergedAt\":null,\"baseRefName\":\"\{base}\",\"headRefName\":\"\{head}\",\"headRefOid\":\"abc\",\"mergeable\":\"MERGEABLE\",\"mergeStateStatus\":\"CLEAN\",\"reviewDecision\":\"\{decision}\",\"reviewRequests\":[],\"statusCheckRollup\":[{\"__typename\":\"CheckRun\",\"name\":\"ci\",\"status\":\"\{status}\",\"conclusion\":\"\{conclusion}\"}],\"autoMergeRequest\":null,\"body\":\"## Why\\nx\",\"commits\":[{\"oid\":\"c1\",\"messageHeadline\":\"one\"}],\"comments\":\{comments},\"reviews\":[]}"
}

///|
/// The field `key` of the first PR status in an answer's `prs`, `pr` or
/// `stack`, as JSON text.
fn field_of(a : Map[String, Json], key : String) -> String {
  match a.get(key) {
    Some(j) => j.stringify()
    None => "<none>"
  }
}

///|
/// The real binary with `args`, HOME the fixture and PATH only `bin`, while
/// `/bin/sh` copies `next` over `view` after a second: the user's loop
/// refreshing gh's file.
async fn run_refreshed(
  args : Array[String],
  home : String,
  bin : String,
  next : String,
  view : String,
) -> (Int32, String) {
  let ran = @process.run(
    "/bin/sh",
    [
      "-c",
      "(/bin/sleep 1; /bin/cp \"\{next}\" \"\{view}\") & exec \"$0\" \"$@\"",
      binary(),
    ] +
    args,
    inherit_env=false,
    extra_env={ "HOME": home, "PATH": bin },
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  (ran.exit_code, ran.stdout_text())
}

///|
async test "pr snapshot answers each PR's state, checks, review and comments from gh's file" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = scratch.dir("pstack-pr-")
  let view = "\{home}/prs.json"
  @fs.write_text(
    view,
    "[" +
    gh_pr(1, state="MERGED", head="a") +
    "," +
    gh_pr(2, base="a", head="b", draft=true, comment="PASS") +
    "," +
    gh_pr(3, status="IN_PROGRESS", conclusion="", decision="REVIEW_REQUIRED") +
    "," +
    gh_pr(4, state="CLOSED", conclusion="FAILURE", decision="CHANGES_REQUESTED") +
    "]",
  )
  let bin = bin_with(scratch, [])
  let (code, out, err) = run_with_path(
    ["pr", "snapshot", "--view", view, "--trunk", "main"],
    home,
    bin,
  )
  assert_eq((code, err), (0, ""))
  guard answer_of(out).get("prs") is Some(Array(prs)) && prs.length() == 4 else {
    fail(out)
  }
  let at = fn(i : Int32) {
    guard prs[i] is Object(o) else { Map([]) }
    o
  }
  assert_eq(field_of(at(0), "landing"), "\"merged-to-trunk\"")
  assert_eq(field_of(at(0), "verdict"), "\"MERGED\"")
  assert_eq(field_of(at(1), "state"), "\"draft\"")
  assert_eq(field_of(at(1), "verdict"), "\"BLOCKER\"")
  assert_true(field_of(at(1), "posted_verdict").contains("\"PASS\""))
  assert_true(field_of(at(2), "checks").contains("\"pending\":[\"ci\"]"))
  assert_eq(field_of(at(2), "review"), "\"requested\"")
  assert_eq(field_of(at(2), "verdict"), "\"WAITING\"")
  assert_eq(field_of(at(3), "state"), "\"closed\"")
  assert_true(field_of(at(3), "checks").contains("\"failing\":[\"ci\"]"))
  assert_eq(field_of(at(3), "review"), "\"changes_requested\"")
  assert_true(field_of(at(0), "commits").contains("one"))
  assert_eq(field_of(answer_of(out), "unchecked"), "[]")
  // one PR by --pr; one the file lacks; a missing file; not gh's JSON
  let (code, out, _) = run_with_path(
    ["pr", "snapshot", "--view", view, "--pr", "3"],
    home,
    bin,
  )
  assert_eq(code, 0)
  assert_true(out.contains("\"number\":3") && !out.contains("\"number\":1"))
  assert_true(
    field_of(answer_of(out), "unchecked").contains("no --trunk given"),
    msg=out,
  )
  let (code, _, _) = run_with_path(
    ["pr", "snapshot", "--view", view, "--pr", "9"],
    home,
    bin,
  )
  assert_eq(code, 6)
  let (code, _, _) = run_with_path(
    ["pr", "snapshot", "--view", "\{home}/none.json"],
    home,
    bin,
  )
  assert_eq(code, 6)
  @fs.write_text("\{home}/bad.json", "[{\"number\":1}]")
  let (code, out, _) = run_with_path(
    ["pr", "snapshot", "--view", "\{home}/bad.json"],
    home,
    bin,
  )
  assert_eq(code, 3)
  assert_true(out.contains("gh pr view"), msg=out)
  let (code, _, _) = run_with_path(["pr", "snapshot"], home, bin)
  assert_eq(code, 2)
}

///|
async test "pr watch answers a verdict once, the change it sees, or TIMEOUT at its limit" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = scratch.dir("pstack-watch-")
  let view = "\{home}/pr.json"
  let pending = gh_pr(7, status="IN_PROGRESS", conclusion="")
  @fs.write_text(view, pending)
  @fs.write_text("\{home}/green.json", gh_pr(7))
  let bin = bin_with(scratch, [])
  let (code, out, err) = run_with_path(
    ["pr", "watch", "--view", view, "--status-only"],
    home,
    bin,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(field_of(a, "verdict"), "\"WAITING\"")
  assert_eq(field_of(a, "reads"), "1")
  // nothing changes within the limit
  let (code, out, _) = run_with_path(
    ["pr", "watch", "--view", view, "--limit", "1", "--interval", "1"],
    home,
    bin,
  )
  assert_eq(code, 0)
  assert_eq(field_of(answer_of(out), "verdict"), "\"TIMEOUT\"")
  // the user's loop refreshes the file: checks pass, it is READY
  let (code, out) = run_refreshed(
    ["pr", "watch", "--view", view, "--limit", "20", "--interval", "1"],
    home,
    bin,
    "\{home}/green.json",
    view,
  )
  assert_eq(code, 0)
  let a = answer_of(out)
  assert_eq(field_of(a, "verdict"), "\"READY\"", msg=out)
  assert_eq(field_of(a, "from"), "\"WAITING\"")
  assert_eq(field_of(a, "changed"), "true")
  // bounds, and a file of several PRs with none named
  let (code, _, _) = run_with_path(
    ["pr", "watch", "--view", view, "--limit", "0"],
    home,
    bin,
  )
  assert_eq(code, 3)
  @fs.write_text("\{home}/two.json", "[" + gh_pr(1) + "," + gh_pr(2) + "]")
  let (code, _, _) = run_with_path(
    ["pr", "watch", "--view", "\{home}/two.json", "--status-only"],
    home,
    bin,
  )
  assert_eq(code, 2)
}

///|
async test "pr watch on a stack: discovered from the current branch with git, ADVANCE, COMPLETE, missing_tool without git" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-stack-")
  let _ = sh(
    dir, "git init -q -b b repo && cd repo && git commit -q --allow-empty -m x",
  )
  let repo = "\{dir}/repo"
  let view = "\{dir}/prs.json"
  let stack = fn(first : String) {
    "[" +
    first +
    "," +
    gh_pr(2, base="a", head="b", comment="PASS") +
    "," +
    gh_pr(3, base="b", head="c", status="QUEUED", conclusion="") +
    "," +
    gh_pr(9, head="z") +
    "]"
  }
  @fs.write_text(view, stack(gh_pr(1, head="a", comment="PASS+NOTES")))
  // discovered through the current branch `b`
  let (code, out, err) = run_with_path(
    ["pr", "watch", "--view", view, "--stack", "--repo", repo, "--status-only"],
    dir,
    bin_with(scratch, ["git"]),
  )
  assert_eq((code, err), (0, ""))
  guard answer_of(out).get("stack") is Some(Object(s)) else { fail(out) }
  guard s.get("prs") is Some(Array(prs)) else { fail(out) }
  assert_eq(prs.length(), 3)
  assert_eq(field_of(s, "run"), "[1,2]")
  assert_eq(field_of(s, "ceiling"), "2")
  assert_eq(field_of(s, "verdict"), "\"WAITING\"")
  let (code, out, _) = run_with_path(
    ["pr", "watch", "--view", view, "--stack", "--repo", repo, "--status-only"],
    dir,
    bin_with(scratch, []),
  )
  assert_eq(code, 7)
  assert_true(out.contains("missing_tool"), msg=out)
  // a frozen queue: the bottom merges, ADVANCE
  @fs.write_text("\{dir}/next.json", stack(gh_pr(1, state="MERGED", head="a")))
  let (code, out) = run_refreshed(
    [
      "pr", "watch", "--view", view, "--stack-prs", "1,2,3", "--limit", "20", "--interval",
      "1",
    ],
    dir,
    bin_with(scratch, []),
    "\{dir}/next.json",
    view,
  )
  assert_eq(code, 0)
  assert_eq(field_of(answer_of(out), "verdict"), "\"ADVANCE\"", msg=out)
  @fs.write_text(
    view,
    "[" + gh_pr(1, state="MERGED") + "," + gh_pr(2, state="MERGED") + "]",
  )
  let (code, out, _) = run_with_path(
    ["pr", "watch", "--view", view, "--stack-prs", "1,2"],
    dir,
    bin_with(scratch, []),
  )
  assert_eq(code, 0)
  assert_eq(field_of(answer_of(out), "verdict"), "\"COMPLETE\"", msg=out)
  let (code, _, _) = run_with_path(
    ["pr", "watch", "--view", view, "--stack-prs", "1,x"],
    dir,
    bin_with(scratch, []),
  )
  assert_eq(code, 3)
  let (code, _, _) = run_with_path(
    ["pr", "watch", "--view", view, "--stack-prs", "1,5", "--status-only"],
    dir,
    bin_with(scratch, []),
  )
  assert_eq(code, 6)
}

///|
async test "pr lint checks the title pattern, the headings in order and the line cap" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = scratch.dir("pstack-lint-")
  let body = "\{home}/body.md"
  @fs.write_text(body, "## Why\nx\n\n## Verification\nran it\n")
  let bin = bin_with(scratch, [])
  let (code, out, err) = run_with_path(
    ["pr", "lint", "--title", "fix(watch): stop at READY", "--body", body],
    home,
    bin,
  )
  assert_eq((code, err), (0, ""))
  assert_eq(field_of(answer_of(out), "ok"), "true")
  @fs.write_text(body, "## Verification\nx\n## Why\n" + "y\n".repeat(40))
  let (code, out, _) = run_with_path(
    ["pr", "lint", "--title", "Stop at READY", "--body", body],
    home,
    bin,
  )
  assert_eq(code, 0)
  let a = answer_of(out)
  assert_eq(field_of(a, "ok"), "false")
  assert_eq(field_of(a, "lines"), "43")
  guard a.get("body") is Some(Array(faults)) else { fail(out) }
  assert_eq(faults.length(), 2, msg=out)
  let (code, _, _) = run_with_path(
    ["pr", "lint", "--title", "x", "--body", "\{home}/none.md"],
    home,
    bin,
  )
  assert_eq(code, 6)
  let (code, _, _) = run_with_path(["pr", "lint", "--body", body], home, bin)
  assert_eq(code, 2)
}

///|
async test "forge resolve answers origin with it on PATH and gh without, never running it" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-forge-")
  let _ = sh(
    dir, "git init -q repo && git -C repo remote add origin https://example.com/o/r.git",
  )
  let repo = "\{dir}/repo"
  let (code, out, err) = run_with_path(
    ["forge", "resolve", "--repo", repo],
    dir,
    bin_with(scratch, ["git"]),
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(field_of(a, "forge"), "\"gh\"")
  assert_eq(field_of(a, "remote"), "\"https://example.com/o/r.git\"")
  assert_true(field_of(a, "fallback").contains("not on PATH"))
  // an `origin` that would leave a mark if run
  let bin = bin_with(scratch, ["git"])
  @fs.write_text("\{bin}/origin", "#!/bin/sh\ntouch \{dir}/origin-ran\n")
  let _ = sh(bin, "chmod +x origin")
  let (code, out, _) = run_with_path(
    ["forge", "resolve", "--repo", repo],
    dir,
    bin,
  )
  assert_eq(code, 0)
  let a = answer_of(out)
  assert_eq(field_of(a, "forge"), "\"origin\"")
  assert_eq(field_of(a, "fallback"), "null")
  assert_true(field_of(a, "unchecked").contains("origin pr view"))
  assert_false(@fs.exists("\{dir}/origin-ran"))
  let (code, _, _) = run_with_path(
    ["forge", "resolve", "--repo", dir],
    dir,
    bin_with(scratch, ["git"]),
  )
  assert_eq(code, 6)
  let (code, _, _) = run_with_path(
    ["forge", "resolve", "--repo", repo],
    dir,
    bin_with(scratch, []),
  )
  assert_eq(code, 7)
}

///|
async test "branch state reports the branch, commits ahead, diffstat and what is uncommitted" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-branch-")
  let _ = sh(
    dir,
    (
      #|git init -q -b main repo && cd repo &&
      #|echo a > a && git add a && git commit -qm base &&
      #|git update-ref refs/remotes/origin/main HEAD &&
      #|git checkout -qb feat && printf 'a\nb\n' > a && git commit -qam 'fix(a): add b' &&
      #|echo c > c && echo d > a
    ),
  )
  let repo = "\{dir}/repo"
  let (code, out, err) = run_with_path(
    ["branch", "state", "--repo", repo],
    dir,
    bin_with(scratch, ["git"]),
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(field_of(a, "branch"), "\"feat\"")
  assert_eq(field_of(a, "base"), "\"origin/main\"")
  assert_true(field_of(a, "ahead").contains("fix(a): add b"))
  assert_eq(field_of(a, "behind"), "0")
  assert_eq(
    field_of(a, "diffstat"),
    "[{\"path\":\"a\",\"added\":1,\"deleted\":0}]",
  )
  assert_true(field_of(a, "uncommitted").contains("\"wip:1\""), msg=out)
  let (code, _, _) = run_with_path(
    ["branch", "state", "--repo", repo, "--base", "nope"],
    dir,
    bin_with(scratch, ["git"]),
  )
  assert_eq(code, 6)
  let (code, _, _) = run_with_path(
    ["branch", "state", "--repo", dir],
    dir,
    bin_with(scratch, ["git"]),
  )
  assert_eq(code, 6)
  let (code, _, _) = run_with_path(
    ["branch", "state", "--repo", repo],
    dir,
    bin_with(scratch, []),
  )
  assert_eq(code, 7)
}

///|
async test "patch compare: a restack keeps the patch id, an edit names its file" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-patch-")
  let _ = sh(
    dir,
    (
      #|git init -q -b main repo && cd repo &&
      #|printf '1\n2\n3\n4\n5\n6\n7\n8\n9\n' > a && echo x > t && git add a t && git commit -qm base &&
      #|git checkout -qb pr && sed 's/^8$/eight/' a > a2 && mv a2 a && git commit -qam change && git tag verdict &&
      #|git checkout -q main && sed 's/^1$/one/' a > a2 && mv a2 a && git commit -qam trunk &&
      #|git checkout -q pr && git rebase -q main && git tag restacked &&
      #|echo y > t && git commit -qam more && git tag edited
    ),
  )
  let repo = "\{dir}/repo"
  let bin = bin_with(scratch, ["git"])
  let (code, out, err) = run_with_path(
    ["patch", "compare", "--repo", repo, "--a", "verdict", "--b", "restacked"],
    dir,
    bin,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(field_of(a, "match"), "true", msg=out)
  assert_eq(field_of(a, "files"), "[]")
  let (code, out, _) = run_with_path(
    [
      "patch", "compare", "--repo", repo, "--a", "verdict", "--a-base", "verdict^",
      "--b", "edited", "--b-base", "main",
    ],
    dir,
    bin,
  )
  assert_eq(code, 0)
  let a = answer_of(out)
  assert_eq(field_of(a, "match"), "false")
  assert_eq(field_of(a, "files"), "[\"t\"]")
  let (code, _, _) = run_with_path(
    ["patch", "compare", "--repo", repo, "--a", "nope", "--b", "edited"],
    dir,
    bin,
  )
  assert_eq(code, 6)
  let (code, _, _) = run_with_path(
    ["patch", "compare", "--repo", repo, "--a", "verdict"],
    dir,
    bin,
  )
  assert_eq(code, 2)
  let (code, _, _) = run_with_path(
    ["patch", "compare", "--repo", repo, "--a", "verdict", "--b", "edited"],
    dir,
    bin_with(scratch, []),
  )
  assert_eq(code, 7)
}
