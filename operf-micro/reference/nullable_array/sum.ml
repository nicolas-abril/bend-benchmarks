(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's nullable_array/benchmark.ml (OCamlPro/operf-micro @
   037f56c493). Licence: MIT (LICENSES/operf-micro-MIT).
   Build, beside option_array.ml: ocamlfind ocamlopt option_array.ml sum.ml -o sum *)

(* changed for nicolas-abril/bend-benchmarks: operf-micro's nullable_array
   benchmark.ml, its "sum" group on Option_array only, as a program: the
   random selection draws from an LCG instead of OCaml's Random.State (so that
   the Bend port can draw the same), and the sum runs a fixed number of times
   and prints its result. Licence: MIT (operf-micro). *)

(* s' = s * 1664525 + 1013904223 mod 2^32; a draw below bound is
   (s' lsr 8) mod bound *)
let lcg = ref 0
let draw bound =
  lcg := (!lcg * 1664525 + 1013904223) land 0xFFFFFFFF;
  (!lcg lsr 8) mod bound

let random_prepare n = lcg := n

let random_permutation a =
  let len = Array.length a in
  for i = 0 to Array.length a - 1 do
    let n = draw (len - i) + i in
    let v1 = a.(i) in
    let v2 = a.(n) in
    a.(i) <- v2;
    a.(n) <- v1;
  done;
  a

let random_indices n =
  let a = Array.init n (fun i -> i) in
  random_permutation a

let random_selection size n =
  let indices = random_indices size in
  Array.init n (fun i -> indices.(i))

let prepare_random_option_array density size =
  random_prepare size;
  let n = int_of_float (float size *. density) in
  let selection = random_selection size n in
  let a = Option_array.make size in
  Array.iter (fun i -> Option_array.set a i i) selection;
  a

let sum a =
  let r = ref 0 in
  Option_array.iteri_sparse a ~f:(fun _ i -> r := i + !r);
  !r

let () =
  let size = 100000 and density = 0.3 in
  let runs = 16000 * (Array.length Sys.argv) in
  let a = prepare_random_option_array density size in
  let total = ref 0 in
  for _ = 1 to runs do
    total := (!total + sum a) land 0xFFFFFFFF
  done;
  Printf.printf "size %d\nsomes %d\nsum %d\ntotal %d\n" size
    (int_of_float (float size *. density)) (sum a) !total
