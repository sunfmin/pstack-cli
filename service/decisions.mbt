///|
/// `decision log`, `check` and `unlog`: reads the log, asks the decisions
/// package what to change, and writes it only with `--write`.
async fn decision(ask : @decisions.Ask) -> @core.Answer {
  let before = read_text_or_empty(ask.log)
  match ask.verb {
    "runs" => decision_runs(ask, before)
    "evidence" => decision_evidence(ask, before)
    "check" => {
      let checked = @decisions.check(before)
      @core.Answer::report({
        "log": js(ask.log),
        "rows": js(checked.rows),
        "findings": js(checked.findings),
        "runs": js(checked.runs),
      })
    }
    "log" => {
      let ts = if ask.ts == "" {
        @clock.iso(@env.now().reinterpret_as_int64())
      } else {
        ask.ts
      }
      let row = @decisions.row(
        ts,
        ask.phase,
        ask.decision,
        ask.why,
        ask.evidence,
        ask.result,
      )
      let append = @decisions.append(before, row)
      let changed = append.added != ""
      if changed && ask.write {
        write_whole(ask.log, append.after) catch {
          e => return write_failed(ask.log, e)
        }
      }
      @core.Answer::report({
        "log": js(ask.log),
        "row": js(row),
        "written": js(changed && ask.write),
        "changed": js(changed),
        "undo": if changed {
          Json::array([
            js(
              @decisions.undo_append(
                @core.binary,
                ask.log,
                before.length(),
                @decisions.tail_id(append.added),
              ),
            ),
          ])
        } else {
          Json::null()
        },
      })
    }
    _ => {
      // unlog
      if !@decisions.may_cut(before, ask.size, ask.tail) {
        return @core.Answer::refuse(
          Conflict,
          "the log `\{ask.log}` no longer ends with what the append added: it changed since, and the log is append-only",
          "supersede the row with a new `decision log` row instead of cutting it",
        )
      }
      let removed = before[ask.size:].to_owned()
      let after = before[:ask.size].to_owned()
      let changed = removed != ""
      if changed && ask.write {
        if after == "" {
          @fs.remove(ask.log, allow_missing=true) catch {
            e => return write_failed(ask.log, e)
          }
        } else {
          write_whole(ask.log, after) catch {
            e => return write_failed(ask.log, e)
          }
        }
      }
      @core.Answer::report({
        "log": js(ask.log),
        "removed": js(removed),
        "written": js(changed && ask.write),
        "changed": js(changed),
        "undo": if changed {
          Json::array(
            @decisions.undo_unlog(@core.binary, ask.log, removed).map(l => js(l)),
          )
        } else {
          Json::null()
        },
      })
    }
  }
}

///|
/// The text at `path`, or empty when there is no file.
async fn read_text_or_empty(path : String) -> String {
  @fs.read_text(path) catch {
    _ => ""
  }
}

///|
/// Writes `text` at `path` whole: beside it first, then renamed over it, so a
/// kill leaves the old file or the new. Its directory is made first.
async fn write_whole(path : String, text : String) -> Unit {
  let dir = match path.rev_find("/") {
    Some(i) => path[:i].to_owned()
    None => "."
  }
  @fs.mkdir(dir, recursive=true, allow_existing=true)
  let tmp = "\{path}.pstack-cli.\{@env.now()}.tmp"
  @fs.write_text(tmp, text)
  @fs.rename(tmp, path, replace=true)
}

///|
/// The refusal of a write the machine would not take, `path` unchanged.
fn write_failed(path : String, e : Error) -> @core.Answer {
  @core.Answer::refuse(
    WriteFailed,
    "could not write `\{path}`: \{e}",
    "check the directory exists and is writable, then run it again: nothing was changed",
  )
}

///|
/// `decision runs`: the log split into runs at its `start` rows, its last
/// rows, and for `--run` the runs it owns and the rows since its last.
fn decision_runs(ask : @decisions.Ask, text : String) -> @core.Answer {
  let checked = @decisions.check(text)
  let rows = checked.valid.iter().collect()
  let mine = @decisions.mine(checked.runs, rows, ask.run)
  @core.Answer::report({
    "log": js(ask.log),
    "rows": js(checked.rows),
    "runs": js(checked.runs),
    "last_rows": js(@decisions.last_rows(rows, ask.last)),
    "run": if ask.run == "" {
      Json::null()
    } else {
      js(ask.run)
    },
    "owned": js(mine.owned),
    "since": match mine.since {
      Some(s) => js(s)
      None => Json::null()
    },
    "start_decision": match mine.since {
      Some(s) => js(@decisions.start_text(s))
      None => Json::null()
    },
  })
}

///|
/// `decision evidence`: each row's evidence pointers, resolved on this
/// machine: a commit by `git cat-file`, a path or `file:line` under the
/// repository. What is not a pointer it can resolve is listed apart.
async fn decision_evidence(ask : @decisions.Ask, text : String) -> @core.Answer {
  let checked = @decisions.check(text)
  let all = checked.valid.iter().collect()
  let rows = if ask.run == "" {
    all
  } else {
    @decisions.rows_of(all, @decisions.mine(checked.runs, all, ask.run).owned)
  }
  let pointers = rows.map(r => @decisions.pointers(r.evidence))
  let in_git = pointers.iter().any(ps => ps.iter().any(p => p.1 is Commit(_))) &&
    git_out(ask.repo, ["rev-parse", "--git-dir"]) != ""
  let resolved = []
  let unresolved = []
  let by_hand = []
  let no_evidence = []
  for i, r in rows {
    let ps = pointers[i]
    if ps.length() == 0 {
      no_evidence.push(js(r.line))
    }
    for p in ps {
      let (text, pointer) = p
      let entry = fn(why : String) -> Json {
        {
          "line": js(r.line),
          "pointer": js(text),
          "kind": js(pointer.kind()),
          "why": js(why),
        }
      }
      let why = match pointer {
        Commit(sha) =>
          if !in_git {
            Some("`\{ask.repo}` is not a git repository")
          } else if git(ask.repo, ["cat-file", "-e", "\{sha}^{commit}"]).0 == 0 {
            None
          } else {
            Some("no commit `\{sha}` in `\{ask.repo}`")
          }
        Path(path) =>
          if (@fs.exists(under(ask.repo, path)) catch { _ => false }) {
            None
          } else {
            Some("no file or directory `\{path}` under `\{ask.repo}`")
          }
        FileLine(path, n) =>
          match
            (Ok(@fs.read_text(under(ask.repo, path))) catch { e => Err(e) }) {
            Ok(body) =>
              if @decisions.has_line(body, n) {
                None
              } else {
                Some("`\{path}` has no line \{n}")
              }
            Err(_) => Some("no file `\{path}` under `\{ask.repo}`")
          }
        Other(_) => {
          by_hand.push(
            entry(
              "not a commit, path or file:line: a PR, URL or phrase only a reader can follow",
            ),
          )
          continue
        }
      }
      match why {
        None => resolved.push(entry("resolves"))
        Some(why) => unresolved.push(entry(why))
      }
    }
  }
  @core.Answer::report({
    "log": js(ask.log),
    "repo": js(ask.repo),
    "rows": js(rows.length()),
    "resolved": Json::array(resolved),
    "unresolved": Json::array(unresolved),
    "by_hand": Json::array(by_hand),
    "no_evidence": Json::array(no_evidence),
  })
}

///|
/// `path` read from `dir`: itself when absolute.
fn under(dir : String, path : String) -> String {
  if path.has_prefix("/") {
    path
  } else {
    "\{dir}/\{path}"
  }
}
