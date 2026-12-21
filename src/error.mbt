// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Why a string could not be decoded or an alphabet could not be built, and
/// where.
///
/// Each variant names the offending index where one exists, because "it did not
/// decode" is not enough to fix bad data or a bad alphabet.
#derive(Eq, Debug)
pub(all) suberror Refused {
  /// A character outside the alphabet, at this index.
  Bad(at~ : Int32, char~ : Char)
  /// The input ends in the middle of a group.
  Truncated(at~ : Int32)
  /// Padding where it cannot be, or too much of it.
  Padding(at~ : Int32)
  /// A checksum that does not match what the payload says it should be.
  Checksum(at~ : Int32)
  /// A character that is not ASCII, at this index in the alphabet.
  NotAscii(at~ : Int32, char~ : Char)
  /// A character that appears twice, which makes the mapping ambiguous.
  Repeated(at~ : Int32, char~ : Char)
  /// Fewer than two digits, which is not a positional system.
  TooFew(count~ : Int32)
}

///|
pub extend Refused with Eq::{equal, not_equal}

///|
pub extend Refused with Debug::{to_repr}
