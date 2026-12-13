# The audit is the inventory, and effects stay outside

`audit/audit.mbt` holds one audit per skill: the skill directory's tree id when audited, and each step (its playbooks' and references' too) as one of three kinds. A runs step names the command line that does it, held by the tests `command_tests` lists. A judgment step says exactly what in it needs judgment. A planned step is fixed but not yet a command: it names the command proposed and what it would compute. Help topics and `coverage` both read it.

The gate fails on a skill missing, an audit or step twice, a stale tree, a command line the parser refuses, a help topic or test name that does not exist, a command no test holds, or a step without a reason. A test injects each fault. A planned step is no fault: `coverage` shows it, `complete` false, and the gate fails on one left in the suite.

## Effects

- No run needs the skills, the clone, a model or the network. An optional program a command runs (git, sqlite3, ffmpeg) is named by `doctor` and never downloaded. Tests run the binary with an empty HOME, and PATH empty or only what the command runs, plus an `origin` that marks being run, to show it never is.
- Writes are local, only with `--write`, and answer their `undo`; else a preview.
- The tool never fetches, pushes, posts, merges or removes. PR state comes from a file the user's own `gh` wrote.
- `pr watch` re-reads that file while the user's loop refreshes it, and answers within its `--limit`.
- `forge resolve` looks `origin` up on PATH and never runs it.
- `botui config` writes the sender key only into the UI's config, private to the user, and never into an answer.
- `tailnet urls` reads `tailscale status --json`; its `--probe` is one GET of this node's own tailnet address, by the user's `curl`, and nothing else is fetched.
- `recall search` reads only the workspace's transcripts: a Codex file only when its first record's `payload.cwd` is exactly the workspace. Others are counted, never named.
- `commits check` and `idempotence check` run the caller's command in a scratch copy they remove after; the repository and the state directory are never written. `findings rerun` runs each finding's command in that finding's own worktree.

## Benny

Benny is upstream's unattended bug bot: Slack reports triaged, reproduced through an app-control adapter, turned into draft pull requests. Every Slack read and post, tracker write, pull request and schedule stays with the external automation; classification, routing, reproduction and the fix with the agent. Only its fixed checks are commands, `benny …` and `fix revisions`: configuration checked, coordinates frozen, marker rendered and parsed from a thread export the automation wrote, prompt filled, pack and settings merged, committed files and local artifacts checked.

`benny artifacts prune --write` removes captures past their retention, and a removal has no undo: its preview names every entry, and it refuses a directory that is the root, the home directory or the repository, or holds or lies inside it.
