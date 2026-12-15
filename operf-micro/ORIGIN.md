# Origin

One benchmark of operf-micro, OCamlPro's micro-benchmark suite for the OCaml
compiler (https://github.com/OCamlPro/operf-micro), from
`share/operf-micro/benchmarks/nullable_array/` at commit
037f56c4935636d2f68c335f6153426c95400e64 (2025-01-08), MIT licence (the
repository's `LICENSE`, copied to `LICENSES/operf-micro-MIT`; its `COPYRIGHT`
says operf-micro is under the MIT licence unless a file's header says
otherwise, and these files have no header).

- `reference/nullable_array/option_array.ml`, `option_array.mli` and
  `benchmark.ml`: copied unchanged apart from an origin header.
- `reference/nullable_array/sum.ml`: written for this repository from
  `benchmark.ml` (MIT): its "sum" group on `Option_array` as a program, with
  the random selection drawn from an LCG (see `README.md`); built beside
  `option_array.ml`, its output is `nullable_array/expected.txt`.
- `nullable_array/main.bend`: the Bend port, written for this repository (MIT,
  `LICENSES/operf-micro-MIT` for the program it ports); `README.md` lists every
  deviation.
- `README.md`, `core.txt` and `expected.txt`: written for this repository.
