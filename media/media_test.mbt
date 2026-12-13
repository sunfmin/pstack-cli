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
