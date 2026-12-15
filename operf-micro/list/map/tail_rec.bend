# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's list benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/list/benchmark.ml), its
# "map succ" group, map_tail_rec; deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# map succ tail_rec: map_tail_rec succ over [0; ..; n], n = 1,000,000: an
# accumulator loop that builds the mapped list reversed, then list_rev, RUNS
# times, RUNS = 250 times the number of command-line words (1 with no
# arguments); each run takes the previous run's result, the first
# [0; ..; n]. Prints the size, the runs, the length and sum of the last
# result and the total of the inputs' heads
# (each input is read after its run, so it stays shared during it).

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

def succ(x: U32) -> U32:
  (x + 1 : U32)

# list_rev: aux acc (h :: t) = aux (h :: acc) t
def list_rev(l: List<&2, U32>, acc: List<&2, U32>) -> List<&2, U32>:
  match l:
    case Nil{}:
      acc
    case Con{h, t}:
      list_rev(t, h <> acc)

# map_tail_rec's aux acc f (h :: t) = aux (f h :: acc) f t
def map_aux(~f: U32 -> U32, l: List<&2, U32>, acc: List<&2, U32>) -> List<&2, U32>:
  match l:
    case Nil{}:
      acc
    case Con{h, t}:
      map_aux(~f, t, f(h) <> acc)

def map_tail_rec(~f: U32 -> U32, l: List<&2, U32>) -> List<&2, U32>:
  list_rev(map_aux(~f, l, Nil{}), Nil{})

# each run takes the previous run's result (so no run repeats another); the
# input's head is read after the run, so the input is still alive while the
# run reads it (shared, as OCaml's list), and the run makes a new list; the
# last result and the total of the inputs' heads
def runs(c: Nat, +total: U32, +l: List<&2, U32>) -> List<&2, U32> & U32:
  match c:
    case 0n:
      (l, total)
    case 1n+p:
      +l2 = map_tail_rec(~succ, l)
      runs(p, (total + head(l) : U32), l2)

def report(+r: Nat, x: List<&2, U32> & U32) -> String:
  (l, +total) = x
  "size " ++ U32.show(N()) ++ "\nruns " ++ Nat.show(r) ++ "\n" ++ check(l, 0, 0) ++ "\nheads " ++ U32.show(total)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(250n, List.length(&1, String, args))
    IO.print(report(r, runs(r, 0, interval(N()))))
