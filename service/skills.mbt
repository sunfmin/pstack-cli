///|
/// `skills find` and `skill check|lint|locate|fork`: read skill folders
/// under the workspace and the home; only `fork --write` writes.
async fn skill(ask : @core.SkillAsk) -> @core.Answer {
  match ask.verb {
    "find" => skills_find(ask)
    "check" | "lint" => skill_lint(ask)
    "locate" => skill_locate(ask)
    _ => skill_fork(ask)
  }
}

///|
/// The last part of `path`.
fn base_name(path : String) -> String {
  match path.rev_find("/") {
    Some(i) => path[i + 1:].to_owned()
    None => path
  }
}

///|
/// Every skill directory under `folder`: a directory holding `SKILL.md`,
/// found down through category directories at most `depth` deep.
async fn skill_dirs(folder : String, depth : Int32) -> Array[String] {
  let out = []
  let names = @fs.readdir(folder, include_hidden=false, sort=true) catch {
    _ => return out
  }
  for name in names {
    let path = "\{folder}/\{name}"
    if !is_dir(path) {
      continue
    }
    if @fs.exists("\{path}/SKILL.md") {
      out.push(path)
    } else if depth > 0 {
      out.append(skill_dirs(path, depth - 1))
    }
  }
  out
}

///|
/// The skill folders a search reads: each project folder under the
/// workspace, then each user folder under the home, with its scope.
fn folders(ask : @core.SkillAsk) -> Array[(String, String)] {
  @harness.project_folders().map(f => ("\{ask.workspace}/\{f}", "project")) +
  @harness.user_folders().map(f => ("\{ask.home}/\{f}", "user"))
}

///|
/// `skills find`: each skill directory whose name matches the glob, in
/// every project and user skill folder, with its last commit's date.
async fn skills_find(ask : @core.SkillAsk) -> @core.Answer {
  let rows : Array[Json] = []
  let searched : Array[Json] = []
  let mut has_git = true
  for f in folders(ask) {
    searched.push({
      "path": js(f.0),
      "scope": js(f.1),
      "present": js(is_dir(f.0)),
    })
    for dir in skill_dirs(f.0, 2) {
      if !@skillcheck.glob(ask.name, base_name(dir)) {
        continue
      }
      let date = if has_git {
        git_out(dir, ["log", "-1", "--format=%cI", "--", "."]) catch {
          _ => {
            has_git = false
            ""
          }
        }
      } else {
        ""
      }
      rows.push({
        "name": js(base_name(dir)),
        "path": js(dir),
        "scope": js(f.1),
        "last_commit": if date == "" {
          Json::null()
        } else {
          js(date)
        },
      })
    }
  }
  @core.Answer::report({
    "name": js(ask.name),
    "workspace": js(ask.workspace),
    "home": js(ask.home),
    "skills": Json::array(rows),
    "folders": Json::array(searched),
    "unchecked": js(
      if has_git {
        []
      } else {
        ["no `git` on PATH: `last_commit` is null"]
      },
    ),
  })
}

///|
/// Every file under `dir`, at most `depth` directories down, hidden ones
/// left out: its path relative to `dir`, and its size.
async fn files_under(dir : String, depth : Int32) -> Array[(String, Int64)] {
  let out = []
  let names = @fs.readdir(dir, include_hidden=false, sort=true) catch {
    _ => return out
  }
  for name in names {
    let path = "\{dir}/\{name}"
    let kind = @fs.kind(path) catch { _ => continue }
    if kind == Regular {
      out.push((name, @fs.file_size(path) catch { _ => 0L }))
    } else if kind == Directory && depth > 0 {
      for f in files_under(path, depth - 1) {
        out.push(("\{name}/\{f.0}", f.1))
      }
    }
  }
  out
}

///|
/// The refusal of a skill directory with no SKILL.md.
fn no_skill(dir : String) -> @core.Answer {
  @core.Answer::refuse(
    NotFound,
    "no skill at `\{dir}`: it holds no SKILL.md",
    "pass the skill's directory, the one that holds SKILL.md",
  )
}

///|
/// `skill check` and `skill lint`: the frontmatter and links of SKILL.md;
/// `lint` also the placeholders in every document, and by `--kind` the
/// helpers of a verify skill or the record of a formal one.
async fn skill_lint(ask : @core.SkillAsk) -> @core.Answer {
  let text = @fs.read_text("\{ask.dir}/SKILL.md") catch {
    _ => return no_skill(ask.dir)
  }
  let resolved : Map[String, Bool] = Map([])
  for link in @skillcheck.links(text) {
    resolved[link] = @fs.exists("\{ask.dir}/\{link}")
  }
  let findings = @skillcheck.check(base_name(ask.dir), text, l => {
    resolved.get(l).unwrap_or(false)
  })
  let unchecked = []
  if ask.verb == "lint" {
    let files = files_under(ask.dir, 4)
    for f in files {
      guard f.0.has_suffix(".md") else { continue }
      let doc = @fs.read_text("\{ask.dir}/\{f.0}") catch { _ => continue }
      for p in @skillcheck.placeholders(doc, in_code=false) {
        findings.push({
          file: f.0,
          finding: "the placeholder `\{p}` is left",
          fix: "replace it with this repo's real value",
        })
      }
    }
    if ask.kind == "verify" {
      let found = []
      for f in files {
        let path = "\{ask.dir}/\{f.0}"
        if f.0.has_suffix(".md") {
          continue
        }
        if @skillcheck.is_helper(f.0, first_line(path)) {
          found.push((f.0, @fs.can_execute(path) catch { _ => false }))
        }
      }
      findings.append(@skillcheck.helpers(text, found))
    } else if ask.kind == "formal" {
      let resolves = match @skillcheck.sync_commit(text) {
        None => None
        Some(sha) =>
          Some(git(ask.repo, ["cat-file", "-e", "\{sha}^{commit}"]).0 == 0) catch {
            _ => {
              unchecked.push(
                "no `git` on PATH: whether the sync commit resolves was not checked",
              )
              None
            }
          }
      }
      findings.append(@skillcheck.formal(text, resolves))
    }
  }
  let f = @skillcheck.front(text)
  let scalar = fn(key : String) {
    match f.get(key) {
      Some(Some(v)) => js(v)
      _ => Json::null()
    }
  }
  @core.Answer::report({
    "skill": js(ask.dir),
    "kind": js(ask.kind),
    "name": scalar("name"),
    "description": scalar("description"),
    "findings": js(findings),
    "ok": js(findings.length() == 0),
    "unchecked": js(unchecked),
  })
}

///|
/// `skill locate`: the project skill folders and the one to write in, or
/// with `--kind` the verify or formal verification skills among them.
async fn skill_locate(ask : @core.SkillAsk) -> @core.Answer {
  let project = @harness.project_folders()
  if ask.kind == "verify" || ask.kind == "formal" {
    let rows : Array[Json] = []
    for f in project {
      for dir in skill_dirs("\{ask.workspace}/\{f}", 0) {
        if ask.kind == "verify" {
          if !base_name(dir).has_prefix("verify-") {
            continue
          }
          rows.push({
            "path": js(dir),
            "feature_map": js(@fs.exists("\{dir}/features/README.md")),
          })
        } else {
          let text = StringBuilder()
          for file in files_under(dir, 2) {
            if file.1 < 1048576L {
              text.write_string(
                @fs.read_text("\{dir}/\{file.0}") catch {
                  _ => ""
                },
              )
              text.write_string("\n")
            }
          }
          let text = text.to_string()
          let found = @skillcheck.verifiers_in(text)
          if found.length() == 0 {
            continue
          }
          rows.push({
            "path": js(dir),
            "verifiers": js(found),
            "coverage": js(@skillcheck.has_coverage(text)),
            "sync_commit": match @skillcheck.sync_commit(text) {
              Some(sha) => js(sha)
              None => Json::null()
            },
          })
        }
      }
    }
    return @core.Answer::report({
      "workspace": js(ask.workspace),
      "kind": js(ask.kind),
      "skills": Json::array(rows),
    })
  }
  let h = @harness.Harness::parse(ask.harness).unwrap_or(ClaudeCode)
  let rows : Array[Json] = []
  let populated = []
  for f in project {
    let path = "\{ask.workspace}/\{f}"
    let n = skill_dirs(path, 0).length()
    if n > 0 {
      populated.push(f)
    }
    rows.push({ "path": js(path), "exists": js(is_dir(path)), "skills": js(n) })
  }
  let own = h.project_skills()
  let choice = if populated.contains(own) {
    own
  } else {
    populated.get(0).unwrap_or(own)
  }
  @core.Answer::report({
    "workspace": js(ask.workspace),
    "harness": js(h.name()),
    "folders": Json::array(rows),
    "choice": js("\{ask.workspace}/\{choice}"),
  })
}

///|
/// Where the skill `name` is installed: the first project or user folder
/// that holds it, else a plugin cache.
async fn installed(ask : @core.SkillAsk) -> String? {
  for f in folders(ask) {
    for dir in skill_dirs(f.0, 2) {
      if base_name(dir) == ask.name {
        return Some(dir)
      }
    }
  }
  for c in @harness.plugin_caches() {
    for dir in skill_dirs("\{ask.home}/\{c}", 6) {
      if base_name(dir) == ask.name {
        return Some(dir)
      }
    }
  }
  None
}

///|
/// Copies the directory `from` to `to`, which must not exist, keeping each
/// file's executable bit.
async fn copy_dir(from : String, to : String) -> Unit {
  @fs.mkdir(to, recursive=true)
  for f in files_under(from, 16) {
    let source = "\{from}/\{f.0}"
    let target = "\{to}/\{f.0}"
    match target.rev_find("/") {
      Some(i) => @fs.mkdir(target[:i], recursive=true, allow_existing=true)
      None => ()
    }
    @fs.write_binary(target, @fs.read_binary(source))
    if @fs.can_execute(source) {
      @fs.chmod(target, 0o755)
    }
  }
}

///|
/// `skill fork`: where the skill is installed, whether it may be edited in
/// place (never under `plugins/cache/`), and its project and user
/// destinations; with `--write`, the copy to `--to`.
async fn skill_fork(ask : @core.SkillAsk) -> @core.Answer {
  guard installed(ask) is Some(source) else {
    return @core.Answer::refuse(
      NotFound,
      "no installed skill `\{ask.name}` in a project, user or plugin skill folder",
      "check the name with `pstack-cli skills find --name '\{ask.name}'`",
    )
  }
  let h = @harness.Harness::parse(ask.harness).unwrap_or(ClaudeCode)
  let project = "\{ask.workspace}/\{h.project_skills()}/\{ask.name}"
  let user = "\{ask.home}/\{h.user_skills()}/\{ask.name}"
  let cached = @harness.in_plugin_cache(source)
  let to = match ask.to {
    "project" => project
    "user" => user
    _ => ""
  }
  let copy = to != "" && to != source
  if copy && @fs.exists(to) {
    return @core.Answer::refuse(
      Conflict,
      "`\{to}` already exists: a fork never overwrites",
      "edit that copy, or remove it yourself first",
    )
  }
  if copy && ask.write {
    copy_dir(source, to) catch {
      e => return write_failed(to, e)
    }
  }
  @core.Answer::report({
    "skill": js(ask.name),
    "source": js(source),
    "in_plugin_cache": js(cached),
    "edit_in_place": js(!cached),
    "destinations": { "project": js(project), "user": js(user) },
    "to": if to == "" {
      Json::null()
    } else {
      js(to)
    },
    "changed": js(copy),
    "written": js(copy && ask.write),
    "undo": if copy {
      js(["rm -r -- \{@decisions.shell_quote(to)}"])
    } else {
      Json::null()
    },
  })
}
