// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Which of the four base85 spellings is in use.
///
/// Ascii85 is Adobe's: it lives inside PostScript and PDF, writes a group of
/// four zero bytes as a single `z`, and lets the last group be short. Z85 is
/// ZeroMQ's (RFC 32): the same five-for-four arithmetic over an alphabet safe to
/// put inside a string literal, but with no shortcuts, so the length must be a
/// multiple of four. `B85` is the RFC 1924 alphabet over the same four-byte
/// groups, without the `z` and with a short last group — the spelling git writes
/// in a binary patch. `Ipv6` is RFC 1924's other reading of that alphabet: the
/// input is one 128-bit number, not a run of groups.
#derive(Eq, Debug)
pub(all) enum Kind {
  Ascii85
  Z85
  B85
  Ipv6
}

///|
pub extend Kind with Eq::{equal, not_equal}

///|
pub extend Kind with Debug::{to_repr}

///|
/// Encode bytes as base85.
///
/// Fails only for the two kinds that know how long their input is: Z85 with a
/// length that is not a multiple of four, because ZeroMQ's frame is four bytes
/// and it defines no short tail; and `Ipv6` with a length that is not sixteen,
/// because RFC 1924 is about addresses. Ascii85 and `B85` shorten their last
/// group instead, so they encode whatever they are given.
pub fn encode(
  input : BytesView,
  kind~ : Kind = Ascii85,
) -> String raise @moonbase.Refused {
  match kind {
    Ipv6 => address_encode(input)
    Z85 => {
      if input.length() % 4 != 0 {
        raise Truncated(at=input.length())
      }
      blocks(input, z85_digits, false)
    }
    Ascii85 => blocks(input, ascii85_digits, true)
    B85 => blocks(input, ipv6_digits, false)
  }
}

///|
/// The same encoding, as the ASCII bytes it would be written with.
pub fn encode_bytes(
  input : BytesView,
  kind~ : Kind = Ascii85,
) -> Bytes raise @moonbase.Refused {
  @internal.ascii(encode(input, kind~))
}

///|
/// Decode base85 back to bytes.
///
/// Ascii85 is read the way Adobe's filter is specified: `z` is a group of four
/// zero bytes, `y` is the eight groups PostScript abbreviates the same way, any
/// whitespace between digits is the writer's line breaking rather than data, and
/// the `<~` … `~>` markers a PostScript stream wraps the payload with are not
/// part of it. Z85 requires a length that is a multiple of five and takes
/// nothing else, because ZeroMQ's frame has no short group and no shortcuts.
/// `Ipv6` reads a 128-bit number and always gives back sixteen bytes.
pub fn decode(
  input : StringView,
  kind~ : Kind = Ascii85,
) -> Bytes raise @moonbase.Refused {
  match kind {
    Ipv6 => address_decode(input)
    Z85 => groups(input, z85_lookup, false)
    B85 => groups(input, ipv6_lookup, true)
    Ascii85 => ascii85_decode(input, false)
  }
}

///|
/// Decode from ASCII bytes, for callers who never had a string.
pub fn decode_bytes(
  input : BytesView,
  kind~ : Kind = Ascii85,
) -> Bytes raise @moonbase.Refused {
  decode(@internal.text_of(input), kind~)
}

///|
/// Decode, skipping anything outside the alphabet — the line breaks Adobe wraps
/// a PostScript stream with, the spaces in a pasted string, a marker a copy lost
/// on the way.
pub fn decode_lossy(input : StringView, kind~ : Kind = Ascii85) -> Bytes {
  if kind == Ascii85 {
    return try ascii85_decode(input, true) catch {
      _ => b""
    } noraise {
      bytes => bytes
    }
  }
  let table = match kind {
    Z85 => z85_lookup
    B85 => ipv6_lookup
    Ipv6 => ipv6_lookup
    Ascii85 => ascii85_lookup
  }
  let kept = StringBuilder()
  for i in 0..<input.length() {
    let code = input[i].to_int()
    if code >= 0 && code < 128 && table[code] >= 0 {
      kept.write_char(input[i].unsafe_to_char())
    }
  }
  try decode(kept.to_string(), kind~) catch {
    _ => b""
  } noraise {
    bytes => bytes
  }
}

///|
/// RFC 1924 puts a whole address in one number, so its digits are the
/// positional encoder's — with the leading-zero rule taken back out, because the
/// all-zero address is `0`, not sixteen zero digits.
fn address_encode(input : BytesView) -> String raise @moonbase.Refused {
  if input.length() != 16 {
    raise Truncated(at=input.length())
  }
  let mut zeros = 0
  while zeros < 16 && input[zeros].to_int() == 0 {
    zeros = zeros + 1
  }
  if zeros == 16 {
    return ipv6_digits[0].to_string()
  }
  @moonbase.encode(input[zeros:], ipv6_alphabet)
}

///|
/// The reverse, which always gives sixteen bytes: an address has a width even
/// when its number does not. A number too large for 128 bits is a failure at
/// its first digit, not a wrapped address.
fn address_decode(input : StringView) -> Bytes raise @moonbase.Refused {
  if input.length() == 0 {
    raise Truncated(at=0)
  }
  let raw = @moonbase.decode(input, ipv6_alphabet)
  if raw.length() > 16 {
    raise Bad(at=0, char=input[0].unsafe_to_char())
  }
  let out = Array::make(16, b'\x00')
  let shift = 16 - raw.length()
  for i in 0..<raw.length() {
    out[shift + i] = raw[i]
  }
  Bytes::from_array(out)
}

///|
/// Encode a run of four-byte groups, five characters each.
///
/// `short` decides what a trailing group of fewer than four bytes does: Ascii85
/// writes `n + 1` characters for `n` bytes, Z85 never gets here with one.
fn blocks(input : BytesView, digits : Array[Char], short : Bool) -> String {
  let out = StringBuilder()
  let n = input.length()
  let mut i = 0
  while i + 4 <= n {
    write_group(input, i, 4, digits, out, short)
    i = i + 4
  }
  if i < n {
    write_group(input, i, n - i, digits, out, short)
  }
  out.to_string()
}

///|
/// One group: `length` bytes from `at`, widened with zero bytes to four.
fn write_group(
  input : BytesView,
  at : Int32,
  length : Int32,
  digits : Array[Char],
  out : StringBuilder,
  short : Bool,
) -> Unit {
  let mut value = 0L
  for k in 0..<4 {
    let byte = if k < length { input[at + k].to_int().to_int64() } else { 0L }
    value = (value << 8) | byte
  }
  if short && length == 4 && value == 0L {
    out.write_char('z')
    return
  }
  let chars : Array[Char] = []
  let mut left = value
  for _ in 0..<5 {
    chars.push(digits[(left % 85L).to_int()])
    left = left / 85L
  }
  // Ascii85 writes one character more than it has bytes; a full group is five.
  let want = if length < 4 { length + 1 } else { 5 }
  let mut k = 5
  while k > 5 - want {
    k = k - 1
    out.write_char(chars[k])
  }
}

///|
/// Decode a run of five-character groups, four bytes each.
///
/// `tails` says whether the last group may be short, which it may where the
/// encoder is allowed to write one: a group of `n` bytes is `n + 1` characters,
/// so the result is `n` bytes. A lone character is `n = 0` and is refused either
/// way.
fn groups(
  input : StringView,
  table : Array[Int32],
  tails : Bool,
) -> Bytes raise @moonbase.Refused {
  let out : Array[Byte] = []
  let n = input.length()
  let mut i = 0
  while i < n {
    let rest = n - i
    let length = if rest >= 5 { 5 } else { rest }
    if length < 5 && (!tails || length < 2) {
      raise Truncated(at=i)
    }
    let mut value = 0L
    for k in 0..<5 {
      if k >= length {
        // A short group is completed with the largest digit, the way every
        // decoder of this family does it: it makes an overflowing tail
        // impossible to accept silently.
        value = value * 85L + 84L
        continue
      }
      let code = input[i + k].to_int()
      let digit = if code >= 0 && code < 128 { table[code] } else { -1 }
      if digit < 0 {
        raise Bad(at=i + k, char=input[i + k].unsafe_to_char())
      }
      value = value * 85L + digit.to_int64()
    }
    if value > 0xffffffffL {
      raise Bad(at=i, char=input[i].unsafe_to_char())
    }
    let bytes = if length == 5 { 4 } else { length - 1 }
    for k in 0..<bytes {
      out.push(((value >> ((3 - k) * 8)) & 0xffL).to_int().to_byte())
    }
    i = i + length
  }
  Bytes::from_array(out)
}

///|
/// Ascii85's own reader.
///
/// It walks the input once, so every failure names the index the caller has, and
/// it is the only reader that has to know about whitespace: Adobe's filter
/// says the line breaks were put there by whoever wrote the stream, which is why
/// every decoder of it skips them instead of refusing the body.
///
/// `lossy` turns every character outside the alphabet into nothing, which is
/// what [`decode_lossy`](#decode_lossy) is.
fn ascii85_decode(
  input : StringView,
  lossy : Bool,
) -> Bytes raise @moonbase.Refused {
  let n = input.length()
  let mut from = 0
  let mut to = n
  // PostScript wraps the payload: `<~` before it and `~>` after it. A body
  // without the opening marker is read as it stands, which is how every other
  // Ascii85 writer spells it.
  if n >= 4 && input[0] == '<' && input[1] == '~' {
    if input[n - 1] != '>' || input[n - 2] != '~' {
      raise Truncated(at=n)
    }
    from = 2
    to = n - 2
  }
  let out : Array[Byte] = []
  let pending : Array[Int32] = []
  let mut at = from
  let mut i = from
  while i < to {
    let code = input[i].to_int()
    if is_blank(code) {
      i = i + 1
      continue
    }
    // `z` is four zero bytes and `y` is thirty-two; PostScript defines both, and
    // neither can stand inside a group.
    if code == 122 || code == 121 {
      if pending.length() != 0 {
        raise Bad(at=i, char=input[i].unsafe_to_char())
      }
      let zeros = if code == 122 { 1 } else { 8 }
      for _ in 0..<zeros {
        out.push(b'\x00')
        out.push(b'\x00')
        out.push(b'\x00')
        out.push(b'\x00')
      }
      i = i + 1
      at = i
      continue
    }
    let digit = if code >= 0 && code < 128 { ascii85_lookup[code] } else { -1 }
    if digit < 0 {
      if lossy {
        i = i + 1
        continue
      }
      raise Bad(at=i, char=input[i].unsafe_to_char())
    }
    if pending.length() == 0 {
      at = i
    }
    pending.push(digit)
    if pending.length() == 5 {
      let value = fold_group(pending, 5)
      if value > 0xffffffffL {
        raise Bad(at~, char=input[at].unsafe_to_char())
      }
      for k in 0..<4 {
        out.push(((value >> ((3 - k) * 8)) & 0xffL).to_int().to_byte())
      }
      pending.clear()
      at = i + 1
    }
    i = i + 1
  }
  let rest = pending.length()
  if rest > 0 {
    if rest == 1 {
      raise Truncated(at~)
    }
    let value = fold_group(pending, rest)
    if value > 0xffffffffL {
      raise Bad(at~, char=input[at].unsafe_to_char())
    }
    for k in 0..<(rest - 1) {
      out.push(((value >> ((3 - k) * 8)) & 0xffL).to_int().to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
/// The whitespace an Ascii85 body may be broken with: the four ASCII blanks and
/// the two the character set puts beside them.
fn is_blank(code : Int32) -> Bool {
  code == 32 ||
  code == 9 ||
  code == 10 ||
  code == 13 ||
  code == 11 ||
  code == 12
}
