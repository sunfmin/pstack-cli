///|
/// The log's header row, without its newline.
pub let header : String = "ts\tphase\tdecision\twhy\tevidence\tresult"

///|
/// The cells a row has.
pub let columns : Int32 = 6

///|
/// A cell as log.sh writes it: each tab, newline and carriage return a
/// space, so it stays one cell on one line; and a quote before a first
/// character a spreadsheet reads as a formula (`=`, `+`, `-`, `@`).
pub fn clean(cell : String) -> String {
  let out = StringBuilder()
  for c in cell {
    out.write_char(if c == '\t' || c == '\n' || c == '\r' { ' ' } else { c })
  }
  let cleaned = out.to_string()
  if formula_lead(cleaned) {
    "'" + cleaned
  } else {
    cleaned
  }
}

///|
/// Whether a spreadsheet would read `cell` as a formula.
fn formula_lead(cell : String) -> Bool {
  cell.has_prefix("=") ||
  cell.has_prefix("+") ||
  cell.has_prefix("-") ||
  cell.has_prefix("@")
}

///|
/// A row: `ts`, then the five cells, each cleaned, ended by a newline.
pub fn row(
  ts : String,
  phase : String,
  decision : String,
  why : String,
  evidence : String,
  result : String,
) -> String {
  [
    ts,
    clean(phase),
    clean(decision),
    clean(why),
    clean(evidence),
    clean(result),
  ].join("\t") +
  "\n"
}

///|
/// What appending `row` to a log holding `before` writes: the header first
/// when the log is empty, never twice; nothing when `row` is already its
/// last row, so the same append run twice appends once.
#derive(Eq, Debug)
pub(all) struct Append {
  /// The log's text after the append.
  after : String
  /// What the append adds at the end of `before`; empty when nothing.
  added : String
}

///|
/// The append of `row` to `before`.
pub fn append(before : String, row : String) -> Append {
  if before.has_suffix(row) &&
    (before.length() == row.length() || before.has_suffix("\n" + row)) {
    return { after: before, added: "", }
  }
  let added = if before.length() == 0 {
    header + "\n" + row
  } else if before.has_suffix("\n") {
    row
  } else {
    "\n" + row
  }
  { after: before + added, added, }
}

///|
/// The git blob id of the text an append added: what its undo checks is
/// still the log's tail before it cuts it.
pub fn tail_id(added : String) -> String {
  @digest.git_blob(added)
}

///|
/// Whether cutting `text` back to `size` characters takes off exactly the
/// text whose id is `tail`: an undo cuts nothing else.
pub fn may_cut(text : String, size : Int32, tail : String) -> Bool {
  size >= 0 && size <= text.length() && tail_id(text[size:].to_owned()) == tail
}

///|
/// What `decision check` finds in a log, at a line counted from 1.
#derive(Eq, Debug, ToJson)
pub(all) struct Finding {
  line : Int32
  finding : String
  fix : String
}

///|
/// One run's stretch of rows: from a `start` row (or the first row) to the
/// row before the next `start`, by line, with its first and last `ts`, and
/// who it is: its `start` row's evidence, empty for a first run without one.
#derive(Eq, Debug, ToJson)
pub(all) struct Run {
  first_line : Int32
  last_line : Int32
  first_ts : String
  last_ts : String
  by : String
}

///|
/// What a log holds: how many rows, what is wrong in it, its runs, and its
/// rows of six cells, in order (the header, a stray header and a row of
/// other than six cells, which `findings` names, left out).
#derive(Eq, Debug)
pub(all) struct Checked {
  rows : Int32
  findings : FixedArray[Finding]
  runs : FixedArray[Run]
  valid : FixedArray[Row]
}

///|
/// Checks a log's text: the header, six cells a row, each `ts` UTC ISO 8601,
/// no cell a spreadsheet reads as a formula, every `start` row with its
/// evidence; and splits it into runs at its `start` rows.
pub fn check(text : String) -> Checked {
  let findings = []
  let runs = []
  let valid = []
  let lines = text.split("\n").map(l => l.to_owned()).collect()
  if lines.length() > 0 && lines[lines.length() - 1] == "" {
    lines.pop() |> ignore
  }
  if lines.length() == 0 {
    return { rows: 0, findings: [], runs: [], valid: [], }
  }
  if lines[0] != header {
    findings.push({
      line: 1,
      finding: "the first line is not the header",
      fix: "start a log with the header `ts phase decision why evidence result`, tab-separated, as `decision log` writes it",
    })
  }
  let mut rows = 0
  let mut current : Run? = None
  for i in 1..<lines.length() {
    let n = i + 1
    let line = lines[i]
    if line == header {
      findings.push({
        line: n,
        finding: "a second header",
        fix: "leave it: the log is append-only; it is a stray header a network mount may write, and readers skip it",
      })
      continue
    }
    rows += 1
    let cells = line.split("\t").map(c => c.to_owned()).collect()
    if cells.length() != columns {
      findings.push({
        line: n,
        finding: "\{cells.length()} cells, not \{columns}",
        fix: "supersede it with a row `decision log` writes, which cleans each cell",
      })
      continue
    }
    valid.push({
      line: n,
      ts: cells[0],
      phase: cells[1],
      decision: cells[2],
      why: cells[3],
      evidence: cells[4],
      result: cells[5],
    })
    if !@clock.is_iso(cells[0]) {
      findings.push({
        line: n,
        finding: "`ts` is not UTC ISO 8601 (`YYYY-MM-DDTHH:MM:SSZ`)",
        fix: "supersede it with a row `decision log` writes, which stamps `ts`",
      })
    }
    for j in 1..<columns {
      if formula_lead(cells[j]) {
        findings.push({
          line: n,
          finding: "cell \{j + 1} starts with a character a spreadsheet runs as a formula",
          fix: "supersede it with a row `decision log` writes, which quotes such a cell",
        })
      }
    }
    if cells[1] == "start" && cells[4].trim(chars=" ").length() == 0 {
      findings.push({
        line: n,
        finding: "a `start` row with no evidence naming its run",
        fix: "supersede it with a `start` row whose evidence names this run, such as its agent id",
      })
    }
    match current {
      Some(run) if cells[1] != "start" =>
        current = Some({ ..run, last_line: n, last_ts: cells[0], })
      _ => {
        if current is Some(run) {
          runs.push(run)
        }
        current = Some({
          first_line: n,
          last_line: n,
          first_ts: cells[0],
          last_ts: cells[0],
          by: if cells[1] == "start" {
            cells[4]
          } else {
            ""
          },
        })
      }
    }
  }
  if current is Some(run) {
    runs.push(run)
  }
  {
    rows,
    findings: FixedArray::from_array(findings),
    runs: FixedArray::from_array(runs),
    valid: FixedArray::from_array(valid),
  }
}

///|
/// `arg` quoted for a POSIX shell, so an `undo` line runs as written.
pub fn shell_quote(arg : String) -> String {
  "'" + arg.replace_all(old="'", new="'\\''") + "'"
}

///|
/// What `decision` is asked: one of its verbs, on one log. Each field a verb
/// does not take is empty.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Ask {
  verb : String
  log : String
  ts : String
  phase : String
  decision : String
  why : String
  evidence : String
  result : String
  size : Int32
  tail : String
  write : Bool
  /// For `runs`: who this run is, as its `start` rows' evidence names it.
  run : String
  /// For `runs`: how many of the last rows to answer.
  last : Int32
  /// For `evidence`: the repository commits and relative paths resolve in.
  repo : String
}

///|
/// The `undo` of an append that took a log from `size` characters: the
/// `unlog` that cuts back exactly what it added, `tail`.
pub fn undo_append(
  binary : String,
  log : String,
  size : Int32,
  tail : String,
) -> String {
  "\{binary} decision unlog --log \{shell_quote(log)} --size \{size} --tail \{tail} --write"
}

///|
/// The `undo` of an unlog that cut `removed` off a log: the appends that
/// write its rows back, each with its own `ts`, the header aside.
pub fn undo_unlog(
  binary : String,
  log : String,
  removed : String,
) -> Array[String] {
  let out = []
  for line in removed.split("\n") {
    let line = line.to_owned()
    if line == "" || line == header {
      continue
    }
    let cells = line.split("\t").map(c => c.to_owned()).collect()
    if cells.length() != columns {
      continue
    }
    let q = cells.map(shell_quote)
    out.push(
      "\{binary} decision log --log \{shell_quote(log)} --ts \{q[0]} --phase \{q[1]} --decision \{q[2]} --why \{q[3]} --evidence \{q[4]} --result \{q[5]} --write",
    )
  }
  out
}
