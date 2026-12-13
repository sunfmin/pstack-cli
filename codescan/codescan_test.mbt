///|
test "the TypeScript tells are found outside strings and comments" {
  let text =
    #|import { a as b } from "./x"
    #|const s = "as any! console.log(1)"
    #|const u = user as User
    #|const k = [1] as const
    #|const n = maybe!.name
    #|function f(x: any): Array<any> { return x !== 1 }
    #|// @ts-expect-error old types
    #|console.log(n)
  let found = @codescan.tells("src/a.ts", text).map(t => (t.kind, t.line))
  assert_eq(found, [
    ("as-cast", 3),
    ("non-null", 5),
    ("any", 6),
    ("any", 6),
    ("ts-suppression", 7),
    ("console-log", 8),
  ])
  assert_false(
    @codescan.tells("src/a.test.ts", "console.log(1)\n")
    .iter()
    .any(t => t.kind == "console-log"),
  )
}

///|
test "a switch over literals without a never default is found" {
  let text =
    #|switch (k) {
    #|  case "a": return 1
    #|  case "b": { return 2 }
    #|}
    #|switch (s.kind) {
    #|  case Kind.A: return 1
    #|  default: { const _exhaustive: never = s; return _exhaustive }
    #|}
    #|switch (n) {
    #|  case x: return 1
    #|  default: return 0
    #|}
  let found = @codescan.unexhaustive(text)
  assert_eq(found.length(), 1)
  assert_eq(
    (found[0].line, found[0].cases, found[0].default),
    (1, 2, "missing"),
  )
}

///|
test "a rule table's rows, and an exception's missing parts" {
  let text =
    #|# Rules
    #|
    #|| Rule | Enforced by |
    #||------|-------------|
    #|| No default exports | `lint/no-default.js` |
    #|| Keep commits small | |
  guard @codescan.rule_table(text) is Some(rows) else { fail("no table") }
  assert_eq(rows.length(), 2)
  assert_eq(rows[0].names, ["lint/no-default.js"])
  assert_true(@codescan.unenforced(rows[1].enforcer))
  assert_eq(@codescan.rule_table("no table here"), None)
  let e = @codescan.exception(
    "a.ts", 3, "// eslint-disable-line no-console -- debug only, expires: 2026-01-01",
    "2026-06-01",
  )
  assert_eq(e.lacks, ["approver"])
  assert_true(e.expired)
}

///|
test "a package's pins are read from each lockfile's grammar" {
  assert_eq(
    @codescan.pinned(
      "package-lock.json", "{\"packages\":{\"node_modules/left-pad\":{\"version\":\"1.3.0\"}}}",
      "left-pad",
    ),
    ["1.3.0"],
  )
  assert_eq(
    @codescan.pinned(
      "yarn.lock", "\"left-pad@^1.3.0\":\n  version \"1.3.0\"\n", "left-pad",
    ),
    ["1.3.0"],
  )
  assert_eq(
    @codescan.pinned(
      "pnpm-lock.yaml", "packages:\n  left-pad@1.3.0:\n    resolution: x\n", "left-pad",
    ),
    ["1.3.0"],
  )
  assert_eq(
    @codescan.pinned(
      "Cargo.lock", "[[package]]\nname = \"serde\"\nversion = \"1.0.1\"\n", "serde",
    ),
    ["1.0.1"],
  )
  assert_true(
    @codescan.patches_package("patches/@scope+pkg+1.0.0.patch", "@scope/pkg"),
  )
  assert_eq(
    @codescan.declared_patches(
      "package.json", "{\"pnpm\": {\"patchedDependencies\": {\n  \"left-pad@1.3.0\": \"patches/left-pad.patch\"\n}}}",
      "left-pad",
    ),
    ["\"left-pad@1.3.0\": \"patches/left-pad.patch\""],
  )
}

///|
test "an enforcer is a path by a slash or a file's extension, not a dotfile's name" {
  assert_true(@codescan.is_path("eslint.config.js"))
  assert_true(@codescan.is_path("scripts/lint"))
  assert_false(@codescan.is_path(".eslintrc"))
  assert_false(@codescan.is_path("lint."))
  assert_false(@codescan.is_path("cargo clippy"))
}

///|
test "a Cargo.toml's patch is read only from its [patch] sections" {
  assert_eq(
    @codescan.declared_patches(
      "Cargo.toml", "[dependencies]\nserde = \"1\"\n[patch.crates-io]\nserde = { path = \"../serde\" }\n[dev-dependencies]\nserde = \"1\"\n",
      "serde",
    ),
    ["serde = { path = \"../serde\" }"],
  )
}
