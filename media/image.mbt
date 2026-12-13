///|
/// Whether the pixel at `i` of two RGBA images differs by more than
/// `tolerance` in any channel; a pixel `b` lacks differs.
fn pixel_differs(a : Bytes, b : Bytes, i : Int32, tolerance : Int32) -> Bool {
  if i + 3 >= b.length() {
    return true
  }
  for c in 0..<4 {
    let d = a[i + c].to_int() - b[i + c].to_int()
    if d > tolerance || -d > tolerance {
      return true
    }
  }
  false
}

///|
/// Two decoded images, RGBA, 4 bytes a pixel, compared: how many pixels
/// differ by more than `tolerance` in any channel.
pub fn differing(a : Bytes, b : Bytes, tolerance : Int32) -> Int32 {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  let mut count = 0
  let mut i = 0
  while i + 3 < n {
    if pixel_differs(a, b, i, tolerance) {
      count += 1
    }
    i += 4
  }
  count
}

///|
/// The diff image of two same-sized RGBA images: each differing pixel red,
/// each other pixel `a`'s, faded to a third, so what changed stands out.
pub fn diff_image(a : Bytes, b : Bytes, tolerance : Int32) -> Bytes {
  let out = FixedArray::make(a.length(), b'\x00')
  let mut i = 0
  while i + 3 < a.length() {
    if pixel_differs(a, b, i, tolerance) {
      out[i] = b'\xff'
    } else {
      for c in 0..<3 {
        out[i + c] = (255 - (255 - a[i + c].to_int()) / 3).to_byte()
      }
    }
    out[i + 3] = b'\xff'
    i += 4
  }
  Bytes::from_array(out)
}
