# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's fibonnaci benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/fibonnaci/benchmark.ml);
# deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# fib: the doubly recursive Fibonacci, fib n = if n < 2 then 1 else
# fib (n-1) + fib (n-2), on U32 (OCaml's int; fib 40 = 165,580,141 fits).
# Run k computes fib (40 - k mod 2) (so no run repeats the one before), for
# k = 0 .. RUNS - 1, RUNS = 5 times the number of command-line words (1 with
# no arguments); prints n, the runs and the total of the results (mod 2^32).

import Base

@unsafe def fib.if(+n: U32, small: Bool) -> U32:
  match small:
    case True{}:
      1
    case False{}:
      (fib((n - 1 : U32)) + fib((n - 2 : U32)) : U32)

@unsafe def fib(+n: U32) -> U32:
  fib.if(n, (n < 2 : U32))

def N() -> U32:
  40

def runs(c: Nat, +k: U32, +total: U32) -> U32:
  match c:
    case 0n:
      total
    case 1n+p:
      runs(p, (k + 1 : U32), (total + fib((N() - k % 2 : U32)) : U32))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(5n, List.length(&1, String, args))
    IO.print("fib " ++ U32.show(N()) ++ "\nruns " ++ Nat.show(r) ++ "\ntotal "
      ++ U32.show(runs(r, 0, 0)))
