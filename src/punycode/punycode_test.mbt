// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "RFC 3492 section 7.1 sample strings" {
  let vectors : Array[(String, String)] = [
    // (A) Arabic (Egyptian)
    ("ليهمابتكلموشعربي؟", "egbpdaj6bu4bxfgehfvwxn"),
    // (B) Chinese (simplified)
    ("他们为什么不说中文", "ihqwcrb4cv8a8dqg056pqjye"),
    // (C) Chinese (traditional)
    ("他們爲什麽不說中文", "ihqwctvzc91f659drss3x8bo0yb"),
    // (D) Czech
    ("Pročprostěnemluvíčesky", "Proprostnemluvesky-uyb24dma41a"),
    // (E) Hebrew
    (
      "למההםפשוטלאמדבריםעברית", "4dbcagdahymbxekheh6e0a7fei0b",
    ),
    // (F) Hindi (Devanagari)
    (
      "यहलोगहिन्दीक्योंनहींबोलसकतेहैं",
      "i1baa7eci9glrd9b2ae1bj0hfcgg6iyaf8o0a1dig0cd",
    ),
    // (G) Japanese
    (
      "なぜみんな日本語を話してくれないのか", "n8jok5ay5dzabd5bym9f0cm5685rrjetr6pdxa",
    ),
    // (H) Korean
    (
      "세계의모든사람들이한국어를이해한다면얼마나좋을까",
      "989aomsvi5e83db1d2a355cv1e0vak1dwrv93d5xbh15a0dt30a5jpsd879ccm6fea98c",
    ),
    // (I) Russian
    (
      "почемужеонинеговорятпорусски", "b1abfaaepdrnnbgefbadotcwatmq2g4l",
    ),
    // (J) Spanish
    (
      "PorquénopuedensimplementehablarenEspañol", "PorqunopuedensimplementehablarenEspaol-fmd56a",
    ),
    // (K) Vietnamese
    (
      "TạisaohọkhôngthểchỉnóitiếngViệt", "TisaohkhngthchnitingVit-kjcr8268qyxafd2f1b9g",
    ),
    // (L) 3B-I-M-W
    ("3年B組金八先生", "3B-ww4c5e180e575a65lsy2b"),
    // (M) 安室奈美恵-with-SUPER-MONKEYS
    (
      "安室奈美恵-with-SUPER-MONKEYS", "-with-SUPER-MONKEYS-pc58ag80a8qai00g7n9n",
    ),
    // (N) Hello-Another-Way-それぞれの場所
    (
      "Hello-Another-Way-それぞれの場所", "Hello-Another-Way--fc4qua05auwb3674vfr0b",
    ),
    // (O) ひとつ屋根の下2
    ("ひとつ屋根の下2", "2-u9tlzr9756bt3uc0v"),
    // (P) MajiでKoiする5秒前
    ("MajiでKoiする5秒前", "MajiKoi5-783gue6qz075azm5e"),
    // (Q) パフィーdeルンバ
    ("パフィーdeルンバ", "de-jg4avhby1noc0d"),
    // (R) そのスピードで
    ("そのスピードで", "d9juau41awczczp"),
    // (S) -> $1.00 <-
    ("-> $1.00 <-", "-> $1.00 <--"),
  ]
  for v in vectors {
    let (uni, ascii) = v
    assert_eq(@punycode.encode(uni), ascii)
    assert_eq(@punycode.decode(ascii), uni)
  }
}

///|
test "punycode label helpers" {
  assert_eq(@punycode.encode_label("example"), "example")
  assert_eq(@punycode.decode_label("example"), "example")
  assert_eq(@punycode.encode_label("bücher"), "xn--bcher-kva")
  assert_eq(@punycode.decode_label("xn--bcher-kva"), "bücher")
  assert_eq(@punycode.decode_label("XN--bcher-kva"), "bücher")
  assert_eq(@punycode.encode_label("中文"), "xn--fiq228c")
  assert_eq(@punycode.decode_label("xn--fiq228c"), "中文")
}

///|
test "punycode rejects non-ASCII input, bad digits, and overflow" {
  let bad_non_ascii = try {
    ignore(@punycode.decode("abc-中文"))
    false
  } catch {
    @moonbase.Bad(at~, ..) => at == 4
    _ => false
  }
  assert_true(bad_non_ascii)
  let bad_digit = try {
    ignore(@punycode.decode("abc-!"))
    false
  } catch {
    @moonbase.Bad(at~, ..) => at == 4
    _ => false
  }
  assert_true(bad_digit)
  let overflow = try {
    ignore(@punycode.decode("999999999999999"))
    false
  } catch {
    @moonbase.Bad(_) => true
    _ => false
  }
  assert_true(overflow)
  let truncated = try {
    ignore(@punycode.decode("abc-9"))
    false
  } catch {
    @moonbase.Truncated(_) => true
    _ => false
  }
  assert_true(truncated)
}
