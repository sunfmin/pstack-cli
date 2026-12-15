///|
/// The slides file at `path`, read and checked; the refusal saying why not.
async fn read_deck(path : String) -> Result[@media.Deck, @core.Answer] {
  let json = read_json(path, "slides file") catch { Refuse(a) => return Err(a) }
  let dir = match path.rev_find("/") {
    Some(i) => path[:i].to_owned()
    None => @env.current_dir().unwrap_or(".")
  }
  match @media.deck(json, dir) {
    Ok(d) => {
      for s in d.slides {
        if !there(s.image) {
          return Err(
            @core.Answer::refuse(
              NotFound,
              "no slide image `\{s.image}`",
              "draw each slide first; an image path is read from the slides file's directory",
            ),
          )
        }
      }
      Ok(d)
    }
    Err(why) =>
      Err(
        @core.Answer::refuse(
          BadInput,
          "`\{path}`: \{why}",
          "write the slides file as `video --help` shows",
        ),
      )
  }
}

///|
/// The holds of a deck as JSON: each slide's words added, the shortest
/// hold they need, and the hold it gets.
fn holds_json(planned : Array[(Int32, Double, Double)]) -> Json {
  Json::array(
    planned.mapi((i, p) => {
      Json::object({
        "slide": js(i + 1),
        "added_words": js(p.0),
        "min_hold": js(p.1),
        "hold": js(p.2),
      })
    }),
  )
}

///|
/// How the name of the directory `video render` writes its subtitles in starts.
pub let subtitles_prefix : String = "pstack-video-"

///|
/// `video render`: the slides' holds planned from their words, and with
/// `--write` the video rendered by ffmpeg, never over a file.
async fn video_render(ask : @media.Ask) -> @core.Answer {
  let deck = match read_deck(ask.slides) {
    Ok(d) => d
    Err(a) => return a
  }
  if there(ask.out) {
    return already_there(ask.out, "out")
  }
  let planned = @media.holds(deck.slides)
  let holds = planned.map(p => p.2)
  let duration = holds.fold(init=0.0, (s, h) => s + h) +
    deck.fade * (deck.slides.length() - 1).to_double()
  let texts = deck.slides.iter().mapi((i, _) => "<subtitle \{i + 1}>").collect()
  let preview = @media.render_args(deck, holds, texts, ask.out)
  let mut ffmpeg = "ffmpeg"
  if ask.write {
    ffmpeg = match drawtext_ffmpeg() {
      Some(f) => f
      None =>
        return @core.Answer::refuse(
          MissingTool,
          "no `ffmpeg` that draws text: `video render --write` needs its `drawtext` filter (libfreetype), and Homebrew's `ffmpeg` has none",
          "\{no_drawtext_fix}, then run the command again: nothing was written",
        )
    }
    let tmp = @fs.tmpdir(prefix=subtitles_prefix) catch {
      e => return write_failed("a temporary directory", e)
    }
    defer @async.protect_from_cancel(() => remove_scratch(tmp))
    let files = deck.slides
      .iter()
      .mapi((i, _) => "\{tmp}/subtitle-\{i + 1}.txt")
      .collect()
    for i, s in deck.slides {
      @fs.write_text(files[i], s.subtitle) catch {
        e => return write_failed(files[i], e)
      }
    }
    let (code, _) = tool(
      ffmpeg,
      @media.render_args(deck, holds, files, ask.out),
    )
    if code != 0 {
      return @core.Answer::refuse(
        WriteFailed,
        "`\{ffmpeg}` could not render `\{ask.out}` (exit \{code})",
        "run the `command` this answers without `--write` to see why: a font (`font` in the slides file), a codec, or a directory not there",
      )
    }
  }
  @core.Answer::report({
    "slides": js(ask.slides),
    "out": js(ask.out),
    "frame": {
      "width": js(deck.width),
      "height": js(deck.height),
      "strip": js(deck.strip),
      "fade": js(deck.fade),
      "fps": js(deck.fps),
    },
    "holds": holds_json(planned),
    "duration": js(duration),
    "command": js([ffmpeg] + preview),
    "written": js(ask.write),
    "undo": Json::array([js("rm -- \{@decisions.shell_quote(ask.out)}")]),
  })
}

///|
/// The frames ffmpeg decodes of `path` above the subtitle strip, `strip`
/// of `height`, gray and cut to the match size; `fps` a second, or the one
/// frame of an image.
async fn gray(
  path : String,
  deck : @media.Deck,
  fps : Int32?,
  slide : Bool,
) -> Bytes {
  let top = deck.height - deck.strip
  let fit = if slide {
    "scale=\{deck.width}:\{top}:force_original_aspect_ratio=decrease,pad=\{deck.width}:\{top}:(ow-iw)/2:(oh-ih)/2:color=white,"
  } else {
    "crop=iw:ih*\{top}/\{deck.height}:0:0,"
  }
  let rate = match fps {
    Some(f) => "fps=\{f},"
    None => ""
  }
  let frames = if fps is None { ["-frames:v", "1"] } else { [] }
  let (_, out) = tool_bytes(
    "ffmpeg",
    [
      "-v",
      "error",
      "-i",
      path,
      "-vf",
      "\{rate}\{fit}scale=\{@media.match_width}:\{@media.match_height},format=gray",
    ] +
    frames +
    ["-f", "rawvideo", "-"],
  )
  out
}

///|
/// How many frames a second `video check` reads.
pub let check_fps : Int32 = 20

///|
/// `video check`: the rendered video's frames matched to its slides, each
/// slide's hold measured as its longest run of frames that are it, against
/// the hold its words need; with `--frames` and `--write`, one frame a slide
/// at chat size.
async fn video_check(ask : @media.Ask) -> @core.Answer {
  let deck = match read_deck(ask.slides) {
    Ok(d) => d
    Err(a) => return a
  }
  if !there(ask.video) {
    return @core.Answer::refuse(
      NotFound,
      "no video `\{ask.video}`",
      "pass `--video` the file `video render --write` made",
    )
  }
  guard image_size(ask.video) is Some(_) else {
    return @core.Answer::refuse(
      BadInput,
      "ffprobe reads no video in `\{ask.video}`",
      "pass a video ffmpeg reads",
    )
  }
  let frames = gray(ask.video, deck, Some(check_fps), false)
  let refs = []
  for s in deck.slides {
    refs.push(gray(s.image, deck, None, true))
  }
  let matched = @media.match_frames(frames, refs)
  let runs = @media.runs(matched, deck.slides.length())
  let planned = @media.holds(deck.slides)
  let short = []
  let rows = []
  let writes = []
  for i, r in runs {
    let measured = r.1.to_double() / check_fps.to_double()
    let need = planned[i].1
    // a frame either side of a run may be cut by the sampling
    let ok = measured + 2.0 / check_fps.to_double() >= need
    if !ok {
      short.push(js(i + 1))
    }
    let at = (r.0.to_double() + r.1.to_double() / 2.0) / check_fps.to_double()
    let frame = if ask.frames != "" && r.1 > 0 {
      Some("\{ask.frames}/slide-\{i + 1}.png")
    } else {
      None
    }
    if frame is Some(f) {
      writes.push((f, at))
    }
    rows.push(
      Json::object({
        "slide": js(i + 1),
        "added_words": js(planned[i].0),
        "min_hold": js(need),
        "measured_hold": js(measured),
        "ok": js(ok),
        "at": if r.1 > 0 {
          js(at)
        } else {
          Json::null()
        },
        "frame": @core.optional_json(frame),
      }),
    )
  }
  for w in writes {
    if there(w.0) {
      return already_there(w.0, "frames")
    }
  }
  if ask.write {
    for w in writes {
      @fs.mkdir(ask.frames, recursive=true, allow_existing=true) catch {
        e => return write_failed(ask.frames, e)
      }
      let (code, _) = tool("ffmpeg", [
        "-v",
        "error",
        "-ss",
        w.1.to_string(),
        "-i",
        ask.video,
        "-frames:v",
        "1",
        "-vf",
        "scale=480:-2",
        w.0,
      ])
      if code != 0 {
        return @core.Answer::refuse(
          WriteFailed,
          "`ffmpeg` could not write `\{w.0}` (exit \{code})",
          "check `--frames` is a writable directory",
        )
      }
    }
  }
  @core.Answer::report({
    "video": js(ask.video),
    "slides": Json::array(rows),
    "short": Json::array(short),
    "fade_frames": js(matched.iter().filter(m => m < 0).count()),
    "fps": js(check_fps),
    "written": js(ask.write && writes.length() > 0),
    "undo": Json::array(
      writes.map(w => js("rm -- \{@decisions.shell_quote(w.0)}")),
    ),
  })
}
