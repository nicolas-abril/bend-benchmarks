(* Origin: written for this repository (nicolas-abril/bend-benchmarks) from
   operf-micro's num_analysis/fft.ml (OCamlPro/operf-micro @ 037f56c493;
   no licence header: operf-micro's MIT, LICENSES/operf-micro-MIT). Licence: MIT.
   Build: ocamlfind ocamlopt -I .. ../f32.ml cplx.ml fft_f32.ml -o fft_f32 *)

(* changed for nicolas-abril/bend-benchmarks: fft.ml's functions unchanged
   but computed in single precision (open F32, Complex as cplx.ml; pi a
   float32), its Gc.set left out, and a driver that runs main (2^20) RUNS
   times and prints what the Bend port prints. *)

open F32
open Cplx

let get_n_bits =
  let rec aux n i =
    if i = 1 then n
    else if i > 0 && i land 1 = 0 then aux (n + 1) (i lsr 1)
    else invalid_arg "invalid input length"
  in
  aux 0

let bitrev =
  let rec aux acc n i =
    if n = 0 then acc else aux ((acc lsl 1) lor (i land 1)) (n - 1) (i lsr 1)
  in
  aux 0

let ( +! ) = add
let ( -! ) = sub
let ( *! ) = mul

let make_twiddle_factors len =
  let pi = of_string "3.14159265358979" in
  let c = ~-. 2.0 *. pi /. float len in
  Array.init (len / 2) (fun i -> exp { re = 0.; im = c *. float i })

let fft x =
  let len = Array.length x in
  let n_bits = get_n_bits len in
  let w = make_twiddle_factors len in
  let y = Array.init len (fun i -> x.(bitrev n_bits i)) in
  let butterfly m n ofs =
    for i = 0 to n / 2 - 1 do
      let j, k = ofs + i, ofs + i + n / 2 in
      let a, b = y.(j), y.(k) in
      y.(j) <- a +! w.(i * m) *! b;
      y.(k) <- a -! w.(i * m) *! b;
    done
  in
  for nb = 1 to n_bits do
    let n = 1 lsl nb in
    let m = 1 lsl (n_bits - nb) in
    for i = 0 to m - 1 do butterfly m n (n * i) done
  done;
  y

let ifft x =
  let c = 1.0 /. float (Array.length x) in
  let normalize z = { re = c *. z.re; im = ~-. c *. z.im } in
  fft (Array.map normalize x)

let main i =
  let arr = Array.init i (fun i -> { re = float_of_int i; im = 0.0}) in
  arr |> fft |> ifft

let bits x = Int32.to_int (Int32.bits_of_float x) land 0xFFFFFFFF
let hash y =
  let h = ref 0 in
  Array.iter (fun z -> h := (!h * 31 + bits z.re) land 0xFFFFFFFF;
                       h := (!h * 31 + bits z.im) land 0xFFFFFFFF) y;
  !h

(* fft.ml's main RUNS times, RUNS = 50 times the number of command-line
   words, at 2^20 points; prints what the Bend port prints *)
let () =
  let len = 1 lsl 20 and runs = 50 * Array.length Sys.argv in
  let y = ref [||] and total = ref 0 in
  for _ = 1 to runs do
    y := main len;
    total := (!total + hash !y) land 0xFFFFFFFF
  done;
  let y = !y in
  Printf.printf "len %d\n" len;
  for i = 0 to 3 do Printf.printf "y[%d] %s %s\n" i (show y.(i).re) (show y.(i).im) done;
  Printf.printf "y[%d] %s %s\n" (len-1) (show y.(len-1).re) (show y.(len-1).im);
  Printf.printf "hash %d\n" (hash y);
  Printf.printf "sum of hashes %d\n" !total
