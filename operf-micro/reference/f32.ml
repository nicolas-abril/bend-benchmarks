(* Origin: written for this repository (nicolas-abril/bend-benchmarks).
   Licence: MIT (LICENSES/this-repo-MIT).
   Single-precision arithmetic for the OCaml references, so that they compute
   what the Bend ports compute in F32: every operation is done in double and
   rounded to the nearest float32 (exact for + - * / and sqrt, since a double
   holds more than twice a float32's bits), and the library functions are
   double ones rounded to float32, as Bend's C runtime does
   ((f32)sin((double)x)). [show] prints a float32 the way Bend's F32.show
   does: the shortest %.*e (at most 9 digits) that reads back to the same
   float32, in fixed notation for exponents from -6 to 20. *)

let r x = Int32.float_of_bits (Int32.bits_of_float x)
let ( +. ) a b = r (a +. b)
let ( -. ) a b = r (a -. b)
let ( *. ) a b = r (a *. b)
let ( /. ) a b = r (a /. b)
let ( ~-. ) a = -. a
let sqrt x = r (sqrt x)
let sin x = r (sin x)
let cos x = r (cos x)
let tan x = r (tan x)
let asin x = r (asin x)
let acos x = r (acos x)
let atan x = r (atan x)
let atan2 y x = r (atan2 y x)
let exp x = r (exp x)
let log x = r (log x)
let tanh x = r (tanh x)
let ( ** ) a b = r (a ** b)
let mod_float a b = r (mod_float a b)
let float_of_int i = r (float_of_int i)
let float = float_of_int
let of_string s = r (float_of_string s)

let show v =
  if v <> v then "nan" else
  let rec find p =
    let s = Printf.sprintf "%.*e" p v in
    if p >= 8 || r (float_of_string s) = v then (p, s) else find (p + 1)
  in
  let p, s = find 0 in
  match String.index_opt s 'e' with
  | None -> s
  | Some e ->
    let ex = int_of_string (String.sub s (e + 1) (String.length s - e - 1)) in
    if ex >= 21 || ex <= -7 then Printf.sprintf "%se%+d" (String.sub s 0 e) ex
    else if ex <= p then Printf.sprintf "%.*f" (p - ex) v
    else begin
      let neg = s.[0] = '-' in
      let m = String.sub s 0 e in
      let digits = String.concat "" (String.split_on_char '.' m) in
      let digits = if neg then String.sub digits 1 (String.length digits - 1) else digits in
      (if neg then "-" else "") ^ digits ^ String.make (ex - p) '0'
    end
