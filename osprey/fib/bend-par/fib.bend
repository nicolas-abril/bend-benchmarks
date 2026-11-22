# Origin: korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/bend-par/fib/fib.bend
# Licence: MIT (LICENSES/koru-benchmarks-MIT)
# A Bend port written by the koru-benchmarks authors (for bend 2.0.5).
# Copied unchanged apart from this header.

# fib — bend-par variant: `a b = fib(p) fib(pp)` forks both recursive
# calls (balanced-fork contract). Same algorithm, oracle unchanged.

import Base

def fib(+n: Nat) -> Nat:
  match n:
    case 0n:
      0n
    case 1n+p:
      match p:
        case 0n:
          1n
        case 1n+pp:
          a b = fib(p) fib(pp)
          Nat.add(a, b)

def main() -> IO(Unit):
  r = fib(35n)
  IO.print(Nat.show(r))
