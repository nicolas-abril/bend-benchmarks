(* Origin: MPLLang/parallel-ml-bench @ 3831357ad8d1e1929feea8c4d81443302cbc0698, mpl/bench/lu/Mult.sml
 * Licence: MIT (LICENSES/parallel-ml-bench-MIT), copyright MPL Developers
 * Copied unchanged apart from this header. *)
functor Mult(R: REAL) =
struct

  structure M = DenseMatColMajor
  type r = R.real
  type mat = r M.t

  fun mult (a: mat, b: mat) : mat =
    M.make {height = M.height a, width = M.width b} (fn {row, col} =>
      ForkJoin.reducem R.+ (R.fromInt 0) (0, M.width a) (fn k =>
        R.* (M.get a {row = row, col = k}, M.get b {row = k, col = col})))

end
