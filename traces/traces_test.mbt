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

///|
test "a cpuprofile becomes nodes under their parents and samples, each sample's time the gap to the next" {
  let profile = @json.parse(
    "{\"nodes\":[{\"id\":1,\"callFrame\":{\"functionName\":\"main\",\"url\":\"app.js\",\"lineNumber\":0},\"children\":[2]},{\"id\":2,\"callFrame\":{\"functionName\":\"\"}}],\"samples\":[1,2,2],\"timeDeltas\":[7,1000,2500]}",
  )
  guard @traces.load(profile) is Ok(l) else { fail("not loaded") }
  assert_eq(l.format, CpuProfile)
  assert_eq(l.tables.map(t => t.name), ["nodes", "samples"])
  assert_eq(l.tables[0].rows, [
    ["1", "", "main", "app.js", "1", "1"],
    ["2", "1", "(anonymous)", "", "1", "2.5"],
  ])
  assert_eq(l.tables[1].rows, [
    ["0", "1", "1"],
    ["1", "2", "2.5"],
    ["2", "2", "0"],
  ])
  assert_eq(l.frames, [("(anonymous)", 2.5), ("main (app.js:1)", 1.0)])
}

///|
test "a trace, wrapped or a bare list, becomes one row per event, only complete events timed" {
  let events = "[{\"name\":\"Layout\",\"cat\":\"c\",\"ph\":\"X\",\"ts\":1,\"dur\":3000,\"pid\":1,\"tid\":2},{\"name\":\"Paint\",\"ph\":\"X\",\"ts\":2,\"dur\":4000},{\"name\":\"Layout\",\"ph\":\"X\",\"ts\":9,\"dur\":2500},{\"name\":\"Mark\",\"ph\":\"I\",\"ts\":10,\"dur\":8000}]"
  for text in [events, "{\"traceEvents\":\{events}}"] {
    guard @traces.load(@json.parse(text)) is Ok(l) else { fail("not loaded") }
    assert_eq(l.format, TraceEvents)
    assert_eq(l.tables[0].rows, [
      ["Layout", "c", "X", "1", "3000", "1", "2"],
      ["Paint", "", "X", "2", "4000", "0", "0"],
      ["Layout", "", "X", "9", "2500", "0", "0"],
      ["Mark", "", "I", "10", "8000", "0", "0"],
    ])
    assert_eq(l.frames, [("Layout", 5.5), ("Paint", 4.0)])
  }
}

///|
test "what is no capture is refused, naming the shapes read" {
  guard @traces.load(@json.parse("{\"x\":1}")) is Err(why) else {
    fail("loaded")
  }
  assert_true(why.contains("traceEvents"), msg=why)
}
