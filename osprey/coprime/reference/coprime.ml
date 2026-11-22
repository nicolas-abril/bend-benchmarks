(* Origin: Nimblesite/osprey @ 79989f2131, benchmarks/ (vendored by
   korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/coprime/coprime.ml)
   Licence: MIT (LICENSES/osprey-MIT)
   Copied unchanged apart from this header. *)

(* Count coprime pairs (i,j), 1<=i,j<=N — nested iteration + Euclidean gcd. *)
let rec gcd a b = if b = 0 then a else gcd b (a mod b)

let () =
  let n = 2000 in
  let acc = ref 0 in
  for i = n downto 1 do
    for j = n downto 1 do
      if gcd i j = 1 then incr acc
    done
  done;
  Printf.printf "%d\n" !acc
