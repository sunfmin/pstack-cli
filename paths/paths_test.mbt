///|
test "a glob matches as a shell's globstar does" {
  assert_true(@paths.matches("src/**/*.{ts,tsx}", "src/a/b/c.tsx"))
  assert_true(@paths.matches("src/**/*.{ts,tsx}", "src/c.ts"))
  assert_false(@paths.matches("src/**/*.{ts,tsx}", "lib/c.ts"))
  assert_false(@paths.matches("src/*.ts", "src/a/c.ts"))
  assert_true(@paths.matches("*.md", "docs/a.md"))
  assert_true(@paths.matches("./skills/**/SKILL.md", "skills/x/SKILL.md"))
  assert_eq(@paths.stem("src/**/*.ts"), "src")
  assert_eq(@paths.stem("*.md"), "")
  assert_eq(@paths.stem("docs/a.md"), "docs")
}
