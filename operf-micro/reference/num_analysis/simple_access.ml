(* Origin: OCamlPro/operf-micro @ 037f56c4935636d2f68c335f6153426c95400e64,
   share/operf-micro/benchmarks/num_analysis/simple_access.ml, copied unchanged apart from
   this header. Licence: MIT (operf-micro's COPYRIGHT: files without a header are MIT; LICENSES/operf-micro-MIT). *)

let main len =
  let r = ref 0. in
  let arr = Simple_access_a.arr len in
  for i = 1 to Array.length arr do
    r := !r +. Simple_access_a.sum (Simple_access_a.get arr i);
  done
