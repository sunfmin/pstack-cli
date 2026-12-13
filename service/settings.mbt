///|
/// `settings show|get|apply`: reads the harness's settings file (Claude
/// Code's legacy one when its own is missing), asks the settings package,
/// and writes the harness's own file only with `--write`.
async fn settings(ask : @core.Settings) -> @core.Answer {
  let h = @harness.Harness::parse(ask.harness).unwrap_or(ClaudeCode)
  let own = h.settings(ask.home)
  let legacy = h is ClaudeCode &&
    !@fs.exists(own) &&
    @fs.exists(@harness.legacy_settings(ask.home))
  let path = if legacy { @harness.legacy_settings(ask.home) } else { own }
  let text = @fs.read_text(path) catch { _ => "" }
  let exists = @fs.exists(path)
  let current = if exists { Some(@settings.parse(text)) } else { None }
  let head : Map[String, Json] = {
    "harness": js(h.name()),
    "path": js(path),
    "exists": js(exists),
    "legacy": js(legacy),
  }
  match ask.verb {
    "show" => {
      for k, v in @settings.show(current) {
        head[k] = v
      }
      @core.Answer::report(Json::object(head))
    }
    "get" => {
      guard @settings.default_of(ask.key) is Some(default) else {
        return @core.Answer::refuse(
          BadInput,
          "no role `\{ask.key}`",
          "pass one of the roles `settings show` lists",
        )
      }
      let line = match current {
        Some(c) => c.lines.iter().filter(l => l.0 == ask.key).last()
        None => None
      }
      let (value, source) = match line {
        Some(l) => (l.1, "file")
        None => (default, "default")
      }
      head["key"] = js(ask.key)
      head["value"] = js(value)
      head["entries"] = js(@settings.entries(value))
      head["source"] = js(source)
      @core.Answer::report(Json::object(head))
    }
    _ => settings_apply(ask, h, own, current)
  }
}

///|
/// `settings apply`: the plan for the harness's own file, written with
/// `--write` when every role is ready, answering its undo.
async fn settings_apply(
  ask : @core.Settings,
  h : @harness.Harness,
  own : String,
  current : @settings.Settings?,
) -> @core.Answer {
  if current is Some(c) && c.malformed.length() > 0 {
    return @core.Answer::refuse(
      BadInput,
      "the settings file has lines that are neither a comment nor `role: value`: \{c.malformed.map(l => "`\{l}`").join(", ")}",
      "fix or delete those lines, then run it again: nothing was written",
    )
  }
  let listed = @fs.read_text(ask.detected) catch {
    _ =>
      return @core.Answer::refuse(
        NotFound,
        "no detected slugs file `\{ask.detected}`",
        "write the model slugs your subagent tool accepts, one per line, and pass its path",
      )
  }
  let detected = listed
    .split("\n")
    .flat_map(l => l.split(","))
    .flat_map(l => l.split(" "))
    .map(s => s.trim(chars=" \t\r").to_owned())
    .filter(s => s != "")
    .collect()
  if detected.length() == 0 {
    return @core.Answer::refuse(
      BadInput,
      "`\{ask.detected}` names no slug",
      "ask the user to paste the slugs they have, write them there, and run it again",
    )
  }
  let plan = match
    @settings.plan(
      current,
      @settings.Budget::parse(ask.budget),
      detected,
      ask.set.iter().collect(),
      h.rule_frontmatter(),
    ) {
    Ok(plan) => plan
    Err(faults) =>
      return @core.Answer::refuse(
        BadInput,
        faults.join("; "),
        "choose a detected slug at xhigh or below, or `inherit-parent` or `auto`, for a role `settings show` lists",
      )
  }
  let before : String? = Some(@fs.read_text(own)) catch { _ => None }
  let changed = before != Some(plan.text)
  if ask.write && !plan.valid() {
    return @core.Answer::refuse(
      BadInput,
      "these roles need a choice, as no detected slug fits: \{plan.rows.iter().filter(r => r.needs_choice.length() > 0).map(r => "`\{r.role}`").collect().join(", ")}",
      "ask the user, then pass each as `--set <role>=<value>`: nothing was written",
    )
  }
  if ask.write && changed {
    write_whole(own, plan.text) catch {
      e => return write_failed(own, e)
    }
  }
  let undo = if !changed {
    Json::null()
  } else {
    match before {
      Some(old) =>
        js([
          "printf '%s' \{@decisions.shell_quote(old)} > \{@decisions.shell_quote(own)}",
        ])
      None => js(["rm -- \{@decisions.shell_quote(own)}"])
    }
  }
  @core.Answer::report({
    "harness": js(h.name()),
    "path": js(own),
    "budget": {
      "label": js(plan.budget.label()),
      "effort": js(plan.budget.effort()),
    },
    "roles": js(plan.rows),
    "dropped": js(plan.dropped),
    "replaced": js(plan.replaced),
    "valid": js(plan.valid()),
    "text": js(plan.text),
    "changed": js(changed),
    "written": js(ask.write && changed),
    "undo": undo,
  })
}
