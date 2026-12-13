///|
/// `benny`'s help.
fn benny_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "benny",
    group=by_the_agent,
    text=(
      #|Runs the fixed checks of Benny, upstream's unattended bug bot (`setup-benny`, `triage-issue-reports`, `reproduce-and-fix-issues`): its configuration checked, its source coordinates frozen, its verdict marker rendered and parsed, its prompt filled, its pack and settings merged, and its local artifacts listed or pruned.
      #|
      #|Every Slack read and post, tracker write, pull request and schedule stays with the external automation, and classification, routing, reproduction and the fix with the agent: no verb reads Slack or the network. A thread or trigger is a JSON file the automation wrote. Each verb reads the files it is given on the caller's machine; a relative path in the configuration is read against `--target` (the current directory when not given). Writes are local, only with `--write`, and answer their `undo`; else a preview.
      #|
      #|- `benny config check --config <yaml> [--routing <md>] [--prompt <file>]…` answers `{"config", "routing", "prompts", "findings": [{"at", "finding", "fix"}], "ok"}`: `schema_version` not 1; a required key missing or empty (the source channel, the triage identity, the read and thread-post actions, the repository and its default branch and pull request action, the tracker's type and adapter, the control skill, the feature map, the artifact directory and retention, the markers); any value still the example's (`*-placeholder`, `configured-*`, `choose-an-*`, `example-org`, an upper-case `SOURCE_CHANNEL_ID`); a feature map not there; each line of the configuration or a prompt holding a token-shaped value (`xoxb-`, `ghp_`, `github_pat_`, `lin_api_`, `sk-`, a private key), never naming the value; and in the routing map, a placeholder left, owner pings not `off` by default, a fallback destination set, a route without a name. A finding is no refusal: `ok` is false, exit 0. Stopping the run is the automation's.
      #|- `benny config init --target <repo> [--dir .cursor/benny] [--with-routing] [--write]` copies the pinned `configuration.example.yaml` and `feature-map.example.md` (and `routing.example.md`) to `configuration.yaml`, `feature-map.md` and `routing.md` in the user-owned directory, each only where nothing is: a file there is `kept`, never overwritten. A `--dir` inside the pack is refused `bad_input`. `undo` removes the files it made.
      #|- `benny coords --trigger <trigger.json> --config <yaml>` answers `{"source_channel_id", "source_thread_ts"}`: the trigger's `source_channel_id` (or `channel`) must be the configured source channel, and the thread is `thread_ts` when present, else `ts` (or `message_ts`). It refuses `bad_input` for another channel or no timestamp: the run stops without posting.
      #|- `benny marker --config <yaml> --kind bug|performance|other [--tracker <url>]` answers `{"kind", "marker"}`, the configured marker and `tracker=<url>` after it; a tracker on `other`, or one that is not an http(s) URL, is refused `bad_input`.
      #|- `benny verdict --thread <thread.json> --config <yaml> --thread-ts <ts>` reads a thread export (`conversations.replies`' answer, or its list of messages, each with `user`, `ts`, `thread_ts`, `text`) and answers `{"verdict", "tracker", "go", "message_ts", "marker_replies", "untrusted_markers", "root_posts"}`. A marker is trusted only from `slack.triage_identity_user_id`, in a reply under `--thread-ts`, and only when all such replies hold exactly one: `verdict` is `bug`, `performance`, `other`, `none` or `conflict`, and `go` is true only for bug or performance. `untrusted_markers` counts markers from anyone else; `root_posts` the triage identity's messages that are no reply, which the thread-safety test requires to be 0.
      #|- `benny pack sync --target <repo> [--write]` compares the pinned pack with `<repo>/.cursor/automations/benny/` and answers `{"destination", "files": [{"path", "state"}], "destination_only", "complete", "written", "undo"}`: `state` is `new`, `identical` or `differing`. `--write` copies the new files only; a differing file is a local edit to review and merge by hand, never overwritten, and a destination-only file is kept. `complete` is true when every pack file is there: setup's verification.
      #|- `benny settings enable --target <repo> [--write]` merges `plugins.pstack.enabled: true` into `<repo>/.cursor/settings.json`, made when missing, every other setting, plugin, comment and trailing comma kept, and checks the result parses; it answers `{"settings", "changed", "written", "after", "undo"}`, `undo` writing the file back as it was. Settings that are not one JSONC object, or whose `plugins` or `plugins.pstack` is not an object, are refused `bad_input`.
      #|- `benny prompt render --config <yaml> --kind triage|reproduce [--config-path <path>]` answers `{"kind", "prompt", "run_slots"}`: the pinned prompt template with `{{BENNY_CONFIG_PATH}}` the configuration's path inside the repository (`--config-path`, else `--config`) and `{{SLACK_CHANNEL_ID}}` the source channel; `run_slots` are the trigger's, which the automation fills on each run. An absolute, `~` or `..` path is refused `bad_input`: a live prompt names committed files only.
      #|- `benny committed --target <repo> --branch <b> --config <yaml>`, the configuration read against `--target`, answers `{"branch", "paths": [{"path", "committed", "clean"}], "outside", "ok"}` for `.cursor/settings.json`, the pack, the configuration and the feature map it names, and the routing map it names when that is there: each tracked on the branch (`git ls-tree`) and unchanged since (`git diff`, no untracked file under it). `outside` lists those outside the repository, whose values a live prompt must paraphrase. It reads local refs only.
      #|- `benny artifacts check --config <yaml> [--target <repo>]` answers `{"artifact_directory", "repository", "findings", "ok"}`: an artifact directory inside the repository, and each capture, recording or log (`.mp4`, `.mov`, `.webm`, `.mkv`, `.har`, `.trace`, `.log`) tracked or staged in its index.
      #|- `benny artifacts prune --config <yaml> [--write]` answers `{"artifact_directory", "retention_hours", "expired": [{"path", "age_hours"}], "kept", "written", "undo"}`: each entry of `control.artifact_directory` whose newest file is older than `control.artifact_retention_hours`, removed with `--write`. A removal cannot be undone, so `undo` is null and the preview names each entry first. A directory that is the root, the home directory, the repository or holds or lies inside it is refused `bad_input`. The adapter's own cleanup is the agent's call.
      #|
      #|Each verb refuses `usage` for a value it needs and was not given, `not_found` for a file or repository or branch not there, `bad_input` for a file it cannot read as above, `write_failed` when a write fails, and `missing_tool` without `git` (`committed`, `artifacts check`).
    ),
    args=[
      @help.Arg::positional("verb", help="What to check.", values=[
        (
          "config", "Check a configuration and routing map, or copy the examples.",
        ),
        ("coords", "Freeze a run's source coordinates."),
        ("verdict", "Read the trusted verdict from a thread export."),
        ("marker", "Render a verdict's marker line."),
        ("pack", "Compare and merge the pack into a repository."),
        ("settings", "Enable pstack in `.cursor/settings.json`."),
        ("prompt", "Fill a live automation's prompt template."),
        ("committed", "Check the files a live automation reads are committed."),
        ("artifacts", "Check or prune local captures."),
      ]),
      @help.Arg::positional(
        "action",
        help="The verb's action, for the verbs that have one.",
        required=false,
        values=[
          ("check", "`config check`, `artifacts check`."),
          ("init", "`config init`."),
          ("sync", "`pack sync`."),
          ("enable", "`settings enable`."),
          ("render", "`prompt render`."),
          ("prune", "`artifacts prune`."),
        ],
      ),
      @help.Arg::option("config", help="The Benny configuration, YAML."),
      @help.Arg::option("routing", help="The routing map, for `config check`."),
      @help.Arg::option(
        "prompt",
        help="A prompt or plugin file `config check` scans for tokens.",
        repeatable=true,
      ),
      @help.Arg::option(
        "target",
        help="The target repository; the current directory when not given.",
      ),
      @help.Arg::option(
        "dir",
        help="Where `config init` copies to, read against `--target`; `.cursor/benny` when not given.",
      ),
      @help.Arg::flag(
        "with-routing",
        help="`config init` copies the routing map's example too.",
      ),
      @help.Arg::option("trigger", help="The trigger, a JSON file."),
      @help.Arg::option("thread", help="The thread export, a JSON file."),
      @help.Arg::option("thread-ts", help="The frozen `SOURCE_THREAD_TS`."),
      @help.Arg::option(
        "kind",
        help="`bug`, `performance` or `other` for `marker`; `triage` or `reproduce` for `prompt render`.",
      ),
      @help.Arg::option(
        "tracker",
        help="The tracker issue's URL, for `marker`.",
      ),
      @help.Arg::option(
        "config-path",
        help="The configuration's path inside the repository, as the prompt names it.",
      ),
      @help.Arg::option(
        "branch",
        help="The branch the automation's checkout uses, for `committed`.",
      ),
      @help.Arg::flag(
        "write",
        help="Write: without it, `config init`, `pack sync`, `settings enable` and `artifacts prune` only answer what they would do.",
      ),
    ],
  )
}

///|
/// What each verb needs given, by option, beside its action.
let benny_needs : FixedArray[(String, FixedArray[String])] = [
  ("config init", ["target"]),
  ("coords", ["trigger", "config"]),
  ("verdict", ["thread", "config", "thread-ts"]),
  ("marker", ["config", "kind"]),
  ("pack sync", ["target"]),
  ("settings enable", ["target"]),
  ("prompt render", ["config", "kind"]),
  ("committed", ["target", "branch", "config"]),
  ("artifacts prune", ["config"]),
  ("artifacts check", ["config"]),
]

///|
/// `benny`'s request, or the refusal naming each fault.
fn benny_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let verb = value(args, "verb")
  let action = value(args, "action")
  let actions = match @benny.verbs.iter().find_first(v => v.0 == verb) {
    Some(v) => v.1
    None => []
  }
  let usage = []
  if actions.is_empty() && action != "" {
    usage.push("`benny \{verb}` takes no action, and was given `\{action}`")
  } else if !actions.is_empty() && !actions.contains(action) {
    usage.push(
      "`benny \{verb}` takes one of: \{actions.iter().map(a => "`\{a}`").collect().join(", ")}",
    )
  }
  let command = if action == "" { verb } else { "\{verb} \{action}" }
  for need in benny_needs {
    if need.0 == command {
      for option in need.1 {
        if value(args, option) == "" {
          usage.push("`benny \{command}` takes `--\{option}`")
        }
      }
    }
  }
  if command == "config check" &&
    value(args, "config") == "" &&
    value(args, "routing") == "" &&
    values(args, "prompt").is_empty() {
    usage.push(
      "`benny config check` takes `--config`, `--routing` or `--prompt`",
    )
  }
  if usage.length() > 0 {
    return Err(@core.Answer::usage(usage.join("; ")))
  }
  let kind = value(args, "kind")
  let kinds = if verb == "prompt" {
    ["triage", "reproduce"]
  } else {
    ["bug", "performance", "other"]
  }
  if (verb == "prompt" || verb == "marker") && !kinds.contains(kind) {
    return Err(
      bad_input(["`--kind \{kind}` is not one of \{kinds.join(", ")}"]),
    )
  }
  let flag = fn(name : String) { args.flags.get(name).unwrap_or(false) }
  Ok(
    Benny({
      verb,
      action,
      config: value(args, "config"),
      routing: value(args, "routing"),
      prompts: FixedArray::from_array(values(args, "prompt")),
      target: value(args, "target"),
      dir: value(args, "dir"),
      with_routing: flag("with-routing"),
      trigger: value(args, "trigger"),
      thread: value(args, "thread"),
      thread_ts: value(args, "thread-ts"),
      kind,
      tracker: value(args, "tracker"),
      config_path: value(args, "config-path"),
      branch: value(args, "branch"),
      write: flag("write"),
    }),
  )
}

///|
/// `fix revisions`' help.
fn fix_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "fix",
    group=by_the_agent,
    text=(
      #|Answers the two revisions `reproduce-and-fix-issues`' verify-existing-fix compares: the baseline, before the fix, and the patched revision, with it.
      #|
      #|Run it before bringing up either side. With `--commit`, a merged fix, the baseline is its first parent; with `--pr-base` and `--pr-head`, a pull request, the baseline is their merge base, the revision the pull request starts from. It reads the repository on the caller's machine with `git rev-parse` and `git merge-base`, local refs only: it never fetches, so fetch the pull request's head yourself first. It answers:
      #|
      #|```json
      #|{"mode": "pull_request", "baseline": "3a9f…", "patched": "b71c…", "base": "e02d…"}
      #|```
      #|
      #|`mode` is `merged_commit` or `pull_request`; `base` is the base ref's tip, given only for a pull request. It refuses `usage` without `--commit` or both `--pr-base` and `--pr-head`, or with both forms; `not_found` for a path that is no repository or a revision it lacks; `bad_input` for a commit with no parent or refs with no common history; and `missing_tool` without `git`. Recording the URL, bringing the app up and comparing the two runs stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("revisions", "Answer a fix's baseline and patched revisions."),
      ]),
      @help.Arg::option(
        "repo",
        help="The repository; the current directory when not given.",
      ),
      @help.Arg::option("commit", help="The merged fix commit."),
      @help.Arg::option("pr-base", help="The pull request's base ref."),
      @help.Arg::option("pr-head", help="The pull request's head ref."),
    ],
  )
}

///|
/// `fix revisions`' request.
fn fix_request(args : @argparse.Matches) -> Result[@core.Request, @core.Answer] {
  let commit = value(args, "commit")
  let base = value(args, "pr-base")
  let head = value(args, "pr-head")
  let pr = base != "" || head != ""
  if (commit == "") == !pr || (pr && (base == "" || head == "")) {
    return Err(
      @core.Answer::usage(
        "`fix revisions` takes `--commit <sha>`, or `--pr-base <ref>` and `--pr-head <ref>`",
      ),
    )
  }
  Ok(FixRevisions(repo=value(args, "repo"), commit~, base~, head~))
}
