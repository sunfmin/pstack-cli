///|
test "iso writes UTC to the second" {
  assert_eq(@clock.iso(0L), "1970-01-01T00:00:00Z")
  // `date -u -r 1779613320 +%Y-%m-%dT%H:%M:%SZ`
  assert_eq(@clock.iso(1779613320_999L), "2026-05-24T09:02:00Z")
  assert_eq(@clock.iso(951782400000L), "2000-02-29T00:00:00Z")
  assert_true(@clock.is_iso("2026-05-24T09:02:00Z"))
  assert_false(@clock.is_iso("2026-05-24 09:02:00Z"))
  assert_false(@clock.is_iso("2026-05-24T09:02:00"))
}

///|
test "iso rounds a time before the epoch down to its second" {
  assert_eq(@clock.iso(-1L), "1969-12-31T23:59:59Z")
  assert_eq(@clock.iso(-1000L), "1969-12-31T23:59:59Z")
}
