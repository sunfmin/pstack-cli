///|
/// The script pstack-cli adds beside the carried engine for `view-check`:
/// it checks the spec with the engine's own `check`, asks the view of each
/// model state and step with the engine's own `ask`, and writes the model
/// as JSON to its last argument. Its arguments: the spec, the config, the
/// view ("" for none), the output file.
pub let model_script : String =
  #|import fs from "node:fs";
  #|import path from "node:path";
  #|import { pathToFileURL } from "node:url";
  #|import { inspect } from "node:util";
  #|import { checkView } from "./frontends/view.ts";
  #|import { ask } from "./passes/label.ts";
  #|import { bugs, walk } from "./passes/reach.ts";
  #|import { check, messageOf } from "./run.ts";
  #|
  #|const [specFile, configFile, viewFile, outFile] = process.argv.slice(2);
  #|try {
  #|  const view = checkView(
  #|    viewFile ? await import(pathToFileURL(path.resolve(viewFile)).href) : {},
  #|    inspect,
  #|  );
  #|  const result = await check(specFile, configFile);
  #|  const walked = walk(result.graph);
  #|  const answers = ask(result.graph, walked, view);
  #|  const found = [...(result.paths ?? bugs(result.graph, walked))];
  #|  const model = {
  #|    regions: answers.names,
  #|    states: walked.states.map((s, i) => ({
  #|      start: s.start === true,
  #|      shape: Object.entries(answers.shapes[i]),
  #|      breaks: [...(s.breaks ?? []), ...(s.ends ?? [])].map((r) => r.name),
  #|    })),
  #|    steps: result.graph.steps.map((s, j) => ({
  #|      from: walked.from[j],
  #|      to: walked.to[j],
  #|      action: s.action,
  #|      label: answers.labels[j],
  #|    })),
  #|    paths: found.map((b) => ({
  #|      rule: b.rule.name,
  #|      states: [b.start, ...b.path.map((p) => p.state)].map((id) => walked.index.get(id)),
  #|    })),
  #|  };
  #|  fs.writeFileSync(outFile, JSON.stringify(model));
  #|  process.exit(0);
  #|} catch (error) {
  #|  console.error(messageOf(error));
  #|  process.exit(2);
  #|}

///|
/// One model state: whether TLC starts there, the chart state the view puts
/// it in, by region (a path of labels, as region and labels pairs), and the
/// rules it breaks.
#derive(Eq, Debug, FromJson)
pub(all) struct ModelState {
  start : Bool
  shape : FixedArray[(String, FixedArray[String])]
  breaks : Array[String]
}

///|
/// One TLC step between model states, by their index, and the view's label
/// for it: `None` when `step()` returned null and hides it.
#derive(Eq, Debug)
pub(all) struct ModelStep {
  from : Int32
  to : Int32
  action : String
  label : String?
}

///|
/// A step as the script writes it, its `label` null when hidden.
pub impl @json.FromJson for ModelStep with fn from_json(json, path) {
  guard json is Object(o) &&
    o.get("from") is Some(Number(from, ..)) &&
    o.get("to") is Some(Number(to, ..)) &&
    o.get("action") is Some(String(action)) else {
    raise path.error("a step is {from, to, action, label}")
  }
  let label = match o.get("label") {
    Some(String(l)) => Some(l)
    _ => None
  }
  { from: from.to_int(), to: to.to_int(), action, label, }
}

///|
/// A shortest bug path, as the model states it goes through.
#derive(Eq, Debug, FromJson)
pub(all) struct ModelPath {
  rule : String
  states : Array[Int32]
}

///|
/// The model the script above writes.
#derive(Eq, Debug, FromJson)
pub(all) struct Model {
  regions : Array[String]
  states : Array[ModelState]
  steps : Array[ModelStep]
  paths : Array[ModelPath]
}

///|
/// A check a view failed, and how.
#derive(Eq, Debug, ToJson)
pub(all) struct ViewFinding {
  check : String
  finding : String
}

///|
/// Steps the view hides: one TLC action between two chart states, and how
/// many model steps of it.
#derive(Eq, Debug, ToJson)
pub(all) struct HiddenStep {
  action : String
  from : String
  to : String
  steps : Int32
}

///|
/// What `view-check` answers.
#derive(Eq, Debug, ToJson)
pub(all) struct ViewCheck {
  arrows : Int32
  findings : Array[ViewFinding]
  hidden : Array[HiddenStep]
}

///|
/// The arrows `chart.mmd` draws: each `a --> b` line but a start's.
pub fn chart_arrows(chart : String) -> Int32 {
  let mut n = 0
  for line in chart.split("\n") {
    let line = line.trim(chars=" ")
    if line.contains(" --> ") && !line.has_prefix("[*]") {
      n += 1
    }
  }
  n
}

///|
/// The chart state of model state `s` in region `r`, its labels joined.
fn chart_state(s : ModelState, r : String) -> String {
  for pair in s.shape {
    if pair.0 == r {
      return pair.1.join(" / ")
    }
  }
  ""
}

///|
/// Model state `s` as the report names it: each region's chart state after
/// the region's name.
fn whole(s : ModelState, regions : Array[String]) -> String {
  regions
  .map(r => {
    if r == "" {
      chart_state(s, r)
    } else {
      "\{r} \{chart_state(s, r)}"
    }
  })
  .join(", ")
}

///|
/// `chart` as one region shows it, with its name in front when it has one.
fn named(r : String, chart : String) -> String {
  if r == "" {
    chart
  } else {
    "\{r} \{chart}"
  }
}

///|
/// Checks a hiding view as the statechart skill asks, region by region:
/// the chart's `arrows` against `arrow_budget`; every chart state reachable
/// by the drawn arrows from a start; every chart state that can step in the
/// model keeping an outgoing arrow; each arrow's steps hidden all or none;
/// and every bug-path or marked state still reachable. It lists the steps
/// the view hides, those that leave their chart state.
pub fn view_check(model : Model, arrows : Int32) -> ViewCheck {
  let findings = []
  if arrows > arrow_budget {
    findings.push({
      check: "arrows",
      finding: "the chart draws \{arrows} arrows, past \{arrow_budget}: coarsen the view's state() labels first, then hide steps",
    })
  }
  let hidden_by : Map[String, HiddenStep] = Map([])
  let hidden_order = []
  let counted : Map[Int32, Bool] = Map([])
  for r in model.regions {
    let starts : Map[String, Bool] = Map([])
    let all_states = []
    let marked : Map[String, Bool] = Map([])
    for s in model.states {
      let c = chart_state(s, r)
      if !all_states.contains(c) {
        all_states.push(c)
      }
      if s.start {
        starts[c] = true
      }
      if s.breaks.length() > 0 {
        marked[c] = true
      }
    }
    for p in model.paths {
      for i in p.states {
        if i >= 0 && i < model.states.length() {
          marked[chart_state(model.states[i], r)] = true
        }
      }
    }
    let drawn : Map[String, Array[String]] = Map([])
    let steps_of : Map[String, (Int32, Int32)] = Map([])
    let leaves : Map[String, Bool] = Map([])
    for j, step in model.steps {
      guard step.from >= 0 &&
        step.from < model.states.length() &&
        step.to >= 0 &&
        step.to < model.states.length() else {
        continue
      }
      let from = chart_state(model.states[step.from], r)
      let to = chart_state(model.states[step.to], r)
      if from == to {
        continue
      }
      leaves[from] = true
      let arrow = "\{from}\n\{to}"
      let (shown, hid) = steps_of.get(arrow).unwrap_or((0, 0))
      match step.label {
        Some(_) => {
          steps_of[arrow] = (shown + 1, hid)
          match drawn.get(from) {
            Some(tos) => if !tos.contains(to) { tos.push(to) }
            None => drawn[from] = [to]
          }
        }
        None => {
          steps_of[arrow] = (shown, hid + 1)
          // a step hidden in several regions is listed once
          if !counted.contains(j) {
            counted[j] = true
            let f = whole(model.states[step.from], model.regions)
            let t = whole(model.states[step.to], model.regions)
            let group = "\{step.action}\n\{f}\n\{t}"
            match hidden_by.get(group) {
              Some(h) => hidden_by[group] = { ..h, steps: h.steps + 1, }
              None => {
                hidden_by[group] = {
                  action: step.action,
                  from: f,
                  to: t,
                  steps: 1,
                }
                hidden_order.push(group)
              }
            }
          }
        }
      }
    }
    // reachable by drawn arrows from the starts
    let reached : Map[String, Bool] = Map([])
    let queue = []
    for c, _ in starts {
      reached[c] = true
      queue.push(c)
    }
    let mut q = 0
    while q < queue.length() {
      for to in drawn.get(queue[q]).unwrap_or([]) {
        if !reached.contains(to) {
          reached[to] = true
          queue.push(to)
        }
      }
      q += 1
    }
    for c in all_states {
      if !reached.contains(c) {
        findings.push({
          check: if marked.contains(c) {
            "marks"
          } else {
            "reachable"
          },
          finding: if marked.contains(c) {
            "`\{named(r, c)}`, on a bug path or marked, cannot be reached from a start by the chart's arrows: keep every bug-path state and mark drawn"
          } else {
            "`\{named(r, c)}` cannot be reached from a start by the chart's arrows"
          },
        })
      }
      if leaves.contains(c) && !drawn.contains(c) {
        findings.push({
          check: "outgoing",
          finding: "`\{named(r, c)}` can step in the model but keeps no outgoing arrow",
        })
      }
    }
    for arrow, counts in steps_of {
      let (shown, hid) = counts
      if shown > 0 && hid > 0 {
        let parts = arrow.split("\n").map(p => p.to_owned()).collect()
        findings.push({
          check: "all_or_none",
          finding: "the arrow `\{named(r, parts[0])}` → `\{named(r, parts[1])}` hides \{hid} of its \{shown + hid} steps: hide all of them or none, so its condition is not narrowed",
        })
      }
    }
  }
  { arrows, findings, hidden: hidden_order.filter_map(g => hidden_by.get(g)), }
}
