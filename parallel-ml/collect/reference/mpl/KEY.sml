(* Origin: MPLLang/parallel-ml-bench @ 3831357ad8d1e1929feea8c4d81443302cbc0698, mpl/bench/collect/KEY.sml
 * Licence: MIT (LICENSES/parallel-ml-bench-MIT), copyright MPL Developers
 * Copied unchanged apart from this header. *)
signature KEY =
sig
  type t
  val equal: t * t -> bool
  val cmp: t * t -> order
  val empty: t
  val hash: t -> int
end
