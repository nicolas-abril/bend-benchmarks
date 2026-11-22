(* Origin: MPLLang/parallel-ml-bench @ 3831357ad8d1e1929feea8c4d81443302cbc0698, mpl/bench/msort-int32/msort.sml
 * Licence: MIT (LICENSES/parallel-ml-bench-MIT), copyright MPL Developers
 * Copied unchanged apart from this header. *)
structure CLA = CommandLineArgs

val n = CLA.parseInt "N" (100 * 1000 * 1000)
val _ = print ("N " ^ Int.toString n ^ "\n")

val _ = print ("generating " ^ Int.toString n ^ " random integers\n")

fun elem i =
  Int32.fromInt (Word64.toInt (Word64.mod (Util.hash64 (Word64.fromInt i), Word64.fromInt n)))
val input = ArraySlice.full (SeqBasis.tabulate 10000 (0, n) elem)

val result =
  Benchmark.run "running mergesort" (fn _ => Mergesort.sort Int32.compare input)

val _ = print ("result " ^ Util.summarizeArraySlice 8 Int32.toString result ^ "\n")

