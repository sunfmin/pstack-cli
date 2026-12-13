///|
/// `decision`'s help.
fn decision_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "decision",
    group=by_the_agent,
    text=(
      #|Keeps the `show-me-your-work` decision log: a TSV file, one row per decision, `ts phase decision why evidence result`.
      #|
      #|`decision log` writes a row as the skill's `log.sh` does: it stamps `ts` (UTC, to the second) unless `--ts` gives it, writes the header on first use and never twice, turns each tab, newline and carriage return in a cell into a space, and quotes with `'` a cell that starts with `=`, `+`, `-` or `@`, so a spreadsheet never runs it as a formula. It previews unless `--write`: the answer says what the row is and whether it would change the log; the same row already last is no change, so it appends once. It reads and writes the log on the caller's machine, whole (beside it, then renamed over it).
      #|
      #|```json
      #|{"log": "decisions.tsv", "row": "2026-05-24T09:02:00Z\tframe\tcounted the work first\tsize before a long run\tcommit 3a9f1c2\tfound 5 things\n", "written": true, "changed": true, "undo": ["pstack-cli decision unlog --log 'decisions.tsv' --size 0 --tail 1f0e… --write"]}
      #|```
      #|
      #|`undo` is the one command that takes the row back: `decision unlog`, which cuts the log to `--size` characters only while what follows is still exactly what the append added (`--tail`, its git blob id), and refuses `conflict` otherwise, since the log is append-only and a later row is history. It previews unless `--write` and answers its own `undo`, the `decision log` lines that write the rows back. An undo of a log's first row removes the file.
      #|
      #|`decision check` reads a log and answers `{"log", "rows", "findings": [{"line", "finding", "fix"}], "runs": [{"first_line", "last_line", "first_ts", "last_ts", "by"}]}`: a missing header, a row of other than six cells, a `ts` not UTC ISO 8601, a cell a spreadsheet runs as a formula, a `start` row without evidence; and the log split into runs at its `start` rows, for the skill's audit of this run's stretch (`by` is the `start` row's evidence, empty for a first run that has none). A finding is no refusal: it exits 0.
      #|
      #|`decision runs` reads a log and answers what a run reads before it adds to it: `{"log", "rows", "runs", "last_rows": [{"line", "ts", "phase", "decision", "why", "evidence", "result"}], "run", "owned", "since", "start_decision"}`. `last_rows` are the log's last `--last` rows, to see whether another run wrote since. With `--run <id>` (this run's agent id, as its `start` rows' evidence names it), `owned` are the runs whose `start` evidence contains it, the stretches the skill's audit walks; `since` is the stretch of rows after this run's last row (every row when it owns none), `{"first_line", "last_line", "first_ts", "last_ts"}`, null when there is none; and `start_decision` the text a `start` row names it with: write that row with `decision log --phase start --decision <it> --evidence <id>`. Without `--run`, `owned` is empty and `since` is every row.
      #|
      #|`decision evidence` resolves each row's evidence on the caller's machine, its pointers split at `,` and `;`: a commit (7 to 40 lowercase hex digits, `commit ` before them or not) by `git cat-file -e` in `--repo`, a `path:line` by the file reaching that line, a path (a word with a `/` or `.`) by its existence, relative paths under `--repo`. It reads and writes nothing else, and never fetches. It answers `{"log", "repo", "rows", "resolved", "unresolved", "by_hand", "no_evidence"}`, each entry `{"line", "pointer", "kind", "why"}`: `unresolved` are the pointers that do not resolve, `by_hand` what is no pointer it can follow (a PR, a URL, a phrase), and `no_evidence` the lines whose evidence is empty. With `--run`, only that run's stretches are read. Whether the evidence shows what the row claims stays with the agent; it refuses `missing_tool` when a commit is to be resolved and `git` is not on `PATH`.
      #|
      #|A value that starts with `-` is given with `=`, as `--result=-1 failing`, or it reads as a flag.
      #|
      #|It refuses `usage` for a missing `--log`, `--phase` or `--decision`, `bad_input` for a `--ts` not UTC ISO 8601 or an unlog without `--size` and `--tail`, `conflict` as above, and `write_failed` when the log cannot be written. Which decisions are worth a row, what evidence proves them, and whether the log told the truth stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("log", "Append a row (a preview unless `--write`)."),
        ("check", "Check a log and split it into runs."),
        (
          "unlog", "Take back the row an append added (a preview unless `--write`).",
        ),
        (
          "runs", "Split a log into runs, and find this run's rows and the rows since.",
        ),
        ("evidence", "Resolve each row's evidence on this machine."),
      ]),
      @help.Arg::option(
        "log",
        help="The log's path: `decisions.tsv` in the work dir, or `.audit/<task>.tsv`.",
      ),
      @help.Arg::option(
        "ts",
        help="The row's `ts`, UTC ISO 8601; now when not given.",
      ),
      @help.Arg::option(
        "phase",
        help="The phase or workstream; `start` for a run's first row on a log that has rows.",
      ),
      @help.Arg::option("decision", help="What was chosen or done, one line."),
      @help.Arg::option("why", help="The reason, in plain words."),
      @help.Arg::option(
        "evidence",
        help="A pointer that proves it: a commit, PR, `file:line`, or artifact path.",
      ),
      @help.Arg::option(
        "result",
        help="The outcome: `tests green`, `reverted`, `INCONCLUSIVE`, `open`.",
      ),
      @help.Arg::option(
        "size",
        help="For `unlog`: the log's length before the append, as its `undo` gives it.",
      ),
      @help.Arg::option(
        "tail",
        help="For `unlog`: the git blob id of what the append added, as its `undo` gives it.",
      ),
      @help.Arg::option(
        "run",
        help="For `runs` and `evidence`: this run, as its `start` rows' evidence names it (its agent id).",
      ),
      @help.Arg::option(
        "last",
        help="For `runs`: how many of the log's last rows to answer; {const:default_last} when not given.",
      ),
      @help.Arg::option(
        "repo",
        help="For `evidence`: the repository its commits and relative paths resolve in; the current directory when not given.",
      ),
      @help.Arg::flag(
        "write",
        help="Write: without it, `log` and `unlog` only answer what they would do.",
      ),
    ],
  )
}

///|
/// `decision`'s request, or the refusal naming each fault.
fn decision_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let verb = value(args, "verb")
  let log = value(args, "log")
  let usage = []
  let faults = []
  if log == "" {
    usage.push("`decision \{verb}` takes `--log <file>`")
  }
  if verb == "log" {
    if value(args, "phase") == "" {
      usage.push("`decision log` takes `--phase <phase>`")
    }
    if value(args, "decision") == "" {
      usage.push("`decision log` takes `--decision <what>`")
    }
    let ts = value(args, "ts")
    if ts != "" && !@clock.is_iso(ts) {
      faults.push("`--ts \{ts}` is not UTC ISO 8601, `YYYY-MM-DDTHH:MM:SSZ`")
    }
  }
  let size = number(args, "size", -1, faults)
  let last = number(args, "last", @decisions.default_last, faults)
  if last < 0 {
    faults.push("`--last \{last}` is under 0")
  }
  if verb == "unlog" && (size < 0 || value(args, "tail") == "") {
    faults.push(
      "`decision unlog` takes `--size` and `--tail` as an append's `undo` gives them",
    )
  }
  if usage.length() > 0 {
    return Err(@core.Answer::usage(usage.join("; ")))
  }
  if faults.length() > 0 {
    return Err(bad_input(faults))
  }
  Ok(
    Decision({
      verb,
      log,
      ts: value(args, "ts"),
      phase: value(args, "phase"),
      decision: value(args, "decision"),
      why: value(args, "why"),
      evidence: value(args, "evidence"),
      result: value(args, "result"),
      size,
      tail: value(args, "tail"),
      write: args.flags.get("write").unwrap_or(false),
      run: value(args, "run"),
      last,
      repo: if verb == "evidence" {
        or_cwd(value(args, "repo"))
      } else {
        ""
      },
    }),
  )
}
