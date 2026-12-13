///|
test "the catalog carries the 63 upstream skills, each named once" {
  let skills = @catalog.skills()
  assert_eq(skills.length(), 63)
  let names : Map[String, Bool] = Map([])
  for s in skills {
    assert_true(s.name() != "", msg=s.path())
    assert_true(s.description() != "", msg=s.path())
    names[s.name()] = true
  }
  assert_eq(names.length(), 63)
  assert_eq(skills.filter(s => s.name().has_prefix("principle-")).length(), 24)
  assert_eq(
    skills
    .filter(s => s.path().has_prefix("automations/benny/skills/"))
    .length(),
    3,
  )
}

///|
test "every document the catalog carries is the upstream blob, byte for byte" {
  let mut carried = 0
  for f in @catalog.files() {
    if f.text() is Some(text) {
      assert_eq(@digest.git_blob(text), f.blob(), msg=f.path())
      carried += 1
    }
  }
  assert_true(carried > 200, msg="\{carried}")
}

///|
test "poteto-mode carries its 22 playbooks" {
  guard @catalog.skill("poteto-mode") is Some(mode) else {
    fail("no poteto-mode")
  }
  let playbooks = mode
    .supporting()
    .filter(f => f.path().has_prefix("skills/poteto-mode/playbooks/"))
  assert_eq(playbooks.length(), 22)
  assert_true(playbooks.iter().all(f => f.text() is Some(_)))
}

///|
test "front matter: quoted, folded and plain descriptions" {
  let quoted = @catalog.parse_skill(
    "skills/x/SKILL.md", "---\nname: x\ndescription: \"Say \\\"hi\\\". Then go.\"\n---\n\n# X\nbody",
  )
  assert_eq(quoted.description(), "Say \"hi\". Then go.")
  assert_eq(quoted.body(), "# X\nbody")
  let folded = @catalog.parse_skill(
    "skills/y/SKILL.md", "---\nname: y\ndescription: >-\n  One line\n  and two.\nicon: c\n---\nb",
  )
  assert_eq(folded.description(), "One line and two.")
  let unnamed = @catalog.parse_skill("skills/zed/SKILL.md", "no front matter")
  assert_eq((unnamed.name(), unnamed.body()), ("zed", "no front matter"))
}

///|
test "page moves each heading one down, past #### a bold line, fences kept" {
  assert_eq(
    @catalog.page("# T\ntext\n## S\n```\n# code\n```\n### U\n#### V\n#hashtag"),
    "## T\ntext\n### S\n```\n# code\n```\n#### U\n**V**\n#hashtag",
  )
}

///|
test "drift: the pinned tree against itself is none; additions, edits and removals named with their skills" {
  let same = @catalog.files().iter().map(f => (f.path(), f.blob())).collect()
  let none = @catalog.drift(same)
  assert_eq(
    (none.added.length(), none.edited.length(), none.removed.length()),
    (0, 0, 0),
  )
  let changed = same
    .filter(p => p.0 != "skills/bro/SKILL.md")
    .map(p => {
      if p.0 == "skills/recall/SKILL.md" {
        (p.0, "0000000000000000000000000000000000000000")
      } else {
        p
      }
    })
  changed.push(
    ("skills/newone/SKILL.md", "1111111111111111111111111111111111111111"),
  )
  let d = @catalog.drift(changed)
  assert_eq(d.added.length(), 1)
  assert_eq(d.edited[0].0, "skills/recall/SKILL.md")
  assert_eq(d.removed[0].0, "skills/bro/SKILL.md")
  assert_eq(d.skills.iter().collect(), ["bro", "newone", "recall"])
}
