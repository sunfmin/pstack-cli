///|
/// The immutable source coordinates of a run, from its trigger and the
/// configuration, as both operational files freeze them: the trigger's
/// channel (`source_channel_id`, else `channel`) must be the configured
/// source channel, and the thread is `thread_ts` when present, else `ts`
/// (`message_ts` in the prompt templates' trigger). Raises `Bad` naming
/// what fails: no run may go on.
pub fn coords(trigger : Json, config : Json) -> (String, String) raise Bad {
  guard trigger is Object(_) else {
    raise Bad("the trigger is not a JSON object")
  }
  let source = text_at(config, "slack.source_channel_id")
  if source == "" {
    raise Bad("the configuration has no `slack.source_channel_id`")
  }
  let channel = first_text(trigger, ["source_channel_id", "channel"])
  if channel != source {
    raise Bad(
      "the trigger's channel `\{channel}` is not the configured source channel `\{source}`",
    )
  }
  let thread = first_text(trigger, ["thread_ts", "ts", "message_ts"])
  if thread == "" {
    raise Bad("the trigger has no `thread_ts`, `ts` or `message_ts`")
  }
  (channel, thread)
}

///|
/// The first of `keys` `json` holds a nonempty string at; empty when none.
fn first_text(json : Json, keys : Array[String]) -> String {
  for key in keys {
    let value = text_at(json, key)
    if value != "" {
      return value
    }
  }
  ""
}

///|
/// The kinds a verdict has.
pub let kinds : FixedArray[String] = ["bug", "performance", "other"]

///|
/// The configured marker of `kind`, and `tracker=<url>` after it for a bug
/// or a performance verdict. Raises `Bad` for an unknown kind, a tracker on
/// `other`, or a tracker that is not one `http(s)` URL.
pub fn marker(
  config : Json,
  kind : String,
  tracker : String,
) -> String raise Bad {
  if !kinds.contains(kind) {
    raise Bad("`\{kind}` is no verdict: bug, performance or other")
  }
  let mark = text_at(config, "verdict_markers.\{kind}")
  if mark == "" {
    raise Bad("the configuration has no `verdict_markers.\{kind}`")
  }
  if tracker == "" {
    return mark
  }
  if kind == "other" {
    raise Bad("an `other` verdict carries no tracker URL")
  }
  if !url(tracker) {
    raise Bad("`\{tracker}` is not one http(s) URL")
  }
  "\{mark} \{attribute(config)}=\{tracker}"
}

///|
/// The tracker attribute's name, `tracker` unless configured.
fn attribute(config : Json) -> String {
  match text_at(config, "verdict_markers.tracker_attribute") {
    "" => "tracker"
    a => a
  }
}

///|
/// Whether `text` is one `http://` or `https://` URL, with no blank in it.
fn url(text : String) -> Bool {
  (text.has_prefix("https://") || text.has_prefix("http://")) &&
  !text.contains(" ") &&
  !text.contains("\n") &&
  !text.contains("\t")
}

///|
/// The markers in one message's text, in order: each configured marker met,
/// its kind and the tracker URL that follows it, if one does.
pub fn markers(config : Json, text : String) -> Array[(String, String)] {
  let found : Array[(Int32, String, String)] = []
  let attr = attribute(config) + "="
  for kind in kinds {
    let mark = text_at(config, "verdict_markers.\{kind}")
    if mark == "" {
      continue
    }
    let mut from = 0
    while from <= text.length() {
      guard text[from:].to_owned().find(mark) is Some(i) else { break }
      let at = from + i
      let rest = text[at + mark.length():]
        .to_owned()
        .trim_start(chars=" ")
        .to_owned()
      let tracker = if rest.has_prefix(attr) {
        let tail = rest[attr.length():].to_owned()
        let end = tail.find(" ").unwrap_or(tail.length())
        let end = match tail[:end].to_owned().find("\n") {
          Some(n) => n
          None => end
        }
        tail[:end].to_owned()
      } else {
        ""
      }
      found.push((at, kind, tracker))
      from = at + mark.length()
    }
  }
  found.sort_by((a, b) => a.0.compare(b.0))
  found.map(f => (f.1, f.2))
}

///|
/// What a thread export says of the verdict under `thread_ts`.
#derive(Eq, Debug, ToJson)
pub(all) struct Verdict {
  /// `bug`, `performance`, `other`, `none` (no trusted marker) or
  /// `conflict` (more than one).
  verdict : String
  /// The tracker URL the one marker carries; empty when none.
  tracker : String
  /// Whether the repro run goes on: a bug or performance verdict.
  go : Bool
  /// The `ts` of the trusted reply that holds the marker; empty when none.
  message_ts : String
  /// Replies from the triage identity under the thread holding a marker.
  marker_replies : Int32
  /// Markers from anyone else, which are never trusted.
  untrusted_markers : Int32
  /// Messages from the triage identity that are not replies under the
  /// thread: a root post, never allowed.
  root_posts : Int32
}

///|
/// The verdict a thread export holds, as the repro run accepts one: only
/// from `slack.triage_identity_user_id`, only as a reply under `thread_ts`
/// (a message whose `thread_ts` is it and whose `ts` is not), and only with
/// exactly one configured marker in all such replies. The export is
/// Slack's `conversations.replies` answer (`{"messages": [...]}`) or its
/// list of messages, each with `user` (or `bot_id`), `ts`, `thread_ts` and
/// `text`. Raises `Bad` for another shape.
pub fn verdict(
  thread : Json,
  config : Json,
  thread_ts : String,
) -> Verdict raise Bad {
  let messages = match thread {
    Array(a) => a
    Object(o) =>
      match o.get("messages") {
        Some(Array(a)) => a
        _ => raise Bad("the thread export has no `messages` list")
      }
    _ =>
      raise Bad(
        "the thread export is neither a list nor `{\"messages\": [...]}`",
      )
  }
  let identity = text_at(config, "slack.triage_identity_user_id")
  if identity == "" {
    raise Bad("the configuration has no `slack.triage_identity_user_id`")
  }
  let trusted : Array[(String, String, String)] = []
  let mut replies = 0
  let mut untrusted = 0
  let mut roots = 0
  for m in messages {
    guard m is Object(_) else { raise Bad("a message is not a JSON object") }
    let author = first_text(m, ["user", "bot_id"])
    let ts = text_at(m, "ts")
    let reply = text_at(m, "thread_ts") == thread_ts && ts != thread_ts
    let found = markers(config, text_at(m, "text"))
    if author == identity && !reply {
      roots += 1
    }
    if found.is_empty() {
      continue
    }
    if author == identity && reply {
      replies += 1
      for f in found {
        trusted.push((f.0, f.1, ts))
      }
    } else {
      untrusted += 1
    }
  }
  let (kind, tracker, message_ts) = match trusted {
    [] => ("none", "", "")
    [one] => one
    _ => ("conflict", "", "")
  }
  {
    verdict: kind,
    tracker,
    go: kind == "bug" || kind == "performance",
    message_ts,
    marker_replies: replies,
    untrusted_markers: untrusted,
    root_posts: roots,
  }
}
