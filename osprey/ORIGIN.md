# Origin

The Osprey compute kernels. The reference implementations (`.osp`, `.rs`, `.c`, `.ml`,
`.hs`), `expected.txt` and `bench.json` come from the Osprey language's benchmark suite
(https://github.com/Nimblesite/osprey, `benchmarks/`, commit 79989f21317785b7e7870968a1facaf0a50bea13, MIT,
copyright Christian Findlay), as vendored by https://github.com/korulang/koru-benchmarks
(`suites/osprey-compute-kernels/reference/cases/`, commit f849143). The `.c3`,
`.odin` and `.mojo` references and the Bend ports in `bend/` and `bend-par/` were
written by the koru-benchmarks authors (MIT). The Bend ports target bend 2.0.5; they
build unchanged with current bend2. The C references are built with `cc -O2` in their
own harness.

One port here was written for this repository (MIT, `LICENSES/this-repo-MIT`):
`listops/bend/listops-array.bend`, `listops` in the shape of its C, Rust and OCaml
references, which fill an array of 4,000 values (`int64_t xs[4000]`, a `Vec`,
`Array.init`) each round and walk it: an `Array<Nat>` of 4,096 cells, the first 4,000
used, made once and refilled each round, as the C refills its stack array. The
koru-benchmarks port beside it, `listops.bend`, builds a cons list, as Osprey's own
reference (a persistent `List`) and the Haskell do; it is kept, as the list workload.
Both print `expected.txt`. Both run in a few milliseconds and are mostly start-up: on a
cluster mini (M4, bendlang/bend main 7b935ffd) 34.3M instructions for the array, 35.0M
for the list and 32M for the C (`cc -O2`), 0.010G cycles each; the same on
nicolas-abril/bend `opt/integration` 9bce56e6. Peak memory 1.5 MB.
