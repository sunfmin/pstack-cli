# Glossary

- **Upstream**: backnotprop/pstack, the skill suite this tool ports.
- **Pin**: the one upstream commit the build carries, in `catalog/upstream.mbt`.
- **Skill**: an upstream skill file and the directory it heads. Its name is its help topic.
- **Supporting file**: any other tracked file under a skill's directory, such as a reference, playbook, script or template. `help <skill>/<file>` answers a document.
- **Tree**: a skill directory's id, a digest of every blob under it. An audit records it, so a change upstream makes the audit stale.
- **Audit**: one skill's steps, each one runs, judgment or planned.
- **Step**: one instruction an agent following a skill carries out.
- **Runs**: a step a `pstack-cli` command does, held by named tests.
- **Judgment**: a step left to the agent, with exactly what in it needs judgment.
- **Planned**: a fixed step that is not yet a command, with the command proposed.
- **Stale**: an audit whose recorded tree is no longer the skill's.
- **Drift**: how a supplied upstream checkout differs from the pin, as `upstream diff` answers it.
- **Workspace**: the directory whose own agent transcripts `recall search` reads, matched exactly.
- **Engine**: upstream's statechart TypeScript, carried at the pin, that `statechart` runs on the caller's JavaScript runtime with TLC or Lean (ADR 0003).
- **Run record**: pstack-cli-run.json, the arguments `statechart run` wrote beside the engine's output, which `handoff` and `view-check` read.
- **Coverage record**: the `pstack-cli-coverage` block of a verify skill's SKILL.md: its sync commit, covered files and symbols, verification files, and why it is blocked.
- **Sync commit**: the commit a verify skill's check last matched; `verify sync-diff` diffs the covered code from it.
