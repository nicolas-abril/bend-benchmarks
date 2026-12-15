# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's rad2deg (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/rad2deg/rad2deg.c and pi.h, from MiBench's basicmath_small);
# deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports is "FREE with no
# restrictions" (its header, kept in tacle/reference/rad2deg/rad2deg.c).
#
# rad2deg: sum the degrees of the radians X = 0, PI / 180, .. in float,
# Y += X * 180 / PI with PI = 3.14f, the loop testing X <= 2 * PI + 1e-6 on a
# float counter that steps by PI / 180, RUNS times; run k starts X at
# (k mod 64) / 4096 (0 in run 0, as TACLeBench), and every run takes 360
# steps. Prints the run count and a hash of every run's Y, h = h * 31 + its
# IEEE bits. RUNS is 3,600,000 times the number of command-line words (1 with
# no arguments).

import Base

# for (X = x; X <= lim; X += st) Y += X * 180 / PI; go is X <= lim. lim and
# st are C constant expressions (2 * PI + 1e-6f, PI / 180), computed once.
def loop(c: Nat, +x: F32, +st: F32, +lim: F32, y: F32, go: Bool) -> F32:
  match c go:
    case 0n _:
      y
    case 1n+p True{}:
      +nx = (x + st : F32)
      loop(p, nx, st, lim, (y + x * 180.0 / 3.14 : F32), F32.is_le(nx, lim))
    case 1n+p False{}:
      y

def runs(n: Nat, +k: U32, +st: F32, +lim: F32, +h: U32) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      +x0 = (U32.to_f32((k .&. 63 : U32)) / 4096.0 : F32)
      +y = loop(400n, x0, st, lim, 0.0, F32.is_le(x0, lim))
      runs(p, (k + 1 : U32), st, lim, (h * 31 + F32.bits(y) : U32))

def run(+n: Nat) -> String:
  +st = (3.14 / 180.0 : F32)
  +lim = (2.0 * 3.14 + 0.000001 : F32)
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, st, lim, 0))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(3600000n, List.length(&1, String, args))))
