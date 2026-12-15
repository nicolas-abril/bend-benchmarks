# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's vector_functor benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/vector_functor: vect_abstr.ml,
# vect_instantiation.ml and benchmark.ml), its "vec2 tuple dot product" group,
# the functor spelling; deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# vec2 tuple dot product, functor: for i = 0 .. N - 1, N = 2,000,000,000 times the number
# of command-line words (1 with no arguments), the vector (float i, float (i + 1)), a pair
# (benchmark.ml's prepare) and its dot product with itself, IV2.dot (Vector_operations (Vect2));
# adds the products. F32, where OCaml's float is a double (see
# operf-micro/README.md). Prints the count and the total.

import Base

# Vector_operations (V).dot: V.fold_index_2 with dot's two functions; the
# functor applied by hand, its functions passed as templates
def Ops.dot.init(-I: Data, i: I, f1: F32, f2: F32) -> F32:
  (f1 * f2 : F32)

def Ops.dot.f(-I: Data, acc: F32, i: I, f1: F32, f2: F32) -> F32:
  (acc + f1 * f2 : F32)

# Vect2: t = float * float, index = Fst | Snd
type I2 is Data:
  Fst{}
  Snd{}

def Vect2.fold_index_2(~init: I2 -> F32 -> F32 -> F32, ~f: F32 -> I2 -> F32 -> F32 -> F32, v1: F32 & F32, v2: F32 & F32) -> F32:
  (fst1, snd1) = v1
  (fst2, snd2) = v2
  f(init(Fst{}, fst1, fst2), Snd{}, snd1, snd2)

# dot x x: a pair is not Data, so its two copies are made from its fields
def dot(v: F32 & F32) -> F32:
  (+a, +b) = v
  Vect2.fold_index_2(~(i => f1 => f2 => Ops.dot.init(I2, i, f1, f2)),
    ~(acc => i => f1 => f2 => Ops.dot.f(I2, acc, i, f1, f2)), (a, b), (a, b))

def prepare(+i: U32) -> F32 & F32:
  (U32.to_f32(i), U32.to_f32((i + 1 : U32)))

def runs(c: Nat, +i: U32, +total: F32) -> F32:
  match c:
    case 0n:
      total
    case 1n+p:
      runs(p, (i + 1 : U32), (total + dot(prepare(i)) : F32))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(2000000000n, List.length(&1, String, args))
    IO.print("vectors " ++ Nat.show(n) ++ "\ntotal " ++ F32.show(runs(n, 0, 0.0)))
