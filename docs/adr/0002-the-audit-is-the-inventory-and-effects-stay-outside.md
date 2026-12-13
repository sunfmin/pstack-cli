# The audit is the inventory, and effects stay outside

`audit/audit.mbt` holds one audit per skill: the skill directory's tree id when audited, and each step (its playbooks' and references' too) as one of three kinds. A runs step names the command line that does it, held by the tests `command_tests` lists. A judgment step says exactly what in it needs judgment. A planned step is fixed but not yet a command: it names the command proposed and what it would compute. Help topics and `coverage` both read it.

The gate fails on a skill missing, an audit or step twice, a stale tree, a command line the parser refuses, a help topic or test name that does not exist, a command no test holds, or a step without a reason. A test injects each fault. At the pin: 932 steps, 100 runs, 693 judgment, 139 planned (`pstack-cli coverage`'s `counts`). The planned commands are the tool's remaining work.

## Effects

- No run needs the skills, the clone, a model or the network. Tests run the binary with an empty HOME and PATH empty or only the programs it runs: git, du, sh.
- Writes are local, only with `--write`, and answer their `undo`; else a preview.
- The tool never fetches, pushes, posts, merges or removes. PR state comes from a file the user's own `gh` wrote.
- `recall search` reads only the workspace's transcripts: a Codex file only when its first record's `payload.cwd` is exactly the workspace. Others are counted, never named.
- `commits check` and `idempotence check` run the caller's command in a scratch copy they remove after; the repository and the state directory are never written. `findings rerun` runs each finding's command in that finding's own worktree.

## Benny

Benny is upstream's unattended bug bot: Slack reports triaged, reproduced through an app-control adapter, turned into draft pull requests. Every Slack read and post, tracker write, pull request and schedule stays with the external automation; classification, routing, reproduction and the fix with the agent. Only its fixed checks are planned as commands.
