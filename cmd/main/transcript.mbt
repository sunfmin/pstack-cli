///|
/// `transcript actions`' help.
fn transcript_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "transcript",
    group=by_the_agent,
    text=(
      #|Lists what one agent transcript did, in order: each tool call with the file it names and the command it runs, each error a tool answered, and each message, so a session's last moves or a candidate's file reads are read without loading the whole file.
      #|
      #|Run it on a transcript of this workspace (`recall search` lists them; a subagent's under the session's directory counts too). It holds to `recall`'s exact-workspace rule: the file must lie under the workspace's own Claude Code, Pi or Cursor directory, or be a Codex file whose first record's `payload.cwd` is exactly the workspace (only that line is read to say); any other is refused unread. It reads Claude Code's `tool_use` and `tool_result`, Codex's `function_call` and `custom_tool_call`, Pi's `toolCall` and `toolResult`, and each harness's messages, and writes nothing:
      #|
      #|```json
      #|{"path": "/home/u/.claude/projects/-w-proj/0199.jsonl", "workspace": "/w/proj", "records": 120, "malformed_records": 0,
      #| "meta": {"id": "0199…", "cwd": "/w/proj", "branch": "main", "first_ts": "2026-05-24T09:00:00Z", "last_ts": "2026-05-24T10:12:00Z"},
      #| "actions": [{"record": 4, "kind": "tool_call", "name": "Read", "path": "/w/proj/AGENTS.md", "command": null, "text": "{\"file_path\":…}"},
      #|             {"record": 9, "kind": "error", "name": "", "path": null, "command": null, "text": "Exit code 1 …"},
      #|             {"record": 11, "kind": "message", "name": "assistant", "path": null, "command": null, "text": "…"}],
      #| "truncated": false}
      #|```
      #|
      #|Each `text` is at most {const:snippet_width} characters, `…` marking a cut. `--last <n>` answers only the last n actions, `truncated` then true when there were more. It refuses `not_found` for a missing file and `bad_input` for one that is not the workspace's own or a relative `--workspace`. Which actions were decisions, and what the session meant, stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("actions", "List one transcript's actions in order."),
      ]),
      @help.Arg::option("path", help="The transcript's path."),
      @help.Arg::option(
        "workspace",
        help="The workspace it must belong to, an absolute path; the current directory when not given.",
      ),
      @help.Arg::option(
        "last",
        help="Answer only the last n actions; all of them when not given.",
      ),
    ],
  )
}

///|
/// `transcript actions`' request.
fn transcript_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let path = value(args, "path")
  if path == "" {
    return Err(
      @core.Answer::usage("`transcript actions` takes `--path <file>`"),
    )
  }
  let faults = []
  let workspace = or_cwd(value(args, "workspace"))
  if !workspace.has_prefix("/") {
    faults.push("`--workspace \{workspace}` is not an absolute path")
  }
  let last = number(args, "last", 0, faults)
  if last < 0 {
    faults.push("`--last \{last}` is under 0")
  }
  if faults.length() > 0 {
    return Err(bad_input(faults))
  }
  Ok(Transcript({ verb: "actions", path: absolute(path), workspace, last, }))
}

///|
/// `path` made absolute against the current directory.
fn absolute(path : String) -> String {
  if path.has_prefix("/") || path == "-" {
    path
  } else {
    "\{@env.current_dir().unwrap_or(".")}/\{path}"
  }
}

///|
/// `eval`'s help.
fn eval_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "eval",
    group=by_the_agent,
    text=(
      #|Runs the fixed parts of a blinded eval (poteto-mode's eval playbook, and `no-prose`'s ablation): which files each run really opened and what leaked across runs, what a grader sees blinded, the words a candidate must not see, and the scorecard under the rule set before any run.
      #|
      #|`eval opens` reads every `.jsonl` transcript under `--transcripts` (four directories deep) that is the workspace's own, by `recall`'s exact-workspace rule (others are counted under `skipped`, never read or named), and the inventory of the files under test, `{"files": [{"path": "AGENTS.md", "bytes": 120}, …]}` or a list of paths relative to the repository. A file counts as opened only when a tool call's path or command names it, never when it merely sat in the system prompt. A leak is a command that reads git history or another branch (`git log`, `show`, `reflog`, `blame`, `branch`, `checkout`, `switch`, `worktree`, `stash`, `cat-file`, `rev-list`, `for-each-ref`, `ls-tree`) or a call that reads another run's directory (the `cwd` its transcript names). It writes nothing:
      #|
      #|```json
      #|{"transcripts": "/home/u/.claude/projects/-w-proj/0199/subagents", "workspace": "/w/proj", "inventory": ["AGENTS.md", "docs/arch.md"],
      #| "runs": [{"run": "agent-a1", "path": "…/agent-a1.jsonl", "cwd": "/tmp/c1", "tool_calls": 31, "opened": ["AGENTS.md"], "never_opened": ["docs/arch.md"],
      #|           "leaks": [{"record": 12, "name": "Bash", "what": "{\"command\":\"git log -3\"}", "why": "`git log` reads git history or another branch"}]}],
      #| "never_opened_by_any": ["docs/arch.md"], "skipped": {"other_workspace": 0}}
      #|```
      #|
      #|`eval blind` copies each entry under `--runs` (a directory or a file per run, named by the run) to `--out/run-<n>/`, the labels shuffled by `--seed` (now when not given; the answer names it, so the same seed gives the same shuffle). In each text file and each path it drops every note line (a `*-by:` trailer, a patch's `From <sha>`, `From:`, `Date:`, `Author:`, `Commit:` or `Subject:` header, a "generated with" line), writes `<sha>` for each word of 7 to 40 hex digits with a letter and a digit, and writes the label for the run's name and each word of `--strip` (comma-separated: branch names, agent names). A binary file is copied as it is. The key, `{"seed", "labels": {"run-1": "<run>"}}`, goes to `<out>.key.json`, beside the copy and never in it. It previews unless `--write`, and never writes over a path that is there (`conflict`); it answers each label's counts (`files`, `shas`, `names`, `notes`, `binary_copied`) and its `undo`, the `rm -r` of both.
      #|
      #|`eval blind-check` scans what a candidate will see for the playbook's banned words ({const:banned}): each directory and file name under `--dir` (`.git` aside), each line of each text file, and each line of `--prompt`. A word counts where a word starts, case ignored: `tests` and `myTest` hit, `latest` does not. It answers `{"dir", "prompt", "files", "banned", "clean", "hits": [{"found_in": "path|content|prompt", "path", "line", "word", "text"}]}`; a hit is no refusal.
      #|
      #|`eval scorecard` reads the recorded scores, `{"runs": [{"condition": "A", "score": 7.5, "probes_passed": 4, "probes": 5}, …], "bytes": {"A": {"before": 18000, "after": 9000}}}`, and the pre-registered rule, `{"candidate": "A", "baseline": "B", "min_margin": 2, "no_probe_regression": true}` or `{"rules": [...]}`. It answers each condition's `runs`, `median`, `min`, `max`, `spread` (max − min), `probe_pass_rate` and bytes before and after under `scorecard`; each rule under `verdicts` (`margin` is the candidate's median less the baseline's; `keep` only when it is at least `min_margin` and, with `no_probe_regression`, the candidate's pass rate is no lower); and under `prune` each candidate that fails. Deleting what fails is the agent's edit.
      #|
      #|Each verb refuses `usage` for an option it needs and was not given, `not_found` for a file or directory that is not there, and `bad_input` for one not of its shape. Whether a leak changed the result, how to grade, and where extra text helped or hurt stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("opens", "Which inventory files each run opened, and its leaks."),
        (
          "blind", "Copy the runs blinded, the key apart (a preview unless `--write`).",
        ),
        ("blind-check", "Find the banned words a candidate would see."),
        ("scorecard", "Sum up the scores and apply the pre-registered rule."),
      ]),
      @help.Arg::option(
        "transcripts",
        help="For `opens`: the directory holding the runs' transcripts.",
      ),
      @help.Arg::option(
        "inventory",
        help="For `opens`: the inventory of the files under test, as above.",
      ),
      @help.Arg::option(
        "workspace",
        help="For `opens`: the workspace the transcripts must belong to, an absolute path; the current directory when not given.",
      ),
      @help.Arg::option("runs", help="For `blind`: the directory of the runs."),
      @help.Arg::option(
        "out",
        help="For `blind`: where the blinded copy goes, a path not there yet.",
      ),
      @help.Arg::option(
        "strip",
        help="For `blind`: words to replace by the label besides each run's name, comma-separated.",
      ),
      @help.Arg::option(
        "seed",
        help="For `blind`: the shuffle's seed; now when not given.",
      ),
      @help.Arg::option(
        "dir",
        help="For `blind-check`: the directory the candidate works in.",
      ),
      @help.Arg::option(
        "prompt",
        help="For `blind-check`: the file holding the candidate's prompt.",
      ),
      @help.Arg::option(
        "scores",
        help="For `scorecard`: the recorded scores, as above; `-` for stdin.",
      ),
      @help.Arg::option(
        "rule",
        help="For `scorecard`: the pre-registered rule, as above.",
      ),
      @help.Arg::flag(
        "write",
        help="For `blind`: write; without it, it only answers what it would write.",
      ),
    ],
  )
}

///|
/// `eval`'s request, or the refusal naming what is missing.
fn eval_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let verb = value(args, "verb")
  let needs = match verb {
    "blind" => ["runs", "out"]
    "blind-check" => ["dir"]
    "scorecard" => ["scores", "rule"]
    _ => ["transcripts", "inventory"]
  }
  if missing_options(args, "eval \{verb}", needs) is Some(refused) {
    return Err(refused)
  }
  let workspace = or_cwd(value(args, "workspace"))
  if !workspace.has_prefix("/") {
    return Err(
      bad_input(["`--workspace \{workspace}` is not an absolute path"]),
    )
  }
  Ok(
    Eval({
      verb,
      transcripts: absolute(value(args, "transcripts")),
      inventory: value(args, "inventory"),
      workspace,
      runs: absolute(value(args, "runs")),
      out: absolute(value(args, "out")),
      strip: value(args, "strip"),
      seed: value(args, "seed"),
      dir: absolute(value(args, "dir")),
      prompt: value(args, "prompt"),
      scores: value(args, "scores"),
      rule: value(args, "rule"),
      write: args.flags.get("write").unwrap_or(false),
    }),
  )
}
