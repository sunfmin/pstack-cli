///|
test "clean keeps a cell one line and quotes a formula, as log.sh does" {
  assert_eq(@decisions.clean("a\tb\nc\rd"), "a b c d")
  assert_eq(@decisions.clean("=SUM(A1)"), "'=SUM(A1)")
  assert_eq(@decisions.clean("+1"), "'+1")
  assert_eq(@decisions.clean("-rf"), "'-rf")
  assert_eq(@decisions.clean("@me"), "'@me")
  assert_eq(@decisions.clean("pixel-diff 0"), "pixel-diff 0")
}

///|
test "append writes the header once, and the same row once" {
  let row = @decisions.row("2026-05-24T09:02:00Z", "frame", "d", "w", "e", "r")
  assert_eq(row, "2026-05-24T09:02:00Z\tframe\td\tw\te\tr\n")
  let first = @decisions.append("", row)
  assert_eq(first.after, @decisions.header + "\n" + row)
  let again = @decisions.append(first.after, row)
  assert_eq(again.added, "")
  let other = @decisions.row(
    "2026-05-24T09:03:00Z", "frame", "d", "w", "e", "r",
  )
  assert_eq(@decisions.append(first.after, other).added, other)
  // a log whose last line lacks its newline gains one first
  assert_eq(@decisions.append("x", other).added, "\n" + other)
}

///|
test "an undo cuts only the tail the append added" {
  let row = @decisions.row("2026-05-24T09:02:00Z", "p", "d", "w", "e", "r")
  let a = @decisions.append("", row)
  let tail = @decisions.tail_id(a.added)
  assert_true(@decisions.may_cut(a.after, 0, tail))
  assert_false(@decisions.may_cut(a.after + "more", 0, tail))
  assert_false(@decisions.may_cut(a.after, 1, tail))
}

///|
test "check finds what log.sh would never write, and splits runs at start rows" {
  let log = [
      @decisions.header, "2026-05-24T09:02:00Z\tframe\td\tw\te\tr", "2026-05-24 09:03\tframe\td\tw\te\tr",
      "2026-05-24T09:04:00Z\tx\t=HYPERLINK()\tw\te\tr", "2026-05-24T09:05:00Z\tonly three\tcells",
      "2026-05-24T10:00:00Z\tstart\trun 2\tpickup\t\topen", "2026-05-24T10:05:00Z\tbuild\td\tw\te\tr",
    ].join("\n") +
    "\n"
  let checked = @decisions.check(log)
  assert_eq(checked.rows, 6)
  assert_eq(checked.findings.iter().map(f => f.line).collect(), [3, 4, 5, 6])
  assert_eq(checked.runs.length(), 2)
  assert_eq(checked.runs[1], {
    first_line: 6,
    last_line: 7,
    first_ts: "2026-05-24T10:00:00Z",
    last_ts: "2026-05-24T10:05:00Z",
    by: "",
  })
  assert_eq(@decisions.check("").rows, 0)
  assert_eq(@decisions.check("nope\n").findings[0].line, 1)
}

///|
test "shell_quote survives a single quote" {
  assert_eq(@decisions.shell_quote("it's"), "'it'\\''s'")
}

///|
test "an evidence cell splits into pointers, each sorted by shape" {
  let kinds = @decisions.pointers(
    "commit 3a9f1c2, scripts/snapshot.sh; baseline/, a.mbt:12, PR #41, https://x.y/z, pixel-diff 0, ABCDEF1",
  ).map(p => p.1.kind())
  assert_eq(kinds, [
    "commit", "path", "path", "file_line", "other", "other", "other", "other",
  ])
  assert_eq(@decisions.pointers(""), [])
  assert_true(@decisions.has_line("a\nb\n", 2))
  assert_false(@decisions.has_line("a\nb\n", 3))
}

///|
test "mine finds a run's stretches by its start evidence, and the rows since" {
  let log = [
      @decisions.header, "2026-05-24T09:00:00Z\tframe\td\tw\te\tr", "2026-05-24T10:00:00Z\tstart\td\tw\tagent a1\tr",
      "2026-05-24T11:00:00Z\tstart\td\tw\tagent b2\tr", "2026-05-24T12:00:00Z\tstart\td\tw\tagent a1\tr",
      "2026-05-24T13:00:00Z\tstart\td\tw\tagent b2\tr",
    ].join("\n") +
    "\n"
  let checked = @decisions.check(log)
  let rows = checked.valid.iter().collect()
  let mine = @decisions.mine(checked.runs, rows, "a1")
  assert_eq(mine.owned.map(r => r.first_line), [3, 5])
  assert_eq(mine.since.map(s => (s.first_line, s.last_line)), Some((6, 6)))
  assert_eq(@decisions.rows_of(rows, mine.owned).length(), 2)
  let none = @decisions.mine(checked.runs, rows, "")
  assert_eq(none.owned, [])
  assert_eq(none.since.map(s => s.first_line), Some(2))
  assert_eq(@decisions.last_rows(rows, 2).map(r => r.line), [5, 6])
}
