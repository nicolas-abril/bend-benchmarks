(* Origin: Nimblesite/osprey @ 79989f2131, benchmarks/ (vendored by
   korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/coins/coins.ml)
   Licence: MIT (LICENSES/osprey-MIT)
   Copied unchanged apart from this header. *)

let coin k =
  match k with
  | 1 -> 1
  | 2 -> 5
  | 3 -> 10
  | 4 -> 25
  | _ -> 50

let rec ways amount kind =
  if amount = 0 then 1
  else if amount < 0 then 0
  else if kind = 0 then 0
  else ways (amount - coin kind) kind + ways amount (kind - 1)

let () = Printf.printf "%d\n" (ways 600 5)
