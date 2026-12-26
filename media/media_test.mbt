///|
test "differing counts pixels past the tolerance, and diff_image marks them red" {
  let a = Bytes::from_array([10, 10, 10, 255, 0, 0, 0, 255])
  let b = Bytes::from_array([12, 10, 10, 255, 0, 0, 0, 255])
  assert_eq(@media.differing(a, b, 0), 1)
  assert_eq(@media.differing(a, b, 2), 0)
  let d = @media.diff_image(a, b, 0)
  assert_eq((d[0], d[1], d[2], d[3]), (b'\xff', b'\x00', b'\x00', b'\xff'))
  assert_eq(d[4], 170)
}

///|
test "a slide adds its subtitle and its new label words; a hold reads three words a second" {
  let s = fn(sub : String, labels : Array[String]) -> @media.Slide {
    {
      image: "x",
      subtitle: sub,
      labels: FixedArray::from_array(labels),
      hold: 0.0,
    }
  }
  let a = s("One two three", ["db", "cache"])
  let b = s("Four five", ["db", "queue"])
  assert_eq(@media.added(None, a), 5)
  assert_eq(@media.added(Some(a), b), 3)
  assert_eq(@media.min_hold(2), 1.0)
  assert_eq(@media.holds(FixedArray::from_array([a, b])).map(h => h.2), [
    5.0 / 3.0,
    1.0,
  ])
  assert_eq(@media.segments([2.0, 1.0, 3.0], 0.5), [2.5, 2.0, 3.5])
  assert_eq(@media.runs([0, 0, -1, 1, 0, 0, 0], 2), [(4, 3), (3, 1)])
}

///|
test "differing compares only the pixels both images hold" {
  let a = Bytes::from_array([10, 10, 10, 255, 0, 0, 0, 255])
  let b = Bytes::from_array([10, 10, 10, 255])
  assert_eq(@media.differing(a, b, 0), 0)
  assert_eq(@media.differing(b, a, 0), 0)
}

///|
test "deck reads a slides file, filling what it leaves out, and refuses a frame or a slide past its bounds" {
  let read = fn(text : String) raise { @media.deck(@json.parse(text), "/d") }
  guard read(
      "{\"height\":400,\"slides\":[{\"image\":\"a.png\",\"subtitle\":\"hi\",\"labels\":[\"x\",1],\"hold\":1.5},{\"image\":\"/b.png\"}]}",
    )
    is Ok(d) else {
    fail("refused")
  }
  // the strip is an eighth of the height given
  assert_eq((d.width, d.height, d.strip, d.fps), (1280, 400, 50, 25))
  assert_eq((d.fade, d.font), (0.5, ""))
  assert_eq(d.slides, [
    { image: "/d/a.png", subtitle: "hi", labels: ["x"], hold: 1.5, },
    { image: "/b.png", subtitle: "", labels: [], hold: 0.0, },
  ])
  let framed = fn(frame : String) raise {
    read("{\{frame},\"slides\":[{\"image\":\"a\"}]}")
  }
  // each bound: its last value taken, the next refused
  for
    frame in [
      "\"width\":16", "\"height\":64,\"strip\":8", "\"height\":64,\"strip\":31",
      "\"fps\":1", "\"fps\":120", "\"fade\":0", "\"fade\":5",
    ] {
    assert_true(framed(frame) is Ok(_), msg=frame)
  }
  for
    frame, word in {
      "\"width\":14": "width",
      "\"width\":101": "even",
      "\"height\":14": "height",
      "\"height\":101": "even",
      "\"height\":64,\"strip\":7": "strip",
      "\"height\":64,\"strip\":32": "strip",
      "\"fps\":0": "fps",
      "\"fps\":121": "fps",
      "\"fade\":-0.1": "fade",
      "\"fade\":5.1": "fade",
    } {
    guard framed(frame) is Err(why) else { fail(frame) }
    assert_true(why.contains(word), msg=why)
  }
  assert_true(read("[]") is Err(_))
  assert_eq(read("{\"slides\":[]}"), Err("there are no slides"))
  assert_eq(
    read("{\"slides\":[{\"subtitle\":\"hi\"}]}"),
    Err("each slide names its `image`"),
  )
}
