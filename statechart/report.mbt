///|
/// The most model states a TLA+ chart draws whole; past it the engine draws
/// only the bug paths.
pub let chart_budget : Int32 = 500

///|
/// One numbered state of a bug path in `report.md`: `0. <state>`, or
/// `<n>. <step>: <state>`.
#derive(Eq, Debug, ToJson)
pub(all) struct PathState {
  n : Int32
  step : String
  state : String
}

///|
/// A broken rule as `report.md` gives it: its path, the state the path ends
/// in, where TLC's own counterexample is when the engine kept it, and how a
/// property's run goes on forever.
#derive(Eq, Debug, ToJson)
pub(all) struct Bug {
  rule : String
  path : FixedArray[PathState]
  ends_in : String
  counterexample : String
  forever : String
}

///|
/// What a TLA+ `report.md` says, read as the engine writes it.
#derive(Eq, Debug, ToJson)
pub(all) struct TlaReport {
  title : String
  /// The model states TLC reached; -1 when the report does not say.
  states : Int32
  /// Whether TLC reached more states than the chart budget, so the chart
  /// draws only the bug paths, or none.
  over_budget : Bool
  /// The lines between the title and the first rule: what the chart leaves
  /// out and why.
  notes : Array[String]
  bugs : Array[Bug]
  holds : Array[String]
  not_checked : Array[String]
  /// Why the rules not checked were not, as the report says it.
  not_checked_why : String
  /// How many steps the view hides (`step()` returned null).
  hidden_steps : Int32
}

///|
/// The number that starts `text`; -1 when none does.
fn leading_int(text : String) -> Int32 {
  let b = StringBuilder()
  for c in text {
    if c >= '0' && c <= '9' {
      b.write_char(c)
    } else if c != ',' {
      break
    }
  }
  @string.parse_int(b.to_string()) catch {
    _ => -1
  }
}

///|
/// `text` after `prefix`, when it starts with it.
fn after(text : String, prefix : String) -> String? {
  if text.has_prefix(prefix) {
    Some(text[prefix.length():].to_owned())
  } else {
    None
  }
}

///|
/// A path line, `<n>. [<step>: ]<state>`; `None` for another line. The
/// first state has no step.
fn path_state(line : String) -> PathState? {
  guard line.find(". ") is Some(dot) else { return None }
  let n = @string.parse_int(line[:dot]) catch { _ => return None }
  let rest = line[dot + 2:].to_owned()
  if n == 0 {
    return Some({ n, step: "", state: rest, })
  }
  match rest.find(": ") {
    Some(colon) =>
      Some({
        n,
        step: rest[:colon].to_owned(),
        state: rest[colon + 2:].to_owned(),
      })
    None => Some({ n, step: "", state: rest, })
  }
}

///|
/// Reads a TLA+ run's `report.md`.
pub fn tla_report(text : String) -> TlaReport {
  let lines = text.split("\n").map(l => l.to_owned()).collect()
  let notes = []
  let bugs = []
  let holds = []
  let not_checked = []
  let why = []
  let mut title = ""
  let mut states = -1
  let mut over_budget = false
  let mut hidden = 0
  let mut section = ""
  for line in lines {
    if after(line, "# ") is Some(t) && title == "" {
      title = t
      continue
    }
    if after(line, "## ") is Some(head) {
      section = head
      if head.has_suffix(" breaks") {
        bugs.push({
          rule: head[:head.length() - 7].to_owned(),
          path: [],
          ends_in: "",
          counterexample: "",
          forever: "",
        })
        section = "breaks"
      }
      continue
    }
    if line == "" {
      continue
    }
    match section {
      "" => {
        if after(line, "TLC reached ") is Some(rest) {
          states = leading_int(rest)
          over_budget = rest.contains("the chart budget of")
        }
        if after(line, "The view hides ") is Some(rest) {
          hidden = leading_int(rest)
        }
        notes.push(line)
      }
      "breaks" => {
        let bug = bugs[bugs.length() - 1]
        match path_state(line) {
          Some(p) =>
            bugs[bugs.length() - 1] = {
              ..bug,
              path: bug.path + [p],
              ends_in: p.state,
            }
          None =>
            if after(line, "TLC's counterexample is in ") is Some(rest) {
              let file = match rest.find(". ") {
                Some(i) => rest[:i].to_owned()
                None => rest
              }
              bugs[bugs.length() - 1] = { ..bug, counterexample: file, }
            } else if line.has_suffix(" forever.") {
              bugs[bugs.length() - 1] = { ..bug, forever: line, }
            }
        }
      }
      "Rules that hold" =>
        for r in line.split(", ") {
          holds.push(r.to_owned())
        }
      "Rules not checked" =>
        if not_checked.length() == 0 && why.length() == 0 {
          for r in line.split(", ") {
            not_checked.push(r.to_owned())
          }
        } else {
          why.push(line)
        }
      _ => ()
    }
  }
  {
    title,
    states,
    over_budget,
    notes,
    bugs,
    holds,
    not_checked,
    not_checked_why: why.join("\n"),
    hidden_steps: hidden,
  }
}

///|
/// One chart state and the marks the engine gave it.
#derive(Eq, Debug, ToJson)
pub(all) struct Marked {
  state : String
  marks : Array[String]
}

///|
/// The marks of `chart.mmd`: each state's `breaks`, `mayBreak`, `bugPath`
/// and `repeats`, by its label, in the chart's order; and the Legend's
/// lines, by the mark they explain.
pub fn chart_marks(chart : String) -> (Array[Marked], Array[(String, String)]) {
  let labels : Map[String, String] = Map([])
  let order = []
  let marks : Map[String, Array[String]] = Map([])
  for raw in chart.split("\n") {
    let line = raw.trim(chars=" ").to_owned()
    if after(line, "class ") is Some(rest) {
      match rest.find(" ") {
        Some(sp) => {
          let id = rest[:sp].to_owned()
          let mark = rest[sp + 1:].to_owned()
          match marks.get(id) {
            Some(ms) => ms.push(mark)
            None => {
              marks[id] = [mark]
              order.push(id)
            }
          }
        }
        None => ()
      }
    } else if after(line, "state \"") is Some(rest) &&
      rest.find("\" as ") is Some(q) {
      let id = rest[q + 5:].trim(chars=" {").to_owned()
      labels[id] = rest[:q].to_owned()
    } else if line.find(": ") is Some(colon) && !line.contains("-->") {
      let id = line[:colon].to_owned()
      if !id.contains(" ") {
        labels[id] = line[colon + 2:].to_owned()
      }
    }
  }
  let states = []
  let legend = []
  for id in order {
    let ms = marks.get(id).unwrap_or([])
    let label = labels.get(id).unwrap_or(id)
    if id.has_prefix("lg") {
      for m in ms {
        legend.push((m, label))
      }
    } else {
      states.push({ state: label, marks: ms, })
    }
  }
  (states, legend)
}

///|
/// What a Lean run's `report.md` says for the hand-off: its target, the
/// verdict line, each unproven path, and how many supporting lemmas the view
/// hides.
#derive(Eq, Debug, ToJson)
pub(all) struct LeanReport {
  target : String
  verdict : String
  unproven : Array[String]
  hidden_lemmas : Int32
}

///|
/// Reads a Lean run's `report.md`.
pub fn lean_report(text : String) -> LeanReport {
  let mut target = ""
  let mut verdict = ""
  let mut hidden = 0
  let unproven = []
  let mut section = ""
  for raw in text.split("\n") {
    let line = raw.to_owned()
    if after(line, "# ") is Some(t) && target == "" {
      target = t
    } else if after(line, "## ") is Some(head) {
      section = head
    } else if section == "" && verdict == "" && line != "" {
      verdict = line
    } else if section == "" && line.has_prefix("Lemmas: ") {
      match line.find("view hides ") {
        Some(i) => hidden = leading_int(line[i + 11:].to_owned())
        None => ()
      }
    } else if section == "Doubt paths" && path_state(line) is Some(p) {
      unproven.push(
        if p.step == "" {
          p.state
        } else {
          "\{p.step}: \{p.state}"
        },
      )
    }
  }
  { target, verdict, unproven, hidden_lemmas: hidden, }
}

///|
/// The charts a hand-off shows, in its order: `chart.mmd` for TLA+;
/// `lemmas.mmd` first, then `proof.mmd` as the drill-down, for Lean. Only
/// those in `present`.
pub fn charts(mode : Mode, present : Array[String]) -> Array[String] {
  let wanted = match mode {
    Tla => ["chart.mmd"]
    Lean => ["lemmas.mmd", "proof.mmd"]
  }
  wanted.filter(f => present.contains(f))
}

///|
/// `text` as a Markdown `mermaid` block.
pub fn mermaid_block(text : String) -> String {
  "```mermaid\n" + text.trim_end(chars="\n").to_owned() + "\n```"
}
