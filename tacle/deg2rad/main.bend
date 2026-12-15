# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's deg2rad (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/deg2rad/deg2rad.c and pi.h, from MiBench's basicmath_small);
# deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports is "FREE with no
# restrictions" (its header, kept in tacle/reference/deg2rad/deg2rad.c).
#
# deg2rad: sum the radians of the degrees X = 0, 1, .., 360 in float,
# Y += X * PI / 180 with PI = 3.14f, the loop testing X <= 360.0 on a float
# counter, RUNS times; run k starts X at -(k mod 64) / 64 (0 in run 0, as
# TACLeBench), so every run takes 361 steps. Prints the run count and a hash
# of every run's Y, h = h * 31 + its IEEE bits. RUNS is 3,600,000 times the
# number of command-line words (1 with no arguments).

import Base

# for (X = x; X <= 360.0f; X += 1.0f) Y += X * PI / 180; go is X <= 360.0f
def loop(c: Nat, +x: F32, y: F32, go: Bool) -> F32:
  match c go:
    case 0n _:
      y
    case 1n+p True{}:
      +nx = (x + 1.0 : F32)
      loop(p, nx, (y + x * 3.14 / 180.0 : F32), F32.is_le(nx, 360.0))
    case 1n+p False{}:
      y

def runs(n: Nat, +k: U32, +h: U32) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      +x0 = (F32.neg(U32.to_f32((k .&. 63 : U32))) / 64.0 : F32)
      +y = loop(400n, x0, 0.0, F32.is_le(x0, 360.0))
      runs(p, (k + 1 : U32), (h * 31 + F32.bits(y) : U32))

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(3600000n, List.length(&1, String, args))))
