// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn ascii(s : String) -> Bytes {
  @internal.ascii(s)
}

///|
fn bytes(values : Array[Int32]) -> Bytes {
  let out : Array[Byte] = []
  for v in values {
    out.push(v.to_byte())
  }
  Bytes::from_array(out)
}

///|
/// The RFC 4648 §10 vectors, in the upper case the RFC writes them in.
test "base16 RFC 4648 vectors round-trip" {
  let cases = [
    ("", ""),
    ("f", "66"),
    ("fo", "666F"),
    ("foo", "666F6F"),
    ("foob", "666F6F62"),
    ("fooba", "666F6F6261"),
    ("foobar", "666F6F626172"),
  ]
  for case in cases {
    let (text, encoded) = case
    let raw = ascii(text)
    assert_eq(@base16.encode(raw[:], kind=Upper), encoded)
    assert_eq(@base16.decode(encoded), raw)
  }
}

///|
test "hexadecimal is byte-aligned, so leading zeros survive" {
  let z = bytes([0x00, 0x0f, 0xff])
  assert_eq(@base16.encode(z[:]), "000fff")
  assert_eq(@base16.decode("000fff"), z)
}

///|
test "either case decodes, and both spell the same bytes" {
  assert_eq(@base16.encode(ascii("foobar")[:]), "666f6f626172")
  assert_eq(@base16.decode("666f6f626172"), ascii("foobar"))
  assert_eq(@base16.decode("666F6F626172"), ascii("foobar"))
  assert_eq(@base16.decode("666f6F626172"), ascii("foobar"))
}

///|
test "a fingerprint is written with colons and read back through them" {
  let raw = bytes([0xab, 0xcd, 0xef])
  assert_eq(@base16.encode_colons(raw[:]), "ab:cd:ef")
  assert_eq(@base16.encode_colons(raw[:], kind=Upper), "AB:CD:EF")
  assert_eq(@base16.decode_lossy("AB:CD:EF"), raw)
  assert_eq(@base16.decode_lossy("ab cd ef"), raw)
}

///|
test "an odd number of digits is truncated input" {
  try @base16.decode("abc") catch {
    failure => assert_eq(failure, Truncated(at=3))
  } noraise {
    _ => fail("expected three digits to be rejected")
  }
}

///|
test "a character that is not a digit says which one and where" {
  try @base16.decode("ab:cd") catch {
    failure => assert_eq(failure, Bad(at=2, char=':'))
  } noraise {
    _ => fail("expected the colon to be rejected")
  }
}

///|
test "the bytes faces agree with the string faces" {
  let raw = ascii("foobar")
  assert_eq(@base16.encode_bytes(raw[:]), ascii("666f6f626172"))
  assert_eq(@base16.decode_bytes(ascii("666f6f626172")[:]), raw)
}

///|
test "every byte value survives the round trip" {
  let all : Array[Byte] = []
  for i in 0..<256 {
    all.push(i.to_byte())
  }
  let raw = Bytes::from_array(all)
  assert_eq(@base16.decode(@base16.encode(raw[:])), raw)
  assert_eq(@base16.decode(@base16.encode(raw[:], kind=Upper)), raw)
}

///|
/// One byte is two characters, so no chunk ever waits for the next one — but the
/// decoder's nibble does, which is what makes a split at an odd offset the case
/// worth testing.
test "the streaming faces agree with the one-shot ones at any split" {
  let all : Array[Byte] = []
  for i in 0..<256 {
    all.push(i.to_byte())
  }
  let raw = Bytes::from_array(all)
  let want = @base16.encode(raw[:])
  for cut in [0, 1, 2, 3, 5, 127, 255, 256] {
    let sink = @base16.sink()
    sink.write(raw[:cut])
    sink.write(raw[cut:])
    assert_eq(sink.finish(), want)
    let source = @base16.source()
    try source.write(want[:cut]) catch {
      _ => fail("a split inside valid hex should never fail")
    } noraise {
      _ => ()
    }
    let tail = try {
      source.write(want[cut:])
      source.finish()
    } catch {
      _ => fail("a split inside valid hex should never fail")
    } noraise {
      bytes => bytes
    }
    assert_eq(tail, raw)
  }
}

///|
test "a streaming failure names the index in the whole input" {
  let source = @base16.source()
  try source.write("abcdef") catch {
    _ => fail("the first chunk is valid")
  } noraise {
    _ => ()
  }
  try source.write("0123456789abcdeZ") catch {
    failure => assert_eq(failure, Bad(at=21, char='Z'))
  } noraise {
    _ => fail("expected the Z to be named at its own index")
  }
  // A source that skips what it cannot read is the lossy face.
  let lossy = @base16.source(lossy=true)
  lossy.write("ab:cd ef")
  assert_eq(lossy.finish(), b"\xab\xcd\xef")
}

///|
test "whitespace folds a dump and still refuses the rest" {
  assert_eq(
    @base16.decode("6d 6f 6f\n6e 62 61 73 65", whitespace=true),
    b"moonbase",
  )
  assert_eq(
    @base16.decode_bytes(b"6D6F\n6F6E62617365", whitespace=true),
    b"moonbase",
  )
  let refused = try
    @base16.decode("6d6f 6f6e 62 61 73 6g", whitespace=true)
  catch {
    @moonbase.Bad(at~, char~) => at == 20 && char == 'g'
    _ => false
  } noraise {
    _ => false
  }
  assert_true(refused)
}

///|
/// A long input of every byte value and then some.
fn long_body(n : Int32) -> Bytes {
  let out = Array::make(n, b'\x00')
  let mut state = 987654321U
  for i in 0..<n {
    state = state * 1103515245U + 12345U
    out[i] = (i % 251).to_byte() ^ (state >> 16).reinterpret_as_int().to_byte()
  }
  Bytes::from_array(out)
}

///|
/// A byte is two characters on its own, so an encoding read sixteen bytes at a
/// time has to give the same text as the same bytes encoded one at a time and
/// joined — at any length, and around every multiple of a window.
test "a long input encodes as the same characters as its bytes" {
  for kind in [@base16.Lower, @base16.Upper] {
    for n in [1, 15, 16, 17, 31, 32, 33, 4096, 65537] {
      let input = long_body(n)
      let whole = @base16.encode(input[:], kind~)
      let parts = StringBuilder()
      for i in 0..<input.length() {
        parts.write_string(
          @base16.encode(input.unsafe_view(start=i, end=i + 1), kind~),
        )
      }
      assert_eq(whole, parts.to_string())
      assert_eq(@base16.decode(whole[:]), input)
    }
  }
}

///|
/// The colon form is the same digits with a separator, so it has to agree with
/// the plain one on a long input too.
test "a long fingerprint is the plain encoding with colons" {
  let input = long_body(4096)
  for kind in [@base16.Lower, @base16.Upper] {
    let plain = @base16.encode(input[:], kind~)
    let colons = @base16.encode_colons(input[:], kind~)
    let expected = StringBuilder()
    for i in 0..<input.length() {
      if i > 0 {
        expected.write_char(':')
      }
      expected.write_char(plain[i * 2].unsafe_to_char())
      expected.write_char(plain[i * 2 + 1].unsafe_to_char())
    }
    assert_eq(colons, expected.to_string())
    assert_eq(@base16.decode_lossy(colons[:]), input)
  }
}

///|
test "base16 integer codecs round-trip and reject invalid or overflowing text" {
  assert_eq(@base16.encode_int(0UL), "0")
  assert_eq(@base16.decode_int("0"), 0UL)
  assert_eq(@base16.decode_int("0000"), 0UL)
  for v in [0UL, 1UL, 15UL, 16UL, 0xdeadbeefUL, 0xffffffffffffffffUL] {
    let lo = @base16.encode_int(v)
    let up = @base16.encode_int(v, kind=Upper)
    assert_eq(@base16.decode_int(lo), v)
    assert_eq(@base16.decode_int(up), v)
  }
  assert_eq(@base16.encode_int(0xdeadbeefUL, kind=Upper), "DEADBEEF")
  let over = try {
    ignore(@base16.decode_int("10000000000000000"))
    false
  } catch {
    @moonbase.Bad(at=16, ..) => true
    _ => false
  }
  assert_true(over)
}
