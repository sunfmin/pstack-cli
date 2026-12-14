///|
/// Runs `script` with `/bin/sh` in `dir`, git isolated from the caller's
/// config and from any repository above `dir`; fails the test when it fails.
async fn sh(dir : String, script : String) -> String {
  let ran = @process.run(
    "/bin/sh",
    ["-c", script],
    cwd=dir,
    extra_env={
      "GIT_CONFIG_GLOBAL": "/dev/null",
      "GIT_CONFIG_NOSYSTEM": "1",
      "GIT_CEILING_DIRECTORIES": dir,
      "GIT_AUTHOR_NAME": "t",
      "GIT_AUTHOR_EMAIL": "t@example.com",
      "GIT_COMMITTER_NAME": "t",
      "GIT_COMMITTER_EMAIL": "t@example.com",
    },
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  if ran.exit_code != 0 {
    fail("`\{script}` failed: \{ran.stderr_text()}")
  }
  ran.stdout_text()
}

///|
/// A directory to put first on PATH holding only `programs`, linked to the
/// machine's own.
async fn bin_with(scratch : Scratch, programs : Array[String]) -> String {
  let bin = scratch.dir("pstack-bin-")
  for p in programs {
    let _ = sh(bin, "ln -s \"$(command -v \{p})\" \{p}")
  }
  bin
}

///|
/// The real binary run with `HOME` the fixture's and `PATH` only `bin`.
async fn run_with_path(
  args : Array[String],
  home : String,
  bin : String,
) -> (Int32, String, String) {
  let ran = @process.run(
    binary(),
    args,
    inherit_env=false,
    extra_env={
      "HOME": home,
      "PATH": bin,
      "GIT_CONFIG_GLOBAL": "/dev/null",
      "GIT_CONFIG_NOSYSTEM": "1",
    },
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  (ran.exit_code, ran.stdout_text(), ran.stderr_text())
}

///|
/// A repository with a base `origin/main`, and three worktrees: one merged
/// and clean, one with tracked edits, one unmerged with only scratch files.
async fn worktree_repo(scratch : Scratch) -> String {
  let dir = scratch.dir("pstack-wt-")
  let _ = sh(
    dir,
    (
      #|git init -q -b main repo && cd repo &&
      #|echo a > a && git add a && git commit -qm a &&
      #|git update-ref refs/remotes/origin/main HEAD &&
      #|git worktree add -q ../merged -b merged &&
      #|git worktree add -q ../wip -b wip && echo b >> ../wip/a &&
      #|git worktree add -q ../ahead -b ahead && cd ../ahead && echo c > c && git add c && git commit -qm c && touch scratch
    ),
  )
  "\{dir}/repo"
}

///|
async test "worktree inventory classifies each worktree from git, never fetching" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = worktree_repo(scratch)
  let home = scratch.dir("pstack-wt-home-")
  let bin = bin_with(scratch, ["git", "du"])
  let (code, out, err) = run_with_path(
    ["worktree", "inventory", "--repo", repo],
    home,
    bin,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("base"), Some(Json::string("origin/main")))
  guard a.get("worktrees") is Some(Array(rows)) else { fail(out) }
  let by_branch : Map[String, Map[String, Json]] = Map([])
  for r in rows {
    guard r is Object(r) && r.get("branch") is Some(String(b)) else {
      fail(out)
    }
    by_branch[b] = r
  }
  assert_eq(by_branch.length(), 3)
  assert_eq(by_branch["merged"].get("bucket"), Some(Json::string("safe")))
  assert_eq(by_branch["merged"].get("merged"), Some(Json::boolean(true)))
  assert_eq(by_branch["wip"].get("dirty"), Some(Json::string("wip:1")))
  assert_eq(by_branch["wip"].get("bucket"), Some(Json::string("hold-wip")))
  assert_eq(by_branch["ahead"].get("dirty"), Some(Json::string("scratch:1")))
  assert_eq(by_branch["ahead"].get("bucket"), Some(Json::string("review")))
  assert_eq(by_branch["ahead"].get("remote"), Some(Json::string("no-remote")))
  assert_true(by_branch["ahead"].get("size_kb") is Some(Number(_, ..)))
}

///|
async test "worktree inventory: an open PR holds, no du says so, no git is missing_tool" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = worktree_repo(scratch)
  let home = scratch.dir("pstack-wt-home-")
  let prs = "\{home}/prs.json"
  @fs.write_text(
    prs, "[{\"number\":9,\"state\":\"OPEN\",\"headRefName\":\"ahead\"}]",
  )
  let (code, out, _) = run_with_path(
    ["worktree", "inventory", "--repo", repo, "--base", "main", "--prs", prs],
    home,
    bin_with(scratch, ["git"]),
  )
  assert_eq(code, 0)
  assert_true(out.contains("\"#9/open\""), msg=out)
  assert_true(out.contains("hold-open-pr"), msg=out)
  assert_true(out.contains("`du` is not on PATH"), msg=out)
  let (code, out, _) = run_with_path(
    ["worktree", "inventory", "--repo", repo],
    home,
    bin_with(scratch, []),
  )
  assert_eq(code, 7)
  assert_true(out.contains("missing_tool"), msg=out)
  let (code, _, _) = run_with_path(
    ["worktree", "inventory", "--repo", home],
    home,
    bin_with(scratch, ["git"]),
  )
  assert_eq(code, 6)
  let (code, _, _) = run_with_path(
    ["worktree", "inventory", "--repo", repo, "--base", "nope"],
    home,
    bin_with(scratch, ["git"]),
  )
  assert_eq(code, 6)
}

///|
async test "upstream diff names additions, edits and removals against a supplied checkout" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-up-")
  guard @catalog.file("skills/recall/SKILL.md") is Some(recall) &&
    recall.text() is Some(recall_text) &&
    @catalog.file("skills/why/SKILL.md") is Some(why) &&
    why.text() is Some(why_text) else {
    fail("no recall or why in the catalog")
  }
  let _ = sh(
    dir, "git init -q -b main up && mkdir -p up/skills/recall up/skills/why up/skills/newone",
  )
  // why exactly as pinned: no edit; recall changed; newone added
  @fs.write_text("\{dir}/up/skills/why/SKILL.md", why_text)
  @fs.write_text(
    "\{dir}/up/skills/recall/SKILL.md",
    recall_text + "one more line\n",
  )
  @fs.write_text("\{dir}/up/skills/newone/SKILL.md", "---\nname: newone\n---\n")
  let _ = sh(dir, "cd up && git add -A && git commit -qm x")
  let bin = bin_with(scratch, ["git"])
  let (code, out, err) = run_with_path(
    ["upstream", "diff", "--checkout", "\{dir}/up"],
    dir,
    bin,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("same"), Some(Json::boolean(false)))
  assert_eq(
    a.get("added"),
    Some(
      Json::array([
        Json::object({
          "path": Json::string("skills/newone/SKILL.md"),
          "blob": Json::string(@digest.git_blob("---\nname: newone\n---\n")),
        }),
      ]),
    ),
  )
  guard a.get("edited") is Some(Array(edited)) &&
    a.get("removed") is Some(Array(removed)) else {
    fail(out)
  }
  assert_eq(edited.length(), 1)
  assert_true(edited[0].stringify().contains("skills/recall/SKILL.md"))
  assert_true(
    removed.iter().any(r => r.stringify().contains("skills/bro/SKILL.md")),
  )
  assert_false(
    removed.iter().any(r => r.stringify().contains("skills/why/SKILL.md\"")),
  )
  guard a.get("skills") is Some(Array(skills)) else { fail(out) }
  assert_true(skills.contains(Json::string("newone")))
  assert_true(skills.contains(Json::string("recall")))
  // why/SKILL.md is as pinned, but its agents/openai.yaml is gone
  assert_true(skills.contains(Json::string("why")))
  // a revision the checkout lacks, and no --checkout
  let (code, _, _) = run_with_path(
    ["upstream", "diff", "--checkout", "\{dir}/up", "--rev", "deadbeef"],
    dir,
    bin,
  )
  assert_eq(code, 6)
  let (code, _, _) = run_with_path(["upstream", "diff"], dir, bin)
  assert_eq(code, 2)
  let (code, _, _) = run_with_path(
    ["upstream", "diff", "--checkout", "\{dir}/up"],
    dir,
    bin_with(scratch, []),
  )
  assert_eq(code, 7)
}

///|
async test "the binary runs git only to read: no fetch, push, pull or write" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = worktree_repo(scratch)
  let bin = scratch.dir("pstack-gitlog-")
  let real = sh(bin, "command -v git").trim(chars="\n").to_owned()
  let log = "\{bin}/calls.log"
  @fs.write_text(
    "\{bin}/git",
    "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \{log}\nexec \{real} \"$@\"\n",
  )
  let _ = sh(bin, "chmod +x git && ln -s \"$(command -v du)\" du")
  let home = scratch.dir("pstack-gitlog-home-")
  let (code, _, _) = run_with_path(
    ["worktree", "inventory", "--repo", repo],
    home,
    bin,
  )
  assert_eq(code, 0)
  let (code, _, _) = run_with_path(
    ["upstream", "diff", "--checkout", repo],
    home,
    bin,
  )
  assert_eq(code, 0)
  let target = benny_repo(scratch)
  let config = ".cursor/benny/configuration.yaml"
  for
    args in [
      [
        "benny", "committed", "--target", target, "--branch", "main", "--config",
        config,
      ],
      [
        "benny",
        "artifacts",
        "check",
        "--target",
        target,
        "--config",
        "\{target}/\{config}",
      ],
      [
        "fix", "revisions", "--repo", repo, "--pr-base", "main", "--pr-head", "HEAD",
      ],
      ["branch", "state", "--repo", repo],
      ["patch", "compare", "--repo", repo, "--a", "HEAD", "--b", "HEAD"],
      ["forge", "resolve", "--repo", repo],
    ] {
    let (code, _, _) = run_with_path(args, home, bin)
    assert_eq(code, 0, msg=args.join(" "))
  }
  for
    args in [
      ["diff", "stat", "--base", "main"],
      ["scope", "diff", "--base", "main", "--symbols"],
      ["comments", "scan", "--base", "main", "--since", "main"],
      ["refs", "count", "--symbol", "a"],
      ["history", "log", "--since", "2000-01-01", "--reverts"],
    ] {
    let (code, out, _) = run_with_path(args + ["--repo", repo], home, bin)
    assert_eq(code, 0, msg=out)
  }
  let reads = [
    "rev-parse", "symbolic-ref", "worktree list", "log", "merge-base", "status",
    "rev-list", "ls-tree", "ls-files", "diff", "patch-id", "remote get-url", "-c core.quotePath=false diff",
    "-c core.quotePath=false log", "-c core.quotePath=false grep",
  ]
  let calls = @fs.read_text(log)
    .split("\n")
    .map(l => l.to_owned())
    .filter(l => l != "")
    .collect()
  assert_true(calls.length() > 10)
  for call in calls {
    // `-C <dir> <subcommand> …`
    let words = call.split(" ").map(w => w.to_owned()).collect()
    let rest = words[2:].to_owned().join(" ")
    assert_true(reads.iter().any(r => rest.has_prefix(r)), msg=call)
  }
}

///|
async test "worktree inventory reads REMOTE, PR and LAST_CHAT offline: pushed, ahead, no-remote, detached, siblings apart" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-wt-state-")
  let _ = sh(
    dir,
    (
      #|git init -q -b main repo && cd repo &&
      #|echo a > a && git add a && git commit -qm a &&
      #|git update-ref refs/remotes/origin/main HEAD &&
      #|git worktree add -q ../pushed -b pushed &&
      #|git update-ref refs/remotes/origin/pushed HEAD &&
      #|git worktree add -q ../ahead -b ahead &&
      #|git update-ref refs/remotes/origin/ahead HEAD &&
      #|(cd ../ahead && echo c > c && git add c && git commit -qm c) &&
      #|git worktree add -q ../glint -b glint &&
      #|git worktree add -q ../glint-r37 -b glint-r37 &&
      #|git worktree add -q --detach ../loose
    ),
  )
  let repo = "\{dir}/repo"
  let home = scratch.dir("pstack-wt-state-home-")
  let bin = bin_with(scratch, ["git", "du"])
  let rows_of = fn(out : String) raise {
    guard answer_of(out).get("worktrees") is Some(Array(rows)) else {
      fail(out)
    }
    let by : Map[String, Map[String, Json]] = Map([])
    for r in rows {
      guard r is Object(r) && r.get("worktree") is Some(String(path)) else {
        fail(out)
      }
      by[path.split("/").last().unwrap().to_owned()] = r
    }
    by
  }
  // absent inputs: no transcripts, no --prs
  let (code, out, err) = run_with_path(
    ["worktree", "inventory", "--repo", repo],
    home,
    bin,
  )
  assert_eq((code, err), (0, ""))
  assert_true(out.contains("no --prs given"), msg=out)
  let rows = rows_of(out)
  assert_eq(rows.length(), 5)
  assert_eq(rows["pushed"].get("remote"), Some(Json::string("pushed")))
  assert_eq(rows["ahead"].get("remote"), Some(Json::string("ahead1")))
  assert_eq(rows["glint"].get("remote"), Some(Json::string("no-remote")))
  assert_eq(rows["loose"].get("remote"), Some(Json::string("detached")))
  assert_eq(rows["loose"].get("branch"), Some(Json::null()))
  for name, r in rows {
    assert_eq(r.get("pr"), Some(Json::string("-")), msg=name)
    assert_eq(r.get("last_chat"), Some(Json::null()), msg=name)
  }
  // the paths as git names them, the main worktree's first
  let main_wt = sh(repo, "git worktree list --porcelain")
    .split("\n")
    .next()
    .unwrap()
    .to_owned()
    .split(" ")
    .last()
    .unwrap()
    .to_owned()
  guard rows["glint-r37"].get("worktree") is Some(String(r37)) &&
    rows["pushed"].get("worktree") is Some(String(pushed)) &&
    rows["loose"].get("worktree") is Some(String(loose)) &&
    rows["ahead"].get("worktree") is Some(String(ahead)) else {
    fail(out)
  }
  // Claude Code's directory of the main worktree names only glint-r37, so
  // glint stays without a chat; Pi's directory of `pushed` itself names it,
  // long ago; Cursor's of the main worktree names the detached one; another
  // workspace's directory names `ahead`, and is never read
  let claude = "\{home}/.claude/projects/\{@recall.claude_slug(main_wt)}"
  let pi = "\{home}/.pi/agent/sessions/--\{@recall.dash_slug(pushed)}--"
  let cursor = "\{home}/.cursor/projects/\{@recall.dash_slug(main_wt)}/agent-transcripts/s1"
  let other = "\{home}/.claude/projects/-elsewhere"
  for d in [claude, pi, cursor, other] {
    @fs.mkdir(d, recursive=true)
  }
  @fs.write_text(
    "\{claude}/s.jsonl",
    "{\"cwd\":\"\{r37}\",\"cmd\":\"cat \{r37}/a\"}\n",
  )
  @fs.write_text("\{pi}/s.jsonl", "{\"cmd\":\"ls \{pushed}/\"}\n")
  let _ = sh(dir, "touch -t 202001020304 '\{pi}/s.jsonl'")
  @fs.write_text("\{cursor}/s1.jsonl", "{\"path\":\"\{loose}\"}\n")
  @fs.write_text("\{other}/s.jsonl", "{\"cmd\":\"ls \{ahead}/\"}\n")
  // PRs as gh writes them and as origin's own list does
  let prs = "\{home}/prs.json"
  @fs.write_text(
    prs, "[{\"number\":4,\"state\":\"MERGED\",\"headRefName\":\"pushed\"},{\"number\":5,\"status\":\"open\",\"headRef\":\"ahead\"}]",
  )
  let (code, out, err) = run_with_path(
    ["worktree", "inventory", "--repo", repo, "--prs", prs],
    home,
    bin,
  )
  assert_eq((code, err), (0, ""))
  assert_false(out.contains("no --prs given"), msg=out)
  let rows = rows_of(out)
  assert_eq(rows["pushed"].get("pr"), Some(Json::string("#4/merged")))
  assert_eq(rows["ahead"].get("pr"), Some(Json::string("#5/open")))
  assert_eq(rows["ahead"].get("bucket"), Some(Json::string("hold-open-pr")))
  assert_eq(rows["ahead"].get("last_chat"), Some(Json::null()))
  assert_eq(rows["glint"].get("last_chat"), Some(Json::null()))
  assert_eq(rows["glint"].get("bucket"), Some(Json::string("safe")))
  assert_true(rows["glint-r37"].get("last_chat") is Some(Number(_, ..)))
  assert_eq(
    rows["glint-r37"].get("bucket"),
    Some(Json::string("verify-recent-chat")),
  )
  assert_true(rows["loose"].get("last_chat") is Some(Number(_, ..)))
  assert_eq(rows["loose"].get("pr"), Some(Json::string("-")))
  // the old Pi chat is read and too old to hold: merged PR, safe
  guard rows["pushed"].get("last_chat") is Some(Number(old, ..)) else {
    fail(out)
  }
  assert_true(old < 1.6e12, msg=out)
  assert_eq(rows["pushed"].get("bucket"), Some(Json::string("safe")))
}
