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
/// The RFC 4648 §10 vectors, which are the canonical padding cases.
test "base64 RFC 4648 vectors round-trip" {
  let cases = [
    ("", ""),
    ("f", "Zg=="),
    ("fo", "Zm8="),
    ("foo", "Zm9v"),
    ("foob", "Zm9vYg=="),
    ("fooba", "Zm9vYmE="),
    ("foobar", "Zm9vYmFy"),
  ]
  for case in cases {
    let (text, encoded) = case
    let raw = ascii(text)
    assert_eq(@base64.encode(raw[:]), encoded)
    assert_eq(@base64.decode(encoded), raw)
  }
}

///|
test "encoding without padding leaves the tail off" {
  assert_eq(@base64.encode(ascii("f")[:], padding=false), "Zg")
  assert_eq(@base64.encode(ascii("fo")[:], padding=false), "Zm8")
  assert_eq(@base64.encode(ascii("foo")[:], padding=false), "Zm9v")
}

///|
test "the two alphabets differ in exactly two characters" {
  let data = bytes([0xfb, 0xff, 0xbf])
  assert_eq(@base64.encode(data[:]), "+/+/")
  assert_eq(@base64.encode(data[:], kind=Url, padding=false), "-_-_")
  assert_eq(@base64.decode("+/+/"), data)
  assert_eq(@base64.decode("-_-_", kind=Url), data)
  assert_eq(@base64.encode(bytes([0xff])[:]), "/w==")
  assert_eq(@base64.encode(bytes([0xff])[:], kind=Url, padding=false), "_w")
}

///|
test "input whose spelling is unknown decodes either way" {
  let data = bytes([0xfb, 0xff, 0xbf])
  assert_eq(@base64.decode_any("+/+/"), data)
  assert_eq(@base64.decode_any("-_-_"), data)
}

///|
test "padding is optional on the way in" {
  assert_eq(@base64.decode("Zm9vYg=="), ascii("foob"))
  assert_eq(@base64.decode("Zm9vYg"), ascii("foob"))
  assert_eq(@base64.decode("Zm9vYmE"), ascii("fooba"))
  assert_eq(@base64.decode("Zg=="), ascii("f"))
}

///|
test "a character outside the alphabet says which one and where" {
  try @base64.decode("Zm*vYg==") catch {
    failure => assert_eq(failure, Bad(at=2, char='*'))
  } noraise {
    _ => fail("expected the star to be rejected")
  }
}

///|
test "a length that cannot be a whole number of bytes is truncated input" {
  try @base64.decode("Zm9vY") catch {
    failure => assert_eq(failure, Truncated(at=5))
  } noraise {
    _ => fail("expected five characters to be rejected")
  }
}

///|
test "characters after the padding are a lie about the length" {
  try @base64.decode("Zg==Zg==") catch {
    failure => assert_eq(failure, Padding(at=4))
  } noraise {
    _ => fail("expected the second group to be rejected")
  }
}

///|
test "the lossy face skips what the strict one refuses" {
  assert_eq(@base64.decode_lossy("Zm9v\nYmFy\n"), ascii("foobar"))
  assert_eq(@base64.decode_lossy("Zm9v YmFy"), ascii("foobar"))
  assert_eq(@base64.decode_lossy("****"), b"")
}

///|
test "the bytes faces agree with the string faces" {
  let raw = ascii("foobar")
  assert_eq(@base64.encode_bytes(raw[:]), ascii("Zm9vYmFy"))
  assert_eq(@base64.decode_bytes(ascii("Zm9vYmFy")[:]), raw)
}

///|
test "every byte value survives the round trip" {
  let all : Array[Byte] = []
  for i in 0..<256 {
    all.push(i.to_byte())
  }
  let raw = Bytes::from_array(all)
  assert_eq(@base64.decode(@base64.encode(raw[:])), raw)
  assert_eq(@base64.decode(@base64.encode(raw[:], padding=false)), raw)
}

///|
/// Three bytes are four characters, so up to two bytes wait for the next chunk.
/// Pairing the sink with the source at the same offsets is the property the
/// interface promises: the answer does not depend on where the chunk boundaries
/// fell.
test "the streaming faces agree with the one-shot ones at any split" {
  let all : Array[Byte] = []
  for i in 0..<256 {
    all.push(i.to_byte())
  }
  let raw = Bytes::from_array(all)
  let want = @base64.encode(raw[:])
  for cut in [0, 1, 2, 3, 4, 5, 129, 255, 256] {
    let sink = @base64.sink()
    sink.write(raw[:cut])
    sink.write(raw[cut:])
    assert_eq(sink.finish(), want)
    let source = @base64.source()
    try source.write(want[:cut]) catch {
      _ => fail("a split inside valid base64 should never fail")
    } noraise {
      _ => ()
    }
    let tail = try {
      source.write(want[cut:])
      source.finish()
    } catch {
      _ => fail("a split inside valid base64 should never fail")
    } noraise {
      bytes => bytes
    }
    assert_eq(tail, raw)
  }
  // The URL alphabet and the padding are properties of the sink too.
  let url = @base64.sink(kind=Url, padding=false)
  url.write(b"\xfb\xff"[:])
  assert_eq(url.finish(), "-_8")
}

///|
/// Go's `StdEncoding`, `RawStdEncoding` and their `Strict()` forms, input by
/// input: `padding` given matches Go's choice of encoding, `strict` its mode.
test "padding and strict agree with Go" {
  for row in strict_vectors {
    let (input, padding, strict, want) = row
    let got : Bytes? = try @base64.decode(input, padding~, strict~) catch {
      _ => None
    } noraise {
      bytes => Some(bytes)
    }
    if got != want {
      fail("\{input} padding=\{padding} strict=\{strict}")
    }
  }
}

///|
test "padding left out reads either spelling" {
  assert_eq(@base64.decode("Zg=="), b"f")
  assert_eq(@base64.decode("Zg"), b"f")
  assert_eq(@base64.decode("Zh"), b"f")
  assert_eq(@base64.decode("Zg=", strict=false), b"f")
}

///|
test "strict alone keeps padding optional but complete and bits zero" {
  assert_eq(@base64.decode("Zg==", strict=true), b"f")
  assert_eq(@base64.decode("Zg", strict=true), b"f")
  let errors = ["Zg=", "Zh", "Zh==", "Zm9="].map(fn(s) {
    try @base64.decode(s, strict=true) catch {
      @moonbase.Padding(at~) => at
      _ => -2
    } noraise {
      _ => -1
    }
  })
  assert_eq(errors, [2, 1, 1, 2])
}

///|
test "the bytes form takes the same two knobs" {
  assert_eq(@base64.decode_bytes(b"Zg==", padding=true, strict=true), b"f")
  let refused = try @base64.decode_bytes(b"Zg", padding=true) catch {
    @moonbase.Padding(at~) => at == 2
    _ => false
  } noraise {
    _ => false
  }
  assert_true(refused)
}

///|
test "whitespace folds a wrapped body and still refuses the rest" {
  assert_eq(@base64.decode("bW9v\nbmJh\r\nc2U=", whitespace=true), b"moonbase")
  assert_eq(@base64.decode(" bW9v\tbmJhc2U= ", whitespace=true), b"moonbase")
  assert_eq(
    @base64.decode_bytes(b"bW9vbm\nJhc2U=", whitespace=true),
    b"moonbase",
  )
  let refused = try @base64.decode("bW9v\nbmJh*c2U=", whitespace=true) catch {
    @moonbase.Bad(at~, char~) => at == 9 && char == '*'
    _ => false
  } noraise {
    _ => false
  }
  assert_true(refused)
}

///|
test "whitespace composes with padding and strict" {
  assert_eq(
    @base64.decode("Zg==\n", padding=true, strict=true, whitespace=true),
    b"f",
  )
  assert_eq(@base64.decode("Z g = = ", padding=true, whitespace=true), b"f")
  let refused = try
    @base64.decode("Zh==\n", strict=true, whitespace=true)
  catch {
    @moonbase.Padding(at~) => at == 1
    _ => false
  } noraise {
    _ => false
  }
  assert_true(refused)
}

///|
test "whitespace stays off unless it is asked for" {
  let refused = try @base64.decode("Zg ==\n") catch {
    @moonbase.Bad(at~, char~) => at == 2 && char == ' '
    _ => false
  } noraise {
    _ => false
  }
  assert_true(refused)
}

///|
test "whitespace skips only the four ASCII blanks" {
  for blank in ['\u{0b}', '\u{0c}'] {
    let refused = try
      @base64.decode("Zg" + blank.to_string() + "==", whitespace=true)
    catch {
      @moonbase.Bad(char~, ..) => char == blank
      _ => false
    } noraise {
      _ => false
    }
    assert_true(refused)
  }
}

///|
/// A long body of every byte value and then some, so a window that read the wrong
/// part of the input has nowhere to hide.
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
/// Decoding a body long enough to be read sixteen characters at a time must give
/// back the bytes the encoder started from, through both faces and both
/// alphabets, at a length that leaves a partial group at the end and at one that
/// does not.
test "a long body survives the round trip through every face" {
  for kind in [@base64.Std, @base64.Url] {
    for n in [4096, 4097, 4098, 65536] {
      let input = long_body(n)
      for padding in [true, false] {
        let text = @base64.encode(input[:], kind~, padding~)
        assert_eq(@base64.decode(text[:], kind~), input)
        assert_eq(
          @base64.decode_bytes(
            @base64.encode_bytes(input[:], kind~, padding~)[:],
            kind~,
          ),
          input,
        )
        assert_eq(@base64.decode_lossy(text[:], kind~), input)
      }
    }
  }
}

///|
/// A typo in a long body is refused, and refused at its own index — the fast path
/// stops where it can go no further and the character loop names the position.
test "a typo in a long body is blamed at its index" {
  let input = long_body(6000)
  let text = @base64.encode(input[:])
  for index in [0, 15, 16, 17, 4000, 7999] {
    let broken = StringBuilder()
    let mut at = 0
    for c in text {
      broken.write_char(if at == index { '*' } else { c })
      at = at + 1
    }
    let blamed = try {
      ignore(@base64.decode(broken.to_string()[:]))
      -1
    } catch {
      @moonbase.Bad(at~, char~) => {
        ignore(char)
        at
      }
      _ => -2
    }
    assert_eq(blamed, index)
  }
}

///|
/// A `=` says where the input ends, so a character after it is a lie about the
/// length — whether or not four of them follow. A reader that takes four
/// characters at a time has to stop at the `=` as well, or the lie is only caught
/// when the tail happens to be shorter than a run.
test "a character after the padding is refused at its index" {
  for text in ["Zm9v=YWJj", "Zm9v=YWJjZGVm", "QUJD=REVG", "AAAA=AAAABBBB"] {
    let blamed = try {
      ignore(@base64.decode(text))
      -1
    } catch {
      @moonbase.Padding(at~) => at
      _ => -2
    }
    assert_eq(blamed, 5)
  }
}

///|
test "wrapping produces CRLF/LF lines without trailing breaks and round-trips" {
  let raw = ascii("foobarbaz")
  let unwrapped = @base64.encode(raw[:])
  assert_eq(unwrapped.length(), 12)
  assert_eq(@base64.encode(raw[:], wrap=4), "Zm9v\r\nYmFy\r\nYmF6")
  assert_eq(@base64.encode(raw[:], wrap=4, crlf=false), "Zm9v\nYmFy\nYmF6")
  assert_eq(@base64.encode(raw[:], wrap=12), unwrapped)
  assert_eq(@base64.encode(b""[:], wrap=76), "")
  let body = long_body(200)
  let mime = @base64.encode(body[:], wrap=76)
  assert_true(!mime.has_suffix("\r\n"))
  assert_eq(@base64.decode(mime, whitespace=true), body)
  let mime_bytes = @base64.encode_bytes(body[:], wrap=76)
  assert_eq(@base64.decode_bytes(mime_bytes[:], whitespace=true), body)
  let pem = @base64.encode(body[:], wrap=64, crlf=false)
  assert_true(!pem.has_suffix("\n"))
  assert_eq(@base64.decode(pem, whitespace=true), body)
}

///|
test "base64 integer and BigInt codecs cover boundaries and overflow" {
  for
    v in [
      0UL, 1UL, 255UL, 256UL, 65535UL, 1234567890123456789UL, 0xffffffffffffffffUL,
    ] {
    let s = @base64.encode_int(v)
    assert_eq(@base64.decode_int(s), v)
  }
  assert_eq(@base64.encode_int(0UL), "AA")
  let big_val = (@bigint.BigInt::from_int(1) << 120) +
    @bigint.BigInt::from_int(42)
  assert_eq(@base64.decode_big(@base64.encode_big(big_val)), big_val)
  assert_eq(
    @base64.decode_big(@base64.encode_big(@bigint.BigInt::from_int(0))),
    @bigint.BigInt::from_int(0),
  )
  let nine_bytes = @base64.encode(
    b"\x01\x00\x00\x00\x00\x00\x00\x00\x00"[:],
    kind=Url,
    padding=false,
  )
  let overflow = try {
    ignore(@base64.decode_int(nine_bytes))
    false
  } catch {
    @moonbase.Bad(..) => true
    _ => false
  }
  assert_true(overflow)
}
