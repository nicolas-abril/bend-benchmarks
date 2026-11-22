(* Origin: MPLLang/parallel-ml-bench @ 3831357ad8d1e1929feea8c4d81443302cbc0698, mpl/bench/mcss/main.sml
 * Licence: MIT (LICENSES/parallel-ml-bench-MIT), copyright MPL Developers
 * Copied unchanged apart from this header. *)
structure CLA = CommandLineArgs
structure Seq = ArraySequence

structure M = MkMapReduceMCSS (DelayedSeq)

val n = CLA.parseInt "n" (1000 * 1000 * 100)

fun gen i =
  Real.fromInt ((Util.hash i) mod 1000 - 500) / 500.0

val input =
  Seq.tabulate gen n

fun task () =
  M.mcss input

val result = Benchmark.run "mcss" task
val _ = print ("result " ^ Real.toString result ^ "\n")
