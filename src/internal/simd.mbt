// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Sixteen bytes a window to thirty-two characters for nibble (Base16) alphabets
/// using pure public `core/simd` `v128` shuffle and swizzle instructions.
#cfg(target="wasm")
#warnings("-14")
fn pack_nibbles(input : BytesView, digits : Array[Char], pad : Bool) -> String? {
  let chars = char_count(input.length(), 4, pad)
  let out = FixedArray::make(chars * 2, b'\x00')
  let table = table_of(digits, 16)
  let data = copy_bytes(input)
  let length = input.length()
  let mut at = 0
  let mut written = 0
  while at + 16 <= length {
    let window = @simd.v128_load(data, at)
    let high = @simd.i8x16_shr_u(window, 4)
    let low = @simd.v128_and_(window, @simd.i8x16_splat(0x0F))
    let first = @simd.i8x16_shuffle(
      high, low, 0, 16, 1, 17, 2, 18, 3, 19, 4, 20, 5, 21, 6, 22, 7, 23,
    )
    let second = @simd.i8x16_shuffle(
      high, low, 8, 24, 9, 25, 10, 26, 11, 27, 12, 28, 13, 29, 14, 30, 15, 31,
    )
    let left = @simd.i8x16_swizzle(table, first)
    let right = @simd.i8x16_swizzle(table, second)
    @simd.v128_store(out, written, @simd.i16x8_extend_low_i8x16_u(left))
    @simd.v128_store(out, written + 16, @simd.i16x8_extend_high_i8x16_u(left))
    @simd.v128_store(out, written + 32, @simd.i16x8_extend_low_i8x16_u(right))
    @simd.v128_store(out, written + 48, @simd.i16x8_extend_high_i8x16_u(right))
    at = at + 16
    written = written + 64
  }
  write_tail(out, input[at:], 4, digits, at * 2, chars)
  Some(out.unsafe_reinterpret_as_bytes().to_unchecked_string())
}

///|
/// Gather four bytes per lane and apply half-byte correction for odd bit widths.
#cfg(target="wasm")
#inline
#warnings("-14")
fn window_of(
  window : V128,
  gather : V128,
  odd : Bool,
  keep : V128,
  take : V128,
) -> V128 {
  let lanes = @simd.i8x16_swizzle(window, gather)
  if odd {
    let shifted = @simd.i32x4_shl(lanes, 4)
    @simd.v128_or_(@simd.v128_and_(lanes, keep), @simd.v128_and_(shifted, take))
  } else {
    lanes
  }
}

///|
/// Sixteen-wide loop for a bit width using Muła-Lemire swizzle naming.
#cfg(target="wasm")
#inline
#warnings("-14")
fn emit_block(
  out : FixedArray[Byte],
  written : Int32,
  fields : V128,
  names : Naming,
) -> Unit {
  let text = name_of(
    fields,
    names.shape,
    names.table,
    names.below,
    names.head,
    names.at,
    names.base,
    names.step,
    names.one,
    names.fifteen,
    names.tail_single,
  )
  @simd.v128_store(out, written, @simd.i16x8_extend_low_i8x16_u(text))
  @simd.v128_store(out, written + 16, @simd.i16x8_extend_high_i8x16_u(text))
}

///|
#cfg(target="wasm")
#warnings("-14")
fn fill(
  data : FixedArray[Byte],
  length : Int32,
  bits : Int32,
  gather : V128,
  keep : V128,
  take : V128,
  names : Naming,
  out : FixedArray[Byte],
) -> Int32 {
  let mut at = 0
  let mut written = 0
  match bits {
    1 =>
      while at + 16 <= length {
        let w = window_of(@simd.v128_load(data, at), gather, true, keep, take)
        emit_block(out, written, block1(w), names)
        at = at + 2
        written = written + 32
      }
    3 =>
      while at + 16 <= length {
        let w = window_of(@simd.v128_load(data, at), gather, true, keep, take)
        emit_block(out, written, block3(w), names)
        at = at + 6
        written = written + 32
      }
    5 =>
      while at + 16 <= length {
        let w = window_of(@simd.v128_load(data, at), gather, true, keep, take)
        emit_block(out, written, block5(w), names)
        at = at + 10
        written = written + 32
      }
    6 =>
      while at + 16 <= length {
        let w = window_of(@simd.v128_load(data, at), gather, false, keep, take)
        emit_block(out, written, block6(w), names)
        at = at + 12
        written = written + 32
      }
    _ =>
      while at + 16 <= length {
        let w = window_of(@simd.v128_load(data, at), gather, false, keep, take)
        emit_block(out, written, block2(w), names)
        at = at + 4
        written = written + 32
      }
  }
  at
}

///|
/// Muła-Lemire 16-wide bit packing for widths 1, 2, 3, 5, and 6 bits.
#cfg(target="wasm")
#warnings("-14")
fn pack_bits(
  input : BytesView,
  bits : Int32,
  digits : Array[Char],
  pad : Bool,
) -> String? {
  let base = 1 << bits
  let names = match naming_of(digits, base) {
    Some(names) => names
    None => return None
  }
  let chars = char_count(input.length(), bits, pad)
  let out = FixedArray::make(chars * 2, b'\x00')
  let data = copy_bytes(input)
  let gather_bytes : Array[Byte] = Array::make(16, b'\x00')
  for j in 0..<4 {
    let start = j * bits / 2
    gather_bytes[j * 4] = (start + 3).to_byte()
    gather_bytes[j * 4 + 1] = (start + 2).to_byte()
    gather_bytes[j * 4 + 2] = (start + 1).to_byte()
    gather_bytes[j * 4 + 3] = start.to_byte()
  }
  let gather = vector(gather_bytes)
  let (keep, take) = masks()
  let consumed = fill(
    data,
    input.length(),
    bits,
    gather,
    keep,
    take,
    names,
    out,
  )
  write_tail(out, input[consumed:], bits, digits, consumed * 8 / bits, chars)
  Some(out.unsafe_reinterpret_as_bytes().to_unchecked_string())
}

///|
/// Sixteen characters at a time on Wasm using pure public `core/simd` `v128`.
#cfg(target="wasm")
pub fn pack_ascii(
  input : BytesView,
  bits : Int32,
  digits : Array[Char],
  pad : Bool,
) -> String? {
  guard bits >= 1 && bits <= 6 && digits.length() >= 1 << bits else {
    return None
  }
  guard input.length() >= 16 else { return None }
  guard input.length() <= 0x0FFF_FFFF else { return None }
  if bits == 4 {
    pack_nibbles(input, digits, pad)
  } else {
    pack_bits(input, bits, digits, pad)
  }
}

///|
/// Scalar fallback on backends without native 128-bit Wasm SIMD lanes.
#cfg(not(target="wasm"))
pub fn pack_ascii(
  input : BytesView,
  bits : Int32,
  digits : Array[Char],
  pad : Bool,
) -> String? {
  let _ = (input, bits, digits, pad)
  None
}
