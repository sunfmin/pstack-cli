///|
/// Every file under `dir`, at any depth, by its path relative to `dir`,
/// sorted; hidden ones too, `.git` aside, since a run's name can hide in
/// any of them (`files_under` leaves hidden ones out). `dir` a file
/// answers itself, as its name.
async fn every_file_under(dir : String) -> Array[String] {
  let out = []
  let kind = @fs.kind(dir) catch { _ => return out }
  if kind == Regular {
    return [""]
  }
  let names = @fs.readdir(dir, include_hidden=true, sort=true) catch {
    _ => return out
  }
  for name in names {
    if name == ".git" {
      continue
    }
    let path = "\{dir}/\{name}"
    match (@fs.kind(path, follow_symlink=false) catch { _ => continue }) {
      Regular => out.push(name)
      Directory =>
        for rel in every_file_under(path) {
          out.push("\{name}/\{rel}")
        }
      _ => ()
    }
  }
  out
}

///|
/// The text of `bytes`, or `None` when they are binary: a NUL byte, or
/// bytes that are not UTF-8.
fn text_of(bytes : Bytes) -> String? {
  if bytes.iter().any(b => b == b'\x00') {
    return None
  }
  Some(@utf8.decode(bytes)) catch {
    _ => None
  }
}

///|
/// The bytes of `path`; none when it cannot be read.
async fn bytes_of(path : String) -> Bytes {
  @fs.read_binary(path) catch {
    _ => b""
  }
}

///|
/// `eval blind-check`: every banned word in the candidate's directory
/// (each directory and file name, each text file's lines) and its prompt.
async fn eval_blind_check(ask : @evals.Ask) -> @core.Answer {
  if !is_dir(ask.dir) {
    return @core.Answer::refuse(
      NotFound,
      "no directory `\{ask.dir}`",
      "pass `--dir` the directory the candidate works in",
    )
  }
  let files = []
  for rel in every_file_under(ask.dir) {
    files.push((rel, text_of(bytes_of("\{ask.dir}/\{rel}"))))
  }
  let prompt = if ask.prompt == "" {
    None
  } else {
    match (Some(@fs.read_text(ask.prompt)) catch { _ => None }) {
      Some(p) => Some(p)
      None =>
        return @core.Answer::refuse(
          NotFound,
          "no prompt `\{ask.prompt}`",
          "pass `--prompt` the file holding the prompt the candidate gets",
        )
    }
  }
  let hits = @evals.blind_check(files, prompt)
  @core.Answer::report({
    "dir": js(ask.dir),
    "prompt": if ask.prompt == "" {
      Json::null()
    } else {
      js(ask.prompt)
    },
    "files": js(files.length()),
    "banned": js(@evals.banned),
    "clean": js(hits.is_empty()),
    "hits": js(hits),
  })
}

///|
/// `eval blind`: each run under `--runs` copied to `--out` under a shuffled
/// label, each text file blinded; the key beside it, never in it. It writes
/// only with `--write`, and never over what is there.
async fn eval_blind(ask : @evals.Ask) -> @core.Answer {
  if !is_dir(ask.runs) {
    return @core.Answer::refuse(
      NotFound,
      "no directory `\{ask.runs}`",
      "pass `--runs` the directory holding one entry per run",
    )
  }
  let key = "\{ask.out}.key.json"
  for p in [ask.out, key] {
    if (@fs.exists(p) catch { _ => false }) {
      return @core.Answer::refuse(
        Conflict,
        "`\{p}` is already there",
        "pass `--out` a path that does not exist: blinding never writes over a file",
      )
    }
  }
  let names = @fs.readdir(ask.runs, include_hidden=false, sort=true) catch {
    _ => []
  }
  let seed = if ask.seed == "" { @env.now().to_string() } else { ask.seed }
  let labels = @evals.labels(names, seed)
  let rows = []
  let writes : Array[(String, Bytes)] = []
  for l in labels {
    let (label, run) = l
    let strip = [run] +
      ask.strip.split(",").map(s => s.to_owned()).filter(s => s != "").collect()
    let mut shas = 0
    let mut hits = 0
    let mut notes = 0
    let mut binary = 0
    let files = every_file_under("\{ask.runs}/\{run}")
    for rel in files {
      let src = if rel == "" {
        "\{ask.runs}/\{run}"
      } else {
        "\{ask.runs}/\{run}/\{rel}"
      }
      let name = if rel == "" { run } else { rel }
      let dest = "\{ask.out}/\{label}/\{@evals.blind(name, strip, label).text}"
      let bytes = bytes_of(src)
      match text_of(bytes) {
        Some(text) => {
          let b = @evals.blind(text, strip, label)
          shas += b.shas
          hits += b.names
          notes += b.notes
          writes.push((dest, @utf8.encode(b.text)))
        }
        None => {
          binary += 1
          writes.push((dest, bytes))
        }
      }
    }
    rows.push(
      Json::object({
        "label": js(label),
        "files": js(files.length()),
        "shas": js(shas),
        "names": js(hits),
        "notes": js(notes),
        "binary_copied": js(binary),
      }),
    )
  }
  let key_json = Json::object({
    "seed": js(seed),
    "labels": Json::object(Map::from_array(labels.map(l => (l.0, js(l.1))))),
  })
  if ask.write {
    for w in writes {
      write_bytes(w.0, w.1) catch {
        e => return write_failed(w.0, e)
      }
    }
    write_whole(key, key_json.stringify(indent=2) + "\n") catch {
      e => return write_failed(key, e)
    }
  }
  @core.Answer::report({
    "runs": js(ask.runs),
    "out": js(ask.out),
    "key": js(key),
    "seed": js(seed),
    "written": js(ask.write),
    "labels": Json::array(rows),
    "undo": Json::array([
      js(
        "rm -r -- \{@decisions.shell_quote(ask.out)} \{@decisions.shell_quote(key)}",
      ),
    ]),
  })
}

///|
/// Writes `bytes` at `path`, its directory made first.
async fn write_bytes(path : String, bytes : Bytes) -> Unit {
  let dir = match path.rev_find("/") {
    Some(i) => path[:i].to_owned()
    None => "."
  }
  @fs.mkdir(dir, recursive=true, allow_existing=true)
  @fs.write_binary(path, bytes)
}

///|
/// `eval scorecard`: the recorded scores summed up a condition at a time,
/// and the pre-registered rule applied.
async fn eval_scorecard(ask : @evals.Ask) -> @core.Answer {
  let scores = read_json(ask.scores, "scores file") catch {
    Refuse(a) => return a
  }
  let rule = read_json(ask.rule, "rule file") catch { Refuse(a) => return a }
  let bad = fn(path : String, why : String) {
    @core.Answer::refuse(
      BadInput,
      "`\{path}`: \{why}",
      "write it as `eval --help` shows",
    )
  }
  let (runs, bytes) = match @evals.graded(scores) {
    Ok(g) => g
    Err(why) => return bad(ask.scores, why)
  }
  let rules = match @evals.rules(rule) {
    Ok(r) => r
    Err(why) => return bad(ask.rule, why)
  }
  let lines = @evals.scorecard(runs, bytes)
  let verdicts = @evals.apply(lines, rules)
  @core.Answer::report({
    "scorecard": Json::array(lines.map(l => line_json(l))),
    "verdicts": js(verdicts),
    "prune": js(verdicts.filter(v => !v.keep).map(v => v.candidate)),
  })
}

///|
/// A scorecard line, its optional fields `null` when unknown.
fn line_json(l : @evals.Line) -> Json {
  {
    "condition": js(l.condition),
    "runs": js(l.runs),
    "median": js(l.median),
    "min": js(l.min),
    "max": js(l.max),
    "spread": js(l.spread),
    "probe_pass_rate": @core.optional_json(l.probe_pass_rate),
    "bytes_before": @core.optional_json(l.bytes_before.map(b => b.to_double())),
    "bytes_after": @core.optional_json(l.bytes_after.map(b => b.to_double())),
  }
}
