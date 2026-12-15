# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's recursion (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/recursion/recursion.c, MRTC's recursion); deviations in
# tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified, and
# re-distributed freely" (its header, kept in
# tacle/reference/recursion/recursion.c).
#
# recursion: the doubly recursive Fibonacci fib(i) = fib(i - 1) + fib(i - 2)
# of 10 (177 calls), RUNS times. Run k's recursion ends in fib(0) = fib(1) =
# 1 + k % 1024 (TACLeBench's ends in 1; run 0 is TACLeBench's), so its result
# is 89 (1 + k % 1024) and nothing is the same from one run to the next.
# Values are C ints (two's complement in a U32; none overflows). Prints the
# run count and a hash of every run's result, h = h * 31 + result. RUNS is
# 7,000,000 times the number of command-line words (1 with no arguments).

import Base

# recursion_fib(i): if (i == 0) return the base; if (i == 1) return the base;
# return fib(i - 1) + fib(i - 2)
@unsafe def fib(+i: U32, +base: U32) -> U32:
  fib.zero(i, base, U32.is_eq(i, 0))

@unsafe def fib.zero(+i: U32, +base: U32, zero: Bool) -> U32:
  match zero:
    case True{}:
      base
    case False{}:
      fib.one(i, base, U32.is_eq(i, 1))

@unsafe def fib.one(+i: U32, +base: U32, one: Bool) -> U32:
  match one:
    case True{}:
      base
    case False{}:
      (fib((i - 1 : U32), base) + fib((i - 2 : U32), base) : U32)

@unsafe def runs(c: Nat, +k: U32, +input: U32, +h: U32) -> U32:
  match c:
    case 0n:
      h
    case 1n+p:
      runs(p, (k + 1 : U32), input, (h * 31 + fib(input, (U32.and(k, 1023) + 1 : U32)) : U32))

def run(+r: Nat) -> String:
  "runs " ++ Nat.show(r) ++ " hash " ++ U32.show(runs(r, 0, 10, 0))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(7000000n, List.length(&1, String, args))))
