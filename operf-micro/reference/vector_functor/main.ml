(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's vector_functor (OCamlPro/operf-micro @ 037f56c493).
   Licence: MIT (LICENSES/operf-micro-MIT).
   Build: ocamlfind ocamlopt -I .. ../f32.ml main.ml -o main
   ./main GROUP prints what the port of that group prints (its expected.txt):
   GROUP is vec2_record, vec2_tuple, vec3_tuple or vec3_record. *)

(* changed for nicolas-abril/bend-benchmarks: the dot products of
   vect_abstr.ml (Vector_operations' dot, x1 *. x2 +. y1 *. y2 [+. z1 *. z2]
   in fold order; VR2.dot is the same sum) in float32 (f32.ml), as the Bend
   ports compute, over benchmark.ml's prepare i for i = 0 .. N - 1. *)

open F32

let () =
  let n = 2_000_000_000 * (Array.length Sys.argv - 1) in
  let three = match Sys.argv.(1) with
    | "vec2_record" | "vec2_tuple" -> false
    | "vec3_tuple" | "vec3_record" -> true
    | g -> failwith ("unknown group " ^ g) in
  let total = ref 0. in
  for i = 0 to n - 1 do
    let x = float i and y = float (i + 1) and z = float (i + 2) in
    let d = x *. x +. y *. y in
    let d = if three then d +. z *. z else d in
    total := !total +. d
  done;
  Printf.printf "vectors %d\ntotal %s\n" n (show !total)
