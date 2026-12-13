///|
/// `pr snapshot|watch|lint`'s help.
fn pr_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "pr",
    group=by_the_agent,
    text=(
      #|Reads pull requests from a file your own `gh` wrote, and answers what poteto-mode, blast-radius, ketchup, why and recall ask of them: a snapshot, watch-pr's verdict over time, and opening-a-pr's format check. It never calls `gh`, a forge or the network.
      #|
      #|Write the file first, with every field the commands read:
      #|
      #|```sh
      #|gh pr view <n> --json {const:gh_fields} > pr.json
      #|gh pr list --state all --json {const:gh_fields} > prs.json   # a stack, or several
      #|```
      #|
      #|`pr snapshot --view <file> [--pr <n>] [--trunk <branch>]` answers each PR in the file, or the one `--pr` names: its status (below), title, body, commits (`oid`, `headline`) and comments and review bodies (`author`, `at`, `body`), oldest first.
      #|
      #|A PR's status is `{"number", "state", "verdict", "why", "base", "head", "head_oid", "merged_at", "landing", "conflict", "checks": {"state", "failing", "pending"}, "review", "posted_verdict"}`. `state` is `open`, `draft`, `merged` or `closed`. `verdict` is watch-pr's: `MERGED`; `BLOCKER` for closed unmerged, a conflict (`why` names the branch that needs the rebase), a failing check, changes requested or a draft; `WAITING` for pending checks or a review requested; else `READY`. `checks.state` is `failing`, `pending`, `passing` or `none`; `review` is `changes_requested`, `requested`, `approved` or `none`. `landing` is `merged-to-trunk`, `merged-into-parent` (merged into another PR's branch, not trunk), `queued` (open with auto-merge armed: not a merge), or the state; without `--trunk` a merged PR is `merged`. `posted_verdict` is the newest comment whose first word is `PASS`, `PASS+NOTES` or `FAIL`, with its author: whether that author may give a verdict (one that did not write the code) stays with you.
      #|
      #|`pr watch --view <file> [--pr <n>] [--status-only] [--limit <s>] [--interval <s>]` watches one PR. `--status-only` reads the file once. Otherwise, unless the first read is settled (any verdict but `WAITING`), it re-reads the file every `--interval` seconds (default 30) until the status changes or settles, or `--limit` seconds (default 600, at most 86400) pass. Your own loop refreshes the file meanwhile; a read it cannot parse is counted in `unreadable_reads` and skipped. It answers `{"verdict", "from", "changed", "watched_s", "reads", "unreadable_reads", "pr": <status>, "unchecked"}`, `verdict` being the last read's, or `TIMEOUT` when the limit passed with nothing changed. A verdict is an answer, exit 0.
      #|
      #|`--stack` watches the connected open stack through `--pr` (or through the PR whose head is the current branch of `--repo`, read with git): down while an open PR's head is this one's base, up while exactly one open PR's base is this one's head. `--stack-prs <a,b,c>` watches a frozen queue, bottom to top, as shipping passes it. Either answers `"stack": {"verdict", "why", "merged", "lowest_unmerged", "run", "ceiling", "prs": [<status>…]}` in place of `pr`: `COMPLETE` when every PR merged; on the lowest unmerged, `BLOCKER` when it is blocked, else `WAITING`; a watch answers `ADVANCE` when more merged than at its start. `run` is the contiguous `PASS`/`PASS+NOTES` posted verdicts from the lowest unmerged PR up, `ceiling` its top.
      #|
      #|`pr lint --title <title> --body <file>` checks opening-a-pr's format: the title is `type(scope): subject` (a lowercase type, a scope, an optional `!`); the body has at most {const:max_body_lines} lines, and its `##` headings are among `Why`, `What changed`, `Scope`, `Tradeoffs`, `Blast Radius`, `Verification`, in that order, each once, none empty. It answers `{"ok", "title": [<fault>…], "body": [<fault>…], "lines"}`; a fault is an answer, exit 0. Whether the title names a real symbol, and what the body says, stay with you.
      #|
      #|Each refuses `not_found` for a missing file or a PR it lacks, `bad_input` for a file that is not gh's JSON or a bound out of range, `usage` for a file of several PRs and no `--pr`, and `missing_tool` without `git` only where `--stack` reads the current branch.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("snapshot", "Answer each PR in the file."),
        ("watch", "Answer watch-pr's verdict, once or over time."),
        ("lint", "Check a title and body against opening-a-pr."),
      ]),
      @help.Arg::option(
        "view",
        help="The file `gh pr view|list --json` wrote.",
        value_name="file",
      ),
      @help.Arg::option("pr", help="The PR's number.", value_name="n"),
      @help.Arg::option(
        "trunk",
        help="The trunk branch a merge must land on, for `landing`.",
        value_name="branch",
      ),
      @help.Arg::flag("status-only", help="Read the file once and answer."),
      @help.Arg::option(
        "limit",
        help="The most seconds to watch; 600 when not given.",
        value_name="s",
      ),
      @help.Arg::option(
        "interval",
        help="Seconds between reads; 30 when not given.",
        value_name="s",
      ),
      @help.Arg::flag("stack", help="Watch the connected open stack."),
      @help.Arg::option(
        "stack-prs",
        help="A frozen queue's PRs, bottom to top, comma-separated.",
        value_name="a,b,c",
      ),
      @help.Arg::option(
        "repo",
        help="The repository whose current branch names the PR; the current directory.",
      ),
      @help.Arg::option("title", help="The PR title to check."),
      @help.Arg::option(
        "body",
        help="The file holding the PR body to check.",
        value_name="file",
      ),
    ],
  )
}

///|
/// A whole number of `name` within `low..=high`, or `default` when not
/// given; `Err` is the refusal.
fn bounded(
  args : @argparse.Matches,
  name : String,
  default : Int32,
  low : Int32,
  high : Int32,
) -> Result[Int32, @core.Answer] {
  let given = value(args, name)
  if given == "" {
    return Ok(default)
  }
  let n = @string.parse_int(given) catch { _ => low - 1 }
  if n < low || n > high {
    return Err(
      @core.Answer::refuse(
        BadInput,
        "`--\{name} \{given}` is not a whole number from \{low} to \{high}",
        "pass `--\{name}` a whole number from \{low} to \{high}",
      ),
    )
  }
  Ok(n)
}

///|
/// `pr`'s request, by its verb.
fn pr_request(args : @argparse.Matches) -> Result[@core.Request, @core.Answer] {
  let verb = value(args, "verb")
  if verb == "lint" {
    let title = value(args, "title")
    let body = value(args, "body")
    if title == "" || body == "" {
      return Err(
        @core.Answer::usage("`pr lint` takes `--title <title> --body <file>`"),
      )
    }
    return Ok(PrLint(title~, body~))
  }
  let view = value(args, "view")
  if view == "" {
    return Err(@core.Answer::usage("`pr \{verb}` takes `--view <file>`"))
  }
  let pr = match bounded(args, "pr", 0, 1, 999_999_999) {
    Ok(n) => n
    Err(refused) => return Err(refused)
  }
  let trunk = value(args, "trunk")
  if verb == "snapshot" {
    return Ok(PrSnapshot(view~, pr~, trunk~))
  }
  let limit_s = match bounded(args, "limit", 600, 1, 86_400) {
    Ok(n) => n
    Err(refused) => return Err(refused)
  }
  let interval_s = match bounded(args, "interval", 30, 1, 86_400) {
    Ok(n) => n
    Err(refused) => return Err(refused)
  }
  let stack_prs = []
  for part in value(args, "stack-prs").split(",") {
    let part = part.trim(chars=" ").to_owned()
    if part == "" {
      continue
    }
    match (Some(@string.parse_int(part)) catch { _ => None }) {
      Some(n) if n > 0 => stack_prs.push(n)
      _ =>
        return Err(
          @core.Answer::refuse(
            BadInput,
            "`--stack-prs` holds `\{part}`, not a PR number",
            "pass `--stack-prs` the PR numbers bottom to top, as `12,13,14`",
          ),
        )
    }
  }
  Ok(
    PrWatch({
      view,
      pr,
      trunk,
      stack: args.flags.get("stack").unwrap_or(false),
      stack_prs: FixedArray::from_array(stack_prs),
      status_only: args.flags.get("status-only").unwrap_or(false),
      limit_s,
      interval_s,
      repo: or_cwd(value(args, "repo")),
    }),
  )
}
