///|
/// `recall search`: finds each harness's transcripts for the workspace,
/// scopes them by what it may read without their content (a file's time; a
/// Codex file's first line), and reads only those in scope.
async fn recall_search(query : @recall.Query) -> Json {
  let home = @env.get_env_var("HOME").unwrap_or("")
  let now_ms = @env.now().reinterpret_as_int64()
  let sources = []
  let entries = []
  for harness in query.harnesses {
    let root = harness.root(home, query.workspace)
    let present = is_dir(root)
    sources.push(({ harness, root, present, } : @recall.Source))
    if !present {
      continue
    }
    let window = @recall.Window::new(query.days)
    for path in jsonl_under(root, depth(harness)) {
      let mtime_ms = mtime(path)
      let meta : @recall.CodexMeta = match harness {
        Codex =>
          match window {
            Some(w) if w.holds(mtime_ms, now_ms) =>
              @recall.codex_meta(first_line(path), query.workspace)
            // Outside the window: never opened, the plan counts it.
            _ => Elsewhere
          }
        _ => Ours(id=@recall.stem(path))
      }
      entries.push(({ harness, path, mtime_ms, meta, } : @recall.Entry))
    }
  }
  let plan = @recall.plan(entries, query, now_ms)
  let sessions = []
  for candidate in plan.read {
    let lines = read_lines(candidate.path)
    sessions.push(
      ({ candidate, scan: @recall.scan(lines, query.topic), } : @recall.Session),
    )
  }
  ToJson::to_json(
    (
      {
        query,
        sources: FixedArray::from_array(sources),
        plan,
        sessions: FixedArray::from_array(sessions),
      } : @recall.Found),
  )
}

///|
/// How deep under its root a harness keeps its transcripts: Codex by
/// `YYYY/MM/DD`, Cursor one directory per session, the others flat.
fn depth(harness : @recall.Harness) -> Int32 {
  match harness {
    Codex => 3
    Cursor => 1
    ClaudeCode | Pi => 0
  }
}

///|
/// Every `.jsonl` file under `dir`, at most `depth` directories down,
/// sorted by path; what cannot be read is left out.
async fn jsonl_under(dir : String, depth : Int32) -> Array[String] {
  let out = []
  let names = @fs.readdir(dir, include_hidden=false, sort=true) catch {
    _ => return out
  }
  for name in names {
    let path = "\{dir}/\{name}"
    let kind = @fs.kind(path, follow_symlink=false) catch { _ => continue }
    if kind == Regular && name.has_suffix(".jsonl") {
      out.push(path)
    } else if kind == Directory && depth > 0 {
      out.append(jsonl_under(path, depth - 1))
    }
  }
  out
}

///|
/// Whether `path` is a directory.
async fn is_dir(path : String) -> Bool {
  (@fs.kind(path) catch { _ => return false }) == Directory
}

///|
/// When `path` last changed, in ms since the epoch; 0 when it cannot be
/// read, which every window leaves out.
async fn mtime(path : String) -> Int64 {
  (@fs.mtime(path) catch { _ => return 0L }).msec()
}

///|
/// The first line of `path`, read alone: the rest of a transcript is not
/// read until it is known to be in scope.
async fn first_line(path : String) -> String {
  let file = @fs.open(path, mode=ReadOnly) catch { _ => return "" }
  defer file.close()
  let line = file.read_until(b"\n") catch { _ => return "" }
  match line {
    Some(bytes) => @utf8.decode_lossy(bytes)
    None => ""
  }
}

///|
/// The lines of a transcript in scope; none when it cannot be read.
async fn read_lines(path : String) -> Array[String] {
  @fs.read_lines(path) catch {
    _ => []
  }
}
