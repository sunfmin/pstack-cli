///|
/// One value setup-pstack's step 2 replaced, and the rule that replaced it.
#derive(Eq, Debug, ToJson)
pub(all) struct Replaced {
  role : String
  from : String
  to : String
  why : String
}

///|
/// One role as step 3c shows it: its value, the file's value before, and
/// each real slug in it that is not detected (the role needs a choice).
#derive(Eq, Debug, ToJson)
pub(all) struct Row {
  role : String
  value : String
  was : String?
  needs_choice : FixedArray[String]
}

///|
/// What `settings apply` would write: the budget, every role, the lines
/// step 2 dropped and the values it replaced, and the file's text.
#derive(Eq, Debug)
pub(all) struct Plan {
  budget : Budget
  rows : FixedArray[Row]
  dropped : FixedArray[String]
  replaced : FixedArray[Replaced]
  text : String
}

///|
/// Whether every role is ready to write: no real slug needs a choice.
pub fn Plan::valid(self : Plan) -> Bool {
  self.rows.iter().all(r => r.needs_choice.length() == 0)
}

///|
/// The value of `role` in `values`.
fn get(values : Array[(String, String)], role : String) -> String? {
  for v in values {
    if v.0 == role {
      return Some(v.1)
    }
  }
  None
}

///|
/// `values` with `role` set to `value`, in place.
fn put(values : Array[(String, String)], role : String, value : String) -> Unit {
  for i, v in values {
    if v.0 == role {
      values[i] = (role, value)
      return
    }
  }
  values.push((role, value))
}

///|
/// Whether `entry` is an old Gemini panel default: `gemini-4-neon-high`, or a
/// Gemini 4 model other than Neon.
fn old_gemini(entry : String) -> Bool {
  entry == "gemini-4-neon-high" ||
  (entry.has_prefix("gemini-4-") && !entry.has_prefix("gemini-4-neon-"))
}

///|
/// How many of `list` start with `prefix`.
fn count(list : Array[String], prefix : String) -> Int32 {
  list.iter().filter(e => e.has_prefix(prefix)).count()
}

///|
/// Step 2 on the file's role values: drops retired roles, replaces old
/// Gemini panel entries in any file, and the old defaults of a file without
/// `# defaults: 3`. Answers the values, the lines dropped, what it replaced,
/// and whether the budget was `unlimited`.
fn migrate(
  current : Settings,
) -> (Array[(String, String)], Array[String], Array[Replaced]) {
  let values = []
  let dropped = []
  let replaced = []
  for line in current.lines {
    if default_of(line.0) is Some(_) {
      put(values, line.0, line.1)
    } else {
      dropped.push("\{line.0}: \{line.1}")
    }
  }
  let change = fn(role : String, to : String, why : String) {
    guard get(values, role) is Some(from) && from != to else { return }
    replaced.push({ role, from, to, why, })
    put(values, role, to)
  }
  for role in panel_roles {
    guard get(values, role) is Some(value) else { continue }
    let list = entries(value).map(e => {
      if old_gemini(e) {
        "gemini-4-neon-xhigh"
      } else {
        e
      }
    })
    change(role, list.join(", "), "an old Gemini panel default")
  }
  if current.defaults == Some(current_defaults) {
    return (values, dropped, replaced)
  }
  let pool = "arena cross-judge pool"
  if get(values, pool) is Some(value) {
    let list = entries(value)
    if list.length() == 3 &&
      count(list, "claude-fable-") == 1 &&
      count(list, "claude-opus-") == 1 &&
      count(list, "gemini-") == 1 {
      change(
        pool,
        default_of(pool).unwrap_or(""),
        "the old cross-judge triple: Fable and Opus are one vendor",
      )
    }
  }
  if current.defaults == Some(2) {
    return (values, dropped, replaced)
  }
  for role in code_roles {
    if get(values, role) is Some(value) &&
      entries(value).iter().any(e => e.has_prefix("grok-")) {
      change(role, default_of(role).unwrap_or(""), "an old `grok-*` slug")
    }
  }
  for role in panel_roles {
    guard get(values, role) is Some(value) else { continue }
    let list = entries(value)
    if list.length() == 2 &&
      count(list, "claude-opus-") == 1 &&
      count(list, "grok-") == 1 {
      change(role, default_of(role).unwrap_or(""), "an old `grok-*` panel pair")
    } else {
      change(
        role,
        list
        .map(e => {
          if e.has_prefix("grok-") {
            "claude-opus-5-5-high-fast"
          } else {
            e
          }
        })
        .join(", "),
        "an old `grok-*` slug",
      )
    }
  }
  (values, dropped, replaced)
}

///|
/// The rung a real slug of `family` in `role` targets before the budget:
/// its family's default in the role, else the role's first default.
fn default_rung(role : String, family : String) -> Int32 {
  let list = entries(default_of(role).unwrap_or(""))
  let mut first : Int32? = None
  for e in list {
    let s = Slug::parse(e)
    guard s.effort is Some(effort) && rung(effort) is Some(r) else { continue }
    if s.family == family {
      return r
    }
    if first is None {
      first = Some(r)
    }
  }
  first.unwrap_or(3)
}

///|
/// `entry` moved to its target under `budget`, or the same family's
/// detected slug with the highest effort at or below it; the second is
/// whether it still needs a choice.
fn retarget(
  role : String,
  entry : String,
  budget : Budget,
  detected : Array[String],
) -> (String, Bool) {
  let s = Slug::parse(entry)
  guard s.effort is Some(_) else { return (entry, !detected.contains(entry)) }
  let target = lower(default_rung(role, s.family), budget.steps())
  let wanted = slug_at(s.family, ladder[target], s.fast)
  if detected.contains(wanted) {
    return (wanted, false)
  }
  let mut best : (String, Int32)? = None
  for d in detected {
    let ds = Slug::parse(d)
    guard ds.family == s.family &&
      ds.effort is Some(de) &&
      rung(de) is Some(r) &&
      r <= target else {
      continue
    }
    match best {
      Some((_, b)) if b >= r => ()
      _ => best = Some((d, r))
    }
  }
  match best {
    Some((d, _)) => (d, false)
    None => (wanted, true)
  }
}

///|
/// Why `value`, set by `--set`, may not be written: each real slug not
/// detected or above `xhigh`. Empty when it may.
pub fn refused(value : String, detected : Array[String]) -> Array[String] {
  let out = []
  let list = entries(value)
  if list.length() == 0 {
    out.push("an empty value")
  }
  for e in list {
    if is_alias(e) {
      continue
    }
    if !detected.contains(e) {
      out.push("`\{e}` is not a detected slug")
    } else if Slug::parse(e).effort == Some("max") {
      out.push("`\{e}` runs above xhigh")
    }
  }
  out
}

///|
/// setup-pstack's steps 2 to 5 on `current` (the file's settings, or none):
/// its migrations, the budget (`--budget`, else the file's, else large),
/// each role set to its target or its detected fallback, the `--set`
/// choices, and the file's text. Refuses, naming each fault, a `--set` of a
/// role step 5 does not write or a value step 4 rejects.
pub fn plan(
  current : Settings?,
  budget : Budget?,
  detected : Array[String],
  set : Array[(String, String)],
  frontmatter : Bool,
) -> Result[Plan, Array[String]] {
  let faults = []
  for s in set {
    if default_of(s.0) is None {
      faults.push(
        "`--set \{s.0}=…`: no role `\{s.0}`; the roles are \{defaults.iter().map(d => "`\{d.0}`").collect().join(", ")}",
      )
    } else {
      for why in refused(s.1, detected) {
        faults.push("`--set \{s.0}=\{s.1}`: \{why}")
      }
    }
  }
  if faults.length() > 0 {
    return Err(faults)
  }
  let (values, dropped, replaced) = match current {
    Some(c) => migrate(c)
    None => ([], [], [])
  }
  let from_file = match current {
    Some({ budget: Some(label), .. }) =>
      match Budget::parse(label) {
        Some(b) => Some(b)
        None => {
          if label == "unlimited" {
            replaced.push({
              role: "# budget",
              from: "unlimited",
              to: "large",
              why: "no role runs above xhigh",
            })
          }
          None
        }
      }
    _ => None
  }
  let budget = match budget {
    Some(b) => b
    None => from_file.unwrap_or(Large)
  }
  let rows = []
  for d in defaults {
    let role = d.0
    let was = match current {
      Some(c) => get(c.lines.iter().collect(), role)
      None => None
    }
    match get(set, role) {
      Some(value) =>
        rows.push({
          role,
          value: entries(value).join(", "),
          was,
          needs_choice: [],
        })
      None => {
        let value = get(values, role).unwrap_or(d.1)
        let out = []
        let needs = []
        for e in entries(value) {
          if is_alias(e) {
            out.push(e)
            continue
          }
          let (slug, needs_choice) = retarget(role, e, budget, detected)
          out.push(slug)
          if needs_choice {
            needs.push(slug)
          }
        }
        rows.push({
          role,
          value: out.join(", "),
          was,
          needs_choice: FixedArray::from_array(needs),
        })
      }
    }
  }
  Ok({
    budget,
    rows: FixedArray::from_array(rows),
    dropped: FixedArray::from_array(dropped),
    replaced: FixedArray::from_array(replaced),
    text: render(budget, rows, frontmatter),
  })
}

///|
/// The settings file step 5 writes: Cursor's frontmatter when `frontmatter`,
/// the header, `# defaults: 3`, the budget line, one line per role.
pub fn render(budget : Budget, rows : Array[Row], frontmatter : Bool) -> String {
  let out = StringBuilder()
  if frontmatter {
    out.write_string(
      "---\ndescription: pstack per-role model choices (overrides skill defaults)\nalwaysApply: true\n---\n",
    )
  }
  out.write_string(
    "# pstack model configuration. One line per role. Delete a line to fall back to the skill default.\n",
  )
  out.write_string(
    "# `inherit-parent` or `auto` as a value: the role runs on the parent chat model (omit the subagent `model` and spawn a general-purpose subagent). Alias entries in a panel list still count toward its fan-out.\n",
  )
  out.write_string("# defaults: \{current_defaults}\n")
  out.write_string("# budget: \{budget.label()} (\{budget.effort()})\n")
  for r in rows {
    out.write_string("\{r.role}: \{r.value}\n")
  }
  out.to_string()
}

///|
/// `settings show`'s roles and state: each role's value from the file or
/// its default, the budget, whether the file has `# defaults: 3`, and the
/// lines a current setup would drop.
pub fn show(current : Settings?) -> Map[String, Json] {
  let lines = match current {
    Some(c) => c.lines
    None => []
  }
  let roles : Array[Json] = []
  for d in defaults {
    let (value, source) = match get(lines.iter().collect(), d.0) {
      Some(v) => (v, "file")
      None => (d.1, "default")
    }
    roles.push({
      "role": js(d.0),
      "value": js(value),
      "entries": js(entries(value)),
      "alias": js(entries(value).iter().any(is_alias)),
      "source": js(source),
    })
  }
  let budget : Json = match current {
    Some({ budget: Some(label), .. }) =>
      {
        "label": js(label),
        "effort": match Budget::parse(label) {
          Some(b) => js(b.effort())
          None => Json::null()
        },
      }
    _ => Json::null()
  }
  {
    "defaults": match current {
      Some({ defaults: Some(n), .. }) => js(n)
      _ => Json::null()
    },
    "current": js(current is Some({ defaults: Some(3), .. })),
    "budget": budget,
    "roles": Json::array(roles),
    "retired": lines
    .iter()
    .filter(l => default_of(l.0) is None)
    .map(l => js("\{l.0}: \{l.1}"))
    .collect()
    |> Json::array,
    "malformed": match current {
      Some(c) => js(c.malformed)
      None => Json::array([])
    },
  }
}

///|
/// `value` as JSON.
fn[T : ToJson] js(value : T) -> Json {
  ToJson::to_json(value)
}
