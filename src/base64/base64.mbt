// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Which alphabet: the ordinary one, or the URL-safe one that trades `+/` for
/// `-_` so the result survives a query string and a file name.
#derive(Eq, Debug)
pub(all) enum Kind {
  Std
  Url
}

///|
pub extend Kind with Eq::{equal, not_equal}

///|
pub extend Kind with Debug::{to_repr}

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
/// Encode bytes as base64 (RFC 4648 §4, or §5 with `kind=Url`).
///
/// A JWT wants `kind=Url, padding=false`; an HTTP Basic credential wants the
/// defaults. Pass `wrap=Some(76)` with `crlf=true` (default) for MIME RFC 2045
/// bodies or `wrap=Some(64), crlf=false` for PEM bodies; no trailing line
/// break is appended after the last line.
pub fn encode(
  input : BytesView,
  kind~ : Kind = Std,
  padding~ : Bool = true,
  wrap? : Int32,
  crlf~ : Bool = true,
) -> String {
  let raw = @internal.pack(input, 6, digits(kind), padding)
  match wrap {
    Some(cols) => wrap_text(raw, cols, crlf)
    None => raw
  }
}

///|
/// The same encoding, as the ASCII bytes it would be written with — what an
/// HTTP header or a gRPC metadata value actually holds.
///
/// Supports optional line wrapping via `wrap` and `crlf` identically to [`encode`].
pub fn encode_bytes(
  input : BytesView,
  kind~ : Kind = Std,
  padding~ : Bool = true,
  wrap? : Int32,
  crlf~ : Bool = true,
) -> Bytes {
  let raw = @internal.pack_bytes(input, 6, digits(kind), padding)
  match wrap {
    Some(cols) => wrap_ascii_bytes(raw, cols, crlf)
    None => raw
  }
}

///|
/// Decode base64. Trailing `=` is optional; a character outside the alphabet or
/// an impossible length fails, naming where.
///
/// `padding` says whether trailing `=` must be there (`true`) or must not
/// (`false`); left out, either is read. `strict` refuses what the default
/// tolerates: an incomplete run of `=`, and spare bits after the last byte that
/// are not zero (RFC 4648 §3.5). Together they accept exactly the one spelling
/// `encode` writes, which is what a format that compares or signs the text needs.
///
/// `whitespace` folds a body that arrived with its line breaks in it — an HTTP
/// header split by a proxy, a key copied out of a terminal — and still refuses
/// every character that is not a digit. Unlike [`decode_lossy`](#decode_lossy)
/// it does not throw the rest of the input away at the first thing it does not
/// recognise.
fn fast_decode_b64(
  n : Int32,
  code_at : (Int32) -> Int32,
  table : Array[Int32],
  padding : Bool?,
  strict : Bool,
) -> Bytes? {
  if n == 0 {
    return Some(b"")
  }
  let mut pad = 0
  if code_at(n - 1) == 61 {
    pad = 1
    if n >= 2 && code_at(n - 2) == 61 {
      pad = 2
    }
  }
  match padding {
    Some(true) => if n % 4 != 0 { return None }
    Some(false) => if pad > 0 { return None }
    None => ()
  }
  let data_len = n - pad
  if pad > 0 {
    if strict && n % 4 != 0 {
      return None
    }
    if (data_len + pad) % 4 != 0 {
      return None
    }
  }
  let full = data_len / 4
  let rem = data_len % 4
  if rem == 1 {
    return None
  }
  let out_len = full * 3 + (if rem == 2 { 1 } else if rem == 3 { 2 } else { 0 })
  let out = Array::make(out_len, b'\x00')
  let mut i = 0
  let mut o = 0
  let full_end = full * 4
  while i < full_end {
    let c0 = code_at(i)
    let c1 = code_at(i + 1)
    let c2 = code_at(i + 2)
    let c3 = code_at(i + 3)
    if (c0 | c1 | c2 | c3) >= 128 {
      return None
    }
    let v0 = table[c0]
    let v1 = table[c1]
    let v2 = table[c2]
    let v3 = table[c3]
    if (v0 | v1 | v2 | v3) < 0 {
      return None
    }
    out[o] = ((v0 << 2) | (v1 >> 4)).to_byte()
    out[o + 1] = (((v1 & 0x0f) << 4) | (v2 >> 2)).to_byte()
    out[o + 2] = (((v2 & 0x03) << 6) | v3).to_byte()
    i = i + 4
    o = o + 3
  }
  if rem == 2 {
    let c0 = code_at(i)
    let c1 = code_at(i + 1)
    if (c0 | c1) >= 128 {
      return None
    }
    let v0 = table[c0]
    let v1 = table[c1]
    if (v0 | v1) < 0 {
      return None
    }
    if strict && (v1 & 0x0f) != 0 {
      return None
    }
    out[o] = ((v0 << 2) | (v1 >> 4)).to_byte()
  } else if rem == 3 {
    let c0 = code_at(i)
    let c1 = code_at(i + 1)
    let c2 = code_at(i + 2)
    if (c0 | c1 | c2) >= 128 {
      return None
    }
    let v0 = table[c0]
    let v1 = table[c1]
    let v2 = table[c2]
    if (v0 | v1 | v2) < 0 {
      return None
    }
    if strict && (v2 & 0x03) != 0 {
      return None
    }
    out[o] = ((v0 << 2) | (v1 >> 4)).to_byte()
    out[o + 1] = (((v1 & 0x0f) << 4) | (v2 >> 2)).to_byte()
  }
  Some(Bytes::from_array(out))
}

///|
pub fn decode(
  input : StringView,
  kind~ : Kind = Std,
  padding? : Bool,
  strict~ : Bool = false,
  whitespace~ : Bool = false,
) -> Bytes raise @moonbase.Refused {
  let table = lookup(kind)
  if !whitespace {
    match
      fast_decode_b64(
        input.length(),
        fn(i) { input[i].to_int() },
        table,
        padding,
        strict,
      ) {
      Some(bytes) => return bytes
      None => ()
    }
  }
  @internal.unpack(input, 6, table, false, padding?, strict~, whitespace~)
}

///|
/// Decode from ASCII bytes, for callers who never had a string.
pub fn decode_bytes(
  input : BytesView,
  kind~ : Kind = Std,
  padding? : Bool,
  strict~ : Bool = false,
  whitespace~ : Bool = false,
) -> Bytes raise @moonbase.Refused {
  let table = lookup(kind)
  if !whitespace {
    match
      fast_decode_b64(
        input.length(),
        fn(i) { input[i].to_int() },
        table,
        padding,
        strict,
      ) {
      Some(bytes) => return bytes
      None => ()
    }
  }
  @internal.unpack_bytes(input, 6, table, false, padding?, strict~, whitespace~)
}

///|
/// Decode, skipping anything outside the alphabet — the newlines in a PEM body,
/// the whitespace in a pasted token.
pub fn decode_lossy(input : StringView, kind~ : Kind = Std) -> Bytes {
  try @internal.unpack(input, 6, lookup(kind), true) catch {
    _ => b""
  } noraise {
    bytes => bytes
  }
}

///|
/// Decode either alphabet at once, for input whose spelling is not known in
/// advance: `-_` and `+/` are accepted together, since no encoding uses both.
pub fn decode_any(input : StringView) -> Bytes raise @moonbase.Refused {
  @internal.unpack(input, 6, any_lookup, false)
}

///|
/// A streaming encoder: three bytes are four characters, so up to two bytes
/// wait for the next chunk and the total is the same at any chunking.
pub fn sink(kind~ : Kind = Std, padding~ : Bool = true) -> @moonbase.Sink {
  @moonbase.Sink::new(6, digits(kind), padding)
}

///|
/// A streaming decoder. Up to three characters wait for the next chunk; a
/// failure names the index in the whole input, not in the chunk.
pub fn source(kind~ : Kind = Std, lossy~ : Bool = false) -> @moonbase.Source {
  @moonbase.Source::new(6, lookup(kind), lossy)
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

///|
fn digits(kind : Kind) -> Array[Char] {
  match kind {
    Std => std_digits
    Url => url_digits
  }
}

///|
fn lookup(kind : Kind) -> Array[Int32] {
  match kind {
    Std => std_lookup
    Url => url_lookup
  }
}

///|
let letters : String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"

///|
let std_text : String = letters + "+/"

///|
let url_text : String = letters + "-_"

///|
let std_digits : Array[Char] = std_text.to_array()

///|
let url_digits : Array[Char] = url_text.to_array()

///|
let std_lookup : Array[Int32] = @internal.lookup_of(std_text)

///|
let url_lookup : Array[Int32] = @internal.lookup_of(url_text)

///|
let any_lookup : Array[Int32] = @internal.lookup_of_both(std_text, url_text)
