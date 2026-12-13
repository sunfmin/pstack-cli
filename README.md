# pstack-cli

An unofficial CLI for agents using pstack to recall project decisions, compare benchmarks and verify changes.

Based on [backnotprop/pstack](https://github.com/backnotprop/pstack). See the [upstream MIT license](LICENSE.upstream).

## Use

Run `pstack-cli --help` to see the commands in this build. Start with `pstack-cli doctor` on a new machine. The [agent skill](skills/pstack-cli/SKILL.md) points to the built-in manual.

## Develop

Run `./gate.sh` to check a change. See `tide-cli help all` for the build and release process.
