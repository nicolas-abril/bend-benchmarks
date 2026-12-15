# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's bigarray_rev benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/bigarray_rev: utils.ml and
# benchmark.ml); deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# bigarray_rev: reverses an array of 10,000,000 integers in place (utils.ml's
# rev: for i = 0 to (n - 1) / 2, swap a[i] and a[n - 1 - i]), RUNS times,
# RUNS = 625 times the number of command-line words (1 with no arguments). The
# array starts as a[i] = i (create_int). The values are U32, so the "int" and
# "int32" bigarray groups are the same program in Bend. Prints the size, the
# number of reversals, the first and last values and a checksum (the sum of
# a[i] * (i + 1) mod 2^32).

import Base

def N() -> U32:
  10000000

def create(c: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      create(p, (i + 1 : U32), Array.set(U32, a, i, i))

# t = a[i]; a[i] <- a[j]; a[j] <- t
def rev.put(+i: U32, +j: U32, +t: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +u) = r
  Array.set(U32, Array.set(U32, a, i, u), j, t)

def rev.swap(+i: U32, +j: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +t) = r
  rev.put(i, j, t, Array.get(U32, a, j))

def rev.go(c: Nat, +i: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      rev.go(p, (i + 1 : U32), (j - 1 : U32), rev.swap(i, j, Array.get(U32, a, i)))

# for i = 0 to (n - 1) / 2: swap a[i] and a[n - 1 - i]
def rev(+n: U32, a: Array<U32>) -> Array<U32>:
  rev.go(U32.to_nat(((n - 1 : U32) / 2 + 1 : U32)), 0, (n - 1 : U32), a)

def runs(c: Nat, +n: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      runs(p, n, rev(n, a))

# h + a[i] * (i + 1) over the c values from i; r holds a and a[i]
def check(c: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> U32:
  match c:
    case 0n:
      h
    case 1n+p:
      (a, +v) = r
      check(p, (i + 1 : U32), (h + v * (i + 1) : U32), Array.get(U32, a, (i + 1 : U32)))

def report.last(+first: U32, r: Array<U32> & U32) -> String:
  (a, +last) = r
  "first " ++ U32.show(first) ++ "\nlast " ++ U32.show(last) ++ "\nchecksum "
    ++ U32.show(check(U32.to_nat(N()), 0, 0, Array.get(U32, a, 0)))

def report(r: Array<U32> & U32) -> String:
  (a, +first) = r
  report.last(first, Array.get(U32, a, (N() - 1 : U32)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(625n, List.length(&1, String, args))
    a : Array<U32> = runs(r, N(), create(U32.to_nat(N()), 0, Array.new(U32, 24n, 0)))
    IO.print("size " ++ U32.show(N()) ++ "\nreversals " ++ Nat.show(r) ++ "\n"
      ++ report(Array.get(U32, a, 0)))
