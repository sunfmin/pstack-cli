///|
/// The `--repo` option of every command that reads a repository.
fn repo_arg() -> @help.Arg {
  @help.Arg::option(
    "repo",
    help="The repository; the current directory when not given.",
  )
}

///|
/// The `--base` option of every command that reads a branch's change.
fn base_arg() -> @help.Arg {
  @help.Arg::option(
    "base",
    help="The branch the change is measured from, as a local ref (`main`, `origin/main`); the change runs from its merge base with HEAD.",
  )
}

///|
/// `diff stat`'s help.
fn diff_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "diff",
    group=by_the_agent,
    text=(
      #|Measures a branch's change: the lines, files and conditional branches it adds and deletes, in total and per commit, for the principles that ask how big a change is and what it subtracts.
      #|
      #|It reads the caller's repository with git only: the merge base of `--base` and HEAD, the diff from there through the working tree (untracked files, but not ignored ones, as added), and each commit of `<merge base>..HEAD` oldest first. A branch is a line that opens with `if`, `else`, `elif`, `case`, `when`, `switch`, `match`, `unless` or `default:`. `chain_growth` is each `else`, `elif`, `case` or `when` the change adds in a hunk that keeps a branch it did not touch: a chain grown by one arm. `new_scripts` is each added file whose mode is executable or whose first line is a `#!`; `new_skills` each added `SKILL.md`. `adds_only` is true for a change, or a commit, that adds lines and deletes none.
      #|
      #|```json
      #|{"base": "main", "merge_base": "3a9f…",
      #| "total": {"files": 3, "files_added": 1, "files_deleted": 0, "added": 40, "deleted": 2, "branches_added": 3, "branches_deleted": 0, "adds_only": false},
      #| "files": [{"path": "src/a.ts", "status": "modified", "added": 4, "deleted": 2, …}],
      #| "commits": [{"sha": "…", "subject": "Delete the old parser", "added": 0, "deleted": 30, …}],
      #| "chain_growth": [{"path": "src/a.ts", "line": 12, "text": "} else if (kind === \"b\") {"}],
      #| "new_scripts": [{"path": "scripts/gen.sh", "line": 1, "text": "#!/bin/sh"}], "new_skills": []}
      #|```
      #|
      #|It never fetches: a remote base is as fresh as your last fetch. It refuses `usage` without `--base`, `not_found` for a path that is no repository or a base it lacks, and `missing_tool` without `git`. Whether a script is a lever, whether the change could be smaller, and whether a chain wants a table stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("stat", "Count the change."),
      ]),
      repo_arg(),
      base_arg(),
    ],
  )
}

///|
/// `scope diff`'s help.
fn scope_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "scope",
    group=by_the_agent,
    text=(
      #|Pins a review's scope: each file the branch changes from its merge base with `--base` through the working tree, and each hunk, for blast-radius, interrogate and no-comments.
      #|
      #|It reads with git only: the merge base, then the diff from it through the working tree, untracked files (but not ignored ones) as added. With `--symbols`, each hunk carries the enclosing symbol git's hunk header names (its function context, by the language git's attributes give), and `symbols` lists each symbol once with what the change did to it: `added` (lines only added), `deleted` (only deleted) or `changed`.
      #|
      #|```json
      #|{"base": "main", "merge_base": "3a9f…",
      #| "files": [{"path": "src/a.ts", "status": "modified", "binary": false, "added": 4, "deleted": 2,
      #|   "hunks": [{"old_start": 10, "old_lines": 6, "new_start": 10, "new_lines": 8, "symbol": "function pick(kind) {"}]}],
      #| "symbols": [{"path": "src/a.ts", "symbol": "function pick(kind) {", "change": "changed"}]}
      #|```
      #|
      #|With `--patch <file>` it writes instead the uncommitted changes, staged, unstaged and untracked, against HEAD, as one patch with binary files, which `git apply` takes in another worktree. It previews unless `--write`, and never writes over a file that holds another patch (`conflict`); the same patch already there is no change. It answers `{"patch", "files", "bytes", "changed", "written", "undo"}`, `undo` the command that takes the file back. `--base` is not needed with `--patch`.
      #|
      #|It refuses `usage` without `--base` (or `--patch`), `not_found` for a path that is no repository or a base it lacks, `conflict` as above, `write_failed` when the file cannot be written, and `missing_tool` without `git`. Which callers and contracts the change reaches beyond its own lines stays with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("diff", "List the change's files and hunks."),
      ]),
      repo_arg(),
      base_arg(),
      @help.Arg::flag(
        "symbols",
        help="Name each hunk's enclosing symbol, and list the symbols changed.",
      ),
      @help.Arg::option(
        "patch",
        help="Write the uncommitted changes to this file as one patch (a preview unless `--write`).",
      ),
      @help.Arg::flag(
        "write",
        help="Write the patch: without it, `--patch` only answers what it would write.",
      ),
    ],
  )
}

///|
/// `comments scan`'s help.
fn comments_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "comments",
    group=by_the_agent,
    text=(
      #|Lists every comment a branch's change adds, tagged by kind, and counts the comment lines removed since a ref: the fixed part of no-comments' sweep.
      #|
      #|It reads with git only: the diff from the merge base of `--base` and HEAD through the working tree, untracked files as added. A comment is an added line that opens with its language's marker (`//`, `/*`, `*`, `#`, `--`, `<!--`, by the file's extension), or the part of a line after such a marker set off by spaces (`x = 1 // why`). Each is tagged `license`, `formatter` (prettier-ignore and kin), `lint-suppression`, `ts-suppression`, `issue-link` (a tracker URL, `#12`, `ABC-12`) or `constraint` (TODO, FIXME, HACK, NOTE:, an invariant, a must or never); a comment with none is plain prose. With `--since <ref>`, it also counts the comment lines deleted from that ref through the working tree, by file.
      #|
      #|```json
      #|{"base": "main", "merge_base": "3a9f…",
      #| "comments": [{"path": "src/a.ts", "line": 12, "text": "// eslint-disable-next-line no-console", "tags": ["lint-suppression"]}],
      #| "since": "3a9f…", "removed": {"total": 7, "files": [{"path": "src/a.ts", "removed": 7}]}}
      #|```
      #|
      #|A file in a language it does not know has no comments here. It refuses `usage` without `--base`, `not_found` for a path that is no repository or a ref it lacks, and `missing_tool` without `git`. Which comments to delete, keep or flag stays with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("scan", "List the change's comments."),
      ]),
      repo_arg(),
      base_arg(),
      @help.Arg::option(
        "since",
        help="Also count the comment lines deleted from this ref through the working tree.",
      ),
    ],
  )
}

///|
/// `refs count`'s help.
fn refs_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "refs",
    group=by_the_agent,
    text=(
      #|Finds every place a repository names a symbol, and counts them: whether an old API still has callers, whether a wrapper has one.
      #|
      #|It runs `git grep` for `--symbol` as a whole word, fixed text, in the tracked files (binary files left out), and answers each occurrence with its path, line and text, and whether the file is `code`, a `test` (its path names test or spec) or a `doc` (Markdown, reStructuredText, text, or under `docs/`).
      #|
      #|```json
      #|{"symbol": "fetchUser", "count": 3, "files": 2, "by_kind": {"code": 1, "test": 1, "doc": 1},
      #| "refs": [{"path": "src/api.ts", "line": 4, "text": "export function fetchUser(id) {", "kind": "code"}]}
      #|```
      #|
      #|A count of 0 is an answer. A definition counts as one occurrence: a one-caller wrapper has a count of 2. It refuses `usage` without `--symbol`, `not_found` for a path that is no repository, and `missing_tool` without `git`. Which occurrence is a call, and whether to inline or delete, stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("count", "List and count the symbol's occurrences."),
      ]),
      repo_arg(),
      @help.Arg::option("symbol", help="The name to find, as a whole word."),
    ],
  )
}

///|
/// `history log`'s help.
fn history_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "history",
    group=by_the_agent,
    text=(
      #|Lists the commits behind a repository's recent work or behind one target, for correct's search for repeated mistakes and why's search for where code came from.
      #|
      #|It runs `git log` on the caller's repository: since `--since` (a date git reads, such as `2026-05-01`), newest first; or for a target, oldest first, the first being the one that introduced it: `--path <file>` alone follows the file through renames, and with `--symbol <name>` it lists each commit that changed how often the file names the symbol (git's `-S`). Each commit carries its hash, date, subject, and the pull request its subject names (`(#12)` or `Merge pull request #12`), or null. With `--reverts`, `reverts` pairs each revert with the commit its body names, and each `fixup!`, `squash!` or `amend!` with the commit whose subject it repeats; `target` is empty when that commit is not in the listing.
      #|
      #|```json
      #|{"commits": [{"sha": "…", "date": "2026-05-24", "subject": "Revert \"Cache sessions\"", "pr": null}],
      #| "reverts": [{"sha": "…", "subject": "Revert \"Cache sessions\"", "kind": "revert", "target": "…", "target_subject": "Cache sessions"}]}
      #|```
      #|
      #|It refuses `usage` without one of `--since`, `--path` or `--symbol`, `not_found` for a path that is no repository, `bad_input` for a value `git log` refuses, and `missing_tool` without `git`. Which mistakes repeat, and why the code is as it is, stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("log", "List the commits."),
      ]),
      repo_arg(),
      @help.Arg::option("since", help="List the commits since this date."),
      @help.Arg::flag(
        "reverts",
        help="Pair each revert and fixup with what it undoes.",
      ),
      @help.Arg::option("path", help="List the commits that touched this file."),
      @help.Arg::option(
        "symbol",
        help="List the commits that changed how often the file names this symbol.",
      ),
    ],
  )
}

///|
/// The request of one of the commands that read a change, or the refusal
/// naming what it lacks.
fn changes_request(
  command : Command,
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let repo = or_cwd(value(args, "repo"))
  let base = value(args, "base")
  let flag = fn(name : String) { args.flags.get(name).unwrap_or(false) }
  let needs = fn(name : String, words : String) {
    Err(@core.Answer::usage("`\{words}` takes `--\{name} <\{name}>`"))
  }
  match command {
    Diff => if base == "" { return needs("base", "diff stat") }
    Comments => if base == "" { return needs("base", "comments scan") }
    Scope =>
      if base == "" && value(args, "patch") == "" {
        return needs("base", "scope diff")
      }
    Refs =>
      if value(args, "symbol") == "" {
        return needs("symbol", "refs count")
      }
    _ =>
      if value(args, "since") == "" &&
        value(args, "path") == "" &&
        value(args, "symbol") == "" {
        return Err(
          @core.Answer::usage(
            "`history log` takes `--since <date>`, `--path <file>` or `--symbol <name>`",
          ),
        )
      }
  }
  Ok(
    match command {
      Diff => DiffStat(repo~, base~)
      Scope =>
        ScopeDiff(
          repo~,
          base~,
          symbols=flag("symbols"),
          patch=value(args, "patch"),
          write=flag("write"),
        )
      Comments => CommentsScan(repo~, base~, since=value(args, "since"))
      Refs => RefsCount(repo~, symbol=value(args, "symbol"))
      _ =>
        HistoryLog(
          repo~,
          since=value(args, "since"),
          reverts=flag("reverts"),
          path=value(args, "path"),
          symbol=value(args, "symbol"),
        )
    },
  )
}
