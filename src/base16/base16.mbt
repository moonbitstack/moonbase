// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Which case the digits are written in. Decoding accepts either whatever this
/// says, since a hexadecimal document written by someone else is as likely to
/// be upper case as lower.
#derive(Eq, Debug)
pub(all) enum Kind {
  Lower
  Upper
}

///|
pub extend Kind with Eq::{equal, not_equal}

///|
pub extend Kind with Debug::{to_repr}

///|
/// Encode bytes as hexadecimal (RFC 4648 §8).
///
/// Each byte becomes exactly two characters, so a leading `0x00` stays `"00"`
/// — unlike a big-integer conversion, which drops leading zeros.
pub fn encode(
  input : BytesView,
  kind~ : Kind = Lower,
  ct~ : Bool = false,
) -> String {
  if ct {
    return @ct.hex_encode(input, upper=kind == Upper)
  }
  let table = digits(kind)
  let out = StringBuilder(capacity=input.length() * 2)
  for i in 0..<input.length() {
    let byte = input[i].to_int()
    out.write_char(table[byte >> 4])
    out.write_char(table[byte & 0x0f])
  }
  out.to_string()
}

///|
/// The same encoding, as the ASCII bytes it would be written with.
pub fn encode_bytes(
  input : BytesView,
  kind~ : Kind = Lower,
  ct~ : Bool = false,
) -> Bytes {
  if ct {
    return @ct.hex_encode_bytes(input, upper=kind == Upper)
  }
  let table = byte_digits(kind)
  let n = input.length()
  let out = Array::make(n * 2, b'\x00')
  for i in 0..<n {
    let byte = input[i].to_int()
    out[i * 2] = table[byte >> 4]
    out[i * 2 + 1] = table[byte & 0x0f]
  }
  Bytes::from_array(out)
}

///|
/// Encode with a colon between every byte, the spelling certificate
/// fingerprints and MAC addresses are written in.
pub fn encode_colons(input : BytesView, kind~ : Kind = Lower) -> String {
  let table = digits(kind)
  let out = StringBuilder()
  for i in 0..<input.length() {
    if i > 0 {
      out.write_char(':')
    }
    let byte = input[i].to_int()
    out.write_char(table[byte >> 4])
    out.write_char(table[byte & 0x0f])
  }
  out.to_string()
}

///|
/// Decode hexadecimal, in either case. Fails at the first character that is not
/// a hexadecimal digit, or when the length is odd.
///
/// `whitespace` folds a dump that was written out with spaces between the
/// bytes and still refuses every character that is not a digit.
pub fn decode(
  input : StringView,
  whitespace~ : Bool = false,
  ct~ : Bool = false,
) -> Bytes raise @moonbase.Refused {
  if ct && !whitespace {
    return @ct.hex_decode(input)
  }
  @internal.unpack(input, 4, lookup, false, whitespace~)
}

///|
/// Decode from ASCII bytes, for callers who never had a string.
pub fn decode_bytes(
  input : BytesView,
  whitespace~ : Bool = false,
  ct~ : Bool = false,
) -> Bytes raise @moonbase.Refused {
  if ct && !whitespace {
    return @ct.hex_decode_bytes(input)
  }
  @internal.unpack_bytes(input, 4, lookup, false, whitespace~)
}

///|
/// Decode, skipping anything that is not a hexadecimal digit — colons in a
/// fingerprint, spaces in a hex dump, newlines in a dump of a key.
pub fn decode_lossy(input : StringView) -> Bytes {
  try @internal.unpack(input, 4, lookup, true) catch {
    _ => b""
  } noraise {
    bytes => bytes
  }
}

///|
/// A streaming encoder: one byte is two characters, so no chunk ever has to
/// wait for the next one.
pub fn sink(kind~ : Kind = Lower) -> @moonbase.Sink {
  @moonbase.Sink::new(4, digits(kind), false)
}

///|
/// A streaming decoder. The nibble that straddles two chunks is carried, so a
/// chunk need not end on a byte boundary.
pub fn source(lossy~ : Bool = false) -> @moonbase.Source {
  @moonbase.Source::new(4, lookup, lossy)
}

///|
/// Write an unsigned 64-bit integer in hexadecimal without leading zeros (`0UL`
/// encodes as `"0"`).
pub fn encode_int(value : UInt64, kind~ : Kind = Lower) -> String {
  if value == 0UL {
    return "0"
  }
  let table = digits(kind)
  let hex : Array[Char] = []
  let mut left = value
  while left > 0UL {
    hex.push(table[(left & 0x0fUL).to_int()])
    left = left >> 4
  }
  let out = StringBuilder()
  let mut i = hex.length() - 1
  while i >= 0 {
    out.write_char(hex[i])
    i = i - 1
  }
  out.to_string()
}

///|
/// Read an unsigned 64-bit integer in hexadecimal (case-insensitive).
///
/// Raises `Refused::Truncated` on empty input or `Refused::Bad` on non-hex
/// characters or 64-bit unsigned overflow.
pub fn decode_int(input : StringView) -> UInt64 raise @moonbase.Refused {
  if input.length() == 0 {
    raise @moonbase.Truncated(at=0)
  }
  let mut acc = 0UL
  let max_prefix = 0x0fffffffffffffffUL
  for i in 0..<input.length() {
    let code = input[i].to_int()
    let digit = if code >= 0 && code < 128 { lookup[code] } else { -1 }
    if digit < 0 || acc > max_prefix {
      raise @moonbase.Bad(at=i, char=code.unsafe_to_char())
    }
    acc = (acc << 4) | digit.to_uint64()
  }
  acc
}

///|
fn digits(kind : Kind) -> Array[Char] {
  match kind {
    Lower => lower
    Upper => upper
  }
}

///|
fn byte_digits(kind : Kind) -> Array[Byte] {
  match kind {
    Lower => lower_bytes
    Upper => upper_bytes
  }
}

///|
let lower : Array[Char] = "0123456789abcdef".to_array()

///|
let upper : Array[Char] = "0123456789ABCDEF".to_array()

///|
let lower_bytes : Array[Byte] = b"0123456789abcdef".to_array()

///|
let upper_bytes : Array[Byte] = b"0123456789ABCDEF".to_array()

///|
let lookup : Array[Int32] = @internal.lookup_of_both(
  "0123456789abcdef", "0123456789ABCDEF",
)
