# Origin

The benchmarks of MaPLe's parallel ML suite, https://github.com/MPLLang/parallel-ml-bench
at commit 3831357ad8d1e1929feea8c4d81443302cbc0698 (MIT, copyright MPL Developers;
`LICENSES/parallel-ml-bench-MIT`), with the mpllib library they build on,
https://github.com/MPLLang/mpllib at 06b8a55d60aad20453d987bcbc79784807dda0ad (the
version `mpl/sml.pkg` pins; MIT, copyright MPL Developers; `LICENSES/mpllib-MIT`).

- `<name>/reference/mpl/`: the MaPLe benchmark's sources, from `mpl/bench/<name>/`,
  copied unchanged apart from a header.
- `reference/mpllib/`: the mpllib modules the ports follow, from
  `lib/github.com/mpllang/mpllib/`, copied unchanged apart from a header.
- `<name>/reference/c/main.c`: a second implementation of each benchmark, written
  for this repository from the SML (MIT, `LICENSES/this-repo-MIT`); `expected.txt`
  is its output.
- `common/`: C headers the second implementations share, written for this
  repository (MIT).
- `<name>/main.bend`: the Bend ports, written for this repository (MIT); `README.md`
  lists every deviation from the MaPLe sources.
- `README.md`, `core.txt` and the `expected.txt` files: written for this repository.
