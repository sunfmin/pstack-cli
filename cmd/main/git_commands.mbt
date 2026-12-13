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
      #|Allocates worktrees for an arena's or a swarm's writers, and lists a repository's worktrees for a cleanup.
      #|
      #|`worktree inventory` lists a repository's worktrees with what poteto-mode's worktree cleanup needs to decide on each: the fixed part of its `scripts/worktree-audit.sh`, which reads and never removes.
      #|
      #|Run it first in a cleanup, then read every bucket as advice, never permission. It reads the caller's machine: `git worktree list` (paths are never typed by hand), and for each worktree but the main one its HEAD and its age, whether HEAD is an ancestor of the base (a squash merge is not: its PR is the signal), `git status --porcelain` (`wip:<n>` tracked edits, which removal loses; `scratch:<n>` untracked files only), where its branch stands against `origin/<branch>` from local refs, its size with `du -sk`, and the newest Claude Code, Cursor or Pi transcript of the main or this worktree that names its path followed by `/` or a quote. It never fetches: a remote base is as fresh as your last fetch. PR state comes only from `--prs`, a file you wrote with `gh pr list --author @me --state all --limit 1000 --json number,state,headRefName` (or origin's `pr list --json number,status,headRef`); without it `pr` is `-`. `remote` is `pushed`, `ahead<n>` (commits not on `origin/<branch>`), `no-remote` or `detached`; `last_chat` is that transcript's time in ms, null for none.
      #|
      #|```json
      #|{"repo": "/r", "base": "origin/main",
      #| "worktrees": [{"worktree": "/r/.worktrees/x", "branch": "x", "head": "3a9f…", "size_kb": 1840, "age_days": 12, "merged": false, "dirty": "scratch:2", "remote": "ahead1", "pr": "#41/merged", "last_chat": null, "bucket": "safe"}],
      #| "unchecked": ["no --base given: merged is checked against origin/main"]}
      #|```
      #|
      #|`bucket` is `hold-wip`, `hold-open-pr`, `verify-recent-chat` (a chat in the last {const:recent_chat_days} days), `safe` (merged, or its PR closed or merged) or `review`, in that order; largest first. It refuses `not_found` for a path that is not a repository or a `--base` it lacks, `bad_input` when no base can be found (pass `--base`), `missing_tool` without `git`; without `du` it answers `size_kb` null and says so under `unchecked`. Which chats are pinned or in use, whether to delete, and the deletion itself stay with the agent and the user.
      #|
      #|`worktree alloc --name <slug> --count <n>` gives each of n writers its own output, the way `arena` and `swarm` ask: in a repository, a worktree each at `<top>/.worktrees/<slug>-<i>` on a new branch `<slug>-<i>` from `HEAD`; elsewhere, or without `git`, a directory each at `$TMPDIR/<slug>/candidate-<i>` (`/tmp` when `TMPDIR` is unset). It previews unless `--write`, and never writes over a path or a branch that is there (`conflict`). It answers `{"repo", "kind": "worktree|directory", "slots": [{"path", "branch"}], "written", "commands", "undo", "unchecked"}`: `commands` are what it runs, and `undo` the line for each slot that takes it back (`git worktree remove` and `git branch -D`, or `rm -r`), which it never runs itself. It refuses `bad_input` for a `--name` that is not lowercase letters, digits, `.`, `_` and `-`, or a `--count` outside 1 to {const:max_count}, and `write_failed` when `git worktree add` refuses. Copying uncommitted work into each, and what each writer does, stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("inventory", "List and classify the worktrees."),
        ("alloc", "Make one output per writer (a preview unless `--write`)."),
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
      @help.Arg::option(
        "name",
        help="For `alloc`: the slug the outputs are named by, such as `arena-<slug>`.",
      ),
      @help.Arg::option("count", help="For `alloc`: how many outputs."),
      @help.Arg::flag(
        "write",
        help="For `alloc`: make them; without it, it only answers what it would make.",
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

///|
/// `worktree`'s request: `inventory` or `alloc`.
fn worktree_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let repo = or_cwd(value(args, "repo"))
  if value(args, "verb") != "alloc" {
    return Ok(
      WorktreeInventory(repo~, base=value(args, "base"), prs=value(args, "prs")),
    )
  }
  if missing_options(args, "worktree alloc", ["name", "count"]) is Some(r) {
    return Err(r)
  }
  let faults = []
  let name = value(args, "name")
  if !@worktrees.valid_name(name) {
    faults.push(
      "`--name \{name}` is not lowercase letters, digits, `.`, `_` and `-`",
    )
  }
  let count = number(args, "count", 0, faults)
  if count < 1 || count > @worktrees.max_count {
    faults.push("`--count \{count}` is outside 1 to \{@worktrees.max_count}")
  }
  if faults.length() > 0 {
    return Err(bad_input(faults))
  }
  Ok(
    WorktreeAlloc(
      repo~,
      name~,
      count~,
      write=args.flags.get("write").unwrap_or(false),
    ),
  )
}

///|
/// `disk snapshot`'s help.
fn disk_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "disk",
    group=by_the_agent,
    text=(
      #|Records a volume's use before and after a cleanup, the `df -h /` poteto-mode's worktree cleanup reports, and the space it reclaimed.
      #|
      #|`disk snapshot --path <dir>` reads the volume holding the path with `df -Pk` and answers `{"volume": {"path", "filesystem", "mount", "total_bytes", "used_bytes", "free_bytes", "at"}, "saved", "written", "against", "undo"}`. With `--save <file>` it saves that snapshot there, only with `--write` and never over a file that is there (`conflict`); its `undo` is the `rm` of the file. With `--against <file>`, a snapshot saved before, `against` is `{"snapshot", "reclaimed_bytes", "free_gained_bytes"}`: used bytes then less used bytes now, and free bytes now less free bytes then. It refuses `not_found` for a path `df` reads no volume at, `bad_input` for an `--against` that is no snapshot, and `missing_tool` without `df`. What to prune stays with the agent and the user.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("snapshot", "Read a volume's use, save it, compare it."),
      ]),
      @help.Arg::option(
        "path",
        help="A path on the volume; `/` when not given.",
      ),
      @help.Arg::option(
        "save",
        help="Where to save the snapshot (with `--write`).",
      ),
      @help.Arg::option(
        "against",
        help="A snapshot saved before, to compare with.",
      ),
      @help.Arg::flag(
        "write",
        help="Save it; without it, `--save` only answers what it would write.",
      ),
    ],
  )
}

///|
/// `disk snapshot`'s request.
fn disk_request(args : @argparse.Matches) -> @core.Request {
  let path = value(args, "path")
  DiskSnapshot(
    path=if path == "" { "/" } else { path },
    save=value(args, "save"),
    against=value(args, "against"),
    write=args.flags.get("write").unwrap_or(false),
  )
}

///|
/// `forge resolve`'s help.
fn forge_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "forge",
    group=by_the_agent,
    text=(
      #|Resolves the forge for poteto-mode's autopilot-full and shipping: `origin` when Origin's CLI is on PATH, else `gh`, the fallback recorded.
      #|
      #|Run it once per program, before any PR step. It looks `origin` and `gh` up on `PATH` and never runs either, since Origin's own resolution of the repository may reach the network; it reads the repository's `origin` remote with `git remote get-url`. It answers:
      #|
      #|```json
      #|{"repo": "/r", "forge": "gh", "origin_on_path": false, "gh_on_path": true,
      #| "remote": "git@github.com:o/r.git", "fallback": "`origin` is not on PATH: gh is the forge", "unchecked": []}
      #|```
      #|
      #|With `origin` on PATH, `forge` is `origin` and `unchecked` says what is left: run `origin pr view` once, and on a failure stay on `gh` and record that fallback. `remote` is null with no `origin` remote. It refuses `not_found` for a path that is not a repository and `missing_tool` without `git`. Never require Graphite (`gt`).
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("resolve", "Say which forge CLI to use."),
      ]),
      @help.Arg::option(
        "repo",
        help="The repository; the current directory when not given.",
      ),
    ],
  )
}

///|
/// `branch state`'s help.
fn branch_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "branch",
    group=by_the_agent,
    text=(
      #|Reconstructs a branch's operational state, as session-pickup and recall ask: the branch and its worktree, what landed on it against the base, how far behind it is, and what is uncommitted.
      #|
      #|Run it before resuming work, instead of re-deriving the state. It reads local refs only (`git symbolic-ref`, `rev-parse`, `merge-base`, `log`, `rev-list`, `diff --numstat`, `status --porcelain`) and never fetches: a remote base is as fresh as your last fetch. It answers:
      #|
      #|```json
      #|{"worktree": "/r/.worktrees/x", "branch": "x", "head": "3a9f…", "base": "origin/main", "merge_base": "11c0…",
      #| "ahead": [{"sha": "3a9f…", "subject": "fix(watch): stop at READY"}], "behind": 2,
      #| "diffstat": [{"path": "watch.ts", "added": 12, "deleted": 3}],
      #| "uncommitted": {"dirty": "wip:1", "files": [" M watch.ts"]}, "unchecked": []}
      #|```
      #|
      #|`branch` is null on a detached HEAD; `diffstat` is against the merge base (`base...HEAD`), a binary file's counts null; `dirty` is `clean`, `wip:<n>` (tracked edits) or `scratch:<n>` (untracked only). Without `--base` it takes origin/HEAD's target, origin/main or origin/master, and says so under `unchecked`. It refuses `not_found` for a path that is not a repository or a `--base` it lacks, `bad_input` when no base can be found, and `missing_tool` without `git`. What the commits mean against the plan stays with you.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("state", "Report the branch's state."),
      ]),
      @help.Arg::option(
        "repo",
        help="The repository or worktree; the current directory when not given.",
      ),
      @help.Arg::option("base", help="The ref the branch is to merge into."),
    ],
  )
}

///|
/// `patch compare`'s help.
fn patch_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "patch",
    group=by_the_agent,
    text=(
      #|Says whether two revisions carry the same patch, by `git patch-id --stable`: poteto-mode's rule that a restacked PR whose patch is unchanged keeps its verdict.
      #|
      #|Run it with the SHA a verdict covered and the current head. Each side's patch is its diff against `--a-base`/`--b-base` when given (a PR's whole change against its base), else against its parent (the empty tree for a root commit). It reads local objects only and never fetches. It answers:
      #|
      #|```json
      #|{"a": {"sha": "…", "patch_id": "…"}, "b": {"sha": "…", "patch_id": "…"}, "match": false, "files": ["src/watch.ts"]}
      #|```
      #|
      #|`files` names each path whose patch differs, or that one side alone touches, compared as patch-id compares them (no `index` lines, no hunk positions, no whitespace). A difference is an answer, exit 0. It refuses `usage` without `--a` and `--b`, `not_found` for a revision the repository lacks or a path that is not one, and `missing_tool` without `git`. Whether a difference only in tests, docs or lint config lets a lane's result stand stays with you.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("compare", "Compare the two patches."),
      ]),
      @help.Arg::option("a", help="The revision the verdict covered."),
      @help.Arg::option("b", help="The revision to compare, as the head now."),
      @help.Arg::option(
        "a-base",
        help="The base `--a`'s patch is taken against; its parent when not given.",
      ),
      @help.Arg::option(
        "b-base",
        help="The base `--b`'s patch is taken against; its parent when not given.",
      ),
      @help.Arg::option(
        "repo",
        help="The repository; the current directory when not given.",
      ),
    ],
  )
}

///|
/// `patch compare`'s request.
fn patch_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let a = value(args, "a")
  let b = value(args, "b")
  if a == "" || b == "" {
    return Err(
      @core.Answer::usage("`patch compare` takes `--a <rev> --b <rev>`"),
    )
  }
  Ok(
    PatchCompare(
      repo=or_cwd(value(args, "repo")),
      a~,
      b~,
      a_base=value(args, "a-base"),
      b_base=value(args, "b-base"),
    ),
  )
}
