///|
test "the render style is upstream's css block, light then dark" {
  let css = @statechart.render_css()
  assert_true(css.has_prefix(".pele {\n  --pele-bg: #ffffff;"), msg=css)
  assert_true(css.contains("@media (prefers-color-scheme: dark)"))
  assert_false(css.contains("```"))
  assert_eq(@statechart.svg_of("/o/chart.mmd"), "/o/chart.svg")
}
