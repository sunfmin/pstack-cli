///|
/// `worktree inventory`: reads each worktree of `repo` from git, du and the
/// transcripts that name it, and asks the worktrees package to classify it.
/// It reads local refs only and never fetches, prunes or removes.
async fn worktree_inventory(
  repo : String,
  base : String,
  prs : String,
) -> @core.Answer {
  worktree_inventory_or_missing(repo, base, prs) catch {
    Missing(p) => missing(p)
  }
}

///|
async fn worktree_inventory_or_missing(
  repo : String,
  base : String,
  prs_path : String,
) -> @core.Answer raise Missing {
  if git_out(repo, ["rev-parse", "--git-dir"]) == "" {
    return @core.Answer::refuse(
      NotFound,
      "`\{repo}` is not a git repository",
      "pass `--repo` a repository's path, or run it inside one",
    )
  }
  let unchecked = []
  let base = if base != "" {
    if git_out(repo, ["rev-parse", "--verify", "--quiet", "\{base}^{commit}"]) ==
      "" {
      return @core.Answer::refuse(
        NotFound,
        "no ref `\{base}` in `\{repo}`",
        "pass `--base` a ref the repository holds; this tool never fetches, so fetch it yourself first if it is a remote branch",
      )
    }
    base
  } else {
    let origin_head = git_out(repo, [
      "symbolic-ref", "--short", "refs/remotes/origin/HEAD",
    ])
    let candidates = [origin_head, "origin/main", "origin/master"]
    let found = []
    for c in candidates {
      if c != "" &&
        git_out(repo, ["rev-parse", "--verify", "--quiet", "\{c}^{commit}"]) !=
        "" {
        found.push(c)
      }
    }
    match @worktrees.default_base(origin_head, c => found.contains(c)) {
      Some(b) => {
        unchecked.push("no --base given: merged is checked against \{b}")
        b
      }
      None =>
        return @core.Answer::refuse(
          BadInput,
          "no base ref: origin/HEAD, origin/main and origin/master are all missing",
          "pass `--base <ref>`, the branch pull requests merge into",
        )
    }
  }
  let prs = if prs_path == "" {
    unchecked.push("no --prs given: pr is `-` for every worktree")
    Json::array([])
  } else {
    let text = @fs.read_text(prs_path) catch {
      _ =>
        return @core.Answer::refuse(
          NotFound,
          "no PR list `\{prs_path}`",
          "write it with `gh pr list --author @me --state all --limit 1000 --json number,state,headRefName > <file>`",
        )
    }
    @json.parse(text) catch {
      _ =>
        return @core.Answer::refuse(
          BadInput,
          "`\{prs_path}` is not JSON",
          "write it with `gh pr list --author @me --state all --limit 1000 --json number,state,headRefName > <file>`",
        )
    }
  }
  let home = @env.get_env_var("HOME").unwrap_or("")
  let now_ms = @env.now().reinterpret_as_int64()
  let listed = @worktrees.listed(
    git_out(repo, ["worktree", "list", "--porcelain"]),
  )
  let main_wt = if listed.length() > 0 { listed[0] } else { repo }
  let rows = []
  let mut du_missing = false
  for wt in listed {
    if wt == main_wt {
      continue
    }
    let head = git_out(wt, ["rev-parse", "HEAD"])
    let head_s = @string.parse_int64(
      git_out(wt, ["log", "-1", "--format=%ct", "HEAD"]),
    ) catch {
      _ => 0L
    }
    let (ancestor, _) = git(repo, ["merge-base", "--is-ancestor", head, base])
    let status = git_out(wt, ["status", "--porcelain"])
      .split("\n")
      .map(l => l.to_owned())
      .filter(l => l != "")
      .collect()
    let branch = git_out(wt, ["symbolic-ref", "--quiet", "--short", "HEAD"])
    let remote_head = if branch == "" {
      ""
    } else {
      git_out(wt, [
        "rev-parse",
        "--verify",
        "--quiet",
        "refs/remotes/origin/\{branch}",
      ])
    }
    let ahead = if remote_head == "" {
      0
    } else {
      @string.parse_int(
        git_out(wt, ["rev-list", "--count", "\{remote_head}..HEAD"]),
      ) catch {
        _ => 0
      }
    }
    let size_kb = match (Ok(tool("du", ["-sk", wt])) catch { e => Err(e) }) {
      Ok((0, out)) =>
        @string.parse_int64(out.split("\t").next().unwrap_or("").to_owned()) catch {
          _ => -1L
        }
      Ok(_) => -1L
      Err(_) => {
        du_missing = true
        -1L
      }
    }
    let seen : @worktrees.Seen = {
      path: wt,
      head,
      head_ms: head_s * 1000L,
      branch,
      status: FixedArray::from_array(status),
      size_kb,
      merged: ancestor == 0,
      remote_head,
      ahead,
      last_chat_ms: last_chat(home, main_wt, wt) catch {
        _ => 0L
      },
      pr: @worktrees.pr_of(prs, branch),
    }
    rows.push((size_kb, @worktrees.row(seen, now_ms)))
  }
  if du_missing {
    unchecked.push("`du` is not on PATH: size_kb is null")
  }
  rows.sort_by((a, b) => b.0.compare(a.0))
  @core.Answer::report({
    "repo": js(repo),
    "base": js(base),
    "worktrees": Json::array(rows.map(r => r.1)),
    "unchecked": Json::array(unchecked.map(js)),
  })
}

///|
/// The newest modification time, in ms, of a transcript in the main
/// worktree's or this worktree's own Claude Code, Cursor or Pi directory that
/// names `wt`; 0 for none. Codex groups no sessions by workspace: not read.
async fn last_chat(home : String, main_wt : String, wt : String) -> Int64 {
  let mut newest = 0L
  for workspace in [main_wt, wt] {
    for h in [@recall.Harness::ClaudeCode, Cursor, Pi] {
      let root = h.root(home, workspace)
      for path in jsonl_under(root, depth(h)) {
        let text = @fs.read_text(path) catch { _ => continue }
        if @worktrees.names_worktree(text, wt) {
          let m = mtime(path)
          if m > newest {
            newest = m
          }
        }
      }
    }
  }
  newest
}
