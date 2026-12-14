///|
async test "ts scan lists the tells and the switches without a never default" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-ts-")
  put(
    "\{dir}/src/a.ts",
    "const u = user as User\nconst s = \"x as any\"\nswitch (k) {\n  case \"a\": break\n  default: break\n}\n",
  )
  put("\{dir}/src/a.test.ts", "console.log(1)\n")
  put("\{dir}/lib/b.ts", "const n = m!.x\n")
  let (code, out, err) = run_isolated(
    [
      "ts", "scan", "--root", dir, "--paths", "src/**/*.{ts,tsx}", "--exhaustive",
    ],
    dir,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("files"), Some(Json::number(2.0)))
  assert_eq(
    a.get("counts"),
    Some(Json::object({ "as-cast": Json::number(1.0) })),
  )
  guard a.get("tells") is Some(Array([Object(tell)])) else { fail(out) }
  assert_eq(tell.get("path"), Some(Json::string("src/a.ts")))
  assert_eq(tell.get("line"), Some(Json::number(1.0)))
  guard a.get("switches") is Some(Array(switches)) else { fail(out) }
  assert_eq(switches.length(), 1)
  assert_true(switches[0].stringify().contains("without never"), msg=out)
  // every TypeScript file when no --paths is given
  let (_, out, _) = run_isolated(["ts", "scan", "--root", dir], dir)
  assert_eq(answer_of(out).get("files"), Some(Json::number(3.0)))
}

///|
/// A repository whose AGENTS.md pairs four rules with their enforcers: a
/// script there, a script gone, a lint rule named in a config, and none.
async fn rules_repo(scratch : Scratch) -> String {
  let dir = scratch.dir("pstack-rules-")
  let _ = sh(
    dir,
    (
      #|git init -q -b main repo && cd repo && mkdir scripts &&
      #|printf '#!/bin/sh\n' > scripts/check-imports.sh &&
      #|printf '{"rules": {"no-default-export": "error"}}\n' > .eslintrc.json &&
      #|printf '# Rules\n\n| Rule | Enforced by |\n|---|---|\n| No deep imports | `scripts/check-imports.sh` |\n| No barrels | `scripts/gone.sh` |\n| No default exports | `no-default-export` |\n| Small commits | none |\n' > AGENTS.md &&
      #|printf '// eslint-disable-next-line no-console -- debug only, expires: 2020-01-01, approved-by: kim\nconsole.log(1)\n// @ts-ignore\nlet x = 1\n' > a.ts &&
      #|git add -A && git commit -qm base
    ),
  )
  "\{dir}/repo"
}

///|
async test "rules check finds unenforced and missing enforcers, by path and by git grep" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = rules_repo(scratch)
  let home = scratch.dir("pstack-rules-home-")
  let args = ["rules", "check", "--file", "\{repo}/AGENTS.md", "--root", repo]
  let (code, out, err) = run_with_path(args, home, bin_with(scratch, ["git"]))
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("rows") is Some(Array(rows)) else { fail(out) }
  let status = rows.map(r => {
    guard r is Object(r) && r.get("status") is Some(String(s)) else {
      return ""
    }
    s
  })
  assert_eq(status, ["enforced", "missing", "enforced", "unenforced"])
  assert_true(out.contains("\"missing\":[\"scripts/gone.sh\"]"), msg=out)
  // without git, a name that is no path is unchecked, and it says so
  let (code, out, _) = run_with_path(args, home, bin_with(scratch, []))
  assert_eq(code, 0)
  guard answer_of(out).get("rows") is Some(Array(rows)) else { fail(out) }
  assert_true(rows[2].stringify().contains("\"status\":\"unchecked\""), msg=out)
  assert_true(out.contains("`git` is not on PATH"), msg=out)
}

///|
async test "rules check --exceptions names what each inline exception lacks" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = rules_repo(scratch)
  let home = scratch.dir("pstack-rules-home-")
  let (code, out, err) = run_with_path(
    ["rules", "check", "--exceptions", "--root", repo],
    home,
    bin_with(scratch, ["git"]),
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("exceptions") is Some(Array(found)) else { fail(out) }
  assert_eq(found.length(), 2)
  assert_true(
    found[0].stringify().contains("\"lacks\":[],\"expired\":true"),
    msg=out,
  )
  assert_true(
    found[1]
    .stringify()
    .contains("\"lacks\":[\"reason\",\"expiry\",\"approver\"]"),
    msg=out,
  )
  assert_eq(a.get("faulty"), Some(Json::number(2.0)))
}

///|
async test "deps pin reads each lockfile's pin and the patches that touch the package" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-deps-")
  put(
    "\{dir}/package-lock.json",
    "{\"packages\":{\"node_modules/left-pad\":{\"version\":\"1.3.0\"},\"node_modules/x/node_modules/left-pad\":{\"version\":\"1.1.0\"}}}",
  )
  put("\{dir}/yarn.lock", "left-pad@^1.3.0:\n  version \"1.3.0\"\n")
  put("\{dir}/patches/left-pad+1.3.0.patch", "diff\n")
  put("\{dir}/patches/other+1.0.0.patch", "diff\n")
  let (code, out, err) = run_isolated(
    ["deps", "pin", "--root", dir, "--package", "left-pad"],
    dir,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("lockfiles") is Some(Array(locks)) else { fail(out) }
  assert_eq(locks.length(), 2)
  assert_true(locks[0].stringify().contains("\"1.3.0\""), msg=out)
  assert_true(locks[0].stringify().contains("\"1.1.0\""), msg=out)
  assert_eq(
    a.get("patches"),
    Some(
      Json::array([
        Json::object({
          "file": Json::string("patches/left-pad+1.3.0.patch"),
          "says": Json::string(""),
        }),
      ]),
    ),
  )
  let (_, out, _) = run_isolated(
    ["deps", "pin", "--root", "\{dir}/patches", "--package", "left-pad"],
    dir,
  )
  assert_true(out.contains("no lockfile at the root"), msg=out)
}

///|
async test "the code scans refuse: usage, not_found, missing_tool" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let repo = rules_repo(scratch)
  let home = scratch.dir("pstack-code-bad-")
  let git = bin_with(scratch, ["git"])
  for
    case in [
      (["rules", "check"], git, 2),
      (["deps", "pin"], git, 2),
      (["ts", "scan", "--root", "\{home}/none"], git, 6),
      (["rules", "check", "--file", "\{home}/none.md"], git, 6),
      (["rules", "check", "--exceptions", "--root", home], git, 6),
      (["deps", "pin", "--root", "\{home}/none", "--package", "x"], git, 6),
      (
        ["rules", "check", "--exceptions", "--root", repo],
        bin_with(scratch, []),
        7,
      ),
    ] {
    let (args, bin, want) = case
    let (code, out, _) = run_with_path(args, home, bin)
    assert_eq(code, want, msg="\{args.join(" ")}: \{out}")
  }
}
