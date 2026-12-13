///|
/// One slide: its picture, the subtitle under it, the labels drawn on it
/// (their words count; words inside a screenshot do not), and a hold it
/// asks for, in seconds, 0 for none.
#derive(Eq, Debug)
pub(all) struct Slide {
  image : String
  subtitle : String
  labels : FixedArray[String]
  hold : Double
}

///|
/// A video's slides and its frame: width, height, the subtitle strip's
/// height under each slide, the fade between slides in seconds, the frame
/// rate, and a font file for the subtitles (empty: the system's).
#derive(Eq, Debug)
pub(all) struct Deck {
  width : Int32
  height : Int32
  strip : Int32
  fade : Double
  fps : Int32
  font : String
  slides : FixedArray[Slide]
}

///|
/// Reads a slides file: `{"width", "height", "strip", "fade", "fps",
/// "font", "slides": [{"image", "subtitle", "labels", "hold"}]}`, each but
/// `slides` and each slide's `image` and `subtitle` optional. Relative image
/// paths are read from `dir`.
pub fn deck(json : Json, dir : String) -> Result[Deck, String] {
  guard json is Object(o) && o.get("slides") is Some(Array(items)) else {
    return Err(
      "a slides file is `{\"slides\": [{\"image\", \"subtitle\", \"labels\"}], …}`",
    )
  }
  let int = fn(key : String, default : Int32) {
    match o.get(key) {
      Some(Number(n, ..)) => n.to_int()
      _ => default
    }
  }
  let width = int("width", 1280)
  let height = int("height", 720)
  let strip = int("strip", height / 8)
  let fps = int("fps", 25)
  let fade = match o.get("fade") {
    Some(Number(n, ..)) => n
    _ => 0.5
  }
  if width < 16 || height < 16 || width % 2 == 1 || height % 2 == 1 {
    return Err("`width` and `height` are even and at least 16")
  }
  if strip < 8 || strip >= height / 2 {
    return Err("`strip` is at least 8 and under half the height")
  }
  if fps < 1 || fps > 120 || fade < 0.0 || fade > 5.0 {
    return Err("`fps` is 1 to 120 and `fade` 0 to 5 seconds")
  }
  let slides = []
  for item in items {
    guard item is Object(s) && s.get("image") is Some(String(image)) else {
      return Err("each slide names its `image`")
    }
    let subtitle = match s.get("subtitle") {
      Some(String(t)) => t
      _ => ""
    }
    let labels = match s.get("labels") {
      Some(Array(ls)) =>
        ls.filter_map(l => if l is String(l) { Some(l) } else { None })
      _ => []
    }
    let hold = match s.get("hold") {
      Some(Number(n, ..)) => n
      _ => 0.0
    }
    slides.push({
      image: if image.has_prefix("/") {
        image
      } else {
        "\{dir}/\{image}"
      },
      subtitle,
      labels: FixedArray::from_array(labels),
      hold,
    })
  }
  if slides.is_empty() {
    return Err("there are no slides")
  }
  Ok({
    width,
    height,
    strip,
    fade,
    fps,
    font: match o.get("font") {
      Some(String(f)) => f
      _ => ""
    },
    slides: FixedArray::from_array(slides),
  })
}

///|
/// The words of `text`: its runs of letters and digits, lowercase.
pub fn words(text : String) -> Array[String] {
  let out = []
  let w = StringBuilder()
  for c in text.to_lower() {
    if (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c.to_int() > 127 {
      w.write_char(c)
    } else if w.to_string() != "" {
      out.push(w.to_string())
      w.reset()
    }
  }
  if w.to_string() != "" {
    out.push(w.to_string())
  }
  out
}

///|
/// The words a slide adds: all of its subtitle's, and each label word that
/// was not on the slide before; the first slide adds all its words.
pub fn added(previous : Slide?, slide : Slide) -> Int32 {
  let before = match previous {
    Some(p) => p.labels.iter().flat_map(l => words(l).iter()).collect()
    None => []
  }
  let label_words = slide.labels.iter().flat_map(l => words(l).iter()).collect()
  words(slide.subtitle).length() +
  label_words.filter(w => !before.contains(w)).length()
}

///|
/// The shortest hold that reads `added` words: a second for each three,
/// and never under one second.
pub fn min_hold(added : Int32) -> Double {
  let h = added.to_double() / 3.0
  if h < 1.0 {
    1.0
  } else {
    h
  }
}

///|
/// Each slide's words added, its shortest hold, and the hold it gets: the
/// longer of that and what it asks for.
pub fn holds(slides : FixedArray[Slide]) -> Array[(Int32, Double, Double)] {
  slides
  .iter()
  .mapi((i, s) => {
    let n = added(if i == 0 { None } else { Some(slides[i - 1]) }, s)
    let m = min_hold(n)
    (n, m, if s.hold > m { s.hold } else { m })
  })
  .collect()
}

///|
/// How long each slide's input runs: its hold, and a fade on each side it
/// meets another slide, so the hold is the time it is fully on screen.
pub fn segments(holds : Array[Double], fade : Double) -> Array[Double] {
  let n = holds.length()
  holds.mapi((i, h) => {
    h + (if i > 0 { fade } else { 0.0 }) + (if i < n - 1 { fade } else { 0.0 })
  })
}

///|
/// `x` to three decimals, as ffmpeg's options take it.
fn dec(x : Double) -> String {
  let ms = (x * 1000.0).round().to_int64()
  let whole = ms / 1000L
  let frac = (ms % 1000L + 1000L).to_string()
  "\{whole}.\{frac[1:]}"
}

///|
/// The ffmpeg arguments that render `deck` to `out`: each slide looped for
/// its segment, scaled into the frame above the strip, its subtitle (read
/// from `texts[i]`, a file) drawn centred in the strip, the slides joined by
/// cross-fades; silent.
pub fn render_args(
  deck : Deck,
  holds : Array[Double],
  texts : Array[String],
  out : String,
) -> Array[String] {
  let w = deck.width
  let h = deck.height
  let top = h - deck.strip
  let segs = segments(holds, deck.fade)
  let args = ["-v", "error", "-y"]
  for i, s in deck.slides {
    args.append([
      "-loop",
      "1",
      "-framerate",
      "\{deck.fps}",
      "-t",
      dec(segs[i]),
      "-i",
      s.image,
    ])
  }
  let size = deck.strip * 2 / 5
  let font = if deck.font == "" { "" } else { ":fontfile=\{deck.font}" }
  let parts = []
  for i, _ in deck.slides {
    parts.push(
      "[\{i}:v]scale=\{w}:\{top}:force_original_aspect_ratio=decrease,pad=\{w}:\{top}:(ow-iw)/2:(oh-ih)/2:color=white,pad=\{w}:\{h}:0:0:color=black,drawtext=textfile=\{texts[i]}:fontcolor=white:fontsize=\{size}:x=(w-text_w)/2:y=\{top}+(\{deck.strip}-text_h)/2\{font},fps=\{deck.fps},format=yuv420p,setsar=1[v\{i}]",
    )
  }
  let mut last = "v0"
  let mut offset = 0.0
  for i in 1..<deck.slides.length() {
    offset += segs[i - 1] - deck.fade
    let name = "x\{i}"
    parts.push(
      "[\{last}][v\{i}]xfade=transition=fade:duration=\{dec(deck.fade)}:offset=\{dec(offset)}[\{name}]",
    )
    last = name
  }
  args.append([
    "-filter_complex",
    parts.join(";"),
    "-map",
    "[\{last}]",
    "-an",
    out,
  ])
  args
}

///|
/// The size each frame is cut down to before frames and slides are
/// compared: small enough to be quick, large enough to tell slides apart.
pub let match_width : Int32 = 32

///|
/// The height of `match_width`'s cut.
pub let match_height : Int32 = 18

///|
/// The largest mean difference per pixel, of 255, at which a frame is the
/// slide itself and not a fade into or out of it.
pub let same_frame : Double = 1.5

///|
/// The mean absolute difference of two gray frames of one size.
fn distance(a : Bytes, a_at : Int32, b : Bytes, n : Int32) -> Double {
  let mut sum = 0
  for i in 0..<n {
    let d = a[a_at + i].to_int() - b[i].to_int()
    sum += if d < 0 { -d } else { d }
  }
  sum.to_double() / n.to_double()
}

///|
/// Each frame of `frames` (gray, `match_width`×`match_height` each) matched
/// to a slide of `refs`: the slide it is, or -1 for a frame that is none
/// (a fade).
pub fn match_frames(frames : Bytes, refs : Array[Bytes]) -> Array[Int32] {
  let n = match_width * match_height
  let count = frames.length() / n
  let out = []
  for f in 0..<count {
    let mut best = -1
    let mut best_d = same_frame
    for s, r in refs {
      if r.length() < n {
        continue
      }
      let d = distance(frames, f * n, r, n)
      if d <= best_d {
        best = s
        best_d = d
      }
    }
    out.push(best)
  }
  out
}

///|
/// Each slide's longest run of frames that are it: its first frame and its
/// length, `(0, 0)` for a slide never on screen.
pub fn runs(matched : Array[Int32], slides : Int32) -> Array[(Int32, Int32)] {
  let out = Array::make(slides, (0, 0))
  let mut i = 0
  while i < matched.length() {
    let s = matched[i]
    let mut j = i
    while j < matched.length() && matched[j] == s {
      j += 1
    }
    if s >= 0 && s < slides && j - i > out[s].1 {
      out[s] = (i, j - i)
    }
    i = j
  }
  out
}

///|
/// What `video` is asked: `render` a slides file to `out`, or `check` a
/// rendered `video` against it, writing one frame a slide to `frames`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Ask {
  verb : String
  slides : String
  out : String
  video : String
  frames : String
  write : Bool
}
