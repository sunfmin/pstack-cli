///|
/// A program the command needs is not on `PATH`.
priv suberror Missing {
  Missing(String)
}

///|
/// What a program printed and how it exited.
priv struct Ran {
  code : Int32
  out : String
  err : String
}

///|
/// The one place that runs another program: `program` with `args`, from
/// `PATH` unless it is a path, in `cwd` (the caller's when empty), with
/// `env` added to the caller's. It never prompts (`GIT_TERMINAL_PROMPT` is
/// 0) and raises `Missing` when the program is not there.
async fn program(
  program : String,
  args : Array[String],
  env~ : Map[String, String] = {},
  cwd~ : String = "",
) -> Ran raise Missing {
  let extra_env = { "GIT_TERMINAL_PROMPT": "0", "GIT_OPTIONAL_LOCKS": "0" }
  for k, v in env {
    extra_env[k] = v
  }
  let ran = try {
    if cwd == "" {
      @process.run(
        program,
        args,
        extra_env~,
        stdin=Empty,
        stdout=Collect,
        stderr=Collect,
        accepted_exit_code=_ => true,
      )
    } else {
      @process.run(
        program,
        args,
        extra_env~,
        stdin=Empty,
        stdout=Collect,
        stderr=Collect,
        cwd~,
        accepted_exit_code=_ => true,
      )
    }
  } catch {
    _ => raise Missing(program)
  }
  {
    code: ran.exit_code,
    out: ran.stdout_text() catch {
      _ => ""
    },
    err: ran.stderr_text() catch {
      _ => ""
    },
  }
}

///|
/// `program` with `args`: its exit code and stdout.
async fn tool(
  name : String,
  args : Array[String],
) -> (Int32, String) raise Missing {
  let ran = program(name, args)
  (ran.code, ran.out)
}

///|
/// `git -C <repo> <args>`: its exit code and stdout. Every command this tool
/// runs reads local refs and objects only: no fetch, no push, no write.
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
