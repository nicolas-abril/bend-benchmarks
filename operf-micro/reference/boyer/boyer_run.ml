(* Origin: written for this repository (nicolas-abril/bend-benchmarks).
   Licence: MIT (LICENSES/this-repo-MIT).
   Build, beside boyer.ml and ../micro_bench_types.ml{i}:
     ocamlfind ocamlopt micro_bench_types.mli micro_bench_types.ml boyer.ml boyer_run.ml -o boyer_run
   operf-micro's boyer benchmark (boyer.ml, unchanged) as a program: its run
   function (tautp (apply_subst subst term)) RUNS times, split as tautp does
   into rewrite and tautologyp so that the size of the rewritten term can be
   printed; prints that size, the verdict and the number of proofs found. Its
   output is operf-micro/boyer/expected.txt. RUNS is 320 times the number of
   command-line words (Sys.argv's length). *)

let rec size = function
  | Boyer.Var _ -> 1
  | Boyer.Prop (_, args) -> List.fold_left (fun n t -> n + size t) 1 args

let () =
  let runs = 320 * Array.length Sys.argv in
  let proved = ref 0 and last = ref (0, false) in
  for _ = 1 to runs do
    let y = Boyer.rewrite (Boyer.apply_subst Boyer.subst Boyer.term) in
    let ok = Boyer.tautologyp y [] [] in
    if ok then incr proved;
    last := (size y, ok)
  done;
  let n, ok = !last in
  Printf.printf "rewritten term size %d\ntautology %s\nproved %d\n" n
    (if ok then "True" else "False") !proved
