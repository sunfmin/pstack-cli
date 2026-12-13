///|
/// Whether a line of code opens a conditional branch: `if`, `else`, `elif`,
/// `case`, `when`, `switch`, `match`, or a ternary's `?`-free kin, read from
/// its first words.
pub fn is_branch(text : String) -> Bool {
  let t = text.trim(chars=" \t}").to_owned()
  for
    w in [
      "if ", "if(", "else", "elif ", "case ", "when ", "switch ", "switch(", "match ",
      "default:", "unless ",
    ] {
    if t.has_prefix(w) {
      return true
    }
  }
  false
}

///|
/// Whether a line of code continues a chain of branches: an `else if`,
/// `elif`, `case`, `when` or `else`, the arm a feature adds to a chain.
pub fn continues_chain(text : String) -> Bool {
  let t = text.trim(chars=" \t}").to_owned()
  for w in ["else", "elif ", "case ", "when "] {
    if t.has_prefix(w) {
      return true
    }
  }
  false
}

///|
/// The counts of one change: files, lines and branches added and deleted.
#derive(Eq, Debug, ToJson)
pub(all) struct Counts {
  files : Int32
  files_added : Int32
  files_deleted : Int32
  added : Int32
  deleted : Int32
  branches_added : Int32
  branches_deleted : Int32
  /// Lines added and none deleted: the change subtracted nothing.
  adds_only : Bool
}

///|
/// One place a change grows a chain of branches by one arm, or adds a file.
#derive(Eq, Debug, ToJson)
pub(all) struct Place {
  path : String
  line : Int32
  text : String
}

///|
/// What `diff stat` answers of a diff: its counts, each file's, the arms it
/// adds to an existing chain, the scripts and skills it adds.
#derive(Eq, Debug)
pub(all) struct Stat {
  counts : Counts
  files : FixedArray[(FileDiff, Counts)]
  chain_growth : FixedArray[Place]
  new_scripts : FixedArray[Place]
  new_skills : FixedArray[String]
}

///|
/// The counts of `files`.
pub fn counts(files : Array[FileDiff]) -> Counts {
  let mut added = 0
  let mut deleted = 0
  let mut ba = 0
  let mut bd = 0
  let mut fa = 0
  let mut fd = 0
  for f in files {
    if f.status == "added" {
      fa += 1
    }
    if f.status == "deleted" {
      fd += 1
    }
    for h in f.hunks {
      for l in h.lines {
        match l.mark {
          Added => {
            added += 1
            if is_branch(l.text) {
              ba += 1
            }
          }
          Deleted => {
            deleted += 1
            if is_branch(l.text) {
              bd += 1
            }
          }
          Context => ()
        }
      }
    }
  }
  {
    files: files.length(),
    files_added: fa,
    files_deleted: fd,
    added,
    deleted,
    branches_added: ba,
    branches_deleted: bd,
    adds_only: added > 0 && deleted == 0,
  }
}

///|
/// `diff stat`'s reading of `files`: the counts, each file's, each arm added
/// next to an arm the change kept (a chain grown by one), each added file
/// that is a script (its mode executable, or its first line a `#!`), and
/// each added `SKILL.md`.
pub fn stat(files : Array[FileDiff]) -> Stat {
  let chain_growth = []
  let new_scripts = []
  let new_skills = []
  for f in files {
    for h in f.hunks {
      let kept = h.lines.iter().any(l => l.mark == Context && is_branch(l.text))
      if kept {
        for l in h.lines {
          if l.mark == Added && continues_chain(l.text) {
            chain_growth.push({ path: f.path, line: l.number, text: l.text, })
          }
        }
      }
    }
    if f.status == "added" {
      let first = match f.hunks.get(0) {
        Some(h) =>
          match h.lines.get(0) {
            Some(l) => l.text
            None => ""
          }
        None => ""
      }
      if f.mode == "100755" {
        new_scripts.push({ path: f.path, line: 1, text: "executable", })
      } else if first.has_prefix("#!") {
        new_scripts.push({ path: f.path, line: 1, text: first, })
      }
      if f.path == "SKILL.md" || f.path.has_suffix("/SKILL.md") {
        new_skills.push(f.path)
      }
    }
  }
  {
    counts: counts(files),
    files: FixedArray::from_array(files.map(f => (f, counts([f])))),
    chain_growth: FixedArray::from_array(chain_growth),
    new_scripts: FixedArray::from_array(new_scripts),
    new_skills: FixedArray::from_array(new_skills),
  }
}
