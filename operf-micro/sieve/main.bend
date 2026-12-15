# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's sieve benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/sieve/sieve.ml, from OCaml's
# test suite); deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/this-repo-MIT); the program it ports is INRIA's,
# under the Q Public License 1.0 (LICENSES/ocaml-QPL-1.0).
#
# sieve: Eratosthenes' sieve on lists, as sieve.ml: interval 2 max, then
# filter_again keeps the head n and removes its multiples from the rest
# (filter, a non-tail recursion) until n * n > max. Run k sieves to max =
# 50,000 + k (50,000 is the benchmark's test size; so no run repeats
# another), for k = 0 .. RUNS - 1, RUNS = 1,200 times the number of
# command-line words (1 with no arguments). Prints max, the runs, the number
# of primes to 50,000, their sum, the last one, and the total of the counts.

import Base

# interval min max = if min > max then [] else min :: interval (min + 1) max,
# for the c = max - min + 1 values from i
def interval(c: Nat, +i: U32) -> List<&2, U32>:
  match c:
    case 0n:
      Nil{}
    case 1n+p:
      i <> interval(p, (i + 1 : U32))

def filter.if(+h: U32, t: List<&2, U32>, keep: Bool) -> List<&2, U32>:
  match keep:
    case True{}:
      h <> t
    case False{}:
      t

# filter p (a :: r) = if p a then a :: filter p r else filter p r; the
# predicate's captured n is passed as an argument (a template is closed)
def filter(~p: U32 -> U32 -> Bool, +n: U32, l: List<&2, U32>) -> List<&2, U32>:
  match l:
    case Nil{}:
      Nil{}
    case Con{+a, r}:
      filter.if(a, filter(~p, n, r), p(n, a))

# remove_multiples_of n = filter (fun m -> m mod n <> 0)
def not_multiple(n: U32, m: U32) -> Bool:
  U32.is_ne((m % n : U32), 0)

@unsafe def again.if(+max: U32, +n: U32, r: List<&2, U32>, done: Bool) -> List<&2, U32>:
  match done:
    case True{}:
      n <> r
    case False{}:
      n <> again(max, filter(~not_multiple, n, r))

# filter_again (n :: r as l) = if n * n > max then l else
# n :: filter_again (remove_multiples_of n r)
@unsafe def again(+max: U32, l: List<&2, U32>) -> List<&2, U32>:
  match l:
    case Nil{}:
      Nil{}
    case Con{+n, r}:
      again.if(max, n, r, (n * n > max : U32))

def sieve(+max: U32) -> List<&2, U32>:
  again(max, interval(U32.to_nat((max - 1 : U32)), 2))

def MAX() -> U32:
  50000

def count(l: List<&2, U32>, +k: U32) -> U32:
  match l:
    case Nil{}:
      k
    case Con{h, t}:
      count(t, (k + 1 : U32))

# the number of primes, their sum (mod 2^32) and the last one
def check(l: List<&2, U32>, +k: U32, +s: U32, +last: U32) -> String:
  match l:
    case Nil{}:
      "primes " ++ U32.show(k) ++ "\nsum " ++ U32.show(s) ++ "\nlast " ++ U32.show(last)
    case Con{+h, t}:
      check(t, (k + 1 : U32), (s + h : U32), h)

def runs(c: Nat, +k: U32, +total: U32) -> U32:
  match c:
    case 0n:
      total
    case 1n+p:
      runs(p, (k + 1 : U32), (total + count(sieve((MAX() + k : U32)), 0) : U32))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(1200n, List.length(&1, String, args))
    IO.print("max " ++ U32.show(MAX()) ++ "\nruns " ++ Nat.show(r) ++ "\n"
      ++ check(sieve(MAX()), 0, 0, 0) ++ "\ncounts " ++ U32.show(runs(r, 0, 0)))
