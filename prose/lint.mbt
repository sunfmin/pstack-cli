///|
/// The rule sets `prose lint` takes, each a skill's lexical checks.
pub let rule_sets : Array[String] = [
  "unslop", "teach", "technical-writing", "ketchup",
]

///|
/// The longest a sentence that gives an instruction may run, in words (STE).
pub let instruction_words : Int32 = 20

///|
/// The longest any other sentence may run, in words (STE).
pub let sentence_words : Int32 = 25

///|
/// The most commas a sentence may hold (teach).
pub let max_commas : Int32 = 2

///|
/// The most words ketchup's what-happened part may run.
pub let what_happened_words : Int32 = 100

///|
/// About the most words one ketchup action item may run.
pub let item_words : Int32 = 30

///|
/// The most boxes one ketchup diagram may draw.
pub let diagram_boxes : Int32 = 6

///|
/// The most words one box of a ketchup diagram may hold.
pub let label_words : Int32 = 8

///|
/// One tell found: its rule's stable id, the line, what matched, and what
/// the rule asks.
#derive(Eq, Debug, ToJson)
pub(all) struct Finding {
  rule : String
  line : Int32
  found : String
  message : String
}

///|
/// Every tell in `text` of the rule sets named in `sets`. `missing` is each
/// path `path_candidates` found that the service did not find under the
/// root, for technical-writing's real paths.
pub fn lint(
  text : String,
  sets : Array[String],
  missing : Array[String],
) -> Array[Finding] {
  let rows = rows(text)
  let out = []
  if sets.contains("unslop") {
    unslop(rows, out)
  }
  if sets.contains("teach") {
    teach(rows, out)
  }
  if sets.contains("technical-writing") {
    technical(rows, missing, out)
  }
  if sets.contains("ketchup") {
    ketchup(rows, out)
  }
  out.sort_by((a, b) => a.line.compare(b.line))
  out
}

///|
/// How a rule of a table finds its tell in a line's prose.
priv enum Matcher {
  /// Each word that is one of these or an inflection of it.
  Stems(Array[String])
  /// Each of these phrases, as whole words, case ignored.
  Phrases(Array[String])
  /// Each of these marks, anywhere, case ignored.
  Marks(Array[String])
}

///|
/// A rule a table holds: its stable id, how it matches, what it asks.
priv struct Rule {
  id : String
  matcher : Matcher
  message : String
}

///|
/// A finding on `row` for each tell of each of `rules`, in order.
fn apply(rules : Array[Rule], row : Row, out : Array[Finding]) -> Unit {
  // trimmed, so a list item's marker is no spaced hyphen
  let lower = row.prose.trim(chars=" \t").to_lower()
  for rule in rules {
    let found = match rule.matcher {
      Stems(stems) =>
        words(row.prose).filter(w => stems.iter().any(s => inflects(w, s)))
      Phrases(phrases) => phrases.filter(p => finds(row.prose, p))
      Marks(marks) =>
        marks
        .filter(m => lower.contains(m))
        .map(m => m.trim(chars=" ").to_owned())
    }
    for f in found {
      out.push({
        rule: rule.id,
        line: row.number,
        found: f,
        message: rule.message,
      })
    }
  }
}

///|
/// unslop's rules that a word, a phrase or a mark finds.
let unslop_rules : Array[Rule] = [
  {
    id: "unslop-7",
    matcher: Stems([
      "additionally", "crucial", "delve", "enhance", "foster", "landscape", "pivotal",
      "showcase", "testament", "underscore", "vibrant",
    ]),
    message: "AI vocabulary: say it plainly",
  },
  {
    id: "unslop-8",
    matcher: Phrases([
      "serves as", "serve as", "served as", "stands as", "stand as", "boasts",
    ]),
    message: "say \"is\" or \"has\"",
  },
  {
    id: "unslop-13",
    matcher: Marks(["—", "–", " - ", " -- "]),
    message: "no dashes: use a period or a comma",
  },
  {
    id: "unslop-19",
    matcher: Marks(["‘", "’", "“", "”"]),
    message: "straight quotes",
  },
  {
    id: "unslop-20",
    matcher: Phrases([
      "i hope this helps", "hope this helps", "hope that helps", "let me know if",
      "happy to help", "glad to help", "feel free to", "as an ai",
    ]),
    message: "no chatbot phrases",
  },
  {
    id: "unslop-23",
    matcher: Phrases([
      "in order to", "it is important to note that", "it's important to note that",
      "it is worth noting that", "it's worth noting that", "it should be noted that",
      "due to the fact that", "at this point in time", "needless to say",
    ]),
    message: "cut filler",
  },
  {
    id: "unslop-26",
    matcher: Stems([
      "substrate", "wedge", "vector", "nexus", "primitive", "harness", "surface",
      "scaffolding", "paradigm", "ratchet", "flywheel",
    ]),
    message: "abstract metaphor noun: use the concrete word",
  },
  {
    id: "unslop-26",
    matcher: Phrases(["north star"]),
    message: "abstract metaphor noun: use the concrete word",
  },
  {
    id: "unslop-31",
    matcher: Stems(["utilize", "leverage"]),
    message: "use the plain word: \"use\"",
  },
]

///|
/// unslop's lexical rules, each by its stable number.
fn unslop(rows : Array[Row], out : Array[Finding]) -> Unit {
  let hedges = []
  for r in rows {
    if r.fenced {
      continue
    }
    apply(unslop_rules, r, out)
    let lower = r.prose.to_lower()
    if (finds(lower, "not just") || finds(lower, "not only")) &&
      finds(lower, "but") {
      out.push({
        rule: "unslop-9",
        line: r.number,
        found: "not just X, but Y",
        message: "state the point",
      })
    }
    let t = r.prose.trim(chars=" ").to_owned()
    if heading(r) is Some((_, h)) && title_case(h) {
      out.push({
        rule: "unslop-17",
        line: r.number,
        found: h,
        message: "sentence case headings",
      })
    }
    for c in r.prose {
      if is_emoji(c) {
        out.push({
          rule: "unslop-18",
          line: r.number,
          found: c.to_string(),
          message: "no decorative emojis",
        })
      }
    }
    let opening = match item_body(t) {
      Some(b) => b
      None => t
    }
    for
      p in [
        "great question", "good question", "you're right", "you're absolutely right",
        "absolutely", "excellent", "great catch", "good catch", "great point", "certainly",
      ] {
      let oc = opening.to_array()
      if opening.to_lower().has_prefix(p) &&
        (oc.length() == p.length() || !is_letter(oc[p.length()])) {
        out.push({
          rule: "unslop-22",
          line: r.number,
          found: p,
          message: "no praise or agreement openers: respond directly",
        })
      }
    }
    for w in words(r.prose) {
      if [
          "may", "might", "could", "perhaps", "possibly", "probably", "likely", "seems",
          "seem", "arguably", "somewhat",
        ].contains(w) {
        hedges.push((r.number, w))
      }
    }
  }
  if hedges.length() > 1 {
    out.push({
      rule: "unslop-24",
      line: hedges[1].0,
      found: hedges.map(h => h.1).join(", "),
      message: "\{hedges.length()} hedges, on lines \{hedges.map(h => h.0.to_string()).join(", ")}: one at most",
    })
  }
}

///|
/// Whether a heading is in title case: two or more of its words after the
/// first (small words, code and acronyms aside) start with a capital, and
/// none with a small letter.
pub fn title_case(heading : String) -> Bool {
  let small = [
    "a", "an", "the", "and", "or", "but", "of", "to", "in", "on", "at", "for", "by",
    "with", "from", "as", "is", "vs",
  ]
  let mut caps = 0
  let mut lower = 0
  let ws = prose_of(heading)
    .split(" ")
    .map(s => s.to_owned().trim(chars="*_:,.!?()\"'").to_owned())
    .filter(s => s != "")
    .collect()
  for i, w in ws {
    if i == 0 ||
      small.contains(w.to_lower()) ||
      !w.to_array().iter().all(is_letter) {
      continue
    }
    if w == w.to_upper() {
      continue
    }
    let c = w.to_array()[0]
    if c >= 'A' && c <= 'Z' {
      caps += 1
    } else {
      lower += 1
    }
  }
  caps >= 2 && lower == 0
}

///|
/// Whether `c` is an emoji, by its code point's block.
pub fn is_emoji(c : Char) -> Bool {
  let n = c.to_int()
  (n >= 0x1F300 && n <= 0x1FAFF) ||
  (n >= 0x1F000 && n <= 0x1F2FF) ||
  (n >= 0x2600 && n <= 0x27BF) ||
  n == 0x2B50 ||
  n == 0x2B55
}

///|
/// teach's rules that a phrase or a mark finds.
let teach_rules : Array[Rule] = [
  { id: "teach-dash", matcher: Marks(["—"]), message: "no em dashes", },
  {
    id: "teach-framing",
    matcher: Phrases([
      "tl;dr", "tldr", "the key insight", "the one idea to hold onto", "the thing to walk away with",
      "at its core", "the key takeaway",
    ]),
    message: "no framing labels: just say it",
  },
  {
    id: "teach-pacing",
    matcher: Phrases([
      "the sentence to nail", "the part worth slowing down on", "this is the tricky part",
      "here is where it gets interesting", "here's where it gets interesting", "say it back",
    ]),
    message: "no pacing theater: just say it",
  },
]

///|
/// teach's checks: no em dash, no framing label, no pacing theater, not
/// all lowercase, at most `max_commas` commas a sentence.
fn teach(rows : Array[Row], out : Array[Finding]) -> Unit {
  let mut upper = false
  let mut letters = 0
  for r in rows {
    if r.fenced {
      continue
    }
    apply(teach_rules, r, out)
    if r.prose.trim(chars=" *_.").to_lower() == "pause" {
      out.push({
        rule: "teach-pacing",
        line: r.number,
        found: "Pause",
        message: "no pacing theater: stop and let them respond",
      })
    }
    for c in r.prose {
      if c >= 'A' && c <= 'Z' {
        upper = true
      }
      if is_letter(c) {
        letters += 1
      }
    }
  }
  if !upper && letters >= 20 {
    out.push({
      rule: "teach-lowercase",
      line: 1,
      found: "all lowercase",
      message: "normal sentence case, not all lowercase",
    })
  }
  for s in sentences(rows) {
    if s.commas > max_commas {
      out.push({
        rule: "teach-commas",
        line: s.line,
        found: "\{s.commas} commas",
        message: "at most \{max_commas} commas a sentence: split it",
      })
    }
  }
}

///|
/// The verbs that open an instruction, for STE's shorter bound.
let imperatives : Array[String] = [
  "add", "avoid", "build", "call", "change", "check", "choose", "click", "configure",
  "copy", "create", "cut", "define", "delete", "do", "don't", "drop", "enter", "find",
  "fix", "give", "go", "install", "keep", "leave", "link", "list", "make", "move",
  "name", "never", "open", "pass", "pick", "put", "read", "remove", "replace", "run",
  "say", "see", "select", "set", "split", "start", "stop", "take", "test", "type",
  "update", "use", "write",
]

///|
/// technical-writing's rules that a phrase or a mark finds.
let technical_rules : Array[Rule] = [
  {
    id: "tw-banned-word",
    matcher: Phrases(["please", "simply", "easy", "easily", "quickly"]),
    message: "cut it: no \"please\", and never \"simply\", \"easy\" or \"quickly\"",
  },
  {
    id: "tw-semicolon",
    matcher: Marks([";"]),
    message: "use periods, not semicolons",
  },
  {
    id: "tw-dash",
    matcher: Marks(["—"]),
    message: "use periods, not em dashes",
  },
  {
    id: "tw-plural-s",
    matcher: Marks(["(s)"]),
    message: "no \"(s)\": pick one number",
  },
  {
    id: "tw-latin",
    matcher: Marks(["e.g.", "i.e.", "etc.", "viz.", "cf.", "et al."]),
    message: "no Latin abbreviations",
  },
]

///|
/// technical-writing's checks: its banned words and marks, its headings,
/// STE's sentence bounds, code indented with tabs, and real paths.
fn technical(
  rows : Array[Row],
  missing : Array[String],
  out : Array[Finding],
) -> Unit {
  let mut h1 = 0
  let mut level = 0
  let mut block_spaces = 0
  let mut block_line = 0
  for r in rows {
    if r.fenced {
      let t = r.text.trim(chars=" \t").to_owned()
      if t.has_prefix("```") || t.has_prefix("~~~") {
        if block_spaces > 0 {
          out.push({
            rule: "tw-code-indent",
            line: block_line,
            found: "\{block_spaces} lines",
            message: "indent code snippets with tabs",
          })
        }
        block_spaces = 0
        block_line = 0
      } else if r.text.has_prefix("  ") {
        if block_spaces == 0 {
          block_line = r.number
        }
        block_spaces += 1
      }
      continue
    }
    apply(technical_rules, r, out)
    if slash(r.prose) {
      out.push({
        rule: "tw-slash",
        line: r.number,
        found: "/",
        message: "no slashes: say which, or write both",
      })
    }
    match heading(r) {
      Some((n, h)) => {
        if n == 1 {
          h1 += 1
          if h1 == 2 {
            out.push({
              rule: "tw-h1",
              line: r.number,
              found: h,
              message: "one h1 per page",
            })
          }
        }
        if level > 0 && n > level + 1 {
          out.push({
            rule: "tw-heading-skip",
            line: r.number,
            found: h,
            message: "h\{level} then h\{n}: no skipped levels",
          })
        }
        level = n
        if title_case(h) {
          out.push({
            rule: "tw-heading-case",
            line: r.number,
            found: h,
            message: "headings in sentence case",
          })
        }
      }
      None => ()
    }
    for p in path_candidates(r.text) {
      if missing.contains(p) {
        out.push({
          rule: "tw-missing-path",
          line: r.number,
          found: p,
          message: "no such path under the root: write real paths",
        })
      }
    }
  }
  for s in sentences(rows) {
    let first = s.words[0].to_lower().trim(chars="*_\"'").to_owned()
    let instruction = imperatives.contains(first)
    let bound = if instruction { instruction_words } else { sentence_words }
    if s.words.length() > bound {
      out.push({
        rule: if instruction {
          "tw-long-instruction"
        } else {
          "tw-long-sentence"
        },
        line: s.line,
        found: "\{s.words.length()} words",
        message: "over \{bound} words: split it",
      })
    }
  }
}

///|
/// Whether `prose` joins two words with a slash, as `and/or` does.
fn slash(prose : String) -> Bool {
  let cs = prose.to_array()
  for i, c in cs {
    if c == '/' &&
      i > 0 &&
      i + 1 < cs.length() &&
      is_letter(cs[i - 1]) &&
      is_letter(cs[i + 1]) {
      return true
    }
  }
  false
}

///|
/// The paths `line`'s code spans name: a span with no space, holding a `/`
/// or starting `./`, that is no URL, absolute path, glob or placeholder.
pub fn path_candidates(line : String) -> Array[String] {
  let out = []
  for p in code_spans(line) {
    if p.contains(" ") ||
      !p.contains("/") ||
      p.contains("://") ||
      p.has_prefix("/") ||
      p.has_prefix("~") ||
      p.has_prefix("-") {
      continue
    }
    if ["*", "<", "{", "$", "@", ":", "="].iter().any(m => p.contains(m)) {
      continue
    }
    if !out.contains(p) {
      out.push(p)
    }
  }
  out
}

///|
/// ketchup's budgets: the what-happened part under `what_happened_words`,
/// each action item about `item_words`, each diagram at most
/// `diagram_boxes` boxes of at most `label_words` words. Pictures, diagrams
/// and code are not counted.
fn ketchup(rows : Array[Row], out : Array[Finding]) -> Unit {
  let marker = rows.search_by(r => {
    !r.fenced && r.prose.to_lower().contains("action item")
  })
  let end = marker.unwrap_or(rows.length())
  let mut happened = 0
  for r in rows[:end] {
    if !r.fenced &&
      !r.text.contains("![") &&
      !r.text.contains("<img") &&
      !r.text.contains("<video") {
      happened += words(r.prose).length()
    }
  }
  if happened > what_happened_words {
    out.push({
      rule: "ketchup-what-happened",
      line: 1,
      found: "\{happened} words",
      message: "what happened runs over \{what_happened_words} words: say less of the story",
    })
  }
  if marker is Some(m) {
    let mut item_line = 0
    let mut item = 0
    let close = fn(line : Int32, n : Int32) {
      if line > 0 && n > item_words {
        out.push({
          rule: "ketchup-item",
          line,
          found: "\{n} words",
          message: "an item runs over about \{item_words} words",
        })
      }
    }
    for r in rows[m + 1:] {
      if r.fenced {
        continue
      }
      let t = r.prose.trim(chars=" \t").to_owned()
      match item_body(t) {
        Some(body) => {
          close(item_line, item)
          item_line = r.number
          item = words(body).length()
        }
        None =>
          if t == "" || t.has_prefix("#") {
            close(item_line, item)
            item_line = 0
            item = 0
          } else if item_line > 0 {
            item += words(t).length()
          }
      }
    }
    close(item_line, item)
  }
  let mut i = 0
  while i < rows.length() {
    let r = rows[i]
    if r.fenced &&
      r.lang == "mermaid" &&
      r.text.trim(chars=" ").has_prefix("```") {
      let body = []
      let mut j = i + 1
      while j < rows.length() && !rows[j].text.trim(chars=" ").has_prefix("```") {
        body.push(rows[j].text)
        j += 1
      }
      let (nodes, labels) = mermaid(body)
      if nodes > diagram_boxes {
        out.push({
          rule: "ketchup-diagram-boxes",
          line: r.number,
          found: "\{nodes} boxes",
          message: "at most \{diagram_boxes} boxes a diagram",
        })
      }
      for l in labels {
        if words(l).length() > label_words {
          out.push({
            rule: "ketchup-diagram-words",
            line: r.number,
            found: l,
            message: "at most \{label_words} words a box",
          })
        }
      }
      i = j + 1
      continue
    }
    i += 1
  }
}

///|
/// The boxes of a Mermaid flowchart and their labels: each id an edge or a
/// shape names (`A[label]`, `B(label)`, `C{label}`), counted once.
pub fn mermaid(body : Array[String]) -> (Int32, Array[String]) {
  let keywords = [
    "graph", "flowchart", "subgraph", "end", "direction", "classdef", "class", "style",
    "click", "linkstyle", "td", "tb", "lr", "rl", "bt",
  ]
  let ids : Array[String] = []
  let labels = []
  for line in body {
    let t = line.trim(chars=" \t").to_owned()
    let first = t
      .split(" ")
      .next()
      .map(s => s.to_owned().to_lower())
      .unwrap_or("")
    if t == "" || t.has_prefix("%%") || keywords.contains(first) {
      continue
    }
    let cs = t.to_array()
    let rest = StringBuilder()
    let mut i = 0
    while i < cs.length() {
      let c = cs[i]
      if c == '[' || c == '(' || c == '{' || c == '|' {
        let close = match c {
          '[' => ']'
          '(' => ')'
          '{' => '}'
          _ => '|'
        }
        let mut j = i + 1
        let mut depth = 1
        while j < cs.length() {
          if cs[j] == c && c != '|' {
            depth += 1
          } else if cs[j] == close {
            depth -= 1
            if depth == 0 {
              break
            }
          }
          j += 1
        }
        let label = String::from_array(cs[i + 1:min(j, cs.length())].to_owned())
          .trim(chars="[](){}\"' ")
          .to_owned()
        if c != '|' && label != "" {
          labels.push(label)
        }
        rest.write_char(' ')
        i = j + 1
        continue
      }
      rest.write_char(
        if c == '-' ||
          c == '=' ||
          c == '.' ||
          c == '>' ||
          c == '<' ||
          c == '&' ||
          c == ';' {
          ' '
        } else {
          c
        },
      )
      i += 1
    }
    for tok in rest.to_string().split(" ") {
      let tok = tok.to_owned()
      if tok == "" || keywords.contains(tok.to_lower()) {
        continue
      }
      if tok
        .to_array()
        .iter()
        .all(c => is_letter(c) || (c >= '0' && c <= '9') || c == '_') &&
        !ids.contains(tok) {
        ids.push(tok)
      }
    }
  }
  (ids.length(), labels)
}
