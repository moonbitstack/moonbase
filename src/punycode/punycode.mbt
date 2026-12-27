// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
const BASE : Int32 = 36

///|
const TMIN : Int32 = 1

///|
const TMAX : Int32 = 26

///|
const SKEW : Int32 = 38

///|
const DAMP : Int32 = 700

///|
const INITIAL_BIAS : Int32 = 72

///|
const INITIAL_N : Int32 = 128

///|
const MAX_INT : Int32 = 0x7fff_ffff

///|
/// RFC 3492 §6.1 bias adaptation function.
fn adapt(delta_in : Int32, num_points : Int32, first_time : Bool) -> Int32 {
  let mut delta = if first_time { delta_in / DAMP } else { delta_in / 2 }
  delta = delta + delta / num_points
  let mut k = 0
  let threshold = (BASE - TMIN) * TMAX / 2
  while delta > threshold {
    delta = delta / (BASE - TMIN)
    k = k + BASE
  }
  k + (BASE - TMIN + 1) * delta / (delta + SKEW)
}

///|
/// RFC 3492 digit encoding: `0..25` -> `'a'..'z'`, `26..35` -> `'0'..'9'`.
fn encode_digit(d : Int32) -> Char {
  if d < 26 {
    (d + 97).unsafe_to_char()
  } else {
    (d - 26 + 48).unsafe_to_char()
  }
}

///|
/// RFC 3492 digit decoding (case-insensitive). Returns `-1` if invalid.
fn decode_digit(code : Int32) -> Int32 {
  if code >= 97 && code <= 122 {
    code - 97
  } else if code >= 65 && code <= 90 {
    code - 65
  } else if code >= 48 && code <= 57 {
    code - 48 + 26
  } else {
    -1
  }
}

///|
/// Encode a Unicode string using RFC 3492 Punycode (Bootstring) without the
/// `xn--` ACE prefix.
pub fn encode(input : StringView) -> String raise @moonbase.Refused {
  let cps : Array[Int32] = []
  for ch in input {
    cps.push(ch.to_int())
  }
  let out = StringBuilder()
  let mut basic = 0
  for cp in cps {
    if cp < INITIAL_N {
      out.write_char(cp.unsafe_to_char())
      basic = basic + 1
    }
  }
  let mut handled = basic
  if basic > 0 {
    out.write_char('-')
  }
  let mut n = INITIAL_N
  let mut delta : Int64 = 0L
  let mut bias = INITIAL_BIAS
  let total = cps.length()
  while handled < total {
    let mut m = MAX_INT
    for cp in cps {
      if cp >= n && cp < m {
        m = cp
      }
    }
    let step = (m - n).to_int64() * (handled + 1).to_int64()
    if step > MAX_INT.to_int64() - delta {
      raise @moonbase.Bad(at=handled, char=m.unsafe_to_char())
    }
    delta = delta + step
    n = m
    for cp in cps {
      if cp < n {
        delta = delta + 1L
        if delta > MAX_INT.to_int64() {
          raise @moonbase.Bad(at=handled, char=cp.unsafe_to_char())
        }
      } else if cp == n {
        let mut q = delta.to_int()
        let mut k = BASE
        while true {
          let t = if k <= bias {
            TMIN
          } else if k >= bias + TMAX {
            TMAX
          } else {
            k - bias
          }
          if q < t {
            break
          }
          let diff = q - t
          let span = BASE - t
          out.write_char(encode_digit(t + diff % span))
          q = diff / span
          k = k + BASE
        }
        out.write_char(encode_digit(q))
        bias = adapt(delta.to_int(), handled + 1, handled == basic)
        delta = 0L
        handled = handled + 1
      }
    }
    delta = delta + 1L
    n = n + 1
  }
  out.to_string()
}

///|
/// Decode an RFC 3492 Punycode (Bootstring) string (without the `xn--` prefix).
pub fn decode(input : StringView) -> String raise @moonbase.Refused {
  let len = input.length()
  let mut delim = -1
  for i in 0..<len {
    let code = input[i].to_int()
    if code >= 128 {
      raise @moonbase.Bad(at=i, char=code.unsafe_to_char())
    }
    if code == 45 {
      delim = i
    }
  }
  let out : Array[Int32] = []
  let mut idx_start = 0
  if delim >= 0 {
    for i in 0..<delim {
      out.push(input[i].to_int())
    }
    idx_start = delim + 1
  }
  let mut n = INITIAL_N
  let mut i : Int64 = 0L
  let mut bias = INITIAL_BIAS
  let mut pos = idx_start
  while pos < len {
    let old_i = i
    let mut w : Int64 = 1L
    let mut k = BASE
    while true {
      if pos >= len {
        raise @moonbase.Truncated(at=len)
      }
      let code = input[pos].to_int()
      let digit = decode_digit(code)
      if digit < 0 {
        raise @moonbase.Bad(at=pos, char=code.unsafe_to_char())
      }
      pos = pos + 1
      let add = digit.to_int64() * w
      if add > MAX_INT.to_int64() - i {
        raise @moonbase.Bad(at=pos - 1, char=code.unsafe_to_char())
      }
      i = i + add
      let t = if k <= bias {
        TMIN
      } else if k >= bias + TMAX {
        TMAX
      } else {
        k - bias
      }
      if digit < t {
        break
      }
      let mult = (BASE - t).to_int64()
      if w > MAX_INT.to_int64() / mult {
        raise @moonbase.Bad(at=pos - 1, char=code.unsafe_to_char())
      }
      w = w * mult
      k = k + BASE
    }
    let out_len = (out.length() + 1).to_int64()
    bias = adapt((i - old_i).to_int(), out_len.to_int(), old_i == 0L)
    let n_inc = i / out_len
    if n_inc > MAX_INT.to_int64() - n.to_int64() {
      raise @moonbase.Bad(
        at=pos - 1,
        char=input[pos - 1].to_int().unsafe_to_char(),
      )
    }
    n = n + n_inc.to_int()
    if n > 0x10ffff || (n >= 0xd800 && n <= 0xdfff) {
      raise @moonbase.Bad(
        at=pos - 1,
        char=input[pos - 1].to_int().unsafe_to_char(),
      )
    }
    let insert_at = (i % out_len).to_int()
    out.insert(insert_at, n)
    i = (insert_at + 1).to_int64()
  }
  let res = StringBuilder(capacity=out.length())
  for cp in out {
    res.write_char(cp.unsafe_to_char())
  }
  res.to_string()
}

///|
/// Check if a label begins with ASCII `xn--` (case-insensitive).
fn has_ace_prefix(input : StringView) -> Bool {
  if input.length() < 4 {
    return false
  }
  let c0 = input[0].to_int()
  let c1 = input[1].to_int()
  let c2 = input[2].to_int()
  let c3 = input[3].to_int()
  (c0 == 120 || c0 == 88) && (c1 == 110 || c1 == 78) && c2 == 45 && c3 == 45
}

///|
/// Encode a single IDNA domain label: leaves pure ASCII unchanged, otherwise
/// prefixes the Punycode encoding with `xn--`.
pub fn encode_label(input : StringView) -> String raise @moonbase.Refused {
  let mut ascii_only = true
  for ch in input {
    if ch.to_int() >= 128 {
      ascii_only = false
      break
    }
  }
  if ascii_only {
    return input.to_owned()
  }
  "xn--" + encode(input)
}

///|
/// Decode a single IDNA domain label: strips `xn--` (case-insensitive) and
/// decodes Punycode; otherwise returns the label unchanged.
pub fn decode_label(input : StringView) -> String raise @moonbase.Refused {
  if has_ace_prefix(input) {
    decode(input[4:])
  } else {
    input.to_owned()
  }
}
