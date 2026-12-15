(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's hamming benchmark (OCamlPro/operf-micro @ 037f56c493).
   Licence: MIT (LICENSES/this-repo-MIT).
   Build, beside hamming.ml and result.ml:
   ocamlfind ocamlopt -I .. ../micro_bench_types.mli ../micro_bench_types.ml result.ml hamming.ml main.ml -o main
   Runs hamming.ml's run 20000 the port's number of times, adding the low 8
   digits of the head of each result, then prints what the port prints (its
   expected.txt): the runs, that total and hamming.ml's check string. *)

let () =
  let runs = 4000 * Array.length Sys.argv in
  let total = ref 0 in
  for _ = 1 to runs do
    let Hamming.Cons ((nl, _), _) = Lazy.force (Hamming.run 20000) in
    total := (!total + Int64.to_int (Int64.rem nl 100000000L)) land 0xFFFFFFFF
  done;
  let s = Hamming.check_string (Hamming.run 20000) in
  assert (s = Result.result);
  Printf.printf "runs %d\ntotal %d\n%s" runs !total s
