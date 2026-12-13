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
