///|
test "check: a SHA named by prefix counts, a status twice does not" {
  let brief = "Verify 3a9f1c2d.\nsample count: 3\n"
  let ok = @swarm.check(brief, "PASS 3a9f1c2 with sample count: 3")
  assert_eq(ok.faults.length(), 0)
  assert_eq(ok.status, Some("PASS"))
  let two = @swarm.check(brief, "PASS then BLOCKED 3a9f1c2d sample count: 3")
  assert_eq(two.status, None)
  assert_eq(two.faults.length(), 1)
  assert_eq(@swarm.check("x", "PASSING").status, None)
}
