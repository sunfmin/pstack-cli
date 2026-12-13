///|
/// `recall search`'s help.
fn recall_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "recall",
    group=by_the_agent,
    text=(
      #|Finds the workspace's own recent agent transcripts and what they say about a topic: the fixed part of the `recall` skill (and of `automate-me`, `show-me-your-work` and poteto-mode's session pickup), before the agent reads and interprets them.
      #|
      #|Run it before resuming work, with the scope pinned: the workspace (the current directory unless `--workspace`), the window (`--days`, 7 unless given, 1 to {const:max_days}), the topic, and the current session left out with `--exclude-session`. It reads the caller's machine, under `$HOME`: Codex's `~/.codex/sessions/YYYY/MM/DD/*.jsonl`, keeping only a file whose first record's `payload.cwd` is exactly the workspace (no parent, child or sibling); Claude Code's `~/.claude/projects/<slug>/*.jsonl` (each character of the workspace that is not a letter or digit a `-`); Pi's `~/.pi/agent/sessions/--<slug>--/*.jsonl` and Cursor's `~/.cursor/projects/<slug>/agent-transcripts/` (the leading `/` dropped, each `/` a `-`). It scopes before it reads: a file's modification time first, then for Codex its first line alone; only a transcript in scope is read whole. It writes nothing.
      #|
      #|It answers the sessions newest first by modification time (never by name), each with its harness, id, path, `mtime`, records read, malformed records, matches of the topic (case ignored), and at most {const:max_snippets} snippets of at most {const:snippet_width} characters around a match, each naming its record's line and role. A session with no match is left out and counted. It never names another workspace's transcript: what it skipped is counts only.
      #|
      #|```json
      #|{"scope": {"workspace": "/w/proj", "harnesses": ["codex", "claude-code", "pi", "cursor"], "days": 7, "topic": "auth", "excluded_sessions": [], "limit": 20},
      #| "sources": [{"harness": "codex", "root": "/home/u/.codex/sessions", "present": true}],
      #| "sessions": [{"harness": "codex", "id": "0199…", "path": "/home/u/.codex/sessions/2026/05/24/rollout-….jsonl", "mtime": "2026-05-24T09:02:00Z", "records": 120, "malformed_records": 0, "matches": 3, "snippets": [{"record": 4, "role": "user", "text": "…the auth flow…"}]}],
      #| "in_scope": 1, "truncated": false,
      #| "skipped": {"other_workspace": 14, "outside_window": 80, "subagent": 2, "excluded": 1, "malformed": 0, "no_match": 0}}
      #|```
      #|
      #|`truncated` is true when more sessions were in scope than `--limit` ({const:default_limit} unless given): raise it, never read it as all. Subagent chats (Codex's `thread_source: subagent`; Claude Code's `subagents/` directories, never read) are noise and left out. It refuses `bad_input` for a `--days` past its bounds, a `--limit` under 1, a relative `--workspace` it cannot resolve, or an unknown `--harness`. What the threads mean, which matter, and what to do next stay with the agent: read the snippets' sessions where they matter, by path.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("search", "Find and scope the transcripts, and match the topic."),
      ]),
      @help.Arg::option(
        "workspace",
        help="The workspace whose transcripts to read, an absolute path; the current directory when not given.",
      ),
      @help.Arg::option(
        "harness",
        help="A harness to read: `codex`, `claude-code`, `pi` or `cursor`; every one when not given.",
        repeatable=true,
      ),
      @help.Arg::option(
        "days",
        help="How many days back, by modification time: 1 to {const:max_days}; 7 when not given.",
      ),
      @help.Arg::option(
        "topic",
        help="The text to match, case ignored; when not given every session in scope is listed with no snippets.",
      ),
      @help.Arg::option(
        "exclude-session",
        help="A session to leave out, by id or file name: the current one.",
        repeatable=true,
      ),
      @help.Arg::option(
        "limit",
        help="The most sessions to answer; {const:default_limit} when not given.",
      ),
    ],
  )
}

///|
/// `recall search`'s request, or the refusal naming each bad value.
fn recall_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let faults = []
  let cwd = @env.current_dir().unwrap_or("")
  let given = value(args, "workspace")
  let workspace = if given == "" || given == "." {
    cwd
  } else if given.has_prefix("/") {
    given
  } else {
    faults.push("`--workspace \{given}` is not an absolute path")
    given
  }
  let harnesses = []
  for name in values(args, "harness") {
    match @recall.Harness::parse(name) {
      Some(h) => if !harnesses.contains(h) { harnesses.push(h) }
      None =>
        faults.push(
          "no harness `\{name}`: `codex`, `claude-code`, `pi` or `cursor`",
        )
    }
  }
  let harnesses = if harnesses.is_empty() {
    @recall.Harness::all()
  } else {
    harnesses
  }
  let days = number(args, "days", 7, faults)
  if @recall.Window::new(days) is None {
    faults.push("`--days \{days}` is not 1 to \{@recall.max_days}")
  }
  let limit = number(args, "limit", @recall.default_limit, faults)
  if limit < 1 {
    faults.push("`--limit \{limit}` is under 1")
  }
  if faults.length() > 0 {
    return Err(bad_input(faults))
  }
  Ok(
    RecallSearch({
      workspace,
      harnesses: FixedArray::from_array(harnesses),
      days,
      topic: value(args, "topic"),
      exclude: FixedArray::from_array(values(args, "exclude-session")),
      limit,
    }),
  )
}

///|
/// The answer refusing every fault in `faults` as `bad_input`.
fn bad_input(faults : Array[String]) -> @core.Answer {
  Refused(
    error=faults.join("; "),
    faults=FixedArray::from_array(
      faults.map(message => {
        (
          {
            code: BadInput,
            message,
            fix: "run `\{@core.binary} <command> --help` for each value's bounds, then again with them",
          } : @core.Fault)
      }),
    ),
  )
}

///|
/// The integer `name` was given, `default` when it was given none; a value
/// that is not an integer is a fault.
fn number(
  args : @argparse.Matches,
  name : String,
  default : Int32,
  faults : Array[String],
) -> Int32 {
  let given = value(args, name)
  if given == "" {
    return default
  }
  @string.parse_int(given) catch {
    _ => {
      faults.push("`--\{name} \{given}` is not an integer")
      default
    }
  }
}

///|
/// Every value a repeatable argument was given, in order.
fn values(args : @argparse.Matches, name : String) -> Array[String] {
  match args.values.get(name) {
    Some(values) => values.copy()
    None => []
  }
}
