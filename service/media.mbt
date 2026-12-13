///|
/// The refusal of a path a write would go over.
fn already_there(path : String, option : String) -> @core.Answer {
  @core.Answer::refuse(
    Conflict,
    "`\{path}` is already there",
    "pass `--\{option}` a path that does not exist: this command never writes over a file",
  )
}

///|
/// Whether `path` is there.
async fn there(path : String) -> Bool {
  @fs.exists(path) catch {
    _ => false
  }
}

///|
/// `trace load`: the artifact told by its content, made rows, and written
/// into a new sqlite database with `--write`.
async fn trace_load(ask : @traces.Ask) -> @core.Answer {
  let bytes = @fs.read_binary(ask.artifact) catch {
    _ =>
      return @core.Answer::refuse(
        NotFound,
        "no artifact `\{ask.artifact}`",
        "pass `--artifact` the capture's path",
      )
  }
  let gz = bytes.length() > 2 && bytes[0] == b'\x1f' && bytes[1] == b'\x8b'
  let text = if gz {
    let (code, out) = tool("gzip", ["-dc", ask.artifact])
    if code != 0 {
      return @core.Answer::refuse(
        BadInput,
        "`\{ask.artifact}` starts as gzip, and `gzip -dc` could not read it",
        "pass a whole capture",
      )
    }
    out
  } else {
    @utf8.decode_lossy(bytes)
  }
  let json = @json.parse(text) catch {
    e =>
      return @core.Answer::refuse(
        BadInput,
        "`\{ask.artifact}` is not JSON: \{e}",
        "pass a cpuprofile, a trace or a heap snapshot; a spindump is read as text, by the agent",
      )
  }
  let loaded = match @traces.load(json) {
    Ok(l) => l
    Err(why) =>
      return @core.Answer::refuse(
        BadInput,
        "`\{ask.artifact}`: \{why}",
        "pass a cpuprofile, a trace or a heap snapshot",
      )
  }
  if there(ask.db) {
    return already_there(ask.db, "db")
  }
  if ask.write {
    let tmp = "\{ask.db}.pstack-cli.\{@env.now()}"
    let script = "\{tmp}.sql"
    write_whole(script, @traces.sql(loaded)) catch {
      e => return write_failed(script, e)
    }
    let (code, _) = tool("sqlite3", ["-bail", tmp, ".read \{script}"])
    @fs.remove(script, allow_missing=true) catch {
      _ => ()
    }
    if code != 0 {
      @fs.remove(tmp, allow_missing=true) catch {
        _ => ()
      }
      return @core.Answer::refuse(
        WriteFailed,
        "`sqlite3` could not write `\{ask.db}` (exit \{code})",
        "check the directory is writable, then run it again: nothing was left",
      )
    }
    @fs.rename(tmp, ask.db) catch {
      e => return write_failed(ask.db, e)
    }
  }
  @core.Answer::report({
    "artifact": js(ask.artifact),
    "format": js(loaded.format.name()),
    "unit": js(loaded.format.unit()),
    "db": js(ask.db),
    "rows": Json::object(
      Map::from_array(
        @traces.counts(loaded).iter().map(kv => (kv.0, js(kv.1))).collect(),
      ),
    ),
    "top": Json::array(
      loaded.frames
      .iter()
      .take(10)
      .map(f => Json::object({ "frame": js(f.0), "value": js(f.1) }))
      .collect(),
    ),
    "written": js(ask.write),
    "undo": Json::array([js("rm -- \{@decisions.shell_quote(ask.db)}")]),
  })
}

///|
/// A loaded database's unit and its `frame_time` rows, read with sqlite3;
/// the refusal when it is not one `trace load` wrote.
async fn frames_of(
  db : String,
) -> Result[(String, Array[(String, Double)]), @core.Answer] {
  if !there(db) {
    return Err(
      @core.Answer::refuse(
        NotFound,
        "no database `\{db}`",
        "pass a database `trace load --write` made",
      ),
    )
  }
  let query = async fn(sql : String) {
    tool("sqlite3", ["-readonly", "-json", db, sql])
  }
  let not_ours = @core.Answer::refuse(
    BadInput,
    "`\{db}` is no database `trace load` wrote",
    "load the capture with `trace load --write` first",
  )
  let (code, meta) = query("select value from meta where key = 'unit'")
  guard code == 0 &&
    (@json.parse(if meta.trim(chars=" \n") == "" { "[]" } else { meta }) catch {
      _ => Json::null()
    })
    is Array([Object(m)]) &&
    m.get("value") is Some(String(unit)) else {
    return Err(not_ours)
  }
  let (code, rows) = query("select frame, value from frame_time")
  guard code == 0 else { return Err(not_ours) }
  let parsed = @json.parse(
    if rows.trim(chars=" \n") == "" {
      "[]"
    } else {
      rows
    },
  ) catch {
    _ => return Err(not_ours)
  }
  let out = []
  if parsed is Array(items) {
    for item in items {
      if item is Object(r) &&
        r.get("frame") is Some(String(f)) &&
        r.get("value") is Some(Number(v, ..)) {
        out.push((f, v))
      }
    }
  }
  Ok((unit, out))
}

///|
/// `trace diff`: two loaded captures, frame by frame.
async fn trace_diff(ask : @traces.Ask) -> @core.Answer {
  let (unit_a, a) = match frames_of(ask.a) {
    Ok(x) => x
    Err(r) => return r
  }
  let (unit_b, b) = match frames_of(ask.b) {
    Ok(x) => x
    Err(r) => return r
  }
  if unit_a != unit_b {
    return @core.Answer::refuse(
      BadInput,
      "`\{ask.a}` counts \{unit_a} and `\{ask.b}` \{unit_b}",
      "diff two captures of one kind: two profiles or traces, or two heap snapshots",
    )
  }
  let (before, after, changes) = @traces.diff(a, b)
  @core.Answer::report({
    "a": js(ask.a),
    "b": js(ask.b),
    "unit": js(unit_a),
    "total_before": js(before),
    "total_after": js(after),
    "total_delta": js(after - before),
    "changes": js(changes),
  })
}

///|
/// An image's width and height, by ffprobe; `None` when it reads none.
async fn image_size(path : String) -> (Int32, Int32)? {
  let (code, out) = tool("ffprobe", [
    "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height",
    "-of", "csv=p=0", path,
  ])
  guard code == 0 else { return None }
  let parts = out.trim(chars=" \n").split(",").map(p => p.to_owned()).collect()
  guard parts.length() == 2 else { return None }
  let w = @string.parse_int(parts[0]) catch { _ => return None }
  let h = @string.parse_int(parts[1]) catch { _ => return None }
  Some((w, h))
}

///|
/// An image decoded to RGBA by ffmpeg, scaled to `w`×`h` when given.
async fn rgba(path : String, size : (Int32, Int32)?) -> Bytes {
  let scale = match size {
    Some((w, h)) => ["-vf", "scale=\{w}:\{h}:flags=neighbor"]
    None => []
  }
  let (_, out) = tool_bytes(
    "ffmpeg",
    ["-v", "error", "-i", path] +
    scale +
    ["-frames:v", "1", "-f", "rawvideo", "-pix_fmt", "rgba", "-"],
  )
  out
}

///|
/// `image diff`: two screenshots, pixel by pixel; with `--out` and
/// `--write`, the diff image.
async fn image_diff(
  a : String,
  b : String,
  out : String,
  tolerance : Int32,
  write : Bool,
) -> @core.Answer {
  for p in [a, b] {
    if !there(p) {
      return @core.Answer::refuse(
        NotFound,
        "no image `\{p}`",
        "pass `--a` the baseline and `--b` the current screenshot",
      )
    }
  }
  guard image_size(a) is Some((w, h)) && image_size(b) is Some((wb, hb)) else {
    return @core.Answer::refuse(
      BadInput,
      "ffprobe reads no image in `\{a}` or `\{b}`",
      "pass two images ffmpeg reads (PNG, JPEG, WebP)",
    )
  }
  let same_size = w == wb && h == hb
  let pa = rgba(a, None)
  let pb = rgba(b, if same_size { None } else { Some((w, h)) })
  let pixels = w * h
  let differing = if same_size {
    @media.differing(pa, pb, tolerance)
  } else {
    pixels
  }
  if out != "" && there(out) {
    return already_there(out, "out")
  }
  let written = write && out != ""
  if written {
    let raw = "\{out}.pstack-cli.\{@env.now()}.rgba"
    write_bytes(raw, @media.diff_image(pa, pb, tolerance)) catch {
      e => return write_failed(raw, e)
    }
    let (code, _) = tool("ffmpeg", [
      "-v",
      "error",
      "-f",
      "rawvideo",
      "-pix_fmt",
      "rgba",
      "-s",
      "\{w}x\{h}",
      "-i",
      raw,
      "-frames:v",
      "1",
      out,
    ])
    @fs.remove(raw, allow_missing=true) catch {
      _ => ()
    }
    if code != 0 {
      return @core.Answer::refuse(
        WriteFailed,
        "`ffmpeg` could not write `\{out}` (exit \{code})",
        "pass `--out` a writable path ending in an image's extension, such as `.png`",
      )
    }
  }
  @core.Answer::report({
    "a": js(a),
    "b": js(b),
    "width": js(w),
    "height": js(h),
    "same_size": js(same_size),
    "pixels": js(pixels),
    "differing": js(differing),
    "ratio": js(
      if pixels > 0 {
        differing.to_double() / pixels.to_double()
      } else {
        0.0
      },
    ),
    "same": js(differing == 0),
    "tolerance": js(tolerance),
    "diff": if out == "" {
      Json::null()
    } else {
      js(out)
    },
    "written": js(written),
    "undo": if out == "" {
      Json::null()
    } else {
      Json::array([js("rm -- \{@decisions.shell_quote(out)}")])
    },
  })
}
