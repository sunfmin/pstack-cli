///|
test "family takes the longest prefix after cursor-, vendor folds Fable into Claude" {
  assert_eq(@models.family("cursor-claude-fable-5-2-high"), "claude-fable")
  assert_eq(@models.family("claude-opus-5-5-high-fast"), "claude")
  assert_eq(@models.family("gpt-6-high"), "gpt")
  assert_eq(@models.vendor("claude-fable-5-2-high"), "claude")
  assert_eq(
    @models.cross_judge(
      ["auto", "claude-fable-5-2-high", "gpt-6"],
      "claude-opus-5-5",
    ),
    Some("gpt-6"),
  )
  assert_eq(@models.cross_judge(["claude-fable-5-2-high"], "claude-x"), None)
}

///|
test "line_of reads a role's line past frontmatter and comments" {
  let text = "---\ndescription: x\n---\n# arena runners: no\narena runners: a-1, b-2\n"
  assert_eq(@models.line_of(text, "arena runners"), Some(["a-1", "b-2"]))
  assert_eq(@models.line_of(text, "swarm workers"), None)
}
