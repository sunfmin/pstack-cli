///|
/// A HOME with Claude Code, Codex, Cursor and Pi layouts for the workspace
/// `<root>/w`: Claude Code's settings in the legacy place, Cursor's rule
/// malformed, skills in project and user folders, a pstack skill in Claude
/// Code's plugin cache. Answers the root; HOME is `<root>/h`.
async fn agent_fixture(scratch : Scratch) -> String {
  let root = scratch.dir("pstack-agents-")
  let home = "\{root}/h"
  let ws = "\{root}/w"
  put(
    "\{home}/.agents/pstack-models.md",
    "# defaults: 3\n# budget: medium (high)\ninterrogate reviewers: claude-opus-5-5-high-fast, auto\nhardest tasks: claude-opus-5-5-xhigh-fast\n",
  )
  put(
    "\{home}/.cursor/rules/pstack-models.mdc",
    "---\nalwaysApply: true\n---\n# defaults: 3\nbug-fix claude-opus-5-5-high-fast\n",
  )
  put("\{home}/.claude/projects/\{@recall.claude_slug(ws)}/s.jsonl", "{}\n")
  put("\{home}/.codex/sessions/2026/05/24/rollout-1.jsonl", "{}\n")
  put(
    "\{home}/.codex/skills/priya/priya-mode/SKILL.md",
    "---\nname: priya-mode\ndescription: Priya's style.\ndisable-model-invocation: true\n---\n",
  )
  put("\{home}/.pi/agent/skills/notes/SKILL.md", "---\nname: notes\n---\n")
  put(
    "\{home}/.claude/plugins/cache/cursor-plugins/pstack/1.0.0/skills/recall/SKILL.md",
    "---\nname: recall\ndescription: Recall.\n---\nRun `scripts/find.sh`.\n",
  )
  put(
    "\{home}/.claude/plugins/cache/cursor-plugins/pstack/1.0.0/skills/recall/scripts/find.sh",
    "#!/bin/sh\necho found\n",
  )
  let _ = @process.run("/bin/chmod", [
    "+x",
    "\{home}/.claude/plugins/cache/cursor-plugins/pstack/1.0.0/skills/recall/scripts/find.sh",
  ])
  put(
    "\{ws}/.claude/skills/jay-mode/SKILL.md",
    "---\nname: jay-mode\ndescription: >\n  Work in Jay's style. Use for /jay-mode.\ndisable-model-invocation: true\n---\nSee [prompts](references/prompts.md).\n",
  )
  put("\{ws}/.claude/skills/jay-mode/references/prompts.md", "# Prompts\n")
  put("\{root}/slugs.txt", detected_slugs())
  root
}

///|
/// Every slug the defaults name at every rung, one per line.
fn detected_slugs() -> String {
  let out = StringBuilder()
  for e in ["low", "medium", "high", "xhigh"] {
    out.write_string(
      "claude-opus-5-5-\{e}-fast\nclaude-fable-5-2-\{e}\ngemini-4-neon-\{e}\n",
    )
  }
  out.to_string()
}

///|
/// A field of `out`'s answer, as JSON text.
fn field(out : String, name : String) -> String raise {
  answer_of(out).get(name).map(j => j.stringify()).unwrap_or("")
}

///|
async test "settings show reads each harness's file, Claude Code's legacy one, and the defaults when there is none" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let root = agent_fixture(scratch)
  let home = "\{root}/h"
  let (code, out, err) = run_isolated(["settings", "show"], home)
  assert_eq((code, err), (0, ""))
  assert_eq(field(out, "path"), "\"\{home}/.agents/pstack-models.md\"")
  assert_eq(field(out, "legacy"), "true")
  assert_eq(field(out, "current"), "true")
  assert_eq(
    field(out, "retired"),
    "[\"hardest tasks: claude-opus-5-5-xhigh-fast\"]",
  )
  assert_true(out.contains("\"alias\":true"), msg=out)
  // Cursor's rule: its frontmatter skipped, its role line malformed
  let (code, out, _) = run_isolated(
    ["settings", "show", "--harness", "cursor", "--home", home],
    "/nonexistent",
  )
  assert_eq(code, 0)
  assert_eq(field(out, "malformed"), "[\"bug-fix claude-opus-5-5-high-fast\"]")
  // Pi has no file: every role its default
  let (_, out, _) = run_isolated(
    ["settings", "show", "--harness", "pi"],
    "\{root}/w",
  )
  assert_eq(field(out, "exists"), "false")
  assert_false(out.contains("\"source\":\"file\""), msg=out)
  let (code, out, _) = run_isolated(
    ["settings", "get", "--key", "interrogate reviewers"],
    home,
  )
  assert_eq(code, 0)
  assert_eq(field(out, "entries"), "[\"claude-opus-5-5-high-fast\",\"auto\"]")
  assert_eq(field(out, "source"), "\"file\"")
  let (code, out, _) = run_isolated(["settings", "get", "--key", "nope"], home)
  assert_eq(code, 3)
  assert_true(out.contains("bad_input"), msg=out)
}

///|
async test "settings apply previews, writes once with --write, and its undo puts the file back" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let root = agent_fixture(scratch)
  let home = "\{root}/h"
  let args = [
    "settings",
    "apply",
    "--harness",
    "codex",
    "--detected",
    "\{root}/slugs.txt",
    "--budget",
    "small",
  ]
  let legacy = "\{home}/.agents/pstack-models.md"
  let before = @fs.read_text(legacy)
  let (code, out, err) = run_isolated(args, home)
  assert_eq((code, err), (0, ""))
  assert_eq(field(out, "written"), "false")
  assert_eq(
    field(out, "dropped"),
    "[\"hardest tasks: claude-opus-5-5-xhigh-fast\"]",
  )
  assert_eq(@fs.read_text(legacy), before)
  let (code, out, _) = run_isolated(
    args + ["--set", "swarm workers=inherit-parent", "--write"],
    home,
  )
  assert_eq(code, 0)
  let written = @fs.read_text(legacy)
  assert_true(written.contains("# budget: small (medium)\n"), msg=written)
  assert_true(written.contains("bug-fix: claude-opus-5-5-medium-fast\n"))
  assert_true(written.contains("swarm workers: inherit-parent\n"))
  assert_true(
    written.contains("interrogate reviewers: claude-opus-5-5-low-fast, auto\n"),
    msg=written,
  )
  guard answer_of(out).get("undo") is Some(Array([String(undo)])) else {
    fail(out)
  }
  // the same apply again changes nothing
  let (_, again, _) = run_isolated(
    args + ["--set", "swarm workers=inherit-parent", "--write"],
    home,
  )
  assert_eq(field(again, "changed"), "false")
  let ran = @process.run(
    "/bin/sh",
    ["-c", undo],
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  assert_eq(ran.exit_code, 0)
  assert_eq(@fs.read_text(legacy), before)
  // Claude Code writes its own file, Cursor's frontmatter only in Cursor
  let (code, out, _) = run_isolated(
    ["settings", "apply", "--detected", "\{root}/slugs.txt", "--write"],
    home,
  )
  assert_eq(code, 0)
  let own = @fs.read_text("\{home}/.claude/rules/pstack-models.md")
  assert_true(own.has_prefix("# pstack model configuration."), msg=own)
  guard answer_of(out).get("undo") is Some(Array([String(undo)])) else {
    fail(out)
  }
  assert_true(undo.has_prefix("rm -- "), msg=undo)
}

///|
async test "settings apply refuses a malformed file, an undetected --set and a missing slugs file, writing nothing" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let root = agent_fixture(scratch)
  let home = "\{root}/h"
  let rule = "\{home}/.cursor/rules/pstack-models.mdc"
  let before = @fs.read_text(rule)
  let (code, out, _) = run_isolated(
    [
      "settings",
      "apply",
      "--harness",
      "cursor",
      "--detected",
      "\{root}/slugs.txt",
      "--write",
    ],
    home,
  )
  assert_eq(code, 3)
  assert_true(out.contains("bad_input"), msg=out)
  assert_eq(@fs.read_text(rule), before)
  let (code, out, _) = run_isolated(
    [
      "settings",
      "apply",
      "--detected",
      "\{root}/slugs.txt",
      "--set",
      "bug-fix=gpt-9",
      "--write",
    ],
    home,
  )
  assert_eq(code, 3)
  assert_true(out.contains("gpt-9"), msg=out)
  assert_false(@fs.exists("\{home}/.claude/rules/pstack-models.md"))
  let (code, _, _) = run_isolated(
    ["settings", "apply", "--detected", "\{root}/none.txt"],
    home,
  )
  assert_eq(code, 6)
  let (code, _, _) = run_isolated(["settings", "apply"], home)
  assert_eq(code, 2)
  // a role no detected slug fits is not written
  put("\{root}/few.txt", "claude-opus-5-5-high-fast\n")
  let (code, out, _) = run_isolated(
    ["settings", "apply", "--detected", "\{root}/few.txt", "--write"],
    home,
  )
  assert_eq(code, 3)
  assert_true(out.contains("arena runners"), msg=out)
}

///|
async test "skills find searches every project and user skill folder, with git's date or without git" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let root = agent_fixture(scratch)
  let home = "\{root}/h"
  let ws = "\{root}/w"
  let (code, out, err) = run_isolated(
    ["skills", "find", "--name", "*-mode", "--workspace", ws],
    home,
  )
  assert_eq((code, err), (0, ""))
  guard answer_of(out).get("skills") is Some(Array(found)) else { fail(out) }
  assert_eq(found.map(s => s.stringify()), [
    "{\"name\":\"jay-mode\",\"path\":\"\{ws}/.claude/skills/jay-mode\",\"scope\":\"project\",\"last_commit\":null}",
    "{\"name\":\"priya-mode\",\"path\":\"\{home}/.codex/skills/priya/priya-mode\",\"scope\":\"user\",\"last_commit\":null}",
  ])
  assert_true(field(out, "unchecked").contains("no `git`"), msg=out)
  // with git, a committed skill answers its commit's date
  let _ = sh(
    ws, "git init -q && git add .claude && GIT_COMMITTER_DATE=2026-05-24T09:02:00Z git commit -qm s",
  )
  let (code, out, _) = run_with_path(
    ["skills", "find", "--name", "jay-*", "--workspace", ws],
    home,
    bin_with(scratch, ["git"]),
  )
  assert_eq(code, 0)
  assert_true(out.contains("\"last_commit\":\"2026-05-24T09:02:00"), msg=out)
  assert_eq(field(out, "unchecked"), "[]")
  let (code, _, _) = run_isolated(["skills", "find"], home)
  assert_eq(code, 2)
}

///|
async test "skill check and lint find what a generated skill leaves wrong" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let root = agent_fixture(scratch)
  let ws = "\{root}/w"
  let (code, out, err) = run_isolated(
    ["skill", "check", "--dir", "\{ws}/.claude/skills/jay-mode"],
    root,
  )
  assert_eq((code, err), (0, ""))
  assert_eq(field(out, "findings"), "[]")
  let verify = "\{ws}/.claude/skills/verify-notes"
  put(
    "\{verify}/SKILL.md",
    "---\nname: verify-notes\ndescription: Drive Notes.\n---\n## Launch\n\nRun <command>. Then `scripts/up.sh`.\n",
  )
  put("\{verify}/scripts/up.sh", "#!/bin/sh\n")
  put("\{verify}/scripts/down.sh", "#!/bin/sh\n")
  let (code, out, _) = run_isolated(
    ["skill", "lint", "--dir", verify, "--kind", "verify"],
    root,
  )
  assert_eq(code, 0)
  let said = field(out, "findings")
  assert_true(said.contains("the placeholder `<command>` is left"), msg=said)
  assert_true(said.contains("scripts/up.sh"), msg=said)
  assert_true(said.contains("never shows how to run `down.sh`"), msg=said)
  assert_eq(field(out, "ok"), "false")
  // formal: the sync commit resolves with git, is unchecked without it
  let _ = sh(ws, "git init -q && git commit -q --allow-empty -m s")
  let sha = sh(ws, "git rev-parse HEAD").trim(chars="\n").to_owned()
  let formal = "\{ws}/.claude/skills/check-ledger"
  put(
    "\{formal}/SKILL.md",
    "---\nname: check-ledger\ndescription: Prove the ledger with TLC.\n---\n## Coverage\n\n- ledger.rs\n\nSync commit: \{sha}\n",
  )
  let (code, out, _) = run_with_path(
    ["skill", "lint", "--dir", formal, "--kind", "formal", "--repo", ws],
    root,
    bin_with(scratch, ["git"]),
  )
  assert_eq(code, 0)
  assert_eq(field(out, "findings"), "[]")
  put(
    "\{formal}/SKILL.md",
    "---\nname: check-ledger\ndescription: Prove it.\n---\n## Coverage\n\nSync commit: 0123456789abcdef\n",
  )
  let (_, out, _) = run_with_path(
    ["skill", "lint", "--dir", formal, "--kind", "formal", "--repo", ws],
    root,
    bin_with(scratch, ["git"]),
  )
  assert_true(field(out, "findings").contains("no commit"), msg=out)
  let (_, out, _) = run_isolated(
    ["skill", "lint", "--dir", formal, "--kind", "formal", "--repo", ws],
    root,
  )
  assert_eq(field(out, "findings"), "[]")
  assert_true(field(out, "unchecked").contains("no `git`"), msg=out)
  let (code, out, _) = run_isolated(
    ["skill", "check", "--dir", "\{root}/nothing"],
    root,
  )
  assert_eq(code, 6)
  assert_true(out.contains("not_found"), msg=out)
}

///|
async test "skill locate picks the folder the repo keeps skills in, and finds verify and formal skills" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let root = agent_fixture(scratch)
  let ws = "\{root}/w"
  let (code, out, err) = run_isolated(
    ["skill", "locate", "--workspace", ws, "--harness", "cursor"],
    root,
  )
  assert_eq((code, err), (0, ""))
  assert_eq(field(out, "choice"), "\"\{ws}/.claude/skills\"")
  let (_, out, _) = run_isolated(
    ["skill", "locate", "--workspace", "\{root}/h", "--harness", "pi"],
    root,
  )
  assert_eq(field(out, "choice"), "\"\{root}/h/.pi/skills\"")
  put(
    "\{ws}/.agents/skills/verify-notes/SKILL.md",
    "---\nname: verify-notes\n---\n",
  )
  put("\{ws}/.agents/skills/verify-notes/features/README.md", "# Map\n")
  put(
    "\{ws}/.agents/skills/check-ledger/SKILL.md",
    "---\nname: check-ledger\n---\nRun `scripts/run.sh`.\n## Coverage\nSync commit: 3a9f1c2d\n",
  )
  put("\{ws}/.agents/skills/check-ledger/scripts/run.sh", "apalache-mc check\n")
  let (_, out, _) = run_isolated(
    ["skill", "locate", "--workspace", ws, "--kind", "verify"],
    root,
  )
  assert_eq(
    field(out, "skills"),
    "[{\"path\":\"\{ws}/.agents/skills/verify-notes\",\"feature_map\":true}]",
  )
  let (_, out, _) = run_isolated(
    ["skill", "locate", "--workspace", ws, "--kind", "formal"],
    root,
  )
  assert_eq(
    field(out, "skills"),
    "[{\"path\":\"\{ws}/.agents/skills/check-ledger\",\"verifiers\":[\"apalache\"],\"coverage\":true,\"sync_commit\":\"3a9f1c2d\"}]",
  )
  let (code, _, _) = run_isolated(["skill", "locate"], root)
  assert_eq(code, 2)
}

///|
async test "skill fork never edits a cached skill in place, copies it with --write and never overwrites" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let root = agent_fixture(scratch)
  let home = "\{root}/h"
  let ws = "\{root}/w"
  let args = ["skill", "fork", "--name", "recall", "--workspace", ws]
  let (code, out, err) = run_isolated(args, home)
  assert_eq((code, err), (0, ""))
  assert_eq(field(out, "in_plugin_cache"), "true")
  assert_eq(field(out, "edit_in_place"), "false")
  assert_eq(field(out, "to"), "null")
  let dest = "\{ws}/.claude/skills/recall"
  let (_, out, _) = run_isolated(args + ["--to", "project"], home)
  assert_eq(field(out, "written"), "false")
  assert_false(@fs.exists(dest))
  let (code, out, _) = run_isolated(args + ["--to", "project", "--write"], home)
  assert_eq(code, 0)
  assert_true(@fs.read_text("\{dest}/SKILL.md").contains("name: recall"))
  assert_true(@fs.can_execute("\{dest}/scripts/find.sh"))
  guard answer_of(out).get("undo") is Some(Array([String(undo)])) else {
    fail(out)
  }
  // the project copy is found first now, and editable in place
  let (_, again, _) = run_isolated(args, home)
  assert_eq(field(again, "edit_in_place"), "true")
  let (code, out, _) = run_isolated(
    args + ["--harness", "codex", "--to", "user", "--write"],
    home,
  )
  assert_eq(code, 0, msg=out)
  let (code, out, _) = run_isolated(
    args + ["--harness", "codex", "--to", "user", "--write"],
    home,
  )
  assert_eq(code, 4)
  assert_true(out.contains("conflict"), msg=out)
  let ran = @process.run("/bin/sh", ["-c", undo], accepted_exit_code=_ => true)
  assert_eq(ran.exit_code, 0)
  assert_false(@fs.exists(dest))
  let (code, _, _) = run_isolated(["skill", "fork", "--name", "nope"], home)
  assert_eq(code, 6)
  let (code, _, _) = run_isolated(args + ["--write"], home)
  assert_eq(code, 2)
}

///|
async test "harness detect names each harness whose paths exist for the workspace" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let root = agent_fixture(scratch)
  let (code, out, err) = run_isolated(
    ["harness", "detect", "--workspace", "\{root}/w"],
    "\{root}/h",
  )
  assert_eq((code, err), (0, ""))
  assert_eq(
    field(out, "present"),
    "[\"cursor\",\"claude-code\",\"pi\",\"codex\"]",
  )
  assert_true(
    out.contains(
      "{\"kind\":\"transcripts\",\"path\":\"\{root}/h/.claude/projects/\{@recall.claude_slug("\{root}/w")}\",\"exists\":true,\"shared\":false}",
    ),
    msg=out,
  )
  let (_, out, _) = run_isolated(
    ["harness", "detect", "--workspace", "\{root}/w"],
    "\{root}/empty",
  )
  assert_eq(field(out, "present"), "[\"claude-code\"]")
  let (code, _, _) = run_isolated(["harness", "detect", "--nope"], root)
  assert_eq(code, 2)
}

///|
async test "featuremap check finds a dead entry and a broken feature file; a missing map is not_found" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let root = scratch.dir("pstack-map-")
  let example = "skills/create-verification-skill/references/feature-map-example/"
  for name in ["README.md", "create-note.md", "search.md"] {
    put(
      "\{root}/features/\{name}",
      @catalog.file(example + name).unwrap().text().unwrap(),
    )
  }
  let args = [
    "featuremap",
    "check",
    "--shape",
    "verify",
    "--dir",
    "\{root}/features",
  ]
  let (code, out, err) = run_isolated(args, root)
  assert_eq((code, err), (0, ""))
  assert_eq(field(out, "ok"), "true")
  put("\{root}/features/export.md", "# Export\n\n## Gotchas\n")
  @fs.remove("\{root}/features/search.md")
  let (_, out, _) = run_isolated(args, root)
  let said = field(out, "findings")
  assert_true(said.contains("`search.md` is dead"), msg=said)
  assert_true(said.contains("missing from the README"), msg=said)
  assert_true(said.contains("no paragraph after the title"), msg=said)
  let benny = "automations/benny/skills/reproduce-and-fix-issues/references/feature-map.example.md"
  put("\{root}/map.md", @catalog.file(benny).unwrap().text().unwrap())
  let (code, out, _) = run_isolated(
    ["featuremap", "check", "--shape", "benny", "--map", "\{root}/map.md"],
    root,
  )
  assert_eq(code, 0)
  assert_true(field(out, "findings").contains("<feature name>"), msg=out)
  let (code, _, _) = run_isolated(
    ["featuremap", "check", "--shape", "benny", "--map", "\{root}/gone.md"],
    root,
  )
  assert_eq(code, 6)
  let (code, _, _) = run_isolated(
    ["featuremap", "check", "--shape", "verify"],
    root,
  )
  assert_eq(code, 2)
}

///|
async test "evidence check finds missing and empty evidence and arena's dropouts; a gone location is not_found" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let root = scratch.dir("pstack-ev-")
  put("\{root}/ev/search/results.png", "png")
  put("\{root}/ev/search/results.aria.txt", "")
  let (code, out, err) = run_isolated(
    [
      "evidence",
      "check",
      "--dir",
      "\{root}/ev",
      "--expect",
      "*.png",
      "--expect",
      "*.mp4",
    ],
    root,
  )
  assert_eq((code, err), (0, ""))
  let said = field(out, "findings")
  assert_true(said.contains("search/results.aria.txt"), msg=said)
  assert_true(said.contains("no file matches `*.mp4`"), msg=said)
  assert_false(said.contains("*.png"), msg=said)
  put("\{root}/arena/candidate-1/out.md", "answer")
  @fs.mkdir("\{root}/arena/candidate-2", recursive=true)
  put("\{root}/arena/notes.md", "x")
  let (code, out, _) = run_isolated(
    ["evidence", "check", "--dir", "\{root}/arena", "--each", "candidate-*"],
    root,
  )
  assert_eq(code, 0)
  assert_eq(field(out, "dropouts"), "[\"candidate-2\"]")
  assert_eq(field(out, "ok"), "false")
  let (code, out, _) = run_isolated(
    ["evidence", "check", "--dir", "\{root}/gone"],
    root,
  )
  assert_eq(code, 6)
  assert_true(out.contains("not_found"), msg=out)
  let (code, _, _) = run_isolated(["evidence", "check"], root)
  assert_eq(code, 2)
}
