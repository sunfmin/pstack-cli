///|
/// `models resolve`: the role's entries from the harness's settings file,
/// or its default; for the cross-judge, the one entry picked.
async fn models_resolve(
  role_name : String,
  harness : String,
  parent : String,
) -> @core.Answer {
  guard @models.Role::parse(role_name) is Some(role) else {
    return @core.Answer::usage("no role `\{role_name}`")
  }
  let home = @env.get_env_var("HOME").unwrap_or("")
  let paths = @models.settings_paths(harness, home)
  let mut settings = Json::null()
  let mut entries = role.default()
  let mut from = "default"
  for p in paths {
    let text = @fs.read_text(p) catch { _ => continue }
    settings = js(p)
    if @models.line_of(text, role.label()) is Some(line) && line.length() > 0 {
      entries = line
      from = "settings"
    }
    break
  }
  let notes = []
  if from == "default" {
    notes.push(
      "no `\{role.label()}` line in the settings file: the role's default",
    )
  }
  let rows = entries.map(e => {
    Json::object({
      "slug": js(e),
      "alias": js(@models.is_alias(e)),
      "family": if @models.is_alias(e) {
        Json::null()
      } else {
        js(@models.family(e))
      },
    })
  })
  let (pick, vendor_check) = match role {
    ArenaCrossJudge => {
      let pick = @models.cross_judge(entries, parent)
      if parent == "" {
        notes.push("no --parent: the vendor check did not run, so say so")
      }
      if pick is None {
        notes.push(
          "no entry is from a vendor other than the parent's: skip the judge and say so",
        )
      }
      (@core.optional_json(pick), js(parent != ""))
    }
    _ => (Json::null(), Json::null())
  }
  if entries.iter().any(@models.is_alias) {
    notes.push(
      "an `auto` or `inherit-parent` entry runs on the parent model: omit `model` and spawn a general-purpose subagent",
    )
  }
  @core.Answer::report({
    "role": js(role_name),
    "harness": js(harness),
    "settings": settings,
    "from": js(from),
    "entries": Json::array(rows),
    "pick": pick,
    "vendor_check": vendor_check,
    "notes": js(notes),
  })
}

///|
/// `swarm check`: each result against its brief, one pair or a directory
/// of each paired by name; a brief without a result is a gap.
async fn swarm_check(brief : String, result : String) -> @core.Answer {
  let pairs = if is_dir(brief) {
    if !is_dir(result) {
      return @core.Answer::refuse(
        NotFound,
        "no directory `\{result}`",
        "pass `--result` the directory of results when `--brief` is one of briefs",
      )
    }
    let results = @fs.readdir(result, include_hidden=false, sort=true) catch {
      _ => []
    }
    (@fs.readdir(brief, include_hidden=false, sort=true) catch { _ => [] }).map(b => {
        let stem = stem_of(b)
        let r = results.iter().find_first(r => stem_of(r) == stem)
        (stem, "\{brief}/\{b}", r.map(r => "\{result}/\{r}"))
      },
    )
  } else {
    if !(@fs.exists(brief) catch { _ => false }) {
      return @core.Answer::refuse(
        NotFound,
        "no brief `\{brief}`",
        "pass `--brief` the brief the worker was given",
      )
    }
    [(stem_of(brief), brief, Some(result))]
  }
  let slices = []
  let covered = []
  let gaps = []
  for p in pairs {
    let (slice, b, r) = p
    let brief_text = @fs.read_text(b) catch { _ => "" }
    let result_text = match r {
      Some(r) => Some(@fs.read_text(r)) catch { _ => None }
      None => None
    }
    match result_text {
      None => {
        gaps.push(js(slice))
        slices.push(
          Json::object({
            "slice": js(slice),
            "brief": js(b),
            "result": Json::null(),
            "counts": js(false),
            "faults": js(["no result: a gap, which does not count as a pass"]),
          }),
        )
      }
      Some(text) => {
        let c = @swarm.check(brief_text, text)
        let counts = c.faults.length() == 0
        if counts {
          covered.push(js(slice))
        } else {
          gaps.push(js(slice))
        }
        slices.push(
          Json::object({
            "slice": js(slice),
            "brief": js(b),
            "result": @core.optional_json(r),
            "counts": js(counts),
            "status": @core.optional_json(c.status),
            "shas_missing": js(c.shas_missing),
            "method_missing": js(c.method_missing),
            "faults": js(c.faults),
          }),
        )
      }
    }
  }
  @core.Answer::report({
    "slices": Json::array(slices),
    "covered": Json::array(covered),
    "gaps": Json::array(gaps),
  })
}

///|
/// A file's name without its directory and its extension.
fn stem_of(path : String) -> String {
  let name = match path.rev_find("/") {
    Some(i) => path[i + 1:].to_owned()
    None => path
  }
  match name.rev_find(".") {
    Some(i) if i > 0 => name[:i].to_owned()
    _ => name
  }
}
