///|
/// `worktree alloc`: `count` outputs named `name`, worktrees in a
/// repository and directories elsewhere; it makes them only with `--write`,
/// never over what is there.
async fn worktree_alloc(
  repo : String,
  name : String,
  count : Int32,
  write : Bool,
) -> @core.Answer {
  let unchecked = []
  let root = match
    (Some(git_out(repo, ["rev-parse", "--show-toplevel"])) catch {
      Missing(_) => {
        unchecked.push("no `git` on PATH: directories, not worktrees")
        None
      }
    }) {
    Some(top) if top != "" => Some(top)
    _ => None
  }
  let tmp = @env.get_env_var("TMPDIR")
    .unwrap_or("/tmp")
    .trim_end(chars="/")
    .to_owned()
  let tmp = if tmp == "" { "/tmp" } else { tmp }
  let slots = @worktrees.slots(name, count, root, tmp)
  let q = @decisions.shell_quote
  for s in slots {
    if (@fs.exists(s.path) catch { _ => false }) {
      return @core.Answer::refuse(
        Conflict,
        "`\{s.path}` is already there",
        "pass another `--name`: an allocation never writes over what is there",
      )
    }
    if (root, s.branch) is (Some(r), Some(b)) &&
      git_out(r, ["rev-parse", "--verify", "--quiet", "refs/heads/\{b}"]) != "" {
      return @core.Answer::refuse(
        Conflict,
        "the branch `\{b}` is already there",
        "pass another `--name`: an allocation never moves a branch",
      )
    }
  }
  let commands = []
  let undo = []
  for s in slots {
    match (root, s.branch) {
      (Some(r), Some(b)) => {
        commands.push(
          "git -C \{q(r)} worktree add -b \{q(b)} \{q(s.path)} HEAD",
        )
        undo.push(
          "git -C \{q(r)} worktree remove \{q(s.path)} && git -C \{q(r)} branch -D \{q(b)}",
        )
      }
      _ => {
        commands.push("mkdir -p \{q(s.path)}")
        undo.push("rm -r -- \{q(s.path)}")
      }
    }
  }
  if write {
    for s in slots {
      match (root, s.branch) {
        (Some(r), Some(b)) => {
          let (code, _) = git(r, [
            "worktree",
            "add",
            "-q",
            "-b",
            b,
            s.path,
            "HEAD",
          ])
          if code != 0 {
            return @core.Answer::refuse(
              WriteFailed,
              "`git worktree add` refused `\{s.path}` (exit \{code})",
              "run `git -C \{q(r)} worktree add -b \{q(b)} \{q(s.path)} HEAD` to see why; any slot made before it is undone by its line in a preview's `undo`",
            )
          }
        }
        _ =>
          @fs.mkdir(s.path, recursive=true) catch {
            e => return write_failed(s.path, e)
          }
      }
    }
  }
  @core.Answer::report({
    "repo": @core.optional_json(root),
    "kind": js(if root is Some(_) { "worktree" } else { "directory" }),
    "slots": js(slots),
    "written": js(write),
    "commands": js(commands),
    "undo": js(undo),
    "unchecked": js(unchecked),
  })
}

///|
/// `disk snapshot`: the volume holding `path`, from `df -Pk`; saved with
/// `--write`, and compared with an earlier one.
async fn disk_snapshot(
  path : String,
  save : String,
  against : String,
  write : Bool,
) -> @core.Answer {
  let (code, out) = tool("df", ["-Pk", path])
  guard code == 0 && @worktrees.volume(out) is Some(v) else {
    return @core.Answer::refuse(
      NotFound,
      "`df` read no volume at `\{path}`",
      "pass `--path` a directory that is there",
    )
  }
  let n = fn(x : Int64) { Json::number(x.to_double()) }
  let snapshot : Json = {
    "path": js(path),
    "filesystem": js(v.filesystem),
    "mount": js(v.mount),
    "total_bytes": n(v.total_bytes),
    "used_bytes": n(v.used_bytes),
    "free_bytes": n(v.free_bytes),
    "at": js(@clock.iso(@env.now().reinterpret_as_int64())),
  }
  let compared = if against == "" {
    Json::null()
  } else {
    let before = match read_json(against) {
      Ok(j) => j
      Err(a) => return a
    }
    guard before is Object(b) &&
      b.get("used_bytes") is Some(Number(used, ..)) &&
      b.get("free_bytes") is Some(Number(free, ..)) else {
      return @core.Answer::refuse(
        BadInput,
        "`\{against}` is no snapshot `disk snapshot` saved",
        "pass `--against` a file `disk snapshot --save` wrote",
      )
    }
    {
      "snapshot": before,
      "reclaimed_bytes": Json::number(used - v.used_bytes.to_double()),
      "free_gained_bytes": Json::number(v.free_bytes.to_double() - free),
    }
  }
  if save != "" {
    if (@fs.exists(save) catch { _ => false }) {
      return @core.Answer::refuse(
        Conflict,
        "`\{save}` is already there",
        "pass `--save` a new path: a snapshot never writes over another",
      )
    }
    if write {
      write_whole(save, snapshot.stringify(indent=2) + "\n") catch {
        e => return write_failed(save, e)
      }
    }
  }
  @core.Answer::report({
    "volume": snapshot,
    "saved": if save == "" {
      Json::null()
    } else {
      js(save)
    },
    "written": js(write && save != ""),
    "against": compared,
    "undo": if save == "" {
      Json::null()
    } else {
      Json::array([js("rm -- \{@decisions.shell_quote(save)}")])
    },
  })
}
