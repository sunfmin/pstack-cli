///|
/// The text upstream carries at `path`.
fn upstream(path : String) -> String {
  @catalog.file(path).unwrap().text().unwrap()
}

///|
test "upstream's own feature map example has the verify shape" {
  let dir = "skills/create-verification-skill/references/feature-map-example/"
  let files = [
    ("create-note.md", upstream(dir + "create-note.md")),
    ("search.md", upstream(dir + "search.md")),
  ]
  assert_eq(@skillcheck.verify_map(upstream(dir + "README.md"), files), [])
  // a file not indexed, a dead entry, a twice-indexed one, a bad shape
  let readme = "- [A](./a.md)\n- [A](./a.md)\n- [Gone](./gone.md)\n"
  let found = @skillcheck.verify_map(readme, [
    ("a.md", "# A\n\nWhat it does.\n\n## Sub-features\n"),
    ("b.md", upstream(dir + "search.md")),
  ])
  let said = found.map(f => "\{f.file}: \{f.finding}")
  assert_true(
    said.iter().any(s => s.contains("indexed twice")),
    msg=said.join("\n"),
  )
  assert_true(said.iter().any(s => s.contains("dead")))
  assert_true(
    said.iter().any(s => s.has_prefix("b.md: the feature file is missing")),
  )
  assert_true(said.iter().any(s => s.has_prefix("a.md: its H2s are")))
}

///|
test "the Benny template is incomplete, its fictional example is complete" {
  let text = upstream(
    "automations/benny/skills/reproduce-and-fix-issues/references/feature-map.example.md",
  )
  let found = @skillcheck.benny_map("map.md", text)
  assert_true(
    found.iter().any(f => f.finding.contains("`<feature name>`")),
    msg=found.map(f => f.finding).join("\n"),
  )
  let example = text[text.find("## Fictional example").unwrap():].to_owned()
  let found = @skillcheck.benny_map("map.md", example)
  assert_eq(found, [])
  let brittle = @skillcheck.benny_map(
    "m.md", "### Save\n\n#### Stable selectors\n\n- `div:nth-child(3)`\n",
  )
  assert_true(brittle.iter().any(f => f.finding.contains("DOM position")))
  assert_eq(@skillcheck.benny_map("m.md", "# Empty\n").length(), 1)
}

///|
test "frontmatter: name, one-scalar description, links and the mode default" {
  let ok = "---\nname: jay-mode\ndescription: >\n  Work in Jay's style.\n  Use for /jay-mode.\ndisable-model-invocation: true\n---\nSee [the ref](references/a.md) and [x](https://x.y).\n"
  assert_eq(checked("jay-mode", ok, p => p == "references/a.md"), [])
  let bad = "---\nname: jay-mode\ndescription:\n  - a\n  - b\n---\n[gone](../other/SKILL.md)\n"
  let found = checked("jay-mode", bad, _ => false).map(f => f.finding)
  assert_eq(found, [
    "`description` is not one YAML scalar", "a `-mode` skill without `disable-model-invocation`",
    "the link `../other/SKILL.md` resolves to nothing",
  ])
  assert_eq(checked("x", "# no front\n", _ => true).map(f => f.finding), [
    "no YAML frontmatter: the skill never registers",
  ])
}

///|
test "placeholders, helpers, verifiers, the sync commit and evidence" {
  assert_eq(
    @skillcheck.placeholders(
      "Launch with <command>. TODO: doctor.<br>\n`run <x>`\n```\n<y>\n```\n",
      in_code=false,
    ),
    ["<command>", "TODO"],
  )
  let found = @skillcheck.helpers("Run `scripts/up.sh`.", [
    ("scripts/up.sh", false),
    ("scripts/down.sh", true),
  ])
  assert_eq(found.map(f => f.finding), [
    "the helper is not executable", "SKILL.md never shows how to run `down.sh`",
  ])
  assert_eq(
    @skillcheck.verifiers_in("Run TLC on the TLA+ spec, then lean on Kani."),
    ["tlc", "tla+", "lean", "kani"],
  )
  assert_eq(
    @skillcheck.sync_commit("## Coverage\n- a.rs\nSync commit: 3a9f1c2d\n"),
    Some("3a9f1c2d"),
  )
  assert_eq(@skillcheck.formal("## Coverage\n", Some("3a9f1c2d"), Some(true)), [])
  assert_eq(@skillcheck.formal("nothing", None, None).length(), 2)
  assert_true(@skillcheck.glob("candidate-*", "candidate-2"))
  assert_false(@skillcheck.glob("*.png", "shot.png.txt"))
  assert_eq(
    @skillcheck.evidence([("shots/a.png", 10L), ("log.txt", 0L)], [
      "*.png", "*.mp4",
    ]).map(f => f.file),
    ["log.txt", "*.mp4"],
  )
}

///|
/// `check` of SKILL.md's `text`, its frontmatter and links read from it.
fn checked(
  name : String,
  text : String,
  exists : (String) -> Bool,
) -> Array[@skillcheck.Finding] {
  @skillcheck.check(
    name,
    @skillcheck.front(text),
    @skillcheck.links(text),
    exists,
  )
}
