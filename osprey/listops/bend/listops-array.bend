# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of Nimblesite/osprey @ 79989f2131, benchmarks/listops (reference/listops.c,
# .rs, .ml), in the shape of its C, Rust and OCaml references; deviations in osprey/ORIGIN.md.
# Licence: MIT (LICENSES/osprey-MIT, for the program it ports).
#
# listops on an array: eight rounds (seed 1, the references' mode 0); round t fills
# the C's `int64_t xs[4000]` (Rust: a Vec, OCaml: Array.init), here an Array<Nat> of
# 4096 cells, the first 4000 used, with hash_at(s, i) % 1000 at i, then walks it
# once, summing the values and counting those below 500, and adds both to acc
# modulo 1000000007. The array is made once and refilled each round (the C's
# stack array). Osprey's own reference (listops.osp) and the Haskell build a
# persistent list instead: that is `listops.bend` beside this file.

import Base

def r1(x: Nat) -> Nat:
  Nat.mod(Nat.mul(x, 16807n), 2147483647n)

def hash_at(+s: Nat, +i: Nat) -> Nat:
  r1(r1(Nat.add(s, i)))

# for (i = 0; i < N; i++) xs[i] = hash_at(s, i) % 1000, n cells left
def fill(n: Nat, +i: U32, +s: Nat, xs: Array<Nat>) -> Array<Nat>:
  match n:
    case 0n:
      xs
    case 1n+p:
      fill(p, U32.inc(i), s, Array.set(Nat, xs, i, Nat.mod(hash_at(s, U32.to_nat(i)), 1000n)))

def scan.at(sum: Nat, below: Nat, r: Array<Nat> & Nat) -> Array<Nat> & Nat & Nat:
  (xs, +x) = r
  (xs, Nat.add(sum, x), Nat.add(below, Bool.pick(Nat, Nat.is_lt(x, 500n), 1n, 0n)))

# for (i = 0; i < N; i++) { sum += xs[i]; if (xs[i] < 500) below++; }, n cells left
def scan(n: Nat, +i: U32, st: Array<Nat> & Nat & Nat) -> Array<Nat> & Nat & Nat:
  match n:
    case 0n:
      st
    case 1n+p:
      (xs, sum, below) = st
      scan(p, U32.inc(i), scan.at(sum, below, Array.get(Nat, xs, i)))

# acc = (acc + sum + below) % BIG_MOD
def round.add(acc: Nat, r: Array<Nat> & Nat & Nat) -> Array<Nat> & Nat:
  (xs, sum, below) = r
  (xs, Nat.mod(Nat.add(Nat.add(acc, sum), below), 1000000007n))

# for (t = 0; t < 8; t++), k rounds left
def rounds(k: Nat, +t: Nat, +seed: Nat, st: Array<Nat> & Nat) -> Nat:
  match k:
    case 0n:
      (xs, acc) = st
      acc
    case 1n+p:
      (xs, acc) = st
      +s = Nat.add(seed, Nat.mul(t, 131n))
      rounds(p, Nat.add(t, 1n), seed, round.add(acc, scan(4000n, 0, (fill(4000n, 0, s, xs), 0n, 0n))))

def main() -> IO(Unit):
  IO.print(Nat.show(rounds(8n, 0n, 1n, (Array.new(Nat, 12n, 0n), 0n))))
