(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's fibonnaci/benchmark.ml (OCamlPro/operf-micro @ 037f56c493).
   Licence: MIT (LICENSES/operf-micro-MIT).
   Build, beside benchmark.ml:
   ocamlfind ocamlopt -I .. ../micro_bench_types.mli ../micro_bench_types.ml benchmark.ml main.ml -o main
   Runs benchmark.ml's fib (40 - k mod 2) for k = 0 .. runs - 1, as the port, and prints what the
   port prints (its expected.txt). *)

let () =
  let n = 40 and runs = 5 * Array.length Sys.argv in
  let t = ref 0 in
  for k = 0 to runs - 1 do t := (!t + Benchmark.fib (n - k mod 2)) land 0xFFFFFFFF done;
  Printf.printf "fib %d\nruns %d\ntotal %d\n" n runs !t
