// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Specification for a custom bit-block base encoding (1..6 bits per symbol).
pub struct Spec {
  symbols : String
  padding : Char?
  ignore : String
  translate : (String, String)
  wrap_width : Int32?
  wrap_sep : String
  check_trailing_bits : Bool
}

///|
/// Create a new encoding specification from its symbol alphabet.
pub fn Spec::new(symbols : String) -> Spec {
  {
    symbols,
    padding: None,
    ignore: "",
    translate: ("", ""),
    wrap_width: None,
    wrap_sep: "\n",
    check_trailing_bits: true,
  }
}

///|
/// Apply an [`Options`] layer onto this specification.
pub fn Spec::with_options(self : Spec, opts : Options) -> Spec {
  let base : Options = {
    padding: self.padding,
    ignore: self.ignore,
    translate: self.translate,
    wrap_width: self.wrap_width,
    wrap_sep: self.wrap_sep,
    check_trailing_bits: self.check_trailing_bits,
  }
  let merged = base.merge(opts)
  {
    symbols: self.symbols,
    padding: merged.padding,
    ignore: merged.ignore,
    translate: merged.translate,
    wrap_width: merged.wrap_width,
    wrap_sep: merged.wrap_sep,
    check_trailing_bits: merged.check_trailing_bits,
  }
}

///|
/// Set or clear the trailing padding character.
pub fn Spec::padding(self : Spec, ch : Char?) -> Spec {
  { ..self, padding: ch, }
}

///|
/// Set ASCII characters silently ignored during decoding.
pub fn Spec::ignore(self : Spec, chars : String) -> Spec {
  { ..self, ignore: chars, }
}

///|
/// Set character translation mapping `(from, to)` applied during decoding.
pub fn Spec::translate(self : Spec, from : String, to : String) -> Spec {
  { ..self, translate: (from, to), }
}

///|
/// Set optional line wrap width and separator string for encoding.
pub fn Spec::wrap(self : Spec, width : Int32, sep~ : String = "\n") -> Spec {
  { ..self, wrap_width: Some(width), wrap_sep: sep, }
}

///|
/// Control strict non-zero trailing bit rejection during decoding.
pub fn Spec::check_trailing_bits(self : Spec, flag : Bool) -> Spec {
  { ..self, check_trailing_bits: flag, }
}

///|
/// A validated, compiled custom bit-block encoder/decoder.
pub struct Encoding {
  bits : Int32
  symbols_text : String
  digits : Array[Char]
  lookup : Array[Int32]
  pad : Char?
  ignore_mask : Array[Bool]
  wrap_width : Int32?
  wrap_sep : String
  check_trailing : Bool
  block_chars : Int32
}

///|
/// Compute bit width `1..6` for power-of-two alphabet lengths `2..64`.
fn bit_width(len : Int32) -> Int32 {
  match len {
    2 => 1
    4 => 2
    8 => 3
    16 => 4
    32 => 5
    64 => 6
    _ => -1
  }
}

///|
/// Characters per quantum block for `bits` in `1..6`.
fn block_size(bits : Int32) -> Int32 {
  let mut chars = 1
  while chars * bits % 8 != 0 {
    chars = chars + 1
  }
  chars
}

///|
/// Validate and compile this specification into a reusable [`Encoding`].
pub fn Spec::encoding(self : Spec) -> Encoding raise @moonbase.Refused {
  let digits = self.symbols.to_array()
  let len = digits.length()
  let bits = bit_width(len)
  if bits < 1 {
    raise @moonbase.TooFew(count=len)
  }
  let lookup = Array::make(128, -1)
  for i in 0..<len {
    let code = digits[i].to_int()
    if code >= 128 {
      raise @moonbase.NotAscii(at=i, char=digits[i])
    }
    if lookup[code] >= 0 {
      raise @moonbase.Repeated(at=i, char=digits[i])
    }
    lookup[code] = i
  }
  match self.padding {
    Some(p) => {
      let pcode = p.to_int()
      if pcode >= 128 {
        raise @moonbase.NotAscii(at=0, char=p)
      }
      if lookup[pcode] >= 0 {
        raise @moonbase.Repeated(at=0, char=p)
      }
    }
    None => ()
  }
  let (from_s, to_s) = self.translate
  let from_arr = from_s.to_array()
  let to_arr = to_s.to_array()
  if from_arr.length() != to_arr.length() {
    raise @moonbase.TooFew(count=from_arr.length())
  }
  for i in 0..<from_arr.length() {
    let fc = from_arr[i].to_int()
    let tc = to_arr[i].to_int()
    if fc >= 128 {
      raise @moonbase.NotAscii(at=i, char=from_arr[i])
    }
    if tc >= 128 {
      raise @moonbase.NotAscii(at=i, char=to_arr[i])
    }
    let val = lookup[tc]
    if val < 0 {
      raise @moonbase.Bad(at=i, char=to_arr[i])
    }
    lookup[fc] = val
  }
  let ignore_mask = Array::make(128, false)
  let ign_arr = self.ignore.to_array()
  for i in 0..<ign_arr.length() {
    let ic = ign_arr[i].to_int()
    if ic >= 128 {
      raise @moonbase.NotAscii(at=i, char=ign_arr[i])
    }
    ignore_mask[ic] = true
  }
  {
    bits,
    symbols_text: self.symbols,
    digits,
    lookup,
    pad: self.padding,
    ignore_mask,
    wrap_width: self.wrap_width,
    wrap_sep: self.wrap_sep,
    check_trailing: self.check_trailing_bits,
    block_chars: block_size(bits),
  }
}

///|
/// Number of bits carried by each symbol (`1..6`).
pub fn Encoding::bits(self : Encoding) -> Int32 {
  self.bits
}

///|
/// Canonical symbol alphabet string.
pub fn Encoding::symbols(self : Encoding) -> String {
  self.symbols_text
}

///|
/// Encode bytes according to this compiled specification.
pub fn Encoding::encode(self : Encoding, input : BytesView) -> String {
  let raw = StringBuilder()
  let mut buffer = 0
  let mut held = 0
  let mask = (1 << self.bits) - 1
  let mut count = 0
  for i in 0..<input.length() {
    buffer = (buffer << 8) | input[i].to_int()
    held = held + 8
    while held >= self.bits {
      held = held - self.bits
      raw.write_char(self.digits[(buffer >> held) & mask])
      count = count + 1
    }
    buffer = buffer & ((1 << held) - 1)
  }
  if held > 0 {
    raw.write_char(self.digits[(buffer << (self.bits - held)) & mask])
    count = count + 1
  }
  match self.pad {
    Some(p) =>
      while count % self.block_chars != 0 {
        raw.write_char(p)
        count = count + 1
      }
    None => ()
  }
  let text = raw.to_string()
  match self.wrap_width {
    Some(cols) if cols > 0 && text.length() > cols => {
      let wrapped = StringBuilder()
      let mut col = 0
      for i in 0..<text.length() {
        if i > 0 && col == 0 {
          wrapped.write_string(self.wrap_sep)
        }
        wrapped.write_char(text[i].to_int().unsafe_to_char())
        col = col + 1
        if col == cols {
          col = 0
        }
      }
      wrapped.to_string()
    }
    _ => text
  }
}

///|
/// Encode bytes to ASCII bytes according to this compiled specification.
pub fn Encoding::encode_bytes(self : Encoding, input : BytesView) -> Bytes {
  let s = self.encode(input)
  let out = FixedArray::make(s.length(), b'\x00')
  for i in 0..<s.length() {
    out[i] = (s[i].to_int() & 0xff).to_byte()
  }
  Bytes::from_array(out)
}

///|
/// Decode text according to this compiled specification.
pub fn Encoding::decode(
  self : Encoding,
  input : StringView,
) -> Bytes raise @moonbase.Refused {
  self.decode_impl(input, false)
}

///|
/// Decode ASCII bytes according to this compiled specification.
pub fn Encoding::decode_bytes(
  self : Encoding,
  input : BytesView,
) -> Bytes raise @moonbase.Refused {
  let sb = StringBuilder(capacity=input.length())
  for i in 0..<input.length() {
    sb.write_char(input[i].to_int().unsafe_to_char())
  }
  self.decode_impl(sb.to_string(), false)
}

///|
/// Decode while silently skipping unrecognized characters.
pub fn Encoding::decode_lossy(self : Encoding, input : StringView) -> Bytes {
  try self.decode_impl(input, true) catch {
    _ => b""
  } noraise {
    bytes => bytes
  }
}

///|
fn Encoding::decode_impl(
  self : Encoding,
  input : StringView,
  lossy : Bool,
) -> Bytes raise @moonbase.Refused {
  let out : Array[Byte] = []
  let pad_code = match self.pad {
    Some(p) => p.to_int()
    None => -1
  }
  let mut buffer = 0
  let mut held = 0
  let mut taken = 0
  let mut pads = 0
  let mut first_pad = -1
  let mut last = -1
  for i in 0..<input.length() {
    let code = input[i].to_int()
    if code >= 0 && code < 128 && self.ignore_mask[code] {
      continue
    }
    if pad_code >= 0 && code == pad_code {
      if first_pad < 0 {
        first_pad = i
      }
      pads = pads + 1
      continue
    }
    if first_pad >= 0 && !lossy {
      raise @moonbase.Padding(at=i)
    }
    let val = if code >= 0 && code < 128 { self.lookup[code] } else { -1 }
    if val < 0 {
      if lossy {
        continue
      }
      raise @moonbase.Bad(at=i, char=code.unsafe_to_char())
    }
    buffer = (buffer << self.bits) | val
    held = held + self.bits
    taken = taken + 1
    last = i
    while held >= 8 {
      held = held - 8
      out.push(((buffer >> held) & 0xff).to_byte())
    }
    buffer = buffer & ((1 << held) - 1)
  }
  if taken * self.bits % 8 >= self.bits {
    raise @moonbase.Truncated(at=input.length())
  }
  if !lossy && self.check_trailing {
    if pads > 0 {
      let want = (self.block_chars - taken % self.block_chars) %
        self.block_chars
      if pads != want {
        raise @moonbase.Padding(at=first_pad)
      }
    }
    if buffer != 0 && last >= 0 {
      raise @moonbase.Padding(at=last)
    }
  }
  Bytes::from_array(out)
}
