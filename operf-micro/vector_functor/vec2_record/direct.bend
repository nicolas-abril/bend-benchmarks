# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's vector_functor benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/vector_functor: vect_abstr.ml,
# vect_instantiation.ml and benchmark.ml), its "vec2 record dot product" group,
# the direct spelling; deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# vec2 record dot product, direct: for i = 0 .. N - 1, N = 2,000,000,000 times the number
# of command-line words (1 with no arguments), the vector { x = float i; y = float (i + 1) }
# (benchmark.ml's prepare) and its dot product with itself, VR2.dot, written on the record's fields;
# adds the products. F32, where OCaml's float is a double (see
# operf-micro/README.md). Prints the count and the total.

import Base

# Vect2_record: t = { x; y }, index = X | Y
type V2 is Data:
  V2{x: F32, y: F32}

# VR2.dot v1 v2 = v1.x *. v2.x +. v1.y *. v2.y
def dot2(v1: V2, v2: V2) -> F32:
  V2{x1, y1} = v1
  V2{x2, y2} = v2
  (x1 * x2 + y1 * y2 : F32)

def dot(+v: V2) -> F32:
  dot2(v, v)

def prepare(+i: U32) -> V2:
  V2{U32.to_f32(i), U32.to_f32((i + 1 : U32))}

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
