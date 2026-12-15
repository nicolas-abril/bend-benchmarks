# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's nullable_array benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/nullable_array: option_array.ml
# and benchmark.ml), its "sum 0.30" group on option_array; deviations in
# operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# nullable_array: an array of 100,000 optional values, Some i at 30,000 slots
# i drawn at random (a Fisher-Yates shuffle of the indices, its first 30,000),
# None elsewhere; sum the Somes' values RUNS times, the array walked in order
# and each slot matched (operf-micro's iteri_sparse with sum's function).
# Prints the size, the number of Somes, one sum and the total of all sums
# (mod 2^32). RUNS is 16,000 times the number of command-line words. The
# Somes fall at random, so whether a slot is None or Some has no pattern.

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

# Option_array.set a i i for the first n indices of the permutation
@unsafe def select.put(c: Nat, +j: U32, o: Array<Maybe<&2, U32>>, r: Array<U32> & U32) ->
  Array<Maybe<&2, U32>>:
  (idx, +i) = r
  select(c, (j + 1 : U32), idx, Array.set(Maybe<&2, U32>, o, i, Some{i}))

@unsafe def select(c: Nat, +j: U32, idx: Array<U32>, o: Array<Maybe<&2, U32>>) -> Array<Maybe<&2, U32>>:
  match c:
    case 0n:
      o
    case 1n+p:
      select.put(p, j, o, Array.get(U32, idx, j))

# operf-micro's option_array iteri_sparse with sum's f: r := v + r for every
# Some v
def add(m: Maybe<&2, U32>, +acc: U32) -> U32:
  match m:
    case None{}:
      acc
    case Some{v}:
      (v + acc : U32)

@unsafe def sum.at(c: Nat, +i: U32, +acc: U32, r: Array<Maybe<&2, U32>> & Maybe<&2, U32>) ->
  Array<Maybe<&2, U32>> & U32:
  (a, m) = r
  sum(c, (i + 1 : U32), add(m, acc), a)

@unsafe def sum(c: Nat, +i: U32, +acc: U32, a: Array<Maybe<&2, U32>>) -> Array<Maybe<&2, U32>> & U32:
  match c:
    case 0n:
      (a, acc)
    case 1n+p:
      sum.at(p, i, acc, Array.get(Maybe<&2, U32>, a, i))

def SIZE() -> U32:
  100000

def SOMES() -> U32:
  30000

@unsafe def runs.at(c: Nat, +total: U32, r: Array<Maybe<&2, U32>> & U32) -> Array<Maybe<&2, U32>> & U32:
  (a, +s) = r
  runs(c, (total + s : U32), a)

# sum the array c times; returns the array and the total of the sums
@unsafe def runs(c: Nat, +total: U32, a: Array<Maybe<&2, U32>>) -> Array<Maybe<&2, U32>> & U32:
  match c:
    case 0n:
      (a, total)
    case 1n+p:
      runs.at(p, total, sum(U32.to_nat(SIZE()), 0, 0, a))

def report.last(+total: U32, r: Array<Maybe<&2, U32>> & U32) -> String:
  (_, +s) = r
  "size " ++ U32.show(SIZE()) ++ "\nsomes " ++ U32.show(SOMES()) ++ "\nsum " ++ U32.show(s)
    ++ "\ntotal " ++ U32.show(total)

def report(r: Array<Maybe<&2, U32>> & U32) -> String:
  (a, +total) = r
  report.last(total, sum(U32.to_nat(SIZE()), 0, 0, a))

def prepare() -> Array<Maybe<&2, U32>>:
  idx = perm(U32.to_nat(SIZE()), 0, SIZE(), SIZE(), iota(U32.to_nat(SIZE()), 0, Array.new(U32, 17n, 0)))
  select(U32.to_nat(SOMES()), 0, idx, Array.new(Maybe<&2, U32>, 17n, None{}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(16000n, List.length(&1, String, args))
    IO.print(report(runs(r, 0, prepare())))
