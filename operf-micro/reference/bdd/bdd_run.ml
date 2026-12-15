(* Origin: written for this repository (nicolas-abril/bend-benchmarks).
   Licence: MIT (LICENSES/this-repo-MIT).
   Build, beside bdd.ml and ../micro_bench_types.ml{i}:
     ocamlfind ocamlopt micro_bench_types.mli micro_bench_types.ml bdd.ml bdd_run.ml -o bdd_run
   operf-micro's bdd benchmark (bdd.ml, unchanged) as a program: its "build"
   function (a fresh Build module, hwb 20) RUNS times, each checked as its
   check_build does (eval on random_vars against vars.(ntrue - 1)); prints
   the last build's node counter, table items and slots, the evaluation and
   its expected value, and the sum of the node counters. Its output is
   operf-micro/bdd/expected.txt. RUNS is 16 times the number of command-line
   words (Sys.argv's length). *)

let () =
  let n = 20 in
  let runs = 16 * Array.length Sys.argv in
  let total = ref 0 and last = ref "" in
  for _ = 1 to runs do
    let module B = Bdd.Build (struct end) in
    let b = B.hwb n in
    let vars = Bdd.random_vars n in
    let nt = Bdd.count_true vars in
    let want = if nt > 0 then vars.(nt - 1) else false in
    let cap x = if x then "True" else "False" in
    total := !total + !B.nodeC;
    last := Printf.sprintf "nodes %d\nitems %d\nslots %d\neval %s\nexpected %s"
        !B.nodeC !B.n_items (!B.sz_1 + 1) (cap (Bdd.eval b vars)) (cap want)
  done;
  Printf.printf "hwb %d\n%s\ntotal nodes %d\n" n !last !total
