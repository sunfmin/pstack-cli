///|
test "erfc matches known values across both of its methods" {
  // erfc's values from the Python standard library's math.erfc
  for
    case in [
      (0.0, 1.0),
      (0.5, 0.4795001221869535),
      (1.0, 0.15729920705028516),
      (1.9, 0.007209570764742534),
      (2.1, 0.0029794666563329845),
      (3.0, 2.2090496998585438e-5),
      (6.0, 2.1519736712498913e-17),
      (-1.0, 1.8427007929497148),
    ] {
    let (x, want) = case
    let got = erfc(x)
    assert_true(
      (got - want).abs() <= 1.0e-13 * want,
      msg="erfc(\{x}) = \{got}, not \{want}",
    )
  }
}
