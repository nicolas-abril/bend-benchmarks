(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's lens/benchmark.ml (OCamlPro/operf-micro @ 037f56c493).
   Licence: MIT (LICENSES/operf-micro-MIT).
   Build, beside lens.ml and benchmark.ml:
   ocamlfind ocamlopt -I .. ../micro_bench_types.mli ../micro_bench_types.ml lens.mli lens.ml benchmark.ml main.ml -o main
   Prints what lens's port prints (its expected.txt): benchmark.ml's
   lens_rect_area over prepare i for i = 0 .. N - 1, the total mod 2^32. *)

let () =
  let n = 16_000_000 * Array.length Sys.argv in
  let total = ref 0 in
  for i = 0 to n - 1 do
    total := (!total + Benchmark.lens_rect_area (Benchmark.prepare i)) land 0xFFFFFFFF
  done;
  assert (Benchmark.direct_rect_area (Benchmark.prepare 7) = Benchmark.lens_rect_area (Benchmark.prepare 7));
  Printf.printf "rects %d\ntotal %d\n" n !total
