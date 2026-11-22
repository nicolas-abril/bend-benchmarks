(* Origin: MPLLang/parallel-ml-bench @ 3831357ad8d1e1929feea8c4d81443302cbc0698, mpl/bench/max-indep-set/faa.mpl.sml
 * Licence: MIT (LICENSES/parallel-ml-bench-MIT), copyright MPL Developers
 * Copied unchanged apart from this header. *)
structure Concurrency =
struct
  open Concurrency
  val faaArray = MLton.Parallel.arrayFetchAndAdd
end
