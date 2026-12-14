///|
async test "worktree alloc previews, makes one worktree per writer with --write, and its undo takes them back" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = worktree_repo(scratch)
  let home = scratch.dir("pstack-alloc-home-")
  let bin = bin_with(scratch, ["git"])
  let args = [
    "worktree", "alloc", "--repo", repo, "--name", "arena-x", "--count", "2",
  ]
  let (code, out, err) = run_with_path(args, home, bin)
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("kind"), Some(Json::string("worktree")))
  assert_false(@fs.exists("\{repo}/.worktrees/arena-x-1"))
  let (code, out, _) = run_with_path(args + ["--write"], home, bin)
  assert_eq(code, 0, msg=out)
  let listed = sh(repo, "git worktree list")
  assert_true(
    listed.contains("arena-x-1") && listed.contains("arena-x-2"),
    msg=listed,
  )
  // again: the paths are there, a conflict
  let (code, _, _) = run_with_path(args + ["--write"], home, bin)
  assert_eq(code, 4)
  guard answer_of(out).get("undo") is Some(Array(undo)) else { fail(out) }
  for u in undo {
    guard u is String(line) else { fail(out) }
    let _ = sh(repo, line)
  }
  assert_false(sh(repo, "git worktree list").contains("arena-x"))
  assert_eq(sh(repo, "git branch --list 'arena-x-*'"), "")
}

///|
async test "worktree alloc outside a repository or without git makes directories, and refuses a bad name" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let home = scratch.dir("pstack-alloc-dir-")
  let tmp = scratch.dir("pstack-alloc-tmp-")
  let ran = @process.run(
    binary(),
    [
      "worktree", "alloc", "--repo", home, "--name", "swarm-y", "--count", "3", "--write",
    ],
    inherit_env=false,
    extra_env={ "HOME": home, "PATH": "/nonexistent", "TMPDIR": tmp },
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  assert_eq(ran.exit_code, 0)
  let a = answer_of(ran.stdout_text())
  assert_eq(a.get("kind"), Some(Json::string("directory")))
  guard a.get("unchecked") is Some(Array([_])) else { fail(ran.stdout_text()) }
  assert_true(@fs.exists("\{tmp}/swarm-y/candidate-3"))
  let (code, _, _) = run_isolated(
    ["worktree", "alloc", "--name", "Bad Name", "--count", "0"],
    home,
  )
  assert_eq(code, 3)
  let (code, _, _) = run_isolated(["worktree", "alloc", "--name", "x"], home)
  assert_eq(code, 2)
}

///|
async test "disk snapshot reads the volume, saves it with --write, and answers the space reclaimed" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-disk-")
  let bin = bin_with(scratch, ["df"])
  let save = "\{dir}/before.json"
  let (code, out, err) = run_with_path(
    ["disk", "snapshot", "--path", dir, "--save", save],
    dir,
    bin,
  )
  assert_eq((code, err), (0, ""))
  guard answer_of(out).get("volume") is Some(Object(v)) &&
    v.get("total_bytes") is Some(Number(total, ..)) else {
    fail(out)
  }
  assert_true(total > 0.0)
  assert_false(@fs.exists(save))
  let (code, _, _) = run_with_path(
    ["disk", "snapshot", "--path", dir, "--save", save, "--write"],
    dir,
    bin,
  )
  assert_eq(code, 0)
  let (code, out, _) = run_with_path(
    ["disk", "snapshot", "--path", dir, "--against", save],
    dir,
    bin,
  )
  assert_eq(code, 0)
  guard answer_of(out).get("against") is Some(Object(c)) &&
    c.get("reclaimed_bytes") is Some(Number(_, ..)) else {
    fail(out)
  }
  // a second save over it is a conflict; without df, missing_tool
  let (code, _, _) = run_with_path(
    ["disk", "snapshot", "--path", dir, "--save", save, "--write"],
    dir,
    bin,
  )
  assert_eq(code, 4)
  let (code, out, _) = run_isolated(["disk", "snapshot", "--path", dir], dir)
  assert_eq(code, 7)
  assert_true(out.contains("df"), msg=out)
}
