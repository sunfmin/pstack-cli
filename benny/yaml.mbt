///|
/// Why a Benny file or value was refused: what is wrong, and where.
pub(all) suberror Bad {
  Bad(String)
}

///|
/// One line of YAML that holds something: its number, its indent and its
/// content, a trailing comment taken off.
priv struct Line {
  number : Int32
  indent : Int32
  content : String
}

///|
/// `chars[start:end]` as a string.
fn cut(chars : Array[Char], start : Int32, end : Int32) -> String {
  String::from_array(chars[start:end])
}

///|
/// The YAML Benny's files are written in, as JSON: block maps and lists by
/// indent (a list may sit at its key's indent), `- key: value` items, plain,
/// `"double"` and `'single'` quoted scalars, `[]`, `{}` and one-line flow
/// lists, numbers, `true`, `false` and `null`. Anchors, tags, multi-line
/// scalars and documents beyond the first are not Benny's and are refused,
/// the message naming the line.
pub fn parse_yaml(text : String) -> Json raise Bad {
  let lines = []
  let mut number = 0
  for raw in text.split("\n") {
    number += 1
    let chars : Array[Char] = raw.iter().collect()
    let mut indent = 0
    while indent < chars.length() && chars[indent] == ' ' {
      indent += 1
    }
    if indent < chars.length() && chars[indent] == '\t' {
      raise Bad("line \{number}: a tab indents it; YAML indents with spaces")
    }
    let content = strip_comment(chars[indent:].to_owned())
    if content == "" || content == "---" {
      continue
    }
    if content == "..." || content.has_prefix("--- ") {
      raise Bad("line \{number}: one document only")
    }
    lines.push({ number, indent, content, })
  }
  if lines.is_empty() {
    return Json::object(Map([]))
  }
  let at = Ref(0)
  let value = block(lines, at, lines[0].indent)
  if at.val < lines.length() {
    raise Bad("line \{lines[at.val].number}: indented where nothing opens it")
  }
  value
}

///|
/// `chars` without a comment (a `#` at the start or after a blank, outside
/// quotes) and without trailing blanks.
fn strip_comment(chars : Array[Char]) -> String {
  let mut quote : Char? = None
  let mut end = chars.length()
  for i, c in chars {
    match quote {
      Some(q) => if c == q { quote = None }
      None =>
        if c == '"' || c == '\'' {
          quote = Some(c)
        } else if c == '#' && (i == 0 || chars[i - 1] == ' ') {
          end = i
          break
        }
    }
  }
  cut(chars, 0, end).trim_end(chars=" \r").to_owned()
}

///|
/// Whether `line` is a list item.
fn is_item(line : Line) -> Bool {
  line.content == "-" || line.content.has_prefix("- ")
}

///|
/// The block that starts at `at`, indented `indent`: a list or a map.
fn block(
  lines : Array[Line],
  at : Ref[Int32],
  indent : Int32,
) -> Json raise Bad {
  if is_item(lines[at.val]) {
    list(lines, at, indent)
  } else {
    map(lines, at, indent)
  }
}

///|
/// A block list at `indent`.
fn list(lines : Array[Line], at : Ref[Int32], indent : Int32) -> Json raise Bad {
  let items = []
  while at.val < lines.length() &&
        lines[at.val].indent == indent &&
        is_item(lines[at.val]) {
    let line = lines[at.val]
    let rest = line.content.iter().drop(1).collect()
    let rest = String::from_array(rest).trim_start(chars=" ").to_owned()
    if rest == "" {
      at.val += 1
      items.push(nested(lines, at, indent))
    } else if key_split(rest) is Some(_) {
      // `- key: value`: a map whose keys sit where `key` does
      let inner = indent + line.content.iter().count() - rest.iter().count()
      lines[at.val] = { number: line.number, indent: inner, content: rest, }
      items.push(map(lines, at, inner))
    } else {
      at.val += 1
      items.push(scalar(rest, line.number))
    }
  }
  Json::array(items)
}

///|
/// The value under a key or a dash with nothing after it: the block indented
/// past `indent`, or null.
fn nested(
  lines : Array[Line],
  at : Ref[Int32],
  indent : Int32,
) -> Json raise Bad {
  if at.val < lines.length() && lines[at.val].indent > indent {
    block(lines, at, lines[at.val].indent)
  } else {
    Json::null()
  }
}

///|
/// A block map at `indent`.
fn map(lines : Array[Line], at : Ref[Int32], indent : Int32) -> Json raise Bad {
  let out : Map[String, Json] = Map([])
  while at.val < lines.length() && lines[at.val].indent == indent {
    let line = lines[at.val]
    if is_item(line) {
      raise Bad("line \{line.number}: a list item where a key belongs")
    }
    guard key_split(line.content) is Some((key, rest)) else {
      raise Bad("line \{line.number}: `\{line.content}` is no `key: value`")
    }
    if out.contains(key) {
      raise Bad("line \{line.number}: the key `\{key}` twice")
    }
    at.val += 1
    let value = if rest != "" {
      scalar(rest, line.number)
    } else if at.val < lines.length() &&
      lines[at.val].indent == indent &&
      is_item(lines[at.val]) {
      list(lines, at, indent)
    } else {
      nested(lines, at, indent)
    }
    out[key] = value
  }
  if at.val < lines.length() && lines[at.val].indent > indent {
    raise Bad("line \{lines[at.val].number}: indented where nothing opens it")
  }
  Json::object(out)
}

///|
/// `content` as `key: rest`: the key unquoted, the rest trimmed; `None` when
/// it is not one.
fn key_split(content : String) -> (String, String)? {
  let chars : Array[Char] = content.iter().collect()
  let mut quote : Char? = None
  for i, c in chars {
    match quote {
      Some(q) => if c == q { quote = None }
      None =>
        if (c == '"' || c == '\'') && i == 0 {
          quote = Some(c)
        } else if c == ':' && (i + 1 == chars.length() || chars[i + 1] == ' ') {
          let key = unquote(cut(chars, 0, i).trim(chars=" ").to_owned())
          if key == "" {
            return None
          }
          let rest = cut(chars, i + 1, chars.length())
            .trim(chars=" ")
            .to_owned()
          return Some((key, rest))
        }
    }
  }
  None
}

///|
/// `text` without the quotes around it, when it has a matching pair.
fn unquote(text : String) -> String {
  let chars : Array[Char] = text.iter().collect()
  let n = chars.length()
  if n >= 2 && (chars[0] == '"' || chars[0] == '\'') && chars[n - 1] == chars[0] {
    cut(chars, 1, n - 1)
  } else {
    text
  }
}

///|
/// A scalar or a one-line flow list, as JSON.
fn scalar(text : String, number : Int32) -> Json raise Bad {
  if text.has_prefix("&") || text.has_prefix("*") || text.has_prefix("!") {
    raise Bad("line \{number}: anchors, aliases and tags are not read here")
  }
  if text.has_prefix("|") || text.has_prefix(">") {
    raise Bad("line \{number}: multi-line scalars are not read here")
  }
  if text == "{}" {
    return Json::object(Map([]))
  }
  if text.has_prefix("{") {
    raise Bad("line \{number}: flow maps other than `{}` are not read here")
  }
  if text.has_prefix("[") {
    guard text.has_suffix("]") else {
      raise Bad("line \{number}: a flow list ends on its line")
    }
    let inner = unquote_brackets(text)
    if inner == "" {
      return Json::array([])
    }
    let items = []
    for part in inner.split(",") {
      items.push(scalar(part.trim(chars=" ").to_owned(), number))
    }
    return Json::array(items)
  }
  if text.has_prefix("\"") {
    guard text.length() >= 2 && text.has_suffix("\"") else {
      raise Bad("line \{number}: a quoted scalar ends on its line")
    }
    let parsed = Some(@json.parse(text)) catch { _ => None }
    guard parsed is Some(String(s)) else {
      raise Bad("line \{number}: `\{text}` is no quoted string")
    }
    return Json::string(s)
  }
  if text.has_prefix("'") {
    guard text.length() >= 2 && text.has_suffix("'") else {
      raise Bad("line \{number}: a quoted scalar ends on its line")
    }
    return Json::string(unquote(text).replace_all(old="''", new="'"))
  }
  match text {
    "true" => return Json::boolean(true)
    "false" => return Json::boolean(false)
    "null" | "~" => return Json::null()
    _ => ()
  }
  let numeric = text
    .iter()
    .all(c => (c >= '0' && c <= '9') || c == '-' || c == '.')
  if numeric {
    let parsed = Some(@json.parse(text)) catch { _ => None }
    if parsed is Some(Number(_, ..) as n) {
      return n
    }
  }
  Json::string(text)
}

///|
/// What a flow list holds between its brackets, trimmed.
fn unquote_brackets(text : String) -> String {
  let chars : Array[Char] = text.iter().collect()
  cut(chars, 1, chars.length() - 1).trim(chars=" ").to_owned()
}
