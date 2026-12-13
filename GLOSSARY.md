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
- **PR file**: the JSON the user's own `gh pr view|list --json` wrote, the only place the `pr` commands read pull requests from.
- **Verdict**: watch-pr's word on a pull request (`READY`, `WAITING`, `BLOCKER`, `MERGED`) or a stack (`WAITING`, `ADVANCE`, `BLOCKER`, `COMPLETE`); a posted verdict is a verifier's `PASS`, `PASS+NOTES` or `FAIL` comment.
- **Stack**: pull requests each based on the one below's branch; a queued stack is the frozen bottom-to-top list shipping lands.
- **Patch id**: `git patch-id --stable` of a patch: equal ids mean a restack left the change as the verdict saw it.
