# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's insertsort (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/insertsort/insertsort.c, MRTC's insertsort); deviations in
# tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified, and
# re-distributed freely, but the SNU-RT Benchmark Suite must be acknowledged"
# (its header, kept in tacle/reference/insertsort/insertsort.c): it is derived
# from the SNU-RT Benchmark Suite for Worst Case Timing Analysis by Sung-Soo
# Lim.
#
# insertsort: insertion sort of 11 unsigned ints, slot 0 a 0 sentinel, RUNS
# times, counting the outer and inner iterations (and their minimum and
# maximum) as insertsort.c does. Run k sorts 0, 11 + k, 10 + k, .., 2 + k
# (TACLeBench's input, 0, 11 .. 2, with all but the sentinel shifted by k), in
# reverse order, so every run does the same 45 swaps. The array is an
# Array<U32>. Prints the run count and a hash of every run's sorted array and
# counters (iters_i, min_i, max_i, iters_a, min_a, max_a), h = h * 31 + value.
# RUNS is 27,000,000 times the number of command-line words (1 with no
# arguments).

import Base

# the counters: iterations of the outer loop and of the last inner loop, and
# the least and most of each
type Cnt is Data:
  Cnt{iters_i: U32, min_i: U32, max_i: U32, iters_a: U32, min_a: U32, max_a: U32}

# while (a[j] < a[j - 1]) { iters_a++; swap a[j], a[j - 1]; j--; }; the
# sentinel stops it after at most 9 times (the fuel, 10, is never reached)
@unsafe def inner(c: Nat, +j: U32, +ia: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, ia)
    case 1n+p:
      inner.x(p, j, ia, a[j])

@unsafe def inner.x(p: Nat, +j: U32, +ia: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  inner.y(p, j, ia, x, a[(j - 1 : U32)])

@unsafe def inner.y(p: Nat, +j: U32, +ia: U32, +x: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +y) = r
  inner.swap(p, j, ia, x, y, U32.is_lt(x, y), a)

@unsafe def inner.swap(p: Nat, +j: U32, +ia: U32, +x: U32, +y: U32, go: Bool, a: Array<U32>) -> Array<U32> & U32:
  match go:
    case False{}:
      (a, ia)
    case True{}:
      a[j] <- y
      a[(j - 1 : U32)] <- x
      inner(p, (j - 1 : U32), (ia + 1 : U32), a)

# while (i <= 10), i from 2: 9 times (the fuel); iters_a is the last inner
# loop's count
@unsafe def outer(c: Nat, +i: U32, +ii: U32, +ia: U32, +mina: U32, +maxa: U32, a: Array<U32>) -> Array<U32> & Cnt:
  match c:
    case 0n:
      (a, Cnt{ii, 100000, 0, ia, mina, maxa})
    case 1n+p:
      outer.at(p, i, (ii + 1 : U32), mina, maxa, inner(10n, i, 0, a))

# if (iters_a < min_a) min_a = iters_a; if (iters_a > max_a) max_a = iters_a
@unsafe def outer.at(p: Nat, +i: U32, +ii: U32, +mina: U32, +maxa: U32, r: Array<U32> & U32) -> Array<U32> & Cnt:
  (a, +ia) = r
  outer(p, (i + 1 : U32), ii, ia, Bool.pick(U32, U32.is_lt(ia, mina), ia, mina), Bool.pick(U32, U32.is_gt(ia, maxa), ia, maxa), a)

# insertsort_main: the outer loop from i = 2 (iters_i = 0, min_a = 100000,
# max_a = 0 from insertsort_init), then min_i and max_i (100000 and 0 from
# insertsort_init) against iters_i
@unsafe def sort(a: Array<U32>) -> Array<U32> & Cnt:
  sort.fin(outer(9n, 2, 0, 0, 100000, 0, a))

def sort.fin(r: Array<U32> & Cnt) -> Array<U32> & Cnt:
  (a, cnt) = r
  Cnt{+ii, +mini, +maxi, +ia, +mina, +maxa} = cnt
  (a, Cnt{ii, Bool.pick(U32, U32.is_lt(ii, mini), ii, mini), Bool.pick(U32, U32.is_gt(ii, maxi), ii, maxi), ia, mina, maxa})

# insertsort_init, shifted by run k: 0, then 11 + k, 10 + k, .., 2 + k
def init(c: Nat, +i: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      init(p, (i + 1 : U32), k, a[i] <- (12 - i + k : U32))

# h = h * 31 + value over the 11 values, in order
@unsafe def hash(c: Nat, +i: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, h)
    case 1n+p:
      hash.at(p, i, h, a[i])

@unsafe def hash.at(p: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  hash(p, (i + 1 : U32), (h * 31 + x : U32), a)

# then the counters
def hash.cnt(+h: U32, cnt: Cnt) -> U32:
  Cnt{+ii, +mini, +maxi, +ia, +mina, +maxa} = cnt
  ((((((h * 31 + ii) * 31 + mini) * 31 + maxi) * 31 + ia) * 31 + mina) * 31 + maxa : U32)

@unsafe def runs(n: Nat, +k: U32, +h: U32, a: Array<U32>) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.sorted(p, k, h, sort(init(10n, 1, k, a[0] <- 0)))

@unsafe def runs.sorted(n: Nat, +k: U32, +h: U32, r: Array<U32> & Cnt) -> U32:
  (a, cnt) = r
  runs.at(n, k, cnt, hash(11n, 0, h, a))

@unsafe def runs.at(n: Nat, +k: U32, cnt: Cnt, r: Array<U32> & U32) -> U32:
  (a, +h) = r
  runs(n, (k + 1 : U32), hash.cnt(h, cnt), a)

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, Array.new(U32, 4n, 0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(27000000n, List.length(&1, String, args))))
