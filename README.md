# pstack-cli

An unofficial CLI that carries the [pstack](https://github.com/backnotprop/pstack) agent skills as offline help and runs their fixed steps: recalling a workspace's own transcripts, keeping and auditing a decision log, blinding and scoring evals, comparing benchmarks, allocating and auditing worktrees, loading traces, diffing screenshots, rendering a subtitled video, reading and watching pull requests from what your own `gh` wrote, and wiring a bot UI's webhook config and tailnet URLs.

Based on [backnotprop/pstack](https://github.com/backnotprop/pstack) by Lauren Tan, at a pinned commit, under its [MIT license](LICENSE.upstream). It follows the approach of [mattpocock-cli](https://github.com/sunfmin/mattpocock-cli).

## Install

```sh
brew install sunfmin/tap/pstack-cli
```

## Use

Run `pstack-cli --help` for the manual: every command, and each of the 63 upstream skills as a topic under its own name (`pstack-cli help recall`). Run `pstack-cli <command> --help` before a command's first run, and `pstack-cli doctor` first on a new machine. `pstack-cli coverage` reports, for every step of every skill, the command that runs it or why it stays with the agent. The [agent skill](skills/pstack-cli/SKILL.md) points to the manual.

## Develop

The director uses `ringmaster` to coordinate work in one directory on `main`, runs `./gate.sh` once on the combined changes and pushes `main` when the gate passes. File follow-up work as GitHub issues.

Only when the owner asks for a release, run `sendoff plan pstack-cli`. Review the commits, versions, order and any refusals, then run `sendoff run <plan id>`.

To move the upstream pin, run `scripts/vendor-upstream.sh <pstack clone> <rev>` after reviewing `pstack-cli upstream diff`.
