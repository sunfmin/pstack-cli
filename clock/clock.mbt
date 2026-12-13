///|
/// `ms` since the Unix epoch as UTC ISO 8601 to the second,
/// `2026-05-24T09:02:00Z`, the form a decision log's `ts` takes.
pub fn iso(ms : Int64) -> String {
  let secs = if ms >= 0L { ms / 1000L } else { (ms - 999L) / 1000L }
  let days = if secs >= 0L { secs / 86400L } else { (secs - 86399L) / 86400L }
  let rest = secs - days * 86400L
  let (y, m, d) = civil(days)
  "\{pad(y, 4)}-\{pad(m, 2)}-\{pad(d, 2)}T\{pad((rest / 3600L).to_int(), 2)}:\{pad((rest % 3600L / 60L).to_int(), 2)}:\{pad((rest % 60L).to_int(), 2)}Z"
}

///|
/// The proleptic Gregorian date of `days` since 1970-01-01 (Howard
/// Hinnant's `civil_from_days`).
fn civil(days : Int64) -> (Int32, Int32, Int32) {
  let z = days + 719468L
  let era = (if z >= 0L { z } else { z - 146096L }) / 146097L
  let doe = z - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let d = doy - (153L * mp + 2L) / 5L + 1L
  let m = if mp < 10L { mp + 3L } else { mp - 9L }
  ((if m <= 2L { y + 1L } else { y }).to_int(), m.to_int(), d.to_int())
}

///|
/// `n` in decimal, zeros before it up to `width` digits.
fn pad(n : Int32, width : Int32) -> String {
  let s = n.to_string()
  if s.length() >= width {
    s
  } else {
    "0".repeat(width - s.length()) + s
  }
}

///|
/// Whether `text` is a UTC time as `iso` writes it: `YYYY-MM-DDTHH:MM:SSZ`.
pub fn is_iso(text : String) -> Bool {
  if text.length() != 20 {
    return false
  }
  for i, c in text {
    let ok = match i {
      4 | 7 => c == '-'
      10 => c == 'T'
      13 | 16 => c == ':'
      19 => c == 'Z'
      _ => c >= '0' && c <= '9'
    }
    if !ok {
      return false
    }
  }
  true
}
