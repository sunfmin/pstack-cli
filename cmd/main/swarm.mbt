///|
/// `models resolve`'s help.
fn models_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "models",
    group=by_the_agent,
    text=(
      #|Resolves the model a pstack role runs on, from the pstack settings file `setup-pstack` writes, the way `arena` and `swarm` read it.
      #|
      #|`models resolve --role <role> --harness <h>` reads the harness's settings file under `$HOME` (Cursor's `~/.cursor/rules/pstack-models.mdc`; Claude Code's `~/.claude/rules/pstack-models.md`, else `~/.agents/pstack-models.md`; every other harness's `~/.agents/pstack-models.md`) and the role's line in it (`arena runners: a, b, c`), or the role's default when the file or the line is missing. It writes nothing and answers `{"role", "harness", "settings", "from": "settings|default", "entries": [{"slug", "alias", "family"}], "pick", "vendor_check", "notes"}`. An `auto` or `inherit-parent` entry is an `alias` of the parent model: omit `model` and spawn a general-purpose subagent. `family` is the longest of `claude-fable`, `claude` and `gemini` the slug starts with after a leading `cursor-`, else its text before the first hyphen.
      #|
      #|For `arena-cross-judge`, `pick` is the first real entry from a vendor other than `--parent`'s (Fable counts as Claude); without `--parent` it is the first real entry and `vendor_check` is false, so say the check did not run. Whether your subagent tool takes the slug, and the nearest valid one when it does not, stay with the agent. It refuses `usage` for a role it does not know.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("resolve", "Resolve a role's models."),
      ]),
      @help.Arg::option(
        "role",
        help="The role.",
        values=@models.Role::all().map(r => {
          (
            r.name(),
            "The `\{r.label()}` line; by default \{r.default().join(", ")}.",
          )
        }),
      ),
      @help.Arg::option(
        "harness",
        help="The harness whose settings file to read: `cursor`, `claude-code`, or any other (`codex`, `pi`, `opencode`), which reads `~/.agents/pstack-models.md`.",
      ),
      @help.Arg::option(
        "parent",
        help="The parent model's slug, for the cross-judge's vendor check.",
      ),
    ],
  )
}

///|
/// `models resolve`'s request.
fn models_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  if missing_options(args, "models resolve", ["role", "harness"]) is Some(r) {
    return Err(r)
  }
  Ok(
    ModelsResolve(
      role=value(args, "role"),
      harness=value(args, "harness"),
      parent=value(args, "parent"),
    ),
  )
}

///|
/// `swarm check`'s help.
fn swarm_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "swarm",
    group=by_the_agent,
    text=(
      #|Checks a swarm worker's result against its brief, the way `swarm` reads terminal results: before a result counts, it names every SHA its brief names and the method it measured by, and carries one status.
      #|
      #|`swarm check --brief <brief.md> --result <result.md>` reads both. A SHA is a word of 7 to 40 hex digits with a letter and a digit; the result names it when one is a prefix of the other. The method is each `sample count:`, `one sample:` and `order:` line of the brief; the result records it when it holds the key and its value. The status is exactly one of `PASS`, `ISSUES`, `BLOCKED`, as a word. Given a directory of briefs and one of results, it pairs them by file name without extension, one slice each, and a brief with no result is a gap. It writes nothing and answers:
      #|
      #|```json
      #|{"slices": [{"slice": "parser", "brief": "briefs/parser.md", "result": "results/parser.md", "counts": false, "status": "PASS",
      #|             "shas_missing": ["3a9f1c2"], "method_missing": [], "faults": ["the result does not name the commit `3a9f1c2` its brief names"]}],
      #| "covered": [], "gaps": ["parser"]}
      #|```
      #|
      #|A gap does not count as a pass. It refuses `not_found` for a brief that is not there. Respawning a worker whose result does not count, once, then recording the gap, and applying a race's rule stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("check", "Check results against their briefs."),
      ]),
      @help.Arg::option("brief", help="The brief, or a directory of briefs."),
      @help.Arg::option("result", help="The result, or a directory of results."),
    ],
  )
}

///|
/// `swarm check`'s request.
fn swarm_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  if missing_options(args, "swarm check", ["brief", "result"]) is Some(r) {
    return Err(r)
  }
  Ok(SwarmCheck(brief=value(args, "brief"), result=value(args, "result")))
}
