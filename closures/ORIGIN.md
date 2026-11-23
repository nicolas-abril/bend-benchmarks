# Origin

Programs that pass lambdas to defs, for measuring how bend2 compiles closures; the
other suites were mostly written, or respelled while being ported, without them.
They come from the bend2 closure-elimination work (bendlang/bend branch
`opt/closure-elim` on https://github.com/nicolas-abril/bend).

- `palindrome/`, `wc/`, `delaunay-animation/`: the `parallel-ml/` ports in their
  closure spelling (MIT, `LICENSES/parallel-ml-bench-MIT`, `LICENSES/mpllib-MIT`, for
  the programs they port). `palindrome/main.bend` is `parallel-ml/palindrome` as first
  committed (ed18785), before eb33fbb respelled it; `wc` and `delaunay-animation` were
  committed with their hot reads already as helper defs, so their closure spellings
  were written for this suite by putting those helper defs back as lambdas. Each
  file's header says which defs changed. The `parallel-ml/` versions are their
  helper-def spellings.
- `pipeline/`, `twolevel/`, `cps/`, `search/`, `pfor/`, `mapfold/`: written for this
  repository (MIT, `LICENSES/this-repo-MIT`). `helpers.bend`, where there is one, is
  the same program with each lambda written as a helper def instead.
- `README.md`, `core.txt` and the `expected.txt` files: written for this repository.
  Each `expected.txt` is the output of the closure spelling and of the helper-def
  spelling built with bendlang/bend main and `opt/integration`, which agree; the three
  ports print their `parallel-ml/` original's `expected.txt`.
