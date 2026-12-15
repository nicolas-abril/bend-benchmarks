(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's num_analysis/rnd_access.ml (OCamlPro/operf-micro @
   037f56c493). Licence: MIT (LICENSES/operf-micro-MIT).
   Build: ocamlfind ocamlopt -I .. ../f32.ml rnd_access_f32.ml -o rnd_access_f32 *)

(* changed for nicolas-abril/bend-benchmarks: Random.self_init and
   Random.bool replaced by an LCG, the values main reads added up instead of
   ignored (F32 for b's), and a driver that runs main RUNS times and prints
   what the Bend port prints. *)

open F32

(* the LCG: s' = s * 1664525 + 1013904223 mod 2^32; Random.bool is its top
   bit, seeded with len (for Random.self_init) *)
let lcg = ref 1000000
let random_bool () =
  lcg := (!lcg * 1664525 + 1013904223) land 0xFFFFFFFF;
  !lcg lsr 31 = 1

(* rnd_access.ml, with the reads added up *)
let get a i = a.(i - 1)

let init_arr len =
  Array.init len (fun _ -> random_bool ())

let a = [|1|]
let b = [|1.0|]

let main len =
  let arr = init_arr len in
  let cu = ref 0 and cf = ref 0. in
  for i = 1 to Array.length arr do
    if get arr i then cu := !cu + get a 1 else cf := !cf +. get b 1
  done;
  (!cu, !cf)

let () =
  let len = 1000000 and runs = 200 * Array.length Sys.argv in
  let cu = ref 0 and cf = ref 0. and tu = ref 0 and tf = ref 0. in
  for _ = 1 to runs do
    let (u, f) = main len in
    cu := u; cf := f;
    tu := (!tu + u) land 0xFFFFFFFF; tf := !tf +. f
  done;
  Printf.printf "len %d\nsum of a %d\nsum of b %s\ntotal of a %d\ntotal of b %s\n"
    len !cu (show !cf) !tu (show !tf)
