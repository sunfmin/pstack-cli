///|
/// The binary's name, as its messages write it.
pub let binary : String = "pstack-cli"

///|
/// A command, as data: what the binary parsed.
#derive(Eq, Debug)
pub(all) enum Request {
  /// `pstack-cli doctor`.
  Doctor
  /// `pstack-cli recall search`.
  RecallSearch(@recall.Query)
  /// `pstack-cli decision log|check|unlog`.
  Decision(@decisions.Ask)
  /// `pstack-cli bench compare`: the runs file's path, and whether the
  /// rank-sum test is asked for (`--test rank-sum`).
  BenchCompare(runs~ : String, rank_sum~ : Bool)
  /// `pstack-cli worktree inventory`.
  WorktreeInventory(repo~ : String, base~ : String, prs~ : String)
  /// `pstack-cli upstream diff`.
  UpstreamDiff(checkout~ : String, rev~ : String)
  /// `pstack-cli statechart doctor|run|view-check|handoff|render`.
  Statechart(@statechart.Ask)
  /// `pstack-cli verify coverage|sync-diff|scope`.
  Verify(@verify.Ask)
  /// `pstack-cli settings show|get|apply`.
  Settings(Settings)
  /// `pstack-cli skills find` and `skill check|lint|locate|fork`.
  Skill(SkillAsk)
  /// `pstack-cli harness detect`: the workspace and the home it probes.
  HarnessDetect(workspace~ : String, home~ : String)
  /// `pstack-cli featuremap check`: a feature map, its shape.
  FeaturemapCheck(path~ : String, shape~ : String)
  /// `pstack-cli evidence check`: the location, the globs it must hold, the
  /// glob of its candidate directories.
  EvidenceCheck(dir~ : String, expect~ : FixedArray[String], each~ : String)
  /// `pstack-cli benny …`: Benny's fixed checks.
  Benny(@benny.Ask)
  /// `pstack-cli fix revisions`: a fix's baseline and patched revisions,
  /// from a merged `commit` or a pull request's `base` and `head`.
  FixRevisions(repo~ : String, commit~ : String, base~ : String, head~ : String)
  /// `pstack-cli pr snapshot`: the gh file, the PR (0 for every one in it),
  /// the trunk.
  PrSnapshot(view~ : String, pr~ : Int32, trunk~ : String)
  /// `pstack-cli pr watch`.
  PrWatch(@prs.Watch)
  /// `pstack-cli pr lint`: the title, the body file.
  PrLint(title~ : String, body~ : String)
  /// `pstack-cli forge resolve`.
  ForgeResolve(repo~ : String)
  /// `pstack-cli branch state`.
  BranchState(repo~ : String, base~ : String)
  /// `pstack-cli patch compare`: two revisions, each with the base its
  /// patch is taken against (empty for its parent).
  PatchCompare(
    repo~ : String,
    a~ : String,
    b~ : String,
    a_base~ : String,
    b_base~ : String,
  )
  /// `pstack-cli botui slug`: the routine's name.
  BotuiSlug(name~ : String)
  /// `pstack-cli botui check-url`: the pasted webhook URL.
  BotuiCheckUrl(url~ : String)
  /// `pstack-cli botui config`: the UI's directory, the webhook URL, the
  /// connector's credential file, and whether to write.
  BotuiConfig(dir~ : String, url~ : String, key_file~ : String, write~ : Bool)
  /// `pstack-cli botui wake`: the file holding the wake's event.
  BotuiWake(event~ : String)
  /// `pstack-cli tailnet urls`: the page's port, and whether to probe it.
  TailnetUrls(port~ : Int32, probe~ : Bool)
  /// `pstack-cli diff stat`.
  DiffStat(repo~ : String, base~ : String)
  /// `pstack-cli scope diff`: the change from the merge base, or with
  /// `patch` the uncommitted changes written as one patch file.
  ScopeDiff(
    repo~ : String,
    base~ : String,
    symbols~ : Bool,
    patch~ : String,
    write~ : Bool,
  )
  /// `pstack-cli comments scan`.
  CommentsScan(repo~ : String, base~ : String, since~ : String)
  /// `pstack-cli refs count`.
  RefsCount(repo~ : String, symbol~ : String)
  /// `pstack-cli history log`.
  HistoryLog(
    repo~ : String,
    since~ : String,
    reverts~ : Bool,
    path~ : String,
    symbol~ : String,
  )
  /// `pstack-cli prose lint`: the file, the rule sets, the root its paths
  /// are checked under (empty: unchecked).
  ProseLint(file~ : String, rules~ : FixedArray[String], root~ : String)
  /// `pstack-cli prose inventory`: the root, an earlier answer to compare
  /// with (empty: none), and globs of more files to measure.
  ProseInventory(root~ : String, against~ : String, paths~ : FixedArray[String])
  /// `pstack-cli text repeats`: the root and the globs of the files.
  TextRepeats(root~ : String, files~ : FixedArray[String])
  /// `pstack-cli ts scan`: the root, the globs of the files, and whether to
  /// list the switches without an exhaustive default.
  TsScan(root~ : String, paths~ : FixedArray[String], exhaustive~ : Bool)
  /// `pstack-cli rules check`: the instruction file, the root its enforcers
  /// are found under, and whether to list the inline exceptions instead.
  RulesCheck(file~ : String, root~ : String, exceptions~ : Bool)
  /// `pstack-cli deps pin`: the root and the package's name.
  DepsPin(root~ : String, name~ : String)
  /// `pstack-cli commits check`: the repository, the base of the range, the
  /// check to run at each commit, its timeout in seconds.
  CommitsCheck(repo~ : String, base~ : String, run~ : String, timeout~ : Int32)
  /// `pstack-cli idempotence check`: the command, the state directory it
  /// runs on (a copy of), its timeout in seconds.
  IdempotenceCheck(run~ : String, state~ : String, timeout~ : Int32)
  /// `pstack-cli findings rerun`: the findings file, each run's timeout in
  /// seconds.
  FindingsRerun(file~ : String, timeout~ : Int32)
  /// `pstack-cli transcript actions`.
  Transcript(@transcripts.Ask)
  /// `pstack-cli eval opens|blind|blind-check|scorecard`.
  Eval(@evals.Ask)
  /// `pstack-cli bench host`.
  BenchHost
  /// `pstack-cli bench bound`.
  BenchBound(@bench.Bound)
  /// `pstack-cli models resolve`: the role, the harness, the parent's slug.
  ModelsResolve(role~ : String, harness~ : String, parent~ : String)
  /// `pstack-cli swarm check`: one brief and result, or a directory of each.
  SwarmCheck(brief~ : String, result~ : String)
  /// `pstack-cli worktree alloc`.
  WorktreeAlloc(repo~ : String, name~ : String, count~ : Int32, write~ : Bool)
  /// `pstack-cli disk snapshot`.
  DiskSnapshot(path~ : String, save~ : String, against~ : String, write~ : Bool)
  /// `pstack-cli trace load|diff`.
  Trace(@traces.Ask)
  /// `pstack-cli image diff`.
  ImageDiff(
    a~ : String,
    b~ : String,
    out~ : String,
    tolerance~ : Int32,
    write~ : Bool,
  )
  /// `pstack-cli video render|check`.
  Video(@media.Ask)
}

///|
/// What `doctor` found, and the line that fixes it.
#derive(Eq, Debug)
pub(all) struct Finding {
  finding : String
  fix : String
}

///|
/// Why `pstack-cli` refused a command.
#derive(Eq, Debug)
pub(all) enum Refusal {
  /// The arguments do not parse.
  Usage
  /// The arguments parse, but a value is out of its bounds.
  BadInput
  /// What a write would change is no longer what it read.
  Conflict
  /// The machine refused a write.
  WriteFailed
  /// A file or directory the command reads is not there.
  NotFound
  /// A program the command runs is not on `PATH`.
  MissingTool
}

///|
/// Every refusal, in the order the manual lists them.
pub fn Refusal::all() -> Array[Refusal] {
  [Usage, BadInput, Conflict, WriteFailed, NotFound, MissingTool]
}

///|
pub impl @help.Table for Refusal with fn code(self) {
  match self {
    Usage => "usage"
    BadInput => "bad_input"
    Conflict => "conflict"
    WriteFailed => "write_failed"
    NotFound => "not_found"
    MissingTool => "missing_tool"
  }
}

///|
pub impl @help.Table for Refusal with fn help(self) {
  match self {
    Usage =>
      "The arguments do not parse: the message names what is wrong, and the command's `--help` says what it takes."
    BadInput =>
      "A value is out of its bounds (a window of days, a path that must be absolute): the message names the value and the bound."
    Conflict =>
      "What the write would change is no longer what it read (an undo of an append the log has since grown past): nothing was written."
    WriteFailed =>
      "The machine refused a write (a directory missing or read-only): nothing was changed, and the message names the path."
    NotFound =>
      "A file, directory or repository the command reads is not there: the message names it."
    MissingTool =>
      "A program the command runs (`git`) is not on `PATH`: the message names it; nothing was read or changed."
  }
}

///|
/// One reason a command was refused: its code, what happened, its fix.
#derive(Eq, Debug)
pub(all) struct Fault {
  code : Refusal
  message : String
  fix : String
}

///|
/// What a command answers: the one JSON object it prints. Its lists are
/// `FixedArray`s: `moon prove` 0.1.20261207 cannot read an `Array` in an
/// enum's payload.
#derive(Eq, Debug)
pub(all) enum Answer {
  /// `doctor`'s answer: each finding with its fix.
  Doctor(findings~ : FixedArray[Finding])
  /// A refusal, naming every fault at once.
  Refused(error~ : String, faults~ : FixedArray[Fault])
  /// A task command's answer, its JSON written by the package that decides
  /// it, kept as text: `moon prove` cannot read a `Json` payload.
  Report(json~ : String)
}

///|
/// An exit code: 0 for an answer, 1 to 125 for a refusal, so it never reads
/// as a signal or a shell's own code. Its one constructor checks the bound.
#derive(Eq, Debug)
pub struct ExitCode {
  code : Int32
}

///|
/// The only way to make an exit code: `moon prove` refuses one past 125.
pub fn ExitCode::new(
  code : Int32,
) -> ExitCode where {
  proof_require: 0 <= code && code <= 125,
} {
  { code, }
}

///|
/// The code, for the process to exit with.
pub fn ExitCode::get(self : ExitCode) -> Int32 {
  self.code
}

///|
/// The exit code a command refused for this reason exits with.
pub fn Refusal::exit_code(
  self : Refusal,
) -> ExitCode where {
  proof_ensure: result => 0 <= result.code && result.code <= 125,
} {
  match self {
    Usage => ExitCode::new(2)
    BadInput => ExitCode::new(3)
    Conflict => ExitCode::new(4)
    WriteFailed => ExitCode::new(5)
    NotFound => ExitCode::new(6)
    MissingTool => ExitCode::new(7)
  }
}

///|
/// The answer when the arguments did not parse: `message` says why.
pub fn Answer::usage(message : String) -> Answer {
  Answer::refuse(
    Usage,
    message,
    "run `\{binary} --help`, then the command with what it takes",
  )
}

///|
/// The answer of a task command: `json`, as its package writes it.
pub fn Answer::report(json : Json) -> Answer {
  Report(json=json.stringify())
}

///|
/// The answer refusing for `code`: `message` says what happened, `fix` what
/// to do.
pub fn Answer::refuse(code : Refusal, message : String, fix : String) -> Answer {
  Refused(error=message, faults=[{ code, message, fix, }])
}

///|
/// The exit code: derived here, from the first fault's refusal.
pub fn Answer::exit_code(
  self : Answer,
) -> ExitCode where {
  proof_ensure: result => 0 <= result.code && result.code <= 125,
} {
  match self {
    Refused(faults~, ..) =>
      if faults.length() > 0 {
        faults[0].code.exit_code()
      } else {
        ExitCode::new(1)
      }
    _ => ExitCode::new(0)
  }
}

///|
/// What `settings show|get|apply` is asked: the verb, the harness's name, the home
/// its settings file is under, the role `get` reads, and what `apply`
/// takes: the budget, the detected slugs' file, each `--set`, `--write`.
#derive(Eq, Debug, ToJson, @json.FromJson)
pub(all) struct Settings {
  verb : String
  harness : String
  home : String
  key : String
  budget : String
  detected : String
  set : FixedArray[(String, String)]
  write : Bool
}

///|
/// What `skills find` or `skill check|lint|locate|fork` is asked: the verb
/// (`find` for `skills find`), the skill directory or name, the kind or
/// glob, the workspace and home it searches, the harness's name (empty for none), the repository a
/// sync commit resolves in, the fork's destination and `--write`.
#derive(Eq, Debug, ToJson, @json.FromJson)
pub(all) struct SkillAsk {
  verb : String
  dir : String
  name : String
  kind : String
  workspace : String
  home : String
  harness : String
  repo : String
  to : String
  write : Bool
}
