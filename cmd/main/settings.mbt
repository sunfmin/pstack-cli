///|
/// `--harness`'s values: every harness, by name.
fn harness_values() -> Array[(String, String)] {
  @harness.Harness::all().map(h => (h.name(), "The \{h.name()} harness."))
}

///|
/// The `--home` option the commands that read a harness's files take.
fn home_arg() -> @help.Arg {
  @help.Arg::option(
    "home",
    help="The home whose harness files to read; `$HOME` when not given.",
    env="HOME",
  )
}

///|
/// `settings`'s help.
fn settings_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "settings",
    group=by_the_agent,
    text=(
      #|Reads and writes pstack's per-role model settings, the file `setup-pstack` writes: `~/.cursor/rules/pstack-models.mdc` in Cursor, `~/.claude/rules/pstack-models.md` in Claude Code (read from the legacy `~/.agents/pstack-models.md` when it is missing), `~/.agents/pstack-models.md` in every other harness. It reads under `--home` (`$HOME` unless given) and nothing else, never the network.
      #|
      #|`settings show` answers the file's state and every role: `{"harness", "path", "exists", "legacy", "defaults": 3, "current": true, "budget": {"label": "large", "effort": "xhigh"}, "roles": [{"role": "bug-fix", "value": "…", "entries": […], "alias": false, "source": "file"}], "retired": ["hardest tasks: …"], "malformed": []}`. `source` is `default` for a role with no line; `current` is false without the `# defaults: 3` line, an older setup to rerun; `alias` marks an `inherit-parent` or `auto` entry, which runs on the parent model. `settings get --key <role>` answers one role's `value`, `entries` and `source`, as `interrogate` reads `interrogate reviewers`.
      #|
      #|`settings apply` does setup-pstack's steps 2 to 5 on the file: drops retired roles, replaces old Gemini panel defaults with `gemini-4-neon-xhigh`, and in a file without `# defaults: 3` the old cross-judge triple, `budget: unlimited` and old `grok-*` slugs; sets each real slug's effort to its role default moved by `--budget` (`large` keeps it, `medium` lowers it one step, `small` two, on `low` < `medium` < `high` < `xhigh`), Opus 5.5 always `-fast`, Fable and Gemini never; falls back to the family's detected slug at or below the target, else marks the role as needing a choice; takes each `--set <role>=<value>` as the user's choice, refused unless every real slug in it is detected and at `xhigh` or below; and renders the whole file, Cursor's frontmatter only in Cursor. `--detected` is a file of the slugs your subagent tool accepts, one per line. It answers `{"path", "budget", "roles": [{"role", "value", "was", "needs_choice": []}], "dropped", "replaced": [{"role", "from", "to", "why"}], "valid", "text", "changed", "written", "undo"}`, and writes only with `--write`, the harness's own file whole; every other role keeps its value. `undo` is the shell line that puts the file back as it was, or removes the one it created.
      #|
      #|It refuses `usage` without `--key` for `get` or `--detected` for `apply`; `bad_input` for an unknown role, a `--set` slug not detected or above `xhigh`, a detected file with no slug, a settings file with a line that is neither a comment nor `role: value`, or a `--write` while a role needs a choice; `not_found` for a missing detected file; `write_failed` when the file cannot be written. Which models the user has, the budget, and each role's choice stay with the agent and the user.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("show", "Answer the settings file's state and every role."),
        ("get", "Answer one role's value."),
        ("apply", "Plan the file setup-pstack writes (writes with `--write`)."),
      ]),
      @help.Arg::option(
        "harness",
        help="The harness whose settings file to read; `claude-code` when not given.",
        values=harness_values(),
      ),
      home_arg(),
      @help.Arg::option(
        "key",
        help="For `get`: the role, as `interrogate reviewers`.",
      ),
      @help.Arg::option(
        "budget",
        help="For `apply`: the budget; the file's when not given, else `large`.",
        values=[
          ("large", "xhigh reasoning: the skill defaults."),
          ("medium", "high reasoning: one step lower."),
          ("small", "medium reasoning: two steps lower."),
        ],
      ),
      @help.Arg::option(
        "detected",
        help="For `apply`: a file of the detected model slugs, one per line.",
      ),
      @help.Arg::option(
        "set",
        help="For `apply`: `<role>=<value>`, the user's choice for a role; a list is comma-separated.",
        repeatable=true,
      ),
      @help.Arg::flag(
        "write",
        help="For `apply`: write the file; without it, only answer what it would write.",
      ),
    ],
  )
}

///|
/// `settings`'s request, or the refusal naming what is missing.
fn settings_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let verb = value(args, "verb")
  let usage = []
  if verb == "get" && value(args, "key") == "" {
    usage.push("`settings get` takes `--key <role>`")
  }
  if verb == "apply" && value(args, "detected") == "" {
    usage.push("`settings apply` takes `--detected <file>`")
  }
  let set = []
  for s in args.values.get("set").unwrap_or([]) {
    match s.find("=") {
      Some(at) if at > 0 => set.push((s[:at].to_owned(), s[at + 1:].to_owned()))
      _ => usage.push("`--set \{s}` is not `<role>=<value>`")
    }
  }
  let home = home_of(args, usage)
  if usage.length() > 0 {
    return Err(@core.Answer::usage(usage.join("; ")))
  }
  let harness = value(args, "harness")
  Ok(
    Settings({
      verb,
      harness: if harness == "" {
        "claude-code"
      } else {
        harness
      },
      home,
      key: value(args, "key"),
      budget: value(args, "budget"),
      detected: value(args, "detected"),
      set: FixedArray::from_array(set),
      write: args.flags.get("write").unwrap_or(false),
    }),
  )
}

///|
/// `--home`, else `$HOME`; a usage fault when neither is given.
fn home_of(args : @argparse.Matches, usage : Array[String]) -> String {
  let home = value(args, "home")
  if home == "" {
    usage.push("no `--home` given and no `$HOME` set")
  }
  home
}
