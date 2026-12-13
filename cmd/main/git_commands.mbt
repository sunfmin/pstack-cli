///|
/// `path`, or the current directory when it is empty or `.`.
fn or_cwd(path : String) -> String {
  if path == "" || path == "." {
    @env.current_dir().unwrap_or(".")
  } else {
    path
  }
}

///|
/// `worktree inventory`'s help.
fn worktree_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "worktree",
    group=by_the_agent,
    text=(
      #|Lists a repository's worktrees with what poteto-mode's worktree cleanup needs to decide on each: the fixed part of its `scripts/worktree-audit.sh`, which reads and never removes.
      #|
      #|Run it first in a cleanup, then read every bucket as advice, never permission. It reads the caller's machine: `git worktree list` (paths are never typed by hand), and for each worktree but the main one its HEAD and its age, whether HEAD is an ancestor of the base (a squash merge is not: its PR is the signal), `git status --porcelain` (`wip:<n>` tracked edits, which removal loses; `scratch:<n>` untracked files only), where its branch stands against `origin/<branch>` from local refs, its size with `du -sk`, and the newest Claude Code, Cursor or Pi transcript of the main or this worktree that names its path followed by `/` or a quote. It never fetches: a remote base is as fresh as your last fetch. PR state comes only from `--prs`, a file you wrote with `gh pr list --author @me --state all --limit 1000 --json number,state,headRefName`; without it `pr` is `-`.
      #|
      #|```json
      #|{"repo": "/r", "base": "origin/main",
      #| "worktrees": [{"worktree": "/r/.worktrees/x", "branch": "x", "head": "3a9f…", "size_kb": 1840, "age_days": 12, "merged": false, "dirty": "scratch:2", "remote": "ahead1", "pr": "#41/merged", "last_chat": null, "bucket": "safe"}],
      #| "unchecked": ["no --base given: merged is checked against origin/main"]}
      #|```
      #|
      #|`bucket` is `hold-wip`, `hold-open-pr`, `verify-recent-chat` (a chat in the last {const:recent_chat_days} days), `safe` (merged, or its PR closed or merged) or `review`, in that order; largest first. It refuses `not_found` for a path that is not a repository or a `--base` it lacks, `bad_input` when no base can be found (pass `--base`), `missing_tool` without `git`; without `du` it answers `size_kb` null and says so under `unchecked`. Which chats are pinned or in use, whether to delete, and the deletion itself stay with the agent and the user.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("inventory", "List and classify the worktrees."),
      ]),
      @help.Arg::option(
        "repo",
        help="The repository; the current directory when not given.",
      ),
      @help.Arg::option(
        "base",
        help="The ref pull requests merge into; else origin/HEAD's target, origin/main, origin/master.",
      ),
      @help.Arg::option(
        "prs",
        help="A file holding `gh pr list --json number,state,headRefName`'s answer.",
      ),
    ],
  )
}

///|
/// `upstream diff`'s help.
fn upstream_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "upstream",
    group=by_the_agent,
    text=(
      #|Compares the upstream pstack this build carries, pinned, with a checkout you supply: what it adds, edits and removes, references and scripts included.
      #|
      #|Run it before moving the pin, to review what changed upstream. It reads the checkout on the caller's machine with `git rev-parse` and `git ls-tree` at `--rev` (`HEAD` unless given), under `skills/`, `automations/`, `agents/` and `LICENSE`, and compares each path's blob with the pinned one. It never fetches, checks out or writes: the checkout and the pin stay as they are, and this build never upgrades itself.
      #|
      #|```json
      #|{"checkout": "/src/pstack", "rev": "b2c…", "pinned": "a1940ee…", "same": false,
      #| "added": [{"path": "skills/new/SKILL.md", "blob": "…"}],
      #| "edited": [{"path": "skills/recall/SKILL.md", "pinned": "…", "theirs": "…"}],
      #| "removed": [{"path": "skills/bro/SKILL.md", "blob": "…"}],
      #| "skills": ["bro", "new", "recall"]}
      #|```
      #|
      #|`skills` names each skill a changed path falls under, whose audit `coverage` must then review. A difference is an answer, exit 0. It refuses `usage` without `--checkout`, `not_found` for a revision the checkout lacks, and `missing_tool` without `git`. Whether to take the new revision stays with the maintainer.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("diff", "Compare the pin with the checkout."),
      ]),
      @help.Arg::option("checkout", help="A local clone of pstack."),
      @help.Arg::option(
        "rev",
        help="The commit to compare; `HEAD` when not given.",
      ),
    ],
  )
}

///|
/// `upstream diff`'s request.
fn upstream_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let checkout = value(args, "checkout")
  if checkout == "" {
    return Err(@core.Answer::usage("`upstream diff` takes `--checkout <dir>`"))
  }
  let rev = value(args, "rev")
  Ok(UpstreamDiff(checkout~, rev=if rev == "" { "HEAD" } else { rev }))
}
