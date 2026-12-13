///|
/// The `--timeout` option of the commands that run the caller's command.
fn timeout_arg() -> @help.Arg {
  @help.Arg::option(
    "timeout",
    help="The seconds one run may take before it is stopped; {const:default_timeout} when not given.",
  )
}

///|
/// `commits check`'s help.
fn commits_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "commits",
    group=by_the_agent,
    text=(
      #|Runs a check at every commit of a branch, oldest first, and answers which pass: whether each unit stands on its own, the failing test red before its fix, and the first commit that went red.
      #|
      #|For each commit of `<base>..HEAD` it writes the commit's tracked files, from git's objects, into a scratch directory of its own (through a scratch index: the repository's index, working tree and refs are never touched), runs `--run` there with `sh -c`, stdin empty and `PSTACK_COMMIT` set to the commit, stopped after `--timeout` seconds, and removes the directory. Untracked and ignored files (installed packages, a build cache) are not there: a check that needs them installs them itself.
      #|
      #|```json
      #|{"repo": "/r", "range": "main..HEAD", "check": "make test",
      #| "commits": [{"sha": "…", "subject": "Add a failing test", "passed": false, "exit_code": 1, "timed_out": false, "seconds": 2.1, "output": "…"}],
      #| "first_red": "…", "head_passed": true}
      #|```
      #|
      #|`output` is the run's stdout then stderr, its last {const:max_output} characters. A red commit is an answer, exit 0. It refuses `usage` without `--base` or `--run`, `bad_input` for a `--timeout` under 1, `not_found` for a path that is no repository or a base it lacks, and `missing_tool` without `git` or `sh`. Whether the red is the intended one, and what to do about it, stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("check", "Run the check at each commit."),
      ]),
      repo_arg(),
      @help.Arg::option("base", help="The ref the range starts after."),
      @help.Arg::option("run", help="The check, a shell command."),
      timeout_arg(),
    ],
  )
}

///|
/// `idempotence check`'s help.
fn idempotence_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "idempotence",
    group=by_the_agent,
    text=(
      #|Answers what happens when an operation runs twice: it runs the command twice on a copy of its state and names each file the second run changed.
      #|
      #|It copies `--state` whole into a scratch directory (hidden files included, an executable kept executable; a link is not copied and is named under `skipped`), runs `--run` there twice with `sh -c`, the copy its working directory and `PSTACK_STATE`, stdin empty, each run stopped after `--timeout` seconds, and takes the SHA-1 of every file before and after each run. The state directory itself is never written; the copy is removed.
      #|
      #|```json
      #|{"state": "./data", "command": "./migrate.sh",
      #| "runs": [{"exit_code": 0, "timed_out": false, "seconds": 0.4, "output": ""}, {"exit_code": 0, …}],
      #| "first_run": {"changed": ["db.json"], "added": [], "removed": []},
      #| "second_run": {"changed": [], "added": ["db.json.bak"], "removed": []},
      #| "unchanged": false, "skipped": []}
      #|```
      #|
      #|`unchanged` is true when the second run changed, added and removed no file; compare the runs' exit codes too. It refuses `usage` without `--run` or `--state`, `bad_input` for a `--timeout` under 1, `not_found` for a state that is no directory, `write_failed` when the copy cannot be made, and `missing_tool` without `sh`. Effects outside the state directory are not seen; whether a change is a bug stays with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("check", "Run the command twice on a copy of the state."),
      ]),
      @help.Arg::option("run", help="The operation, a shell command."),
      @help.Arg::option("state", help="The directory the operation changes."),
      timeout_arg(),
    ],
  )
}

///|
/// `findings rerun`'s help.
fn findings_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "findings",
    group=by_the_agent,
    text=(
      #|Reruns each adversary's finding by its exact command, in its own worktree, and answers the fresh output beside the reported one: arena's and interrogate's verification.
      #|
      #|`--file` holds a JSON list of findings, or an object with one under `findings`; each finding is `{"title", "worktree", "command", "output"}`, `command` and `worktree` required. It runs each command with `sh -c` in its worktree, stdin empty, stopped after `--timeout` seconds. The command is the finding's own and may change that worktree, as it did when the adversary ran it; this tool writes nothing else.
      #|
      #|```json
      #|{"file": "findings.json",
      #| "findings": [{"title": "empty name crashes", "worktree": "/w/a1", "command": "npm test -- name", "exit_code": 1, "timed_out": false, "seconds": 3.2, "output": "…", "reported": "…", "same": true}]}
      #|```
      #|
      #|`same` is true when the fresh output equals the reported one, each line's trailing blanks aside; `output` and `reported` keep their last {const:max_output} characters. A finding whose worktree is gone answers `error` and is not run. It refuses `usage` without `--file`, `bad_input` for a file that is not such a list or a `--timeout` under 1, `not_found` for a file that is not there, and `missing_tool` without `sh`. Whether the output shows a failure that breaks the intent stays with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("rerun", "Rerun each finding's command."),
      ]),
      @help.Arg::option("file", help="The findings, as JSON."),
      timeout_arg(),
    ],
  )
}

///|
/// The request of `commits check`, `idempotence check` or `findings rerun`,
/// or the refusal naming what it lacks.
fn runs_request(
  command : Command,
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let faults = []
  let timeout = number(args, "timeout", @runs.default_timeout, faults)
  if timeout < 1 {
    faults.push("`--timeout \{timeout}` is under 1")
  }
  let needs = fn(names : Array[String], words : String) {
    let lacking = names.filter(n => value(args, n) == "")
    if lacking.is_empty() {
      None
    } else {
      Some(
        @core.Answer::usage(
          "`\{words}` takes " +
          lacking.map(n => "`--\{n} <\{n}>`").join(" and "),
        ),
      )
    }
  }
  let lacking = match command {
    Commits => needs(["base", "run"], "commits check")
    Idempotence => needs(["run", "state"], "idempotence check")
    _ => needs(["file"], "findings rerun")
  }
  if lacking is Some(refused) {
    return Err(refused)
  }
  if faults.length() > 0 {
    return Err(bad_input(faults))
  }
  Ok(
    match command {
      Commits =>
        CommitsCheck(
          repo=or_cwd(value(args, "repo")),
          base=value(args, "base"),
          run=value(args, "run"),
          timeout~,
        )
      Idempotence =>
        IdempotenceCheck(
          run=value(args, "run"),
          state=value(args, "state"),
          timeout~,
        )
      _ => FindingsRerun(file=value(args, "file"), timeout~)
    },
  )
}
