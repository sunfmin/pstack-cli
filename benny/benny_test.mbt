///|
/// The pinned example configuration, as YAML.
fn example() -> String {
  @benny.pack_file("templates/configuration.example.yaml").unwrap()
}

///|
/// The example configuration with every required choice filled.
fn filled() -> Json raise {
  let text = example()
    .replace_all(old="SOURCE_CHANNEL_ID", new="C0SOURCE")
    .replace_all(old="TRIAGE_IDENTITY_USER_ID", new="U0TRIAGE")
    .replace_all(old="configured-", new="cursor-")
    .replace_all(old="example-org/example-repo", new="acme/app")
    .replace_all(old="-placeholder", new="")
    .replace_all(old="choose-an-available-public-model-slug", new="model-a")
  @benny.parse_yaml(text)
}

///|
test "parse_yaml reads the pinned example configuration whole" {
  let config = @benny.parse_yaml(example())
  assert_eq(
    @benny.text_at(config, "slack.source_channel_id"),
    "SOURCE_CHANNEL_ID",
  )
  assert_eq(@benny.lookup(config, "schema_version"), Some(Json::number(1.0)))
  assert_eq(
    @benny.lookup(config, "slack.operations_channel_id"),
    Some(Json::string("")),
  )
  assert_eq(
    @benny.lookup(config, "slack.allow_source_root_posts"),
    Some(Json::boolean(false)),
  )
  assert_eq(@benny.text_at(config, "status_emoji.seen"), "👀")
  assert_eq(@benny.text_at(config, "verdict_markers.bug"), "[benny:bug]")
  assert_eq(@benny.text_at(config, "control.artifact_retention_hours"), "24")
}

///|
test "parse_yaml reads lists of maps, flow lists and comments, and refuses tabs" {
  let y = @benny.parse_yaml(
    (
      #|# a comment
      #|routes:
      #|  - name: "a" # trailing
      #|    match:
      #|      code_paths:
      #|        - "src/a#1"
      #|  - name: 'b''s'
      #|owners: []
      #|allow: [x, "y"]
      #|items:
      #|- one
    ),
  )
  assert_eq(@benny.text_at(y, "routes.0.name"), "")
  guard @benny.lookup(y, "routes") is Some(Array(routes)) else {
    fail("no routes")
  }
  assert_eq(@benny.text_at(routes[0], "name"), "a")
  assert_eq(
    @benny.lookup(routes[0], "match.code_paths"),
    Some(Json::array([Json::string("src/a#1")])),
  )
  assert_eq(@benny.text_at(routes[1], "name"), "b's")
  assert_eq(@benny.lookup(y, "owners"), Some(Json::array([])))
  assert_eq(
    @benny.lookup(y, "allow"),
    Some(Json::array([Json::string("x"), Json::string("y")])),
  )
  assert_eq(@benny.lookup(y, "items"), Some(Json::array([Json::string("one")])))
  let tab = Some(@benny.parse_yaml("a:\n\tb: 1")) catch { _ => None }
  assert_eq(tab, None)
  let twice = Some(@benny.parse_yaml("a: 1\na: 2")) catch { _ => None }
  assert_eq(twice, None)
}

///|
test "config_findings names each example value and passes a filled configuration" {
  let raw = @benny.config_findings(@benny.parse_yaml(example()))
  let at = raw.map(f => f.at)
  assert_true(at.contains("slack.source_channel_id"))
  assert_true(at.contains("slack.triage_identity_user_id"))
  assert_true(at.contains("repository.url"))
  assert_true(at.contains("tracker.adapter_skill_name"))
  assert_true(at.contains("models.triage"))
  assert_false(at.contains("slack.optional_bot_token_env"))
  assert_eq(@benny.config_findings(filled()), [])
  let none = @benny.config_findings(@benny.parse_yaml("schema_version: 2"))
  assert_true(none.iter().any(f => f.at == "schema_version"))
  assert_true(none.iter().any(f => f.at == "control.feature_map_path"))
}

///|
test "token_lines names the line of a token-shaped value, never a bare prefix" {
  let text = "a: 1\ntoken: \"xoxb-1234567890-abcdef\"\nenv: BENNY_SLACK_BOT_TOKEN\nnote: xoxb- is Slack's\nkey: ghp_abcdefghijklmnop\nid: task-sk-12345678901"
  assert_eq(@benny.token_lines(text), [2, 5])
}

///|
test "routing_findings flags placeholders, a ping default not off and a fallback" {
  let example = @benny.pack_file(
    "skills/triage-issue-reports/references/routing.example.md",
  ).unwrap()
  let found = @benny.routing_findings(example)
  assert_true(found.iter().any(f => f.at == "routes.0.match.product_areas.0"))
  assert_false(found.iter().any(f => f.at == "ping_policy.default"))
  let clean = example.replace_all(old="-placeholder", new="")
  assert_eq(@benny.routing_findings(clean), [])
  let loud = clean
    .replace_all(old="default: \"off\"", new="default: \"on\"")
    .replace_all(old="destination: \"\"", new="destination: \"triage-all\"")
  let at = @benny.routing_findings(loud).map(f => f.at)
  assert_eq(at, ["ping_policy.default", "fallback.destination"])
  let none = Some(@benny.routing_findings("# no yaml")) catch { _ => None }
  assert_eq(none, None)
}

///|
test "coords freeze thread_ts, else ts, and refuse another channel or no ts" {
  let config = filled()
  let t = fn(s : String) raise { @json.parse(s) }
  assert_eq(
    @benny.coords(
      t(
        "{\"source_channel_id\": \"C0SOURCE\", \"ts\": \"2.0\", \"thread_ts\": \"1.0\"}",
      ),
      config,
    ),
    ("C0SOURCE", "1.0"),
  )
  assert_eq(
    @benny.coords(t("{\"channel\": \"C0SOURCE\", \"ts\": \"2.0\"}"), config),
    ("C0SOURCE", "2.0"),
  )
  let other = Some(
    @benny.coords(t("{\"channel\": \"C0OTHER\", \"ts\": \"2.0\"}"), config),
  ) catch {
    _ => None
  }
  assert_eq(other, None)
  let empty = Some(
    @benny.coords(t("{\"channel\": \"C0SOURCE\", \"thread_ts\": \"\"}"), config),
  ) catch {
    _ => None
  }
  assert_eq(empty, None)
}

///|
test "marker renders the configured string and refuses a tracker on other" {
  let config = filled()
  assert_eq(@benny.marker(config, "other", ""), "[benny:other]")
  assert_eq(
    @benny.marker(config, "bug", "https://linear.app/acme/issue/A-1"),
    "[benny:bug] tracker=https://linear.app/acme/issue/A-1",
  )
  for
    bad in [
      ("other", "https://x.test/1"),
      ("bug", "not a url"),
      ("feature", ""),
    ] {
    let r = Some(@benny.marker(config, bad.0, bad.1)) catch { _ => None }
    assert_eq(r, None, msg=bad.0)
  }
}

///|
/// A Slack message as an export holds it.
fn msg(user : String, ts : String, thread : String, text : String) -> Json {
  { "user": user, "ts": ts, "thread_ts": thread, "text": text }
}

///|
test "verdict trusts one marker from the triage identity under the thread only" {
  let config = filled()
  let root = msg("U0REPORTER", "1.0", "1.0", "the export button does nothing")
  let verdict = msg(
    "U0TRIAGE", "1.5", "1.0", "Filed it.\n[benny:bug] tracker=https://linear.app/acme/issue/A-1",
  )
  let v = @benny.verdict({ "messages": [root, verdict] }, config, "1.0")
  assert_eq(v.verdict, "bug")
  assert_eq(v.tracker, "https://linear.app/acme/issue/A-1")
  assert_true(v.go)
  assert_eq(v.message_ts, "1.5")
  // someone else's marker is never trusted
  let spoof = msg("U0SOMEONE", "1.6", "1.0", "[benny:performance]")
  let v = @benny.verdict(Json::array([root, spoof]), config, "1.0")
  assert_eq((v.verdict, v.go, v.untrusted_markers), ("none", false, 1))
  // two markers conflict, and stop the run
  let second = msg("U0TRIAGE", "1.7", "1.0", "[benny:other]")
  let v = @benny.verdict(Json::array([root, verdict, second]), config, "1.0")
  assert_eq((v.verdict, v.go, v.marker_replies), ("conflict", false, 2))
  // a marker at the root is no reply, and counts as a root post
  let at_root = msg("U0TRIAGE", "3.0", "", "[benny:bug]")
  let v = @benny.verdict(Json::array([root, at_root]), config, "1.0")
  assert_eq((v.verdict, v.root_posts), ("none", 1))
  assert_eq(@benny.verdict(Json::array([root]), config, "1.0").verdict, "none")
}

///|
test "enable_pstack keeps comments and other settings, and changes only the one key" {
  let fresh = @benny.enable_pstack("")
  assert_true(fresh.changed)
  assert_eq(
    @benny.lookup(@benny.strict(fresh.after), "plugins.pstack.enabled"),
    Some(Json::boolean(true)),
  )
  let jsonc =
    #|{
    #|  // editor settings
    #|  "editor.tabSize": 2,
    #|  "plugins": {
    #|    "other": { "enabled": true }, /* keep */
    #|    "pstack": { "enabled": false, "extra": 1 },
    #|  },
    #|}
  let merged = @benny.enable_pstack(jsonc)
  assert_eq(
    merged.after,
    jsonc.replace(old="\"enabled\": false", new="\"enabled\": true"),
  )
  // run again, it changes nothing
  assert_false(@benny.enable_pstack(merged.after).changed)
  let no_plugins = @benny.enable_pstack("{ \"a\": 1 } // end\n")
  assert_eq(
    no_plugins.after,
    "{\n\t\"plugins\": { \"pstack\": { \"enabled\": true } }, \"a\": 1 } // end\n",
  )
  let no_pstack = @benny.enable_pstack("{\"plugins\": {}}")
  assert_eq(
    no_pstack.after,
    "{\"plugins\": { \"pstack\": { \"enabled\": true }}}",
  )
  for
    bad in [
      "[1]", "{\"plugins\": true}", "{\"plugins\": {\"pstack\": 1}}", "{ /* open",
    ] {
    let r = Some(@benny.enable_pstack(bad)) catch { _ => None }
    assert_eq(r, None, msg=bad)
  }
}

///|
test "prompt fills the config path and source channel, and refuses a path outside" {
  let config = filled()
  let p = @benny.prompt("triage", config, ".cursor/benny/configuration.yaml")
  assert_true(p.contains("\n.cursor/benny/configuration.yaml\n"))
  assert_true(p.contains("\"source_channel_id\": \"C0SOURCE\""))
  assert_true(p.contains("{{SLACK_MESSAGE_TS}}"))
  assert_false(p.contains("{{BENNY_CONFIG_PATH}}"))
  assert_true(
    @benny.prompt("reproduce", config, "c.yaml").contains(
      "skills/reproduce-and-fix-issues/SKILL.md",
    ),
  )
  for
    bad in [
      ("triage", "/abs/c.yaml"),
      ("triage", "~/c.yaml"),
      ("fix", "c.yaml"),
    ] {
    let r = Some(@benny.prompt(bad.0, config, bad.1)) catch { _ => None }
    assert_eq(r, None, msg=bad.1)
  }
}

///|
test "the pack carries every Benny file, and compare names each one's state" {
  let pack = @benny.pack()
  assert_eq(pack.length(), 12)
  assert_true(pack.iter().any(f => f.0 == "FOR_AGENTS.md"))
  let states = @benny.compare(pack, path => {
    if path == "FOR_AGENTS.md" {
      Some("edited")
    } else if path == "README.md" {
      @benny.pack_file("README.md")
    } else {
      None
    }
  })
  assert_eq(states.filter(c => c.state == "differing").length(), 1)
  assert_eq(states.filter(c => c.state == "identical").length(), 1)
  assert_eq(states.filter(c => c.state == "new").length(), 10)
}

///|
test "expired keeps what is inside the retention window, oldest first" {
  let hour = 3600000L
  let now = 100L * hour
  let entries : Array[@benny.Entry] = [
    { name: "new", mtime_ms: now - hour, },
    { name: "old", mtime_ms: now - 30L * hour, },
    { name: "older", mtime_ms: now - 50L * hour, },
  ]
  assert_eq(@benny.expired(entries, now, 24L).map(e => e.name), ["older", "old"])
  assert_true(@benny.is_capture("evidence/run.MP4"))
  assert_false(@benny.is_capture("src/icon.png"))
}
