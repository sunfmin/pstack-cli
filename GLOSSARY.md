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
- **Benny pack**: upstream's `automations/benny/` directory, which setup merges into a target repository at `.cursor/automations/benny/`; `benny pack sync` compares and copies it.
- **Source coordinates**: a Benny run's frozen `SOURCE_CHANNEL_ID` and `SOURCE_THREAD_TS`, from its trigger and configuration (`benny coords`).
- **Marker**: the configured string that ends Benny's triage verdict, `[benny:bug]`, `[benny:performance]` or `[benny:other]`, with `tracker=<url>` on the first two; `benny marker` renders it, `benny verdict` trusts it only from the triage identity under the source thread.
