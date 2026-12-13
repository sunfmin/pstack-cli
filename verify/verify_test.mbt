///|
/// A change of nothing.
fn none() -> @verify.Change {
  {
    files: [],
    symbols: [],
    verification: [],
    commit: "",
    blocked: "",
    unblock: false,
    clear: false,
  }
}

///|
test "a coverage record is written once, read back, replaced in place, and removed" {
  let skill = "---\nname: v\n---\n\n# V\n"
  assert_eq(@verify.read(skill), None)
  let c : @verify.Coverage = {
    sync: "abc",
    files: ["src/a.rs"],
    symbols: ["acquire"],
    verification: ["specs/A.tla"],
    blocked: "",
  }
  let once = @verify.write(skill, c)
  assert_eq(@verify.read(once), Some(c))
  assert_eq(@verify.remove(once), skill)
  let moved = { ..c, sync: "def", blocked: "TLC ran out of memory", }
  let twice = @verify.write(once + "\nMore prose.\n", moved)
  assert_eq(@verify.read(twice), Some(moved))
  assert_true(twice.has_suffix("\nMore prose.\n"))
  assert_eq(twice.split(@verify.fence).count(), 2)
  assert_false(@verify.remove(twice).contains(@verify.fence))
}

///|
test "a change replaces the lists it gives, keeps the rest, and never moves a blocked check's sync" {
  let old : @verify.Coverage = {
    sync: "s1",
    files: ["a"],
    symbols: ["f"],
    verification: [],
    blocked: "",
  }
  let kept = @verify.record(Some(old), { ..none(), files: ["b"], }, "s2")
  assert_eq(kept, Ok({ ..old, sync: "s2", files: ["b"], }))
  let cleared = @verify.record(Some(old), { ..none(), clear: true, }, "")
  assert_eq(cleared, Ok({ ..old, files: [], symbols: [], }))
  let blocked = { ..old, blocked: "no TLC", }
  assert_true(@verify.record(Some(blocked), none(), "s2") is Err(_))
  assert_eq(
    @verify.record(Some(blocked), { ..none(), unblock: true, }, "s2"),
    Ok({ ..old, sync: "s2", }),
  )
  assert_eq(
    @verify.undo("pstack-cli", "sk", Some(blocked)),
    "pstack-cli verify coverage --skill 'sk' --record --clear --files 'a' --symbols 'f' --commit 's1' --blocked 'no TLC' --write",
  )
  assert_eq(
    @verify.undo("pstack-cli", "sk", None),
    "pstack-cli verify coverage --skill 'sk' --remove --write",
  )
}

///|
test "a diff's paths are inside the verification's files or outside them" {
  let (inside, outside) = @verify.scope(
    ["skills/v/SKILL.md", "specs/A.tla", "src/a.rs", "skills/vx/x", ""],
    ["skills/v", "specs/A.tla"],
  )
  assert_eq(inside, ["skills/v/SKILL.md", "specs/A.tla"])
  assert_eq(outside, ["src/a.rs", "skills/vx/x"])
}

///|
test "git's renames and grep hits are read, the covered and owned files left out" {
  assert_eq(
    @verify.moved("M\tsrc/b.rs\nR100\tsrc/a.rs\tsrc/c.rs\nR090\tx\ty\n", [
      "src/a.rs",
    ]),
    [{ status: "R100", from: "src/a.rs", to: "src/c.rs", }],
  )
  assert_eq(
    @verify.found_outside(
      "acquire",
      "HEAD:src/a.rs:3:fn acquire()\nHEAD:src/b.rs:9:acquire()\nHEAD:skills/v/SKILL.md:2:symbol acquire\n",
      "HEAD",
      ["src/a.rs"],
      ["skills/v"],
    ),
    [{ symbol: "acquire", path: "src/b.rs", line: 9, }],
  )
  assert_eq(@verify.commits("abc\tfix it\ndef\tadd it\n").map(c => c.subject), [
    "fix it", "add it",
  ])
}
