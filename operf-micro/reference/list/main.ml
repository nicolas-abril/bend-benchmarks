(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's list/benchmark.ml (OCamlPro/operf-micro @ 037f56c493).
   Licence: MIT (LICENSES/operf-micro-MIT).
   Build, beside benchmark.ml and f32.ml:
   ocamlfind ocamlopt -I .. ../micro_bench_types.mli ../micro_bench_types.ml ../f32.ml benchmark.ml main.ml -o main
   ./main GROUP prints what the port of that group prints (its expected.txt),
   running benchmark.ml's functions the port's number of times, each run
   as the port's (interval k (k + n); the previous run's result; a fold from
   the previous total): GROUP is interval_direct, interval_tail_rec, rev, map_direct,
   map_tail_rec, rev_map, fold_left or fold_left_float. Sums are mod 2^32
   (the port's U32); fold_left_float adds in float32 (f32.ml), as the port's
   F32 does. *)

open Benchmark

let n = 1_000_000
let words = Array.length Sys.argv - 1
let m x = x land 0xFFFFFFFF

let check l =
  Printf.sprintf "length %d\nsum %d" (List.length l) (m (List.fold_left ( + ) 0 l))

let head = function [] -> 0 | h :: _ -> h

(* run k makes interval k (k + n) *)
let intervals runs f =
  let total = ref 0 in
  for k = 0 to runs - 1 do total := m (!total + head (f k)) done;
  Printf.printf "size %d\nruns %d\n%s\nheads %d\n" n runs (check (f 0)) !total

(* each run takes the previous run's result; the inputs' heads are added *)
let chain runs l f =
  let total = ref 0 and l = ref l in
  for _ = 1 to runs do
    let l2 = f !l in
    total := m (!total + head !l);
    l := l2
  done;
  Printf.printf "size %d\nruns %d\n%s\nheads %d\n" n runs (check !l) !total

let () =
  let l = interval_tail_rec 0 n in
  match Sys.argv.(1) with
  | "interval_direct" -> intervals (250 * words) (fun k -> interval_direct k (k + n))
  | "interval_tail_rec" -> intervals (250 * words) (fun k -> interval_tail_rec k (k + n))
  | "rev" -> chain (250 * words) l list_rev
  | "map_direct" -> chain (250 * words) l (map_direct succ)
  | "map_tail_rec" -> chain (250 * words) l (map_tail_rec succ)
  | "rev_map" -> chain (250 * words) l (rev_map_tail_rec succ)
  | "fold_left" ->
    (* each fold starts from the previous one's result *)
    let runs = 2500 * words in
    let total = ref 0 in
    for _ = 1 to runs do total := m (fold_left ( + ) !total l) done;
    Printf.printf "size %d\nruns %d\nresult %d\ntotal %d\n" n runs
      (m (fold_left ( + ) 0 l)) !total
  | "fold_left_float" ->
    let runs = 1500 * words in
    let f acc i = F32.(acc +. float i) in
    let total = ref 0. in
    for _ = 1 to runs do total := fold_left f !total l done;
    Printf.printf "size %d\nruns %d\nresult %s\ntotal %s\n" n runs
      (F32.show (fold_left f 0. l)) (F32.show !total)
  | g -> failwith ("unknown group " ^ g)
