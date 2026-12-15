(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's num_analysis/simple_access.ml and simple_access_a.ml
   (OCamlPro/operf-micro @ 037f56c493). Licence: MIT (LICENSES/operf-micro-MIT).
   Build: ocamlfind ocamlopt -I .. ../f32.ml simple_access_f32.ml -o simple_access_f32 *)

(* changed for nicolas-abril/bend-benchmarks: the two files' functions in
   single precision (open F32), main returning r (operf-micro's drops it), and
   a driver that runs main RUNS times and prints what the Bend port prints. *)

open F32

(* simple_access_a.ml *)
let get a i = a.(i - 1)

let sum a =
  get a 1 +. get a 2 +. get a 3 +.
  get a 4 +. get a 5 +. get a 6 +.
  get a 7 +. get a 8 +. get a 9

let arr len =
  Array.init len (fun i -> Array.make 9 (float_of_int i))

(* simple_access.ml, returning r *)
let main len =
  let r = ref 0. in
  let arr = arr len in
  for i = 1 to Array.length arr do
    r := !r +. sum (get arr i);
  done;
  !r

let () =
  let len = 1000000 and runs = 400 * Array.length Sys.argv in
  let last = ref 0. and total = ref 0. in
  for _ = 1 to runs do
    last := main len;
    total := !total +. !last
  done;
  Printf.printf "len %d\nr %s\nsum of r %s\n" len (show !last) (show !total)
