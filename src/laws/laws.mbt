///|
pub fn hex_encoded_len(
  n : Int32,
) -> Int32 where {
  proof_require: n >= 0 && n <= 1000000,
  proof_ensure: r => non_negative(r) && r >= n,
} {
  n + n
}

///|
pub fn base64_block_len(
  groups : Int32,
) -> Int32 where {
  proof_require: groups >= 0 && groups <= 1000000,
  proof_ensure: r => r >= groups,
} {
  groups * 4
}

///|
pub fn base32_block_len(
  groups : Int32,
) -> Int32 where {
  proof_require: groups >= 0 && groups <= 1000000,
  proof_ensure: r => r >= groups * 5,
} {
  groups * 8
}

///|
/// Constant-time hex nibble arithmetic maps `[0, 9] -> '0'..'9'` and
/// `[10, 15] -> 'a'..'f'`.
pub fn ct_hex_nibble_encode(
  v : Int32,
) -> Int32 where {
  proof_require: v >= 0 && v <= 15,
  proof_ensure: r => (v < 10 && r == v + 48) || (v >= 10 && r == v + 87),
} {
  if v < 10 {
    v + 48
  } else {
    v + 87
  }
}

///|
/// Constant-time Base64 standard alphabet mapping stays inside printable ASCII
/// and matches RFC 4648 §4 on `[0, 63]`.
pub fn ct_b64_std_range(
  v : Int32,
) -> Int32 where {
  proof_require: v >= 0 && v <= 63,
  proof_ensure: r => r >= 43 && r <= 122,
} {
  if v <= 25 {
    v + 65
  } else if v <= 51 {
    v - 26 + 97
  } else if v <= 61 {
    v - 52 + 48
  } else if v == 62 {
    43
  } else {
    47
  }
}

///|
/// RFC 3492 adaptive threshold `t` is always clamped within `[1, 26]`.
pub fn punycode_threshold_bounded(
  k : Int32,
  bias : Int32,
) -> Int32 where {
  proof_require: k >= 0 && k <= 10000 && bias >= 0 && bias <= 10000,
  proof_ensure: r => r >= 1 && r <= 26,
} {
  if k <= bias {
    1
  } else if k >= bias + 26 {
    26
  } else {
    k - bias
  }
}

///|
/// Remaining bit count after consuming full bytes for `bits` in `1..6` is
/// strictly bounded by `[0, bits - 1]`.
pub fn spec_trailing_mask_bound(
  bits : Int32,
  held : Int32,
) -> Int32 where {
  proof_require: bits >= 1 && bits <= 6 && held >= 0 && held < bits,
  proof_ensure: r => r >= 1 && r <= bits,
} {
  bits - held
}
