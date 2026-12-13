///|
/// `statechart`'s help.
fn statechart_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "statechart",
    group=by_the_agent,
    text=(
      #|Runs upstream's `statechart` engine, carried in this binary at the pin, on this machine's own programs: TLC {const:tlc_release} on Java for a TLA+ spec, Lean {const:lean_release} for a Lean 4 theorem, each under Node 22.18+, Bun 1.1.5+ or Deno 2.0+. The engine is optional and never downloaded: `doctor` names each missing program with the command that installs it, and the others refuse `missing_tool` without it. The programs come from flags or their environment: `--tlc-jar` (`TLA2TOOLS`), `--java` (`JAVA`, else `java` on PATH), `--lean-sysroot` (`LEAN_SYSROOT`, else `lean --print-prefix`), `--pele` (`PELE`).
      #|
      #|`statechart doctor` answers `{"engine": {"runtime", "java", "tlc", "lean"}, "findings": [{"finding", "fix"}]}`: each program as found (null when not), and whether TLC and Lean are the pinned releases. It exits 0 with findings.
      #|
      #|`statechart run SPEC.tla [--config FILE] [--view FILE] --out DIR` checks the spec with TLC as upstream's skill does (one worker, each broken rule rerun, 100,000-state cap) and draws `chart.mmd`, `report.md`, `tlc.out` and `tlc-RULE.out`. `statechart run FILE.lean THEOREM [--view FILE] [--tactics] [--isolate] --out DIR` elaborates the theorem and draws `lemmas.mmd`, `proof.mmd`, `report.md` and `facts.json`; `--isolate` copies its Lake package into a temporary folder first, so `lake setup-file` writes nothing in the checkout. `--out` must be new or empty. Without `--write` it checks the inputs and the engine and previews; with it, it runs and answers:
      #|
      #|```json
      #|{"mode": "tla", "input": "Lease.tla", "out": "/tmp/lease-chart", "verdict": "breaks", "exit": 1,
      #| "files": ["chart.mmd", "pstack-cli-run.json", "report.md", "tlc.out"], "report": "# Lease\n…",
      #| "engine": {…}, "command": "pstack-cli statechart run 'Lease.tla' --out '/tmp/lease-chart' --write",
      #| "written": true, "undo": ["rm -r -- '/tmp/lease-chart'"]}
      #|```
      #|
      #|`verdict` is `holds` or `breaks` (TLA+), `clean` or `findings` (Lean). `pstack-cli-run.json` records the run's arguments for `handoff` and `view-check`. It refuses `usage` for a flag the input's mode does not take (`--tactics` or `--isolate` on `.tla`, `--config` on `.lean`), a `.lean` without THEOREM, or no `--out`; `not_found` for a missing spec, config or view; `bad_input` for an `--out` that is not empty, or what the engine refused (its exit 2: a spec TLC cannot parse, a bad view export or a soundness violation, an unsupported Lean pin, a missing theorem), naming its message; `missing_tool` for each missing program; `write_failed` when a signal stopped the engine, which then wrote nothing.
      #|
      #|`statechart view-check --out DIR` checks a hiding view on a TLA+ run as the skill asks, running TLC once more through the engine: the chart's arrows ({const:arrow_budget} or fewer), every chart state reachable from a start, every state that can step keeping an outgoing arrow, an arrow's steps hidden all or none, and every bug-path or marked state still drawn; and it lists the steps the view hides, for the hand-off. It answers `{"arrows", "findings": [{"check", "finding"}], "hidden": [{"action", "from", "to", "steps"}]}`; a finding exits 0.
      #|
      #|`statechart handoff --out DIR` reads what a run wrote and answers the hand-off's fixed parts: `charts` (each `.mmd` to show, first the one to lead with, as a `mermaid` block), and for TLA+ `states`, `drawn`, `bugs` (each broken rule, its numbered path and the state it ends in), `marks` (each chart state's `breaks` or `mayBreak`), `holds` and `not_checked`; for Lean the `verdict` line, `unproven` paths and `hidden_lemmas`; and `regenerate`, the command that runs it again into a new folder.
      #|
      #|`statechart render --out DIR [--file chart.mmd] [--pele DIR]` renders each chart (or the one named) to an SVG beside it with Pele 1.9.0, installed by the caller (`npm install pele@1.9.0` outside the repository; `--pele` is its `node_modules/pele` folder), with upstream's render limits and its light and dark `<style>` first in the root `<svg>`. It previews unless `--write`; `undo` removes the SVGs it wrote. A chart Pele refuses is answered with its Mermaid text and Pele's error.
      #|
      #|Writing the spec, its rules and its view, choosing the bounds, phrasing each bug for the operator and replaying it against the code stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("doctor", "Find each program the engine needs."),
        (
          "run", "Run the engine on a spec or theorem (a preview unless `--write`).",
        ),
        ("view-check", "Check a TLA+ run's hiding view."),
        ("handoff", "Read a run's report and charts for the hand-off."),
        ("render", "Render a run's charts to SVG (a preview unless `--write`)."),
      ]),
      @help.Arg::positional(
        "input",
        help="For `run`: SPEC.tla, or FILE.lean.",
        required=false,
      ),
      @help.Arg::positional(
        "theorem",
        help="For `run` on FILE.lean: the theorem, its full name or a unique dotted suffix.",
        required=false,
      ),
      @help.Arg::option(
        "config",
        help="For a `.tla` run: the TLC config; SPEC.cfg beside the spec when not given.",
      ),
      @help.Arg::option(
        "view",
        help="For `run`: the view module of plain-English labels.",
      ),
      @help.Arg::flag(
        "tactics",
        help="For a `.lean` run: show raw tactic lines in `proof.mmd`.",
      ),
      @help.Arg::flag(
        "isolate",
        help="For a `.lean` run: copy its Lake package to a temporary folder and run there.",
      ),
      @help.Arg::option(
        "out",
        help="The run's output folder: new or empty for `run`, what it wrote for the others.",
      ),
      @help.Arg::option(
        "file",
        help="For `render`: the one chart to render, by its name in `--out`.",
      ),
      @help.Arg::option("tlc-jar", help="TLC's tla2tools.jar.", env="TLA2TOOLS"),
      @help.Arg::option("java", help="The java program.", env="JAVA"),
      @help.Arg::option(
        "lean-sysroot",
        help="The Lean toolchain's root, holding bin/lean and bin/lake.",
        env="LEAN_SYSROOT",
      ),
      @help.Arg::option(
        "pele",
        help="For `render`: the installed `pele` package's folder.",
        env="PELE",
      ),
      @help.Arg::flag(
        "write",
        help="Write: without it, `run` and `render` only answer what they would do.",
      ),
    ],
  )
}

///|
/// `statechart`'s request, or the refusal naming each fault.
fn statechart_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let flag = fn(name : String) { args.flags.get(name).unwrap_or(false) }
  let ask : @statechart.Ask = {
    verb: value(args, "verb"),
    input: value(args, "input"),
    theorem: value(args, "theorem"),
    config: value(args, "config"),
    view: value(args, "view"),
    tactics: flag("tactics"),
    isolate: flag("isolate"),
    out: value(args, "out"),
    file: value(args, "file"),
    tlc_jar: value(args, "tlc-jar"),
    java: value(args, "java"),
    lean_sysroot: value(args, "lean-sysroot"),
    pele: value(args, "pele"),
    write: flag("write"),
  }
  let usage = ask.usage()
  if usage.length() > 0 {
    return Err(@core.Answer::usage(usage.join("; ")))
  }
  Ok(Statechart(ask))
}
