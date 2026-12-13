///|
/// The files `ts scan` reads when no `--paths` is given.
let ts_default : String = "**/*.{ts,tsx,mts,cts}"

///|
/// `ts scan`: every TypeScript file under `root` a glob names, read, and
/// its tells; with `exhaustive`, its switches without a `never` default.
async fn ts_scan(
  root : String,
  globs : FixedArray[String],
  exhaustive : Bool,
) -> @core.Answer {
  if not_a_dir(root, "root") is Some(refused) {
    return refused
  }
  let globs = if globs.length() == 0 {
    [ts_default]
  } else {
    globs.iter().collect()
  }
  let tells = []
  let switches = []
  let counts : Map[String, Int32] = Map([])
  let mut files = 0
  for p in walk(root) {
    if p.has_suffix(".d.ts") || !globs.iter().any(g => @paths.matches(g, p)) {
      continue
    }
    let text = @fs.read_text("\{root}/\{p}") catch { _ => continue }
    files += 1
    for t in @codescan.tells(p, text) {
      counts[t.kind] = counts.get(t.kind).unwrap_or(0) + 1
      tells.push(with_fields(js(t), [("path", js(p))]))
    }
    if exhaustive {
      for s in @codescan.unexhaustive(text) {
        switches.push(with_fields(js(s), [("path", js(p))]))
      }
    }
  }
  let answer : Map[String, Json] = {
    "root": js(root),
    "files": js(files),
    "counts": js(counts),
    "tells": Json::array(tells),
  }
  if exhaustive {
    answer["switches"] = Json::array(switches)
  }
  @core.Answer::report(Json::object(answer))
}

///|
/// `rules check`: the rule table of `file`, each row's enforcer found under
/// `root` (a path by the file system, a name by `git grep`); with
/// `exceptions`, every inline exception in the tracked files and what it
/// lacks.
async fn rules_check(
  file : String,
  root : String,
  exceptions : Bool,
) -> @core.Answer {
  if not_a_dir(root, "root") is Some(refused) {
    return refused
  }
  if exceptions {
    if unless_repo(root) is Some(refused) {
      return refused
    }
    let today = @clock.iso(@env.now().reinterpret_as_int64())[:10].to_owned()
    let (_, out) = git(root, [
      "-c", "core.quotePath=false", "grep", "-z", "-n", "-I", "-E", "-e", @codescan.exception_pattern,
    ])
    let found = []
    for r in @changes.refs(out) {
      found.push(@codescan.exception(r.path, r.line, r.text, today))
    }
    return @core.Answer::report({
      "root": js(root),
      "today": js(today),
      "exceptions": js(found),
      "faulty": js(
        found.filter(e => e.lacks.length() > 0 || e.expired).length(),
      ),
    })
  }
  let text = match read_or_refuse(file) {
    Ok(text) => text
    Err(refused) => return refused
  }
  let unchecked = []
  let rows = []
  let table = @codescan.rule_table(text)
  let own = if file.has_prefix(root + "/") {
    file[root.length() + 1:].to_owned()
  } else {
    file
  }
  let mut no_git = false
  for r in table.unwrap_or([]) {
    let missing = []
    let mut unsure = false
    for name in r.names {
      if @codescan.is_path(name) {
        if !(@fs.exists("\{root}/\{name}") catch { _ => false }) {
          missing.push(name)
        }
        continue
      }
      let found = Some(
        git(root, [
          "grep",
          "-q",
          "-F",
          "-e",
          name,
          "--",
          ".",
          ":(exclude)\{own}",
        ]),
      ) catch {
        Missing(_) => {
          no_git = true
          None
        }
      }
      match found {
        Some((0, _)) => ()
        Some(_) => missing.push(name)
        None => unsure = true
      }
    }
    let status = if @codescan.unenforced(r.enforcer) {
      "unenforced"
    } else if missing.length() > 0 {
      "missing"
    } else if r.names.length() == 0 || unsure {
      "unchecked"
    } else {
      "enforced"
    }
    rows.push(
      Json::object({
        "line": js(r.line),
        "rule": js(r.rule),
        "enforcer": js(r.enforcer),
        "status": js(status),
        "missing": js(missing),
      }),
    )
  }
  if table is None {
    unchecked.push(
      "no rule table: no table's header names a rule column and an enforcer column",
    )
  }
  if no_git {
    unchecked.push(
      "`git` is not on PATH: enforcers named by a rule or test name, not a path, are unchecked",
    )
  }
  @core.Answer::report({
    "file": js(file),
    "table": js(table is Some(_)),
    "rows": Json::array(rows),
    "unchecked": js(unchecked),
  })
}

///|
/// `deps pin`: each version of `name` the lockfiles at `root` pin, and each
/// patch that touches it: a file in `patches/` or `.yarn/patches/`, or a
/// manifest's declaration.
async fn deps_pin(root : String, name : String) -> @core.Answer {
  if not_a_dir(root, "root") is Some(refused) {
    return refused
  }
  let locks = []
  for lf in @codescan.lockfiles {
    let text = @fs.read_text("\{root}/\{lf}") catch { _ => continue }
    locks.push(
      Json::object({
        "file": js(lf),
        "versions": js(@codescan.pinned(lf, text, name)),
      }),
    )
  }
  let patches = []
  for dir in ["patches", ".yarn/patches"] {
    let names = @fs.readdir("\{root}/\{dir}", include_hidden=true, sort=true) catch {
      _ => continue
    }
    for f in names {
      if @codescan.patches_package(f, name) {
        patches.push(
          Json::object({ "file": js("\{dir}/\{f}"), "says": js("") }),
        )
      }
    }
  }
  for manifest in ["package.json", "pnpm-lock.yaml", "Cargo.toml"] {
    let text = @fs.read_text("\{root}/\{manifest}") catch { _ => continue }
    for line in @codescan.declared_patches(manifest, text, name) {
      patches.push(Json::object({ "file": js(manifest), "says": js(line) }))
    }
  }
  let unchecked = if locks.length() == 0 {
    ["no lockfile at the root: \{@codescan.lockfiles.join(", ")}"]
  } else {
    []
  }
  @core.Answer::report({
    "package": js(name),
    "root": js(root),
    "lockfiles": Json::array(locks),
    "patches": Json::array(patches),
    "unchecked": js(unchecked),
  })
}
