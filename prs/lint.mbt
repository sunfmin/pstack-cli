///|
/// The most lines a PR body may have: worker.md's "40 lines at most".
pub let max_body_lines : Int32 = 40

///|
/// Whether a body of `n` lines is within the cap.
pub fn within_cap(
  n : Int32,
) -> Bool where {
  proof_ensure: result => result == (n <= 40),
} {
  n <= 40
}

///|
/// The `##` headings a PR body may have, in the order it must have them.
pub let headings : FixedArray[String] = [
  "Why", "What changed", "Scope", "Tradeoffs", "Blast Radius", "Verification",
]

///|
/// What is wrong with a title against `type(scope): subject`: a lowercase
/// type, a scope in parentheses, `: `, then a subject. Empty when right.
pub fn title_faults(title : String) -> Array[String] {
  let shape = "the title `\{title}` is not `type(scope): subject`"
  guard title.find("(") is Some(open) && open > 0 else { return [shape] }
  let kind = title[:open].to_owned()
  guard kind.iter().all(c => c >= 'a' && c <= 'z') else {
    return ["the title's type `\{kind}` is not lowercase letters"]
  }
  let rest = title[open + 1:].to_owned()
  guard rest.find(")") is Some(close) && close > 0 else { return [shape] }
  let after = rest[close + 1:].to_owned()
  let after = if after.has_prefix("!") { after[1:].to_owned() } else { after }
  guard after.strip_prefix(": ") is Some(subject) &&
    subject.trim(chars=" ").length() > 0 else {
    return [shape]
  }
  []
}

///|
/// What is wrong with a body: over the line cap, a `##` heading not one of
/// `headings` or out of their order or twice, an empty section, or no
/// heading at all. Empty when right.
pub fn body_faults(body : String) -> Array[String] {
  faults_of(lines_of(body))
}

///|
/// A body's lines, each without its `\r`, the blank ones at its end dropped.
fn lines_of(body : String) -> Array[String] {
  let lines = body
    .split("\n")
    .map(l => l.trim_end(chars="\r").to_owned())
    .collect()
  while lines.last() is Some("") {
    lines.pop() |> ignore
  }
  lines
}

///|
/// `body_faults` of a body's lines.
fn faults_of(lines : Array[String]) -> Array[String] {
  let out = []
  if !within_cap(lines.length()) {
    out.push(
      "the body has \{lines.length()} lines, over the cap of \{max_body_lines}: move logs and tables to a file or a comment and link them",
    )
  }
  let mut last = -1
  let mut open_heading : String? = None
  let mut open_has_text = false
  let mut seen_any = false
  let close = fn(heading : String?, has_text : Bool) {
    if heading is Some(h) && !has_text {
      out.push("the section `## \{h}` is empty: drop it")
    }
  }
  for line in lines {
    match line.strip_prefix("## ") {
      Some(h) => {
        close(open_heading, open_has_text)
        seen_any = true
        let h = h.trim(chars=" ").to_owned()
        match index_of(h) {
          None =>
            out.push(
              "`## \{h}` is not one of the headings: \{headings.iter().map(x => "`## \{x}`").collect().join(", ")}",
            )
          Some(i) =>
            if i == last {
              out.push("`## \{h}` appears twice")
            } else if i < last {
              out.push(
                "`## \{h}` comes after `## \{headings[last]}`, out of order",
              )
            } else {
              last = i
            }
        }
        open_heading = Some(h)
        open_has_text = false
      }
      None => if line.trim(chars=" \t").length() > 0 { open_has_text = true }
    }
  }
  close(open_heading, open_has_text)
  if !seen_any {
    out.push("the body has no `##` heading: start with `## Why`")
  }
  out
}

///|
/// `pr lint`'s answer.
pub fn lint(title : String, body : String) -> Json {
  let t = title_faults(title)
  let lines = lines_of(body)
  let b = faults_of(lines)
  {
    "ok": Json::boolean(t.length() == 0 && b.length() == 0),
    "title": Json::array(t.map(Json::string)),
    "body": Json::array(b.map(Json::string)),
    "lines": Json::number(lines.length().to_double()),
  }
}

///|
/// The place of `heading` in `headings`.
fn index_of(heading : String) -> Int32? {
  for i, h in headings {
    if h == heading {
      return Some(i)
    }
  }
  None
}
