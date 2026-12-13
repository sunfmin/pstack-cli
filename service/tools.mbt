///|
/// A program the command needs is not on `PATH`.
priv suberror Missing {
  Missing(String)
}

///|
/// What a program printed and how it exited.
priv struct Exited {
  code : Int32
  out : Bytes
  err : Bytes
}

///|
/// Its stdout as text (empty when it is not UTF-8).
fn Exited::stdout(self : Exited) -> String {
  @utf8.decode(self.out) catch {
    _ => ""
  }
}

///|
/// Its stderr as text (empty when it is not UTF-8).
fn Exited::stderr(self : Exited) -> String {
  @utf8.decode(self.err) catch {
    _ => ""
  }
}

///|
/// The one place that runs another program of the tool's own: `program`
/// with `args`, from `PATH` unless it is a path, in `cwd` (the caller's when
/// empty), with `env` added to the caller's. It never prompts
/// (`GIT_TERMINAL_PROMPT` is 0) and raises `Missing` when the program is not
/// there. Its output stays bytes for a program that writes an image or a
/// video's frames.
async fn program(
  program : String,
  args : Array[String],
  env~ : Map[String, String] = {},
  cwd~ : String = "",
) -> Exited raise Missing {
  let extra_env : Map[String, String] = {
    "GIT_TERMINAL_PROMPT": "0",
    "GIT_OPTIONAL_LOCKS": "0",
  }
  for k, v in env {
    extra_env[k] = v
  }
  let ran = @process.run(
    program,
    args,
    extra_env~,
    cwd?=if cwd == "" { None } else { Some(cwd) },
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  ) catch {
    _ => raise Missing(program)
  }
  { code: ran.exit_code, out: ran.stdout_binary(), err: ran.stderr_binary(), }
}

///|
/// `program`'s exit code and stdout as bytes.
async fn tool_bytes(
  name : String,
  args : Array[String],
  env~ : Map[String, String] = {},
) -> (Int32, Bytes) raise Missing {
  let ran = program(name, args, env~)
  (ran.code, ran.out)
}

///|
/// `program`'s exit code and stdout as text (empty when it is not UTF-8).
async fn tool(
  name : String,
  args : Array[String],
  env~ : Map[String, String] = {},
) -> (Int32, String) raise Missing {
  let ran = program(name, args, env~)
  (ran.code, ran.stdout())
}

///|
/// `git -C <repo> <args>`: its exit code and stdout. Every command this tool
/// runs reads local refs and objects only: no fetch, no push; the one write
/// is `worktree alloc`'s `worktree add`, run only with `--write`.
async fn git(
  repo : String,
  args : Array[String],
  env~ : Map[String, String] = {},
) -> (Int32, String) raise Missing {
  tool("git", ["-C", repo] + args, env~)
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
