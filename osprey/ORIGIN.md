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
