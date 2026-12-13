///|
test "unslop's tells are found by rule id and line" {
  let text =
    #|# Getting Started With The Tool
    #|
    #|Great question! This crucial tool serves as a bridge — it is not just fast, but safe.
    #|In order to leverage it, it might help, and it could fail. “Quoted” 🚀
    #|```sh
    #|echo crucial — here
    #|```
  let found = @prose.lint(text, ["unslop"], []).map(f => (f.rule, f.line))
  for
    want in [
      ("unslop-17", 1),
      ("unslop-22", 3),
      ("unslop-7", 3),
      ("unslop-8", 3),
      ("unslop-13", 3),
      ("unslop-9", 3),
      ("unslop-23", 4),
      ("unslop-31", 4),
      ("unslop-19", 4),
      ("unslop-18", 4),
      ("unslop-24", 4),
    ] {
    assert_true(found.contains(want), msg=want.0)
  }
  // nothing in the fence, and no list marker read as a dash
  assert_false(found.iter().any(f => f.1 == 6))
  assert_eq(@prose.lint("  - an item\n", ["unslop"], []), [])
}

///|
test "technical-writing finds marks, headings, long sentences, spaces in code and missing paths" {
  let text =
    #|# Guide
    #|### Skipped
    #|# Second
    #|Simply run it; see `docs/none.md` and/or the rest, e.g. this.
    #|Run the build with the flag and then wait for the server to start and then open the page in the browser and check it.
    #|```js
    #|  const a = 1
    #|```
  let found = @prose.lint(text, ["technical-writing"], ["docs/none.md"]).map(f => {
    (f.rule, f.line)
  })
  for
    want in [
      ("tw-heading-skip", 2),
      ("tw-h1", 3),
      ("tw-banned-word", 4),
      ("tw-semicolon", 4),
      ("tw-slash", 4),
      ("tw-latin", 4),
      ("tw-missing-path", 4),
      ("tw-long-instruction", 5),
      ("tw-code-indent", 7),
    ] {
    assert_true(found.contains(want), msg=want.0)
  }
  assert_eq(@prose.path_candidates("see `docs/none.md` and `x`"), [
    "docs/none.md",
  ])
}

///|
test "teach and ketchup count commas, words and boxes" {
  let teach = @prose.lint(
    "TL;DR: it works, mostly, often, sometimes.\n",
    ["teach"],
    [],
  ).map(f => f.rule)
  assert_eq(teach, ["teach-framing", "teach-commas"])
  let many = Array::make(35, "word").join(" ")
  let reply = "Nothing waits.\n\n## Action items\n\n- \{many}\n- Merge it.\n\n```mermaid\nflowchart LR\n  A[one] --> B[two] --> C[three]\n  C --> D --> E --> F --> G[a box with far too many words in its one label]\n```\n"
  let found = @prose.lint(reply, ["ketchup"], []).map(f => (f.rule, f.line))
  assert_eq(found, [
    ("ketchup-item", 5),
    ("ketchup-diagram-boxes", 8),
    ("ketchup-diagram-words", 8),
  ])
}

///|
test "repeats are found across files, and a file with nothing new is named" {
  let a = "Always run the gate before you land.\nKeep each commit small and whole.\n"
  let b = "- Always run the gate before you land\n"
  let (found, stale) = @prose.repeats([("a.md", a), ("b.md", b)])
  assert_eq(found.length(), 1)
  assert_eq(found[0].text, "always run the gate before you land")
  assert_eq(stale, ["b.md"])
}

///|
test "an inventory compares with the one before" {
  let before = @prose.recorded(
    @json.parse(
      "{\"files\":[{\"path\":\"AGENTS.md\",\"bytes\":100}],\"total\":100}",
    ),
  )
  let now : Array[@prose.Sized] = [{ path: "AGENTS.md", bytes: 60L, }]
  let j = @prose.inventory(now, before).stringify()
  assert_true(j.contains("\"delta\":-40"), msg=j)
  assert_true(@prose.agent_facing("sub/CLAUDE.md"))
  assert_true(@prose.agent_facing(".claude/skills/x/SKILL.md"))
  assert_false(@prose.agent_facing("docs/x.md"))
}

///|
test "a phrase is found as whole words after characters past the BMP" {
  assert_true(@prose.finds("🚀🚀🚀 we leverage it", "leverage"))
  assert_false(
    @prose.finds("🚀🚀🚀🚀🚀🚀🚀🚀 releveraged", "leverage"),
  )
  assert_true(@prose.finds("🚀 in order to", "in order to"))
}
