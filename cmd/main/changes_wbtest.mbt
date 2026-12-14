///|
/// A repository whose branch `feature` changes `main` in four commits (a
/// branch arm, a note and its revert, a fixup), then in the working tree:
/// a comment removed, a suppression added, an untracked script.
async fn change_repo(scratch : Scratch) -> String {
  let dir = scratch.dir("pstack-change-")
  let _ = sh(
    dir,
    (
      #|git init -q -b main repo && cd repo && mkdir src docs test &&
      #|printf 'export function fetchUser(id) {\n  const a = 1\n  const b = 2\n  const c = 3\n  const d = 4\n  if (id === 1) {\n    return 1\n  }\n  return 0\n}\n' > src/api.ts &&
      #|printf '// TODO: drop this\nconst x = 1\n' > src/old.ts &&
      #|printf 'Call fetchUser to load.\n' > docs/use.md &&
      #|printf 'fetchUser(1)\n' > test/api.test.ts &&
      #|git add -A && git commit -qm base && git checkout -q -b feature &&
      #|printf 'export function fetchUser(id) {\n  const a = 1\n  const b = 2\n  const c = 3\n  const d = 4\n  if (id === 1) {\n    return 1\n  } else if (id === 2) {\n    return 2\n  }\n  return 0\n}\n' > src/api.ts &&
      #|git commit -qam 'Add a second user (#4)' &&
      #|printf '<!-- NOTE: see #12 -->\n' >> docs/use.md && git commit -qam 'Note the API' &&
      #|git revert --no-edit HEAD >/dev/null &&
      #|printf '// why: ids start at 1\n' >> src/api.ts && git commit -qam 'fixup! Add a second user (#4)' &&
      #|printf 'const x = 1\nconsole.log(x) // eslint-disable-line no-console\n' > src/old.ts &&
      #|mkdir scripts && printf '#!/bin/sh\necho gen\n' > scripts/gen.sh
    ),
  )
  "\{dir}/repo"
}

///|
async test "diff stat counts a branch's lines, files and branches, per commit, through the working tree" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = change_repo(scratch)
  let home = scratch.dir("pstack-change-home-")
  let (code, out, err) = run_with_path(
    ["diff", "stat", "--repo", repo, "--base", "main"],
    home,
    bin_with(scratch, ["git"]),
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("commits") is Some(Array(commits)) &&
    a.get("total") is Some(Object(total)) else {
    fail(out)
  }
  assert_eq(commits.length(), 4)
  guard commits[0] is Object(first) else { fail(out) }
  assert_eq(first.get("subject"), Some(Json::string("Add a second user (#4)")))
  assert_eq(first.get("added"), Some(Json::number(2.0)))
  assert_eq(first.get("branches_added"), Some(Json::number(1.0)))
  assert_eq(first.get("adds_only"), Some(Json::boolean(true)))
  // through the working tree: old.ts's comment deleted, gen.sh untracked
  assert_eq(total.get("files"), Some(Json::number(3.0)))
  assert_eq(total.get("deleted"), Some(Json::number(1.0)))
  assert_true(
    out.contains("\"chain_growth\":[{\"path\":\"src/api.ts\",\"line\":8"),
    msg=out,
  )
  assert_true(
    out.contains("\"new_scripts\":[{\"path\":\"scripts/gen.sh\""),
    msg=out,
  )
}

///|
async test "scope diff lists files, hunks and symbols, and writes the uncommitted patch only with --write" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = change_repo(scratch)
  let home = scratch.dir("pstack-change-home-")
  let bin = bin_with(scratch, ["git"])
  let (code, out, err) = run_with_path(
    ["scope", "diff", "--repo", repo, "--base", "main", "--symbols"],
    home,
    bin,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("files") is Some(Array(files)) else { fail(out) }
  assert_eq(files.length(), 3)
  assert_true(
    out.contains(
      "{\"path\":\"src/api.ts\",\"symbol\":\"export function fetchUser(id) {\",\"change\":\"added\"}",
    ),
    msg=out,
  )
  let patch = "\{home}/scope.patch"
  let args = ["scope", "diff", "--repo", repo, "--patch", patch]
  let (code, out, _) = run_with_path(args, home, bin)
  assert_eq(code, 0)
  assert_eq(answer_of(out).get("written"), Some(Json::boolean(false)))
  assert_false(@fs.exists(patch))
  let (code, out, _) = run_with_path(args + ["--write"], home, bin)
  assert_eq(code, 0)
  let a = answer_of(out)
  assert_eq(a.get("written"), Some(Json::boolean(true)))
  assert_eq(
    a.get("undo"),
    Some(Json::array([Json::string("rm -- '\{patch}'")])),
  )
  let text = @fs.read_text(patch)
  assert_true(text.contains("+++ b/scripts/gen.sh"), msg=text)
  assert_true(text.contains("-// TODO: drop this"), msg=text)
  // the same patch again is no change; another file there is a conflict
  let (code, out, _) = run_with_path(args + ["--write"], home, bin)
  assert_eq(code, 0)
  assert_eq(answer_of(out).get("changed"), Some(Json::boolean(false)))
  @fs.write_text(patch, "other\n")
  let (code, _, _) = run_with_path(args + ["--write"], home, bin)
  assert_eq(code, 4)
  assert_eq(@fs.read_text(patch), "other\n")
}

///|
async test "comments scan tags the comments a change adds and counts those removed since a ref" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = change_repo(scratch)
  let home = scratch.dir("pstack-change-home-")
  let (code, out, err) = run_with_path(
    ["comments", "scan", "--repo", repo, "--base", "main", "--since", "main"],
    home,
    bin_with(scratch, ["git"]),
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(
    a.get("comments"),
    Some(
      Json::array([
        Json::object({
          "path": Json::string("src/api.ts"),
          "line": Json::number(13.0),
          "text": Json::string("// why: ids start at 1"),
          "tags": Json::array([]),
        }),
        Json::object({
          "path": Json::string("src/old.ts"),
          "line": Json::number(2.0),
          "text": Json::string("// eslint-disable-line no-console"),
          "tags": Json::array([Json::string("lint-suppression")]),
        }),
      ]),
    ),
  )
  assert_true(
    out.contains(
      "\"removed\":{\"total\":1,\"files\":[{\"path\":\"src/old.ts\",\"removed\":1}]}",
    ),
    msg=out,
  )
}

///|
async test "refs count lists a symbol's whole-word occurrences by kind" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = change_repo(scratch)
  let home = scratch.dir("pstack-change-home-")
  let (code, out, err) = run_with_path(
    ["refs", "count", "--repo", repo, "--symbol", "fetchUser"],
    home,
    bin_with(scratch, ["git"]),
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("count"), Some(Json::number(3.0)))
  assert_eq(
    a.get("by_kind"),
    Some(
      Json::object({
        "code": Json::number(1.0),
        "test": Json::number(1.0),
        "doc": Json::number(1.0),
      }),
    ),
  )
  // a whole word: `fetch` is not `fetchUser`
  let (_, out, _) = run_with_path(
    ["refs", "count", "--repo", repo, "--symbol", "fetch"],
    home,
    bin_with(scratch, ["git"]),
  )
  assert_eq(answer_of(out).get("count"), Some(Json::number(0.0)))
}

///|
async test "history log pairs reverts and fixups, and follows a path's symbol oldest first" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = change_repo(scratch)
  let home = scratch.dir("pstack-change-home-")
  let bin = bin_with(scratch, ["git"])
  let (code, out, err) = run_with_path(
    ["history", "log", "--repo", repo, "--since", "2000-01-01", "--reverts"],
    home,
    bin,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("commits") is Some(Array(commits)) &&
    a.get("reverts") is Some(Array(pairs)) else {
    fail(out)
  }
  assert_eq(commits.length(), 5)
  assert_true(
    out.contains("\"subject\":\"Add a second user (#4)\",\"pr\":4"),
    msg=out,
  )
  assert_eq(pairs.length(), 2)
  guard pairs[0] is Object(fixup) && pairs[1] is Object(revert) else {
    fail(out)
  }
  assert_eq(fixup.get("kind"), Some(Json::string("fixup")))
  assert_eq(revert.get("target_subject"), Some(Json::string("Note the API")))
  let (code, out, _) = run_with_path(
    [
      "history", "log", "--repo", repo, "--path", "src/api.ts", "--symbol", "id === 2",
    ],
    home,
    bin,
  )
  assert_eq(code, 0)
  guard answer_of(out).get("commits") is Some(Array(commits)) else { fail(out) }
  assert_eq(commits.length(), 1)
  assert_true(commits[0].stringify().contains("Add a second user"), msg=out)
}

///|
async test "the commands that read a change refuse: usage, not_found, missing_tool" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = change_repo(scratch)
  let home = scratch.dir("pstack-change-home-")
  let git = bin_with(scratch, ["git"])
  let none = bin_with(scratch, [])
  for
    case in [
      (["diff", "stat", "--repo", repo], git, 2),
      (["scope", "diff", "--repo", repo], git, 2),
      (["comments", "scan", "--repo", repo], git, 2),
      (["refs", "count", "--repo", repo], git, 2),
      (["history", "log", "--repo", repo], git, 2),
      (["diff", "stat", "--repo", repo, "--base", "nope"], git, 6),
      (["scope", "diff", "--repo", home, "--base", "main"], git, 6),
      (
        [
          "comments", "scan", "--repo", repo, "--base", "main", "--since", "nope",
        ],
        git,
        6,
      ),
      (["refs", "count", "--repo", home, "--symbol", "x"], git, 6),
      (["history", "log", "--repo", home, "--since", "2000-01-01"], git, 6),
      (["diff", "stat", "--repo", repo, "--base", "main"], none, 7),
      (["scope", "diff", "--repo", repo, "--base", "main"], none, 7),
      (["comments", "scan", "--repo", repo, "--base", "main"], none, 7),
      (["refs", "count", "--repo", repo, "--symbol", "x"], none, 7),
      (["history", "log", "--repo", repo, "--since", "2000-01-01"], none, 7),
    ] {
    let (args, bin, want) = case
    let (code, out, _) = run_with_path(args, home, bin)
    assert_eq(code, want, msg="\{args.join(" ")}: \{out}")
  }
}
