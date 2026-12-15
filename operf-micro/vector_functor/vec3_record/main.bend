# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's vector_functor benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/vector_functor: vect_abstr.ml,
# vect_instantiation.ml and benchmark.ml), its "vec3 record dot product" group,
# the functor spelling; deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# vec3 record dot product, functor: for i = 0 .. N - 1, N = 2,000,000,000 times the number
# of command-line words (1 with no arguments), the vector { x = float i; y = float (i + 1); z = float (i + 2) }
# (benchmark.ml's prepare) and its dot product with itself, IV3R.dot (Vector_operations (Vect3_record));
# adds the products. F32, where OCaml's float is a double (see
# operf-micro/README.md). Prints the count and the total.

import Base

# Vector_operations (V).dot: V.fold_index_2 with dot's two functions; the
# functor applied by hand, its functions passed as templates
def Ops.dot.init(-I: Data, i: I, f1: F32, f2: F32) -> F32:
  (f1 * f2 : F32)

def Ops.dot.f(-I: Data, acc: F32, i: I, f1: F32, f2: F32) -> F32:
  (acc + f1 * f2 : F32)

# Vect3_record: t = { x; y; z }, index = X | Y | Z
type V3 is Data:
  V3{x: F32, y: F32, z: F32}

type I3 is Data:
  X{}
  Y{}
  Z{}

def Vect3_record.fold_index_2(~init: I3 -> F32 -> F32 -> F32, ~f: F32 -> I3 -> F32 -> F32 -> F32, v1: V3, v2: V3) -> F32:
  V3{x1, y1, z1} = v1
  V3{x2, y2, z2} = v2
  f(f(init(X{}, x1, x2), Y{}, y1, y2), Z{}, z1, z2)

def dot(+v: V3) -> F32:
  Vect3_record.fold_index_2(~(i => f1 => f2 => Ops.dot.init(I3, i, f1, f2)),
    ~(acc => i => f1 => f2 => Ops.dot.f(I3, acc, i, f1, f2)), v, v)

def prepare(+i: U32) -> V3:
  V3{U32.to_f32(i), U32.to_f32((i + 1 : U32)), U32.to_f32((i + 2 : U32))}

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
