# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's nullable_array benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/nullable_array: option_array.ml
# and benchmark.ml), its "walk 1.00" group on option_array, the walk_k
# spelling; deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# nullable_array walk, walk_k: an array of 100,000 optional values that holds
# one random path (benchmark.ml's prepare_random_path at density 1.0): slot
# 0 holds Some (s0 + 1), slot s_i + 1 holds Some (s_(i+1) + 1) along a random
# permutation s of 0 .. 99,997 (a Fisher-Yates shuffle, its first 99,998),
# None elsewhere. A walk follows the path from slot 0 until a None and
# counts its steps (benchmark.ml's walk_k: get_k hands the
# slot to one of two closures); RUNS walks, RUNS = 1,500 times the
# number of command-line words (1 with no arguments). Prints the size, one
# walk's length and the total of the lengths. Each step reads a slot picked
# at random, so the walk is a chain of dependent loads.

import Base

# the LCG: s' = s * 1664525 + 1013904223 mod 2^32, a draw below bound is
# (s' >> 8) mod bound
def lcg(+s: U32) -> U32:
  (s * 1664525 + 1013904223 : U32)

def draw(+s: U32, +bound: U32) -> U32:
  (U32.shrn(s, 8n) % bound : U32)

# random_permutation: for i in 0 .. len - 1, swap a[i] and a[i + draw(len - i)]
def perm.put(+i: U32, +n: U32, +vi: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +vn) = r
  Array.set(U32, Array.set(U32, a, i, vn), n, vi)

def perm.swap(+i: U32, +n: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +vi) = r
  perm.put(i, n, vi, Array.get(U32, a, n))

def perm(c: Nat, +i: U32, +len: U32, +s: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      +s2 = lcg(s)
      +n = (draw(s2, (len - i : U32)) + i : U32)
      perm(p, (i + 1 : U32), len, s2, perm.swap(i, n, Array.get(U32, a, i)))

def iota(c: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      iota(p, (i + 1 : U32), Array.set(U32, a, i, i))

def SIZE() -> U32:
  100000

# prepare_random_path 1.0 size: n = min (size - 2) (max 1 (size - 1)) links
def LINKS() -> U32:
  99998

# the array being filled, the selection and sel i
type W is Type:
  W{o: Array<Maybe<&2, U32>>, sel: Array<U32>, si: U32}

def links.got(+si: U32, o: Array<Maybe<&2, U32>>, r: Array<U32> & U32) -> W:
  (sel, +sn) = r
  W{Array.set(Maybe<&2, U32>, o, (si + 1 : U32), Some{(sn + 1 : U32)}), sel, sn}

# a[sel i + 1] <- Some (sel (i + 1) + 1)
def links.step(+i: U32, w: W) -> W:
  W{o, sel, +si} = w
  links.got(si, o, Array.get(U32, sel, (i + 1 : U32)))

# for i = 0 to n - 2
def links(c: Nat, +i: U32, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+p:
      links(p, (i + 1 : U32), links.step(i, w))

def first(o: Array<Maybe<&2, U32>>, r: Array<U32> & U32) -> W:
  (sel, +s0) = r
  W{Array.set(Maybe<&2, U32>, o, 0, Some{(s0 + 1 : U32)}), sel, s0}

def filled(w: W) -> Array<Maybe<&2, U32>>:
  W{o, sel, +si} = w
  o

# prepare_random_path: the selection is the first n of a random permutation
# of 0 .. size - 3, the LCG seeded with size
def prepare() -> Array<Maybe<&2, U32>>:
  +m = (SIZE() - 2 : U32)
  sel = perm(U32.to_nat(m), 0, m, SIZE(), iota(U32.to_nat(m), 0, Array.new(U32, 17n, 0)))
  filled(links(U32.to_nat((LINKS() - 1 : U32)), 0, first(Array.new(Maybe<&2, U32>, 17n, None{}), Array.get(U32, sel, 0))))

# option_array's get_k a n none some: match a.(n) with None -> none () |
# Some v -> some v; the array goes back to the continuation that runs
def get_k.on(-R: Type, a: Array<Maybe<&2, U32>>, m: Maybe<&2, U32>, none: Array<Maybe<&2, U32>> -> R,
  some: Array<Maybe<&2, U32>> -> U32 -> R) -> R:
  match m:
    case None{}:
      none(a)
    case Some{+v}:
      some(a, v)

def get_k.at(-R: Type, none: Array<Maybe<&2, U32>> -> R, some: Array<Maybe<&2, U32>> -> U32 -> R,
  r: Array<Maybe<&2, U32>> & Maybe<&2, U32>) -> R:
  (a, m) = r
  get_k.on(R, a, m, none, some)

def get_k(-R: Type, a: Array<Maybe<&2, U32>>, +n: U32, none: Array<Maybe<&2, U32>> -> R,
  some: Array<Maybe<&2, U32>> -> U32 -> R) -> R:
  get_k.at(R, none, some, Array.get(Maybe<&2, U32>, a, n))

# walk_k: loop i count = get_k a i (fun () -> count) (fun next -> loop next
# (count + 1)), the two continuations closures
@unsafe def walk(+i: U32, +count: U32, a: Array<Maybe<&2, U32>>) -> Array<Maybe<&2, U32>> & U32:
  get_k(Array<Maybe<&2, U32>> & U32, a, i, a => (a, count),
    a => +next => walk(next, (count + 1 : U32), a))

def start(a: Array<Maybe<&2, U32>>) -> Array<Maybe<&2, U32>> & U32:
  walk(0, 0, a)

# c walks; r holds the array and the last walk's length (0 before the first)
def runs.at(c: Nat, +total: U32, r: Array<Maybe<&2, U32>> & U32) -> Array<Maybe<&2, U32>> & U32:
  match c:
    case 0n:
      (a, +n) = r
      (a, (total + n : U32))
    case 1n+p:
      (a, +n) = r
      runs.at(p, (total + n : U32), start(a))

def report.last(+total: U32, r: Array<Maybe<&2, U32>> & U32) -> String:
  (_, +n) = r
  "size " ++ U32.show(SIZE()) ++ "\nlength " ++ U32.show(n) ++ "\ntotal " ++ U32.show(total)

def report(r: Array<Maybe<&2, U32>> & U32) -> String:
  (a, +total) = r
  report.last(total, start(a))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(1500n, List.length(&1, String, args))
    IO.print(report(runs.at(r, 0, (prepare(), 0))))
