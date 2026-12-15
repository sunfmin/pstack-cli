///|
/// What one run of the caller's command did: its exit code, whether it ran
/// past its timeout (and was stopped), how long it took, and its stdout
/// then stderr.
priv struct Ran {
  code : Int32
  timed_out : Bool
  seconds : Double
  output : String
}

///|
/// `ran` as an answer writes it, its output cut to `@runs.max_output`.
fn Ran::to_json(self : Ran) -> Json {
  {
    "exit_code": if self.timed_out {
      Json::null()
    } else {
      js(self.code)
    },
    "timed_out": js(self.timed_out),
    "seconds": js(self.seconds),
    "output": js(@runs.tail(self.output)),
  }
}

///|
/// Whether a run passed: it exited 0 within its timeout.
fn Ran::passed(self : Ran) -> Bool {
  !self.timed_out && self.code == 0
}

///|
/// Runs the caller's `command` with `sh -c` in `cwd`, `env` added, stdin
/// empty, stopped after `timeout` seconds; raises `Missing` without `sh`.
async fn shell(
  command : String,
  cwd : String,
  timeout : Int32,
  env : Map[String, String],
) -> Ran raise Missing {
  let start = @env.now().reinterpret_as_int64()
  let ran = @async.with_timeout_opt(timeout * 1000, () => {
    @process.run(
      "sh",
      ["-c", command],
      extra_env=env,
      cwd~,
      stdin=Empty,
      stdout=Collect,
      stderr=Collect,
      accepted_exit_code=_ => true,
    )
  }) catch {
    _ => raise Missing("sh")
  }
  let seconds = (@env.now().reinterpret_as_int64() - start).to_double() / 1000.0
  match ran {
    Some(r) =>
      {
        code: r.exit_code,
        timed_out: false,
        seconds,
        output: (r.stdout_text() catch { _ => "" }) +
        (r.stderr_text() catch { _ => "" }),
      }
    None => { code: -1, timed_out: true, seconds, output: "", }
  }
}

///|
/// How the name of the directory `commits check` writes a commit in starts.
pub let commit_prefix : String = "pstack-commit-"

///|
/// `commits check`: each commit of `base..HEAD`, oldest first, written
/// whole into a scratch directory from git's objects (a scratch index, never
/// the repository's), the check run there, the directory removed.
async fn commits_check(
  repo : String,
  base : String,
  check : String,
  timeout : Int32,
) -> @core.Answer {
  if unless_repo(repo) is Some(refused) {
    return refused
  }
  if git_out(repo, ["rev-parse", "--verify", "--quiet", "\{base}^{commit}"]) ==
    "" {
    return @core.Answer::refuse(
      NotFound,
      "no ref `\{base}` in `\{repo}`",
      "pass `--base` a ref the repository holds; this tool never fetches",
    )
  }
  let (_, log) = git(repo, [
    "log",
    "--reverse",
    "--no-color",
    "--format=\{@changes.log_format}",
    "\{base}..HEAD",
  ])
  let rows = []
  let mut first_red : String? = None
  let mut head_passed : Bool? = None
  for c in @changes.commits(log) {
    let sha = c.sha
    let scratch = @fs.tmpdir(prefix=commit_prefix) catch {
      e => return write_failed("a scratch directory", e)
    }
    defer @async.protect_from_cancel(() => remove_scratch(scratch))
    let tree = "\{scratch}/tree"
    let index = { "GIT_INDEX_FILE": "\{scratch}/index" }
    @fs.mkdir(tree) catch {
      e => return write_failed(tree, e)
    }
    let _ = git(repo, ["read-tree", sha], env=index)
    let _ = git(
      repo,
      ["--work-tree=\{tree}", "checkout-index", "-a"],
      env=index,
    )
    let ran = shell(check, tree, timeout, { "PSTACK_COMMIT": sha })
    if !ran.passed() && first_red is None {
      first_red = Some(sha)
    }
    head_passed = Some(ran.passed())
    rows.push(
      with_fields(ran.to_json(), [
        ("sha", js(sha)),
        ("subject", js(c.subject)),
        ("passed", js(ran.passed())),
      ]),
    )
  }
  @core.Answer::report({
    "repo": js(repo),
    "range": js("\{base}..HEAD"),
    "check": js(check),
    "commits": Json::array(rows),
    "first_red": match first_red {
      Some(s) => js(s)
      None => Json::null()
    },
    "head_passed": match head_passed {
      Some(p) => js(p)
      None => Json::null()
    },
  })
}

///|
/// Every regular file under `dir`, at any depth and hidden ones included,
/// with the SHA-1 of its bytes, by its path relative to `dir`.
async fn snapshot(dir : String) -> Array[(String, String)] {
  let out = []
  snapshot_into(dir, "", out)
  out
}

///|
async fn snapshot_into(
  root : String,
  rel : String,
  out : Array[(String, String)],
) -> Unit {
  let dir = if rel == "" { root } else { "\{root}/\{rel}" }
  let names = @fs.readdir(dir, include_hidden=true, sort=true) catch {
    _ => return
  }
  for name in names {
    let path = if rel == "" { name } else { "\{rel}/\{name}" }
    let kind = @fs.kind("\{root}/\{path}", follow_symlink=false) catch {
      _ => continue
    }
    if kind == Regular {
      let bytes = @fs.read_binary("\{root}/\{path}") catch { _ => continue }
      out.push((path, @digest.sha1(bytes.to_array())))
    } else if kind == Directory {
      snapshot_into(root, path, out)
    }
  }
}

///|
/// Copies `src` into `dst` whole but the entries named in `except` (at any
/// depth), an executable file kept executable; each link it does not copy is
/// added to `skipped`.
async fn copy_tree(
  src : String,
  dst : String,
  skipped : Array[String],
  except~ : Array[String] = [],
) -> Unit {
  @fs.mkdir(dst, recursive=true, allow_existing=true)
  for name in @fs.readdir(src, include_hidden=true, sort=true) {
    if except.contains(name) {
      continue
    }
    let from = "\{src}/\{name}"
    let to = "\{dst}/\{name}"
    match @fs.kind(from, follow_symlink=false) {
      Regular => {
        @fs.write_binary(to, @fs.read_binary(from))
        if @fs.can_execute(from) {
          @fs.chmod(to, 0o755)
        }
      }
      Directory => copy_tree(from, to, skipped, except~)
      _ => skipped.push(from)
    }
  }
}

///|
/// How the name of the directory `idempotence check` copies the state into starts.
pub let state_prefix : String = "pstack-idem-"

///|
/// `idempotence check`: copies `state`, runs the command on the copy twice,
/// and compares the copy's files after each run; `state` itself is never
/// written.
async fn idempotence_check(
  command : String,
  state : String,
  timeout : Int32,
) -> @core.Answer {
  if not_a_dir(state, "state") is Some(refused) {
    return refused
  }
  let scratch = @fs.tmpdir(prefix=state_prefix) catch {
    e => return write_failed("a scratch directory", e)
  }
  defer @async.protect_from_cancel(() => remove_scratch(scratch))
  let copy = "\{scratch}/state"
  let skipped = []
  copy_tree(state, copy, skipped) catch {
    e => return write_failed(copy, e)
  }
  let before = snapshot(copy)
  let env = { "PSTACK_STATE": copy }
  let first = shell(command, copy, timeout, env)
  let after_first = snapshot(copy)
  let second = shell(command, copy, timeout, env)
  let after_second = snapshot(copy)
  let second_run = @runs.tree_diff(after_first, after_second)
  @core.Answer::report({
    "state": js(state),
    "command": js(command),
    "runs": Json::array([first.to_json(), second.to_json()]),
    "first_run": js(@runs.tree_diff(before, after_first)),
    "second_run": js(second_run),
    "unchanged": js(second_run.none()),
    "skipped": js(skipped),
  })
}

///|
/// `findings rerun`: each finding's command run again in its worktree, its
/// fresh output beside the one reported.
async fn findings_rerun(file : String, timeout : Int32) -> @core.Answer {
  let text = match read_or_refuse(file) {
    Ok(text) => text
    Err(refused) => return refused
  }
  let parsed = (Ok(@json.parse(text)) catch { e => Err("not JSON: \{e}") }).bind(
    @runs.findings,
  )
  let findings = match parsed {
    Ok(f) => f
    Err(why) =>
      return @core.Answer::refuse(
        BadInput,
        "`\{file}`: \{why}",
        "write each finding as `{\"title\", \"worktree\", \"command\", \"output\"}`, as `findings rerun --help` shows",
      )
  }
  let rows = []
  for f in findings {
    let row : Map[String, Json] = {
      "title": js(f.title),
      "worktree": js(f.worktree),
      "command": js(f.command),
      "reported": js(@runs.tail(f.reported)),
    }
    if !is_dir(f.worktree) {
      row["error"] = js("no worktree `\{f.worktree}`: not run")
      rows.push(Json::object(row))
      continue
    }
    let ran = shell(f.command, f.worktree, timeout, {})
    rows.push(
      with_fields(ran.to_json(), [
        ("title", js(f.title)),
        ("worktree", js(f.worktree)),
        ("command", js(f.command)),
        ("reported", js(@runs.tail(f.reported))),
        ("same", js(@runs.same(ran.output, f.reported))),
      ]),
    )
  }
  @core.Answer::report({ "file": js(file), "findings": Json::array(rows) })
}

///|
/// Removes a scratch directory this tool made, whole; what cannot be
/// removed is left in the system's temporary directory.
async fn remove_scratch(dir : String) -> Unit noraise {
  @fs.remove(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
}
