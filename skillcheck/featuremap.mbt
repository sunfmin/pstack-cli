///|
/// The H2s a verify skill's feature file has, in order; the third is a
/// prefix, `Driving it with <harness>`.
pub let feature_sections : FixedArray[String] = [
  "Sub-features", "How to get to it (user POV)", "Driving it with ", "Gotchas",
]

///|
/// The headings of `text` at `level` (2 for `## `), outside fenced code.
fn headings(text : String, level : Int32) -> Array[String] {
  let mark = "#".repeat(level) + " "
  prose_lines(text)
  .filter(l => l.has_prefix(mark))
  .map(l => l[mark.length():].trim(chars=" ").to_owned())
}

///|
/// A verify skill's feature map: its README's index against the feature
/// files beside it (`files`, each name and text), and each file's shape.
/// An index entry is a link to a `.md` file beside the README.
pub fn verify_map(
  readme : String,
  files : Array[(String, String)],
) -> Array[Finding] {
  let out = []
  let listed = []
  for link in links(readme) {
    let name = link.strip_prefix("./").map(s => s.to_owned()).unwrap_or(link)
    if !name.has_suffix(".md") || name.contains("/") {
      continue
    }
    if listed.contains(name) {
      out.push({
        file: "README.md",
        finding: "`\{name}` is indexed twice",
        fix: "keep one index entry for it",
      })
    } else {
      listed.push(name)
    }
  }
  for name in listed {
    if !files.iter().any(f => f.0 == name) {
      out.push({
        file: "README.md",
        finding: "the index entry `\{name}` is dead: no such file",
        fix: "remove the entry, or write the feature file it names",
      })
    }
  }
  for f in files {
    if !listed.contains(f.0) {
      out.push({
        file: f.0,
        finding: "the feature file is missing from the README's index",
        fix: "add a `- [Title](./\{f.0}) covers …` entry under the README's features",
      })
    }
    out.append(feature_file(f.0, f.1))
  }
  out
}

///|
/// One feature file's shape: an H1, then a paragraph, then exactly the
/// four H2s of `feature_sections`, in order.
fn feature_file(name : String, text : String) -> Array[Finding] {
  let out = []
  let blocks = prose_lines(text).filter(l => l.trim(chars=" ") != "")
  if blocks.length() == 0 || !blocks[0].has_prefix("# ") {
    out.push({
      file: name,
      finding: "the file does not start with an H1 title",
      fix: "open it with `# <feature>`",
    })
  } else if blocks.length() < 2 || blocks[1].has_prefix("#") {
    out.push({
      file: name,
      finding: "no paragraph after the title",
      fix: "say in one paragraph what the user sees the feature do",
    })
  }
  let h2 = headings(text, 2)
  let ok = h2.length() == feature_sections.length() &&
    h2
    .iter()
    .zip(feature_sections.iter())
    .all(p => {
      if p.1.has_suffix(" ") {
        p.0.has_prefix(p.1) && p.0.length() > p.1.length()
      } else {
        p.0 == p.1
      }
    })
  if !ok {
    out.push({
      file: name,
      finding: "its H2s are \{h2.map(h => "`\{h}`").join(", ")}",
      fix: "use exactly `Sub-features`, `How to get to it (user POV)`, `Driving it with <harness>`, `Gotchas`, in that order",
    })
  }
  out
}

///|
/// The H4s each section of a Benny feature map has: user path, adapter
/// actions, stable selectors, states, evidence.
pub let benny_sections : FixedArray[String] = [
  "How a user gets there", "How the control adapter drives it", "Stable selectors",
  "States to exercise", "Evidence and cross-check",
]

///|
/// Selector patterns that hold to generated classes or DOM position.
pub let brittle : FixedArray[String] = [
  "nth-child", "nth-of-type", ":nth", "[class", ".css-", "xpath", "//div",
]

///|
/// A Benny feature map, setup-benny's completeness check: every `###`
/// feature section has the five H4s, a reset, no generated or
/// positional selector, and no placeholder left, in backticks or not.
pub fn benny_map(name : String, text : String) -> Array[Finding] {
  let out = []
  let sections : Array[(String, Array[String])] = []
  for line in prose_lines(text) {
    if line.has_prefix("### ") {
      sections.push((line[4:].trim(chars=" ").to_owned(), []))
    } else if line.has_prefix("## ") {
      sections.push(("", []))
    } else if sections.length() > 0 {
      sections[sections.length() - 1].1.push(line)
    }
  }
  let features = sections.filter(s => s.0 != "")
  if features.length() == 0 {
    out.push({
      file: name,
      finding: "no feature section: a `### <feature>` per user-facing feature",
      fix: "fill one section per feature Benny may reproduce, after the template",
    })
  }
  for s in features {
    let body = s.1.join("\n")
    let h4 = headings(body, 4)
    for want in benny_sections {
      if !h4.contains(want) {
        out.push({
          file: name,
          finding: "`\{s.0}` has no `#### \{want}`",
          fix: "add it, at the user's point of view",
        })
      }
    }
    if !body.contains("Reset") {
      out.push({
        file: name,
        finding: "`\{s.0}` says no reset: how the adapter returns to a fresh state",
        fix: "say how the adapter returns to a fresh state",
      })
    }
    for line in s.1 {
      for b in brittle {
        if line.contains(b) {
          out.push({
            file: name,
            finding: "`\{s.0}` holds to a generated class or DOM position: `\{line.trim(chars=" -")}`",
            fix: "use a role and accessible name, an ARIA relationship or a purpose-named data attribute",
          })
          break
        }
      }
    }
    for p in placeholders(body + "\n" + s.0, in_code=true) {
      out.push({
        file: name,
        finding: "`\{s.0}` leaves the placeholder `\{p}`",
        fix: "replace it with the real value",
      })
    }
  }
  out
}
