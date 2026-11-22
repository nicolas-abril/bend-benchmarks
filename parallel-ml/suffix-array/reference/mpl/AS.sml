(* Origin: MPLLang/parallel-ml-bench @ 3831357ad8d1e1929feea8c4d81443302cbc0698, mpl/bench/suffix-array/AS.sml
 * Licence: MIT (LICENSES/parallel-ml-bench-MIT), copyright MPL Developers
 * Copied unchanged apart from this header. *)
structure AS =
struct
  open ArraySlice
  open Seq

  val GRAIN = 4096
  val ASupdate = ArraySlice.update
end
