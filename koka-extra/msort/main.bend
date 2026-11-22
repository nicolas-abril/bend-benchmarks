# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/fip/src/msort/msort-std.kk
# (the FP^2 paper's "std" merge sort, Haskell's Data.List.sort);
# deviations in koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# msort: merge sort on a list of n + 1 pseudo-random int32s: split it into
# its ascending and descending runs, then merge the runs pairwise until one
# is left; 10,000,000 / n times over the same input; prints the sum of the
# largest element of each sorted list. n = 100,000 times the length of
# IO.args, the paper's size.

import Base

# int32 comparisons on U32 bit patterns
def gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

def le(+a: U32, +b: U32) -> Bool:
  U32.is_le(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

# sequences, descending and ascending call each other and merge-all
# recurses on merged lists: all are `div` in Koka, @unsafe here
@unsafe def sequences(xs: List<&2, U32>) -> List<&2, List<&2, U32>>:
  match xs:
    case Con{+a, Con{+b, xs1}}:
      seq.start(a, b, xs1, gt(a, b))
    case xs:
      [xs]

@unsafe def seq.start(+a: U32, +b: U32, xs1: List<&2, U32>, down: Bool) ->
  List<&2, List<&2, U32>>:
  match down:
    case True{}:
      descending(b, [a], xs1)
    case False{}:
      ascending(b, [a], xs1)

@unsafe def descending(+a: U32, chain: List<&2, U32>, bs: List<&2, U32>) ->
  List<&2, List<&2, U32>>:
  match bs:
    case Con{+b, bs1}:
      desc.at(a, chain, b, bs1, gt(a, b))
    case Nil{}:
      (a <> chain) <> sequences(Nil{})

@unsafe def desc.at(+a: U32, chain: List<&2, U32>, +b: U32, bs1: List<&2, U32>,
                    more: Bool) -> List<&2, List<&2, U32>>:
  match more:
    case True{}:
      descending(b, a <> chain, bs1)
    case False{}:
      (a <> chain) <> sequences(b <> bs1)

@unsafe def ascending(+a: U32, chain: List<&2, U32>, bs: List<&2, U32>) ->
  List<&2, List<&2, U32>>:
  match bs:
    case Con{+b, bs1}:
      asc.at(a, chain, b, bs1, le(a, b))
    case Nil{}:
      List.reverse(&2, U32, a <> chain) <> sequences(Nil{})

@unsafe def asc.at(+a: U32, chain: List<&2, U32>, +b: U32, bs1: List<&2, U32>,
                   more: Bool) -> List<&2, List<&2, U32>>:
  match more:
    case True{}:
      ascending(b, a <> chain, bs1)
    case False{}:
      List.reverse(&2, U32, a <> chain) <> sequences(b <> bs1)

# merge, with the two heads in hand: yfirst is x > y (Koka's test, first:
# it is matched first), and
# each step looks at the next head of the list it took from
@unsafe def merge.go(yfirst: Bool, +x: U32, xx: List<&2, U32>, +y: U32,
                     yy: List<&2, U32>) -> List<&2, U32>:
  match yfirst:
    case True{}:
      match yy:
        case Nil{}:
          y <> (x <> xx)
        case Con{+y2, yy2}:
          y <> merge.go(gt(x, y2), x, xx, y2, yy2)
    case False{}:
      match xx:
        case Nil{}:
          x <> (y <> yy)
        case Con{+x2, xx2}:
          x <> merge.go(gt(x2, y), x2, xx2, y, yy)

@unsafe def merge(xs: List<&2, U32>, ys: List<&2, U32>) -> List<&2, U32>:
  match xs ys:
    case Con{+x, xx} Con{+y, yy}:
      merge.go(gt(x, y), x, xx, y, yy)
    case Con{x, xx} Nil{}:
      x <> xx
    case Nil{} ys:
      ys

def merge_pairs(xs: List<&2, List<&2, U32>>) -> List<&2, List<&2, U32>>:
  match xs:
    case Con{a, Con{b, xx}}:
      merge(a, b) <> merge_pairs(xx)
    case xs:
      xs

@unsafe def merge_all(xs: List<&2, List<&2, U32>>) -> List<&2, U32>:
  match xs:
    case Con{x, Nil{}}:
      x
    case xs:
      merge_all(merge_pairs(xs))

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
      test(p, xs, U32.add(acc, last(merge_all(sequences(xs)), 0)))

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
