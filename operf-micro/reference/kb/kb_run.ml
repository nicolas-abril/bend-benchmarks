(* Origin: written for this repository (nicolas-abril/bend-benchmarks).
   Licence: MIT (LICENSES/this-repo-MIT).
   Build, beside operf-micro's kb sources and ../micro_bench_types.ml{i}:
     ocamlfind ocamlopt micro_bench_types.mli micro_bench_types.ml result.ml terms.mli terms.ml \
       equations.mli equations.ml orderings.mli orderings.ml kb.mli kb.ml kbmain.ml kb_run.ml -o kb_run
   operf-micro's kb benchmark (its sources unchanged) as a program: its
   "kb geom_rules" function (complete greater [] geom_rules) RUNS times;
   prints the last canonical system as its check does (pretty_rules) and the
   number of rules found over all runs. Its output is operf-micro/kb/expected.txt.
   RUNS is 100 times the number of command-line words (Sys.argv's length). *)

let () =
  let runs = 100 * Array.length Sys.argv in
  let total = ref 0 and last = ref [] in
  for _ = 1 to runs do
    let rs = Kbmain.complete Kbmain.greater [] Kbmain.geom_rules in
    total := !total + List.length rs;
    last := rs
  done;
  let b = Buffer.create 10000 in
  Equations.pretty_rules b !last;
  print_string (Buffer.contents b);
  Printf.printf "rules in all runs %d\n" !total
