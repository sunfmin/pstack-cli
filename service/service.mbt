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
          finding: "`git` is not on PATH: `worktree inventory`, `upstream diff`, `forge resolve`, `branch state`, `patch compare`, `benny committed`, `benny artifacts check`, `fix revisions` and `pr watch --stack` without `--pr` refuse `missing_tool`; `skills find` answers `last_commit` null and `skill lint --kind formal` leaves the sync commit unchecked",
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
  Doctor(findings=FixedArray::from_array(findings))
}
