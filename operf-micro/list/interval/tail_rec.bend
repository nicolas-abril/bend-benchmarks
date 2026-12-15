# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's list benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/list/benchmark.ml), its
# "interval" group, interval_tail_rec (interval_tail_rec_with_closure is the same Bend code); deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# interval tail_rec: builds the list [k; k + 1; ..; k + n] with
# interval_tail_rec, which conses from k + n down to k onto an accumulator,
# n = 1,000,000, for k = 0 .. RUNS - 1, RUNS = 250 times the number of
# command-line words (1 with no arguments); each list is dropped after its
# head is read. Prints the size, the runs, the length and sum of [0; ..; n]
# and the total of the heads.

import Base

def N() -> U32:
  1000000

# interval_tail_rec 0 n: aux acc i j = if i <= j then aux (j :: acc) i (j-1)
# else acc, for the c = n + 1 values j = n, n - 1, .., 0
def interval.tail(c: Nat, +j: U32, acc: List<&2, U32>) -> List<&2, U32>:
  match c:
    case 0n:
      acc
    case 1n+p:
      interval.tail(p, (j - 1 : U32), j <> acc)

def interval(+n: U32) -> List<&2, U32>:
  interval.tail(U32.to_nat((n + 1 : U32)), n, Nil{})

# interval_tail_rec k (k + n)
def interval.from(+k: U32, +n: U32) -> List<&2, U32>:
  interval.tail(U32.to_nat((n + 1 : U32)), (k + n : U32), Nil{})

def head(l: List<&2, U32>) -> U32:
  match l:
    case Nil{}:
      0
    case Con{h, t}:
      h

# the length and the sum (mod 2^32) of a list
def check(l: List<&2, U32>, +k: U32, +s: U32) -> String:
  match l:
    case Nil{}:
      "length " ++ U32.show(k) ++ "\nsum " ++ U32.show(s)
    case Con{h, t}:
      check(t, (k + 1 : U32), (s + h : U32))

# run k builds [k; ..; k + n] (so no run repeats another)
def runs(c: Nat, +n: U32, +k: U32, +total: U32) -> U32:
  match c:
    case 0n:
      total
    case 1n+p:
      runs(p, n, (k + 1 : U32), (total + head(interval.from(k, n)) : U32))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(250n, List.length(&1, String, args))
    IO.print("size " ++ U32.show(N()) ++ "\nruns " ++ Nat.show(r) ++ "\n" ++ check(interval(N()), 0, 0)
      ++ "\nheads " ++ U32.show(runs(r, N(), 0, 0)))
