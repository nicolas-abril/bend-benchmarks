# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's kahan_sum benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/kahan_sum: kahan_sum.ml and
# main.ml), the array_fold spelling; deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# kahan_sum, array_fold: the Kahan (compensated) sum of an array of 1,000,000
# floats drawn below 1e10 (main.ml's prepare; here an LCG), sum_with_array_fold:
# Array.fold_left of Kahan.update over a record of the two,
# RUNS times, RUNS = 600 times the number of command-line words (1 with no
# arguments). F32, where OCaml's float is a double (see
# operf-micro/README.md). Prints the size, the runs, one sum and the total of
# the sums.

import Base

def N() -> U32:
  1000000

# the LCG: s' = s * 1664525 + 1013904223 mod 2^32; a float below b is
# (s' >> 8) * (b / 2^24)
def lcg(+s: U32) -> U32:
  (s * 1664525 + 1013904223 : U32)

# prepare n: n draws below 1e10, the LCG seeded with n
def fill(c: Nat, +i: U32, +s: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      +s2 = lcg(s)
      fill(p, (i + 1 : U32), s2, Array.set(F32, a, i, (U32.to_f32(U32.shrn(s2, 8n)) * (10000000000.0 / 16777216.0) : F32)))

# Kahan.t = { correction; sum }
type Kahan is Data:
  Kahan{correction: F32, sum: F32}

# Kahan.update t v = let x = v -. t.correction in let ns = t.sum +. x in
# { correction = (ns -. t.sum) -. x; sum = ns }
def Kahan.update(t: Kahan, v: F32) -> Kahan:
  Kahan{k, +s} = t
  +x = (v - k : F32)
  +ns = (s + x : F32)
  Kahan{((ns - s : F32) - x : F32), ns}

# Array.fold_left f acc a, f a template, as Base's List.foldl
def fold.go(~f: Kahan -> F32 -> Kahan, c: Nat, +i: U32, acc: Kahan, r: Array<F32> & F32) -> Array<F32> & Kahan:
  match c:
    case 0n:
      (a, _) = r
      (a, acc)
    case 1n+p:
      (a, +v) = r
      fold.go(~f, p, (i + 1 : U32), f(acc, v), Array.get(F32, a, (i + 1 : U32)))

def sum.of(r: Array<F32> & Kahan) -> Array<F32> & F32:
  (a, t) = r
  Kahan{k, +s} = t
  (a, s)

# sum_with_array_fold a = Kahan.sum (Array.fold_left Kahan.update Kahan.empty a)
def sum(a: Array<F32>) -> Array<F32> & F32:
  sum.of(fold.go(~Kahan.update, U32.to_nat(N()), 0, Kahan{0.0, 0.0}, Array.get(F32, a, 0)))

# c sums; r holds the array and the last sum (0 before the first)
def runs(c: Nat, +total: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  match c:
    case 0n:
      (a, +s) = r
      (a, (total + s : F32))
    case 1n+p:
      (a, +s) = r
      runs(p, (total + s : F32), sum(a))

def report.last(+total: F32, r: Array<F32> & F32) -> String:
  (_, +s) = r
  "sum " ++ F32.show(s) ++ "\ntotal " ++ F32.show(total)

def report(r: Array<F32> & F32) -> String:
  (a, +total) = r
  report.last(total, sum(a))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(600n, List.length(&1, String, args))
    a : Array<F32> = fill(U32.to_nat(N()), 0, N(), Array.new(F32, 20n, 0.0))
    IO.print("size " ++ U32.show(N()) ++ "\nruns " ++ Nat.show(r) ++ "\n" ++ report(runs(r, 0.0, (a, 0.0))))
