(* Origin: MPLLang/parallel-ml-bench @ 3831357ad8d1e1929feea8c4d81443302cbc0698, mpl/bench/tinykaboom/f32.sml
 * Licence: MIT (LICENSES/parallel-ml-bench-MIT), copyright MPL Developers
 * Copied unchanged apart from this header. *)
structure f32 =
struct
  open Real32
  open Real32.Math
  fun max a b = Real32.max (a, b)
  fun min a b = Real32.min (a, b)
end
