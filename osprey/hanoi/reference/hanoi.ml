(* Origin: Nimblesite/osprey @ 79989f2131, benchmarks/ (vendored by
   korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/hanoi/hanoi.ml)
   Licence: MIT (LICENSES/osprey-MIT)
   Copied unchanged apart from this header. *)

let rec hanoi n acc =
  if n = 0 then acc
  else hanoi (n - 1) (hanoi (n - 1) acc + 1)

let () = Printf.printf "%d\n" (hanoi 25 0)
