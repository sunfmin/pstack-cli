///|
test "a heap snapshot becomes nodes and edges, its bytes summed by name" {
  let snap = @json.parse(
    "{\"snapshot\":{\"meta\":{\"node_fields\":[\"type\",\"name\",\"id\",\"self_size\",\"edge_count\"],\"node_types\":[[\"hidden\",\"object\"]],\"edge_fields\":[\"type\",\"name_or_index\",\"to_node\"],\"edge_types\":[[\"property\",\"element\"]]}},\"nodes\":[0,0,1,0,1, 1,1,3,40,1, 1,1,5,60,0],\"edges\":[0,2,5, 0,2,10],\"strings\":[\"(root)\",\"Leak\",\"next\"]}",
  )
  guard @traces.load(snap) is Ok(l) else { fail("not loaded") }
  assert_eq(l.format, HeapSnapshot)
  assert_eq(l.frames, [("Leak", 100.0), ("(hidden) (root)", 0.0)])
  assert_eq(l.tables[1].rows, [
    ["0", "property", "next", "1"],
    ["1", "property", "next", "2"],
  ])
  let sql = @traces.sql(l)
  assert_true(sql.has_prefix("BEGIN;\n"))
  assert_true(sql.contains("INSERT INTO frame_time VALUES('Leak', 100)"))
  assert_eq(@traces.detect(@json.parse("{\"x\":1}")), None)
}

///|
test "diff answers totals and the largest changes first" {
  let (before, after, changes) = @traces.diff([("a", 5.0), ("b", 1.0)], [
    ("a", 1.0),
    ("b", 2.0),
    ("c", 0.5),
  ])
  assert_eq((before, after), (6.0, 3.5))
  assert_eq(changes.map(c => c.frame), ["a", "b", "c"])
}
