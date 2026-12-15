(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's nullable_array/benchmark.ml (OCamlPro/operf-micro @
   037f56c493). Licence: MIT (LICENSES/operf-micro-MIT).
   Build, beside option_array.ml (without its .mli, which needs a file not copied):
   ocamlfind ocamlopt -intf-suffix .none option_array.ml walk.ml -o walk
   ./walk prints what nullable_array/walk's ports print (their expected.txt). *)

(* changed for nicolas-abril/bend-benchmarks: operf-micro's nullable_array
   benchmark.ml, its "walk 1.00" group on Option_array only (walk and
   walk_k, the same output), as a program: the random path draws from an
   LCG instead of OCaml's Random.State (so that the Bend port can draw the
   same, as sum.ml), and the walk runs a fixed number of times and prints its
   result. Licence: MIT (operf-micro). *)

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

let prepare_random_path density size =
  random_prepare size;
  let size = max 3 size in
  (* Shifted by 1: the 0-th field is the entry point *)
  let n = int_of_float (float size *. density) - 1 in
  let n = min (size - 2) (max 1 n) in
  let selection = random_selection (size - 2) n in
  let a = Option_array.make size in
  Option_array.set a 0 (selection.(0) + 1);
  for i = 0 to n - 2 do
    Option_array.set a (selection.(i) + 1) (selection.(i + 1) + 1);
  done;
  a

let walk a =
  let rec loop i count =
    match Option_array.get a i with
    | None -> count
    | Some next ->
      loop next (count + 1)
  in
  loop 0 0

let walk_k a =
  let rec loop i count =
    Option_array.get_k a i
      (fun () -> count)
      (fun next -> loop next (count + 1))
  in
  loop 0 0

let () =
  let size = 100000 in
  let runs = 1500 * Array.length Sys.argv in
  let a = prepare_random_path 1.0 size in
  let total = ref 0 in
  for _ = 1 to runs do total := (!total + walk a) land 0xFFFFFFFF done;
  assert (walk_k a = walk a);
  Printf.printf "size %d\nlength %d\ntotal %d\n" size (walk a) !total
