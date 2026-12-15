(* Origin: OCamlPro/operf-micro @ 037f56c4935636d2f68c335f6153426c95400e64,
   share/operf-micro/benchmarks/num_analysis/simple_access_a.ml, copied unchanged apart from
   this header. Licence: MIT (operf-micro's COPYRIGHT: files without a header are MIT; LICENSES/operf-micro-MIT). *)

let get a i = a.(i - 1)

let sum a =
  get a 1 +. get a 2 +. get a 3 +.
  get a 4 +. get a 5 +. get a 6 +.
  get a 7 +. get a 8 +. get a 9

let arr len =
  Array.init len (fun i -> Array.make 9 (float_of_int i))
