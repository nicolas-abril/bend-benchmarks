# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's countnegative (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/countnegative/countnegative.c, MRTC's cnt); deviations in
# tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified, and
# re-distributed freely" (its header, kept in
# tacle/reference/countnegative/countnegative.c).
#
# countnegative: sum and count the non-negative and the negative entries of a
# 20 x 20 matrix of C ints, RUNS times. The matrix is TACLeBench's, made once
# by its generator (seed = (seed * 133 + 81) % 8095 from 0, row by row, all in
# 0 .. 8094); run k sums it less k % 8192 (run 0 sums TACLeBench's, all
# non-negative; later runs have more and more negative entries), so both
# branches run. The matrix is an Array<U32> in row order (entry (o, i) at slot
# 20 o + i), the ints in two's complement. Prints the run count and a hash of
# every run's four results (Ptotal, Pcnt, Ntotal, Ncnt),
# h = h * 31 + value. RUNS is 3,200,000 times the number of command-line
# words (1 with no arguments).

import Base

# a >= 0 as a C int (two's complement in a U32)
def I32.is_nonneg(+a: U32) -> Bool:
  U32.is_eq(U32.and(a, 2147483648), 0)

# countnegative_randomInteger: the next seed (it stays in 0 .. 8094)
def rand(+s: U32) -> U32:
  ((s * 133 + 81) % 8095 : U32)

# countnegative_initialize, once: the 400 entries in row order
def gen(c: Nat, +i: U32, +s: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      +x = rand(s)
      gen(p, (i + 1 : U32), x, a[i] <- x)

# run k's matrix: TACLeBench's entries less d = k % 8192
@unsafe def shift(c: Nat, +i: U32, +d: U32, data: Array<U32>, a: Array<U32>) -> Array<U32> & Array<U32>:
  match c:
    case 0n:
      (data, a)
    case 1n+p:
      shift.at(p, i, d, a, data[i])

@unsafe def shift.at(p: Nat, +i: U32, +d: U32, a: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (data, +x) = r
  shift(p, (i + 1 : U32), d, data, a[i] <- (x - d : U32))

# the four results: Ptotal, Pcnt, Ntotal, Ncnt
type Tot is Data:
  Tot{ptotal: U32, pcnt: U32, ntotal: U32, ncnt: U32}

# countnegative_sum, the inner loop over a row: 20 entries from slot i
@unsafe def inner(c: Nat, +i: U32, +pt: U32, +pc: U32, +nt: U32, +nc: U32, a: Array<U32>) -> Array<U32> & Tot:
  match c:
    case 0n:
      (a, Tot{pt, pc, nt, nc})
    case 1n+p:
      inner.at(p, i, pt, pc, nt, nc, a[i])

@unsafe def inner.at(p: Nat, +i: U32, +pt: U32, +pc: U32, +nt: U32, +nc: U32, r: Array<U32> & U32) -> Array<U32> & Tot:
  (a, +x) = r
  inner.add(p, i, pt, pc, nt, nc, x, I32.is_nonneg(x), a)

# if (Array[Outer][Inner] >= 0) { Ptotal += ..; Pcnt++; } else { Ntotal += ..; Ncnt++; }
@unsafe def inner.add(p: Nat, +i: U32, +pt: U32, +pc: U32, +nt: U32, +nc: U32, +x: U32, pos: Bool, a: Array<U32>) -> Array<U32> & Tot:
  match pos:
    case True{}:
      inner(p, (i + 1 : U32), (pt + x : U32), (pc + 1 : U32), nt, nc, a)
    case False{}:
      inner(p, (i + 1 : U32), pt, pc, (nt + x : U32), (nc + 1 : U32), a)

# the outer loop: 20 rows
@unsafe def outer(c: Nat, +o: U32, tot: Tot, a: Array<U32>) -> Array<U32> & Tot:
  match c:
    case 0n:
      (a, tot)
    case 1n+p:
      Tot{+pt, +pc, +nt, +nc} = tot
      outer.at(p, o, inner(20n, (o * 20 : U32), pt, pc, nt, nc, a))

@unsafe def outer.at(p: Nat, +o: U32, r: Array<U32> & Tot) -> Array<U32> & Tot:
  (a, tot) = r
  outer(p, (o + 1 : U32), tot, a)

def hash.tot(+h: U32, tot: Tot) -> U32:
  Tot{+pt, +pc, +nt, +nc} = tot
  ((((h * 31 + pt) * 31 + pc) * 31 + nt) * 31 + nc : U32)

@unsafe def runs(n: Nat, +k: U32, +h: U32, data: Array<U32>, a: Array<U32>) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.shifted(p, k, h, shift(400n, 0, (k % 8192 : U32), data, a))

@unsafe def runs.shifted(n: Nat, +k: U32, +h: U32, r: Array<U32> & Array<U32>) -> U32:
  (data, a) = r
  runs.at(n, k, h, data, outer(20n, 0, Tot{0, 0, 0, 0}, a))

@unsafe def runs.at(n: Nat, +k: U32, +h: U32, data: Array<U32>, r: Array<U32> & Tot) -> U32:
  (a, tot) = r
  runs(n, (k + 1 : U32), hash.tot(h, tot), data, a)

def run(+n: Nat) -> String:
  data = gen(400n, 0, 0, Array.new(U32, 9n, 0))
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, data, Array.new(U32, 9n, 0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(3200000n, List.length(&1, String, args))))
