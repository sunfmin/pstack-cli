///|
/// The `--workspace` option: the project whose skill folders to read.
fn workspace_arg() -> @help.Arg {
  @help.Arg::option(
    "workspace",
    help="The project whose skill folders to read; the current directory when not given.",
  )
}

///|
/// `skills find`'s help.
fn skills_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "skills",
    group=by_the_agent,
    text=(
      #|Finds installed skills by name in every harness's skill folders, as `automate-me` looks for a `*-mode` skill and `setup-pstack` for a `verify-*` one.
      #|
      #|It reads, never writes: the project folders `.cursor/skills`, `.claude/skills`, `.pi/skills` and `.agents/skills` under `--workspace`, and the user folders `.cursor/skills`, `.claude/skills`, `.pi/agent/skills`, `.codex/skills`, `.gemini/config/skills`, `.config/opencode/skills` and `.agents/skills` under `--home`, each down through category directories two deep. A skill is a directory holding `SKILL.md` whose name matches `--name` (`*` any run, `?` one character). For each it runs `git log -1 --format=%cI -- .` in the skill's directory, the date that sets automate-me's recall window: null outside a repository, and without `git` on `PATH` null for all, said under `unchecked`.
      #|
      #|```json
      #|{"name": "*-mode", "workspace": "/w", "home": "/h",
      #| "skills": [{"name": "jay-mode", "path": "/w/.claude/skills/jay/jay-mode", "scope": "project", "last_commit": "2026-05-24T09:02:00+00:00"}],
      #| "folders": [{"path": "/w/.cursor/skills", "scope": "project", "present": false}], "unchecked": []}
      #|```
      #|
      #|None found is an answer, exit 0. It refuses `usage` without `--name`. Whether a found skill is the user's, and whether a project drives its app some other way, stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("find", "Find skill directories by name."),
      ]),
      @help.Arg::option(
        "name",
        help="The skill directory's name, a glob: `*-mode`, `verify-*`.",
      ),
      workspace_arg(),
      home_arg(),
    ],
  )
}

///|
/// `skill`'s help.
fn skill_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "skill",
    group=by_the_agent,
    text=(
      #|Checks a skill's files, finds where a project keeps its skills, and forks an installed skill before it is edited: the fixed checks of `poteto-mode`'s authoring playbook, `automate-me`, the verification skills and `reflect`.
      #|
      #|`skill check --dir <skill>` reads its SKILL.md: a YAML frontmatter with a `name` and a `description` that is one scalar, `disable-model-invocation` set on a `-mode` skill, and every relative link resolving. `skill lint --dir <skill> --kind verify|formal` does the same and finds each placeholder left in every document outside code (`<word>`, `TODO`, `TBD`, `FIXME`, `XXX`); with `verify`, each helper (a file under `scripts/` or `bin/`, or one starting `#!`) must be executable and named in SKILL.md; with `formal`, SKILL.md must keep a coverage record and a sync commit (a commit id on a line that says `sync`) that `git cat-file -e <sha>^{commit}` finds in `--repo` (the current directory unless given; without `git`, said under `unchecked`). Both answer `{"skill", "kind", "name", "description", "findings": [{"file", "finding", "fix"}], "ok", "unchecked"}`; a finding is no refusal, exit 0.
      #|
      #|`skill locate --harness <h>` answers the project skill folders under `--workspace`, each with whether it exists and how many skills it holds, and `choice`: the harness's own if it holds skills, else the first that does, else the harness's own. `skill locate --kind verify` lists the `verify-*` skills in them with whether each has `features/README.md`; `--kind formal` lists each project skill whose files name a model checker or prover (`tlc`, `apalache`, `lean`, `kani`, `dafny`, …) with `verifiers`, `coverage` and `sync_commit`.
      #|
      #|`skill fork --name <skill> --harness <h>` finds the installed skill (a project or user folder first, then `~/.claude/plugins/cache` and `~/.cursor/plugins/cache`) and answers `{"source", "in_plugin_cache", "edit_in_place", "destinations": {"project", "user"}, "to", "changed", "written", "undo"}`: a skill under `plugins/cache/` is never edited in place. With `--to project|user --write` it copies the skill's directory there unchanged, executable bits kept; `undo` removes the copy. It never overwrites: an existing destination is refused, `conflict`.
      #|
      #|They refuse `usage` for a verb without what it takes; `not_found` for a directory with no SKILL.md or a skill installed nowhere; `write_failed` when the copy cannot be written. What the trigger says, whether a found skill fits, and the edit to a fork stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("check", "Check SKILL.md's frontmatter and links."),
        ("lint", "Check a generated skill by its kind."),
        ("locate", "Find the project skill folders, or skills of a kind."),
        (
          "fork", "Find an installed skill and where its editable copy goes (copies with `--write`).",
        ),
      ]),
      @help.Arg::option(
        "dir",
        help="For `check` and `lint`: the skill's directory.",
      ),
      @help.Arg::option(
        "kind",
        help="For `lint` and `locate`: the kind of skill.",
        values=[
          ("verify", "A `verify-<app>` skill that drives the real app."),
          (
            "formal", "A formal verification skill that runs a checker or prover.",
          ),
        ],
      ),
      @help.Arg::option("name", help="For `fork`: the skill's name."),
      @help.Arg::option(
        "harness",
        help="For `locate` and `fork`: the harness whose folders are the destination; `claude-code` when not given.",
        values=harness_values(),
      ),
      @help.Arg::option("to", help="For `fork`: where the copy goes.", values=[
        ("project", "The harness's project skill folder."),
        ("user", "The harness's user skill folder."),
      ]),
      @help.Arg::option(
        "repo",
        help="For `lint --kind formal`: the repository the sync commit is in; the current directory when not given.",
      ),
      workspace_arg(),
      home_arg(),
      @help.Arg::flag(
        "write",
        help="For `fork`: copy; without it, only answer where the copy would go.",
      ),
    ],
  )
}

///|
/// `skills find`'s and `skill`'s request, or the refusal naming what is
/// missing.
fn skill_request(
  command : String,
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let verb = value(args, "verb")
  let usage = []
  let needs = fn(name : String, what : String) {
    if value(args, name) == "" {
      usage.push("`\{command} \{verb}` takes `--\{name} <\{what}>`")
    }
  }
  match verb {
    "find" | "fork" => needs("name", "name")
    "check" => needs("dir", "skill dir")
    "lint" => {
      needs("dir", "skill dir")
      needs("kind", "verify|formal")
    }
    _ =>
      if value(args, "kind") == "" && value(args, "harness") == "" {
        usage.push(
          "`skill locate` takes `--harness <h>` or `--kind verify|formal`",
        )
      }
  }
  if verb == "fork" &&
    args.flags.get("write").unwrap_or(false) &&
    value(args, "to") == "" {
    usage.push("`skill fork --write` takes `--to project|user`")
  }
  let home = home_of(args, usage)
  if usage.length() > 0 {
    return Err(@core.Answer::usage(usage.join("; ")))
  }
  let harness = value(args, "harness")
  Ok(
    Skill({
      verb,
      dir: value(args, "dir"),
      name: value(args, "name"),
      kind: value(args, "kind"),
      workspace: or_cwd(value(args, "workspace")),
      home,
      harness: if harness == "" {
        "claude-code"
      } else {
        harness
      },
      repo: or_cwd(value(args, "repo")),
      to: value(args, "to"),
      write: args.flags.get("write").unwrap_or(false),
    }),
  )
}
