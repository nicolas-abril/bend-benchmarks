(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's num_analysis/levinson_durbin.ml and levinson_durbin_ds.ml
   (OCamlPro/operf-micro @ 037f56c493; Akinori ABE's, MIT, LICENSES/
   operf-micro-num_analysis-MIT). Licence: MIT.
   Build: ocamlfind ocamlopt -I .. ../f32.ml levinson_durbin_ds.ml levinson_durbin_f32.ml -o levinson_durbin_f32 *)

(* changed for nicolas-abril/bend-benchmarks: levinson_durbin.ml's functions
   unchanged but computed in single precision (open F32), the data set's
   values rounded to float32, and a driver that runs main RUNS times and
   prints what the Bend port prints. *)

open F32

let mapi_sum f x =
  let acc = ref 0.0 in
  for i = 0 to Array.length x - 1 do acc := !acc +. f i x.(i) done;
  !acc


(** [autocorr x tau] computes autocorrelation [[|r(0); r(1); ...; [r(tau)]|]].
*)
let autocorr x tau =
  let n = Array.length x in
  let r = Array.make (tau + 1) 0.0 in
  for i = 0 to tau do
    for t = 0 to n-i-1 do r.(i) <- r.(i) +. x.(t) *. x.(t + i) done
  done;
  r

(** [levinson r] computes AR coefficients by Levinson-Durbin recursion where
    [r = [|r(0); r(1); ...; r(n)|]] is autocorrelation.
    @return [([ar(1); ar(2); ...; ar(n)], sigma2)] where [ar(i)] is the [i]-th
    coefficient of AR([n]) and [sigma2] is variance of errors.
*)
let levinson r =
  let n = Array.length r in
  if n = 0 then failwith "empty autocorrelation";
  let rec aux m ar sigma2 =
    let m' = m + 1 in
    if m' = n then (ar, sigma2)
    else begin
      let ar' = Array.make (m+1) 0.0 in
      ar'.(m) <- (r.(m+1) -. mapi_sum (fun i ai -> ai *. r.(m-i)) ar)
                 /. sigma2;
      for i = 0 to m-1 do ar'.(i) <- ar.(i) -. ar'.(m) *. ar.(m-1-i) done;
      let sigma2' = sigma2 *. (1.0 -. ar'.(m) *. ar'.(m)) in
      aux (m+1) ar' sigma2'
    end
  in
  aux 0 [||] r.(0)


let print_ar_coeffs data order =
  let r = autocorr data (order + 1) in
  levinson r

(* the data set, each value rounded to float32 *)
module Ds = struct
  let f = Array.map r
  let a = f Levinson_durbin_ds.a
  let i = f Levinson_durbin_ds.i
  let u = f Levinson_durbin_ds.u
  let e = f Levinson_durbin_ds.e
  let o = f Levinson_durbin_ds.o
end

let bits x = Int32.to_int (Int32.bits_of_float x) land 0xFFFFFFFF
let hash ar = Array.fold_left (fun h v -> (h * 31 + bits v) land 0xFFFFFFFF) 0 ar

let main order =
  List.map (fun d -> print_ar_coeffs d order) [Ds.a; Ds.i; Ds.u; Ds.e; Ds.o]

let () =
  let order = 1000 and runs = 120 * Array.length Sys.argv in
  let last = ref [] and total = ref 0 in
  for _ = 1 to runs do
    last := main order;
    List.iter (fun (ar, _) -> total := (!total + hash ar) land 0xFFFFFFFF) !last
  done;
  Printf.printf "order %d\n" order;
  List.iter2 (fun nm (ar, s) ->
      Printf.printf "sound %s: sigma2 %s ar %s %s %s hash %d\n" nm (show s)
        (show ar.(0)) (show ar.(1)) (show ar.(2)) (hash ar))
    ["/a/"; "/i/"; "/u/"; "/e/"; "/o/"] !last;
  Printf.printf "sum of hashes %d\n" !total
