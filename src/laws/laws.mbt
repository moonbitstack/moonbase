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
