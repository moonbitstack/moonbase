// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// The constant a string of this kind has to leave in the checksum register.
fn constant_of(kind : Kind) -> Int32 {
  match kind {
    Bech32 => 1
    Bech32m => 0x2bc830a3
  }
}

///|
/// The six checksum characters for `hrp` followed by `data`.
fn create_checksum(
  hrp : StringView,
  data : BytesView,
  kind : Kind,
) -> Array[Byte] {
  let values : Array[Int32] = []
  expand_hrp(hrp, values)
  for i in 0..<data.length() {
    values.push(data[i].to_int())
  }
  for _ in 0..<6 {
    values.push(0)
  }
  let residue = polymod(values) ^ constant_of(kind)
  let out : Array[Byte] = []
  for i in 0..<6 {
    out.push(((residue >> (5 * (5 - i))) & 31).to_byte())
  }
  out
}

///|
/// The prefix, split into its high bits, a zero, and its low bits — BIP 173 §
/// "checksum", which spreads the prefix so a change in either half is a change in
/// at least two positions.
fn expand_hrp(hrp : StringView, out : Array[Int32]) -> Unit {
  for i in 0..<hrp.length() {
    out.push(hrp[i].to_int() >> 5)
  }
  out.push(0)
  for i in 0..<hrp.length() {
    out.push(hrp[i].to_int() & 31)
  }
}

///|
/// The BCH code over GF(32): one step of the shift register per value.
fn polymod(values : Array[Int32]) -> Int32 {
  let mut chk = 1
  for value in values {
    let top = chk >> 25
    chk = ((chk & 0x1ffffff) << 5) ^ value
    for i in 0..<5 {
      if ((top >> i) & 1) == 1 {
        chk = chk ^ generator[i]
      }
    }
  }
  chk
}

///|
/// Check a prefix and return it lower case.
///
/// The character range is BIP 173's: printable US-ASCII, one to eighty-three
/// characters. Below 33 the string could not be written on a line; at 127 it is
/// the character that deletes the one before it.
fn check_hrp(hrp : StringView) -> String raise @moonbase.Refused {
  if hrp.length() == 0 {
    raise Truncated(at=0)
  }
  if hrp.length() > 83 {
    raise Bad(at=83, char=hrp[83].unsafe_to_char())
  }
  let out = StringBuilder()
  for i in 0..<hrp.length() {
    let code = hrp[i].to_int()
    if code < 33 || code > 126 {
      raise Bad(at=i, char=hrp[i].unsafe_to_char())
    }
    out.write_char(
      if code >= 65 && code <= 90 {
        (code + 32).unsafe_to_char()
      } else {
        hrp[i].unsafe_to_char()
      },
    )
  }
  out.to_string()
}

///|
/// The character for a five-bit value.
fn digit(value : Int32) -> Char {
  charset[value]
}

///|
/// BIP 173's `CHARSET`: the characters chosen so that a misread digit is visible
/// rather than plausible — no `1`, `b`, `i` or `o`.
let charset_text : String = "qpzry9x8gf2tvdw0s3jn54khce6mua7l"

///|
let charset : Array[Char] = charset_text.to_array()

///|
let table : Array[Int32] = @internal.lookup_of(charset_text)

///|
/// The generator polynomial, as BIP 173 lists it.
let generator : Array[Int32] = [
  0x3b6a57b2, 0x26508e6d, 0x1ea119fa, 0x3d4233dd, 0x2a1462b3,
]
