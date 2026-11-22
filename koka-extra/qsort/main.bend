# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/fip/src/qsort/qsort-std.kk
# (the FP^2 paper's "std" quicksort); deviations in koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# qsort: quicksort on a list of n + 1 pseudo-random int32s, partitioning
# around the head into two new lists, 10,000,000 / n times over the same
# input; prints the sum of the largest element of each sorted list. n =
# 100,000 times the length of IO.args, the paper's size.

import Base

# Koka's int32 elements are U32 bit patterns; y < x is the signed
# comparison, an unsigned one with the sign bits flipped
def lt(+y: U32, +x: U32) -> Bool:
  U32.is_lt(U32.xor(y, 2147483648), U32.xor(x, 2147483648))

def part.put(+y: U32, less: Bool, r: List<&2, U32> & List<&2, U32>) ->
  List<&2, U32> & List<&2, U32>:
  match less:
    case True{}:
      (lo, hi) = r
      (y <> lo, hi)
    case False{}:
      (lo, hi) = r
      (lo, y <> hi)

def partition(+x: U32, ys: List<&2, U32>) -> List<&2, U32> & List<&2, U32>:
  match ys:
    case Nil{}:
      (Nil{}, Nil{})
    case Con{+y, yy}:
      part.put(y, lt(y, x), partition(x, yy))

# quicksort(lo, Cons(x, quicksort(hi, res))): it recurses on the halves of
# a partition, which Bend's checker does not see shrink (Koka's `div`)
@unsafe def quicksort(xs: List<&2, U32>, res: List<&2, U32>) -> List<&2, U32>:
  match xs:
    case Nil{}:
      res
    case Con{+x, xx}:
      qs.halves(x, res, partition(x, xx))

@unsafe def qs.halves(+x: U32, res: List<&2, U32>, r: List<&2, U32> & List<&2, U32>) -> List<&2, U32>:
  (lo, hi) = r
  quicksort(lo, x <> quicksort(hi, res))

# n + 1 elements: next = 22695477 * seed + 1 (int32, wrapping)
def rand_list(n: Nat, +seed: U32) -> List<&2, U32>:
  match n:
    case 0n:
      [U32.add(U32.mul(22695477, seed), 1)]
    case 1n+p:
      +next = U32.add(U32.mul(22695477, seed), 1)
      next <> rand_list(p, next)

def last(xs: List<&2, U32>, d: U32) -> U32:
  match xs:
    case Nil{}:
      d
    case Con{x, t}:
      last(t, x)

def test(k: Nat, +xs: List<&2, U32>, +acc: U32) -> U32:
  match k:
    case 0n:
      acc
    case 1n+p:
      test(p, xs, U32.add(acc, last(quicksort(xs, Nil{}), 0)))

# an int32's decimal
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
    +n : Nat = Nat.mul(100000n, List.length(&1, String, args))
    +xs : List<&2, U32> = rand_list(n, 13)
    IO.print("total: " ++ show.i32(test(Nat.div(10000000n, Nat.max(n, 1n)), xs, 0)))
