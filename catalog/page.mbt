///|
/// The deepest heading a page keeps: `help all` nests a topic's `##` two
/// levels down, so `####` lands on Markdown's last, `######`.
let deepest_kept : Int32 = 4

///|
/// `markdown`, an upstream document, as a page of the manual: each heading
/// outside a fenced block one level down, so its `#` title becomes a `##`
/// section, and one that would land past `####` a bold line instead.
pub fn page(markdown : String) -> String {
  let out = StringBuilder()
  let mut fenced = false
  for i, line in markdown.split("\n").collect() {
    if i > 0 {
      out.write_char('\n')
    }
    let trimmed = line.trim_start(chars=" ")
    if trimmed.has_prefix("```") || trimmed.has_prefix("~~~") {
      fenced = !fenced
    }
    let level = if fenced { 0 } else { heading_level(line) }
    if level == 0 {
      out.write_view(line)
    } else if level + 1 <= deepest_kept {
      out.write_string("#".repeat(level + 1))
      out.write_view(line[level:])
    } else {
      out.write_string("**")
      out.write_view(line[level:].trim(chars=" "))
      out.write_string("**")
    }
  }
  out.to_string()
}

///|
/// The level of the ATX heading `line` opens, 0 when it opens none.
fn heading_level(line : StringView) -> Int32 {
  let mut level = 0
  while level < line.length() && line[level] == '#' {
    level = level + 1
  }
  if level == 0 || level > 6 {
    0
  } else if level == line.length() || line[level] == ' ' {
    level
  } else {
    0
  }
}
