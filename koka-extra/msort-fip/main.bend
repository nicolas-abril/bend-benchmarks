# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/fip/src/msort/msort-fip.kk
# (the FP^2 paper's fully-in-place merge sort); deviations in
# koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# msort-fip: msort's natural merge sort (runs, then pairwise merges), with
# the runs held in a list type of at least two elements (SCons / STuple)
# and singletons apart, so that every step can reuse the cell it consumes;
# 10,000,000 / n times over the same n + 1 pseudo-random int32s; prints the
# sum of the largest element of each sorted list. n = 100,000 times the
# length of IO.args, the paper's size.

import Base

# int32 comparisons on U32 bit patterns
def gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

def le(+a: U32, +b: U32) -> Bool:
  U32.is_le(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

# a run of at least two elements
type Sub is Data:
  SCons{a: U32, cs: Sub}
  STuple{a: U32, b: U32}

# the runs: Koka's partition
type Part is Data:
  Sublist{c: Sub, z: Part}
  Singleton{c: U32, z: Part}
  End{}

def reverse_go(c: Sub, acc: Sub) -> Sub:
  match c:
    case SCons{a, cs}:
      reverse_go(cs, SCons{a, acc})
    case STuple{a, b}:
      SCons{b, SCons{a, acc}}

def reverse_sublist(c: Sub) -> Sub:
  match c:
    case SCons{a, SCons{b, c}}:
      reverse_go(c, STuple{b, a})
    case SCons{a, STuple{b, c}}:
      SCons{c, STuple{b, a}}
    case STuple{a, b}:
      STuple{b, a}

# descending and ascending return the run and the rest of the input;
# Koka's guard (a > b, a <= b) is the Bool parameter of desc.at / asc.at.
# The guards make them call each other: @unsafe (Koka checks them as fip).
@unsafe def descending(+a: U32, sub: Sub, bs: List<&2, U32>) -> Sub & List<&2, U32>:
  match bs:
    case Con{+b, bs1}:
      desc.at(gt(a, b), b, sub, bs1)
    case Nil{}:
      (sub, Nil{})

@unsafe def desc.at(more: Bool, +b: U32, sub: Sub, bs1: List<&2, U32>) ->
  Sub & List<&2, U32>:
  match more:
    case True{}:
      descending(b, SCons{b, sub}, bs1)
    case False{}:
      (sub, b <> bs1)

@unsafe def ascending(+a: U32, sub: Sub, bs: List<&2, U32>) -> Sub & List<&2, U32>:
  match bs:
    case Con{+b, bs1}:
      asc.at(le(a, b), b, sub, bs1)
    case Nil{}:
      (reverse_sublist(sub), Nil{})

@unsafe def asc.at(more: Bool, +b: U32, sub: Sub, bs1: List<&2, U32>) ->
  Sub & List<&2, U32>:
  match more:
    case True{}:
      ascending(b, SCons{b, sub}, bs1)
    case False{}:
      (reverse_sublist(sub), b <> bs1)

# sequences recurses on the rest that a run leaves: `div` in Koka
@unsafe def sequences(xs: List<&2, U32>) -> Part:
  match xs:
    case Con{+a, Con{+b, xs1}}:
      seq.start(gt(a, b), a, b, xs1)
    case Con{a, Nil{}}:
      Singleton{a, End{}}
    case Nil{}:
      End{}

@unsafe def seq.start(down: Bool, +a: U32, +b: U32, xs1: List<&2, U32>) -> Part:
  match down:
    case True{}:
      seq.run(descending(b, STuple{b, a}, xs1))
    case False{}:
      seq.run(ascending(b, STuple{b, a}, xs1))

@unsafe def seq.run(r: Sub & List<&2, U32>) -> Part:
  (sub, bs) = r
  Sublist{sub, sequences(bs)}

def to_list(c: Sub) -> List<&2, U32>:
  match c:
    case SCons{a, cs}:
      a <> to_list(cs)
    case STuple{a, b}:
      [a, b]

def merge_right(+a: U32, +b: U32, +c: U32, ab: Bool, ac: Bool) -> Sub:
  match ab ac:
    case True{} _:
      SCons{a, STuple{b, c}}
    case False{} True{}:
      SCons{b, STuple{a, c}}
    case False{} False{}:
      SCons{b, STuple{c, a}}

def merge_left(+a: U32, +b: U32, +d: U32, ad: Bool, bd: Bool) -> Sub:
  match ad bd:
    case True{} True{}:
      SCons{a, STuple{b, d}}
    case True{} False{}:
      SCons{a, STuple{d, b}}
    case False{} _:
      SCons{d, STuple{a, b}}

# merge-right(a, Pair(b, c)) and merge-left(Pair(a, b), d)
def m.right(+a: U32, +b: U32, +c: U32) -> Sub:
  merge_right(a, b, c, le(a, b), le(a, c))

def m.left(+a: U32, +b: U32, +d: U32) -> Sub:
  merge_left(a, b, d, le(a, d), le(b, d))

@unsafe def merge_last_right(+a: U32, c2: Sub) -> Sub:
  match c2:
    case SCons{+b, cs2}:
      mlr.at(le(a, b), a, b, cs2)
    case STuple{b, c}:
      m.right(a, b, c)

@unsafe def mlr.at(first: Bool, +a: U32, +b: U32, cs2: Sub) -> Sub:
  match first:
    case True{}:
      SCons{a, SCons{b, cs2}}
    case False{}:
      SCons{b, merge_last_right(a, cs2)}

@unsafe def merge_last_left(c2: Sub, +d: U32) -> Sub:
  match c2:
    case SCons{+a, cs2}:
      mll.at(le(a, d), a, cs2, d)
    case STuple{a, b}:
      m.left(a, b, d)

@unsafe def mll.at(first: Bool, +a: U32, cs2: Sub, +d: U32) -> Sub:
  match first:
    case True{}:
      SCons{a, merge_last_left(cs2, d)}
    case False{}:
      SCons{d, SCons{a, cs2}}

# merge recurses on rebuilt runs: `div` in Koka
@unsafe def merge(c1: Sub, c2: Sub) -> Sub:
  match c1 c2:
    case SCons{+a, cs1} SCons{+b, cs2}:
      merge.cc(le(a, b), a, cs1, b, cs2)
    case SCons{+a, cs1} STuple{+b, c}:
      merge.ct(le(a, b), a, cs1, b, c)
    case STuple{+a, b} SCons{+c, cs2}:
      merge.tc(le(a, c), a, b, c, cs2)
    case STuple{+a, b} STuple{+c, d}:
      merge.tt(le(a, c), a, b, c, d)

@unsafe def merge.cc(first: Bool, +a: U32, cs1: Sub, +b: U32, cs2: Sub) -> Sub:
  match first:
    case True{}:
      SCons{a, merge(cs1, SCons{b, cs2})}
    case False{}:
      SCons{b, merge(SCons{a, cs1}, cs2)}

@unsafe def merge.ct(first: Bool, +a: U32, cs1: Sub, +b: U32, c: U32) -> Sub:
  match first:
    case True{}:
      SCons{a, merge(cs1, STuple{b, c})}
    case False{}:
      SCons{b, merge_last_left(SCons{a, cs1}, c)}

@unsafe def merge.tc(first: Bool, +a: U32, b: U32, +c: U32, cs2: Sub) -> Sub:
  match first:
    case True{}:
      SCons{a, merge_last_right(b, SCons{c, cs2})}
    case False{}:
      SCons{c, merge(STuple{a, b}, cs2)}

@unsafe def merge.tt(first: Bool, +a: U32, b: U32, +c: U32, d: U32) -> Sub:
  match first:
    case True{}:
      SCons{a, m.right(b, c, d)}
    case False{}:
      SCons{c, m.left(a, b, d)}

def two(+a: U32, +b: U32, ab: Bool) -> Sub:
  match ab:
    case True{}:
      STuple{a, b}
    case False{}:
      STuple{b, a}

def merge_pairs(xs: Part) -> Part:
  match xs:
    case Sublist{a, Sublist{b, xs1}}:
      Sublist{merge(a, b), merge_pairs(xs1)}
    case Sublist{a, Singleton{b, xs1}}:
      Sublist{merge_last_left(a, b), merge_pairs(xs1)}
    case Singleton{a, Sublist{b, xs1}}:
      Sublist{merge_last_right(a, b), merge_pairs(xs1)}
    case Singleton{+a, Singleton{+b, xs1}}:
      Sublist{two(a, b, le(a, b)), merge_pairs(xs1)}
    case xs:
      xs

# merge-all recurses on merged runs: `div` in Koka
@unsafe def merge_all(xs: Part) -> List<&2, U32>:
  match xs:
    case Sublist{x, End{}}:
      to_list(x)
    case Singleton{x, End{}}:
      [x]
    case End{}:
      Nil{}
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
