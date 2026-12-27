// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Ascii85's alphabet is every printable character from `!` to `u`, in order;
/// the digits are the character minus 33.
let ascii85_text : String = "!\"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstu"

///|
/// ZeroMQ RFC 32's alphabet: the digits, the lower case, the upper case, and
/// then the punctuation it kept after dropping what a shell or a string literal
/// would eat.
let z85_text : String = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ.-:+=^!/*?&<>()[]{}@%$#"

///|
/// RFC 1924's alphabet, in ascending order, with `"`, `'`, `,`, `.`, `/`, `:`,
/// `[`, `]` and `\` left out so an address survives being quoted or written in a
/// list.
let ipv6_text : String = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz!#$%&()*+-;<=>?@^_`{|}~"

///|
let ascii85_digits : Array[Char] = ascii85_text.to_array()

///|
let z85_digits : Array[Char] = z85_text.to_array()

///|
let ipv6_digits : Array[Char] = ipv6_text.to_array()

///|
let ipv6_alphabet : @moonbase.Alphabet = @moonbase.Alphabet::of(ipv6_text)

///|
let ascii85_lookup : Array[Int32] = @internal.lookup_of(ascii85_text)

///|
let z85_lookup : Array[Int32] = @internal.lookup_of(z85_text)

///|
let ipv6_lookup : Array[Int32] = @internal.lookup_of(ipv6_text)
