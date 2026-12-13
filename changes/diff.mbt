///|
/// What a diff line does.
#derive(Eq, Debug)
pub(all) enum Mark {
  Added
  Deleted
  Context
}

///|
/// One line of a hunk: what it does, its number on the side it is on (the
/// new side for an added or context line, the old for a deleted one), and
/// its text without the mark.
#derive(Eq, Debug)
pub(all) struct Line {
  mark : Mark
  number : Int32
  text : String
}

///|
/// One hunk: where it starts and how long it is on each side, the enclosing
/// symbol git's hunk header names (empty when it names none), and its lines.
#derive(Eq, Debug)
pub(all) struct Hunk {
  old_start : Int32
  old_lines : Int32
  new_start : Int32
  new_lines : Int32
  symbol : String
  lines : FixedArray[Line]
}

///|
/// One file of a diff: its path (the new one; the old for a deletion),
/// `added`, `deleted` or `modified`, its new mode when the diff names one,
/// whether git called it binary, and its hunks.
#derive(Eq, Debug)
pub(all) struct FileDiff {
  path : String
  status : String
  mode : String
  binary : Bool
  hunks : FixedArray[Hunk]
}

///|
/// The lines of `diff` that `mark` marks.
pub fn FileDiff::count(self : FileDiff, mark : Mark) -> Int32 {
  let mut n = 0
  for h in self.hunks {
    for l in h.lines {
      if l.mark == mark {
        n += 1
      }
    }
  }
  n
}

///|
/// A unified diff, as `git diff` and `git log -p` print it with the `a/` and
/// `b/` prefixes, read into its files. A line it does not know is skipped.
pub fn parse(diff : String) -> Array[FileDiff] {
  let files : Array[FileDiff] = []
  let mut started = false
  let mut path = ""
  let mut status = ""
  let mut mode = ""
  let mut binary = false
  let hunks : Array[Hunk] = []
  let lines : Array[Line] = []
  let mut header : Hunk? = None
  let mut old_n = 0
  let mut new_n = 0
  let close_hunk = fn() {
    if header is Some(h) {
      hunks.push({ ..h, lines: FixedArray::from_array(lines), })
    }
    lines.clear()
    header = None
  }
  let close_file = fn() {
    close_hunk()
    if started {
      files.push({
        path,
        status,
        mode,
        binary,
        hunks: FixedArray::from_array(hunks),
      })
    }
    hunks.clear()
  }
  for raw in diff.split("\n") {
    let line = raw.to_owned()
    if line.has_prefix("diff --git ") {
      close_file()
      started = true
      path = git_header_path(line)
      status = "modified"
      mode = ""
      binary = false
      continue
    }
    if !started {
      continue
    }
    if line.has_prefix("@@ ") {
      if hunk_header(line) is Some(h) {
        close_hunk()
        header = Some(h)
        old_n = h.old_start
        new_n = h.new_start
      }
      continue
    }
    if header is None {
      if line.has_prefix("new file mode ") {
        status = "added"
        mode = line[14:].to_owned()
      } else if line.has_prefix("deleted file mode ") {
        status = "deleted"
      } else if line.has_prefix("new mode ") {
        mode = line[9:].to_owned()
      } else if line.has_prefix("Binary files ") || line == "GIT binary patch" {
        binary = true
      } else if line.has_prefix("+++ b/") {
        path = unquote(line[6:].to_owned())
      } else if line.has_prefix("--- a/") && status == "deleted" {
        path = unquote(line[6:].to_owned())
      }
      continue
    }
    let text = line[1:].to_owned()
    if line.has_prefix("+") {
      lines.push({ mark: Added, number: new_n, text, })
      new_n += 1
    } else if line.has_prefix("-") {
      lines.push({ mark: Deleted, number: old_n, text, })
      old_n += 1
    } else if line.has_prefix(" ") {
      lines.push({ mark: Context, number: new_n, text, })
      old_n += 1
      new_n += 1
    } else if !line.has_prefix("\\") {
      close_hunk()
    }
  }
  close_file()
  files
}

///|
/// The new path a `diff --git a/<old> b/<new>` header names.
fn git_header_path(line : String) -> String {
  let rest = line[11:].to_owned()
  match rest.rev_find(" b/") {
    Some(i) => unquote(rest[i + 3:].to_owned())
    None =>
      match rest.rev_find(" \"b/") {
        Some(i) => unquote("\"" + rest[i + 4:].to_owned())
        None => rest
      }
  }
}

///|
/// `path` without the quotes git puts around a path with unusual characters.
fn unquote(path : String) -> String {
  let p = if path.has_prefix("\"") { path[1:].to_owned() } else { path }
  let p = if p.has_suffix("\"") { p[:p.length() - 1].to_owned() } else { p }
  let p = if p.has_suffix("\t") { p[:p.length() - 1].to_owned() } else { p }
  p
}

///|
/// A hunk header, `@@ -a,b +c,d @@ symbol`, read.
fn hunk_header(line : String) -> Hunk? {
  guard line[3:].to_owned().find(" @@") is Some(end) else { return None }
  let ranges = line[3:3 + end].to_owned()
  let symbol = line[3 + end + 3:].to_owned().trim(chars=" ").to_owned()
  let parts = ranges.split(" ").map(s => s.to_owned()).collect()
  guard parts.length() == 2 &&
    parts[0].has_prefix("-") &&
    parts[1].has_prefix("+") else {
    return None
  }
  let (os, ol) = range(parts[0][1:].to_owned())
  let (ns, nl) = range(parts[1][1:].to_owned())
  Some({
    old_start: os,
    old_lines: ol,
    new_start: ns,
    new_lines: nl,
    symbol,
    lines: [],
  })
}

///|
/// `start,lines` (`lines` 1 when not given), read.
fn range(text : String) -> (Int32, Int32) {
  match text.find(",") {
    Some(i) => (int(text[:i].to_owned()), int(text[i + 1:].to_owned()))
    None => (int(text), 1)
  }
}

///|
/// `text` as an integer; 0 when it is none.
pub fn int(text : String) -> Int32 {
  @string.parse_int(text) catch {
    _ => 0
  }
}
