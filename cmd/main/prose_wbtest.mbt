///|
async test "prose lint answers each tell by rule id and line, its paths checked under --root" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-prose-")
  put("\{dir}/docs/real.md", "x\n")
  put(
    "\{dir}/doc.md",
    "# Getting Started With Tools\n\nIt serves as a bridge — simply run `docs/real.md` and `docs/gone.md`.\n",
  )
  let (code, out, err) = run_isolated(
    [
      "prose",
      "lint",
      "--file",
      "\{dir}/doc.md",
      "--rules",
      "unslop",
      "--rules",
      "technical-writing",
      "--root",
      dir,
    ],
    dir,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("findings") is Some(Array(findings)) else { fail(out) }
  let found = findings.map(f => {
    guard f is Object(f) &&
      f.get("rule") is Some(String(rule)) &&
      f.get("line") is Some(Number(line, ..)) else {
      return ("", 0)
    }
    (rule, line.to_int())
  })
  for
    want in [
      ("unslop-17", 1),
      ("tw-heading-case", 1),
      ("unslop-8", 3),
      ("unslop-13", 3),
      ("tw-dash", 3),
      ("tw-banned-word", 3),
      ("tw-missing-path", 3),
    ] {
    assert_true(found.contains(want), msg=want.0)
  }
  assert_true(out.contains("\"found\":\"docs/gone.md\""), msg=out)
  assert_false(out.contains("\"found\":\"docs/real.md\""), msg=out)
  // no --root: paths are unchecked, and it says so
  let (_, out, _) = run_isolated(
    ["prose", "lint", "--file", "\{dir}/doc.md", "--rules", "technical-writing"],
    dir,
  )
  assert_true(out.contains("no --root given"), msg=out)
}

///|
async test "prose inventory measures agent-facing files and compares with an earlier answer" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-inv-")
  put("\{dir}/AGENTS.md", "0123456789")
  put("\{dir}/pkg/CLAUDE.md", "abcde")
  put("\{dir}/.claude/skills/x/SKILL.md", "abc")
  put("\{dir}/docs/arch.md", "12")
  put("\{dir}/README.md", "not agent-facing")
  let (code, out, err) = run_isolated(
    ["prose", "inventory", "--root", dir, "--path", "docs/*.md"],
    dir,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  assert_eq(a.get("total"), Some(Json::number(20.0)))
  guard a.get("files") is Some(Array(files)) else { fail(out) }
  assert_eq(files.length(), 4)
  assert_false(out.contains("README.md"), msg=out)
  @fs.write_text("\{dir}/before.json", out)
  @fs.write_text("\{dir}/AGENTS.md", "01234")
  let (code, out, _) = run_isolated(
    [
      "prose",
      "inventory",
      "--root",
      dir,
      "--path",
      "docs/*.md",
      "--against",
      "\{dir}/before.json",
    ],
    dir,
  )
  assert_eq(code, 0)
  guard answer_of(out).get("against") is Some(Object(against)) else {
    fail(out)
  }
  assert_eq(against.get("delta"), Some(Json::number(-5.0)))
  assert_eq(against.get("before"), Some(Json::number(20.0)))
}

///|
async test "text repeats finds texts said twice and files with nothing new" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-rep-")
  put(
    "\{dir}/AGENTS.md",
    "# Rules\n\nAlways run the gate before you land. Keep each commit whole and small.\n",
  )
  put(
    "\{dir}/skills/a/SKILL.md",
    "---\nname: a\n---\n- **Always** run the gate before you land\n",
  )
  put("\{dir}/skills/b/SKILL.md", "Something only this file says, at length.\n")
  let (code, out, err) = run_isolated(
    [
      "text", "repeats", "--root", dir, "--files", "AGENTS.md", "--files", "skills/**/*.md",
    ],
    dir,
  )
  assert_eq((code, err), (0, ""))
  let a = answer_of(out)
  guard a.get("repeats") is Some(Array(repeats)) else { fail(out) }
  assert_eq(repeats.length(), 1)
  assert_true(
    repeats[0].stringify().contains("always run the gate before you land"),
    msg=out,
  )
  assert_eq(
    a.get("nothing_new"),
    Some(Json::array([Json::string("skills/a/SKILL.md")])),
  )
}

///|
async test "the prose commands refuse: usage, bad_input, not_found" {
  let scratch = Scratch::new()
  defer scratch.remove()
  let dir = scratch.dir("pstack-prose-bad-")
  put("\{dir}/bad.json", "{\"nope\": 1}")
  for
    case in [
      (["prose", "lint", "--file", "\{dir}/x.md"], 2),
      (["prose", "lint", "--file", "\{dir}/x.md", "--rules", "nosuch"], 2),
      (["prose", "inventory"], 2),
      (["text", "repeats"], 2),
      (["prose", "lint", "--file", "\{dir}/x.md", "--rules", "unslop"], 6),
      (["prose", "inventory", "--root", "\{dir}/none"], 6),
      (
        ["prose", "inventory", "--root", dir, "--against", "\{dir}/none.json"],
        6,
      ),
      (["text", "repeats", "--root", "\{dir}/none", "--files", "*.md"], 6),
      (["prose", "inventory", "--root", dir, "--against", "\{dir}/bad.json"], 3),
    ] {
    let (args, want) = case
    let (code, out, _) = run_isolated(args, dir)
    assert_eq(code, want, msg="\{args.join(" ")}: \{out}")
  }
}
