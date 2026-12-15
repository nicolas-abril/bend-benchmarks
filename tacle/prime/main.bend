# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's prime (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/prime/prime.c, MRTC's prime); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified, and
# re-distributed freely" (its header, kept in tacle/reference/prime/prime.c).
#
# prime: trial-division primality test of two unsigned ints, RUNS times. Run k
# draws x and y from TACLeBench's generator (seed = (seed * 133 + 81) % 8095)
# seeded with k % 8095 (TACLeBench seeds it with 0), swaps them and computes
# !(!prime(x) && !prime(y)), testing y only if x is not prime, as the C does.
# prime(n) is n == 2 for even n, else divides n by 3, 5, 7, .. while i * i <= n,
# returning at the first divisor. Prints the run count and a hash of every
# run's result (0 or 1), h = h * 31 + result. RUNS is 90,000,000 times the
# number of command-line words (1 with no arguments).

import Base

# prime_randomInteger: the next seed (it stays in 0 .. 8094)
def rand(+s: U32) -> U32:
  ((s * 133 + 81) % 8095 : U32)

# prime_divides(n, m): m % n == 0
def divides(+n: U32, +m: U32) -> Bool:
  U32.is_eq((m % n : U32), 0)

# prime_even(n)
def even(+n: U32) -> Bool:
  divides(2, n)

# for (i = 3; i * i <= n; i += 2) if (prime_divides(i, n)) return 0; at most
# 44 times for n < 8095 (the fuel, 64, is never reached); then n > 1
@unsafe def odd(c: Nat, +i: U32, +n: U32) -> Bool:
  match c:
    case 0n:
      U32.is_gt(n, 1)
    case 1n+p:
      odd.at(p, i, n, U32.is_le((i * i : U32), n))

@unsafe def odd.at(p: Nat, +i: U32, +n: U32, go: Bool) -> Bool:
  match go:
    case False{}:
      U32.is_gt(n, 1)
    case True{}:
      odd.div(p, i, n, divides(i, n))

@unsafe def odd.div(p: Nat, +i: U32, +n: U32, d: Bool) -> Bool:
  match d:
    case True{}:
      False{}
    case False{}:
      odd(p, (i + 2 : U32), n)

# prime_prime(n): if (prime_even(n)) return n == 2; then the loop
@unsafe def is_prime(+n: U32) -> Bool:
  is_prime.at(n, even(n))

@unsafe def is_prime.at(+n: U32, ev: Bool) -> Bool:
  match ev:
    case True{}:
      U32.is_eq(n, 2)
    case False{}:
      odd(64n, 3, n)

# !(!prime(x) && !prime(y)): prime(y) only if x is not prime
@unsafe def either(px: Bool, +y: U32) -> Bool:
  match px:
    case True{}:
      True{}
    case False{}:
      is_prime(y)

# prime_init with the seed at s, then prime_main: x and y swapped
@unsafe def test(+s: U32) -> Bool:
  +x = rand(s)
  +y = rand(x)
  either(is_prime(y), x)

@unsafe def runs(n: Nat, +k: U32, +h: U32) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs(p, (k + 1 : U32), (h * 31 + Bool.to_u32(test((k % 8095 : U32))) : U32))

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(90000000n, List.length(&1, String, args))))
