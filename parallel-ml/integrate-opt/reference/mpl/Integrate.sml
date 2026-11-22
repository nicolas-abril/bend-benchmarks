(* Origin: MPLLang/parallel-ml-bench @ 3831357ad8d1e1929feea8c4d81443302cbc0698, mpl/bench/integrate-opt/Integrate.sml
 * Licence: MIT (LICENSES/parallel-ml-bench-MIT), copyright MPL Developers
 * Copied unchanged apart from this header. *)
structure Integrate =
struct

  fun integrate f (s, e) n =
    let
      val delta = (e - s) / (Real.fromInt n)
      val s' = s + delta / 2.0
    in
      delta
      *
      SeqBasis.reduce 5000 op+ 0.0 (0, n) (fn i =>
        f (s' + (Real.fromInt i) * delta))
    end

end
