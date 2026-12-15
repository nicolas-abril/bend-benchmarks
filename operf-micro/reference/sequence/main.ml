(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's sequence/benchmark.ml (OCamlPro/operf-micro @ 037f56c493).
   Licence: MIT (LICENSES/operf-micro-MIT).
   Build, beside benchmark.ml:
   ocamlfind ocamlopt -I .. ../micro_bench_types.mli ../micro_bench_types.ml benchmark.ml main.ml -o main
   Prints what sequence/flat_map_fold's port prints (its expected.txt), with
   benchmark.ml's flat_map_fold_base, and checks flat_map_fold (the Sequence
   spelling) gives the same. *)

let () =
  let n = 130_000 * Array.length Sys.argv in
  let s = Benchmark.flat_map_fold_base n in
  assert (Benchmark.flat_map_fold n = s);
  Printf.printf "n %d\nsum %d\n" n (s land 0xFFFFFFFF)
