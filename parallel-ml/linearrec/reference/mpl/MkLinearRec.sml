(* Origin: MPLLang/parallel-ml-bench @ 3831357ad8d1e1929feea8c4d81443302cbc0698, mpl/bench/linearrec/MkLinearRec.sml
 * Licence: MIT (LICENSES/parallel-ml-bench-MIT), copyright MPL Developers
 * Copied unchanged apart from this header. *)
functor MkLinearRec (Seq: SEQUENCE) =
struct

  fun combine ((x1, y1), (x2, y2)) =
    (x1 * x2, y1 * x2 + y2)

  val id = (1.0, 0.0)

  fun linearRec s =
    Seq.toArraySeq (Seq.map #2 (Seq.scanIncl combine id (Seq.fromArraySeq s)))

end
