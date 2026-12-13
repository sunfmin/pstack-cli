///|
/// `upstream diff`: lists the supplied checkout's tree at `rev` with `git
/// ls-tree`, and asks the catalog how it differs from the pinned one.
async fn upstream_diff(checkout : String, rev : String) -> @core.Answer {
  let resolved = git_out(checkout, [
    "rev-parse",
    "--verify",
    "--quiet",
    "\{rev}^{commit}",
  ]) catch {
    Missing(p) => return missing(p)
  }
  if resolved == "" {
    return @core.Answer::refuse(
      NotFound,
      "`\{checkout}` has no commit `\{rev}`",
      "pass `--checkout` a local clone of pstack and `--rev` a commit it holds; this tool never fetches",
    )
  }
  let listing = git_out(checkout, [
    "ls-tree", "-r", resolved, "--", "skills", "automations", "agents", "LICENSE",
  ]) catch {
    Missing(p) => return missing(p)
  }
  let theirs = []
  for line in listing.split("\n") {
    let line = line.to_owned()
    guard line.find("\t") is Some(tab) else { continue }
    let meta = line[:tab].split(" ").map(s => s.to_owned()).collect()
    if meta.length() == 3 && meta[1] == "blob" {
      theirs.push((line[tab + 1:].to_owned(), meta[2]))
    }
  }
  let d = @catalog.drift(theirs)
  @core.Answer::report({
    "checkout": js(checkout),
    "rev": js(resolved),
    "pinned": js(@catalog.revision),
    "same": js(d.added.length() + d.edited.length() + d.removed.length() == 0),
    "added": Json::array(
      d.added
      .iter()
      .map(p => Json::object({ "path": js(p.0), "blob": js(p.1) }))
      .collect(),
    ),
    "edited": Json::array(
      d.edited
      .iter()
      .map(p => {
        Json::object({ "path": js(p.0), "pinned": js(p.1), "theirs": js(p.2) })
      })
      .collect(),
    ),
    "removed": Json::array(
      d.removed
      .iter()
      .map(p => Json::object({ "path": js(p.0), "blob": js(p.1) }))
      .collect(),
    ),
    "skills": Json::array(d.skills.iter().map(js).collect()),
  })
}
