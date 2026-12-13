# statechart runs the carried engine on the caller's pinned programs

The statechart skill checks TLA+ specs with TLC and Lean proofs with Lean through upstream's own engine, about 19,000 lines of TypeScript. ADR 0001 rejected rewriting it; ADR 0002 forbids reading an installed skill or a clone. So `scripts/vendor-upstream.sh` carries that engine's text at the pin, with its corpus's fixture specs and the verdicts, charts and reports upstream records for them, not the rest of its test harness. Each run writes the engine to a temporary folder, runs it, and removes the folder.

## The pins

The engine is optional and never downloaded. It runs on the caller's programs, each from a flag or its environment variable, and `statechart doctor` names each one missing with the command that installs it:

- a JavaScript runtime: Node 22.18+ or 23.6+, Bun 1.1.5+, or Deno 2+, as upstream's launcher accepts;
- for TLA+, Java 11+ (JAVA) and TLC v1.7.4's tla2tools.jar (TLA2TOOLS), whose banner names revision 5a47802; its URL and sha256 are read from the carried engine, never written twice;
- for Lean, lean and lake v4.34.1 (LEAN_SYSROOT, else lean --print-prefix);
- for render, the npm package pele@1.9.0 (PELE), as upstream's render reference pins it.

pstack-cli always sets TLA2TOOLS, JAVA and LEAN_SYSROOT for the engine, so the engine never reaches its own mise install.

## Parity

With the engine present, the tests run every fixture of upstream's corpus through the real binary: all 33 TLA+ specs give upstream's recorded verdict, chart and report byte for byte, and all 10 Lean files the recorded exit and charts. With it absent, `statechart run` refuses missing_tool. The engine-present tests fail, naming the fix, on a host without it.

## What pstack-cli adds

`run` records its arguments in a run record beside the engine's output, so `handoff` rebuilds the command and `view-check` checks the run again through one script that calls the engine's own check and walk; the checks on that graph are pure MoonBit. `render` adds one script that imports the caller's Pele. A run stopped by a signal leaves no engine process and writes nothing.

`verify coverage` keeps a verify skill's coverage in one fenced block of its skill file, info string pstack-cli-coverage, one line each of sync, file, symbol, verification and blocked: the fixed format `verify sync-diff` and `verify scope` read.

## Considered options

- Rewrite the engine in MoonBit: rejected by ADR 0001; parity could only be approached.
- Run it from an installed skill or a clone: rejected by ADR 0002.
- `statechart doctor --install`: rejected, as it downloads. The install step stays the agent's, with the command doctor names.
