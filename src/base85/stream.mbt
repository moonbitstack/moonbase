// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A streaming encoder: four bytes are written as five characters, so up to
/// three bytes wait for the next chunk. `kind=Ipv6` reads its input as one
/// number and therefore buffers the whole payload.
struct Sink {
  kind : Kind
  pending : Array[Byte]
  whole : Array[Byte]
  out : StringBuilder
}

///|
/// A sink that takes the payload a chunk at a time, in the given alphabet. A
/// group split across two `write` calls is joined before it becomes five
/// characters.
pub fn Sink::new(kind : Kind) -> Sink {
  { kind, pending: [], whole: [], out: StringBuilder(), }
}

///|
/// Feed the next chunk.
pub fn Sink::write(self : Sink, input : BytesView) -> Unit {
  if self.kind == Ipv6 {
    for i in 0..<input.length() {
      self.whole.push(input[i])
    }
    return
  }
  for i in 0..<input.length() {
    self.pending.push(input[i])
    if self.pending.length() == 4 {
      let digits = match self.kind {
        Z85 => z85_digits
        B85 => ipv6_digits
        _ => ascii85_digits
      }
      write_group(
        Bytes::from_array(self.pending)[:],
        0,
        4,
        digits,
        self.out,
        self.kind == Ascii85,
      )
      self.pending.clear()
    }
  }
}

///|
/// Take what has been produced so far and forget it.
pub fn Sink::drain(self : Sink) -> String {
  let text = self.out.to_string()
  self.out.reset()
  text
}

///|
/// Close the sink: write the trailing short group, or, for `Ipv6`, encode the
/// whole payload now that there is one.
pub fn Sink::finish(self : Sink) -> String raise @moonbase.Refused {
  if self.kind == Ipv6 {
    self.out.write_string(address_encode(Bytes::from_array(self.whole)[:]))
    self.whole.clear()
    return self.out.to_string()
  }
  if self.pending.length() > 0 {
    if self.kind == Z85 {
      raise Truncated(at=self.pending.length())
    }
    let digits = if self.kind == B85 { ipv6_digits } else { ascii85_digits }
    write_group(
      Bytes::from_array(self.pending)[:],
      0,
      self.pending.length(),
      digits,
      self.out,
      self.kind == Ascii85,
    )
    self.pending.clear()
  }
  self.out.to_string()
}

///|
/// A streaming decoder: five characters are four bytes; a partial group waits.
/// `kind=Ipv6` buffers the whole input, because the number is only known once
/// the last digit has arrived.
///
/// It reads the body. The `<~` and `~>` a PostScript stream wraps the body with
/// are decided by both ends of the input at once, which a source does not have:
/// `~>` is only a marker if the input stops there, and until then it could be
/// anything. A caller holding a wrapped stream strips the two markers itself, or
/// hands the whole body to [`decode`](#decode), which reads both ends.
struct Source {
  kind : Kind
  pending : Array[Int32]
  whole : StringBuilder
  mut head : Char
  mut seen : Int32
  out : Array[Byte]
}

///|
/// A source that takes the string a chunk at a time, in the given alphabet. A
/// group split across two `write` calls is joined before it becomes four bytes.
pub fn Source::new(kind : Kind) -> Source {
  { kind, pending: [], whole: StringBuilder(), head: '!', seen: 0, out: [], }
}

///|
/// Feed the next chunk of text.
pub fn Source::write(
  self : Source,
  input : StringView,
) -> Unit raise @moonbase.Refused {
  if self.kind == Ipv6 {
    self.whole.write_string(input.to_owned())
    self.seen = self.seen + input.length()
    return
  }
  let table = match self.kind {
    Z85 => z85_lookup
    B85 => ipv6_lookup
    _ => ascii85_lookup
  }
  for i in 0..<input.length() {
    let at = self.seen
    self.seen = self.seen + 1
    let code = input[i].to_int()
    if self.kind == Ascii85 && is_blank(code) {
      continue
    }
    if self.kind == Ascii85 && (code == 122 || code == 121) {
      if self.pending.length() != 0 {
        raise Bad(at~, char=input[i].unsafe_to_char())
      }
      let zeros = if code == 122 { 1 } else { 8 }
      for _ in 0..<zeros {
        self.out.push(b'\x00')
        self.out.push(b'\x00')
        self.out.push(b'\x00')
        self.out.push(b'\x00')
      }
      continue
    }
    let digit = if code >= 0 && code < 128 { table[code] } else { -1 }
    if digit < 0 {
      raise Bad(at~, char=input[i].unsafe_to_char())
    }
    if self.pending.length() == 0 {
      self.head = input[i].unsafe_to_char()
    }
    self.pending.push(digit)
    if self.pending.length() == 5 {
      let value = fold_group(self.pending, 5)
      for k in 0..<4 {
        self.out.push(((value >> ((3 - k) * 8)) & 0xffL).to_int().to_byte())
      }
      self.pending.clear()
    }
  }
}

///|
/// Take the bytes decoded so far and forget them.
pub fn Source::drain(self : Source) -> Bytes {
  let bytes = Bytes::from_array(self.out)
  self.out.clear()
  bytes
}

///|
/// Close the source and return every byte that has not been drained.
pub fn Source::finish(self : Source) -> Bytes raise @moonbase.Refused {
  if self.kind == Ipv6 {
    let text = self.whole.to_string()
    let bytes = address_decode(text)
    self.whole.reset()
    return bytes
  }
  let rest = self.pending.length()
  if rest > 0 {
    if self.kind == Z85 || rest == 1 {
      raise Truncated(at=self.seen)
    }
    let value = fold_group(self.pending, rest)
    if value > 0xffffffffL {
      raise Bad(at=self.seen - rest, char=self.head)
    }
    for k in 0..<(rest - 1) {
      self.out.push(((value >> ((3 - k) * 8)) & 0xffL).to_int().to_byte())
    }
    self.pending.clear()
  }
  let bytes = Bytes::from_array(self.out)
  self.out.clear()
  bytes
}

///|
/// The value of a group of `length` digits, the missing ones taken as 84 — the
/// largest digit, so that a group which cannot fit in its bytes is rejected
/// rather than quietly truncated.
fn fold_group(pending : Array[Int32], length : Int32) -> Int64 {
  let mut value = 0L
  for k in 0..<5 {
    let digit = if k < length { pending[k].to_int64() } else { 84L }
    value = value * 85L + digit
  }
  value
}

///|
/// A streaming encoder of this encoding.
pub fn sink(kind~ : Kind = Ascii85) -> Sink {
  Sink::new(kind)
}

///|
/// A streaming decoder of this encoding.
pub fn source(kind~ : Kind = Ascii85) -> Source {
  Source::new(kind)
}
