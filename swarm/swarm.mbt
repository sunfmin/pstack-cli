///|
/// The statuses a result reports with, one of them.
pub let statuses : Array[String] = ["PASS", "ISSUES", "BLOCKED"]

///|
/// The method keys a measurement brief names, case ignored.
pub let method_keys : Array[String] = ["sample count", "one sample", "order"]

///|
/// The commit ids `text` names: each word of 7 to 40 hex digits with a
/// letter and a digit, once, in order.
pub fn shas(text : String) -> Array[String] {
  let out = []
  let word = StringBuilder()
  let flush = fn() {
    let w = word.to_string()
    if @evals.sha_like(w) && !out.contains(w) {
      out.push(w)
    }
    word.reset()
  }
  for c in text {
    if (c >= '0' && c <= '9') ||
      (c >= 'a' && c <= 'f') ||
      (c >= 'g' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') {
      word.write_char(c)
    } else {
      flush()
    }
  }
  flush()
  out
}

///|
/// The method lines of a brief: `<key>: <value>` for each of `method_keys`
/// it names, with the value.
pub fn method_of(brief : String) -> Array[(String, String)] {
  let out = []
  for line in brief.split("\n") {
    let line = line.trim(chars=" -*\t").to_owned()
    guard line.find(":") is Some(i) else { continue }
    let key = line[:i].trim(chars=" *").to_owned().to_lower()
    if method_keys.contains(key) {
      out.push((key, line[i + 1:].trim(chars=" *").to_owned()))
    }
  }
  out
}

///|
/// What a result lacks against its brief.
#derive(Eq, Debug, ToJson)
pub(all) struct Checked {
  /// The brief's SHAs the result does not name: a SHA counts as named when
  /// one names a prefix of the other, 7 characters at least.
  shas_missing : FixedArray[String]
  /// The brief's method keys whose value the result does not record.
  method_missing : FixedArray[String]
  /// The one status the result carries; `None` when none or several.
  status : String?
  /// What is wrong, empty when the result counts.
  faults : FixedArray[String]
}

///|
/// Checks a result against its brief.
pub fn check(brief : String, result : String) -> Checked {
  let named = shas(result)
  let shas_missing = shas(brief).filter(s => {
    !named.iter().any(r => r.has_prefix(s) || s.has_prefix(r))
  })
  let lower = result.to_lower()
  let method_missing = method_of(brief)
    .filter(m => !(lower.contains(m.0) && lower.contains(m.1.to_lower())))
    .map(m => m.0)
  let found = statuses.filter(s => has_word(result, s))
  let status = if found.length() == 1 { Some(found[0]) } else { None }
  let faults = []
  for s in shas_missing {
    faults.push("the result does not name the commit `\{s}` its brief names")
  }
  for m in method_missing {
    faults.push("the result does not record the brief's `\{m}`")
  }
  if found.length() == 0 {
    faults.push("the result carries none of PASS, ISSUES, BLOCKED")
  } else if found.length() > 1 {
    faults.push("the result carries more than one status: \{found.join(", ")}")
  }
  {
    shas_missing: FixedArray::from_array(shas_missing),
    method_missing: FixedArray::from_array(method_missing),
    status,
    faults: FixedArray::from_array(faults),
  }
}

///|
/// Whether `text` holds `word` whole: not inside a longer word.
fn has_word(text : String, word : String) -> Bool {
  let chars = text.to_array()
  let w = word.to_array()
  let alnum = fn(c : Char) {
    (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
  }
  for i in 0..<(chars.length() - w.length() + 1) {
    let mut same = true
    for j in 0..<w.length() {
      if chars[i + j] != w[j] {
        same = false
        break
      }
    }
    if same &&
      (i == 0 || !alnum(chars[i - 1])) &&
      (i + w.length() == chars.length() || !alnum(chars[i + w.length()])) {
      return true
    }
  }
  false
}
