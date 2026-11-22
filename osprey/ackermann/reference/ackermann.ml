(* Origin: Nimblesite/osprey @ 79989f2131, benchmarks/ (vendored by
   korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/ackermann/ackermann.ml)
   Licence: MIT (LICENSES/osprey-MIT)
   Copied unchanged apart from this header. *)

(* Ackermann–Péter function — deep, non-tail mutual self-recursion. *)
let add a b = a + b
let sub a b = a - b

let rec ack m n =
  if m = 0 then add n 1
  else if n = 0 then ack (sub m 1) 1
  else ack (sub m 1) (ack m (sub n 1))

let () = Printf.printf "%d\n" (ack 3 10)
