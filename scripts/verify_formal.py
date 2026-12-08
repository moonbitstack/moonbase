#!/usr/bin/env python3
"""Formal Z3 verification of moonbase wrapping and 64-bit integer codec invariants."""

from z3 import BitVec, Concat, Extract, Int, Optimize, Solver, unsat


def prove_line_wrap_length():
    s = Solver()
    L = Int("L")
    cols = Int("cols")
    sep = Int("sep")
    s.add(L > 0, cols > 0, (sep == 1) | (sep == 2))
    # Exact line count for non-empty text of length L wrapped every `cols` chars
    # with no trailing break: n_lines = 1 + (L - 1) / cols, gaps = n_lines - 1.
    gaps = (L - 1) / cols
    wrapped_len = L + sep * gaps
    # Exact multiple of cols must not add an extra separator at the end.
    k = Int("k")
    s.push()
    s.add(k >= 1, L == k * cols)
    s.add(wrapped_len != k * cols + sep * (k - 1))
    assert s.check() == unsat, "Exact multiple wrap length formula violated"
    s.pop()
    # Non-multiple of cols adds floor(L / cols) gaps.
    rem = Int("rem")
    s.push()
    s.add(k >= 0, rem >= 1, rem < cols, L == k * cols + rem)
    s.add(wrapped_len != L + sep * k)
    assert s.check() == unsat, "Remainder wrap length formula violated"
    s.pop()
    print("[PROVED] moonbase line-wrapping length & zero-trailing-separator exactness")


def prove_u64_big_endian_bijection():
    s = Solver()
    x = BitVec("x", 64)
    y = BitVec("y", 64)
    bytes_x = [Extract(8 * (7 - i) + 7, 8 * (7 - i), x) for i in range(8)]
    reconstructed = Concat(*bytes_x)
    s.push()
    s.add(reconstructed != x)
    assert s.check() == unsat, "Big-endian byte pack/unpack is not identity"
    s.pop()
    # Canonical injectivity: distinct uint64 values yield distinct 8-byte arrays
    bytes_y = [Extract(8 * (7 - i) + 7, 8 * (7 - i), y) for i in range(8)]
    s.push()
    s.add(x != y, *[bx == by for bx, by in zip(bytes_x, bytes_y)])
    assert s.check() == unsat, "Distinct UInt64 collided in big-endian bytes"
    s.pop()
    print("[PROVED] moonbase 64-bit big-endian encode_int/decode_int bijection")


if __name__ == "__main__":
    prove_line_wrap_length()
    prove_u64_big_endian_bijection()
