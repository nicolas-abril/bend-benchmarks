# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/fip/src/qsort/qsort-fip.kk
# (the FP^2 paper's fully-in-place quicksort); deviations in
# koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# qsort-fip: qsort's quicksort without a stack: the parts still to sort wait
# in an explicit list (Koka's partition), the partition step collects
# elements on an accumulator and then splits it into the low list and the
# high run; 10,000,000 / n times over the same n + 1 pseudo-random int32s;
# prints the sum of the largest element of each sorted list. n = 100,000
# times the length of IO.args, the paper's size.

import Base

# int32 comparisons on U32 bit patterns
def lt(+a: U32, +b: U32) -> Bool:
  U32.is_lt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

def le(+a: U32, +b: U32) -> Bool:
  U32.is_le(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

# a run of at least two elements
type Sub is Data:
  SCons{a: U32, cs: Sub}
  STuple{a: U32, b: U32}

# what is left to sort, in order: runs to sort and pivots in place
type Part is Data:
  Sublist{c: Sub, bdl: Part}
  Singleton{c: U32, bdl: Part}
  End{}

# the elements a partition step has seen, last first, each marked low or
# high (Koka's accum; Done is Fin)
type Accum is Data:
  MkLo{x: U32, k: Accum}
  MkHi{x: U32, k: Accum}
  Fin{}

type Split is Data:
  Split{lo: List<&2, U32>, hi: Part}

def split_app2(k: Accum, lo: List<&2, U32>, hi: Sub, b: Part) -> Split:
  match k:
    case MkLo{x, k}:
      split_app2(k, x <> lo, hi, b)
    case MkHi{x, k}:
      split_app2(k, lo, SCons{x, hi}, b)
    case Fin{}:
      Split{lo, Sublist{hi, b}}

# the high side: none yet, one (Some), then a run
def split_app1(k: Accum, lo: List<&2, U32>, hi: Maybe<&2, U32>, b: Part) -> Split:
  match k hi:
    case MkLo{x, k} hi:
      split_app1(k, x <> lo, hi, b)
    case MkHi{x, k} None{}:
      split_app1(k, lo, Some{x}, b)
    case MkHi{x, k} Some{y}:
      split_app2(k, lo, STuple{y, x}, b)
    case Fin{} Some{x}:
      Split{lo, Singleton{x, b}}
    case Fin{} None{}:
      Split{lo, b}

def split.fin(+p: U32, r: Split) -> Split:
  Split{lo, hi} = r
  Split{lo, Singleton{p, hi}}

# split-list: x < p is the guard, so it and its helper call each other:
# @unsafe (Koka checks it as fip)
@unsafe def split_list(+p: U32, xs: List<&2, U32>, k: Accum, b: Part) -> Split:
  match xs:
    case Con{+x, xx}:
      split.at(lt(x, p), p, x, xx, k, b)
    case Nil{}:
      split.fin(p, split_app1(k, Nil{}, None{}, b))

@unsafe def split.at(low: Bool, +p: U32, +x: U32, xx: List<&2, U32>, k: Accum,
                     b: Part) -> Split:
  match low:
    case True{}:
      split_list(p, xx, MkLo{x, k}, b)
    case False{}:
      split_list(p, xx, MkHi{x, k}, b)

@unsafe def split_sublist(+p: U32, xs: Sub, k: Accum, b: Part) -> Split:
  match xs:
    case SCons{+x, xx}:
      ssplit.at(lt(x, p), p, x, xx, k, b)
    case STuple{x, y}:
      split_list(p, [x, y], k, b)

@unsafe def ssplit.at(low: Bool, +p: U32, +x: U32, xx: Sub, k: Accum, b: Part) ->
  Split:
  match low:
    case True{}:
      split_sublist(p, xx, MkLo{x, k}, b)
    case False{}:
      split_sublist(p, xx, MkHi{x, k}, b)

# quicksort-go and quicksort-app call each other (Koka: `div`): @unsafe
@unsafe def quicksort_go(xs: List<&2, U32>, b: Part) -> List<&2, U32>:
  match xs:
    case Con{+p, xx}:
      qs.split(split_list(p, xx, Fin{}, b))
    case Nil{}:
      quicksort_app(b)

@unsafe def qs.split(r: Split) -> List<&2, U32>:
  Split{lo, hi} = r
  quicksort_go(lo, hi)

@unsafe def quicksort_app(bdl: Part) -> List<&2, U32>:
  match bdl:
    case Singleton{p, b}:
      p <> quicksort_app(b)
    case Sublist{SCons{+p, xx}, b}:
      qs.split(split_sublist(p, xx, Fin{}, b))
    case Sublist{STuple{+a, +b}, bdl1}:
      qs.two(le(a, b), a, b, bdl1)
    case End{}:
      Nil{}

@unsafe def qs.two(ab: Bool, +a: U32, +b: U32, bdl1: Part) -> List<&2, U32>:
  match ab:
    case True{}:
      a <> (b <> quicksort_app(bdl1))
    case False{}:
      b <> (a <> quicksort_app(bdl1))

@unsafe def quicksort(xs: List<&2, U32>) -> List<&2, U32>:
  quicksort_go(xs, End{})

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
      test(p, xs, U32.add(acc, last(quicksort(xs), 0)))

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
