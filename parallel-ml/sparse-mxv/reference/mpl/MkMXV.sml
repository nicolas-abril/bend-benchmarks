(* Origin: MPLLang/parallel-ml-bench @ 3831357ad8d1e1929feea8c4d81443302cbc0698, mpl/bench/sparse-mxv/MkMXV.sml
 * Licence: MIT (LICENSES/parallel-ml-bench-MIT), copyright MPL Developers
 * Copied unchanged apart from this header. *)
functor MkMXV (Seq : SEQUENCE) =
struct

  structure ASeq = ArraySequence
  type 'a seq = 'a ASeq.t

  fun sparseMxV (mat : (int * real) seq seq) (vec : real seq) =
    let
      fun f (i,x) = (ASeq.nth vec i) * x
      fun rowSum r =
        Seq.reduce op+ 0.0 (Seq.map f (Seq.fromArraySeq r))
    in
      Seq.toArraySeq (Seq.map rowSum (Seq.fromArraySeq mat))
    end

end
