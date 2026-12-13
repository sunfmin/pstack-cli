///|
/// `benny …`: reads the files it is given and the target repository, asks
/// the benny package what they hold, and writes only with `--write`. It
/// reads no Slack, tracker or pull request: those stay with the automation.
async fn benny(ask : @benny.Ask) -> @core.Answer {
  let target = if ask.target == "" || ask.target == "." {
    @env.current_dir().unwrap_or(".")
  } else {
    ask.target
  }
  let target = @fs.realpath(target) catch { _ => target }
  match (ask.verb, ask.action) {
    ("config", "check") => config_check(ask, target)
    ("config", _) => config_init(ask, target)
    ("coords", _) => {
      let config = read_config(ask.config) catch { Refuse(a) => return a }
      let trigger = read_json(ask.trigger, "trigger") catch {
        Refuse(a) => return a
      }
      let (channel, thread) = @benny.coords(trigger, config) catch {
        Bad(why) => return refuse_run(why)
      }
      @core.Answer::report({
        "source_channel_id": js(channel),
        "source_thread_ts": js(thread),
      })
    }
    ("verdict", _) => {
      let config = read_config(ask.config) catch { Refuse(a) => return a }
      let thread = read_json(ask.thread, "thread export") catch {
        Refuse(a) => return a
      }
      let v = @benny.verdict(thread, config, ask.thread_ts) catch {
        Bad(why) =>
          return bad(
            why, "export the thread with Slack's `conversations.replies` and pass that file",
          )
      }
      @core.Answer::report(js(v))
    }
    ("marker", _) => {
      let config = read_config(ask.config) catch { Refuse(a) => return a }
      let line = @benny.marker(config, ask.kind, ask.tracker) catch {
        Bad(why) =>
          return bad(
            why, "pass `--kind` bug, performance or other, and `--tracker` an http(s) URL only for bug or performance",
          )
      }
      @core.Answer::report({ "kind": js(ask.kind), "marker": js(line) })
    }
    ("pack", _) => pack_sync(ask, target)
    ("settings", _) => settings_enable(ask, target)
    ("prompt", _) => {
      let config = read_config(ask.config) catch { Refuse(a) => return a }
      let path = if ask.config_path == "" {
        ask.config
      } else {
        ask.config_path
      }
      let text = @benny.prompt(ask.kind, config, path) catch {
        Bad(why) =>
          return bad(
            why, "pass `--config-path` the configuration's path inside the target repository, committed there",
          )
      }
      @core.Answer::report({
        "kind": js(ask.kind),
        "prompt": js(text),
        "run_slots": js(@benny.run_slots),
      })
    }
    ("committed", _) => committed(ask, target)
    ("artifacts", "prune") => artifacts_prune(ask, target)
    _ => artifacts_check(ask, target)
  }
}

///|
/// A command refused with its answer ready.
priv suberror Refuse {
  Refuse(@core.Answer)
}

///|
/// The refusal of a value out of its bounds, with its fix.
fn bad(why : String, fix : String) -> @core.Answer {
  @core.Answer::refuse(BadInput, why, fix)
}

///|
/// The refusal of coordinates no run may go on with.
fn refuse_run(why : String) -> @core.Answer {
  bad(
    why, "stop the run without posting or writing to the tracker: the trigger is not a report in the configured source channel",
  )
}

///|
/// The text of the file at `path`, refused `not_found` when it is not
/// there, `what` naming it; `-` is stdin.
async fn read_file(path : String, what : String) -> String raise Refuse {
  @fs.read_text(if path == "-" { "/dev/stdin" } else { path }) catch {
    _ =>
      raise Refuse(
        @core.Answer::refuse(
          NotFound,
          "no \{what} `\{path}`",
          "pass the path of the \{what}",
        ),
      )
  }
}

///|
/// The JSON file at `path`, refused `not_found` or `bad_input`.
async fn read_json(path : String, what : String) -> Json raise Refuse {
  let text = read_file(path, what)
  @json.parse(text) catch {
    _ =>
      raise Refuse(bad("the \{what} `\{path}` is not JSON", "pass a JSON file"))
  }
}

///|
/// The configuration at `path`, as JSON, refused `not_found` or
/// `bad_input`.
async fn read_config(path : String) -> Json raise Refuse {
  let text = read_file(path, "configuration")
  parse_config(path, text)
}

///|
/// The configuration `text` read from `path`, as JSON, refused `bad_input`.
fn parse_config(path : String, text : String) -> Json raise Refuse {
  @benny.parse_yaml(text) catch {
    Bad(why) =>
      raise Refuse(
        bad(
          "the configuration `\{path}` is not YAML Benny reads: \{why}",
          "write it as configuration.example.yaml is written (`pstack-cli benny config init`)",
        ),
      )
  }
}

///|
/// `path` read against `base`: as it is when absolute, under `HOME` when it
/// starts with `~/`.
fn under(base : String, path : String) -> String {
  if path.has_prefix("/") {
    path
  } else if path.has_prefix("~/") {
    @env.get_env_var("HOME").unwrap_or("") + path[1:].to_owned()
  } else {
    base.trim_end(chars="/").to_owned() + "/" + path
  }
}

///|
/// `benny config check`: the configuration's faults, the feature map it
/// names there or not, the token-shaped values in it and the prompts, and
/// the routing map's faults.
async fn config_check(ask : @benny.Ask, target : String) -> @core.Answer {
  let findings : Array[@benny.Finding] = []
  if ask.config != "" {
    let text = read_file(ask.config, "configuration") catch {
      Refuse(a) => return a
    }
    let config = parse_config(ask.config, text) catch { Refuse(a) => return a }
    findings.push_iter(@benny.config_findings(config).iter())
    let map = @benny.text_at(config, "control.feature_map_path")
    if map != "" && !@benny.placeholder(map) && !@fs.exists(under(target, map)) {
      findings.push({
        at: "control.feature_map_path",
        finding: "no feature map at `\{under(target, map)}`",
        fix: "copy feature-map.example.md there and fill it (`pstack-cli benny config init`); the repro run fails closed without it",
      })
    }
    for line in @benny.token_lines(text) {
      findings.push(token_finding(ask.config, line))
    }
  }
  for prompt in ask.prompts {
    let text = read_file(prompt, "prompt file") catch { Refuse(a) => return a }
    for line in @benny.token_lines(text) {
      findings.push(token_finding(prompt, line))
    }
  }
  if ask.routing != "" {
    let text = read_file(ask.routing, "routing map") catch {
      Refuse(a) => return a
    }
    let found = @benny.routing_findings(text) catch {
      Bad(why) =>
        return bad(
          "the routing map `\{ask.routing}` cannot be read: \{why}",
          "write it as routing.example.md is written",
        )
    }
    findings.push_iter(found.iter())
  }
  @core.Answer::report({
    "config": if ask.config == "" {
      Json::null()
    } else {
      js(ask.config)
    },
    "routing": if ask.routing == "" {
      Json::null()
    } else {
      js(ask.routing)
    },
    "prompts": js(ask.prompts),
    "findings": js(findings),
    "ok": js(findings.is_empty()),
  })
}

///|
/// The finding of a token-shaped value at `line` of `file`: the value is
/// never named.
fn token_finding(file : String, line : Int32) -> @benny.Finding {
  {
    at: "\{file} line \{line}",
    finding: "a token-shaped value",
    fix: "move the secret to a secret manager or the environment (`BENNY_SLACK_BOT_TOKEN`), and rotate it if it was ever committed",
  }
}

///|
/// The `undo` of files a write created: one `rm` of them all.
fn undo_created(paths : Array[String]) -> Json {
  if paths.is_empty() {
    Json::null()
  } else {
    Json::array([js("rm -- " + paths.map(@decisions.shell_quote).join(" "))])
  }
}

///|
/// The paths of `files`, each written whole with `write`, else none: what
/// a write makes, or would make. Refuses `write_failed` at the first that
/// fails.
async fn create_all(
  files : Array[(String, String)],
  write : Bool,
) -> Array[String] raise Refuse {
  for f in files {
    if write {
      write_whole(f.0, f.1) catch {
        e => raise Refuse(write_failed(f.0, e))
      }
    }
  }
  files.map(f => f.0)
}

///|
/// `benny config init`: copies the configuration and feature map examples
/// (and the routing map's with `--with-routing`) to the user-owned
/// directory, outside the pack, each only where nothing is.
async fn config_init(ask : @benny.Ask, target : String) -> @core.Answer {
  let dir = under(target, if ask.dir == "" { ".cursor/benny" } else { ask.dir })
  let pack = under(target, @benny.pack_destination)
  if (dir + "/").has_prefix(pack) {
    return bad(
      "`\{dir}` is inside the pack, which a pack refresh may overwrite",
      "pass `--dir` a directory outside `.cursor/automations/benny/`, such as `.cursor/benny`",
    )
  }
  let files = []
  let fresh = []
  for copy in @benny.config_copies(ask.with_routing) {
    let path = "\{dir}/\{copy.1}"
    let there = @fs.exists(path)
    files.push(
      Json::object({
        "path": js(path),
        "from": js(@benny.pack_source + copy.0),
        "state": js(if there { "kept" } else { "new" }),
      }),
    )
    if !there {
      fresh.push((path, @benny.pack_file(copy.0).unwrap_or("")))
    }
  }
  let created = create_all(fresh, ask.write) catch { Refuse(a) => return a }
  @core.Answer::report({
    "dir": js(dir),
    "files": Json::array(files),
    "written": js(ask.write && !created.is_empty()),
    "undo": undo_created(created),
  })
}

///|
/// `benny pack sync`: each pack file against the destination's, the files
/// only the destination has, and with `--write` the new ones copied. A
/// differing file is never overwritten: its review is the agent's.
async fn pack_sync(ask : @benny.Ask, target : String) -> @core.Answer {
  let dest = under(target, @benny.pack_destination)
  let root = dest.trim_end(chars="/").to_owned()
  let pack = @benny.pack()
  let theirs : Map[String, String?] = Map([])
  for f in pack {
    let path = dest + f.0
    theirs[f.0] = if @fs.exists(path) {
      Some(@fs.read_text(path) catch { _ => "\u{FFFD}not text" })
    } else {
      None
    }
  }
  let compared = @benny.compare(pack, p => theirs.get(p).unwrap_or(None))
  let only = []
  if @fs.exists(dest) {
    let names = pack.map(f => f.0)
    @fs.walk(root, async fn(dir, entries) {
      for name in entries {
        let path = "\{dir}/\{name}"
        if (@fs.kind(path) catch { _ => @fs.FileKind::Regular }) is Directory {
          continue
        }
        let rel = path[root.length() + 1:].to_owned()
        if !names.contains(rel) {
          only.push(rel)
        }
      }
    }) catch {
      _ => ()
    }
    only.sort()
  }
  let fresh = []
  for i, c in compared {
    if c.state == "new" {
      fresh.push((dest + c.path, pack[i].1))
    }
  }
  let created = create_all(fresh, ask.write) catch { Refuse(a) => return a }
  @core.Answer::report({
    "destination": js(dest),
    "files": js(compared),
    "destination_only": js(only),
    "complete": js(created.is_empty() || ask.write),
    "written": js(ask.write && !created.is_empty()),
    "undo": undo_created(created),
  })
}

///|
/// `benny settings enable`: `plugins.pstack.enabled` true in the target's
/// `.cursor/settings.json`, the rest kept as written.
async fn settings_enable(ask : @benny.Ask, target : String) -> @core.Answer {
  let path = under(target, ".cursor/settings.json")
  let there = @fs.exists(path)
  let before = if there {
    @fs.read_text(path) catch {
      _ =>
        return bad(
          "`\{path}` is not text",
          "fix the file by hand, then run it again",
        )
    }
  } else {
    ""
  }
  let merge = @benny.enable_pstack(before) catch {
    Bad(why) =>
      return bad(
        "`\{path}` cannot take the entry: \{why}",
        "make it one JSON or JSONC object whose `plugins` and `plugins.pstack` are objects",
      )
  }
  if merge.changed && ask.write {
    write_whole(path, merge.after) catch {
      e => return write_failed(path, e)
    }
  }
  @core.Answer::report({
    "settings": js(path),
    "changed": js(merge.changed),
    "written": js(merge.changed && ask.write),
    "after": js(merge.after),
    "undo": if !merge.changed {
      Json::null()
    } else if there {
      Json::array([
        js(
          "printf '%s' \{@decisions.shell_quote(before)} > \{@decisions.shell_quote(path)}",
        ),
      ])
    } else {
      undo_created([path])
    },
  })
}

///|
/// `benny committed`: whether each file a live automation reads is
/// committed on `--branch` and unchanged since, by `git ls-tree`, `git
/// diff` and `git ls-files`, reading local refs only.
async fn committed(ask : @benny.Ask, target : String) -> @core.Answer {
  if git_out(target, ["rev-parse", "--git-dir"]) == "" {
    return @core.Answer::refuse(
      NotFound,
      "`\{target}` is not a git repository",
      "pass `--target` the repository the automations run in",
    )
  }
  if commit_of(target, ask.branch) == "" {
    return @core.Answer::refuse(
      NotFound,
      "no branch `\{ask.branch}` in `\{target}`",
      "pass `--branch` the branch the automation's checkout uses; this tool never fetches",
    )
  }
  let config = read_config(under(target, ask.config)) catch {
    Refuse(a) => return a
  }
  let top = git_out(target, ["rev-parse", "--show-toplevel"])
  let paths = [".cursor/settings.json", ".cursor/automations/benny"]
  let outside = []
  let referenced = [
    ask.config,
    @benny.text_at(config, "control.feature_map_path"),
  ]
  // the routing map is optional: named only where it is there
  let routing = @benny.text_at(config, "routing.map_path")
  if routing != "" && @fs.exists(under(target, routing)) {
    referenced.push(routing)
  }
  for p in referenced {
    if p == "" {
      continue
    }
    let full = under(target, p)
    let real = @fs.realpath(full) catch { _ => full }
    if real.has_prefix(top + "/") {
      paths.push(real[top.length() + 1:].to_owned())
    } else if full.has_prefix(top + "/") {
      paths.push(full[top.length() + 1:].to_owned())
    } else {
      outside.push(p)
    }
  }
  let rows = []
  let mut ok = outside.is_empty()
  for p in paths {
    let tracked = git_out(top, [
        "ls-tree",
        "-r",
        "--name-only",
        ask.branch,
        "--",
        p,
      ]) !=
      ""
    let (diff, _) = git(top, ["diff", "--quiet", ask.branch, "--", p])
    let untracked = git_out(top, [
      "ls-files", "--others", "--exclude-standard", "--", p,
    ])
    let clean = diff == 0 && untracked == ""
    ok = ok && tracked && clean
    rows.push(
      Json::object({
        "path": js(p),
        "committed": js(tracked),
        "clean": js(clean),
      }),
    )
  }
  @core.Answer::report({
    "branch": js(ask.branch),
    "paths": Json::array(rows),
    "outside": js(outside),
    "ok": js(ok),
  })
}

///|
/// The artifact directory a configuration names, read against `target`,
/// refused where removing in it could reach what is no capture's: the
/// root, the home directory, the repository or a directory holding it.
fn artifact_dir(config : Json, target : String) -> String raise Refuse {
  let dir = @benny.text_at(config, "control.artifact_directory")
  if dir == "" {
    raise Refuse(
      bad(
        "the configuration has no `control.artifact_directory`", "set it to a directory outside the repository, such as /tmp/benny-artifacts",
      ),
    )
  }
  under(target, dir).trim_end(chars="/").to_owned()
}

///|
/// `benny artifacts prune`: the entries of the artifact directory older
/// than the retention window, and with `--write` each removed. A removal
/// cannot be undone: the preview names each entry first.
async fn artifacts_prune(ask : @benny.Ask, target : String) -> @core.Answer {
  let config = read_config(ask.config) catch { Refuse(a) => return a }
  let dir = artifact_dir(config, target) catch { Refuse(a) => return a }
  let real = @fs.realpath(dir) catch { _ => dir }
  let home = @env.get_env_var("HOME")
    .unwrap_or("/")
    .trim_end(chars="/")
    .to_owned()
  let repo = @fs.realpath(target) catch { _ => target }
  if real == "" ||
    real == "/" ||
    real == home ||
    (repo + "/").has_prefix(real + "/") ||
    real.has_prefix(repo + "/") {
    return bad(
      "`\{dir}` is no place to prune: it is the root, the home directory, the repository, or holds or lies inside it",
      "set `control.artifact_directory` to a directory of captures alone, outside the repository",
    )
  }
  let hours = match @benny.lookup(config, "control.artifact_retention_hours") {
    Some(Number(n, ..)) if n >= 1.0 && n <= 1000000.0 => n.to_int64()
    _ =>
      return bad(
        "`control.artifact_retention_hours` is not a whole number of hours from 1 to 1000000",
        "set it to the hours captures are kept, such as 24",
      )
  }
  let entries : Array[@benny.Entry] = []
  if @fs.exists(dir) {
    let names = @fs.readdir(dir, include_hidden=true, sort=true) catch {
      _ => []
    }
    for name in names {
      entries.push({ name, mtime_ms: newest(dir + "/" + name), })
    }
  }
  let now = @env.now().reinterpret_as_int64()
  let expired = @benny.expired(entries, now, hours)
  if ask.write {
    for e in expired {
      let path = dir + "/" + e.name
      @fs.remove(path, recursive=true, allow_missing=true) catch {
        err => return write_failed(path, err)
      }
    }
  }
  @core.Answer::report({
    "artifact_directory": js(dir),
    "retention_hours": js(hours.to_int()),
    "expired": Json::array(
      expired.map(e => {
        Json::object({
          "path": js(dir + "/" + e.name),
          "age_hours": js(((now - e.mtime_ms) / 3600000L).to_int()),
        })
      }),
    ),
    "kept": js(entries.length() - expired.length()),
    "written": js(ask.write && !expired.is_empty()),
    "undo": Json::null(),
  })
}

///|
/// The newest modification under `path`: its own, or for a directory the
/// newest of anything in it.
async fn newest(path : String) -> Int64 {
  let own = (@fs.mtime(path) catch { _ => return 0L }).msec()
  let kind = @fs.kind(path) catch { _ => @fs.FileKind::Regular }
  if !(kind is Directory) {
    return own
  }
  let mut best = own
  @fs.walk(path, async fn(dir, names) {
    for name in names {
      let m = (@fs.mtime("\{dir}/\{name}") catch { _ => continue }).msec()
      if m > best {
        best = m
      }
    }
  }) catch {
    _ => ()
  }
  best
}

///|
/// `benny artifacts check`: the artifact directory outside the repository,
/// and no capture tracked or staged in its index (`git ls-files`).
async fn artifacts_check(ask : @benny.Ask, target : String) -> @core.Answer {
  let config = read_config(ask.config) catch { Refuse(a) => return a }
  let dir = artifact_dir(config, target) catch { Refuse(a) => return a }
  let top = git_out(target, ["rev-parse", "--show-toplevel"])
  if top == "" {
    return @core.Answer::refuse(
      NotFound,
      "`\{target}` is not a git repository",
      "pass `--target` the repository the automations run in",
    )
  }
  let findings : Array[@benny.Finding] = []
  let real = @fs.realpath(dir) catch { _ => dir }
  if (real + "/").has_prefix(top + "/") || (dir + "/").has_prefix(top + "/") {
    findings.push({
      at: "control.artifact_directory",
      finding: "`\{dir}` lies inside the repository",
      fix: "set it to a directory outside the repository, such as /tmp/benny-artifacts",
    })
  }
  for path in git_out(top, ["ls-files", "--cached"]).split("\n") {
    let path = path.to_owned()
    if path != "" && @benny.is_capture(path) {
      findings.push({
        at: path,
        finding: "a capture, recording or log is tracked or staged",
        fix: "take it out of the index with `git rm --cached` and keep captures in the artifact directory",
      })
    }
  }
  @core.Answer::report({
    "artifact_directory": js(dir),
    "repository": js(top),
    "findings": js(findings),
    "ok": js(findings.is_empty()),
  })
}

///|
/// The commit `rev` names in `repo`, by `git rev-parse`; empty when none.
async fn commit_of(repo : String, rev : String) -> String raise Missing {
  git_out(repo, ["rev-parse", "--verify", "--quiet", "\{rev}^{commit}"])
}

///|
/// `fix revisions`: the baseline and patched revisions of a fix, by `git
/// rev-parse` and `git merge-base` on local refs: a merged commit's parent
/// and itself, or a pull request's merge base with its head and the head.
async fn fix_revisions(
  repo : String,
  commit : String,
  base : String,
  head : String,
) -> @core.Answer {
  let repo = if repo == "" || repo == "." {
    @env.current_dir().unwrap_or(".")
  } else {
    repo
  }
  if git_out(repo, ["rev-parse", "--git-dir"]) == "" {
    return @core.Answer::refuse(
      NotFound,
      "`\{repo}` is not a git repository",
      "pass `--repo` the repository's path, or run it inside one",
    )
  }
  let not_found = fn(rev : String) {
    @core.Answer::refuse(
      NotFound,
      "no commit `\{rev}` in `\{repo}`",
      "pass a commit or ref the repository holds; this tool never fetches, so fetch it yourself first",
    )
  }
  if commit != "" {
    let patched = commit_of(repo, commit)
    if patched == "" {
      return not_found(commit)
    }
    let baseline = commit_of(repo, "\{patched}^1")
    if baseline == "" {
      return bad(
        "`\{commit}` has no parent: there is no revision before it",
        "pass the commit that merged the fix",
      )
    }
    return @core.Answer::report({
      "mode": js("merged_commit"),
      "baseline": js(baseline),
      "patched": js(patched),
    })
  }
  let base_sha = commit_of(repo, base)
  if base_sha == "" {
    return not_found(base)
  }
  let head_sha = commit_of(repo, head)
  if head_sha == "" {
    return not_found(head)
  }
  let baseline = git_out(repo, ["merge-base", base_sha, head_sha])
  if baseline == "" {
    return bad(
      "`\{base}` and `\{head}` share no history",
      "pass the pull request's base branch and head",
    )
  }
  @core.Answer::report({
    "mode": js("pull_request"),
    "baseline": js(baseline),
    "patched": js(head_sha),
    "base": js(base_sha),
  })
}
