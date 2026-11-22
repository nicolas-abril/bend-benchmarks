# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/bench/koka/sfib.kk;
# deviations in koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# sfib: n steps of (x1, x2) -> (x2 - x1, x1 x2 + x1) in int32, restarting
# from (1, 2) whenever x2 passes 10^9; print x1. n = 500,000,000 times the
# length of IO.args (Koka: 50,000,000, 0.07 s here).

import Base

# x2 > 10^9 as int32 (signed): big
def sfibx(n: Nat, +x1: U32, +x2: U32, big: Bool) -> U32:
  match n big:
    case 0n _:
      x1
    case 1n+p True{}:
      sfibx(p, 1, 2, False{})
    case 1n+p False{}:
      +y2 = U32.add(U32.mul(x1, x2), x1)
      sfibx(p, U32.sub(x2, x1), y2,
        U32.is_gt(U32.xor(y2, 2147483648), U32.xor(1000000000, 2147483648)))

def show.i32.at(+x: U32, neg: Bool) -> String:
  match neg:
    case True{}:
      "-" ++ U32.show(U32.sub(0, x))
    case False{}:
      U32.show(x)

def show.i32(+x: U32) -> String:
  show.i32.at(x, U32.is_ge(x, 2147483648))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(500000000n, List.length(&1, String, args))
    IO.print(show.i32(sfibx(n, 1, 2, False{})))
