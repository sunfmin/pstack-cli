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
- **Harness**: an agent tool pstack runs in (Cursor, Claude Code, Pi, Codex, OpenCode, Antigravity), with its own settings, skill and transcript paths, in `harness/`.
- **Settings file**: the per-role model file setup-pstack writes for a harness, pstack-models.md (an .mdc rule in Cursor).
- **Detected slug**: a model slug the harness's subagent tool accepts, listed by the agent; `settings apply` writes no other.
