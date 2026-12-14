///|
/// The pinned example configuration with every required choice filled, its
/// artifact directory `artifacts`.
fn benny_config(artifacts : String) -> String {
  @benny.pack_file("templates/configuration.example.yaml")
  .unwrap()
  .replace_all(old="SOURCE_CHANNEL_ID", new="C0SOURCE")
  .replace_all(old="TRIAGE_IDENTITY_USER_ID", new="U0TRIAGE")
  .replace_all(old="configured-", new="cursor-")
  .replace_all(old="example-org/example-repo", new="acme/app")
  .replace_all(old="-placeholder", new="")
  .replace_all(old="choose-an-available-public-model-slug", new="model-a")
  .replace_all(old="/tmp/benny-artifacts", new=artifacts)
}

///|
/// A target repository holding a filled configuration and its feature map
/// under `.cursor/benny/`, committed on `main`; its path.
async fn benny_repo(
  scratch : Scratch,
  artifacts~ : String = "/tmp/pstack-benny-none",
) -> String {
  let dir = scratch.dir("pstack-benny-")
  let repo = "\{dir}/repo"
  put("\{repo}/.cursor/benny/configuration.yaml", benny_config(artifacts))
  put("\{repo}/.cursor/benny/feature-map.md", "# Features\n")
  let _ = sh(repo, "git init -q -b main && git add -A && git commit -qm config")
  repo
}

///|
/// The exit code and answer of the real binary run with `args`, HOME a
/// fixture and PATH holding nothing.
async fn benny_run(
  scratch : Scratch,
  args : Array[String],
  home? : String,
) -> (Int32, Map[String, Json]) {
  let home = match home {
    Some(h) => h
    None => scratch.dir("pstack-benny-home-")
  }
  let (code, out, err) = run_isolated(args, home)
  assert_eq(err, "")
  (code, answer_of(out))
}

///|
async test "benny config init copies the examples once, and config check names each fault until filled" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let target = scratch.dir("pstack-benny-init-")
  let init = ["benny", "config", "init", "--target", target, "--with-routing"]
  let (code, a) = benny_run(scratch, init)
  assert_eq(code, 0)
  assert_eq(a.get("written"), Some(Json::boolean(false)))
  assert_false(@fs.exists("\{target}/.cursor/benny/configuration.yaml"))
  let (code, a) = benny_run(scratch, init + ["--write"])
  assert_eq(code, 0)
  let config = "\{target}/.cursor/benny/configuration.yaml"
  assert_eq(
    @fs.read_text(config),
    @benny.pack_file("templates/configuration.example.yaml").unwrap(),
  )
  assert_true(@fs.exists("\{target}/.cursor/benny/routing.md"))
  guard a.get("undo") is Some(Array([String(undo)])) else { fail("no undo") }
  // a second run keeps what is there
  @fs.write_text(config, "schema_version: 1\n")
  let (_, again) = benny_run(scratch, init + ["--write"])
  assert_eq(again.get("written"), Some(Json::boolean(false)))
  assert_eq(@fs.read_text(config), "schema_version: 1\n")
  // the example, unfilled, is named key by key
  @fs.write_text(
    config,
    @benny.pack_file("templates/configuration.example.yaml").unwrap(),
  )
  let check = [
    "benny", "config", "check", "--config", config, "--target", target,
  ]
  let (code, a) = benny_run(scratch, check)
  assert_eq(code, 0)
  assert_eq(a.get("ok"), Some(Json::boolean(false)))
  let found = a.get("findings").unwrap().stringify()
  assert_true(found.contains("slack.source_channel_id"), msg=found)
  assert_true(found.contains("tracker.adapter_skill_name"), msg=found)
  // filled, with its feature map there, it passes; a token in it does not
  @fs.write_text(config, benny_config("/tmp/benny-artifacts"))
  let (_, a) = benny_run(scratch, check)
  assert_eq(a.get("findings"), Some(Json::array([])))
  assert_eq(a.get("ok"), Some(Json::boolean(true)))
  @fs.write_text(
    config,
    benny_config("/tmp/benny-artifacts") +
    "secret: xoxb-1234567890-abcdefghij\n",
  )
  let (_, a) = benny_run(scratch, check)
  let found = a.get("findings").unwrap().stringify()
  assert_true(found.contains("token-shaped"), msg=found)
  assert_false(found.contains("xoxb-1234567890"), msg=found)
  // the routing example is named until its placeholders are replaced
  let routing = "\{target}/.cursor/benny/routing.md"
  let (_, a) = benny_run(scratch, [
    "benny", "config", "check", "--routing", routing,
  ])
  assert_eq(a.get("ok"), Some(Json::boolean(false)))
  // the undo line, run by a shell, removes what init made
  let _ = sh(target, undo)
  assert_false(@fs.exists("\{target}/.cursor/benny/feature-map.md"))
}

///|
async test "benny config refuses a missing file (not_found), bad YAML and a dir inside the pack (bad_input)" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let target = scratch.dir("pstack-benny-bad-")
  let (code, a) = benny_run(scratch, [
    "benny",
    "config",
    "check",
    "--config",
    "\{target}/none.yaml",
  ])
  assert_eq(code, 6)
  assert_true(a.get("faults").unwrap().stringify().contains("not_found"))
  put("\{target}/bad.yaml", "a:\n\tb: 1\n")
  let (code, _) = benny_run(scratch, [
    "benny",
    "config",
    "check",
    "--config",
    "\{target}/bad.yaml",
  ])
  assert_eq(code, 3)
  let (code, _) = benny_run(scratch, [
    "benny", "config", "init", "--target", target, "--dir", ".cursor/automations/benny/mine",
  ])
  assert_eq(code, 3)
  let (code, _) = benny_run(scratch, ["benny", "config", "check"])
  assert_eq(code, 2)
  let (code, _) = benny_run(scratch, ["benny", "config", "--config", "x"])
  assert_eq(code, 2)
}

///|
async test "benny coords, marker and verdict keep the marker contract" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-benny-verdict-")
  let config = "\{dir}/configuration.yaml"
  put(config, benny_config("/tmp/benny-artifacts"))
  put(
    "\{dir}/trigger.json",
    "{\"source_channel_id\": \"C0SOURCE\", \"ts\": \"1.0\", \"thread_ts\": \"\"}",
  )
  let (code, a) = benny_run(scratch, [
    "benny",
    "coords",
    "--trigger",
    "\{dir}/trigger.json",
    "--config",
    config,
  ])
  assert_eq(code, 0)
  assert_eq(a.get("source_thread_ts"), Some(Json::string("1.0")))
  put("\{dir}/other.json", "{\"channel\": \"C0ELSE\", \"ts\": \"1.0\"}")
  let (code, _) = benny_run(scratch, [
    "benny",
    "coords",
    "--trigger",
    "\{dir}/other.json",
    "--config",
    config,
  ])
  assert_eq(code, 3)
  let (code, a) = benny_run(scratch, [
    "benny", "marker", "--config", config, "--kind", "bug", "--tracker", "https://linear.app/acme/issue/A-1",
  ])
  assert_eq(code, 0)
  guard a.get("marker") is Some(String(marker)) else { fail("no marker") }
  assert_eq(marker, "[benny:bug] tracker=https://linear.app/acme/issue/A-1")
  let (code, _) = benny_run(scratch, [
    "benny", "marker", "--config", config, "--kind", "other", "--tracker", "https://x.test/1",
  ])
  assert_eq(code, 3)
  let (code, _) = benny_run(scratch, [
    "benny", "marker", "--config", config, "--kind", "feature",
  ])
  assert_eq(code, 3)
  // the marker it renders is the one verdict trusts, from the triage identity only
  let thread = Json::object({
    "messages": Json::array([
      {
        "user": "U0REPORTER",
        "ts": "1.0",
        "thread_ts": "1.0",
        "text": "export fails",
      },
      {
        "user": "U0SOMEONE",
        "ts": "1.2",
        "thread_ts": "1.0",
        "text": "[benny:other]",
      },
      {
        "user": "U0TRIAGE",
        "ts": "1.5",
        "thread_ts": "1.0",
        "text": "Filed.\n\{marker}",
      },
    ]),
  })
  put("\{dir}/thread.json", thread.stringify())
  let verdict = [
    "benny",
    "verdict",
    "--thread",
    "\{dir}/thread.json",
    "--config",
    config,
    "--thread-ts",
    "1.0",
  ]
  let (code, a) = benny_run(scratch, verdict)
  assert_eq(code, 0)
  assert_eq(a.get("verdict"), Some(Json::string("bug")))
  assert_eq(a.get("go"), Some(Json::boolean(true)))
  assert_eq(
    a.get("tracker"),
    Some(Json::string("https://linear.app/acme/issue/A-1")),
  )
  assert_eq(a.get("untrusted_markers"), Some(Json::number(1.0)))
  assert_eq(a.get("root_posts"), Some(Json::number(0.0)))
  put("\{dir}/thread.json", "{\"replies\": []}")
  let (code, _) = benny_run(scratch, verdict)
  assert_eq(code, 3)
  let (code, _) = benny_run(scratch, verdict[:6].to_owned())
  assert_eq(code, 2)
}

///|
async test "benny pack sync copies only new files with --write, keeping local edits and destination-only files" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let target = scratch.dir("pstack-benny-pack-")
  let dest = "\{target}/.cursor/automations/benny"
  put("\{dest}/README.md", "edited locally\n")
  put("\{dest}/notes/mine.md", "mine\n")
  let sync = ["benny", "pack", "sync", "--target", target]
  let (code, a) = benny_run(scratch, sync)
  assert_eq(code, 0)
  assert_eq(a.get("complete"), Some(Json::boolean(false)))
  assert_eq(
    a.get("destination_only"),
    Some(Json::array([Json::string("notes/mine.md")])),
  )
  let files = a.get("files").unwrap().stringify()
  assert_true(
    files.contains("{\"path\":\"README.md\",\"state\":\"differing\"}"),
    msg=files,
  )
  assert_false(@fs.exists("\{dest}/FOR_AGENTS.md"))
  let (_, a) = benny_run(scratch, sync + ["--write"])
  assert_eq(a.get("written"), Some(Json::boolean(true)))
  assert_eq(@fs.read_text("\{dest}/README.md"), "edited locally\n")
  assert_eq(@fs.read_text("\{dest}/notes/mine.md"), "mine\n")
  assert_eq(
    @fs.read_text("\{dest}/skills/setup-benny/SKILL.md"),
    @benny.pack_file("skills/setup-benny/SKILL.md").unwrap(),
  )
  guard a.get("undo") is Some(Array([String(undo)])) else { fail("no undo") }
  let (_, a) = benny_run(scratch, sync)
  assert_eq(a.get("complete"), Some(Json::boolean(true)))
  assert_eq(a.get("undo"), Some(Json::null()))
  let _ = sh(target, undo)
  assert_false(@fs.exists("\{dest}/FOR_AGENTS.md"))
  assert_true(@fs.exists("\{dest}/README.md"))
  let (code, _) = benny_run(scratch, ["benny", "pack", "sync"])
  assert_eq(code, 2)
}

///|
async test "benny settings enable merges into JSONC, keeping comments, and its undo writes it back" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let target = scratch.dir("pstack-benny-settings-")
  let path = "\{target}/.cursor/settings.json"
  let before =
    #|{
    #|  // the team's
    #|  "editor.tabSize": 2,
    #|  "plugins": { "other": { "enabled": true }, },
    #|}
  put(path, before)
  let enable = ["benny", "settings", "enable", "--target", target]
  let (code, a) = benny_run(scratch, enable)
  assert_eq(code, 0)
  assert_eq(a.get("changed"), Some(Json::boolean(true)))
  assert_eq(@fs.read_text(path), before)
  let (_, a) = benny_run(scratch, enable + ["--write"])
  let after = @fs.read_text(path)
  assert_true(after.contains("// the team's"), msg=after)
  assert_true(after.contains("\"pstack\": { \"enabled\": true }"), msg=after)
  guard a.get("undo") is Some(Array([String(undo)])) else { fail("no undo") }
  let (_, again) = benny_run(scratch, enable + ["--write"])
  assert_eq(again.get("changed"), Some(Json::boolean(false)))
  let _ = sh(target, undo)
  assert_eq(@fs.read_text(path), before)
  // made where missing; refused where plugins is no object
  let fresh = scratch.dir("pstack-benny-settings-")
  let (code, _) = benny_run(scratch, [
    "benny", "settings", "enable", "--target", fresh, "--write",
  ])
  assert_eq(code, 0)
  assert_true(
    @fs.read_text("\{fresh}/.cursor/settings.json").contains(
      "\"enabled\": true",
    ),
  )
  put(path, "{\"plugins\": []}")
  let (code, _) = benny_run(scratch, enable + ["--write"])
  assert_eq(code, 3)
  assert_eq(@fs.read_text(path), "{\"plugins\": []}")
}

///|
async test "benny prompt render fills the config path and channel, and refuses a path outside the repo" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-benny-prompt-")
  let config = "\{dir}/configuration.yaml"
  put(config, benny_config("/tmp/benny-artifacts"))
  let (code, a) = benny_run(scratch, [
    "benny", "prompt", "render", "--config", config, "--kind", "reproduce", "--config-path",
    ".cursor/benny/configuration.yaml",
  ])
  assert_eq(code, 0)
  guard a.get("prompt") is Some(String(prompt)) else { fail("no prompt") }
  assert_true(
    prompt.contains("\n.cursor/benny/configuration.yaml\n"),
    msg=prompt,
  )
  assert_true(
    prompt.contains("\"source_channel_id\": \"C0SOURCE\""),
    msg=prompt,
  )
  assert_true(prompt.contains("reproduce-and-fix-issues/SKILL.md"), msg=prompt)
  let (code, _) = benny_run(scratch, [
    "benny", "prompt", "render", "--config", config, "--kind", "triage",
  ])
  assert_eq(code, 3)
  let (code, _) = benny_run(scratch, [
    "benny", "prompt", "render", "--config", config, "--kind", "x",
  ])
  assert_eq(code, 3)
}

///|
async test "benny committed checks each file the automation reads on the branch; no git is missing_tool" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = benny_repo(scratch)
  let home = scratch.dir("pstack-benny-home-")
  let config = ".cursor/benny/configuration.yaml"
  let args = [
    "benny", "committed", "--target", repo, "--branch", "main", "--config", config,
  ]
  // settings and pack missing: not ok
  let (code, out, err) = run_with_path(args, home, bin_with(scratch, ["git"]))
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("ok"), Some(Json::boolean(false)))
  assert_true(
    out.contains(
      "{\"path\":\".cursor/benny/feature-map.md\",\"committed\":true,\"clean\":true}",
    ),
    msg=out,
  )
  let (code, _, _) = run_with_path(
    ["benny", "pack", "sync", "--target", repo, "--write"],
    home,
    bin_with(scratch, ["git"]),
  )
  assert_eq(code, 0)
  let _ = run_with_path(
    ["benny", "settings", "enable", "--target", repo, "--write"],
    home,
    bin_with(scratch, ["git"]),
  )
  let _ = sh(repo, "git add -A && git commit -qm pack")
  let (_, out, _) = run_with_path(args, home, bin_with(scratch, ["git"]))
  assert_eq(answer_of(out).get("ok"), Some(Json::boolean(true)), msg=out)
  // an edit since the commit is not clean
  put("\{repo}/.cursor/benny/feature-map.md", "# Features\nedited\n")
  let (_, out, _) = run_with_path(args, home, bin_with(scratch, ["git"]))
  assert_eq(answer_of(out).get("ok"), Some(Json::boolean(false)), msg=out)
  let (code, _, _) = run_with_path(
    [
      "benny", "committed", "--target", repo, "--branch", "nope", "--config", config,
    ],
    home,
    bin_with(scratch, ["git"]),
  )
  assert_eq(code, 6)
  let (code, out, _) = run_isolated(args, home)
  assert_eq(code, 7)
  assert_true(out.contains("missing_tool"), msg=out)
}

///|
async test "benny artifacts prune names expired captures, removes them only with --write, and refuses the repo" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let artifacts = scratch.dir("pstack-benny-artifacts-")
  let repo = benny_repo(scratch, artifacts~)
  put("\{artifacts}/old/recording.mp4", "x")
  put("\{artifacts}/new.png", "x")
  let _ = sh(artifacts, "touch -t 202001010000 old old/recording.mp4")
  let config = "\{repo}/.cursor/benny/configuration.yaml"
  let prune = [
    "benny", "artifacts", "prune", "--config", config, "--target", repo,
  ]
  let (code, a) = benny_run(scratch, prune)
  assert_eq(code, 0)
  let expired = a.get("expired").unwrap().stringify()
  assert_true(expired.contains("\{artifacts}/old\""), msg=expired)
  assert_false(expired.contains("new.png"), msg=expired)
  assert_eq(a.get("kept"), Some(Json::number(1.0)))
  assert_true(@fs.exists("\{artifacts}/old/recording.mp4"))
  let (_, a) = benny_run(scratch, prune + ["--write"])
  assert_eq(a.get("written"), Some(Json::boolean(true)))
  assert_eq(a.get("undo"), Some(Json::null()))
  assert_false(@fs.exists("\{artifacts}/old"))
  assert_true(@fs.exists("\{artifacts}/new.png"))
  // an artifact directory that is the repository is never pruned
  @fs.write_text(config, benny_config("."))
  let (code, _) = benny_run(scratch, prune + ["--write"])
  assert_eq(code, 3)
  assert_true(@fs.exists(config))
}

///|
async test "benny artifacts check flags a directory inside the repo and a tracked recording" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = benny_repo(scratch, artifacts="/tmp/pstack-benny-outside")
  let home = scratch.dir("pstack-benny-home-")
  let config = "\{repo}/.cursor/benny/configuration.yaml"
  let check = [
    "benny", "artifacts", "check", "--config", config, "--target", repo,
  ]
  let (code, out, _) = run_with_path(check, home, bin_with(scratch, ["git"]))
  assert_eq(code, 0)
  assert_eq(answer_of(out).get("ok"), Some(Json::boolean(true)), msg=out)
  put("\{repo}/evidence/run.webm", "x")
  @fs.write_text(config, benny_config("captures"))
  let _ = sh(repo, "git add evidence/run.webm")
  let (_, out, _) = run_with_path(check, home, bin_with(scratch, ["git"]))
  let a = answer_of(out)
  assert_eq(a.get("ok"), Some(Json::boolean(false)))
  let found = a.get("findings").unwrap().stringify()
  assert_true(found.contains("evidence/run.webm"), msg=found)
  assert_true(found.contains("control.artifact_directory"), msg=found)
  let (code, _, _) = run_isolated(check, home)
  assert_eq(code, 7)
}

///|
async test "fix revisions answers a merged fix's parent and a pull request's merge base; no git is missing_tool" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-fix-")
  let _ = sh(
    dir,
    (
      #|git init -q -b main repo && cd repo &&
      #|echo a > a && git add a && git commit -qm a &&
      #|git checkout -qb fix && echo b > b && git add b && git commit -qm fix &&
      #|git checkout -q main && echo c > c && git add c && git commit -qm c
    ),
  )
  let repo = "\{dir}/repo"
  let rev = async fn(r : String) {
    sh(repo, "git rev-parse \{r}").trim(chars="\n").to_owned()
  }
  let home = scratch.dir("pstack-fix-home-")
  let (code, out, _) = run_with_path(
    ["fix", "revisions", "--repo", repo, "--commit", "fix"],
    home,
    bin_with(scratch, ["git"]),
  )
  assert_eq(code, 0)
  let a = answer_of(out)
  assert_eq(a.get("mode"), Some(Json::string("merged_commit")))
  assert_eq(a.get("baseline"), Some(Json::string(rev("fix^"))))
  assert_eq(a.get("patched"), Some(Json::string(rev("fix"))))
  let (_, out, _) = run_with_path(
    [
      "fix", "revisions", "--repo", repo, "--pr-base", "main", "--pr-head", "fix",
    ],
    home,
    bin_with(scratch, ["git"]),
  )
  let a = answer_of(out)
  assert_eq(a.get("baseline"), Some(Json::string(rev("main~1"))))
  assert_eq(a.get("base"), Some(Json::string(rev("main"))))
  let (code, _, _) = run_with_path(
    ["fix", "revisions", "--repo", repo, "--commit", "main~2"],
    home,
    bin_with(scratch, ["git"]),
  )
  assert_eq(code, 6)
  let (code, _, _) = run_with_path(
    ["fix", "revisions", "--repo", repo, "--commit", rev("main~1")],
    home,
    bin_with(scratch, ["git"]),
  )
  assert_eq(code, 3)
  let (code, _, _) = run_isolated(
    ["fix", "revisions", "--pr-base", "main"],
    home,
  )
  assert_eq(code, 2)
  let (code, _, _) = run_isolated(
    ["fix", "revisions", "--repo", repo, "--commit", "fix"],
    home,
  )
  assert_eq(code, 7)
}
