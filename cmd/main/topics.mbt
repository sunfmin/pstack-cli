///|
/// `manual` with each upstream skill as a topic under its own name.
fn skill_topics(manual : @help.Help[Command]) -> @help.Help[Command] {
  let licence = match @catalog.file("LICENSE") {
    Some(f) => f.text().unwrap_or("")
    None => ""
  }
  let mut manual = manual.topic(
    @help.Topic::new(
      "license",
      "Upstream pstack's licence, under which every skill's text here is carried: `pstack-cli` is an unofficial port of \{@catalog.repository} at `\{@catalog.revision}`.\n\n```\n\{licence}```\n",
    ),
  )
  manual = manual.topic(@help.Topic::new("temporary-files", temporary_files()))
  for skill in @catalog.skills() {
    manual = manual.topic(@help.Topic::new(skill.name(), skill_page(skill)))
  }
  manual
}

///|
/// The topic that says whose a `/tmp/pstack-*` entry is.
fn temporary_files() -> String {
  let name = prefix => "`/tmp/\{prefix}.<pid>.<hex>`"
  (
    $|Says what made a `/tmp/pstack-*` entry (`/private/tmp` on macOS), and when one left behind may be removed.
    $|
    $|Four commands work in a temporary directory, made in `/tmp` whatever `TMPDIR` says; `<pid>` is the process that made it:
    $|
    $|- \{name(@service.commit_prefix)}: `commits check`, one for each commit
    $|- \{name(@service.state_prefix)}: `idempotence check`
    $|- \{name(@service.engine_prefix)}: `statechart`
    $|- \{name(@service.subtitles_prefix)}: `video render --write`
    $|
    $|The command removes its directory when it ends, refused or interrupted (SIGINT, SIGTERM, SIGHUP) too. Only a kill (SIGKILL) or a crash leaves one.
    $|
    $|Any other `pstack-*` name there (`pstack-bin-`, `pstack-benny-home-`, `pstack-agents-`) was left by older tests of `pstack-cli`'s own repository, which used some of the four names too: none is made there now. Its tests work in `~/.cache/pstack-cli-scratch` (under `$XDG_CACHE_HOME` where set), and its gate removes what a killed run leaves in it.
    $|
    $|One whose `<pid>` no longer runs (`ps -p <pid>`) is a leftover: nothing reads it again, so remove it.
    $|
  )
}

///|
/// A skill's topic: what it is for, where it comes from, its supporting
/// files, then its own text as a page of the manual.
fn skill_page(skill : @catalog.Skill) -> String {
  let out = StringBuilder()
  out.write_string(sentence_first(skill.description()))
  out.write_string("\n\n")
  out.write_string(
    "From upstream pstack's `\{skill.path()}` at `\{@catalog.revision}` (\{@catalog.repository}), under its MIT licence (`\{@core.binary} help license`). This port is unofficial: none of it needs the skill installed, the upstream clone, or a model.\n",
  )
  let files = skill.supporting()
  if files.length() > 0 {
    out.write_string("\n## Supporting files\n\n")
    let dir = skill.dir()
    for f in files {
      let rel = f.path()[dir.length():].to_owned()
      match f.text() {
        Some(_) =>
          out.write_string("- `\{@core.binary} help \{skill.name()}/\{rel}`\n")
        None =>
          out.write_string(
            "- `\{rel}`: code upstream runs, tracked by its blob (`\{f.blob()}`) and not carried here\n",
          )
      }
    }
  }
  let section = @audit.section(skill.path())
  if section != "" {
    out.write_string("\n")
    out.write_string(section)
  }
  out.write_string("\n## The skill\n\n")
  out.write_string(@catalog.page(skill.body()))
  out.to_string()
}

///|
/// `text` such that it opens with a sentence: it gains a full stop where
/// it has none.
fn sentence_first(text : String) -> String {
  let text = text.trim(chars=" \n").to_owned()
  if text.has_suffix(".") ||
    text.has_suffix("!") ||
    text.has_suffix("?") ||
    text.contains(". ") {
    text
  } else {
    text + "."
  }
}

///|
/// The text of `<skill>/<file>`, a supporting document of a skill, headed
/// by where it comes from; `None` when `topic` names none.
fn supporting_file(topic : String) -> String? {
  guard topic.find("/") is Some(slash) else { return None }
  let name = topic[:slash].to_owned()
  let rel = topic[slash + 1:].to_owned()
  guard @catalog.skill(name) is Some(skill) else { return None }
  guard @catalog.file(skill.dir() + rel) is Some(f) else { return None }
  guard f.text() is Some(text) else { return None }
  Some(
    "<!-- upstream pstack \{f.path()} at \{@catalog.revision}, blob \{f.blob()}, MIT -->\n" +
    text,
  )
}
