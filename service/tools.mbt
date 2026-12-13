///|
/// A program the command needs is not on `PATH`.
priv suberror Missing {
  Missing(String)
}

///|
/// The one place that runs another program: `program` with `args`, from
/// `PATH`, its exit code and stdout. It never prompts (`GIT_TERMINAL_PROMPT`
/// is 0) and raises `Missing` when the program is not there.
async fn tool(
  program : String,
  args : Array[String],
) -> (Int32, String) raise Missing {
  let ran = @process.run(
    program,
    args,
    extra_env={ "GIT_TERMINAL_PROMPT": "0", "GIT_OPTIONAL_LOCKS": "0" },
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  ) catch {
    _ => raise Missing(program)
  }
  (ran.exit_code, ran.stdout_text() catch { _ => "" })
}

///|
/// `git -C <repo> <args>`: its exit code and stdout. Every command this tool
/// runs reads local refs and objects only: no fetch, no push; the one write
/// is `worktree alloc`'s `worktree add`, run only with `--write`.
async fn git(
  repo : String,
  args : Array[String],
) -> (Int32, String) raise Missing {
  tool("git", ["-C", repo] + args)
}

///|
/// `git`'s stdout, trimmed, when it exits 0; empty otherwise.
async fn git_out(repo : String, args : Array[String]) -> String raise Missing {
  let (code, out) = git(repo, args)
  if code == 0 {
    out.trim(chars=" \n").to_owned()
  } else {
    ""
  }
}

///|
/// The refusal of a command whose program is missing.
fn missing(program : String) -> @core.Answer {
  @core.Answer::refuse(
    MissingTool,
    "`\{program}` is not on PATH",
    "install `\{program}` or put it on PATH, then run the command again: nothing was read or changed",
  )
}

///|
/// `tool`, its stdout as bytes: for a program that writes an image or a
/// video's frames.
async fn tool_bytes(
  program : String,
  args : Array[String],
) -> (Int32, Bytes) raise Missing {
  let ran = @process.run(
    program,
    args,
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  ) catch {
    _ => raise Missing(program)
  }
  (ran.exit_code, ran.stdout_binary())
}
