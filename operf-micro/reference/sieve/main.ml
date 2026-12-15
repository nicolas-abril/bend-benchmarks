(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's sieve benchmark (OCamlPro/operf-micro @ 037f56c493).
   Licence: MIT (LICENSES/this-repo-MIT).
   Build, beside sieve.ml and result.ml:
   ocamlfind ocamlopt -I .. ../micro_bench_types.mli ../micro_bench_types.ml result.ml sieve.ml main.ml -o main
   Runs sieve.ml's sieve (50,000 + k) for k = 0 .. runs - 1, as the port, and prints what the
   port prints (its expected.txt); also checks the list against result.ml. *)

let () =
  let max = 50_000 and runs = 1200 * Array.length Sys.argv in
  let total = ref 0 in
  for k = 0 to runs - 1 do total := !total + List.length (Sieve.sieve (max + k)) done;
  let l = Sieve.sieve max in
  assert (l = Result.result);
  Printf.printf "max %d\nruns %d\nprimes %d\nsum %d\nlast %d\ncounts %d\n" max runs
    (List.length l) (List.fold_left ( + ) 0 l land 0xFFFFFFFF)
    (List.nth l (List.length l - 1)) (!total land 0xFFFFFFFF)
