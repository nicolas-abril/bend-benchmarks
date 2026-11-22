(* Origin: Nimblesite/osprey @ 79989f2131, benchmarks/ (vendored by
   korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/fib/fib.ml)
   Licence: MIT (LICENSES/osprey-MIT)
   Copied unchanged apart from this header. *)

(* Naive recursive Fibonacci — exercises raw function-call + recursion overhead. *)
let add a b = a + b
let sub a b = a - b

let rec fib n =
  match n with
  | 0 -> 0
  | 1 -> 1
  | _ -> add (fib (sub n 1)) (fib (sub n 2))

let () = Printf.printf "%d\n" (fib 35)
