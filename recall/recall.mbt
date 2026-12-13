///|
/// An agent harness whose transcripts `recall search` reads.
#derive(Eq, Debug)
pub(all) enum Harness {
  Codex
  ClaudeCode
  Pi
  Cursor
}

///|
/// Every harness, in the order the manual lists them.
pub fn Harness::all() -> Array[Harness] {
  [Codex, ClaudeCode, Pi, Cursor]
}

///|
/// The harness's name, as `--harness` takes it.
pub fn Harness::name(self : Harness) -> String {
  match self {
    Codex => "codex"
    ClaudeCode => "claude-code"
    Pi => "pi"
    Cursor => "cursor"
  }
}

///|
/// The harness named `name`.
pub fn Harness::parse(name : String) -> Harness? {
  for h in Harness::all() {
    if h.name() == name {
      return Some(h)
    }
  }
  None
}

///|
/// Where the harness keeps the workspace's transcripts, under `home`: one
/// directory of its own for Claude Code, Pi and Cursor, and for Codex the
/// root of every workspace's, which `codex_meta` then sorts by first record.
pub fn Harness::root(
  self : Harness,
  home : String,
  workspace : String,
) -> String {
  match self {
    Codex => "\{home}/.codex/sessions"
    ClaudeCode => "\{home}/.claude/projects/\{claude_slug(workspace)}"
    Pi => "\{home}/.pi/agent/sessions/--\{dash_slug(workspace)}--"
    Cursor =>
      "\{home}/.cursor/projects/\{dash_slug(workspace)}/agent-transcripts"
  }
}

///|
/// Claude Code's directory name for a workspace: each character that is not
/// an ASCII letter or digit turned into `-`.
pub fn claude_slug(workspace : String) -> String {
  let out = StringBuilder()
  for c in workspace {
    if (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') {
      out.write_char(c)
    } else {
      out.write_char('-')
    }
  }
  out.to_string()
}

///|
/// Pi's and Cursor's name for a workspace: its leading `/` dropped, each
/// other `/` turned into `-`.
pub fn dash_slug(workspace : String) -> String {
  let path = match workspace.strip_prefix("/") {
    Some(rest) => rest.to_owned()
    None => workspace
  }
  path.replace_all(old="/", new="-")
}

///|
/// What a Codex transcript's first record says of it.
#derive(Eq, Debug)
pub(all) enum CodexMeta {
  /// The workspace's own, with the session's id.
  Ours(id~ : String)
  /// A subagent's chat in the workspace: noise.
  Subagent(id~ : String)
  /// Another workspace's, or one naming none: never read further.
  Elsewhere
  /// A first line that is not a `session_meta` record.
  Malformed
}

///|
/// Sorts a Codex transcript by its first line: ours only when its
/// `payload.cwd` is exactly `workspace`, no prefix, no parent, no sibling.
pub fn codex_meta(first_line : String, workspace : String) -> CodexMeta {
  let json = @json.parse(first_line) catch { _ => return Malformed }
  guard json is Object(record) && record.get("payload") is Some(Object(payload)) else {
    return Malformed
  }
  guard payload.get("cwd") is Some(String(cwd)) else { return Elsewhere }
  guard cwd == workspace else { return Elsewhere }
  let id = match (payload.get("id"), payload.get("session_id")) {
    (Some(String(id)), _) => id
    (_, Some(String(id))) => id
    _ => ""
  }
  let subagent = payload.get("thread_source") is Some(String("subagent")) ||
    (
      payload.get("source") is Some(Object(source)) &&
      source.get("subagent") is Some(_)
    )
  if subagent {
    Subagent(id~)
  } else {
    Ours(id~)
  }
}

///|
/// A window of days back from now, 1 to `max_days`: the only way to make
/// one, so a search never reads all time by accident nor a window of none.
#derive(Eq, Debug)
pub struct Window {
  days : Int32
}

///|
/// The longest window `--days` takes: ten years.
pub let max_days : Int32 = 3650

///|
/// The window of `days`, checked against its bounds.
pub fn Window::new(days : Int32) -> Window? {
  if days >= 1 && days <= max_days {
    Some({ days, })
  } else {
    None
  }
}

///|
/// The window's days.
pub fn Window::days(self : Window) -> Int32 {
  self.days
}

///|
/// Whether a file last changed at `mtime_ms` falls in the window ending at
/// `now_ms`. A file from the future is in it: clocks drift.
pub fn Window::holds(self : Window, mtime_ms : Int64, now_ms : Int64) -> Bool {
  now_ms - mtime_ms <= self.days.to_int64() * 86_400_000L
}

///|
/// A transcript in scope, before its content is read.
#derive(Eq, Debug)
pub(all) struct Candidate {
  harness : Harness
  id : String
  path : String
  mtime_ms : Int64
}

///|
/// `candidates` newest first, by the time each last changed, never by name;
/// ties by path, so the order is the same each run.
pub fn newest_first(candidates : Array[Candidate]) -> Array[Candidate] {
  let sorted = candidates.copy()
  sorted.sort_by((a, b) => {
    let by_time = b.mtime_ms.compare(a.mtime_ms)
    if by_time != 0 {
      by_time
    } else {
      a.path.compare(b.path)
    }
  })
  sorted
}
