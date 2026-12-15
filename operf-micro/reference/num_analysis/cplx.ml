(* Origin: written for this repository (nicolas-abril/bend-benchmarks).
   Licence: MIT (LICENSES/this-repo-MIT).
   OCaml's Complex operations used by num_analysis's fft.ml, with the
   formulas of OCaml's stdlib (complex.ml: add, sub, mul, Smith's division,
   exp as e^re (cos im, sin im)), computed in single precision (open F32). *)

open F32
type t = { re : float; im : float }
let zero = { re = 0.; im = 0. }
let add x y = { re = x.re +. y.re; im = x.im +. y.im }
let sub x y = { re = x.re -. y.re; im = x.im -. y.im }
let mul x y = { re = x.re *. y.re -. x.im *. y.im; im = x.re *. y.im +. x.im *. y.re }
let div x y =
  if abs_float y.re >= abs_float y.im then
    let r = y.im /. y.re in
    let d = y.re +. r *. y.im in
    { re = (x.re +. r *. x.im) /. d; im = (x.im -. r *. x.re) /. d }
  else
    let r = y.re /. y.im in
    let d = y.im +. r *. y.re in
    { re = (r *. x.re +. x.im) /. d; im = (r *. x.im -. x.re) /. d }
let norm2 x = x.re *. x.re +. x.im *. x.im
let exp x = let e = exp x.re in { re = e *. cos x.im; im = e *. sin x.im }
