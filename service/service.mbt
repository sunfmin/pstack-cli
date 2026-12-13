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
    BenchCompare(runs~) => bench_compare(runs)
    WorktreeInventory(repo~, base~, prs~) => worktree_inventory(repo, base, prs)
    UpstreamDiff(checkout~, rev~) => upstream_diff(checkout, rev)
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
  }
}

///|
/// `value` as JSON.
fn[T : ToJson] js(value : T) -> Json {
  ToJson::to_json(value)
}

///|
/// `doctor`: whether each program a command runs is on `PATH`. The other
/// commands need nothing but the binary.
async fn doctor() -> @core.Answer {
  let findings = []
  let has_git = (Some(tool("git", ["--version"])) catch { _ => None })
    is Some((0, _))
  if !has_git {
    findings.push(
      (
        {
          finding: "`git` is not on PATH: `worktree inventory`, `upstream diff`, `forge resolve`, `branch state`, `patch compare`, `benny committed`, `benny artifacts check`, `fix revisions`, `diff stat`, `scope diff`, `comments scan`, `refs count`, `history log`, `commits check`, `rules check --exceptions` and `pr watch --stack` without `--pr` refuse `missing_tool`; `rules check` leaves names unchecked; `skills find` answers `last_commit` null and `skill lint --kind formal` leaves the sync commit unchecked",
          fix: "install git (on macOS `xcode-select --install`) or put it on PATH",
        } : @core.Finding),
    )
  }
  let has_du = (Some(tool("du", ["-sk", "."])) catch { _ => None })
    is Some((0, _))
  if !has_du {
    findings.push({
      finding: "`du` is not on PATH: `worktree inventory` answers `size_kb` null",
      fix: "put the system's `du` on PATH",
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
