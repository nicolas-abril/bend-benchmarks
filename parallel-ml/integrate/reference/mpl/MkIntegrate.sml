(* Origin: MPLLang/parallel-ml-bench @ 3831357ad8d1e1929feea8c4d81443302cbc0698, mpl/bench/integrate/MkIntegrate.sml
 * Licence: MIT (LICENSES/parallel-ml-bench-MIT), copyright MPL Developers
 * Copied unchanged apart from this header. *)
functor MkIntegrate(Seq: SEQUENCE) =
struct

  fun integrate (f: real -> real) (s: real, e: real) (n: int) =
    let
      val delta = (e - s) / (Real.fromInt n)
      val s' = s + delta / 2.0
      val X = Seq.tabulate (fn i => f (s' + (Real.fromInt i) * delta)) n
    in
      (Seq.reduce op+ 0.0 X) * delta
    end

end
