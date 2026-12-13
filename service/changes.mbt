///|
/// What `git diff` is asked for wherever a change is read: paths as they
/// are, no colour, no external differ, no renames, the `a/` and `b/`
/// prefixes whatever the caller's config says.
let diff_flags : Array[String] = [
  "-c", "core.quotePath=false", "diff", "--no-color", "--no-ext-diff", "--no-renames",
  "--src-prefix=a/", "--dst-prefix=b/",
]

///|
/// The refusal when `repo` is not a repository; none when it is.
async fn not_a_repo(repo : String) -> @core.Answer? raise Missing {
  if git_out(repo, ["rev-parse", "--git-dir"]) != "" {
    return None
  }
  Some(
    @core.Answer::refuse(
      NotFound,
      "`\{repo}` is not a git repository",
      "pass `--repo` a repository's path, or run it inside one",
    ),
  )
}

///|
/// The merge base of `base` and HEAD in `repo`, or the refusal naming the
/// ref the repository lacks.
async fn merge_base(
  repo : String,
  base : String,
) -> Result[String, @core.Answer] raise Missing {
  if not_a_repo(repo) is Some(refused) {
    return Err(refused)
  }
  if git_out(repo, ["rev-parse", "--verify", "--quiet", "\{base}^{commit}"]) ==
    "" {
    return Err(
      @core.Answer::refuse(
        NotFound,
        "no ref `\{base}` in `\{repo}`",
        "pass `--base` a ref the repository holds; this tool never fetches, so fetch a remote branch yourself first",
      ),
    )
  }
  let mb = git_out(repo, ["merge-base", base, "HEAD"])
  if mb == "" {
    return Err(
      @core.Answer::refuse(
        NotFound,
        "`\{base}` and HEAD share no commit in `\{repo}`",
        "pass `--base` the branch this one was made from",
      ),
    )
  }
  Ok(mb)
}

///|
/// The diff from `from` through the working tree, untracked files (but the
/// ignored) included as added: what a scope that "includes the working
/// tree" reads. `binary` adds binary files' contents, for a patch.
async fn working_diff(
  repo : String,
  from : String,
  binary~ : Bool = false,
) -> String raise Missing {
  let extra = if binary { ["--binary"] } else { [] }
  let (_, tracked) = git(repo, diff_flags + extra + [from])
  let out = StringBuilder()
  out.write_string(tracked)
  let listed = git_out(repo, [
    "ls-files", "--others", "--exclude-standard", "-z",
  ])
  for p in listed.split("\u{0}") {
    let p = p.to_owned()
    if p == "" {
      continue
    }
    let (_, d) = git(
      repo,
      diff_flags + extra + ["--no-index", "--", "/dev/null", p],
    )
    out.write_string(d)
  }
  out.to_string()
}

///|
/// `json`, an object, with `fields` added.
fn with_fields(json : Json, fields : Array[(String, Json)]) -> Json {
  guard json is Object(m) else { return json }
  let out = Map::from_array(fields)
  for k, v in m {
    out[k] = v
  }
  Json::object(out)
}

///|
/// `diff stat`: the change from the merge base of `base` and HEAD through
/// the working tree, and each commit since, counted.
async fn diff_stat(repo : String, base : String) -> @core.Answer raise Missing {
  let mb = match merge_base(repo, base) {
    Ok(mb) => mb
    Err(refused) => return refused
  }
  let s = @changes.stat(@changes.parse(working_diff(repo, mb)))
  let (_, log) = git(repo, [
    "-c",
    "core.quotePath=false",
    "log",
    "--reverse",
    "-p",
    "--no-color",
    "--no-ext-diff",
    "--no-renames",
    "--src-prefix=a/",
    "--dst-prefix=b/",
    "--format=%x1e%H%x1f%s",
    "\{mb}..HEAD",
  ])
  let commits = []
  for chunk in log.split("\u{1e}") {
    let chunk = chunk.to_owned()
    guard chunk.find("\n") is Some(nl) else { continue }
    let head = chunk[:nl].to_owned()
    guard head.find("\u{1f}") is Some(sep) else { continue }
    let counts = @changes.counts(@changes.parse(chunk[nl + 1:].to_owned()))
    commits.push(
      with_fields(js(counts), [
        ("sha", js(head[:sep].to_owned())),
        ("subject", js(head[sep + 1:].to_owned())),
      ]),
    )
  }
  @core.Answer::report({
    "base": js(base),
    "merge_base": js(mb),
    "total": js(s.counts),
    "files": Json::array(
      s.files
      .iter()
      .map(fc => {
        with_fields(js(fc.1), [
          ("path", js(fc.0.path)),
          ("status", js(fc.0.status)),
        ])
      })
      .collect(),
    ),
    "commits": Json::array(commits),
    "chain_growth": js(s.chain_growth),
    "new_scripts": js(s.new_scripts),
    "new_skills": js(s.new_skills),
  })
}

///|
/// `scope diff`: each file the change from the merge base touches, with its
/// hunks; with `symbols`, each hunk's enclosing symbol and what the change
/// did to it.
async fn scope_diff(
  repo : String,
  base : String,
  symbols : Bool,
) -> @core.Answer raise Missing {
  let mb = match merge_base(repo, base) {
    Ok(mb) => mb
    Err(refused) => return refused
  }
  let files = @changes.parse(working_diff(repo, mb))
  let touched = []
  let rows = []
  for f in files {
    let hunks = []
    for h in f.hunks {
      let row : Map[String, Json] = {
        "old_start": js(h.old_start),
        "old_lines": js(h.old_lines),
        "new_start": js(h.new_start),
        "new_lines": js(h.new_lines),
      }
      if symbols {
        row["symbol"] = js(h.symbol)
        let adds = h.lines.iter().any(l => l.mark == Added)
        let dels = h.lines.iter().any(l => l.mark == Deleted)
        let change = if adds && !dels {
          "added"
        } else if dels && !adds {
          "deleted"
        } else {
          "changed"
        }
        if h.symbol != "" {
          let entry = Json::object({
            "path": js(f.path),
            "symbol": js(h.symbol),
            "change": js(change),
          })
          if !touched.contains(entry) {
            touched.push(entry)
          }
        }
      }
      hunks.push(Json::object(row))
    }
    rows.push(
      Json::object({
        "path": js(f.path),
        "status": js(f.status),
        "binary": js(f.binary),
        "added": js(f.count(Added)),
        "deleted": js(f.count(Deleted)),
        "hunks": Json::array(hunks),
      }),
    )
  }
  let answer : Map[String, Json] = {
    "base": js(base),
    "merge_base": js(mb),
    "files": Json::array(rows),
  }
  if symbols {
    answer["symbols"] = Json::array(touched)
  }
  @core.Answer::report(Json::object(answer))
}

///|
/// `scope diff --patch`: the uncommitted changes, staged, unstaged and
/// untracked, as one patch file, written only with `write` and never over a
/// file that differs.
async fn scope_patch(
  repo : String,
  patch : String,
  write : Bool,
) -> @core.Answer raise Missing {
  if not_a_repo(repo) is Some(refused) {
    return refused
  }
  let text = working_diff(repo, "HEAD", binary=true)
  let files = @changes.parse(text).map(f => js(f.path))
  let before = @fs.read_text(patch) catch { _ => "" }
  let exists = @fs.exists(patch) catch { _ => false }
  if exists && before != text {
    return @core.Answer::refuse(
      Conflict,
      "`\{patch}` exists and holds another patch",
      "pass `--patch` a path where no file is: this tool never writes over one",
    )
  }
  let changed = !exists
  if changed && write {
    write_whole(patch, text) catch {
      e => return write_failed(patch, e)
    }
  }
  @core.Answer::report({
    "patch": js(patch),
    "files": Json::array(files),
    "bytes": js(@utf8.encode(text).length()),
    "changed": js(changed),
    "written": js(changed && write),
    "undo": if changed {
      Json::array([js("rm -- '\{patch}'")])
    } else {
      Json::null()
    },
  })
}

///|
/// `comments scan`: each comment the change from the merge base adds, with
/// its tags; with `since`, the comment lines deleted from `since` through
/// the working tree, by file.
async fn comments_scan(
  repo : String,
  base : String,
  since : String,
) -> @core.Answer raise Missing {
  let mb = match merge_base(repo, base) {
    Ok(mb) => mb
    Err(refused) => return refused
  }
  let answer : Map[String, Json] = {
    "base": js(base),
    "merge_base": js(mb),
    "comments": js(
      @changes.added_comments(@changes.parse(working_diff(repo, mb))),
    ),
  }
  if since != "" {
    if git_out(repo, ["rev-parse", "--verify", "--quiet", "\{since}^{commit}"]) ==
      "" {
      return @core.Answer::refuse(
        NotFound,
        "no ref `\{since}` in `\{repo}`",
        "pass `--since` a commit the repository holds",
      )
    }
    let removed = @changes.removed_comments(
      @changes.parse(working_diff(repo, since)),
    )
    let mut total = 0
    for r in removed {
      total += r.1
    }
    answer["since"] = js(since)
    answer["removed"] = Json::object({
      "total": js(total),
      "files": Json::array(
        removed.map(r => Json::object({ "path": js(r.0), "removed": js(r.1) })),
      ),
    })
  }
  @core.Answer::report(Json::object(answer))
}

///|
/// `refs count`: every whole-word occurrence of `symbol` in the tracked
/// files, as `git grep` finds it.
async fn refs_count(
  repo : String,
  symbol : String,
) -> @core.Answer raise Missing {
  if not_a_repo(repo) is Some(refused) {
    return refused
  }
  let (_, out) = git(repo, [
    "-c", "core.quotePath=false", "grep", "-z", "-n", "-I", "-w", "-F", "-e", symbol,
  ])
  let refs = @changes.refs(out)
  let files = []
  let by_kind : Map[String, Int32] = { "code": 0, "test": 0, "doc": 0 }
  for r in refs {
    if !files.contains(r.path) {
      files.push(r.path)
    }
    by_kind[r.kind] = by_kind.get(r.kind).unwrap_or(0) + 1
  }
  @core.Answer::report({
    "symbol": js(symbol),
    "count": js(refs.length()),
    "files": js(files.length()),
    "by_kind": js(by_kind),
    "refs": js(refs),
  })
}

///|
/// `history log`: the commits `git log` lists since a date, or that touch a
/// path or change how often a symbol is named, oldest first for a target;
/// with `reverts`, each revert and fixup paired with what it undoes.
async fn history_log(
  repo : String,
  since : String,
  reverts : Bool,
  path : String,
  symbol : String,
) -> @core.Answer raise Missing {
  if not_a_repo(repo) is Some(refused) {
    return refused
  }
  let args = ["log", "--no-color", "--format=\{@changes.log_format}"]
  if since != "" {
    args.push("--since=\{since}")
  }
  if symbol != "" {
    args.push("-S\{symbol}")
  }
  if path != "" || symbol != "" {
    args.push("--reverse")
  }
  if path != "" {
    if symbol == "" {
      args.push("--follow")
    }
    args.append(["--", path])
  }
  let (code, out) = git(repo, args)
  if code != 0 {
    return @core.Answer::refuse(
      BadInput,
      "`git log` refused `\{args[3:].to_owned().join(" ")}`",
      "pass `--since` a date git reads (`2026-05-01`) and `--path` a file the repository holds",
    )
  }
  let commits = @changes.commits(out)
  let answer : Map[String, Json] = {
    "commits": Json::array(
      commits.map(c => {
        Json::object({
          "sha": js(c.sha),
          "date": js(c.date),
          "subject": js(c.subject),
          "pr": if c.pr > 0 {
            js(c.pr)
          } else {
            Json::null()
          },
        })
      }),
    ),
  }
  if reverts {
    answer["reverts"] = js(@changes.pairs(commits))
  }
  @core.Answer::report(Json::object(answer))
}
