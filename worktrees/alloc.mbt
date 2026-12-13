///|
/// The most outputs one allocation makes.
pub let max_count : Int32 = 32

///|
/// Whether `name` may name an allocation: lowercase letters, digits, `.`,
/// `_` and `-`, not starting with `-` or `.`, so it is a safe branch and
/// directory name.
pub fn valid_name(name : String) -> Bool {
  name.length() > 0 &&
  !name.has_prefix("-") &&
  !name.has_prefix(".") &&
  name
  .iter()
  .all(c => {
    (c >= 'a' && c <= 'z') ||
    (c >= '0' && c <= '9') ||
    c == '-' ||
    c == '_' ||
    c == '.'
  })
}

///|
/// One output an allocation makes: its path, and its branch when it is a
/// worktree.
#derive(Eq, Debug, ToJson)
pub(all) struct Slot {
  path : String
  branch : String?
}

///|
/// The `count` outputs named `name`: in a repository, worktrees under
/// `<repo>/.worktrees/<name>-<n>` on branches `<name>-<n>`; elsewhere,
/// directories `<tmp>/<name>/candidate-<n>`.
pub fn slots(
  name : String,
  count : Int32,
  repo : String?,
  tmp : String,
) -> Array[Slot] {
  let out = []
  for n in 1..<=count {
    match repo {
      Some(r) =>
        out.push({
          path: "\{r}/.worktrees/\{name}-\{n}",
          branch: Some("\{name}-\{n}"),
        })
      None => out.push({ path: "\{tmp}/\{name}/candidate-\{n}", branch: None, })
    }
  }
  out
}

///|
/// A volume's use, as `df -Pk` reads it, in bytes.
#derive(Eq, Debug, ToJson)
pub(all) struct Volume {
  filesystem : String
  mount : String
  total_bytes : Int64
  used_bytes : Int64
  free_bytes : Int64
}

///|
/// The volume in `df -Pk`'s answer: its last line, `Filesystem 1024-blocks
/// Used Available Capacity Mounted-on`.
pub fn volume(df : String) -> Volume? {
  let lines = df
    .split("\n")
    .map(l => l.to_owned())
    .filter(l => l.trim(chars=" ") != "")
    .collect()
  guard lines.length() >= 2 else { return None }
  let cells = lines[lines.length() - 1]
    .split(" ")
    .map(c => c.to_owned())
    .filter(c => c != "")
    .collect()
  guard cells.length() >= 6 else { return None }
  let n = cells.length()
  let kb = fn(s : String) -> Int64? {
    let v = @string.parse_int64(s) catch { _ => return None }
    Some(v * 1024L)
  }
  // the filesystem may hold spaces: the five fields at the end are fixed
  match (kb(cells[n - 5]), kb(cells[n - 4]), kb(cells[n - 3])) {
    (Some(total_bytes), Some(used_bytes), Some(free_bytes)) =>
      Some({
        filesystem: cells[:n - 5].to_owned().join(" "),
        mount: cells[n - 1],
        total_bytes,
        used_bytes,
        free_bytes,
      })
    _ => None
  }
}
