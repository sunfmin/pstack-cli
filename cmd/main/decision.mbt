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
      #|`decision check` reads a log and answers `{"log", "rows", "findings": [{"line", "finding", "fix"}], "runs": [{"first_line", "last_line", "first_ts", "last_ts"}]}`: a missing header, a row of other than six cells, a `ts` not UTC ISO 8601, a cell a spreadsheet runs as a formula, a `start` row without evidence; and the log split into runs at its `start` rows, for the skill's audit of this run's stretch. A finding is no refusal: it exits 0.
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
    }),
  )
}
