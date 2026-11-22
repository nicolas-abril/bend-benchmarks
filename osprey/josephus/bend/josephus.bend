# Origin: korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/bend/josephus/josephus.bend
# Licence: MIT (LICENSES/koru-benchmarks-MIT)
# A Bend port written by the koru-benchmarks authors (for bend 2.0.5).
# Copied unchanged apart from this header.

# Bend 2 port of the Osprey compute-kernel reference (see reference/cases).
# Faithful naive algorithm; oracle-gated by expected.txt.

import Base

def jos(+fuel: Nat, +i: Nat, acc: Nat) -> Nat:
  match fuel:
    case 0n:
      acc
    case 1n+p:
      jos(p, Nat.add(i, 1n), Nat.mod(Nat.add(acc, 7n), i))

def main() -> IO(Unit):
  lim = Nat.sub(Nat.mul(10n, Nat.mul(1000n, 1000n)), 1n)
  r = jos(lim, 2n, 0n)
  IO.print(Nat.show(r))
