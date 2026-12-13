///|
/// The `--root` option of the commands that read a tree.
fn root_arg() -> @help.Arg {
  @help.Arg::option(
    "root",
    help="The directory to read; the current directory when not given.",
  )
}

///|
/// `ts scan`'s help.
fn ts_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "ts",
    group=by_the_agent,
    text=(
      #|Lists typescript-best-practices' tells in a tree's TypeScript, by file and line, and with `--exhaustive` the switches whose default arm proves nothing.
      #|
      #|It reads each file under `--root` that a `--paths` glob names (`**/*.{ts,tsx,mts,cts}` unless given; `.d.ts` files, `.git` and `node_modules` never), as text: no compiler, no types. Strings, template literals and comments are blanked before it looks, so a tell inside one is no tell. The kinds: `as-cast` (each `as` but `as const`, and an import's or export's rename), `non-null` (a `!` right after a name, `)` or `]`, but `!=`), `any` (after `:`, `<`, `,`, `|`, `&` or `as`), `ts-suppression` (`@ts-ignore`, `@ts-expect-error`, `@ts-nocheck` in a comment), and `console-log` (`console.log(` outside a test file: `.test.`, `.spec.`, `__tests__/`, `test/`).
      #|
      #|With `--exhaustive`, `switches` lists each switch whose every case label is a literal or a member (`"a"`, `1`, `Kind.A`), as a union's are, and whose `default` is `missing` or `without never`: the place for `const _exhaustive: never = x;`.
      #|
      #|```json
      #|{"root": "/r", "files": 12, "counts": {"as-cast": 3, "any": 1},
      #| "tells": [{"path": "src/a.ts", "kind": "as-cast", "line": 4, "text": "const u = user as User"}],
      #| "switches": [{"path": "src/a.ts", "line": 20, "cases": 3, "default": "missing"}]}
      #|```
      #|
      #|It reads only. It refuses `not_found` for a root that is not there. Whether a cast is justified, whether a discriminant is a union, and each fix stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("scan", "List the tells."),
      ]),
      root_arg(),
      @help.Arg::option(
        "paths",
        help="A glob of the files to read, relative to the root; give it again for more.",
        repeatable=true,
      ),
      @help.Arg::flag(
        "exhaustive",
        help="Also list the switches over literals whose default holds no `never`.",
      ),
    ],
  )
}

///|
/// `rules check`'s help.
fn rules_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "rules",
    group=by_the_agent,
    text=(
      #|Checks correct's rule table: that each rule in an agent instruction file names what enforces it, and that what it names exists; with `--exceptions`, lists every inline exception to the repository's checks and what each lacks.
      #|
      #|`rules check --file <file>` reads the file's Markdown tables whose header names a rule column (`rule`) and an enforcer column (`enforced by`, `enforcer`, `check` or `guard`). Each row's enforcer cell is `unenforced` when it is empty or says none (`-`, `none`, `n/a`, `todo`, `manual`, `review`); otherwise each code span in it is looked up under `--root`: a path (one with a `/` or a file's extension) on the file system, any other name (a lint rule, a test's name) with `git grep` in the tracked files but the instruction file itself. A row is `enforced`, `missing` (naming what was not found), or `unchecked` (it names nothing in code font, or `git` is missing, which `unchecked` then says).
      #|
      #|```json
      #|{"file": "AGENTS.md", "table": true,
      #| "rows": [{"line": 12, "rule": "No default exports", "enforcer": "`lint/no-default.js`", "status": "enforced", "missing": []}],
      #| "unchecked": []}
      #|```
      #|
      #|`rules check --exceptions` runs `git grep` under `--root` for each inline suppression (`eslint-disable`, `@ts-ignore`, `@ts-expect-error`, `biome-ignore`, `noqa`, `nolint`, `rubocop:disable`, `#[allow(`, `@SuppressWarnings`, `shellcheck disable` and kin) and answers each with what it `lacks` of the three the skill asks for: a `reason` (`reason:`, `because`, or text after ` -- `), an `expiry` (a `YYYY-MM-DD` date) and an `approver` (`approved-by:`), and whether its date is past today (UTC), `expired`. `faulty` counts those lacking any or expired.
      #|
      #|It reads only. It refuses `usage` without `--file` (unless `--exceptions`), `not_found` for a file, root or (with `--exceptions`) repository that is not there, and with `--exceptions` `missing_tool` without `git`. Which mistakes deserve a rule, and the level that fixes each, stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("check", "Check the rule table, or the exceptions."),
      ]),
      @help.Arg::option(
        "file",
        help="The agent instruction file that holds the rule table.",
      ),
      root_arg(),
      @help.Arg::flag(
        "exceptions",
        help="List the inline exceptions in the tracked files instead.",
      ),
    ],
  )
}

///|
/// `deps pin`'s help.
fn deps_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "deps",
    group=by_the_agent,
    text=(
      #|Answers which version of a package a repository pins and whether anything patches it: what blast-radius asks before you read a library's source.
      #|
      #|It reads, at `--root`, each lockfile there by its own grammar: `package-lock.json`, `npm-shrinkwrap.json`, `pnpm-lock.yaml`, `yarn.lock`, `Cargo.lock`, `uv.lock`, `poetry.lock` and `go.sum`; and the patches: each file in `patches/` (patch-package's `<name>+<version>.patch`, a scope's `/` as `+`) or `.yarn/patches/` (`<name>-npm-<version>-….patch`) that names the package, and each declaration in `package.json` (pnpm's `patchedDependencies`, a `patch:` resolution), `pnpm-lock.yaml`'s `patchedDependencies` and `Cargo.toml`'s `[patch.*]` sections.
      #|
      #|```json
      #|{"package": "left-pad", "root": "/r",
      #| "lockfiles": [{"file": "package-lock.json", "versions": ["1.3.0"]}],
      #| "patches": [{"file": "patches/left-pad+1.3.0.patch", "says": ""}, {"file": "package.json", "says": "\"left-pad@1.3.0\": \"patches/left-pad.patch\""}],
      #| "unchecked": []}
      #|```
      #|
      #|It reads only, and never installs or fetches: a package missing from every lockfile has no versions. `unchecked` says when the root has no lockfile it reads. It refuses `usage` without `--package` and `not_found` for a root that is not there. Reading the library's source at that version stays with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("pin", "Find the package's pinned versions and patches."),
      ]),
      root_arg(),
      @help.Arg::option(
        "package",
        help="The package's name, as its registry spells it.",
      ),
    ],
  )
}

///|
/// The request of `ts scan`, `rules check` or `deps pin`, or the refusal
/// naming what it lacks.
fn code_request(
  command : Command,
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let root = or_cwd(value(args, "root"))
  let flag = fn(name : String) { args.flags.get(name).unwrap_or(false) }
  match command {
    Ts =>
      Ok(
        TsScan(
          root~,
          paths=FixedArray::from_array(values(args, "paths")),
          exhaustive=flag("exhaustive"),
        ),
      )
    Rules => {
      if value(args, "file") == "" && !flag("exceptions") {
        return Err(@core.Answer::usage("`rules check` takes `--file <file>`"))
      }
      Ok(
        RulesCheck(
          file=value(args, "file"),
          root~,
          exceptions=flag("exceptions"),
        ),
      )
    }
    _ => {
      if value(args, "package") == "" {
        return Err(@core.Answer::usage("`deps pin` takes `--package <name>`"))
      }
      Ok(DepsPin(root~, name=value(args, "package")))
    }
  }
}
