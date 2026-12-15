# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's list benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/list/benchmark.ml), its
# "fold_left add_float" group, fold_left (fold_left_while and fold_left_while_exn are the same Bend code); deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# fold_left add_float: fold_left (fun acc i -> acc +. float i) 0. over
# [0; ..; n], n = 1,000,000, in F32 (OCaml's float is a double: the sum
# differs, see operf-micro/README.md), RUNS times, RUNS = 1,500 times the
# number of command-line words (1 with no arguments), each fold starting
# from the previous one's result; the input is made once and shared. Prints
# the size, the runs, one fold from 0 and the last total.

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

def add_float(acc: F32, i: U32) -> F32:
  (acc + U32.to_f32(i) : F32)

# fold_left f acc (h :: t) = fold_left f (f acc h) t
def fold_left(~f: F32 -> U32 -> F32, l: List<&2, U32>, +acc: F32) -> F32:
  match l:
    case Nil{}:
      acc
    case Con{h, t}:
      fold_left(~f, t, f(acc, h))

# each fold starts from the previous one's result
def runs(c: Nat, +l: List<&2, U32>, +total: F32) -> F32:
  match c:
    case 0n:
      total
    case 1n+p:
      runs(p, l, fold_left(~add_float, l, total))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(1500n, List.length(&1, String, args))
    +l : List<&2, U32> = interval(N())
    IO.print("size " ++ U32.show(N()) ++ "\nruns " ++ Nat.show(r) ++ "\nresult " ++ F32.show(fold_left(~add_float, l, 0.0))
      ++ "\ntotal " ++ F32.show(runs(r, l, 0.0)))

