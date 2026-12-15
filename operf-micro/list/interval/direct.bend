# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's list benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/list/benchmark.ml), its
# "interval" group, interval_direct; deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# interval direct: builds the list [k; k + 1; ..; k + n] with
# interval_direct, the non-tail recursion i :: interval_direct (i+1) j,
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

# interval_direct i j = if i <= j then i :: interval_direct (i+1) j else [],
# for the c = j - i + 1 values from i
def interval_direct(c: Nat, +i: U32) -> List<&2, U32>:
  match c:
    case 0n:
      Nil{}
    case 1n+p:
      i <> interval_direct(p, (i + 1 : U32))

# run k builds [k; ..; k + n] (so no run repeats another)
def runs(c: Nat, +n: U32, +k: U32, +total: U32) -> U32:
  match c:
    case 0n:
      total
    case 1n+p:
      runs(p, n, (k + 1 : U32), (total + head(interval_direct(U32.to_nat((n + 1 : U32)), k)) : U32))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(250n, List.length(&1, String, args))
    IO.print("size " ++ U32.show(N()) ++ "\nruns " ++ Nat.show(r) ++ "\n" ++ check(interval_direct(U32.to_nat((N() + 1 : U32)), 0), 0, 0)
      ++ "\nheads " ++ U32.show(runs(r, N(), 0, 0)))
