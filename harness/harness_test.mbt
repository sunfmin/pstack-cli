///|
test "each harness is named once and parses back" {
  let names = @harness.Harness::all().map(h => h.name())
  assert_eq(names, [
    "cursor", "claude-code", "pi", "codex", "opencode", "antigravity",
  ])
  for h in @harness.Harness::all() {
    assert_eq(@harness.Harness::parse(h.name()), Some(h))
  }
  assert_eq(@harness.Harness::parse("vim"), None)
}

///|
test "settings and skill folders are where setup-pstack and poteto-mode put them" {
  assert_eq(
    @harness.Harness::Cursor.settings("/h"),
    "/h/.cursor/rules/pstack-models.mdc",
  )
  assert_eq(
    @harness.Harness::ClaudeCode.settings("/h"),
    "/h/.claude/rules/pstack-models.md",
  )
  assert_eq(
    @harness.Harness::Codex.settings("/h"),
    "/h/.agents/pstack-models.md",
  )
  assert_eq(@harness.project_folders(), [
    ".cursor/skills", ".claude/skills", ".pi/skills", ".agents/skills",
  ])
  assert_true(
    @harness.in_plugin_cache("/h/.claude/plugins/cache/m/p/1/skills/x"),
  )
  assert_eq(@harness.Harness::ClaudeCode.transcripts("/h", "/w/p"), [
    "/h/.claude/projects/-w-p",
  ])
}
