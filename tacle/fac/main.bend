# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's fac (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/fac/fac.c, MRTC's fac); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports is in the public domain
# (its header, kept in tacle/reference/fac/fac.c).
#
# fac: the sum of the factorials of 0 .. n, n = 5, each computed by the
# recursion fac(n) = n * fac(n - 1), RUNS times. Run k's recursion ends in
# fac(0) = 1 + k % 1024 (TACLeBench's ends in 1; run 0 is TACLeBench's), so
# its sum is 154 (1 + k % 1024) and nothing is the same from one run to the
# next. Values are C ints (two's complement in a U32; none overflows).
# Prints the run count and a hash of every run's sum, h = h * 31 + sum. RUNS
# is 70,000,000 times the number of command-line words (1 with no
# arguments).

import Base

# fac_fac(n): if (n == 0) return the base; else return n * fac_fac(n - 1)
@unsafe def fac(+n: U32, +base: U32) -> U32:
  fac.at(n, base, U32.is_eq(n, 0))

@unsafe def fac.at(+n: U32, +base: U32, zero: Bool) -> U32:
  match zero:
    case True{}:
      base
    case False{}:
      (n * fac((n - 1 : U32), base) : U32)

# fac_main: for (i = 0; i <= fac_n; i++) fac_s += fac_fac(i); 6 times for
# fac_n = 5 (the fuel)
@unsafe def sum(c: Nat, +i: U32, +n: U32, +base: U32, +s: U32) -> U32:
  match c:
    case 0n:
      s
    case 1n+p:
      sum.at(p, i, n, base, s, U32.is_le(i, n))

@unsafe def sum.at(p: Nat, +i: U32, +n: U32, +base: U32, +s: U32, go: Bool) -> U32:
  match go:
    case False{}:
      s
    case True{}:
      sum(p, (i + 1 : U32), n, base, (s + fac(i, base) : U32))

@unsafe def runs(c: Nat, +k: U32, +n: U32, +h: U32) -> U32:
  match c:
    case 0n:
      h
    case 1n+p:
      runs(p, (k + 1 : U32), n, (h * 31 + sum(6n, 0, n, (U32.and(k, 1023) + 1 : U32), 0) : U32))

def run(+r: Nat) -> String:
  "runs " ++ Nat.show(r) ++ " hash " ++ U32.show(runs(r, 0, 5, 0))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(70000000n, List.length(&1, String, args))))
