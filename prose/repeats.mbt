///|
/// The shortest line or sentence `text repeats` compares, in characters
/// once normalized: shorter ones (a `---`, a lone word) repeat by chance.
pub let min_repeat_chars : Int32 = 20

///|
/// One place a repeated text stands.
#derive(Eq, Debug, ToJson)
pub(all) struct Place {
  file : String
  line : Int32
}

///|
/// One text found more than once: normalized, and every place it stands.
#derive(Eq, Debug, ToJson)
pub(all) struct Repeat {
  text : String
  places : FixedArray[Place]
}

///|
/// `text` as `text repeats` compares it: lowercase, its Markdown marks and
/// list markers taken off, its blanks collapsed, its ends' punctuation
/// trimmed.
pub fn normal(text : String) -> String {
  let t = text.trim(chars=" \t").to_owned()
  let t = match item_body(t) {
    Some(b) => b
    None => t
  }
  let out = StringBuilder()
  let mut blank = false
  for c in t.to_lower() {
    if c == '*' || c == '_' || c == '`' || c == '>' {
      continue
    }
    if c == ' ' || c == '\t' {
      blank = true
      continue
    }
    if blank && out.to_string() != "" {
      out.write_char(' ')
    }
    blank = false
    out.write_char(c)
  }
  out.to_string().trim(chars=" .,:;!?").to_owned()
}

///|
/// The units of one file: each sentence of each line outside a fence and
/// front matter, normalized, with its line, those under `min_repeat_chars`
/// left out.
pub fn units(text : String) -> Array[(String, Int32)] {
  let out = []
  let mut front = false
  for r in rows(text) {
    if r.number == 1 && r.text.trim(chars=" ") == "---" {
      front = true
      continue
    }
    if front {
      if r.text.trim(chars=" ") == "---" {
        front = false
      }
      continue
    }
    if r.fenced {
      continue
    }
    for part in r.text.split(". ") {
      let n = normal(part.to_owned())
      if n.length() >= min_repeat_chars {
        out.push((n, r.number))
      }
    }
  }
  out
}

///|
/// What `text repeats` answers: each text standing more than once across
/// or within `files` (path and text), and each file that has units and
/// whose every unit stands in another file too: a file with nothing new.
pub fn repeats(
  files : Array[(String, String)],
) -> (Array[Repeat], Array[String]) {
  let places : Map[String, Array[Place]] = Map([])
  let order = []
  let per_file = []
  for f in files {
    let us = units(f.1)
    per_file.push((f.0, us))
    for u in us {
      match places.get(u.0) {
        Some(ps) => ps.push({ file: f.0, line: u.1, })
        None => {
          places[u.0] = [{ file: f.0, line: u.1, }]
          order.push(u.0)
        }
      }
    }
  }
  let found = []
  for t in order {
    let ps = places.get(t).unwrap_or([])
    if ps.length() > 1 {
      found.push({ text: t, places: FixedArray::from_array(ps), })
    }
  }
  let stale = []
  for pf in per_file {
    let (path, us) = pf
    if us.length() > 0 &&
      us
      .iter()
      .all(u => places.get(u.0).unwrap_or([]).iter().any(p => p.file != path)) {
      stale.push(path)
    }
  }
  (found, stale)
}
