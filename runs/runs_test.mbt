///|
test "a findings file is read, and a bad entry named" {
  let ok = @runs.findings(
    @json.parse(
      "{\"findings\":[{\"title\":\"t\",\"worktree\":\"/w\",\"command\":\"false\",\"output\":\"x\"}]}",
    ),
  )
  guard ok is Ok([f]) else { fail("not one finding") }
  assert_eq(
    (f.title, f.worktree, f.command, f.reported),
    ("t", "/w", "false", "x"),
  )
  guard @runs.findings(@json.parse("[{\"command\":\"x\"}]")) is Err(why) else {
    fail("a finding without a worktree was read")
  }
  assert_true(why.contains("entries 0"))
  assert_true(@runs.same("a  \nb\n\n", "a\nb"))
}

///|
test "two snapshots of a tree are compared" {
  let d = @runs.tree_diff([("a", "1"), ("b", "2")], [
    ("a", "1"),
    ("b", "3"),
    ("c", "4"),
  ])
  assert_eq((d.changed, d.added, d.removed), (["b"], ["c"], []))
  assert_false(d.none())
  assert_true(@runs.tree_diff([("a", "1")], [("a", "1")]).none())
  assert_eq(@runs.tail("abc"), "abc")
}
