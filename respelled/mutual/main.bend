# Origin: a respelling of osprey/mutual/bend/mutual.bend in this repository (korulang/koru-benchmarks @ f849143),
# written in the bend2 optimisation work (nicolas-abril/bend-benchmarks); same algorithm and parameters:
# `is_even` / `is_odd` as two mutually recursive defs, as the reference has them, instead of one def `eo(n, flag)`.
# Licence: MIT (LICENSES/koru-benchmarks-MIT, for the port it respells).

# Bend 2 port of the Osprey compute-kernel reference (see reference/cases).
# Faithful naive algorithm; oracle-gated by expected.txt. A def may call one
# written below it only under @unsafe, so the mutual pair is @unsafe.

import Base

@unsafe
def is_even(+n: Nat) -> Bool:
  match n:
    case 0n:
      True{}
    case 1n+p:
      is_odd(p)

@unsafe
def is_odd(+n: Nat) -> Bool:
  match n:
    case 0n:
      False{}
    case 1n+p:
      is_even(p)

def go(+i: Nat, acc: Nat) -> Nat:
  match i:
    case 0n:
      acc
    case 1n+p:
      go(p, Nat.add(acc, Bool.pick(Nat, is_even(Nat.mod(i, 1000n)), 1n, 0n)))

def main() -> IO(Unit):
  IO.print(Nat.show(go(129999n, 0n)))
