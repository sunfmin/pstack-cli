///|
/// What a check found in a Benny file: where, what, and the fix.
#derive(Eq, Debug, ToJson)
pub(all) struct Finding {
  /// The key (`slack.source_channel_id`) or the line (`line 4`).
  at : String
  finding : String
  fix : String
}

///|
/// The keys a run cannot go without, each with what it is: setup's explicit
/// choices, the actions a run calls, and what the fixed checks here read.
pub let required : FixedArray[(String, String)] = [
  ("slack.source_channel_id", "the source Slack channel's ID"),
  ("slack.triage_identity_user_id", "the triage identity's Slack user ID"),
  ("slack.read_action", "the Slack read action"),
  ("slack.thread_post_action", "the Slack thread-post action"),
  ("repository.url", "the repository's URL"),
  ("repository.default_branch", "the repository's default branch"),
  ("repository.pull_request_action", "the draft pull request action"),
  ("tracker.type", "the issue tracker's type"),
  ("tracker.adapter_skill_name", "the tracker adapter skill or MCP actions"),
  ("control.skill_name", "the control-adapter skill"),
  ("control.feature_map_path", "the completed feature map's path"),
  ("control.artifact_directory", "where captures go, outside the repository"),
  ("control.artifact_retention_hours", "how long captures are kept"),
  ("verdict_markers.bug", "the bug marker"),
  ("verdict_markers.performance", "the performance marker"),
  ("verdict_markers.other", "the other marker"),
  ("verdict_markers.tracker_attribute", "the marker's tracker attribute"),
]

///|
/// The value at a dotted `path` of `config`.
pub fn lookup(config : Json, path : String) -> Json? {
  let mut at = config
  for key in path.split(".") {
    guard at is Object(o) && o.get(key.to_owned()) is Some(next) else {
      return None
    }
    at = next
  }
  Some(at)
}

///|
/// The string at `path`, empty when there is none.
pub fn text_at(config : Json, path : String) -> String {
  match lookup(config, path) {
    Some(String(s)) => s
    Some(Number(n, ..)) => n.to_string()
    _ => ""
  }
}

///|
/// Whether `value` is still an example's: one naming a placeholder, an
/// example host or an action to configure, a model to choose, or an
/// upper-case name standing for an ID (`SOURCE_CHANNEL_ID`).
pub fn placeholder(value : String) -> Bool {
  let lower = value.to_lower()
  lower.contains("placeholder") ||
  lower.contains("example-org") ||
  lower.contains("example.com") ||
  lower.has_prefix("configured-") ||
  lower.has_prefix("choose-an-") ||
  (
    value.contains("_") &&
    value
    .iter()
    .all(c => (c >= 'A' && c <= 'Z') || c == '_' || (c >= '0' && c <= '9'))
  )
}

///|
/// Every fault of a configuration, as setup and both operational files
/// require it: `schema_version` 1, each required key present and not an
/// example's, every other value no example's, and a retention a positive
/// number of hours. `optional_bot_token_env` names a variable, never a
/// value, so it is not read as a placeholder.
pub fn config_findings(config : Json) -> Array[Finding] {
  let out = []
  match lookup(config, "schema_version") {
    Some(Number(n, ..)) if n == 1.0 => ()
    _ =>
      out.push({
        at: "schema_version",
        finding: "`schema_version` is not 1",
        fix: "set `schema_version: 1`, as configuration.example.yaml does",
      })
  }
  for r in required {
    let (path, what) = r
    match lookup(config, path) {
      None | Some(Null) =>
        out.push({
          at: path,
          finding: "missing: \{what}",
          fix: "set `\{path}`; the run fails closed without it",
        })
      Some(String("")) =>
        out.push({
          at: path,
          finding: "empty: \{what}",
          fix: "set `\{path}`; the run fails closed without it",
        })
      _ => ()
    }
  }
  match lookup(config, "control.artifact_retention_hours") {
    Some(Number(n, ..)) if n > 0.0 => ()
    None | Some(Null) | Some(String("")) => ()
    _ =>
      out.push({
        at: "control.artifact_retention_hours",
        finding: "not a positive number of hours",
        fix: "set it to the hours captures are kept, such as 24",
      })
  }
  leaves(config, "", fn(path, value) {
    if path != "slack.optional_bot_token_env" && placeholder(value) {
      out.push({
        at: path,
        finding: "still the example's value `\{value}`",
        fix: "replace it with the real value; setup fails while a required choice stays ambiguous",
      })
    }
  })
  out
}

///|
/// Calls `visit` with each string leaf of `json` and its dotted path; a
/// list's items are numbered.
fn leaves(json : Json, path : String, visit : (String, String) -> Unit) -> Unit {
  let join = fn(key : String) {
    if path == "" {
      key
    } else {
      "\{path}.\{key}"
    }
  }
  match json {
    String(s) => visit(path, s)
    Object(o) =>
      for k, v in o {
        leaves(v, join(k), visit)
      }
    Array(a) =>
      for i, v in a {
        leaves(v, join(i.to_string()), visit)
      }
    _ => ()
  }
}

///|
/// The prefixes of the token shapes a secret has: Slack, GitHub, Linear,
/// OpenAI-style keys and private keys.
pub let token_shapes : FixedArray[String] = [
  "xoxb-", "xoxp-", "xoxa-", "xoxe-", "xapp-", "ghp_", "gho_", "ghu_", "ghs_", "github_pat_",
  "lin_api_", "sk-",
]

///|
/// Each line of `text` holding a token-shaped value, by its number: the
/// value itself is never named, so the answer leaks nothing.
pub fn token_lines(text : String) -> Array[Int32] {
  let out = []
  let mut number = 0
  for line in text.split("\n") {
    number += 1
    let line = line.to_owned()
    if tokenish(line) {
      out.push(number)
    }
  }
  out
}

///|
/// Whether a word of `line` starts with a token shape and has at least
/// eight characters after it, so `task-sk-1` and a bare `xoxb-` are not
/// tokens; or `line` holds a private key's armour.
fn tokenish(line : String) -> Bool {
  if line.contains("-----BEGIN") && line.contains("PRIVATE KEY") {
    return true
  }
  let word = StringBuilder()
  let words = []
  for c in line {
    if c == ' ' ||
      c == '"' ||
      c == '\'' ||
      c == '=' ||
      c == ':' ||
      c == ',' ||
      c == '`' {
      words.push(word.to_string())
      word.reset()
    } else {
      word.write_char(c)
    }
  }
  words.push(word.to_string())
  words
  .iter()
  .any(w => {
    token_shapes
    .iter()
    .any(shape => w.has_prefix(shape) && w.length() >= shape.length() + 8)
  })
}

///|
/// Every fault of a routing map, as setup's routing step asks: its YAML
/// block read, every `*-placeholder` value, owner pings not `off` by
/// default, and a fallback destination, which belongs only where one team
/// accepts every unmatched report. Raises `Bad` when it holds no YAML block.
pub fn routing_findings(markdown : String) -> Array[Finding] raise Bad {
  let yaml = fenced_yaml(markdown)
  let routing = parse_yaml(yaml)
  let out = []
  leaves(routing, "", fn(path, value) {
    if value.to_lower().contains("placeholder") {
      out.push({
        at: path,
        finding: "still the example's value `\{value}`",
        fix: "replace every placeholder with a public or organization-local value",
      })
    }
  })
  if text_at(routing, "ping_policy.default") != "off" {
    out.push({
      at: "ping_policy.default",
      finding: "owner pings are not off by default",
      fix: "set `ping_policy.default: \"off\"`; allow a ping only for a configured feature owner or a confirmed regression author",
    })
  }
  if text_at(routing, "fallback.destination") != "" {
    out.push({
      at: "fallback.destination",
      finding: "a fallback destination is set",
      fix: "leave it empty unless one team accepts all unmatched reports",
    })
  }
  match lookup(routing, "routes") {
    Some(Array(routes)) =>
      for i, route in routes {
        if text_at(route, "name") == "" {
          out.push({
            at: "routes.\{i}",
            finding: "a route without a name",
            fix: "name each route",
          })
        }
      }
    _ =>
      out.push({
        at: "routes",
        finding: "no list of routes",
        fix: "give `routes:` one entry per destination, as routing.example.md does",
      })
  }
  out
}

///|
/// The first ```yaml block of `markdown`, or the whole text when it is no
/// Markdown with one.
fn fenced_yaml(markdown : String) -> String raise Bad {
  let out = StringBuilder()
  let mut inside = false
  let mut found = false
  for line in markdown.split("\n") {
    let trimmed = line.trim(chars=" \r").to_owned()
    if !inside && (trimmed == "```yaml" || trimmed == "```yml") && !found {
      inside = true
      found = true
    } else if inside && trimmed == "```" {
      inside = false
    } else if inside {
      out.write_string(line.to_owned())
      out.write_char('\n')
    }
  }
  if !found {
    raise Bad("no ```yaml block: the routing map holds its routes in one")
  }
  out.to_string()
}
