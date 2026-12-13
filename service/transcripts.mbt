///|
/// Whether the transcript at `path` is the workspace's own, by recall's
/// exact-workspace rule; a Codex file's first line alone is read to say.
async fn owned(path : String, workspace : String) -> Bool {
  let home = @env.get_env_var("HOME").unwrap_or("")
  let first = if @transcripts.under_codex(path, home) {
    first_line(path)
  } else {
    ""
  }
  @transcripts.owned_by(path, home, workspace, first)
}

///|
/// The refusal of a transcript that is not the workspace's own: never read,
/// never named beyond the path the caller gave.
fn not_ours(path : String, workspace : String) -> @core.Answer {
  @core.Answer::refuse(
    BadInput,
    "`\{path}` is not one of `\{workspace}`'s own transcripts",
    "pass a transcript under the workspace's own session directory (`pstack-cli recall search` lists them), or `--workspace` the workspace it belongs to: another workspace's chats are never read",
  )
}

///|
/// `transcript actions`: one transcript of the workspace, its actions in
/// order.
async fn transcript_actions(ask : @transcripts.Ask) -> @core.Answer {
  if !(@fs.exists(ask.path) catch { _ => false }) {
    return @core.Answer::refuse(
      NotFound,
      "no transcript `\{ask.path}`",
      "pass the path of a transcript `pstack-cli recall search` lists",
    )
  }
  if !owned(ask.path, ask.workspace) {
    return not_ours(ask.path, ask.workspace)
  }
  let got = @transcripts.extract(read_lines(ask.path))
  let n = got.actions.length()
  let actions = if ask.last > 0 && n > ask.last {
    got.actions.iter().drop(n - ask.last).collect()
  } else {
    got.actions.iter().collect()
  }
  @core.Answer::report({
    "path": js(ask.path),
    "workspace": js(ask.workspace),
    "records": js(got.records),
    "malformed_records": js(got.malformed),
    "meta": js(got.meta),
    "actions": js(actions),
    "truncated": js(actions.length() < n),
  })
}

///|
/// `eval`: its verbs.
async fn eval(ask : @evals.Ask) -> @core.Answer {
  match ask.verb {
    "blind" => eval_blind(ask)
    "blind-check" => eval_blind_check(ask)
    "scorecard" => eval_scorecard(ask)
    _ => eval_opens(ask)
  }
}

///|
/// `eval opens`: each run's transcript under `--transcripts`, the
/// workspace's own only, and which inventory files it opened and what it
/// leaked.
async fn eval_opens(ask : @evals.Ask) -> @core.Answer {
  if !is_dir(ask.transcripts) {
    return @core.Answer::refuse(
      NotFound,
      "no directory `\{ask.transcripts}`",
      "pass `--transcripts` the directory holding the runs' transcripts",
    )
  }
  let inventory = match read_json(ask.inventory) {
    Ok(json) =>
      match @evals.inventory(json) {
        Ok(files) => files
        Err(why) =>
          return @core.Answer::refuse(
            BadInput,
            "`\{ask.inventory}`: \{why}",
            "write the inventory as `eval --help` shows",
          )
      }
    Err(answer) => return answer
  }
  let runs = []
  let mut other_workspace = 0
  for path in jsonl_under(ask.transcripts, 4) {
    if !owned(path, ask.workspace) {
      other_workspace += 1
      continue
    }
    runs.push((path, @transcripts.extract(read_lines(path))))
  }
  let cwds = runs
    .map(r => r.1.meta.cwd)
    .filter(c => c != "" && c != ask.workspace)
  let rows = []
  let any_opened : Map[String, Bool] = Map([])
  for r in runs {
    let (path, got) = r
    let opened = @evals.opened(got.actions, inventory)
    for f in opened {
      any_opened[f] = true
    }
    let others = cwds.filter(c => c != got.meta.cwd)
    rows.push(
      Json::object({
        "run": js(@recall.stem(path)),
        "path": js(path),
        "cwd": js(got.meta.cwd),
        "tool_calls": js(
          got.actions.iter().filter(a => a.kind == "tool_call").count(),
        ),
        "opened": js(opened),
        "never_opened": js(inventory.filter(f => !opened.contains(f))),
        "leaks": js(@evals.leaks(got.actions, others)),
      }),
    )
  }
  @core.Answer::report({
    "transcripts": js(ask.transcripts),
    "workspace": js(ask.workspace),
    "inventory": js(inventory),
    "runs": Json::array(rows),
    "never_opened_by_any": js(inventory.filter(f => !any_opened.contains(f))),
    "skipped": { "other_workspace": js(other_workspace) },
  })
}

///|
/// The JSON at `path` (`-` for stdin), or the refusal naming why it is not.
async fn read_json(path : String) -> Result[Json, @core.Answer] {
  let text = @fs.read_text(if path == "-" { "/dev/stdin" } else { path }) catch {
    _ =>
      return Err(
        @core.Answer::refuse(
          NotFound,
          "no file `\{path}`",
          "pass the path of the file the command's `--help` describes",
        ),
      )
  }
  let json = @json.parse(text) catch {
    e =>
      return Err(
        @core.Answer::refuse(
          BadInput,
          "`\{path}` is not JSON: \{e}",
          "write it as the command's `--help` shows",
        ),
      )
  }
  Ok(json)
}
