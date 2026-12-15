(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's bigarray_rev (OCamlPro/operf-micro @ 037f56c493).
   Licence: MIT (LICENSES/operf-micro-MIT).
   Build, beside utils.ml: ocamlfind ocamlopt -package bigarray -I .. ../micro_bench_types.mli
   ../micro_bench_types.ml utils.ml main.ml -o main
   Reverses utils.ml's create_int 10,000,000 the port's number of times with
   utils.ml's rev and prints what the port prints (its expected.txt). *)

let () =
  let n = 10_000_000 and runs = 625 * Array.length Sys.argv in
  let a = Utils.create_int n in
  for _ = 1 to runs do ignore (Utils.rev a) done;
  let h = ref 0 in
  for i = 0 to n - 1 do
    h := (!h + Bigarray.Array1.get a i * (i + 1)) land 0xFFFFFFFF
  done;
  Printf.printf "size %d\nreversals %d\nfirst %d\nlast %d\nchecksum %d\n" n runs
    (Bigarray.Array1.get a 0) (Bigarray.Array1.get a (n - 1)) !h
