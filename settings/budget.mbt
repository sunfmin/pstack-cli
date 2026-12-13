///|
/// The reasoning ladder, lowest first: `low` < `medium` < `high` < `xhigh`.
pub let ladder : FixedArray[String] = ["low", "medium", "high", "xhigh"]

///|
/// The rung `steps` below `rung`, staying at the bottom: no role runs above
/// `xhigh`, and a target at the bottom of the ladder stays there.
pub fn lower(
  rung : Int32,
  steps : Int32,
) -> Int32 where {
  proof_require: 0 <= rung && rung <= 3 && 0 <= steps,
  proof_ensure: result => 0 <= result && result <= rung,
} {
  if steps >= rung {
    0
  } else {
    rung - steps
  }
}

///|
/// A budget setup-pstack's step 3a offers.
#derive(Eq, Debug)
pub(all) enum Budget {
  Large
  Medium
  Small
}

///|
/// The budget's label, as the `# budget` line and `--budget` give it.
pub fn Budget::label(self : Budget) -> String {
  match self {
    Large => "large"
    Medium => "medium"
    Small => "small"
  }
}

///|
/// How many rungs the budget lowers each role's default: none, one, two.
pub fn Budget::steps(self : Budget) -> Int32 {
  match self {
    Large => 0
    Medium => 1
    Small => 2
  }
}

///|
/// The effort the budget's label names: where an `xhigh` default lands.
pub fn Budget::effort(self : Budget) -> String {
  ladder[lower(3, self.steps())]
}

///|
/// The budget labelled `label`.
pub fn Budget::parse(label : String) -> Budget? {
  match label {
    "large" => Some(Large)
    "medium" => Some(Medium)
    "small" => Some(Small)
    _ => None
  }
}

///|
/// The rung of `effort` on the ladder; `max` and anything else is off it.
pub fn rung(effort : String) -> Int32? {
  for i, e in ladder {
    if e == effort {
      return Some(i)
    }
  }
  None
}

///|
/// A slug split as setup-pstack reads it: its family (the words before the
/// effort token), its effort token (the last word, or the one before a
/// trailing `fast`) and whether it ends in `fast`.
#derive(Eq, Debug)
pub(all) struct Slug {
  family : String
  effort : String?
  fast : Bool
}

///|
/// `slug` split into family, effort and `fast`; a slug with no effort token
/// is all family.
pub fn Slug::parse(slug : String) -> Slug {
  let words = slug.split("-").map(w => w.to_owned()).collect()
  let fast = words.length() > 1 && words[words.length() - 1] == "fast"
  let last = if fast { words.length() - 2 } else { words.length() - 1 }
  if last >= 1 && (rung(words[last]) is Some(_) || words[last] == "max") {
    {
      family: words[:last].to_owned().join("-"),
      effort: Some(words[last]),
      fast,
    }
  } else {
    { family: slug, effort: None, fast: false, }
  }
}

///|
/// The slug of `family` at `effort`: Opus 5.5 always runs its `-fast` slug,
/// Fable and Gemini have none, any other family keeps what `fast` says.
pub fn slug_at(family : String, effort : String, fast : Bool) -> String {
  let fast = if family == "claude-opus-5-5" {
    true
  } else if family.has_prefix("claude-fable-") || family.has_prefix("gemini-") {
    false
  } else {
    fast
  }
  "\{family}-\{effort}" + (if fast { "-fast" } else { "" })
}
