# Origin: korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/bend-par/tak/tak.bend
# Licence: MIT (LICENSES/koru-benchmarks-MIT)
# A Bend port written by the koru-benchmarks authors (for bend 2.0.5).
# Copied unchanged apart from this header.

# tak — bend-par variant: the three recursive calls fork
# (`+t1 +t2 +t3 = ...`). Same @unsafe caveat as the sequential port.

import Base

@unsafe
def tak(+c: Bool, +x: Nat, +y: Nat, +z: Nat) -> Nat:
  match c:
    case False{}:
      z
    case True{}:
      +t1 +t2 +t3 = tak(Nat.is_gt(Nat.sub(x,1n), y), Nat.sub(x,1n), y, z) tak(Nat.is_gt(Nat.sub(y,1n), z), Nat.sub(y,1n), z, x) tak(Nat.is_gt(Nat.sub(z,1n), x), Nat.sub(z,1n), x, y)
      tak(Nat.is_gt(t1,t2), t1, t2, t3)

def main() -> IO(Unit):
  r = tak(Nat.is_gt(32n,16n), 32n, 16n, 8n)
  IO.print(Nat.show(r))
