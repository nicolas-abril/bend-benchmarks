(* Origin: MPLLang/parallel-ml-bench @ 3831357ad8d1e1929feea8c4d81443302cbc0698, mpl/bench/max-indep-set/faa.mlton.sml
 * Licence: MIT (LICENSES/parallel-ml-bench-MIT), copyright MPL Developers
 * Copied unchanged apart from this header. *)
structure Concurrency =
struct
  open Concurrency

  fun faaArray (a, i) x =
    let
      val rx = Array.sub (a, i)
    in
      (Array.update (a, i, rx + x); rx)
    end
end
