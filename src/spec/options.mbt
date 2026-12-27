// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Declarative configuration layer for a [`Spec`] encoding, merged with
/// `Preset < Options < Flat` precedence.
pub(all) struct Options {
  padding : Char?
  ignore : String
  translate : (String, String)
  wrap_width : Int32?
  wrap_sep : String
  check_trailing_bits : Bool
}

///|
/// Default encoding options: no padding, no ignore characters, no translation,
/// no line wrap, strict trailing-bit checking enabled.
pub fn Options::default() -> Options {
  {
    padding: None,
    ignore: "",
    translate: ("", ""),
    wrap_width: None,
    wrap_sep: "\n",
    check_trailing_bits: true,
  }
}

///|
/// Merge two option layers: explicit values in `over` override `self`.
pub fn Options::merge(self : Options, over : Options) -> Options {
  let padding = match over.padding {
    Some(p) => Some(p)
    None => self.padding
  }
  let ignore = if over.ignore.length() > 0 { over.ignore } else { self.ignore }
  let (of, ot) = over.translate
  let translate = if of.length() > 0 || ot.length() > 0 {
    over.translate
  } else {
    self.translate
  }
  let wrap_width = match over.wrap_width {
    Some(w) => Some(w)
    None => self.wrap_width
  }
  let wrap_sep = if over.wrap_sep.length() > 0 {
    over.wrap_sep
  } else {
    self.wrap_sep
  }
  {
    padding,
    ignore,
    translate,
    wrap_width,
    wrap_sep,
    check_trailing_bits: over.check_trailing_bits,
  }
}
