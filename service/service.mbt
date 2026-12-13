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
          finding: "`git` is not on PATH: `worktree inventory` and `upstream diff` refuse `missing_tool`",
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
