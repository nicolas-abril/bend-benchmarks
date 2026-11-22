(* Origin: Nimblesite/osprey @ 79989f2131, benchmarks/ (vendored by
   korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/mutual/mutual.ml)
   Licence: MIT (LICENSES/osprey-MIT)
   Copied unchanged apart from this header. *)

let rec is_even n = if n = 0 then true else is_odd (n - 1)
and is_odd n = if n = 0 then false else is_even (n - 1)

let () =
  let acc = ref 0 in
  for i = 1 to 129999 do
    if is_even (i mod 1000) then acc := !acc + 1
  done;
  Printf.printf "%d\n" !acc
