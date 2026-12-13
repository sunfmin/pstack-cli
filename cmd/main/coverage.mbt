///|
/// `coverage`'s help.
fn coverage_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "coverage",
    group=by_the_agent,
    text=(
      #|Reports the audit of every upstream skill, step by step: which `pstack-cli` command runs each fixed step and the tests that hold it, exactly what needs judgment in each step left to the agent, and each fixed step not yet a command, with the command planned.
      #|
      #|Run it to see what this tool covers of pstack and what it leaves to you. It reads nothing but what the binary carries and writes nothing. It answers:
      #|
      #|```json
      #|{"revision": "a1940ee…",
      #| "skills": [{"path": "skills/recall/SKILL.md", "name": "recall", "tree": "…", "stale": false,
      #|   "steps": [{"step": "Lock the scope …", "kind": "runs", "command": "pstack-cli recall search --workspace . --days 7", "tests": ["recall search reads only …"]},
      #|             {"step": "Classify, then route …", "kind": "judgment", "why": "…"},
      #|             {"step": "…", "kind": "planned", "command": "pstack-cli pr watch …", "why": "…"}]}],
      #| "counts": {"skills": 63, "steps": 932, "runs": 58, "judgment": 693, "planned": 181},
      #| "planned_commands": [{"command": "pr watch", "skills": ["skills/poteto-mode/SKILL.md"]}],
      #| "complete": false, "faults": []}
      #|```
      #|
      #|`stale` is true for a skill whose upstream directory changed since its audit (after the pin moved): its steps must be audited again. `faults` names what is wrong in the audit itself: a skill missing or audited twice, a stale or dangling entry, a command line the binary does not parse, a help topic that does not exist, a command with no test, a step with no reason. Whether each named test exists is checked by the build's own gate, which fails on any fault. `complete` is true once no step is planned and there is no fault. A fault is an answer, exit 0.
    ),
  )
}

///|
/// Every fault in the audit, the command lines parsed by this binary's own
/// parser and the help topics looked up in its manual. `tests` is every test's
/// name, or none to leave tests unchecked, as the gate checks them.
fn coverage_faults(
  manual : @help.Help[Command],
  tests : Array[String],
) -> Array[String] {
  let topic = fn(name : String) {
    (Some(manual.topic_help(name)) catch { _ => None }) is Some(_) ||
    supporting_file(name) is Some(_)
  }
  let parses = fn(words : Array[String]) {
    // a placeholder (`<file>`) stands for a value
    let filled = words.map(w => if w.contains("<") { "x" } else { w })
    manual.parse(filled) is Run(_, _)
  }
  let faults = @coverage.faults(
    @coverage.audits,
    @catalog.skills(),
    tests,
    parses,
    topic,
  )
  if tests.length() == 0 {
    faults.filter(f => !f.contains("names the test"))
  } else {
    faults
  }
}
