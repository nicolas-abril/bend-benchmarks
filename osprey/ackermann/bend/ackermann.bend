# Origin: korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/bend/ackermann/ackermann.bend
# Licence: MIT (LICENSES/koru-benchmarks-MIT)
# A Bend port written by the koru-benchmarks authors (for bend 2.0.5).
# Copied unchanged apart from this header.

# ackermann — Ackermann-Péter ack(3,10). Faithful port of
# reference/cases/ackermann (oracle 8189). Checks clean: the
# termination rule (args unchanged until one shrinks, rest free)
# accepts ack(mp, r) because mp shrinks first.

import Base

def ack(+m: Nat, +n: Nat) -> Nat:
  match m:
    case 0n:
      Nat.add(n, 1n)
    case 1n+mp:
      match n:
        case 0n:
          ack(mp, 1n)
        case 1n+np:
          r = ack(m, np)
          ack(mp, r)

def main() -> IO(Unit):
  r = ack(3n, 10n)
  IO.print(Nat.show(r))
