///|
test "a planned command names each skill that needs it once" {
  for p in @audit.planned_commands() {
    let (command, skills) = p
    for i, s in skills {
      assert_eq(skills.search(s), Some(i), msg="\{command}: \{s} twice")
    }
  }
}
