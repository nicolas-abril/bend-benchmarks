# Origin: a respelling of osprey/isqrt/bend/isqrt.bend in this repository (korulang/koru-benchmarks @ f849143),
# written in the bend2 optimisation work (nicolas-abril/bend-benchmarks); same algorithm and parameters:
# the Newton iterate bound once instead of computed twice.
# Licence: MIT (LICENSES/koru-benchmarks-MIT, for the port it respells).
# The comments below are the original port's, and defs it no longer uses may remain.

# Bend 2 port of the Osprey compute-kernel reference (see reference/cases).
# Faithful naive algorithm; oracle-gated by expected.txt.
# caveat: @unsafe — Newton iterates x<- (x+n/x)/2 converge, not structurally shrink.

import Base

@unsafe
def iter(+n: Nat, +x: Nat, +y: Nat, lt: Bool) -> Nat:
  match lt:
    case False{}:
      x
    case True{}:
      +z = Nat.div(Nat.add(y, Nat.div(n, y)), 2n)
      iter(n, y, z, Nat.is_lt(z, y))

def isqrt(+n: Nat) -> Nat:
  match n:
    case 0n:
      0n
    case 1n:
      1n
    case 1n+p:
      +y = Nat.div(Nat.add(n, 1n), 2n)
      iter(n, n, y, Nat.is_lt(y, n))

def go(+i: Nat, acc: Nat) -> Nat:
  match i:
    case 0n:
      acc
    case 1n+p:
      go(p, Nat.add(acc, isqrt(i)))

def main() -> IO(Unit):
  lim = Nat.mul(1000n, 1000n)
  r = go(lim, 0n)
  IO.print(Nat.show(r))
