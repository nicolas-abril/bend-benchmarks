# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/bench/koka/hamming.kk;
# deviations in koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# hamming: the last i in 1..n with gcd(i, 42) = 1, each gcd by Euclid's
# subtraction. n = 300,000 times the length of IO.args, Koka's size.

import Base

# Euclid's gcd by subtraction; o is the comparison of x with y. Koka marks
# it `div`: @unsafe.
@unsafe def gcd(+x: U32, +y: U32, o: Cmp) -> U32:
  match o:
    case GT{}:
      +d = U32.sub(x, y)
      gcd(d, y, U32.cmp(d, y))
    case LT{}:
      +d = U32.sub(y, x)
      gcd(x, d, U32.cmp(x, d))
    case EQ{}:
      x

def is_hamming(+x: U32) -> Bool:
  U32.is_eq(gcd(x, 42, U32.cmp(x, 42)), 1)

def pick(+i: U32, +acc: U32, h: Bool) -> U32:
  match h:
    case True{}:
      i
    case False{}:
      acc

# fold over i = 1 .. upto
def hamming_last(n: Nat, +i: U32, +acc: U32) -> U32:
  match n:
    case 0n:
      acc
    case 1n+p:
      hamming_last(p, U32.inc(i), pick(i, acc, is_hamming(i)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(300000n, List.length(&1, String, args))
    IO.print(U32.show(hamming_last(n, 1, 0)))
