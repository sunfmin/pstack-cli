///|
/// `decision log`, `check` and `unlog`: reads the log, asks the decisions
/// package what to change, and writes it only with `--write`.
async fn decision(ask : @decisions.Ask) -> @core.Answer {
  let before = read_text_or_empty(ask.log)
  match ask.verb {
    "check" => {
      let checked = @decisions.check(before)
      @core.Answer::report({
        "log": js(ask.log),
        "rows": js(checked.rows),
        "findings": Json::array(
          checked.findings
          .iter()
          .map(f => {
            Json::object({
              "line": js(f.line),
              "finding": js(f.finding),
              "fix": js(f.fix),
            })
          })
          .collect(),
        ),
        "runs": Json::array(
          checked.runs
          .iter()
          .map(r => {
            Json::object({
              "first_line": js(r.first_line),
              "last_line": js(r.last_line),
              "first_ts": js(r.first_ts),
              "last_ts": js(r.last_ts),
            })
          })
          .collect(),
        ),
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
