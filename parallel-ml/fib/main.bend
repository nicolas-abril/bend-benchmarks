# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/fib/fib.sml;
# deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# fib: the n-th Fibonacci number by the doubly recursive definition, n = 42
# times the number of command-line words. Above the grain (n > 20) the two
# recursive calls run in parallel (ForkJoin.par); at or below it, sfib is
# sequential. Prints N, the result, and fib.sml's hint line (no --check).

import Base

# sfib n = if n <= 1 then n else sfib (n-1) + sfib (n-2)
def sfib(+n: Nat) -> U32:
  match n:
    case 0n:
      0
    case 1n+p:
      match p:
        case 0n:
          1
        case 1n+pp:
          (sfib(p) + sfib(pp) : U32)

# fib n = if n <= grain then sfib n else par (fib (n-1), fib (n-2)); small is n <= grain
def fib(+n: Nat, small: Bool) -> U32:
  match n:
    case 0n:
      0
    case 1n+p:
      match p:
        case 0n:
          1
        case 1n+pp:
          match small:
            case True{}:
              (sfib(p) + sfib(pp) : U32)
            case False{}:
              a b = fib(p, Nat.is_le(p, 20n)) fib(pp, Nat.is_le(pp, 20n))
              (a + b : U32)

def run(+n: Nat) -> String:
  "N " ++ Nat.show(n) ++ "\nresult " ++ U32.show(fib(n, Nat.is_le(n, 20n))) ++ "\ndo --check to check correctness"

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(42n, List.length(&1, String, args))))
