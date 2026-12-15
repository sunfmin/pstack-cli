///|
/// `trace load|diff`'s help.
fn trace_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "trace",
    group=by_the_agent,
    text=(
      #|Makes a captured trace queryable and compares two captures, the fixed steps of poteto-mode's trace forensics and perf issue: the format told by content, one sqlite row per sample, frame or node, and the per-frame difference.
      #|
      #|`trace load --artifact <file> --db <trace.db>` reads the capture on the caller's machine (a gzipped one through `gzip -dc`) and tells its format by content: a V8 `.cpuprofile` (`nodes`, `samples`), a Chrome trace (`traceEvents`, or a list of events, `.json.gz` too), or a V8 `.heapsnapshot` (`snapshot.meta`). With `--write` it writes a new database with `sqlite3`: a cpuprofile's `nodes(id, parent, function, url, line, self_ms)` and `samples(seq, node, ms)` (each sample holds the time to the next); a trace's `events(name, cat, ph, ts, dur, pid, tid)`; a heap snapshot's `nodes(idx, id, type, name, self_size, edge_count)` and `edges(from_idx, type, name, to_idx)`, to walk a retainer chain to a root; and for each, `frame_time(frame, value)`, the time (ms: a node's self time, a complete `X` event's `dur`) or bytes (self sizes by name) per frame, and `meta(key, value)` naming the format and unit. Without `--write` it answers the same and writes nothing. It never writes over a database (`conflict`), and answers `{"artifact", "format", "unit", "db", "rows": {"<table>": n}, "top": [{"frame", "value"}], "written", "undo"}`, `top` the ten largest frames.
      #|
      #|`trace diff --a <before.db> --b <after.db>` reads two databases `trace load` wrote, with `sqlite3 -readonly`, and answers `{"a", "b", "unit", "total_before", "total_after", "total_delta", "changes": [{"frame", "before", "after", "delta"}]}`, at most {const:max_changes} changes, the largest first. It refuses `bad_input` for databases of two units.
      #|
      #|Each refuses `not_found` for a file that is not there, `bad_input` for one that is no capture or no loaded database, and `missing_tool` without `sqlite3` (or `gzip` for a gzipped capture). Narrowing to the cause, the retainer chain's meaning, and attributing a frame to source stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        (
          "load", "Load a capture into a new sqlite database (a preview unless `--write`).",
        ),
        ("diff", "Compare two loaded captures frame by frame."),
      ]),
      @help.Arg::option("artifact", help="For `load`: the capture."),
      @help.Arg::option("db", help="For `load`: the database to write."),
      @help.Arg::option("a", help="For `diff`: the database before."),
      @help.Arg::option("b", help="For `diff`: the database after."),
      @help.Arg::flag(
        "write",
        help="For `load`: write the database; without it, it only answers what it would write.",
      ),
    ],
  )
}

///|
/// `trace`'s request.
fn trace_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let verb = value(args, "verb")
  let needs = if verb == "diff" { ["a", "b"] } else { ["artifact", "db"] }
  if missing_options(args, "trace \{verb}", needs) is Some(r) {
    return Err(r)
  }
  Ok(
    Trace({
      verb,
      artifact: value(args, "artifact"),
      db: value(args, "db"),
      a: value(args, "a"),
      b: value(args, "b"),
      write: args.flags.get("write").unwrap_or(false),
    }),
  )
}

///|
/// `image diff`'s help.
fn image_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "image",
    group=by_the_agent,
    text=(
      #|Compares two screenshots pixel by pixel, the check poteto-mode's visual parity loops on until it is zero.
      #|
      #|`image diff --a <baseline.png> --b <current.png>` decodes both with `ffmpeg` (their sizes read by `ffprobe`) and counts the pixels that differ by more than `--tolerance` (0 unless given, 0 to 255) in any of red, green, blue and alpha. Images of two sizes differ in every pixel, `same_size` false. With `--out <diff.png> --write` it writes the diff image: each differing pixel red, the rest the baseline faded; never over a file that is there (`conflict`). It answers `{"a", "b", "width", "height", "same_size", "pixels", "differing", "ratio", "same", "tolerance", "diff", "written", "undo"}`; a difference is no refusal. It refuses `not_found` for an image that is not there, `bad_input` for one `ffprobe` reads no image in, and `missing_tool` without `ffmpeg` or `ffprobe`, which it never downloads (`doctor` names them). Why a pixel moved stays with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        ("diff", "Count the pixels that differ."),
      ]),
      @help.Arg::option("a", help="The baseline image."),
      @help.Arg::option("b", help="The current image."),
      @help.Arg::option(
        "out",
        help="Where to write the diff image (with `--write`).",
      ),
      @help.Arg::option(
        "tolerance",
        help="How far a channel may differ and still match, 0 to 255; 0 when not given.",
      ),
      @help.Arg::flag(
        "write",
        help="Write the diff image; without it, `--out` only answers what it would write.",
      ),
    ],
  )
}

///|
/// `image diff`'s request.
fn image_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  if missing_options(args, "image diff", ["a", "b"]) is Some(r) {
    return Err(r)
  }
  let faults = []
  let tolerance = number(args, "tolerance", 0, faults)
  if tolerance < 0 || tolerance > 255 {
    faults.push("`--tolerance \{tolerance}` is outside 0 to 255")
  }
  if faults.length() > 0 {
    return Err(bad_input(faults))
  }
  Ok(
    ImageDiff(
      a=value(args, "a"),
      b=value(args, "b"),
      out=value(args, "out"),
      tolerance~,
      write=args.flags.get("write").unwrap_or(false),
    ),
  )
}

///|
/// `video render|check`'s help.
fn video_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "video",
    group=by_the_agent,
    text=(
      #|Renders `ketchup-video`'s slides into one silent subtitled video, each slide held long enough to read the words it adds, and checks the rendered file the way the skill asks: frames matched to slides, not a still-frame detector.
      #|
      #|Both read a slides file:
      #|
      #|```json
      #|{"width": 1280, "height": 720, "strip": 90, "fade": 0.5, "fps": 25, "font": "/Library/Fonts/Arial.ttf",
      #| "slides": [{"image": "1.png", "subtitle": "The parser fix landed", "labels": ["parser", "landed"], "hold": 0}]}
      #|```
      #|
      #|Only `slides`, and each slide's `image`, are needed: by default 1280×720, a strip a height of eighth, a 0.5 second fade, 25 frames a second, and the system's font (a `font` file when ffmpeg's has none). An image path is read from the slides file's directory. A slide adds every word of its subtitle and each label word that was not on the slide before; the first slide adds all its words; words inside a screenshot never count, so they are not listed. Its shortest hold is a second for each three words added, never under one second; `hold` asks for longer.
      #|
      #|`video render --slides <slides.json> --out <video.mp4>` plans each slide's hold and, with `--write`, renders with `ffmpeg`: each slide scaled into the frame above a black strip of one height on every slide, its subtitle drawn centred in the strip for the slide's whole time, the slides joined by cross-fades; each slide is fully on screen for its hold, the fades aside. It never writes over a file (`conflict`) and answers `{"slides", "out", "frame", "holds": [{"slide", "added_words", "min_hold", "hold"}], "duration", "command", "written", "undo"}`, `command` the ffmpeg line (subtitles read from files it writes and removes). Its subtitles need an ffmpeg that draws text (the `drawtext` filter, built with libfreetype), which Homebrew's `ffmpeg` is not: with `--write` it runs Homebrew's `ffmpeg-full` (keg-only) where one is beside a `<prefix>/bin` on `PATH`, else `ffmpeg` on `PATH`, the first whose `-filters` lists `drawtext`, and `command` names it; with none it refuses `missing_tool`, naming `brew install ffmpeg-full`, before running ffmpeg.
      #|
      #|`video check --video <video.mp4> --slides <slides.json>` decodes the video at {const:check_fps} frames a second above the strip and each slide image, all cut to {const:match_width}×{const:match_height} gray, and matches each frame to the slide it is (a mean difference of at most {const:same_frame} of 255); a fade's frames are none. A slide's `measured_hold` is its longest run of frames, and it is `ok` when that reads its words. With `--frames <dir> --write` it writes one frame of each slide, from the middle of its hold, at chat size (480 wide) as `slide-<n>.png`. It answers `{"video", "slides": [{"slide", "added_words", "min_hold", "measured_hold", "ok", "at", "frame"}], "short", "fade_frames", "fps", "written", "undo"}`; a short slide is a finding, not a refusal.
      #|
      #|Each refuses `not_found` for a file or slide image that is not there, `bad_input` for a slides file not of that shape, and `missing_tool` without `ffmpeg` (and `ffprobe`, for `check`; one that draws text, for `render --write`), which it never downloads. What goes on each slide, whether a subtitle reads at chat size and covers nothing, and the fix of a slide you cannot read stay with the agent.
    ),
    args=[
      @help.Arg::positional("verb", help="What to do.", values=[
        (
          "render", "Plan the holds and render the video (a preview unless `--write`).",
        ),
        ("check", "Measure each slide's hold in the rendered video."),
      ]),
      @help.Arg::option("slides", help="The slides file, as above."),
      @help.Arg::option("out", help="For `render`: the video to write."),
      @help.Arg::option("video", help="For `check`: the rendered video."),
      @help.Arg::option(
        "frames",
        help="For `check`: the directory to write one frame a slide in (with `--write`).",
      ),
      @help.Arg::flag(
        "write",
        help="Write the video, or the frames; without it, it only answers what it would write.",
      ),
    ],
  )
}

///|
/// `video`'s request.
fn video_request(
  args : @argparse.Matches,
) -> Result[@core.Request, @core.Answer] {
  let verb = value(args, "verb")
  let needs = if verb == "check" {
    ["video", "slides"]
  } else {
    ["slides", "out"]
  }
  if missing_options(args, "video \{verb}", needs) is Some(r) {
    return Err(r)
  }
  Ok(
    Video({
      verb,
      slides: absolute(value(args, "slides")),
      out: value(args, "out"),
      video: value(args, "video"),
      frames: value(args, "frames"),
      write: args.flags.get("write").unwrap_or(false),
    }),
  )
}
