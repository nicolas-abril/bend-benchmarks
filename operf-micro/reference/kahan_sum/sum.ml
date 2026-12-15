(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's kahan_sum (kahan_sum.ml and main.ml, OCamlPro/operf-micro @
   037f56c493). Licence: MIT (LICENSES/operf-micro-MIT).
   Build: ocamlfind ocamlopt -I .. ../f32.ml sum.ml -o sum
   ./sum prints what kahan_sum's two ports print (their expected.txt). *)

(* changed for nicolas-abril/bend-benchmarks: kahan_sum.ml's two sums and
   main.ml's prepare, in float32 (f32.ml) as the Bend ports compute, with
   prepare's draws from an LCG instead of Random.State (s' = s * 1664525 +
   1013904223 mod 2^32, a float below b is (s' lsr 8) * (b / 2^24), seeded
   with n), run a fixed number of times. Licence: MIT (operf-micro). *)

open F32

module Kahan = struct
  type t = { correction : float; sum : float }
  let empty = { correction = 0.; sum = 0. }
  let update t v =
    let x  = v -. t.correction in
    let ns = t.sum +. x in
    { correction = (ns -. t.sum) -. x
    ; sum = ns
    }
  let sum t = t.sum
end

let sum_with_array_fold a = Kahan.sum (Array.fold_left Kahan.update Kahan.empty a)

let sum_baseline a =
  let c = ref 0. in
  let s = ref 0. in
  for i = 0 to Array.length a - 1 do
    let x = a.(i) -. !c in
    let ns = !s +. x in
    c := (ns -. !s) -. x;
    s := ns;
  done;
  !s

let prepare n =
  let s = ref n in
  let scale = of_string "1e10" /. 16777216. in
  Array.init n (fun _ ->
    s := (!s * 1664525 + 1013904223) land 0xFFFFFFFF;
    float (!s lsr 8) *. scale)

let () =
  let n = 1_000_000 and runs = 600 * Array.length Sys.argv in
  let a = prepare n in
  let total = ref 0. in
  for _ = 1 to runs do total := !total +. sum_baseline a done;
  assert (sum_with_array_fold a = sum_baseline a);
  Printf.printf "size %d\nruns %d\nsum %s\ntotal %s\n" n runs (show (sum_baseline a)) (show !total)
