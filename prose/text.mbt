///|
/// One line of a Markdown text as the rules read it: its number from 1,
/// the text, whether it lies in a fenced block (and the block's language),
/// and its prose: code spans, link targets and URLs taken out.
#derive(Eq, Debug)
pub(all) struct Row {
  number : Int32
  text : String
  fenced : Bool
  lang : String
  prose : String
}

///|
/// `text` read into rows. A fence's own lines count as fenced.
pub fn rows(text : String) -> Array[Row] {
  let out = []
  let mut fence = ""
  let mut lang = ""
  for i, raw in text.split("\n").collect() {
    let line = raw.to_owned()
    let t = line.trim(chars=" \t").to_owned()
    let opens = t.has_prefix("```") || t.has_prefix("~~~")
    if fence == "" && opens {
      fence = t[:3].to_owned()
      lang = t[3:].to_owned().trim(chars=" ").to_owned().to_lower()
      out.push({ number: i + 1, text: line, fenced: true, lang, prose: "", })
      continue
    }
    if fence != "" {
      out.push({ number: i + 1, text: line, fenced: true, lang, prose: "", })
      if t.has_prefix(fence) {
        fence = ""
        lang = ""
      }
      continue
    }
    out.push({
      number: i + 1,
      text: line,
      fenced: false,
      lang: "",
      prose: prose_of(line),
    })
  }
  out
}

///|
/// `line` without its code spans, link targets (`](…)`) and URLs.
pub fn prose_of(line : String) -> String {
  let out = StringBuilder()
  let cs = line.to_array()
  let mut i = 0
  while i < cs.length() {
    let c = cs[i]
    if c == '`' {
      let mut j = i + 1
      while j < cs.length() && cs[j] != '`' {
        j += 1
      }
      out.write_string(" ")
      i = j + 1
      continue
    }
    if c == ']' && i + 1 < cs.length() && cs[i + 1] == '(' {
      let mut j = i + 2
      while j < cs.length() && cs[j] != ')' {
        j += 1
      }
      out.write_char(']')
      i = j + 1
      continue
    }
    if (c == 'h' || c == '<') && starts_url(cs, i) {
      let mut j = i
      while j < cs.length() && cs[j] != ' ' && cs[j] != ')' && cs[j] != '>' {
        j += 1
      }
      out.write_string(" ")
      i = if j < cs.length() && cs[j] == '>' { j + 1 } else { j }
      continue
    }
    out.write_char(c)
    i += 1
  }
  out.to_string()
}

///|
fn starts_url(cs : Array[Char], i : Int32) -> Bool {
  let rest = String::from_array(cs[i:i + min(9, cs.length() - i)].to_owned())
  rest.has_prefix("http://") ||
  rest.has_prefix("https://") ||
  rest.has_prefix("<http")
}

///|
/// Whether `c` is a letter: ASCII's, or any past Latin-1's symbols that is
/// no emoji.
pub fn is_letter(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c.to_int() > 0xBF && !is_emoji(c))
}

///|
/// The words of `text`: runs of letters, digits, `'` and `-`, lowercase.
pub fn words(text : String) -> Array[String] {
  let out = []
  let w = StringBuilder()
  for c in text {
    if is_letter(c) || (c >= '0' && c <= '9') || c == '\'' || c == '-' {
      w.write_char(c)
    } else if w.to_string() != "" {
      out.push(w.to_string().to_lower())
      w.reset()
    }
  }
  if w.to_string() != "" {
    out.push(w.to_string().to_lower())
  }
  out.map(x => x.trim(chars="'-").to_owned()).filter(x => x != "")
}

///|
/// Whether `phrase` (lowercase) stands in `text` as whole words, case
/// ignored.
pub fn finds(text : String, phrase : String) -> Bool {
  let cs = text.to_lower().to_array()
  let ps = phrase.to_array()
  let n = ps.length()
  for start = 0; start + n <= cs.length(); start = start + 1 {
    let mut hit = n > 0
    for k in 0..<n {
      if cs[start + k] != ps[k] {
        hit = false
        break
      }
    }
    if hit &&
      (start == 0 || !is_letter(cs[start - 1])) &&
      (start + n == cs.length() || !is_letter(cs[start + n])) {
      return true
    }
  }
  false
}

///|
/// Whether `word` is `stem` or one of its inflections: `-s`, `-es`, `-d`,
/// `-ed`, `-ing` (a final `e` dropped), `-ly`, `-ation`.
pub fn inflects(word : String, stem : String) -> Bool {
  if word == stem {
    return true
  }
  let base = if stem.has_suffix("e") {
    stem[:stem.length() - 1].to_owned()
  } else {
    stem
  }
  for suffix in ["s", "es", "d", "ed", "ing", "ly", "ation", "ations"] {
    if word == stem + suffix || word == base + suffix {
      return true
    }
  }
  false
}

///|
/// One sentence of a text: the line it starts on, its words, and the commas
/// in it.
#derive(Eq, Debug)
pub(all) struct Sentence {
  line : Int32
  words : Array[String]
  commas : Int32
}

///|
/// The sentences of the prose of `rows`: a blank line, a heading, a list
/// item or a fence ends one, as does a word ending in `.`, `?` or `!` (but
/// `e.g.`, `i.e.` and `etc.`).
pub fn sentences(rows : Array[Row]) -> Array[Sentence] {
  let out = []
  let mut words : Array[String] = []
  let mut commas = 0
  let mut start = 0
  let flush = fn() {
    if words.length() > 0 {
      out.push({ line: start, words, commas, })
    }
    words = []
    commas = 0
  }
  for r in rows {
    let t = r.prose.trim(chars=" \t").to_owned()
    if r.fenced || t == "" || t.has_prefix("#") || t.has_prefix("|") {
      flush()
      continue
    }
    let t = match item_body(t) {
      Some(body) => {
        flush()
        body
      }
      None => t
    }
    for raw in t.split(" ") {
      let w = raw.to_owned()
      if w == "" {
        continue
      }
      if words.length() == 0 {
        start = r.number
      }
      for c in w {
        if c == ',' {
          commas += 1
        }
      }
      words.push(w)
      let lw = w.to_lower().trim(chars="*_)\"'").to_owned()
      if (lw.has_suffix(".") || lw.has_suffix("?") || lw.has_suffix("!")) &&
        !(lw == "e.g." || lw == "i.e." || lw == "etc." || lw == "vs.") {
        flush()
      }
    }
  }
  flush()
  out
}

///|
/// The text of a list item, its marker taken off; none for another line.
pub fn item_body(t : String) -> String? {
  for m in ["- ", "* ", "+ "] {
    if t.has_prefix(m) {
      return Some(t[2:].to_owned())
    }
  }
  match t.find(". ") {
    Some(i) if i > 0 &&
      i <= 3 &&
      t[:i].to_owned().to_array().iter().all(c => c >= '0' && c <= '9') =>
      Some(t[i + 2:].to_owned())
    _ => None
  }
}

///|
/// The level and text of a Markdown heading; none for another line.
pub fn heading(row : Row) -> (Int32, String)? {
  if row.fenced {
    return None
  }
  let t = row.text
  let mut n = 0
  for c in t {
    if c == '#' {
      n += 1
    } else {
      break
    }
  }
  let cs = t.to_array()
  if n == 0 || n > 6 || n >= cs.length() || cs[n] != ' ' {
    return None
  }
  Some(
    (n, String::from_array(cs[n + 1:].to_owned()).trim(chars=" #").to_owned()),
  )
}

///|
/// The smaller of `a` and `b`.
pub fn min(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
/// The code spans of `text`, in order.
pub fn code_spans(text : String) -> Array[String] {
  let parts = text.split("`").map(s => s.to_owned()).collect()
  let out = []
  for i, p in parts {
    if i % 2 == 1 && i < parts.length() - 1 && p != "" {
      out.push(p)
    }
  }
  out
}
