# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's vector_functor benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/vector_functor: vect_abstr.ml,
# vect_instantiation.ml and benchmark.ml), its "vec3 tuple dot product" group,
# the functor spelling; deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# vec3 tuple dot product, functor: for i = 0 .. N - 1, N = 2,000,000,000 times the number
# of command-line words (1 with no arguments), the vector (float i, float (i + 1), float (i + 2)), a triple
# (benchmark.ml's prepare) and its dot product with itself, IV3.dot (Vector_operations (Vect3));
# adds the products. F32, where OCaml's float is a double (see
# operf-micro/README.md). Prints the count and the total.

import Base

# Vector_operations (V).dot: V.fold_index_2 with dot's two functions; the
# functor applied by hand, its functions passed as templates
def Ops.dot.init(-I: Data, i: I, f1: F32, f2: F32) -> F32:
  (f1 * f2 : F32)

def Ops.dot.f(-I: Data, acc: F32, i: I, f1: F32, f2: F32) -> F32:
  (acc + f1 * f2 : F32)

# Vect3: t = float * float * float, index = Fst | Snd | Trd
type I3 is Data:
  Fst{}
  Snd{}
  Trd{}

def Vect3.fold_index_2.rest(~f: F32 -> I3 -> F32 -> F32 -> F32, +acc: F32, st1: F32 & F32, st2: F32 & F32) -> F32:
  (snd1, trd1) = st1
  (snd2, trd2) = st2
  f(f(acc, Snd{}, snd1, snd2), Trd{}, trd1, trd2)

# fold_index_2 init f (fst1, snd1, trd1) (fst2, snd2, trd2) =
#   f (f (init Fst fst1 fst2) Snd snd1 snd2) Trd trd1 trd2
# (a triple's tail is split in its own def: Bend's checker asks it)
def Vect3.fold_index_2(~init: I3 -> F32 -> F32 -> F32, ~f: F32 -> I3 -> F32 -> F32 -> F32, v1: F32 & F32 & F32, v2: F32 & F32 & F32) -> F32:
  (fst1, st1) = v1
  (fst2, st2) = v2
  Vect3.fold_index_2.rest(~f, init(Fst{}, fst1, fst2), st1, st2)

# dot x x: a triple is not Data, so its two copies are made from its fields
def dot.bc(+a: F32, bc: F32 & F32) -> F32:
  (+b, +c) = bc
  Vect3.fold_index_2(~(i => f1 => f2 => Ops.dot.init(I3, i, f1, f2)),
    ~(acc => i => f1 => f2 => Ops.dot.f(I3, acc, i, f1, f2)), (a, b, c), (a, b, c))

def dot(v: F32 & F32 & F32) -> F32:
  (+a, bc) = v
  dot.bc(a, bc)

def prepare(+i: U32) -> F32 & F32 & F32:
  (U32.to_f32(i), U32.to_f32((i + 1 : U32)), U32.to_f32((i + 2 : U32)))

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
