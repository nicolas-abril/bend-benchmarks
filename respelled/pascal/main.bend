# Origin: a respelling of osprey/pascal/bend/pascal.bend in this repository (korulang/koru-benchmarks @ f849143),
# written in the bend2 optimisation work (nicolas-abril/bend-benchmarks); same algorithm and parameters:
# `binom` written as the reference's recursion (stops at k == 0 or k == n), instead of recursing down to n == 0.
# Licence: MIT (LICENSES/koru-benchmarks-MIT, for the port it respells).
# The comments below are the original port's, and defs it no longer uses may remain.

# Bend 2 port of the Osprey compute-kernel reference (see reference/cases).
# Faithful naive algorithm; oracle-gated by expected.txt.

import Base

def binom(+n: Nat, +k: Nat, edge: Bool) -> Nat:
  match n:
    case 0n:
      1n
    case 1n+p:
      match edge:
        case True{}:
          1n
        case False{}:
          Nat.add(binom(p, Nat.sub(k, 1n), Nat.is_eq(k, 1n)), binom(p, k, Nat.is_eq(k, p)))

def main() -> IO(Unit):
  IO.print(Nat.show(binom(27n, 13n, False{})))
