///|
/// A capture's format, told by its content, never its name.
#derive(Eq, Debug)
pub(all) enum Format {
  /// A V8 `.cpuprofile`: `nodes`, `samples`, `timeDeltas`.
  CpuProfile
  /// A Chrome trace: `traceEvents`, or a bare list of events.
  TraceEvents
  /// A V8 `.heapsnapshot`: `snapshot.meta`, flat `nodes` and `edges`.
  HeapSnapshot
}

///|
/// The format's name, as the answer and the database's `meta` say it.
pub fn Format::name(self : Format) -> String {
  match self {
    CpuProfile => "cpuprofile"
    TraceEvents => "trace"
    HeapSnapshot => "heapsnapshot"
  }
}

///|
/// What one frame's value counts: time for a profile or a trace, bytes for
/// a heap snapshot.
pub fn Format::unit(self : Format) -> String {
  match self {
    HeapSnapshot => "bytes"
    _ => "ms"
  }
}

///|
/// The format of a parsed capture, or `None`.
pub fn detect(json : Json) -> Format? {
  match json {
    Array(_) => Some(TraceEvents)
    Object(o) =>
      if o.get("snapshot") is Some(Object(_)) &&
        o.get("nodes") is Some(Array(_)) {
        Some(HeapSnapshot)
      } else if o.get("nodes") is Some(Array(_)) &&
        o.get("samples") is Some(Array(_)) {
        Some(CpuProfile)
      } else if o.get("traceEvents") is Some(Array(_)) {
        Some(TraceEvents)
      } else {
        None
      }
    _ => None
  }
}

///|
/// One table's rows, as text cells (a number is written as one).
#derive(Eq, Debug)
pub(all) struct Table {
  name : String
  columns : FixedArray[String]
  /// Which columns hold numbers.
  numeric : FixedArray[Bool]
  rows : Array[Array[String]]
}

///|
/// A capture made rows: its format, its tables, and its time or bytes by
/// frame, the largest first.
#derive(Eq, Debug)
pub(all) struct Loaded {
  format : Format
  tables : Array[Table]
  frames : Array[(String, Double)]
}

///|
/// The number `j` holds, 0 when it holds none.
fn num(j : Json?) -> Double {
  match j {
    Some(Number(n, ..)) => n
    _ => 0.0
  }
}

///|
/// The string `j` holds, empty when it holds none.
fn str(j : Json?) -> String {
  match j {
    Some(String(s)) => s
    _ => ""
  }
}

///|
/// `n` as a cell.
fn cell(n : Double) -> String {
  if n == n.floor() && n.abs() < 1.0e15 {
    n.to_int64().to_string()
  } else {
    n.to_string()
  }
}

///|
/// `values` summed by frame, the largest first, ties by name.
fn by_frame(values : Array[(String, Double)]) -> Array[(String, Double)] {
  let sums : Map[String, Double] = Map([])
  for v in values {
    sums[v.0] = sums.get(v.0).unwrap_or(0.0) + v.1
  }
  let out = sums.iter().collect()
  out.sort_by((a, b) => {
    let c = b.1.compare(a.1)
    if c != 0 {
      c
    } else {
      a.0.compare(b.0)
    }
  })
  out
}

///|
/// Makes a capture rows, or says why it cannot.
pub fn load(json : Json) -> Result[Loaded, String] {
  match detect(json) {
    Some(CpuProfile) => Ok(cpuprofile(json))
    Some(TraceEvents) => Ok(trace_events(json))
    Some(HeapSnapshot) => heap(json)
    None =>
      Err(
        "not a cpuprofile (`nodes`, `samples`), a trace (`traceEvents` or a list of events) or a heap snapshot (`snapshot`, `nodes`)",
      )
  }
}

///|
/// A cpuprofile's rows: each node with its frame and self time, each sample
/// with the time to the next (the last holds none), in ms.
fn cpuprofile(json : Json) -> Loaded {
  guard json is Object(o) &&
    o.get("nodes") is Some(Array(nodes)) &&
    o.get("samples") is Some(Array(samples)) else {
    return { format: CpuProfile, tables: [], frames: [], }
  }
  let deltas = match o.get("timeDeltas") {
    Some(Array(d)) => d.map(x => if x is Number(n, ..) { n } else { 0.0 })
    _ => []
  }
  let self_us : Map[Int32, Double] = Map([])
  let sample_rows = []
  for i, s in samples {
    let id = num(Some(s)).to_int()
    let us = if i + 1 < deltas.length() { deltas[i + 1] } else { 0.0 }
    self_us[id] = self_us.get(id).unwrap_or(0.0) + us
    sample_rows.push([
      cell(i.to_double()),
      cell(id.to_double()),
      cell(us / 1000.0),
    ])
  }
  let parent : Map[Int32, Int32] = Map([])
  for n in nodes {
    guard n is Object(n) else { continue }
    let id = num(n.get("id")).to_int()
    if n.get("children") is Some(Array(kids)) {
      for k in kids {
        parent[num(Some(k)).to_int()] = id
      }
    }
  }
  let node_rows = []
  let frames = []
  for n in nodes {
    guard n is Object(n) else { continue }
    let id = num(n.get("id")).to_int()
    let f = match n.get("callFrame") {
      Some(Object(f)) => f
      _ => Map([])
    }
    let name = match str(f.get("functionName")) {
      "" => "(anonymous)"
      s => s
    }
    let url = str(f.get("url"))
    let line = num(f.get("lineNumber")).to_int() + 1
    let ms = self_us.get(id).unwrap_or(0.0) / 1000.0
    node_rows.push([
      cell(id.to_double()),
      match parent.get(id) {
        Some(p) => cell(p.to_double())
        None => ""
      },
      name,
      url,
      cell(line.to_double()),
      cell(ms),
    ])
    frames.push((if url == "" { name } else { "\{name} (\{url}:\{line})" }, ms))
  }
  {
    format: CpuProfile,
    tables: [
      {
        name: "nodes",
        columns: ["id", "parent", "function", "url", "line", "self_ms"],
        numeric: [true, true, false, false, true, true],
        rows: node_rows,
      },
      {
        name: "samples",
        columns: ["seq", "node", "ms"],
        numeric: [true, true, true],
        rows: sample_rows,
      },
    ],
    frames: by_frame(frames),
  }
}

///|
/// A trace's rows: one per event, `ts` and `dur` in µs as written; a frame's
/// time is the sum of its complete (`X`) events' `dur`, in ms.
fn trace_events(json : Json) -> Loaded {
  let events = match json {
    Array(e) => e
    Object(o) =>
      match o.get("traceEvents") {
        Some(Array(e)) => e
        _ => []
      }
    _ => []
  }
  let rows = []
  let frames = []
  for e in events {
    guard e is Object(e) else { continue }
    let name = str(e.get("name"))
    let ph = str(e.get("ph"))
    let dur = num(e.get("dur"))
    rows.push([
      name,
      str(e.get("cat")),
      ph,
      cell(num(e.get("ts"))),
      cell(dur),
      cell(num(e.get("pid"))),
      cell(num(e.get("tid"))),
    ])
    if ph == "X" {
      frames.push((name, dur / 1000.0))
    }
  }
  {
    format: TraceEvents,
    tables: [
      {
        name: "events",
        columns: ["name", "cat", "ph", "ts", "dur", "pid", "tid"],
        numeric: [false, false, false, true, true, true, true],
        rows,
      },
    ],
    frames: by_frame(frames),
  }
}

///|
/// A heap snapshot's rows: one per node (its type, name, id and self size)
/// and per edge (from, type, name, to, by node index), read by the fields
/// its `snapshot.meta` names; a frame's bytes are its name's self sizes.
fn heap(json : Json) -> Result[Loaded, String] {
  guard json is Object(o) &&
    o.get("snapshot") is Some(Object(snap)) &&
    snap.get("meta") is Some(Object(meta)) &&
    meta.get("node_fields") is Some(Array(nf)) &&
    o.get("nodes") is Some(Array(nodes)) &&
    o.get("strings") is Some(Array(strings)) else {
    return Err(
      "a heap snapshot needs `snapshot.meta.node_fields`, `nodes` and `strings`",
    )
  }
  let fields = nf.map(f => str(Some(f)))
  let at = fn(name : String) { fields.search(name).unwrap_or(-1) }
  let (t, n, i, s, ec) = (
    at("type"),
    at("name"),
    at("id"),
    at("self_size"),
    at("edge_count"),
  )
  guard t >= 0 && n >= 0 && s >= 0 && ec >= 0 && fields.length() > 0 else {
    return Err("`node_fields` lacks one of type, name, self_size, edge_count")
  }
  let types = match meta.get("node_types") {
    Some(Array([Array(ts), ..])) => ts.map(x => str(Some(x)))
    _ => []
  }
  let text = fn(k : Int32) {
    if k >= 0 && k < strings.length() {
      str(Some(strings[k]))
    } else {
      ""
    }
  }
  let w = fields.length()
  let count = nodes.length() / w
  let node_rows = []
  let frames = []
  let edge_counts = []
  for k in 0..<count {
    let v = fn(f : Int32) {
      if f < 0 {
        0.0
      } else {
        num(Some(nodes[k * w + f]))
      }
    }
    let ty = v(t).to_int()
    let type_name = if ty >= 0 && ty < types.length() {
      types[ty]
    } else {
      ty.to_string()
    }
    let name = text(v(n).to_int())
    node_rows.push([
      cell(k.to_double()),
      cell(v(i)),
      type_name,
      name,
      cell(v(s)),
      cell(v(ec)),
    ])
    edge_counts.push(v(ec).to_int())
    frames.push(
      (
        if type_name == "object" || type_name == "closure" {
          name
        } else {
          "(\{type_name}) \{name}"
        },
        v(s),
      ),
    )
  }
  let edge_rows = []
  if meta.get("edge_fields") is Some(Array(ef)) &&
    o.get("edges") is Some(Array(edges)) {
    let efs = ef.map(f => str(Some(f)))
    let ew = efs.length()
    let et = efs.search("type").unwrap_or(-1)
    let en = efs.search("name_or_index").unwrap_or(-1)
    let eto = efs.search("to_node").unwrap_or(-1)
    let etypes = match meta.get("edge_types") {
      Some(Array([Array(ts), ..])) => ts.map(x => str(Some(x)))
      _ => []
    }
    let mut e = 0
    if ew > 0 && et >= 0 && en >= 0 && eto >= 0 {
      for from, c in edge_counts {
        for _ in 0..<c {
          if (e + 1) * ew > edges.length() {
            break
          }
          let ty = num(Some(edges[e * ew + et])).to_int()
          let type_name = if ty >= 0 && ty < etypes.length() {
            etypes[ty]
          } else {
            ty.to_string()
          }
          let raw = num(Some(edges[e * ew + en])).to_int()
          let name = if type_name == "element" || type_name == "hidden" {
            raw.to_string()
          } else {
            text(raw)
          }
          let to = num(Some(edges[e * ew + eto])).to_int() / w
          edge_rows.push([
            cell(from.to_double()),
            type_name,
            name,
            cell(to.to_double()),
          ])
          e += 1
        }
      }
    }
  }
  Ok({
    format: HeapSnapshot,
    tables: [
      {
        name: "nodes",
        columns: ["idx", "id", "type", "name", "self_size", "edge_count"],
        numeric: [true, true, false, false, true, true],
        rows: node_rows,
      },
      {
        name: "edges",
        columns: ["from_idx", "type", "name", "to_idx"],
        numeric: [true, false, false, true],
        rows: edge_rows,
      },
    ],
    frames: by_frame(frames),
  })
}

///|
/// `text` as a SQL string literal.
fn quote(text : String) -> String {
  "'" + text.replace_all(old="'", new="''") + "'"
}

///|
/// The SQL that writes `loaded` into an empty database: its tables, the
/// `frame_time(frame, value)` every format shares, and `meta(key, value)`
/// naming the format and the unit; in one transaction.
pub fn sql(loaded : Loaded) -> String {
  let out = StringBuilder()
  out.write_string("BEGIN;\n")
  out.write_string("CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT);\n")
  out.write_string(
    "INSERT INTO meta VALUES('format', \{quote(loaded.format.name())}), ('unit', \{quote(loaded.format.unit())});\n",
  )
  let tables = loaded.tables.copy()
  tables.push({
    name: "frame_time",
    columns: ["frame", "value"],
    numeric: [false, true],
    rows: loaded.frames.map(f => [f.0, cell(f.1)]),
  })
  for t in tables {
    let cols = t.columns
      .iter()
      .mapi((i, c) => "\{c} \{if t.numeric[i] { "REAL" } else { "TEXT" }}")
      .collect()
      .join(", ")
    out.write_string("CREATE TABLE \{t.name}(\{cols});\n")
    for i, r in t.rows {
      if i % 500 == 0 {
        if i > 0 {
          out.write_string(";\n")
        }
        out.write_string("INSERT INTO \{t.name} VALUES")
      } else {
        out.write_string(",")
      }
      let cells = r
        .mapi((j, c) => {
          if t.numeric[j] {
            if c == "" {
              "NULL"
            } else {
              c
            }
          } else {
            quote(c)
          }
        })
        .join(", ")
      out.write_string("(\{cells})")
    }
    if t.rows.length() > 0 {
      out.write_string(";\n")
    }
  }
  out.write_string("COMMIT;\n")
  out.to_string()
}

///|
/// The rows each table holds, `frame_time` among them.
pub fn counts(loaded : Loaded) -> Map[String, Int32] {
  let out : Map[String, Int32] = Map([])
  for t in loaded.tables {
    out[t.name] = t.rows.length()
  }
  out["frame_time"] = loaded.frames.length()
  out
}

///|
/// One frame's value before and after, and the change.
#derive(Eq, Debug, ToJson)
pub(all) struct Change {
  frame : String
  before : Double
  after : Double
  delta : Double
}

///|
/// The most changes `diff` answers.
pub let max_changes : Int32 = 20

///|
/// Two captures compared frame by frame: the totals, and the frames whose
/// value changed most, at most `max_changes`, the largest change first.
pub fn diff(
  a : Array[(String, Double)],
  b : Array[(String, Double)],
) -> (Double, Double, Array[Change]) {
  let before : Map[String, Double] = Map([])
  let after : Map[String, Double] = Map([])
  for f in a {
    before[f.0] = before.get(f.0).unwrap_or(0.0) + f.1
  }
  for f in b {
    after[f.0] = after.get(f.0).unwrap_or(0.0) + f.1
  }
  let names = before.keys().collect()
  for k in after.keys() {
    if !before.contains(k) {
      names.push(k)
    }
  }
  let changes = names
    .map(k => {
      let x = before.get(k).unwrap_or(0.0)
      let y = after.get(k).unwrap_or(0.0)
      { frame: k, before: x, after: y, delta: y - x, }
    })
    .filter(c => c.delta != 0.0)
  changes.sort_by((p, q) => {
    let c = q.delta.abs().compare(p.delta.abs())
    if c != 0 {
      c
    } else {
      p.frame.compare(q.frame)
    }
  })
  let total = fn(m : Map[String, Double]) {
    m.values().fold(init=0.0, (s, v) => s + v)
  }
  (
    total(before),
    total(after),
    if changes.length() > max_changes {
      changes[:max_changes].to_owned()
    } else {
      changes
    },
  )
}

///|
/// What `trace` is asked: `load` an artifact into a database, or `diff`
/// two databases.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Ask {
  verb : String
  artifact : String
  db : String
  a : String
  b : String
  write : Bool
}
