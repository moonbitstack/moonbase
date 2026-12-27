// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// RFC 4648 standard Base64 preset (with `=` padding).
pub fn base64() -> Encoding raise @moonbase.Refused {
  Spec::new("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")
  .padding(Some('='))
  .encoding()
}

///|
/// RFC 4648 standard Base64 preset without padding.
pub fn base64_nopad() -> Encoding raise @moonbase.Refused {
  Spec::new("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/").encoding()
}

///|
/// RFC 4648 URL-safe Base64 preset (with `=` padding).
pub fn base64url() -> Encoding raise @moonbase.Refused {
  Spec::new("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
  .padding(Some('='))
  .encoding()
}

///|
/// RFC 4648 URL-safe Base64 preset without padding (JWT style).
pub fn base64url_nopad() -> Encoding raise @moonbase.Refused {
  Spec::new("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_").encoding()
}

///|
/// RFC 4648 Base32 preset (with `=` padding).
pub fn base32() -> Encoding raise @moonbase.Refused {
  Spec::new("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567").padding(Some('=')).encoding()
}

///|
/// RFC 4648 Base32Hex preset (with `=` padding).
pub fn base32hex() -> Encoding raise @moonbase.Refused {
  Spec::new("0123456789ABCDEFGHIJKLMNOPQRSTUV").padding(Some('=')).encoding()
}

///|
/// Lowercase hexadecimal preset.
pub fn hexlower() -> Encoding raise @moonbase.Refused {
  Spec::new("0123456789abcdef").translate("ABCDEF", "abcdef").encoding()
}

///|
/// Uppercase hexadecimal preset.
pub fn hexupper() -> Encoding raise @moonbase.Refused {
  Spec::new("0123456789ABCDEF").translate("abcdef", "ABCDEF").encoding()
}

///|
/// Crockford Base32 preset with visual alias translation and hyphen skipping.
pub fn crockford() -> Encoding raise @moonbase.Refused {
  Spec::new("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
  .ignore("-")
  .translate("abcdefghjkmnpqrstvwxyzOoIiLl", "ABCDEFGHJKMNPQRSTVWXYZ001111")
  .encoding()
}
