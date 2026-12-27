// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Constant-time select: returns `a` if `mask == -1`, `b` if `mask == 0`.
#inline
fn select(mask : Int32, a : Int32, b : Int32) -> Int32 {
  (mask & a) | (mask.lnot() & b)
}

///|
/// Constant-time range predicate: returns `-1` if `lo <= x && x <= hi`, else `0`.
#inline
fn in_range(x : Int32, lo : Int32, hi : Int32) -> Int32 {
  let ge = ((x - lo) >> 31).lnot()
  let le = ((hi - x) >> 31).lnot()
  ge & le
}

///|
/// Constant-time equality predicate: returns `-1` if `x == y`, else `0`.
#inline
fn eq_mask(x : Int32, y : Int32) -> Int32 {
  let d = x ^ y
  ((d | (0 - d)) >> 31).lnot()
}

///|
/// Encode one 4-bit nibble without table lookup.
#inline
fn hex_enc_nibble(v : Int32, upper : Bool) -> Int32 {
  let alpha = if upper { 55 } else { 87 }
  let is_letter = ((v - 10) >> 31).lnot()
  v + select(is_letter, alpha, 48)
}

///|
/// Decode one ASCII byte as a hex nibble in constant time; returns `-1` if invalid.
#inline
fn hex_dec_char(c : Int32) -> Int32 {
  let m_dig = in_range(c, 48, 57)
  let m_up = in_range(c, 65, 70)
  let m_lo = in_range(c, 97, 102)
  let mut r = -1
  r = select(m_dig, c - 48, r)
  r = select(m_up, c - 55, r)
  r = select(m_lo, c - 87, r)
  r
}

///|
/// Encode one 6-bit value as Base64 ASCII without table lookup.
#inline
fn b64_enc_sextet(v : Int32, url : Bool) -> Int32 {
  let m_up = in_range(v, 0, 25)
  let m_lo = in_range(v, 26, 51)
  let m_dig = in_range(v, 52, 61)
  let m_62 = eq_mask(v, 62)
  let c62 = if url { 45 } else { 43 }
  let c63 = if url { 95 } else { 47 }
  let mut r = c63
  r = select(m_62, c62, r)
  r = select(m_dig, v - 52 + 48, r)
  r = select(m_lo, v - 26 + 97, r)
  r = select(m_up, v + 65, r)
  r
}

///|
/// Decode one ASCII byte as a Base64 6-bit value in constant time; returns `-1` if invalid.
#inline
fn b64_dec_char(c : Int32, url : Bool) -> Int32 {
  let m_up = in_range(c, 65, 90)
  let m_lo = in_range(c, 97, 122)
  let m_dig = in_range(c, 48, 57)
  let m_62 = eq_mask(c, if url { 45 } else { 43 })
  let m_63 = eq_mask(c, if url { 95 } else { 47 })
  let mut r = -1
  r = select(m_up, c - 65, r)
  r = select(m_lo, c - 97 + 26, r)
  r = select(m_dig, c - 48 + 52, r)
  r = select(m_62, 62, r)
  r = select(m_63, 63, r)
  r
}

///|
/// Encode one 5-bit value as Base32 ASCII (RFC 4648 Std or Hex) without table lookup.
#inline
fn b32_enc_quintet(v : Int32, hex : Bool) -> Int32 {
  if hex {
    let m_dig = in_range(v, 0, 9)
    select(m_dig, v + 48, v - 10 + 65)
  } else {
    let m_alpha = in_range(v, 0, 25)
    select(m_alpha, v + 65, v - 26 + 50)
  }
}

///|
/// Decode one ASCII byte as a Base32 5-bit value (case-insensitive) in constant time.
#inline
fn b32_dec_char(c : Int32, hex : Bool) -> Int32 {
  if hex {
    let m_dig = in_range(c, 48, 57)
    let m_up = in_range(c, 65, 86)
    let m_lo = in_range(c, 97, 118)
    let mut r = -1
    r = select(m_dig, c - 48, r)
    r = select(m_up, c - 55, r)
    r = select(m_lo, c - 87, r)
    r
  } else {
    let m_up = in_range(c, 65, 90)
    let m_lo = in_range(c, 97, 122)
    let m_dig = in_range(c, 50, 55)
    let mut r = -1
    r = select(m_up, c - 65, r)
    r = select(m_lo, c - 97, r)
    r = select(m_dig, c - 50 + 26, r)
    r
  }
}

///|
/// Encode ASCII bytes to a String.
fn bytes_to_ascii(bytes : FixedArray[Byte], len : Int32) -> String {
  let out = StringBuilder(capacity=len)
  for i in 0..<len {
    out.write_char(bytes[i].to_int().unsafe_to_char())
  }
  out.to_string()
}

///|
/// Constant-time hexadecimal encode (ASCII bytes).
pub fn hex_encode_bytes(input : BytesView, upper~ : Bool = false) -> Bytes {
  let n = input.length()
  let out = FixedArray::make(n * 2, b'\x00')
  for i in 0..<n {
    let b = input[i].to_int()
    out[i * 2] = hex_enc_nibble((b >> 4) & 0x0f, upper).to_byte()
    out[i * 2 + 1] = hex_enc_nibble(b & 0x0f, upper).to_byte()
  }
  Bytes::from_array(out)
}

///|
/// Constant-time hexadecimal encode.
pub fn hex_encode(input : BytesView, upper~ : Bool = false) -> String {
  let b = hex_encode_bytes(input, upper~)
  let out = StringBuilder(capacity=b.length())
  for i in 0..<b.length() {
    out.write_char(b[i].to_int().unsafe_to_char())
  }
  out.to_string()
}

///|
/// Constant-time hexadecimal decode (case-insensitive).
pub fn hex_decode_bytes(input : BytesView) -> Bytes raise @moonbase.Refused {
  let n = input.length()
  let pairs = n / 2
  let out = FixedArray::make(pairs, b'\x00')
  let mut bad = 0
  for i in 0..<pairs {
    let c0 = input[i * 2].to_int()
    let c1 = input[i * 2 + 1].to_int()
    let v0 = hex_dec_char(c0)
    let v1 = hex_dec_char(c1)
    bad = bad | v0 | v1
    out[i] = ((v0 << 4) | v1).to_byte()
  }
  if bad < 0 {
    for i in 0..<(pairs * 2) {
      let c = input[i].to_int()
      if hex_dec_char(c) < 0 {
        raise @moonbase.Bad(at=i, char=c.unsafe_to_char())
      }
    }
  }
  if n % 2 != 0 {
    let last = input[n - 1].to_int()
    if hex_dec_char(last) < 0 {
      raise @moonbase.Bad(at=n - 1, char=last.unsafe_to_char())
    }
    raise @moonbase.Truncated(at=n)
  }
  Bytes::from_array(out)
}

///|
/// Constant-time hexadecimal decode from StringView.
pub fn hex_decode(input : StringView) -> Bytes raise @moonbase.Refused {
  let n = input.length()
  let buf = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let c = input[i].to_int()
    if c >= 128 {
      raise @moonbase.Bad(at=i, char=c.unsafe_to_char())
    }
    buf[i] = c.to_byte()
  }
  hex_decode_bytes(Bytes::from_array(buf)[:])
}

///|
/// Constant-time Base64 encode (ASCII bytes).
pub fn base64_encode_bytes(
  input : BytesView,
  url~ : Bool = false,
  padding~ : Bool = true,
) -> Bytes {
  let n = input.length()
  let full = n / 3
  let rem = n % 3
  let mut cap = full * 4
  if rem == 1 {
    cap = cap + (if padding { 4 } else { 2 })
  } else if rem == 2 {
    cap = cap + (if padding { 4 } else { 3 })
  }
  let out = FixedArray::make(cap, b'\x00')
  let mut o = 0
  let mut i = 0
  while i + 3 <= n {
    let b0 = input[i].to_int()
    let b1 = input[i + 1].to_int()
    let b2 = input[i + 2].to_int()
    out[o] = b64_enc_sextet(b0 >> 2, url).to_byte()
    out[o + 1] = b64_enc_sextet(((b0 & 0x03) << 4) | (b1 >> 4), url).to_byte()
    out[o + 2] = b64_enc_sextet(((b1 & 0x0f) << 2) | (b2 >> 6), url).to_byte()
    out[o + 3] = b64_enc_sextet(b2 & 0x3f, url).to_byte()
    i = i + 3
    o = o + 4
  }
  if rem == 1 {
    let b0 = input[i].to_int()
    out[o] = b64_enc_sextet(b0 >> 2, url).to_byte()
    out[o + 1] = b64_enc_sextet((b0 & 0x03) << 4, url).to_byte()
    if padding {
      out[o + 2] = b'='
      out[o + 3] = b'='
    }
  } else if rem == 2 {
    let b0 = input[i].to_int()
    let b1 = input[i + 1].to_int()
    out[o] = b64_enc_sextet(b0 >> 2, url).to_byte()
    out[o + 1] = b64_enc_sextet(((b0 & 0x03) << 4) | (b1 >> 4), url).to_byte()
    out[o + 2] = b64_enc_sextet((b1 & 0x0f) << 2, url).to_byte()
    if padding {
      out[o + 3] = b'='
    }
  }
  Bytes::from_array(out)
}

///|
/// Constant-time Base64 encode.
pub fn base64_encode(
  input : BytesView,
  url~ : Bool = false,
  padding~ : Bool = true,
) -> String {
  let b = base64_encode_bytes(input, url~, padding~)
  let out = FixedArray::make(b.length(), b'\x00')
  for i in 0..<b.length() {
    out[i] = b[i]
  }
  bytes_to_ascii(out, b.length())
}

///|
/// Constant-time Base64 decode from ASCII bytes.
pub fn base64_decode_bytes(
  input : BytesView,
  url~ : Bool = false,
  padding? : Bool,
  strict~ : Bool = false,
) -> Bytes raise @moonbase.Refused {
  let n = input.length()
  if n == 0 {
    return b""
  }
  let mut pads = 0
  let mut first_pad = n
  for i in 0..<n {
    let is_eq = eq_mask(input[i].to_int(), 61)
    if is_eq != 0 && first_pad == n {
      first_pad = i
    }
    if is_eq != 0 {
      pads = pads + 1
    } else if first_pad < n {
      raise @moonbase.Padding(at=i)
    }
  }
  let data_len = n - pads
  let rem = data_len % 4
  if rem == 1 {
    raise @moonbase.Truncated(at=n)
  }
  let want = (4 - rem) % 4
  match padding {
    Some(true) if pads < want => raise @moonbase.Padding(at=n)
    Some(true) if pads > want => raise @moonbase.Padding(at=first_pad + want)
    Some(false) if pads > 0 => raise @moonbase.Padding(at=first_pad)
    _ => ()
  }
  if strict && pads > 0 && pads != want {
    raise @moonbase.Padding(at=first_pad)
  }
  let full = data_len / 4
  let out_len = full * 3 + (if rem == 2 { 1 } else if rem == 3 { 2 } else { 0 })
  let out = FixedArray::make(out_len, b'\x00')
  let mut bad = 0
  let mut i = 0
  let mut o = 0
  while i < full * 4 {
    let v0 = b64_dec_char(input[i].to_int(), url)
    let v1 = b64_dec_char(input[i + 1].to_int(), url)
    let v2 = b64_dec_char(input[i + 2].to_int(), url)
    let v3 = b64_dec_char(input[i + 3].to_int(), url)
    bad = bad | v0 | v1 | v2 | v3
    out[o] = ((v0 << 2) | (v1 >> 4)).to_byte()
    out[o + 1] = (((v1 & 0x0f) << 4) | (v2 >> 2)).to_byte()
    out[o + 2] = (((v2 & 0x03) << 6) | v3).to_byte()
    i = i + 4
    o = o + 3
  }
  let mut tail_bits = 0
  if rem == 2 {
    let v0 = b64_dec_char(input[i].to_int(), url)
    let v1 = b64_dec_char(input[i + 1].to_int(), url)
    bad = bad | v0 | v1
    tail_bits = v1 & 0x0f
    out[o] = ((v0 << 2) | (v1 >> 4)).to_byte()
  } else if rem == 3 {
    let v0 = b64_dec_char(input[i].to_int(), url)
    let v1 = b64_dec_char(input[i + 1].to_int(), url)
    let v2 = b64_dec_char(input[i + 2].to_int(), url)
    bad = bad | v0 | v1 | v2
    tail_bits = v2 & 0x03
    out[o] = ((v0 << 2) | (v1 >> 4)).to_byte()
    out[o + 1] = (((v1 & 0x0f) << 4) | (v2 >> 2)).to_byte()
  }
  if bad < 0 {
    for k in 0..<data_len {
      let c = input[k].to_int()
      if b64_dec_char(c, url) < 0 {
        raise @moonbase.Bad(at=k, char=c.unsafe_to_char())
      }
    }
  }
  if strict && tail_bits != 0 {
    raise @moonbase.Padding(at=data_len - 1)
  }
  Bytes::from_array(out)
}

///|
/// Constant-time Base64 decode from StringView.
pub fn base64_decode(
  input : StringView,
  url~ : Bool = false,
  padding? : Bool,
  strict~ : Bool = false,
) -> Bytes raise @moonbase.Refused {
  let n = input.length()
  let buf = FixedArray::make(n, b'\x00')
  for i in 0..<n {
    let c = input[i].to_int()
    if c >= 128 {
      raise @moonbase.Bad(at=i, char=c.unsafe_to_char())
    }
    buf[i] = c.to_byte()
  }
  base64_decode_bytes(Bytes::from_array(buf)[:], url~, padding?, strict~)
}
