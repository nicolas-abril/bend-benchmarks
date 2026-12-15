# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's binarysearch (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/binarysearch/binarysearch.c, MRTC's bs); deviations in
# tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified, and
# re-distributed freely, but the SNU-RT Benchmark Suite must be acknowledged"
# (its header, kept in tacle/reference/binarysearch/binarysearch.c): it is
# derived from the SNU-RT Benchmark Suite for Worst Case Timing Analysis by
# Sung-Soo Lim.
#
# binarysearch: binary search for a key among 15 (key, value) records, RUNS
# times. The records are TACLeBench's, made once by its generator (seed =
# (seed * 133 + 81) % 8095 from 0, a key then a value per record), and are
# not sorted, as in the C. Run k searches for (8 + k) % 8095 (TACLeBench
# searches 8), so some runs find their key. The records are an Array<U32>,
# record i's key at slot 2i and value at 2i + 1. Prints the run count and a
# hash of every run's result (the value found, or -1), h = h * 31 + result.
# RUNS is 320,000,000 times the number of command-line words (1 with no
# arguments).

import Base

# a <= b and a > b as C ints (two's complement in a U32)
def I32.is_le(+a: U32, +b: U32) -> Bool:
  U32.is_le(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

def I32.is_gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

# binarysearch_randomInteger: the next seed (it stays in 0 .. 8094)
def rand(+s: U32) -> U32:
  ((s * 133 + 81) % 8095 : U32)

# binarysearch_init: record i's key, then its value, from the generator
def init(c: Nat, +i: U32, +s: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      +key = rand(s)
      +value = rand(key)
      a[(2 * i : U32)] <- key
      a[(2 * i + 1 : U32)] <- value
      init(p, (i + 1 : U32), value, a)

# binarysearch_binary_search: while (low <= up), at most 4 times for 15
# records (the fuel, 16, is never reached)
@unsafe def search(c: Nat, +x: U32, +low: U32, +up: U32, +fvalue: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, fvalue)
    case 1n+p:
      search.at(p, x, low, up, fvalue, I32.is_le(low, up), a)

# mid = (low + up) >> 1, low + up >= 0 here
@unsafe def search.at(p: Nat, +x: U32, +low: U32, +up: U32, +fvalue: U32, go: Bool, a: Array<U32>) -> Array<U32> & U32:
  match go:
    case False{}:
      (a, fvalue)
    case True{}:
      +mid = U32.shrn((low + up : U32), 1n)
      search.key(p, x, low, up, fvalue, mid, a[(2 * mid : U32)])

@unsafe def search.key(p: Nat, +x: U32, +low: U32, +up: U32, +fvalue: U32, +mid: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +key) = r
  search.eq(p, x, low, up, fvalue, mid, key, U32.is_eq(key, x), a)

@unsafe def search.eq(p: Nat, +x: U32, +low: U32, +up: U32, +fvalue: U32, +mid: U32, +key: U32, eq: Bool, a: Array<U32>) -> Array<U32> & U32:
  match eq:
    case True{}:
      search.found(p, x, low, a[(2 * mid + 1 : U32)])
    case False{}:
      search.gt(p, x, low, up, fvalue, mid, I32.is_gt(key, x), a)

# found: up = low - 1; fvalue = the record's value
@unsafe def search.found(p: Nat, +x: U32, +low: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +value) = r
  search(p, x, low, (low - 1 : U32), value, a)

@unsafe def search.gt(p: Nat, +x: U32, +low: U32, +up: U32, +fvalue: U32, +mid: U32, gt: Bool, a: Array<U32>) -> Array<U32> & U32:
  match gt:
    case True{}:
      search(p, x, low, (mid - 1 : U32), fvalue, a)
    case False{}:
      search(p, x, (mid + 1 : U32), up, fvalue, a)

@unsafe def runs(n: Nat, +k: U32, +h: U32, a: Array<U32>) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, h, search(16n, ((8 + k) % 8095 : U32), 0, 14, 4294967295, a))

@unsafe def runs.at(n: Nat, +k: U32, +h: U32, r: Array<U32> & U32) -> U32:
  (a, +x) = r
  runs(n, (k + 1 : U32), (h * 31 + x : U32), a)

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, init(15n, 0, 0, Array.new(U32, 5n, 0))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(320000000n, List.length(&1, String, args))))
