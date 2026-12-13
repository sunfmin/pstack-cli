# Standalone help and commands from a pinned pstack

pstack-cli is an unofficial port of [backnotprop/pstack](https://github.com/backnotprop/pstack), Lauren Tan's MIT-licensed agent skills, made with tide-cli. It takes the approach of its sibling [mattpocock-cli](https://github.com/sunfmin/mattpocock-cli): each upstream skill is a help topic under its own name, each fixed step a command, and every step that needs judgment stays with the calling agent. The owner asked for each skill made a tool named after its source plus `-cli`, with what a tool can fix implemented in it, and took the recommended answer in both rounds of questions.

## The pin

The build carries upstream at `a1940ee2ebf6759bf801878b114f895d40dd0e50`, in `catalog/upstream.mbt`: every tracked path under skills/, automations/ and agents/, and the licence, with its blob id; and each document's text. The inventory is its 63 skill files: 60 under skills/ (24 `principle-*`) and Benny's 3. `scripts/vendor-upstream.sh` alone writes it, reading a clone with git only; a test holds each carried document to its blob, byte for byte.

The pin never moves by itself. `upstream diff` names what a supplied checkout adds, edits (references and scripts included) and removes, and the skills affected; moving the pin is a commit of its own, after which each changed skill's audit is stale until audited again.

## Considered options

- Keep the upstream skills as runtime orchestrators: rejected, it would need them installed and a clone.
- Run a model inside the CLI: rejected, the caller is one, and reasoning cannot be tested by exit code.
- Pin a subset and copy upgrades by hand: rejected for the full inventory and a checked drift.
- Rewrite specialist engines (statechart's TLA+ and Lean): rejected for an optional engine at a pinned version, reported by `doctor`, never downloaded.
