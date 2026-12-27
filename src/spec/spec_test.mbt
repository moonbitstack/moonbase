// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "spec presets match RFC 4648 vectors" {
  let b64 = @spec.base64()
  assert_eq(b64.bits(), 6)
  assert_eq(b64.encode(b"f"[:]), "Zg==")
  assert_eq(b64.encode(b"fo"[:]), "Zm8=")
  assert_eq(b64.encode(b"foo"[:]), "Zm9v")
  assert_eq(b64.encode(b"foobar"[:]), "Zm9vYmFy")
  assert_eq(b64.decode("Zm9vYmFy"), b"foobar")
  let b64u = @spec.base64url_nopad()
  assert_eq(b64u.encode(b"\xfb\xff\xfe"[:]), "-__-")
  assert_eq(b64u.decode("-__-"), b"\xfb\xff\xfe")
  let b32 = @spec.base32()
  assert_eq(b32.bits(), 5)
  assert_eq(b32.encode(b"foobar"[:]), "MZXW6YTBOI======")
  assert_eq(b32.decode("MZXW6YTBOI======"), b"foobar")
  let hx = @spec.hexlower()
  assert_eq(hx.bits(), 4)
  assert_eq(hx.encode(b"foobar"[:]), "666f6f626172")
  assert_eq(hx.decode("666F6F626172"), b"foobar")
}

///|
test "spec crockford aliases and ignore characters" {
  let cf = @spec.crockford()
  let encoded = cf.encode(b"Hello"[:])
  assert_eq(cf.decode(encoded), b"Hello")
  assert_eq(cf.decode("91jprv3f"), b"Hello")
  assert_eq(cf.decode("91JP-RV3F"), b"Hello")
  assert_eq(cf.decode("oOiIlL00"), cf.decode("00111100"))
}

///|
test "spec options merge follows Preset < Options < Flat" {
  let opts = @spec.Options::default()
  let merged = opts.merge({
    padding: Some('='),
    ignore: " \r\n",
    translate: ("", ""),
    wrap_width: Some(4),
    wrap_sep: "\n",
    check_trailing_bits: true,
  })
  let enc = @spec.Spec::new(
      "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/",
    )
    .with_options(merged)
    .encoding()
  assert_eq(enc.encode(b"foobar"[:]), "Zm9v\nYmFy")
  assert_eq(enc.decode("Zm9v\r\nYmFy"), b"foobar")
}

///|
test "spec rejects invalid alphabet sizes, duplicates, and trailing bits" {
  let bad_len = try {
    ignore(@spec.Spec::new("012").encoding())
    false
  } catch {
    @moonbase.TooFew(count=3) => true
    _ => false
  }
  assert_true(bad_len)
  let dup = try {
    ignore(@spec.Spec::new("00").encoding())
    false
  } catch {
    @moonbase.Repeated(at=1, ..) => true
    _ => false
  }
  assert_true(dup)
  let b64 = @spec.base64()
  let bad_tail = try {
    ignore(b64.decode("AB=="))
    false
  } catch {
    @moonbase.Padding(_) => true
    _ => false
  }
  assert_true(bad_tail)
}
