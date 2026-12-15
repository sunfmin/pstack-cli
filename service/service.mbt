///|
/// Answers every command: the one function the binary carries a `Request` to.
/// It reads the machine it runs on, the caller's: each command's help says
/// what.
pub async fn handle(request : @core.Request) -> @core.Answer {
  answer(request) catch {
    Missing(program) => missing(program)
    e => raise e
  }
}

///|
/// `handle`'s dispatch; a program a command runs that is not on `PATH`
/// raises `Missing`, refused once, in `handle`.
async fn answer(request : @core.Request) -> @core.Answer {
  match request {
    Doctor => doctor()
    RecallSearch(query) => @core.Answer::report(recall_search(query))
    Decision(ask) => decision(ask)
    BenchCompare(runs~, rank_sum~) => bench_compare(runs, rank_sum~)
    WorktreeInventory(repo~, base~, prs~) => worktree_inventory(repo, base, prs)
    UpstreamDiff(checkout~, rev~) => upstream_diff(checkout, rev)
    Statechart(ask) => statechart(ask)
    Verify(ask) => verify(ask)
    Settings(ask) => settings(ask)
    Skill(ask) => skill(ask)
    HarnessDetect(workspace~, home~) => harness_detect(workspace, home)
    FeaturemapCheck(path~, shape~) => featuremap_check(path, shape)
    EvidenceCheck(dir~, expect~, each~) => evidence_check(dir, expect, each)
    Benny(ask) => benny(ask)
    FixRevisions(repo~, commit~, base~, head~) =>
      fix_revisions(repo, commit, base, head)
    PrSnapshot(view~, pr~, trunk~) => pr_snapshot(view, pr, trunk)
    PrWatch(w) => pr_watch(w)
    PrLint(title~, body~) => pr_lint(title, body)
    ForgeResolve(repo~) => forge_resolve(repo)
    BranchState(repo~, base~) => branch_state(repo, base)
    PatchCompare(repo~, a~, b~, a_base~, b_base~) =>
      patch_compare(repo, a, b, a_base, b_base)
    BotuiSlug(name~) => botui_slug(name)
    BotuiCheckUrl(url~) => botui_check_url(url)
    BotuiConfig(dir~, url~, key_file~, write~) =>
      botui_config(dir, url, key_file, write)
    BotuiWake(event~) => botui_wake(event)
    TailnetUrls(port~, probe~) => tailnet_urls(port, probe)
    DiffStat(repo~, base~) => diff_stat(repo, base)
    ScopeDiff(repo~, base~, symbols~, patch~, write~) =>
      if patch == "" {
        scope_diff(repo, base, symbols)
      } else {
        scope_patch(repo, patch, write)
      }
    CommentsScan(repo~, base~, since~) => comments_scan(repo, base, since)
    RefsCount(repo~, symbol~) => refs_count(repo, symbol)
    HistoryLog(repo~, since~, reverts~, path~, symbol~) =>
      history_log(repo, since, reverts, path, symbol)
    ProseLint(file~, rules~, root~) => prose_lint(file, rules, root)
    ProseInventory(root~, against~, paths~) =>
      prose_inventory(root, against, paths)
    TextRepeats(root~, files~) => text_repeats(root, files)
    TsScan(root~, paths~, exhaustive~) => ts_scan(root, paths, exhaustive)
    RulesCheck(file~, root~, exceptions~) => rules_check(file, root, exceptions)
    DepsPin(root~, name~) => deps_pin(root, name)
    CommitsCheck(repo~, base~, run~, timeout~) =>
      commits_check(repo, base, run, timeout)
    IdempotenceCheck(run~, state~, timeout~) =>
      idempotence_check(run, state, timeout)
    FindingsRerun(file~, timeout~) => findings_rerun(file, timeout)
    Transcript(ask) => transcript_actions(ask)
    Eval(ask) => eval(ask)
    BenchHost => bench_host()
    BenchBound(b) => @core.Answer::report(@bench.bound(b))
    ModelsResolve(role~, harness~, parent~) =>
      models_resolve(role, harness, parent)
    SwarmCheck(brief~, result~) => swarm_check(brief, result)
    WorktreeAlloc(repo~, name~, count~, write~) =>
      worktree_alloc(repo, name, count, write)
    DiskSnapshot(path~, save~, against~, write~) =>
      disk_snapshot(path, save, against, write)
    Trace(ask) =>
      if ask.verb == "diff" {
        trace_diff(ask)
      } else {
        trace_load(ask)
      }
    ImageDiff(a~, b~, out~, tolerance~, write~) =>
      image_diff(a, b, out, tolerance, write)
    Video(ask) =>
      if ask.verb == "check" {
        video_check(ask)
      } else {
        video_render(ask)
      }
  }
}

///|
/// `value` as JSON.
fn[T : ToJson] js(value : T) -> Json {
  ToJson::to_json(value)
}

///|
/// Each program a command runs, how to ask whether it is there, what is
/// lost without it, and the fix: `doctor`'s table. None is ever downloaded.
let programs : Array[(String, Array[String], String, String)] = [
  (
    "git",
    ["--version"],
    "`worktree inventory`, `upstream diff`, `forge resolve`, `branch state`, `patch compare`, `benny committed`, `benny artifacts check`, `fix revisions`, `diff stat`, `scope diff`, `comments scan`, `refs count`, `history log`, `commits check`, `rules check --exceptions`, a commit in `decision evidence` and `pr watch --stack` without `--pr` refuse `missing_tool`; `rules check` leaves names unchecked; `worktree alloc` makes directories, not worktrees; `skills find` answers `last_commit` null and `skill lint --kind formal` leaves the sync commit unchecked",
    "install git (on macOS `xcode-select --install`) or put it on PATH",
  ),
  (
    "du",
    ["-sk", "."],
    "`worktree inventory` answers `size_kb` null",
    "put the system's `du` on PATH",
  ),
  (
    "sh",
    ["-c", "true"],
    "`commits check`, `idempotence check` and `findings rerun`, which run your command with it, refuse `missing_tool`",
    "put the system's `/bin/sh` on PATH",
  ),
  (
    "df",
    ["-Pk", "."],
    "`disk snapshot` refuses `missing_tool`",
    "put the system's `df` on PATH",
  ),
  (
    "ps",
    ["-p", "1"],
    "`bench host` answers `top` null",
    "put the system's `ps` on PATH",
  ),
  (
    "sqlite3",
    ["--version"],
    "`trace load --write` and `trace diff` refuse `missing_tool`",
    "install sqlite3 (macOS ships it; `apt install sqlite3`) or put it on PATH",
  ),
  (
    "gzip",
    ["--version"],
    "`trace load` refuses `missing_tool` for a gzipped capture",
    "put the system's `gzip` on PATH",
  ),
  (
    "ffmpeg",
    ["-version"],
    "`image diff`, `video render` and `video check` refuse `missing_tool`",
    "install ffmpeg yourself (`brew install ffmpeg`, `apt install ffmpeg`) or put it on PATH: it is never downloaded",
  ),
  (
    "ffprobe",
    ["-version"],
    "`image diff` and `video check` refuse `missing_tool`",
    "install ffmpeg, which carries ffprobe, or put it on PATH",
  ),
]

///|
/// `doctor`: whether each program a command runs is on `PATH`, and on a
/// host with no `/proc/loadavg`, `sysctl`. The other commands need nothing
/// but the binary.
async fn doctor() -> @core.Answer {
  let findings = []
  let table = programs.copy()
  if !(@fs.exists("/proc/loadavg") catch { _ => false }) {
    table.push(
      (
        "sysctl",
        ["-n", "hw.ncpu"],
        "`bench host` refuses `missing_tool`: no load average to read",
        "put the system's `sysctl` on PATH",
      ),
    )
  }
  for p in table {
    let (program, args, lost, fix) = p
    let there = (Some(tool(program, args)) catch { _ => None }) is Some(_)
    if !there {
      findings.push(
        (
          { finding: "`\{program}` is not on PATH: \{lost}", fix, } :
          @core.Finding),
      )
    }
  }
  if drawtext_ffmpeg() is None {
    findings.push({
      finding: "no `ffmpeg` draws text (its `drawtext` filter, which Homebrew's `ffmpeg` lacks): `video render --write` refuses `missing_tool`",
      fix: no_drawtext_fix,
    })
  }
  let has_sh = (Some(tool("sh", ["-c", "true"])) catch { _ => None })
    is Some((0, _))
  if !has_sh {
    findings.push({
      finding: "`sh` is not on PATH: `commits check`, `idempotence check` and `findings rerun`, which run your command with it, refuse `missing_tool`",
      fix: "put the system's `/bin/sh` on PATH",
    })
  }
  Doctor(findings=FixedArray::from_array(findings))
}

///|
/// `statechart`'s verbs.
async fn statechart(ask : @statechart.Ask) -> @core.Answer {
  match ask.verb {
    "doctor" => statechart_doctor(ask)
    "handoff" => statechart_handoff(ask)
    "view-check" => statechart_view_check(ask)
    "render" => statechart_render(ask)
    _ => statechart_run(ask)
  }
}
