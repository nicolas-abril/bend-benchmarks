# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's kahan_sum benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/kahan_sum: kahan_sum.ml and
# main.ml), the baseline spelling; deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# kahan_sum, baseline: the Kahan (compensated) sum of an array of 1,000,000
# floats drawn below 1e10 (main.ml's prepare; here an LCG), sum_baseline: a loop with the
# correction and the sum in two variables,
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

# sum_baseline: for each x of a: x' = a.(i) -. c; ns = s +. x';
# c := (ns -. s) -. x'; s := ns
def sum.go(c: Nat, +i: U32, +k: F32, +s: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  match c:
    case 0n:
      (a, _) = r
      (a, s)
    case 1n+p:
      (a, +v) = r
      +x = (v - k : F32)
      +ns = (s + x : F32)
      sum.go(p, (i + 1 : U32), ((ns - s : F32) - x : F32), ns, Array.get(F32, a, (i + 1 : U32)))

def sum(a: Array<F32>) -> Array<F32> & F32:
  sum.go(U32.to_nat(N()), 0, 0.0, 0.0, Array.get(F32, a, 0))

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
