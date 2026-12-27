// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Writes one ASCII character as a little-endian UTF-16 code unit.
#cfg(target="wasm")
#inline
fn write_code_unit(out : FixedArray[Byte], offset : Int32, code : Byte) -> Unit {
  out[offset] = code
  out[offset + 1] = 0
}

///|
/// Four masked fields, or-ed into one lane.
#cfg(target="wasm")
#inline
#warnings("-14")
fn join(a : V128, b : V128, c : V128, d : V128) -> V128 {
  @simd.v128_or_(@simd.v128_or_(a, b), @simd.v128_or_(c, d))
}

///|
/// The two masks the half-byte correction of an odd width needs: the low byte
/// pair of each 32-bit lane, and the high pair.
#cfg(target="wasm")
#warnings("-14")
fn masks() -> (V128, V128) {
  (
    vector(
      [0xFF, 0xFF, 0xFF, 0xFF, 0, 0, 0, 0, 0xFF, 0xFF, 0xFF, 0xFF, 0, 0, 0, 0].map(fn(
          value,
        ) {
          value.to_byte()
        },
      ),
    ),
    vector(
      [0, 0, 0, 0, 0xFF, 0xFF, 0xFF, 0xFF, 0, 0, 0, 0, 0xFF, 0xFF, 0xFF, 0xFF].map(fn(
          value,
        ) {
          value.to_byte()
        },
      ),
    ),
  )
}

///|
/// One bit a character.
#cfg(target="wasm")
#inline
#warnings("-14")
fn block1(lanes : V128) -> V128 {
  join(
    @simd.v128_and_(@simd.i32x4_shr_u(lanes, 31), @simd.i32x4_splat(0x00000001)),
    @simd.v128_and_(@simd.i32x4_shr_u(lanes, 22), @simd.i32x4_splat(0x00000100)),
    @simd.v128_and_(@simd.i32x4_shr_u(lanes, 13), @simd.i32x4_splat(0x00010000)),
    @simd.v128_and_(@simd.i32x4_shr_u(lanes, 4), @simd.i32x4_splat(0x01000000)),
  )
}

///|
/// Two bits a character.
#cfg(target="wasm")
#inline
#warnings("-14")
fn block2(lanes : V128) -> V128 {
  join(
    @simd.v128_and_(@simd.i32x4_shr_u(lanes, 30), @simd.i32x4_splat(0x00000003)),
    @simd.v128_and_(@simd.i32x4_shr_u(lanes, 20), @simd.i32x4_splat(0x00000300)),
    @simd.v128_and_(@simd.i32x4_shr_u(lanes, 10), @simd.i32x4_splat(0x00030000)),
    @simd.v128_and_(lanes, @simd.i32x4_splat(0x03000000)),
  )
}

///|
/// Three bits a character.
#cfg(target="wasm")
#inline
#warnings("-14")
fn block3(lanes : V128) -> V128 {
  join(
    @simd.v128_and_(@simd.i32x4_shr_u(lanes, 29), @simd.i32x4_splat(0x00000007)),
    @simd.v128_and_(@simd.i32x4_shr_u(lanes, 18), @simd.i32x4_splat(0x00000700)),
    @simd.v128_and_(@simd.i32x4_shr_u(lanes, 7), @simd.i32x4_splat(0x00070000)),
    @simd.v128_and_(@simd.i32x4_shl(lanes, 4), @simd.i32x4_splat(0x07000000)),
  )
}

///|
/// Five bits a character.
#cfg(target="wasm")
#inline
#warnings("-14")
fn block5(lanes : V128) -> V128 {
  join(
    @simd.v128_and_(@simd.i32x4_shr_u(lanes, 27), @simd.i32x4_splat(0x0000001F)),
    @simd.v128_and_(@simd.i32x4_shr_u(lanes, 14), @simd.i32x4_splat(0x00001F00)),
    @simd.v128_and_(@simd.i32x4_shr_u(lanes, 1), @simd.i32x4_splat(0x001F0000)),
    @simd.v128_and_(@simd.i32x4_shl(lanes, 12), @simd.i32x4_splat(0x1F000000)),
  )
}

///|
/// Six bits a character.
#cfg(target="wasm")
#inline
#warnings("-14")
fn block6(lanes : V128) -> V128 {
  join(
    @simd.v128_and_(@simd.i32x4_shr_u(lanes, 26), @simd.i32x4_splat(0x0000003F)),
    @simd.v128_and_(@simd.i32x4_shr_u(lanes, 12), @simd.i32x4_splat(0x00003F00)),
    @simd.v128_and_(@simd.i32x4_shl(lanes, 2), @simd.i32x4_splat(0x003F0000)),
    @simd.v128_and_(@simd.i32x4_shl(lanes, 16), @simd.i32x4_splat(0x3F000000)),
  )
}

///|
/// How many characters a whole input of `length` bytes becomes, padding counted.
#cfg(target="wasm")
fn char_count(length : Int32, bits : Int32, pad : Bool) -> Int32 {
  let mut chars = (length * 8 + bits - 1) / bits
  if pad {
    let group = group_of(bits)
    chars = (chars + group - 1) / group * group
  }
  chars
}

///|
/// Copy a `BytesView` into a contiguous `FixedArray[Byte]` for public
/// `@simd.v128_load` without relying on unexported core intrinsics.
#cfg(target="wasm")
fn copy_bytes(input : BytesView) -> FixedArray[Byte] {
  let length = input.length()
  let buf = FixedArray::make(length, b'\x00')
  for i in 0..<length {
    buf[i] = input[i]
  }
  buf
}

///|
/// The characters the windows did not cover, and the padding, one at a time.
#cfg(target="wasm")
fn write_tail(
  out : FixedArray[Byte],
  rest : BytesView,
  bits : Int32,
  digits : Array[Char],
  at_start : Int32,
  chars : Int32,
) -> Unit {
  let mask = (1 << bits) - 1
  let mut at = at_start
  let mut buffer = 0
  let mut held = 0
  for i in 0..<rest.length() {
    buffer = (buffer << 8) | rest[i].to_int()
    held = held + 8
    while held >= bits {
      held = held - bits
      write_code_unit(
        out,
        at * 2,
        digits[(buffer >> held) & mask].to_int().to_byte(),
      )
      at = at + 1
    }
    buffer = buffer & ((1 << held) - 1)
  }
  if held > 0 {
    write_code_unit(
      out,
      at * 2,
      digits[(buffer << (bits - held)) & mask].to_int().to_byte(),
    )
    at = at + 1
  }
  while at < chars {
    write_code_unit(out, at * 2, b'=')
    at = at + 1
  }
}
