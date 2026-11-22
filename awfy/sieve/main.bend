# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of smarr/are-we-fast-yet @ f35aed0a61, benchmarks/JavaScript/sieve.js
# (Are We Fast Yet, Sieve); deviations in awfy/README.md.
# Licence: MIT (LICENSES/awfy-MIT, for the program it ports).
#
# Sieve: Eratosthenes' sieve over 5000 flags, counting the primes; AWFY
# verifies 669. The flags are an Array<U32> (1 for true) of 8192 cells, the
# first 5000 used. The outer loop counts down a Nat; the inner `while (k <=
# size)` loop is @unsafe. The harness loop runs benchmark() 6,000 x
# length(IO.args) times.

import Base

# while (k <= size) { flags[k - 1] = false; k += i; }
@unsafe def strike(+k: U32, +i: U32, +size: U32, flags: Array<U32>, go: Bool) -> Array<U32>:
  match go:
    case False{}:
      flags
    case True{}:
      +k2 = U32.add(k, i)
      strike(k2, i, size, flags[U32.sub(k, 1)] <- 0, U32.is_le(k2, size))

# if (flags[i - 1]) { primeCount += 1; strike the multiples of i }
def visit.at(+i: U32, +size: U32, count: U32, flags: Array<U32>, prime: Bool) -> Array<U32> & U32:
  match prime:
    case True{}:
      +k = U32.add(i, i)
      (strike(k, i, size, flags, U32.is_le(k, size)), U32.inc(count))
    case False{}:
      (flags, count)

def visit(+i: U32, +size: U32, count: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match r:
    case (flags, +f):
      visit.at(i, size, count, flags, U32.is_ne(f, 0))

# for (i = 2; i <= size; i += 1), n iterations left
def sieve(n: Nat, +i: U32, +size: U32, st: Array<U32> & U32) -> Array<U32> & U32:
  match n:
    case 0n:
      st
    case 1n+p:
      (flags, count) = st
      sieve(p, U32.inc(i), size, visit(i, size, count, Array.get(U32, flags, U32.sub(i, 1))))

def prime_count(st: Array<U32> & U32) -> U32:
  (flags, count) = st
  count

def benchmark(+size: U32) -> U32:
  prime_count(sieve(U32.to_nat(U32.sub(size, 1)), 2, size, ([1 : U32*8192n], 0)))

def run(n: Nat, +size: U32, r: U32 & Bool) -> U32 & Bool:
  match n:
    case 0n:
      r
    case 1n+p:
      (last, ok) = r
      +x = benchmark(size)
      run(p, size, (x, ok && U32.is_eq(x, 669)))

def report(r: U32 & Bool) -> String:
  (+x, ok) = r
  Bool.pick(String, ok, U32.show(x), "incorrect result: " ++ U32.show(x))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(150000n, List.length(&1, String, args))
    IO.print(report(run(n, 5000, (0, True{}))))
