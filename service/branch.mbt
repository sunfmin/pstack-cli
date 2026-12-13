///|
/// The refusal for a path that is not a repository.
fn not_a_repo(repo : String) -> @core.Answer {
  @core.Answer::refuse(
    NotFound,
    "`\{repo}` is not a git repository",
    "pass `--repo` a repository's path, or run it inside one",
  )
}

///|
/// Whether an executable `program` is in a directory of `PATH`: looked up,
/// never run.
async fn on_path(program : String) -> Bool noraise {
  let path = @env.get_env_var("PATH").unwrap_or("")
  for dir in path.split(":") {
    if dir == "" {
      continue
    }
    let file = "\{dir}/\{program}"
    if (@fs.can_execute(file) catch { _ => false }) {
      return true
    }
  }
  false
}

///|
/// `forge resolve`: `origin` when Origin's CLI is on PATH, else `gh` with
/// the fallback recorded. It looks `origin` up and never runs it: Origin's
/// own resolution of the repository may reach the network.
async fn forge_resolve(repo : String) -> @core.Answer raise Missing {
  if git_out(repo, ["rev-parse", "--git-dir"]) == "" {
    return not_a_repo(repo)
  }
  let remote = git_out(repo, ["remote", "get-url", "origin"])
  let origin = on_path("origin")
  let gh = on_path("gh")
  let unchecked = []
  if origin {
    unchecked.push(
      "whether Origin resolves this repository: this tool never runs `origin`, which may reach the network; run `origin pr view` once, and on a failure use gh and record that fallback",
    )
  }
  if !gh {
    unchecked.push("`gh` is not on PATH either: install it before a PR step")
  }
  @core.Answer::report({
    "repo": js(repo),
    "forge": js(if origin { "origin" } else { "gh" }),
    "origin_on_path": js(origin),
    "gh_on_path": js(gh),
    "remote": if remote == "" {
      Json::null()
    } else {
      js(remote)
    },
    "fallback": if origin {
      Json::null()
    } else {
      js("`origin` is not on PATH: gh is the forge")
    },
    "unchecked": Json::array(unchecked.map(js)),
  })
}

///|
/// The base `--base` names, checked, or the first default that exists;
/// `Err` is the refusal.
async fn base_of(
  repo : String,
  base : String,
) -> Result[(String, Array[String]), @core.Answer] raise Missing {
  let exists = async fn(r : String) raise Missing {
    git_out(repo, ["rev-parse", "--verify", "--quiet", "\{r}^{commit}"]) != ""
  }
  if base != "" {
    if !exists(base) {
      return Err(
        @core.Answer::refuse(
          NotFound,
          "no ref `\{base}` in `\{repo}`",
          "pass `--base` a ref the repository holds; this tool never fetches, so fetch it yourself first if it is a remote branch",
        ),
      )
    }
    return Ok((base, []))
  }
  let origin_head = git_out(repo, [
    "symbolic-ref", "--short", "refs/remotes/origin/HEAD",
  ])
  let found = []
  for c in [origin_head, "origin/main", "origin/master"] {
    if c != "" && exists(c) {
      found.push(c)
    }
  }
  match @worktrees.default_base(origin_head, c => found.contains(c)) {
    Some(b) => Ok((b, ["no --base given: the base is \{b}"]))
    None =>
      Err(
        @core.Answer::refuse(
          BadInput,
          "no base ref: origin/HEAD, origin/main and origin/master are all missing",
          "pass `--base <ref>`, the branch this one is to merge into",
        ),
      )
  }
}

///|
/// `branch state`: the branch, its worktree, the commits ahead of the base
/// and how far behind, the diffstat against the merge base, and what is
/// uncommitted. Local refs only; it never fetches.
async fn branch_state(
  repo : String,
  base : String,
) -> @core.Answer raise Missing {
  if git_out(repo, ["rev-parse", "--git-dir"]) == "" {
    return not_a_repo(repo)
  }
  let (base, unchecked) = match base_of(repo, base) {
    Ok(found) => found
    Err(refused) => return refused
  }
  let branch = git_out(repo, ["symbolic-ref", "--quiet", "--short", "HEAD"])
  let behind = @string.parse_int(
    git_out(repo, ["rev-list", "--count", "HEAD..\{base}"]),
  ) catch {
    _ => 0
  }
  let ahead = @patches.commits(
    git_out(repo, ["log", "--format=%H%x09%s", "\{base}..HEAD"]),
  )
  let stat = @patches.numstat(
    git_out(repo, ["diff", "--numstat", "--no-renames", "\{base}...HEAD"]),
  )
  let status = git_out(repo, ["status", "--porcelain"])
    .split("\n")
    .map(l => l.to_owned())
    .filter(l => l != "")
    .collect()
  let count = fn(n : Int32) {
    if n < 0 {
      Json::null()
    } else {
      Json::number(n.to_double())
    }
  }
  @core.Answer::report({
    "worktree": js(git_out(repo, ["rev-parse", "--show-toplevel"])),
    "branch": if branch == "" {
      Json::null()
    } else {
      js(branch)
    },
    "head": js(git_out(repo, ["rev-parse", "HEAD"])),
    "base": js(base),
    "merge_base": js(git_out(repo, ["merge-base", "HEAD", base])),
    "ahead": Json::array(
      ahead.map(c => Json::object({ "sha": js(c.0), "subject": js(c.1) })),
    ),
    "behind": count(behind),
    "diffstat": Json::array(
      stat.map(r => {
        Json::object({
          "path": js(r.0),
          "added": count(r.1),
          "deleted": count(r.2),
        })
      }),
    ),
    "uncommitted": {
      "dirty": js(@worktrees.dirty(FixedArray::from_array(status))),
      "files": Json::array(status.map(js)),
    },
    "unchecked": Json::array(unchecked.map(js)),
  })
}

///|
/// The tree git uses for "nothing": a root commit's patch is taken against it.
let empty_tree : String = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"

///|
/// The patch `rev` makes against `base` (its parent when empty), and its
/// stable patch id; `Err` names a revision the repository lacks.
async fn patch_of(
  repo : String,
  rev : String,
  base : String,
) -> Result[(String, String, String), String] raise Missing {
  let sha = git_out(repo, [
    "rev-parse",
    "--verify",
    "--quiet",
    "\{rev}^{commit}",
  ])
  if sha == "" {
    return Err(rev)
  }
  let from = if base != "" {
    let b = git_out(repo, [
      "rev-parse",
      "--verify",
      "--quiet",
      "\{base}^{commit}",
    ])
    if b == "" {
      return Err(base)
    }
    b
  } else {
    let parent = git_out(repo, ["rev-parse", "--verify", "--quiet", "\{sha}^"])
    if parent == "" {
      empty_tree
    } else {
      parent
    }
  }
  let diff_args = [
    "-C", repo, "diff", "--no-color", "--no-ext-diff", "--no-renames", from, sha,
  ]
  let (_, diff) = tool("git", diff_args)
  let env = { "GIT_TERMINAL_PROMPT": "0", "GIT_OPTIONAL_LOCKS": "0" }
  let ran = @process.Cmd("git", diff_args, extra_env=env)
    .pipe(
      @process.Cmd("git", ["-C", repo, "patch-id", "--stable"], extra_env=env),
    )
    .run(stdout=Collect, stderr=Collect) catch {
      _ => raise Missing("git")
    }
  let id = (ran.stdout_text() catch { _ => "" })
    .split(" ")
    .next()
    .map(s => s.trim(chars="\n").to_owned())
    .unwrap_or("")
  Ok((sha, id, diff))
}

///|
/// `patch compare`: whether two revisions carry the same patch, by `git
/// patch-id --stable`, and the files whose patch differs.
async fn patch_compare(
  repo : String,
  a : String,
  b : String,
  a_base : String,
  b_base : String,
) -> @core.Answer raise Missing {
  if git_out(repo, ["rev-parse", "--git-dir"]) == "" {
    return not_a_repo(repo)
  }
  let side = async fn(rev : String, base : String) raise Missing {
    patch_of(repo, rev, base)
  }
  let lacks = fn(r : String) {
    @core.Answer::refuse(
      NotFound,
      "no revision `\{r}` in `\{repo}`",
      "pass a commit the repository holds; this tool never fetches, so fetch it yourself first",
    )
  }
  let (sha_a, id_a, diff_a) = match side(a, a_base) {
    Ok(found) => found
    Err(r) => return lacks(r)
  }
  let (sha_b, id_b, diff_b) = match side(b, b_base) {
    Ok(found) => found
    Err(r) => return lacks(r)
  }
  let files = @patches.differing(
    @patches.per_file(diff_a),
    @patches.per_file(diff_b),
  )
  @core.Answer::report({
    "a": { "sha": js(sha_a), "patch_id": js(id_a) },
    "b": { "sha": js(sha_b), "patch_id": js(id_b) },
    "match": js(id_a == id_b),
    "files": Json::array(files.map(js)),
  })
}
