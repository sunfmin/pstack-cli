///|
/// Where the pack sits upstream.
pub let pack_source : String = "automations/benny/"

///|
/// Where setup merges the pack in a target repository.
pub let pack_destination : String = ".cursor/automations/benny/"

///|
/// The pack's files, each by its path under the pack and its text, from
/// the pinned upstream: every one is a document the build carries.
pub fn pack() -> Array[(String, String)] {
  let out = []
  for f in @catalog.files() {
    if f.path().has_prefix(pack_source) && f.text() is Some(text) {
      out.push((f.path()[pack_source.length():].to_owned(), text))
    }
  }
  out
}

///|
/// One pack file against the destination's: `new` (not there), `identical`
/// or `differing` (a local edit, or an older pack's, to review).
#derive(Eq, Debug, ToJson)
pub(all) struct Compared {
  path : String
  state : String
}

///|
/// How each file of `pack` stands against what the destination holds at that
/// path (`None` when nothing).
pub fn compare(
  pack : Array[(String, String)],
  theirs : (String) -> String?,
) -> Array[Compared] {
  pack.map(f => {
    let state = match theirs(f.0) {
      None => "new"
      Some(text) => if text == f.1 { "identical" } else { "differing" }
    }
    { path: f.0, state, }
  })
}

///|
/// The user-owned copies setup asks for, each by the pack file it copies
/// and the name it takes: the configuration and the feature map, and the
/// routing map when wanted.
pub fn config_copies(routing : Bool) -> Array[(String, String)] {
  let out = [
    ("templates/configuration.example.yaml", "configuration.yaml"),
    (
      "skills/reproduce-and-fix-issues/references/feature-map.example.md", "feature-map.md",
    ),
  ]
  if routing {
    out.push(
      (
        "skills/triage-issue-reports/references/routing.example.md", "routing.md",
      ),
    )
  }
  out
}

///|
/// The text of the pack file at `path` under the pack.
pub fn pack_file(path : String) -> String? {
  match @catalog.file(pack_source + path) {
    Some(f) => f.text()
    None => None
  }
}

///|
/// The slots each prompt template has that setup fills from the
/// configuration; `SLACK_MESSAGE_TS` and `SLACK_THREAD_TS_OR_EMPTY` are the
/// trigger's, filled by the automation on each run.
pub let run_slots : FixedArray[String] = [
  "SLACK_MESSAGE_TS", "SLACK_THREAD_TS_OR_EMPTY",
]

///|
/// The prompts there are templates for.
pub let prompt_kinds : FixedArray[String] = ["triage", "reproduce"]

///|
/// The live prompt of `kind` (`triage` or `reproduce`): its template with
/// `{{BENNY_CONFIG_PATH}}` the configuration's repository-relative path and
/// `{{SLACK_CHANNEL_ID}}` the configured source channel. Raises `Bad` for
/// another kind, an absolute or home path (a live prompt names committed
/// files only, never a plugin or cache path), or a configuration with no
/// source channel.
pub fn prompt(
  kind : String,
  config : Json,
  config_path : String,
) -> String raise Bad {
  if !prompt_kinds.contains(kind) {
    raise Bad("`\{kind}` is no prompt: triage or reproduce")
  }
  let template = "templates/\{kind}-automation-prompt.md"
  if config_path.has_prefix("/") ||
    config_path.has_prefix("~") ||
    config_path.contains("..") {
    raise Bad(
      "`\{config_path}` is not a path inside the repository: a live prompt names committed files only; paraphrase the values of a file outside it",
    )
  }
  let channel = text_at(config, "slack.source_channel_id")
  if channel == "" {
    raise Bad("the configuration has no `slack.source_channel_id`")
  }
  let text = pack_file(template).unwrap_or("")
  text
  .replace_all(old="{{BENNY_CONFIG_PATH}}", new=config_path)
  .replace_all(old="{{SLACK_CHANNEL_ID}}", new=channel)
}

///|
/// One entry of the artifact directory: its name and its newest
/// modification, in milliseconds since the epoch.
#derive(Eq, Debug)
pub(all) struct Entry {
  name : String
  mtime_ms : Int64
}

///|
/// The milliseconds in `hours`.
pub fn hours_ms(
  hours : Int64,
) -> Int64 where {
  proof_require: hours >= 0L && hours <= 1000000L,
  proof_ensure: result => result == hours * 3600000L,
} {
  hours * 3600000L
}

///|
/// The entries past the retention window at `now_ms`: modified more than
/// `hours` ago, oldest first.
pub fn expired(
  entries : Array[Entry],
  now_ms : Int64,
  hours : Int64,
) -> Array[Entry] {
  let hours = if hours < 0L {
    0L
  } else if hours > 1000000L {
    1000000L
  } else {
    hours
  }
  let bound = now_ms - hours_ms(hours)
  let out = entries.filter(e => e.mtime_ms < bound)
  out.sort_by((a, b) => a.mtime_ms.compare(b.mtime_ms))
  out
}

///|
/// The file extensions of captures, recordings, traces and logs, which stay
/// out of source control.
pub let capture_extensions : FixedArray[String] = [
  ".mp4", ".mov", ".webm", ".mkv", ".har", ".trace", ".log",
]

///|
/// Whether `path` names a capture by its extension.
pub fn is_capture(path : String) -> Bool {
  let lower = path.to_lower()
  capture_extensions.iter().any(ext => lower.has_suffix(ext))
}
