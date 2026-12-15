# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's bitonic (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/bitonic/bitonic.c, from MiBench); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports is under the MIT licence
# (LICENSES/tacle-bitonic-MIT, kept in tacle/reference/bitonic/).
#
# bitonic: bitonic sort of 32 C ints, RUNS times, with the recursive sorting
# network of bitonic.c: bitonic_sort sorts the two halves in opposite
# directions and calls bitonic_merge, which compares-and-swaps each element of
# the first half with its partner in the second and merges both halves. Run k
# sorts 32 + k, 31 + k, .., 1 + k (TACLeBench's input, 32 .. 1, shifted by k),
# so every run does the same swaps. The array is an Array<U32> holding the C
# ints in two's complement, compared as signed. Prints the run count and a hash
# of every sorted array, h = h * 31 + value. RUNS is 2,000,000 times the number
# of command-line words (1 with no arguments).

import Base

# a > b as C ints (two's complement in a U32)
def I32.is_gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

# bitonic_compare: swap a[i] and a[j] if dir == (a[i] > a[j]); dir is
# ASCENDING (1) as True, DESCENDING (0) as False
def compare.swap(swap: Bool, +i: U32, +j: U32, +x: U32, +y: U32, a: Array<U32>) -> Array<U32>:
  match swap:
    case True{}:
      a[i] <- y
      a[j] <- x
      a
    case False{}:
      a

def compare.y(+i: U32, +j: U32, +dir: Bool, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +y) = r
  compare.swap(Bool.not(Bool.xor(dir, I32.is_gt(x, y))), i, j, x, y, a)

def compare.x(+i: U32, +j: U32, +dir: Bool, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  compare.y(i, j, dir, x, a[j])

def compare(+i: U32, +j: U32, +dir: Bool, a: Array<U32>) -> Array<U32>:
  compare.x(i, j, dir, a[i])

# for (i = lo; i < lo + k; i++) compare(i, i + k, dir)
@unsafe def merge.loop(c: Nat, +i: U32, +lim: U32, +k: U32, +dir: Bool, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      merge.at(p, i, lim, k, dir, U32.is_lt(i, lim), a)

@unsafe def merge.at(p: Nat, +i: U32, +lim: U32, +k: U32, +dir: Bool, go: Bool, a: Array<U32>) -> Array<U32>:
  match go:
    case False{}:
      a
    case True{}:
      merge.loop(p, (i + 1 : U32), lim, k, dir, compare(i, (i + k : U32), dir, a))

# if (k > 1) { merge(lo, k, dir); merge(lo + k, k, dir); }
@unsafe def merge.rec(+lo: U32, +k: U32, +dir: Bool, more: Bool, a: Array<U32>) -> Array<U32>:
  match more:
    case True{}:
      merge((lo + k : U32), k, dir, merge(lo, k, dir, a))
    case False{}:
      a

# bitonic_merge(lo, cnt, dir), k = cnt / 2; the loop runs at most 16 times
@unsafe def merge(+lo: U32, +cnt: U32, +dir: Bool, a: Array<U32>) -> Array<U32>:
  +k = (cnt / 2 : U32)
  merge.rec(lo, k, dir, U32.is_gt(k, 1), merge.loop(16n, lo, (lo + k : U32), k, dir, a))

# if (cnt > 1) { sort(lo, k, ASCENDING); sort(lo + k, k, DESCENDING); }
@unsafe def sort.rec(+lo: U32, +k: U32, more: Bool, a: Array<U32>) -> Array<U32>:
  match more:
    case True{}:
      sort((lo + k : U32), k, False{}, sort(lo, k, True{}, a))
    case False{}:
      a

# bitonic_sort(lo, cnt, dir), k = cnt / 2, then bitonic_merge(lo, cnt, dir)
@unsafe def sort(+lo: U32, +cnt: U32, +dir: Bool, a: Array<U32>) -> Array<U32>:
  +k = (cnt / 2 : U32)
  merge(lo, cnt, dir, sort.rec(lo, k, U32.is_gt(cnt, 1), a))

# bitonic_init, shifted by run k: a[i] = 32 - i + k
def init(c: Nat, +i: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      init(p, (i + 1 : U32), k, a[i] <- (32 - i + k : U32))

# h = h * 31 + value over the 32 values, in order
@unsafe def hash(c: Nat, +i: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, h)
    case 1n+p:
      hash.at(p, i, h, a[i])

@unsafe def hash.at(p: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  hash(p, (i + 1 : U32), (h * 31 + x : U32), a)

@unsafe def runs(n: Nat, +k: U32, +h: U32, a: Array<U32>) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, hash(32n, 0, h, sort(0, 32, True{}, init(32n, 0, k, a))))

@unsafe def runs.at(n: Nat, +k: U32, r: Array<U32> & U32) -> U32:
  (a, +h) = r
  runs(n, (k + 1 : U32), h, a)

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, Array.new(U32, 5n, 0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(2000000n, List.length(&1, String, args))))
