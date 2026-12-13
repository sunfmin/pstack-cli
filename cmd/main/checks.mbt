///|
/// `harness detect`'s help.
fn harness_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "harness",
    group=by_the_agent,
    text=(
      #|Says which agent harnesses this machine keeps files for, for the workspace: poteto-mode's and recall's check when the agent cannot tell which harness it runs in.
      #|
      #|For Cursor, Claude Code, Pi, Codex, OpenCode and Antigravity it checks whether each path exists, and reads nothing in them: the workspace's transcripts (`recall search`'s directories, OpenCode's `~/.local/share/opencode/storage`, Antigravity's `~/.gemini/antigravity-cli` and `~/.gemini/antigravity`), the pstack settings file, the project skill folder under `--workspace` and the user skill folder under `--home`.
      #|
      #|```json
      #|{"workspace": "/w", "home": "/h", "present": ["claude-code"],
      #| "harnesses": [{"harness": "claude-code", "present": true, "paths": [{"kind": "transcripts", "path": "/h/.claude/projects/-w", "exists": true}, {"kind": "settings", "path": "/h/.claude/rules/pstack-models.md", "exists": false}]}]}
      #|```
      #|
      #|A path that exists says the harness has been used here, not that it is the one running: which one is the agent's to judge, from its own tools. It refuses `usage` only for an option it does not take.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("detect", "Check each harness's paths."),
      ]),
      workspace_arg(),
      home_arg(),
    ],
  )
}

///|
/// `featuremap check`'s help.
fn featuremap_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "featuremap",
    group=by_the_agent,
    text=(
      #|Checks a feature map's shape: a verify skill's `features/` directory, as `create-verification-skill` seeds it and `maintain-verification-skill` keeps it, or Benny's feature map, as `setup-benny` requires it.
      #|
      #|`--dir <features> --shape verify` reads `README.md` and every other `.md` file beside it: an index entry is a link to a `.md` file there, and each file is `missing` from the index, each entry `dead` when it names no file or twice-indexed; each feature file opens with an H1 and a paragraph, then exactly the H2s `Sub-features`, `How to get to it (user POV)`, `Driving it with <harness>` and `Gotchas`, in order. `--map <file> --shape benny` reads each `### <feature>` section: it has `#### How a user gets there`, `How the control adapter drives it`, `Stable selectors`, `States to exercise` and `Evidence and cross-check`, a reset, no selector held to generated classes or DOM position (`nth-child`, `.css-`, `[class`, xpath, …), and no placeholder left: a `<…>` in prose, or a code span that is all one `<…>`, as the template writes them.
      #|
      #|It answers `{"path", "shape", "findings": [{"file", "finding", "fix"}], "ok"}` and writes nothing; a finding is no refusal, exit 0. It refuses `usage` without `--shape` or its path, `not_found` for a missing README or map. Whether the map covers the features users touch, and the fix's words, stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("check", "Check the map's shape."),
      ]),
      @help.Arg::option("shape", help="The map's shape.", values=[
        ("verify", "A verify skill's `features/` directory: `--dir`."),
        ("benny", "Benny's feature map file: `--map`."),
      ]),
      @help.Arg::option("dir", help="For `verify`: the `features` directory."),
      @help.Arg::option("map", help="For `benny`: the feature map file."),
    ],
  )
}

///|
/// `evidence check`'s help.
fn evidence_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "evidence",
    group=by_the_agent,
    text=(
      #|Checks that evidence survived: the files at the location a verification skill names, after its cleanup, or which of arena's candidate locations produced nothing.
      #|
      #|`evidence check --dir <location>` lists every file under it, not hidden, with its size, and finds a location with no file, an empty file, and each `--expect <glob>` no file matches by its path in the location or its name. With `--each <glob>` it reads each directory directly in the location whose name matches, as `candidate-*`: its files, bytes and findings against `--expect`, and names under `dropouts` each that holds no byte.
      #|
      #|```json
      #|{"dir": "/tmp/arena-x", "each": "candidate-*", "candidates": [{"candidate": "candidate-1", "path": "/tmp/arena-x/candidate-1", "files": 3, "bytes": 2048, "findings": []}], "dropouts": ["candidate-2"], "ok": false}
      #|```
      #|
      #|Without `--each` it answers `{"dir", "files": [{"path", "size"}], "findings": [{"file", "finding", "fix"}], "ok"}`. It writes nothing; a finding is no refusal, exit 0. It refuses `usage` without `--dir`, and `not_found` when the location is gone: the cleanup ate the proof. Whether the evidence proves the claim, and going on with N-1 candidates, stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("check", "Check the evidence location."),
      ]),
      @help.Arg::option("dir", help="The evidence location."),
      @help.Arg::option(
        "expect",
        help="A glob a non-empty file must match: `*.png`, `results.aria.txt`.",
        repeatable=true,
      ),
      @help.Arg::option(
        "each",
        help="A glob of candidate directories in the location: `candidate-*`.",
      ),
    ],
  )
}

///|
/// `featuremap check`'s request.
fn featuremap_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let shape = value(args, "shape")
  let path = if shape == "benny" {
    value(args, "map")
  } else {
    value(args, "dir")
  }
  if shape == "" || path == "" {
    return Err(
      @core.Answer::usage(
        "`featuremap check` takes `--shape verify --dir <features>` or `--shape benny --map <file>`",
      ),
    )
  }
  Ok(FeaturemapCheck(path~, shape~))
}

///|
/// `evidence check`'s request.
fn evidence_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let dir = value(args, "dir")
  if dir == "" {
    return Err(@core.Answer::usage("`evidence check` takes `--dir <location>`"))
  }
  Ok(
    EvidenceCheck(
      dir~,
      expect=FixedArray::from_array(args.values.get("expect").unwrap_or([])),
      each=value(args, "each"),
    ),
  )
}
