///|
test "moonbase formal laws" {
  assert_eq(@laws.hex_encoded_len(0), 0)
  assert_eq(@laws.hex_encoded_len(16), 32)
  assert_eq(@laws.base64_block_len(3), 12)
  assert_eq(@laws.base32_block_len(2), 16)
}
