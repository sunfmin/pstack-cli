///|
/// `verify`'s help.
fn verify_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "verify",
    group=by_the_agent,
    text=(
      #|Keeps a project's formal verify skill in step with the code it checks, the fixed parts of `create-formal-verification-skill` and `maintain-formal-verification-skill`. It reads the skill's `SKILL.md` and its repository with git, local objects only: it never fetches, and writes only the skill's coverage record, only with `--write`.
      #|
      #|The coverage record is one fenced block of `SKILL.md` whose info string is `pstack-cli-coverage`, one `<key> <value>` line each: `sync <commit>` (the commit the check last matched), `file <path>` and `symbol <function>` (the code it covers, paths from the repository's root), `verification <path>` (the check's own files outside the skill folder, such as a model), and `blocked <why>` when the check could not run.
      #|
      #|```pstack-cli-coverage
      #|sync 3a9f1c2e…
      #|file src/lease.rs
      #|symbol acquire
      #|verification specs/Lease.tla
      #|```
      #|
      #|`verify coverage --skill DIR` answers the record (`{"coverage": {…} | null, "findings": […]}`). With `--record` it rewrites it: each of `--files`, `--symbols` and `--verification` (each repeatable) replaces its list when given and keeps it otherwise (`--clear` empties those not given), `--commit` (resolved with `git rev-parse`) sets the sync commit, `--blocked <why>` marks the check blocked and `--unblock` clears it. It refuses `conflict` to move the sync commit of a check still blocked. `--remove` takes the block out. It previews unless `--write` and answers `{"before", "after", "changed", "written", "undo"}`, `undo` the one command that writes the old record back.
      #|
      #|`verify sync-diff --skill DIR [--to REV] [--follow]` answers the commits (`sha`, `subject`) and the diff of the covered files from the sync commit to `--to` (HEAD by default). When the skill records no sync commit (or one the repository lacks), it uses the last commit that changed the skill folder or its `verification` paths, and `sync_source` says so. `--follow` adds `moved` (covered files git sees renamed or copied) and `found` (each covered function name, as a whole word, in files outside the covered ones), for the agent to judge whether covered code moved.
      #|
      #|`verify scope --skill DIR --diff BASE..HEAD` sorts each path the diff changes into `inside` the verification's own files (the skill folder and the record's `verification` paths) or `outside` them, product code a verification change must not touch; `ok` is true when none is outside. A path outside is no refusal: it exits 0.
      #|
      #|It refuses `usage` for a missing `--skill` or `--diff`, `not_found` for a skill folder with no `SKILL.md`, one outside a git repository, or a commit the repository lacks, and `bad_input` for a `sync-diff` of a skill that records no covered files. Choosing what to cover, reading the diff against the model, and judging drift from a bug stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        (
          "coverage", "Answer the coverage record, or rewrite it (a preview unless `--write`).",
        ),
        (
          "sync-diff", "The covered code's commits and diff since the sync commit.",
        ),
        ("scope", "Whether a diff touches only the verification's own files."),
      ]),
      @help.Arg::option(
        "skill",
        help="The verify skill's folder, holding its SKILL.md.",
      ),
      @help.Arg::flag(
        "record",
        help="For `coverage`: rewrite the record from the flags below.",
      ),
      @help.Arg::option(
        "files",
        help="A covered file, from the repository's root.",
        repeatable=true,
      ),
      @help.Arg::option(
        "symbols",
        help="A covered function's name.",
        repeatable=true,
      ),
      @help.Arg::option(
        "verification",
        help="One of the check's own files outside the skill folder.",
        repeatable=true,
      ),
      @help.Arg::option(
        "commit",
        help="For `--record`: the sync commit, any revision git resolves.",
      ),
      @help.Arg::option(
        "blocked",
        help="For `--record`: mark the check blocked, saying why.",
      ),
      @help.Arg::flag("unblock", help="For `--record`: clear `blocked`."),
      @help.Arg::flag(
        "clear",
        help="For `--record`: empty each list not given, in place of keeping it.",
      ),
      @help.Arg::flag("remove", help="For `coverage`: take the record out."),
      @help.Arg::option(
        "to",
        help="For `sync-diff`: the commit to diff to; HEAD when not given.",
      ),
      @help.Arg::flag(
        "follow",
        help="For `sync-diff`: also covered files renamed or copied, and covered names found elsewhere.",
      ),
      @help.Arg::option(
        "diff",
        help="For `scope`: the range of the change, `<base>..<head>`.",
      ),
      @help.Arg::flag(
        "write",
        help="Write: without it, `coverage --record` and `--remove` only answer what they would do.",
      ),
    ],
  )
}

///|
/// `verify`'s request, or the refusal naming each fault.
fn verify_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let flag = fn(name : String) { args.flags.get(name).unwrap_or(false) }
  let ask : @verify.Ask = {
    verb: value(args, "verb"),
    skill: value(args, "skill"),
    change: {
      files: values(args, "files"),
      symbols: values(args, "symbols"),
      verification: values(args, "verification"),
      commit: value(args, "commit"),
      blocked: value(args, "blocked"),
      unblock: flag("unblock"),
      clear: flag("clear"),
    },
    record: flag("record"),
    remove: flag("remove"),
    to: value(args, "to"),
    follow: flag("follow"),
    diff: value(args, "diff"),
    write: flag("write"),
  }
  let usage = ask.usage()
  if usage.length() > 0 {
    return Err(@core.Answer::usage(usage.join("; ")))
  }
  Ok(Verify(ask))
}
