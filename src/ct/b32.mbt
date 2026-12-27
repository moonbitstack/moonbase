// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Constant-time Base32 encode (RFC 4648 Std or Hex, ASCII bytes).
pub fn base32_encode_bytes(
  input : BytesView,
  hex~ : Bool = false,
  padding~ : Bool = true,
) -> Bytes {
  let out : Array[Byte] = []
  let mut buffer = 0
  let mut held = 0
  for i in 0..<input.length() {
    buffer = (buffer << 8) | input[i].to_int()
    held = held + 8
    while held >= 5 {
      held = held - 5
      out.push(b32_enc_quintet((buffer >> held) & 0x1f, hex).to_byte())
    }
    buffer = buffer & ((1 << held) - 1)
  }
  if held > 0 {
    out.push(b32_enc_quintet((buffer << (5 - held)) & 0x1f, hex).to_byte())
  }
  if padding {
    while out.length() % 8 != 0 {
      out.push(b'=')
    }
  }
  Bytes::from_array(out)
}

///|
/// Constant-time Base32 encode (RFC 4648 Std or Hex).
pub fn base32_encode(
  input : BytesView,
  hex~ : Bool = false,
  padding~ : Bool = true,
) -> String {
  let b = base32_encode_bytes(input, hex~, padding~)
  let out = FixedArray::make(b.length(), b'\x00')
  for i in 0..<b.length() {
    out[i] = b[i]
  }
  bytes_to_ascii(out, b.length())
}

///|
/// Constant-time Base32 decode (RFC 4648 Std or Hex, case-insensitive) from ASCII bytes.
pub fn base32_decode_bytes(
  input : BytesView,
  hex~ : Bool = false,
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
  let mut buffer = 0
  let mut held = 0
  let mut bad = 0
  let out : Array[Byte] = []
  for i in 0..<data_len {
    let v = b32_dec_char(input[i].to_int(), hex)
    bad = bad | v
    buffer = (buffer << 5) | (v & 0x1f)
    held = held + 5
    while held >= 8 {
      held = held - 8
      out.push(((buffer >> held) & 0xff).to_byte())
    }
    buffer = buffer & ((1 << held) - 1)
  }
  if bad < 0 {
    for i in 0..<data_len {
      let c = input[i].to_int()
      if b32_dec_char(c, hex) < 0 {
        raise @moonbase.Bad(at=i, char=c.unsafe_to_char())
      }
    }
  }
  if data_len * 5 % 8 >= 5 {
    raise @moonbase.Truncated(at=n)
  }
  let want = (8 - data_len % 8) % 8
  match padding {
    Some(true) if pads < want => raise @moonbase.Padding(at=n)
    Some(true) if pads > want => raise @moonbase.Padding(at=first_pad + want)
    Some(false) if pads > 0 => raise @moonbase.Padding(at=first_pad)
    _ => ()
  }
  if strict {
    if pads > 0 && pads != want {
      raise @moonbase.Padding(at=first_pad)
    }
    if buffer != 0 {
      raise @moonbase.Padding(at=data_len - 1)
    }
  }
  Bytes::from_array(out)
}

///|
/// Constant-time Base32 decode from StringView.
pub fn base32_decode(
  input : StringView,
  hex~ : Bool = false,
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
  base32_decode_bytes(Bytes::from_array(buf)[:], hex~, padding?, strict~)
}
