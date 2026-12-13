///|
/// How a file's language writes a comment, from its extension: `//` and
/// `/* */` (C's family), `#` (shell, Python, Ruby, YAML, TOML), `--` (SQL,
/// Lua, Haskell), `<!--` (HTML, Markdown, XML); none for another.
pub fn markers(path : String) -> Array[String] {
  let name = match path.rev_find("/") {
    Some(i) => path[i + 1:].to_owned()
    None => path
  }
  let ext = match name.rev_find(".") {
    Some(i) => name[i + 1:].to_owned().to_lower()
    None => name.to_lower()
  }
  match ext {
    "c"
    | "h"
    | "cc"
    | "cpp"
    | "hpp"
    | "cs"
    | "go"
    | "java"
    | "js"
    | "jsx"
    | "mjs"
    | "cjs"
    | "ts"
    | "tsx"
    | "mts"
    | "cts"
    | "rs"
    | "swift"
    | "kt"
    | "kts"
    | "scala"
    | "dart"
    | "php"
    | "mbt"
    | "zig"
    | "css"
    | "scss"
    | "less"
    | "proto"
    | "groovy"
    | "m"
    | "mm"
    | "jsonc" => ["//", "/*", "*"]
    "sh"
    | "bash"
    | "zsh"
    | "fish"
    | "py"
    | "rb"
    | "pl"
    | "yaml"
    | "yml"
    | "toml"
    | "r"
    | "ex"
    | "exs"
    | "nix"
    | "dockerfile"
    | "makefile"
    | "mk"
    | "cmake"
    | "tf"
    | "conf"
    | "ini"
    | "gitignore"
    | "pkg" => ["#"]
    "sql" | "lua" | "hs" | "elm" => ["--"]
    "html" | "htm" | "xml" | "md" | "mdx" | "vue" | "svelte" | "svg" => ["<!--"]
    _ => []
  }
}

///|
/// The comment `text`, a line of `path`, holds: the whole line from its
/// marker when it opens with one, or what follows a marker set off by a
/// space after code (`x = 1 // why`); none when it holds none. A `#!`
/// line is a script's interpreter, no comment.
pub fn comment_in(path : String, text : String) -> String? {
  let t = text.trim(chars=" \t").to_owned()
  if t.has_prefix("#!") {
    return None
  }
  let ms = markers(path)
  for m in ms {
    if t.has_prefix(m) && !(m == "*" && t.has_prefix("*/") && t.length() == 2) {
      if m == "*" && !(t == "*" || t.has_prefix("* ") || t.has_prefix("*/")) {
        continue
      }
      return Some(t)
    }
  }
  for m in ms {
    if m == "*" || m == "<!--" {
      continue
    }
    match t.find(" " + m + " ") {
      Some(i) => return Some(t[i + 1:].to_owned())
      None => ()
    }
  }
  None
}

///|
/// The tags of a comment that name what kind it is: a license header, a
/// formatter or lint suppression, a TypeScript suppression, an issue link, a
/// constraint marker. A comment with none is plain prose.
pub fn tags(comment : String) -> Array[String] {
  let c = comment.to_lower()
  let out = []
  let has = fn(words : Array[String]) { words.iter().any(w => c.contains(w)) }
  if has(["license", "licence", "copyright", "spdx-license-identifier"]) {
    out.push("license")
  }
  if has([
      "prettier-ignore", "dprint-ignore", "fmt: off", "fmt: skip", "rustfmt::skip",
      "clang-format off",
    ]) {
    out.push("formatter")
  }
  if has([
      "eslint-disable", "biome-ignore", "oxlint-disable", "noqa", "nolint", "pylint:",
      "rubocop:disable", "swiftlint:disable", "nosonar", "type: ignore", "#[allow(",
      "@suppresswarnings", "shellcheck disable",
    ]) {
    out.push("lint-suppression")
  }
  if has(["@ts-ignore", "@ts-expect-error", "@ts-nocheck"]) {
    out.push("ts-suppression")
  }
  if has(["/issues/", "/pull/", "/browse/", "linear.app/"]) ||
    issue_ref(comment) {
    out.push("issue-link")
  }
  if has([
      "todo", "fixme", "hack", "xxx", "invariant", "safety:", "warning:", "note:",
      "must ", "never ",
    ]) {
    out.push("constraint")
  }
  out
}

///|
/// Whether `text` names an issue the way trackers do: `#123` or `ABC-123`.
fn issue_ref(text : String) -> Bool {
  let cs = text.to_array()
  for i, c in cs {
    if c == '#' &&
      i + 1 < cs.length() &&
      is_digit(cs[i + 1]) &&
      (i == 0 || !is_word(cs[i - 1])) {
      return true
    }
    if c == '-' && i > 1 && i + 1 < cs.length() && is_digit(cs[i + 1]) {
      let mut j = i - 1
      while j >= 0 && cs[j] >= 'A' && cs[j] <= 'Z' {
        j -= 1
      }
      if i - 1 - j >= 2 && (j < 0 || !is_word(cs[j])) {
        return true
      }
    }
  }
  false
}

///|
fn is_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
/// Whether `c` can be part of a word: a letter, digit or `_`.
pub fn is_word(c : Char) -> Bool {
  is_digit(c) || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

///|
/// One comment a change adds: where, its text, its tags.
#derive(Eq, Debug, ToJson)
pub(all) struct Comment {
  path : String
  line : Int32
  text : String
  tags : FixedArray[String]
}

///|
/// Every comment `files` add, on their new side, in order.
pub fn added_comments(files : Array[FileDiff]) -> Array[Comment] {
  let out = []
  for f in files {
    for h in f.hunks {
      for l in h.lines {
        if l.mark == Added && comment_in(f.path, l.text) is Some(c) {
          out.push({
            path: f.path,
            line: l.number,
            text: c,
            tags: FixedArray::from_array(tags(c)),
          })
        }
      }
    }
  }
  out
}

///|
/// The comment lines `files` delete, by file, in order: each file's path and
/// count, files with none left out.
pub fn removed_comments(files : Array[FileDiff]) -> Array[(String, Int32)] {
  let out = []
  for f in files {
    let mut n = 0
    for h in f.hunks {
      for l in h.lines {
        if l.mark == Deleted && comment_in(f.path, l.text) is Some(_) {
          n += 1
        }
      }
    }
    if n > 0 {
      out.push((f.path, n))
    }
  }
  out
}
