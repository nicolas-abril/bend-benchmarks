# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's num_analysis simple-access benchmark
# (OCamlPro/operf-micro @ 037f56c493, share/operf-micro/benchmarks/
# num_analysis/simple_access.ml and simple_access_a.ml); deviations in
# operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# simple_access: Simple_access.main len: arr = Array.init len (fun i ->
# Array.make 9 (float i)), then r += a.(0) + a.(1) + ... + a.(8) (added left
# to right) for every row a, in order. len = 1,000,000 (the lower end of
# operf-micro's range); the build and the sum run RUNS times (RUNS = 400 times
# the number of command-line words, 1 with none). The rows are one flat
# Array<F32>, row i at slots 9i .. 9i + 8 (OCaml: an array of 9-float arrays;
# Bend's Array.get takes Data elements, so an array of arrays would be read by
# swapping rows out and back). Prints len, the last run's r and the sum of
# every run's r, in F32 (OCaml: double; expected.txt is the OCaml in single
# precision, reference/num_analysis/simple_access_f32.ml).

import Base

# Array.init len (fun i -> Array.make 9 (float i)), flattened
def fill(c: Nat, +at: U32, +v: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      fill(p, (at + 1 : U32), v, Array.set(F32, a, at, v))

def init(c: Nat, +i: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      init(p, (i + 1 : U32), fill(9n, (i * 9 : U32), U32.to_f32(i), a))

# acc + a.(at): one term of Simple_access_a.sum
def add.at(acc: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +x) = r
  (a, (acc + x : F32))

# a.(at) + a.(at + 1) + ... + a.(at + c), left to right
def row(c: Nat, +at: U32, s: Array<F32> & F32) -> Array<F32> & F32:
  match c:
    case 0n:
      s
    case 1n+p:
      (a, acc) = s
      row(p, (at + 1 : U32), add.at(acc, Array.get(F32, a, at)))

def row.first(+at: U32, r: Array<F32> & F32) -> Array<F32> & F32:
  row(8n, (at + 1 : U32), r)

def sum.add(+r: F32, s: Array<F32> & F32) -> Array<F32> & F32:
  (a, +x) = s
  (a, (r + x : F32))

# for i = 1 to len: r := r + sum (get arr i)
def sum(c: Nat, +i: U32, s: Array<F32> & F32) -> Array<F32> & F32:
  match c:
    case 0n:
      s
    case 1n+p:
      (a, +r) = s
      sum(p, (i + 1 : U32), sum.add(r, row.first((i * 9 : U32), Array.get(F32, a, (i * 9 : U32)))))

def LEN() -> U32:
  1000000

def once.out(s: Array<F32> & F32) -> F32:
  (a, +r) = s
  r

def once() -> F32:
  once.out(sum(U32.to_nat(LEN()), 0, (init(U32.to_nat(LEN()), 0, Array.new(F32, 24n, 0.0)), 0.0)))

def runs(c: Nat, +last: F32, +total: F32) -> F32 & F32:
  match c:
    case 0n:
      (last, total)
    case 1n+p:
      +r = once()
      runs(p, r, (total + r : F32))

def report(r: F32 & F32) -> String:
  (+last, +total) = r
  "len " ++ U32.show(LEN()) ++ "\nr " ++ F32.show(last) ++ "\nsum of r " ++ F32.show(total)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(400n, List.length(&1, String, args))
    IO.print(report(runs(n, 0.0, 0.0)))
