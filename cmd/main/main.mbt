///|
/// Who runs a command: the agent.
let by_the_agent : String = "Run by the agent"

///|
/// The binary's commands, each answering its help.
enum Command {
  Doctor
  Help
  Recall
  Decision
  Bench
  Worktree
  Upstream
  Pr
  Forge
  Branch
  Patch
  Botui
  Tailnet
  Coverage
  Statechart
  Verify
  Settings
  Skills
  Skill
  Harness
  Featuremap
  Evidence
  Benny
  Fix
  Diff
  Scope
  Comments
  Refs
  History
  Prose
  Text
  Ts
  Rules
  Deps
  Commits
  Idempotence
  Findings
  Transcript
  Eval
  Models
  Swarm
  Disk
  Trace
  Image
  Video
}

///|
impl @help.Command for Command with fn help(self) {
  match self {
    Doctor =>
      @help.CommandHelp::new(
        "doctor",
        group=by_the_agent,
        text=(
          #|Says whether this machine can run `pstack-cli`: reads everything, changes nothing.
          #|
          #|It checks that each program a command runs is on `PATH`: `git` (`worktree inventory`, `worktree alloc`, `upstream diff`, `decision evidence`, `forge resolve`, `branch state`, `patch compare`, `benny committed`, `benny artifacts check` and `fix revisions` run it; every command that reads a change or its history runs it; `skills find` and `skill lint --kind formal` read dates and commits with it), `du` (sizes), `sh` (which runs your command for `commits check`, `idempotence check` and `findings rerun`), `df` (`disk snapshot`), `ps` and, where there is no `/proc/loadavg`, `sysctl` (`bench host`), `sqlite3` and `gzip` (`trace`), and `ffmpeg` and `ffprobe` (`image diff`, `video`), and that one ffmpeg draws text (lists the `drawtext` filter), as `video render --write` needs: Homebrew's `ffmpeg-full` keg beside a `<prefix>/bin` on `PATH`, or `ffmpeg` on `PATH`, which Homebrew's is not. None is ever downloaded: each finding names what is lost without it and the fix. `tailnet urls` reads `tailscale` and probes with `curl`, and answers for itself when either is missing. Every other command needs only the binary: no installed skill, no upstream clone, no model, no network. Answers `{"findings": [{"finding": "…", "fix": "…"}]}`, empty when there is nothing to fix.
        ),
      )
    Help =>
      @help.CommandHelp::new(
        "help",
        group=by_the_agent,
        text=(
          #|Shows one topic of this manual, or all of it: each upstream pstack skill is a topic under its own name.
          #|
          #|`pstack-cli help <skill>` answers the skill's guidance offline: what it is for, where it comes from, the steps `pstack-cli` runs for it and the steps that stay with the agent, its supporting files, and the skill's own text. `pstack-cli help <skill>/<file>` answers one supporting file, such as `pstack-cli help poteto-mode/playbooks/bug-fix.md`. It reads nothing and writes nothing; it answers Markdown, not JSON. A topic or file that does not exist is refused, `usage`, naming what does.
        ),
        args=[
          @help.Arg::positional(
            "topic",
            help="The topic, a skill's name, `<skill>/<file>`, or `all` for the whole manual; none answers the index.",
            required=false,
          ),
        ],
      )
    Recall => recall_help()
    Decision => decision_help()
    Bench => bench_help()
    Worktree => worktree_help()
    Upstream => upstream_help()
    Pr => pr_help()
    Forge => forge_help()
    Branch => branch_help()
    Patch => patch_help()
    Botui => botui_help()
    Tailnet => tailnet_help()
    Coverage => coverage_help()
    Statechart => statechart_help()
    Verify => verify_help()
    Settings => settings_help()
    Skills => skills_help()
    Skill => skill_help()
    Harness => harness_help()
    Featuremap => featuremap_help()
    Evidence => evidence_help()
    Benny => benny_help()
    Fix => fix_help()
    Diff => diff_help()
    Scope => scope_help()
    Comments => comments_help()
    Refs => refs_help()
    History => history_help()
    Prose => prose_help()
    Text => text_help()
    Ts => ts_help()
    Rules => rules_help()
    Deps => deps_help()
    Commits => commits_help()
    Idempotence => idempotence_help()
    Findings => findings_help()
    Transcript => transcript_help()
    Eval => eval_help()
    Models => models_help()
    Swarm => swarm_help()
    Disk => disk_help()
    Trace => trace_help()
    Image => image_help()
    Video => video_help()
  }
}

///|
/// The binary's manual, assembled from the help written on each type.
fn manual() -> @help.Help[Command] {
  @help.Help::new(
    @core.binary,
    text=(
      #|An unofficial port of the pstack agent skills: each skill's text is a help topic under its own name, and each of its fixed steps a command.
      #|
      #|Every command answers one JSON object on stdout, with `--json` or without; none answers in words. A refusal is `{"error": "…", "faults": [{"code": "…", "message": "…", "fix": "…"}]}`, its exit code the first fault's; each code is one of:
      #|
      #|{table:refusal}
      #|
      #|Run `pstack-cli doctor` first on a new host.
    ),
    commands=[
      Doctor,
      Help,
      Recall,
      Decision,
      Bench,
      Worktree,
      Upstream,
      Pr,
      Forge,
      Branch,
      Patch,
      Botui,
      Tailnet,
      Coverage,
      Statechart,
      Verify,
      Settings,
      Skills,
      Skill,
      Harness,
      Featuremap,
      Evidence,
      Benny,
      Fix,
      Diff,
      Scope,
      Comments,
      Refs,
      History,
      Prose,
      Text,
      Ts,
      Rules,
      Deps,
      Commits,
      Idempotence,
      Findings,
      Transcript,
      Eval,
      Models,
      Swarm,
      Disk,
      Trace,
      Image,
      Video,
    ],
  )
  .table("refusal", @core.Refusal::all())
  .constant("snippet_width", @recall.snippet_width)
  .constant("max_snippets", @recall.max_snippets)
  .constant("max_days", @recall.max_days)
  .constant("default_limit", @recall.default_limit)
  .constant("min_runs", @bench.min_runs)
  .constant("exact_max_runs", @bench.exact_max_runs)
  .constant("busy_load_per_core", @bench.busy_load_per_core)
  .constant("default_last", @decisions.default_last)
  .constant("banned", "`" + @evals.banned.join("`, `") + "`")
  .constant("recent_chat_days", @worktrees.recent_chat_days)
  .constant("tlc_release", @statechart.tlc_release)
  .constant("lean_release", @statechart.lean_release)
  .constant("arrow_budget", @statechart.arrow_budget)
  .constant("gh_fields", @prs.gh_fields)
  .constant("max_body_lines", @prs.max_body_lines)
  .constant("config_file", @botui.config_file)
  .constant("max_commas", @prose.max_commas)
  .constant("instruction_words", @prose.instruction_words)
  .constant("sentence_words", @prose.sentence_words)
  .constant("what_happened_words", @prose.what_happened_words)
  .constant("item_words", @prose.item_words)
  .constant("diagram_boxes", @prose.diagram_boxes)
  .constant("label_words", @prose.label_words)
  .constant("min_repeat_chars", @prose.min_repeat_chars)
  .constant("default_timeout", @runs.default_timeout)
  .constant("max_output", @runs.max_output)
  .constant("max_count", @worktrees.max_count)
  .constant("max_changes", @traces.max_changes)
  .constant("check_fps", @service.check_fps)
  .constant("match_width", @media.match_width)
  .constant("match_height", @media.match_height)
  .constant("same_frame", @media.same_frame)
  |> skill_topics
}

///|
/// Prints `answer` and exits with its code.
fn finish(answer : @core.Answer) -> Unit {
  @output.answer(ToJson::to_json(answer))
  exit(answer)
}

///|
/// Exits with `answer`'s code, once it is printed.
fn exit(answer : @core.Answer) -> Unit {
  let code = answer.exit_code().get()
  if code != 0 {
    @env.exit(code)
  }
}

///|
/// Answers `help`: the index with no topic, else the topic, `all` the whole
/// manual.
fn help(manual : @help.Help[Command], args : @argparse.Matches) -> Unit {
  let topic = value(args, "topic")
  if supporting_file(topic) is Some(text) {
    return @output.markdown(text)
  }
  let answer = try {
    if topic == "" {
      manual.index()
    } else {
      manual.topic_help(topic)
    }
  } catch {
    Faults(faults) => return finish(@core.Answer::usage(faults.join("; ")))
  }
  @output.markdown(answer)
}

///|
/// Entry point: parse argv into a `Request`, carry it to `handle`, print its
/// `Answer` with the exit code it derives.
async fn main {
  let argv = @env.args()[1:].to_owned()
  if argv == ["--version"] {
    @output.markdown("\{@core.binary} \{version}")
    return
  }
  let manual = manual()
  match manual.parse(argv, env=@env.get_env_vars()) {
    Answer(text) => @output.markdown(text)
    Refused(why) => finish(@core.Answer::usage(why))
    Run(Doctor, _) => finish(@service.handle(Doctor))
    Run(Help, args) => help(manual, args)
    Run(Recall, args) => carry(recall_request(args))
    Run(Decision, args) => carry(decision_request(args))
    Run(Bench, args) => carry(bench_request(args))
    Run(Worktree, args) => carry(worktree_request(args))
    Run(Disk, args) => carry(Ok(disk_request(args)))
    Run(Trace, args) => carry(trace_request(args))
    Run(Image, args) => carry(image_request(args))
    Run(Video, args) => carry(video_request(args))
    Run(Upstream, args) => carry(upstream_request(args))
    Run(Settings, args) => carry(settings_request(args))
    Run(Skills, args) => carry(skill_request("skills", args))
    Run(Skill, args) => carry(skill_request("skill", args))
    Run(Harness, args) => {
      let usage = []
      let home = home_of(args, usage)
      if usage.length() > 0 {
        return finish(@core.Answer::usage(usage.join("; ")))
      }
      carry(
        Ok(HarnessDetect(workspace=or_cwd(value(args, "workspace")), home~)),
      )
    }
    Run(Featuremap, args) => carry(featuremap_request(args))
    Run(Evidence, args) => carry(evidence_request(args))
    Run(Benny, args) => carry(benny_request(args))
    Run(Fix, args) => carry(fix_request(args))
    Run(Pr, args) => carry(pr_request(args))
    Run(Forge, args) =>
      carry(Ok(ForgeResolve(repo=or_cwd(value(args, "repo")))))
    Run(Branch, args) =>
      carry(
        Ok(
          BranchState(
            repo=or_cwd(value(args, "repo")),
            base=value(args, "base"),
          ),
        ),
      )
    Run(Statechart, args) => carry(statechart_request(args))
    Run(Verify, args) => carry(verify_request(args))
    Run(Patch, args) => carry(patch_request(args))
    Run(Botui, args) => carry(botui_request(args))
    Run(Tailnet, args) => carry(tailnet_request(args))
    Run(Diff | Scope | Comments | Refs | History as c, args) =>
      carry(changes_request(c, args))
    Run(Prose | Text as c, args) => carry(prose_request(c, args))
    Run(Ts | Rules | Deps as c, args) => carry(code_request(c, args))
    Run(Commits | Idempotence | Findings as c, args) =>
      carry(runs_request(c, args))
    Run(Transcript, args) => carry(transcript_request(args))
    Run(Eval, args) => carry(eval_request(args))
    Run(Models, args) => carry(models_request(args))
    Run(Swarm, args) => carry(swarm_request(args))
    Run(Coverage, _) =>
      finish(
        @core.Answer::report(
          @audit.report(@catalog.skills(), coverage_faults(manual, None)),
        ),
      )
  }
}

///|
/// The one value an argument was given; empty when it was given none.
fn value(args : @argparse.Matches, name : String) -> String {
  match args.values.get(name) {
    Some([value, ..]) => value
    _ => ""
  }
}

///|
/// Carries a parsed request to `handle` and prints its answer, or prints the
/// refusal parsing gave.
async fn carry(parsed : Result[@core.Request, @core.Answer]) -> Unit {
  match parsed {
    Ok(request) => finish(@service.handle(request))
    Err(answer) => finish(answer)
  }
}

///|
/// The `usage` refusal naming each of `names` that `command` takes and was
/// not given; `None` when every one was.
fn missing_options(
  args : @argparse.Matches,
  command : String,
  names : Array[String],
) -> @core.Answer? {
  let missing = names
    .filter(n => value(args, n) == "")
    .map(n => "`\{command}` takes `--\{n}`")
  if missing.is_empty() {
    None
  } else {
    Some(@core.Answer::usage(missing.join("; ")))
  }
}
