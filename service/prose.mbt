///|
/// `prose lint`: reads the file, and under `root` checks each path its code
/// spans name; the prose package finds the tells.
async fn prose_lint(
  file : String,
  rules : FixedArray[String],
  root : String,
) -> @core.Answer {
  let text = match read_or_refuse(file) {
    Ok(text) => text
    Err(refused) => return refused
  }
  let unchecked = []
  let missing = []
  if root != "" {
    if not_a_dir(root, "root") is Some(refused) {
      return refused
    }
    let seen = []
    for line in text.split("\n") {
      for p in @prose.path_candidates(line.to_owned()) {
        if !seen.contains(p) {
          seen.push(p)
          if !(@fs.exists("\{root}/\{p}") catch { _ => false }) {
            missing.push(p)
          }
        }
      }
    }
  } else if rules.contains("technical-writing") {
    unchecked.push("no --root given: paths are not checked")
  }
  let sets = rules.iter().collect()
  @core.Answer::report({
    "file": js(file),
    "rules": js(sets),
    "findings": js(@prose.lint(text, sets, missing)),
    "unchecked": js(unchecked),
  })
}

///|
/// `prose inventory`: every agent-facing file under `root`, and each file a
/// glob of `paths` names, measured in bytes; with `against`, compared with
/// the earlier answer it holds.
async fn prose_inventory(
  root : String,
  against : String,
  paths : FixedArray[String],
) -> @core.Answer {
  if not_a_dir(root, "root") is Some(refused) {
    return refused
  }
  let before = if against == "" {
    None
  } else {
    let text = match read_or_refuse(against) {
      Ok(text) => text
      Err(refused) => return refused
    }
    let recorded = (Some(@json.parse(text)) catch { _ => None }).bind(
      @prose.recorded,
    )
    if recorded is None {
      return @core.Answer::refuse(
        BadInput,
        "`\{against}` is not an answer of `prose inventory`",
        "pass `--against` the file you saved `prose inventory`'s answer in before the edits",
      )
    }
    recorded
  }
  let files = []
  for p in walk(root) {
    if @prose.agent_facing(p) || paths.iter().any(g => @paths.matches(g, p)) {
      let bytes = @fs.file_size("\{root}/\{p}") catch { _ => continue }
      files.push(({ path: p, bytes, } : @prose.Sized))
    }
  }
  @core.Answer::report(
    with_fields(@prose.inventory(files, before), [("root", js(root))]),
  )
}

///|
/// `text repeats`: every file under `root` a glob of `globs` names, read,
/// and the texts they repeat.
async fn text_repeats(
  root : String,
  globs : FixedArray[String],
) -> @core.Answer {
  if not_a_dir(root, "root") is Some(refused) {
    return refused
  }
  let files = []
  for p in walk(root) {
    if globs.iter().any(g => @paths.matches(g, p)) {
      let text = @fs.read_text("\{root}/\{p}") catch { _ => continue }
      files.push((p, text))
    }
  }
  let (found, stale) = @prose.repeats(files)
  @core.Answer::report({
    "root": js(root),
    "files": js(files.map(f => f.0)),
    "repeats": js(found),
    "nothing_new": js(stale),
  })
}
