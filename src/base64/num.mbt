// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn wrap_text(text : String, cols : Int32, crlf : Bool) -> String {
  if cols <= 0 || text.length() <= cols {
    return text
  }
  let sep = if crlf { "\r\n" } else { "\n" }
  let out = StringBuilder()
  let mut col = 0
  for i in 0..<text.length() {
    if i > 0 && col == 0 {
      out.write_string(sep)
    }
    out.write_char(text[i].to_int().unsafe_to_char())
    col = col + 1
    if col == cols {
      col = 0
    }
  }
  out.to_string()
}

///|
fn wrap_ascii_bytes(bytes : Bytes, cols : Int32, crlf : Bool) -> Bytes {
  if cols <= 0 || bytes.length() <= cols {
    return bytes
  }
  let lines = (bytes.length() - 1) / cols
  let sep_len = if crlf { 2 } else { 1 }
  let out = Array::make(bytes.length() + lines * sep_len, b'\x00')
  let mut pos = 0
  let mut col = 0
  for i in 0..<bytes.length() {
    if i > 0 && col == 0 {
      if crlf {
        out[pos] = b'\r'
        pos = pos + 1
      }
      out[pos] = b'\n'
      pos = pos + 1
    }
    out[pos] = bytes[i]
    pos = pos + 1
    col = col + 1
    if col == cols {
      col = 0
    }
  }
  Bytes::from_array(out)
}

///|
/// Write an unsigned 64-bit integer in base64 using its minimal big-endian byte
/// representation (`0UL` encodes as one zero byte `"AA"` in URL-safe unpadded form).
pub fn encode_int(
  value : UInt64,
  kind~ : Kind = Url,
  padding~ : Bool = false,
) -> String {
  if value == 0UL {
    return encode(b"\x00"[:], kind~, padding~)
  }
  let buf : Array[Byte] = []
  let mut left = value
  while left > 0UL {
    buf.push((left & 0xffUL).to_byte())
    left = left >> 8
  }
  let n = buf.length()
  let be = Array::makei(n, fn(i) { buf[n - 1 - i] })
  encode(Bytes::from_array(be)[:], kind~, padding~)
}

///|
/// Read an unsigned 64-bit integer previously encoded by [`encode_int`] as 1..8
/// big-endian bytes in base64.
pub fn decode_int(
  input : StringView,
  kind~ : Kind = Url,
) -> UInt64 raise @moonbase.Refused {
  if input.length() == 0 {
    raise @moonbase.Truncated(at=0)
  }
  let raw = decode(input, kind~)
  if raw.length() == 0 {
    raise @moonbase.Truncated(at=0)
  }
  if raw.length() > 8 {
    raise @moonbase.Bad(at=0, char=input[0].to_int().unsafe_to_char())
  }
  let mut acc = 0UL
  for i in 0..<raw.length() {
    acc = (acc << 8) | raw[i].to_uint64()
  }
  acc
}

///|
/// Write an arbitrary-size non-negative integer (magnitude if negative) in base64
/// using its minimal big-endian byte representation.
pub fn encode_big(
  value : @bigint.BigInt,
  kind~ : Kind = Url,
  padding~ : Bool = false,
) -> String {
  let mut left = if value.compare_int(0) < 0 { -value } else { value }
  if left.is_zero() {
    return encode(b"\x00"[:], kind~, padding~)
  }
  let step = @bigint.BigInt::from_int(256)
  let buf : Array[Byte] = []
  while !left.is_zero() {
    buf.push(left.mod(step).to_int().to_byte())
    left = left.div(step)
  }
  let n = buf.length()
  let be = Array::makei(n, fn(i) { buf[n - 1 - i] })
  encode(Bytes::from_array(be)[:], kind~, padding~)
}

///|
/// Read an arbitrary-size non-negative integer from its big-endian base64 byte
/// representation.
pub fn decode_big(
  input : StringView,
  kind~ : Kind = Url,
) -> @bigint.BigInt raise @moonbase.Refused {
  if input.length() == 0 {
    raise @moonbase.Truncated(at=0)
  }
  let raw = decode(input, kind~)
  if raw.length() == 0 {
    raise @moonbase.Truncated(at=0)
  }
  let base = @bigint.BigInt::from_int(256)
  let mut acc = @bigint.BigInt::from_int(0)
  for i in 0..<raw.length() {
    acc = acc * base + @bigint.BigInt::from_int(raw[i].to_int())
  }
  acc
}
