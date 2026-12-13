///|
/// The id git gives `text` as a blob, as `git hash-object` prints it: the
/// SHA-1, in lowercase hex, of `blob <length>`, a NUL, and its UTF-8 bytes.
pub fn git_blob(text : StringView) -> String {
  let body = @utf8.encode(text)
  let header = @utf8.encode("blob \{body.length()}")
  let message : Array[Byte] = []
  for b in header {
    message.push(b)
  }
  message.push(b'\x00')
  for b in body {
    message.push(b)
  }
  sha1(message)
}

///|
/// The SHA-1 of `message`, in lowercase hex.
pub fn sha1(message : Array[Byte]) -> String {
  let bit_length = message.length().to_uint64() * 8
  let data = message.copy()
  data.push(b'\x80')
  while data.length() % 64 != 56 {
    data.push(b'\x00')
  }
  for i in 0..<8 {
    data.push(((bit_length >> (56 - i * 8)) & 0xff).to_byte())
  }
  let h : FixedArray[UInt32] = [
    0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0,
  ]
  let w : FixedArray[UInt32] = FixedArray::make(80, 0)
  for chunk = 0; chunk < data.length(); chunk = chunk + 64 {
    for i in 0..<16 {
      let at = chunk + i * 4
      w[i] = (data[at].to_uint() << 24) |
        (data[at + 1].to_uint() << 16) |
        (data[at + 2].to_uint() << 8) |
        data[at + 3].to_uint()
    }
    for i in 16..<80 {
      w[i] = rotl(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1)
    }
    let mut a = h[0]
    let mut b = h[1]
    let mut c = h[2]
    let mut d = h[3]
    let mut e = h[4]
    for i in 0..<80 {
      let (f, k) = if i < 20 {
        ((b & c) | (b.lnot() & d), 0x5A827999U)
      } else if i < 40 {
        (b ^ c ^ d, 0x6ED9EBA1U)
      } else if i < 60 {
        ((b & c) | (b & d) | (c & d), 0x8F1BBCDCU)
      } else {
        (b ^ c ^ d, 0xCA62C1D6U)
      }
      let t = rotl(a, 5) + f + e + k + w[i]
      e = d
      d = c
      c = rotl(b, 30)
      b = a
      a = t
    }
    h[0] = h[0] + a
    h[1] = h[1] + b
    h[2] = h[2] + c
    h[3] = h[3] + d
    h[4] = h[4] + e
  }
  let out = StringBuilder()
  let digits = "0123456789abcdef"
  for word in h {
    for shift = 28; shift >= 0; shift = shift - 4 {
      out.write_char(
        digits[((word >> shift) & 0xf).reinterpret_as_int()].to_char().unwrap(),
      )
    }
  }
  out.to_string()
}

///|
fn rotl(x : UInt32, n : Int32) -> UInt32 {
  (x << n) | (x >> (32 - n))
}
