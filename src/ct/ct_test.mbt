// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "ct hex matches RFC 4648 and handles all 256 byte values" {
  let all = Array::makei(256, fn(i) { i.to_byte() })
  let bytes = Bytes::from_array(all)
  let lo = @ct.hex_encode(bytes[:])
  let up = @ct.hex_encode(bytes[:], upper=true)
  assert_eq(lo.length(), 512)
  assert_eq(up.length(), 512)
  assert_eq(@ct.hex_decode(lo), bytes)
  assert_eq(@ct.hex_decode(up), bytes)
  assert_eq(@ct.hex_encode(b"foobar"[:]), "666f6f626172")
  assert_eq(@ct.hex_encode(b"foobar"[:], upper=true), "666F6F626172")
  assert_eq(@ct.hex_decode("666f6f626172"), b"foobar")
  assert_eq(@ct.hex_decode("666F6F626172"), b"foobar")
}

///|
test "ct hex rejects invalid characters and odd length" {
  let err1 = try {
    ignore(@ct.hex_decode("0g"))
    ""
  } catch {
    @moonbase.Bad(at~, char~) => "bad:\{at}:\{char}"
    _ => "other"
  }
  assert_eq(err1, "bad:1:g")
  let err2 = try {
    ignore(@ct.hex_decode("abc"))
    ""
  } catch {
    @moonbase.Truncated(at~) => "trunc:\{at}"
    _ => "other"
  }
  assert_eq(err2, "trunc:3")
}

///|
test "ct base64 matches RFC 4648 std and url vectors" {
  let vectors : Array[(Bytes, String, String)] = [
    (b"", "", ""),
    (b"f", "Zg==", "Zg"),
    (b"fo", "Zm8=", "Zm8"),
    (b"foo", "Zm9v", "Zm9v"),
    (b"foob", "Zm9vYg==", "Zm9vYg"),
    (b"fooba", "Zm9vYmE=", "Zm9vYmE"),
    (b"foobar", "Zm9vYmFy", "Zm9vYmFy"),
    (b"\xfb\xff\xfe", "+//+", "-__-"),
  ]
  for v in vectors {
    let (raw, std, url) = v
    assert_eq(@ct.base64_encode(raw[:]), std)
    assert_eq(@ct.base64_decode(std), raw)
    assert_eq(@ct.base64_encode(raw[:], url=true, padding=false), url)
    assert_eq(@ct.base64_decode(url, url=true), raw)
  }
  // Full 256-byte round-trip
  let all = Bytes::from_array(Array::makei(256, fn(i) { i.to_byte() }))
  assert_eq(@ct.base64_decode(@ct.base64_encode(all[:])), all)
  assert_eq(
    @ct.base64_decode(@ct.base64_encode(all[:], url=true), url=true),
    all,
  )
}

///|
test "ct base64 strict rejects non-zero trailing bits" {
  let rejected = try {
    ignore(@ct.base64_decode("AB==", strict=true))
    false
  } catch {
    @moonbase.Padding(_) => true
    _ => false
  }
  assert_true(rejected)
  assert_eq(@ct.base64_decode("AA==", strict=true), b"\x00")
}

///|
test "ct base32 matches RFC 4648 std and hex vectors" {
  let vectors : Array[(Bytes, String, String)] = [
    (b"", "", ""),
    (b"f", "MY======", "CO======"),
    (b"fo", "MZXQ====", "CPNG===="),
    (b"foo", "MZXW6===", "CPNMU==="),
    (b"foob", "MZXW6YQ=", "CPNMUOG="),
    (b"fooba", "MZXW6YTB", "CPNMUOJ1"),
    (b"foobar", "MZXW6YTBOI======", "CPNMUOJ1E8======"),
  ]
  for v in vectors {
    let (raw, std, hex) = v
    assert_eq(@ct.base32_encode(raw[:]), std)
    assert_eq(@ct.base32_decode(std), raw)
    assert_eq(@ct.base32_encode(raw[:], hex=true), hex)
    assert_eq(@ct.base32_decode(hex, hex=true), raw)
  }
  // Full 256-byte round-trip
  let all = Bytes::from_array(Array::makei(256, fn(i) { i.to_byte() }))
  assert_eq(@ct.base32_decode(@ct.base32_encode(all[:])), all)
  assert_eq(
    @ct.base32_decode(@ct.base32_encode(all[:], hex=true), hex=true),
    all,
  )
}
