# Origin

Ports of operf-micro, OCamlPro's micro-benchmark suite for the OCaml compiler
(https://github.com/OCamlPro/operf-micro), from `share/operf-micro/benchmarks/`
at commit 037f56c4935636d2f68c335f6153426c95400e64 (2025-01-08, the latest).
Licences:
- operf-micro is under the MIT licence (its `LICENSE`, copied to
  `LICENSES/operf-micro-MIT`); its `COPYRIGHT` says a file whose header gives
  another licence is under that one.
- `bdd.ml`, `boyer.ml`, `fft.ml` (of `fft/`), `hamming.ml`, `kb/`'s
  `terms`, `equations`, `orderings`, `kb` and `kbmain`, `nucleic.ml` and
  `sieve.ml` are INRIA's, under the Q Public License 1.0 (their headers;
  `LICENSES/ocaml-QPL-1.0`, which also says how this repository follows it).
- `lens.ml` and `lens.mli` are Alessandro Strada's, MIT
  (`LICENSES/operf-micro-lens-MIT`).
- `num_analysis/`'s `durand_kerner_aberth.ml`, `k_means.ml`,
  `levinson_durbin.ml`, `lu_decomposition.ml`, `naive_multilayer.ml` and
  `qr_decomposition.ml` are Akinori ABE's, MIT
  (`LICENSES/operf-micro-num_analysis-MIT`); the other `num_analysis` files
  (`fft.ml`, the data sets, the results) have no header and are operf-micro's
  MIT. The data sets come from elsewhere, as their headers say:
  `naive_multilayer_ds.ml` is the UCI Machine Learning Repository's Ionosphere
  data set, `levinson_durbin_ds.ml` recordings of Japanese vowels from a
  University of Tokyo course page, `k_means_ds.ml` generated Gaussian samples.
- `almabench.ml` is Shawn Wagner's ALMABENCH, public domain ("No rights
  reserved"), in operf-micro's MIT.
- Every other file has no header: operf-micro's MIT.

Shared:
- `reference/micro_bench_types.ml`, `micro_bench_types.mli`: operf-micro's
  harness types (`share/operf-micro/`, MIT), copied unchanged apart from an origin header;
  the drivers link them so that the upstream benchmark files build unchanged.
- `reference/f32.ml`: written for this repository (MIT): single-precision
  arithmetic and Bend's `F32.show` for the OCaml references.
- `README.md`, `core.txt` and every `expected.txt`: written for this repository.

Per benchmark:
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

- `reference/nullable_array/walk.ml`: written for this repository from `benchmark.ml` (MIT): its "walk" groups on `Option_array` as a program, the path drawn from the LCG; built beside `option_array.ml`, its output is `nullable_array/walk/expected.txt`.
- `nullable_array/walk/walk.bend`, `walk_k.bend`: the Bend ports, written for this repository (MIT, `LICENSES/operf-micro-MIT`).

- `reference/fibonnaci/benchmark.ml`: copied unchanged apart from an origin header (MIT).
- `reference/fibonnaci/main.ml`: written for this repository (MIT): runs `benchmark.ml`'s fib as the port does; its output is `fibonnaci/expected.txt`.
- `reference/micro_bench_types.ml`, `.mli` (share/operf-micro/): copied unchanged apart from an origin header (MIT); the benchmark files `open` it, so the references link it.
- `fibonnaci/main.bend`: the Bend port, written for this repository (MIT, `LICENSES/operf-micro-MIT` for the program it ports).

- `reference/bigarray_rev/utils.ml`, `benchmark.ml`: copied unchanged apart from an origin header (MIT).
- `reference/bigarray_rev/main.ml`: written for this repository (MIT); its output is `bigarray_rev/expected.txt`.
- `bigarray_rev/main.bend`: the Bend port, written for this repository (MIT, `LICENSES/operf-micro-MIT`).

- `reference/list/benchmark.ml`: copied unchanged apart from an origin header (MIT).
- `reference/list/main.ml`: written for this repository (MIT); `./main GROUP` makes the group's `expected.txt`.
- `list/*/*.bend`: the Bend ports, written for this repository (MIT, `LICENSES/operf-micro-MIT`).

- `reference/sequence/benchmark.ml`: copied unchanged apart from an origin header (MIT).
- `reference/sequence/main.ml`: written for this repository (MIT); its output is `sequence/flat_map_fold/expected.txt`.
- `sequence/flat_map_fold/main.bend`: the Bend port, written for this repository (MIT, `LICENSES/operf-micro-MIT`).

- `reference/sieve/sieve.ml`: copied unchanged apart from an origin header; INRIA, Q Public License 1.0 (`LICENSES/ocaml-QPL-1.0`), as its header says.
- `reference/sieve/result.ml`: copied unchanged apart from an origin header (MIT).
- `reference/sieve/main.ml`: written for this repository (MIT); its output is `sieve/expected.txt`.
- `sieve/main.bend`: the Bend port, written for this repository (MIT; the program it ports is INRIA's, QPL 1.0).

- `reference/hamming/hamming.ml`: copied unchanged apart from an origin header; INRIA, Q Public License 1.0 (`LICENSES/ocaml-QPL-1.0`), as its header says.
- `reference/hamming/result.ml`: copied unchanged apart from an origin header (MIT).
- `reference/hamming/main.ml`: written for this repository (MIT); its output is `hamming/expected.txt`.
- `hamming/main.bend`: the Bend port, written for this repository (MIT; the program it ports is INRIA's, QPL 1.0).

- `reference/lens/benchmark.ml`: copied unchanged apart from an origin header (MIT).
- `reference/lens/lens.ml`, `lens.mli`: copied unchanged apart from an origin header; Alessandro Strada's MIT licence, as its header says (`LICENSES/operf-micro-lens-MIT`).
- `reference/lens/main.ml`: written for this repository (MIT); its output is `lens/expected.txt`.
- `lens/lens.bend`: the Bend port, written for this repository (MIT; it ports `benchmark.ml` (MIT, operf-micro) and `lens.ml` (MIT, Alessandro Strada)).

- `reference/vector_functor/vect_abstr.ml`, `vect_instantiation.ml`, `benchmark.ml`: copied unchanged apart from an origin header (MIT).
- `reference/vector_functor/main.ml`: written for this repository (MIT): the dot products in float32; `./main GROUP` makes the group's `expected.txt`.
- `vector_functor/*/*.bend`: the Bend ports, written for this repository (MIT, `LICENSES/operf-micro-MIT`).

- `reference/kahan_sum/kahan_sum.ml`, `kahan_sum.mli`, `main.ml`: copied unchanged apart from an origin header (MIT).
- `reference/kahan_sum/sum.ml`: written for this repository from `kahan_sum.ml` and `main.ml` (MIT): the two sums in float32 and prepare with the LCG, as a program; its output is `kahan_sum/expected.txt`.
- `kahan_sum/baseline.bend`, `array_fold.bend`: the Bend ports, written for this repository (MIT, `LICENSES/operf-micro-MIT`).

- `reference/bdd/bdd.ml`: copied unchanged apart from an origin header; INRIA's,
  under the Q Public License 1.0 (its own header; `LICENSES/ocaml-QPL-1.0`).
- `reference/bdd/bdd_run.ml`: written for this repository (MIT): the benchmark
  as a program, built beside `bdd.ml` and `reference/micro_bench_types.ml{i}`;
  its output is `bdd/expected.txt`.
- `bdd/main.bend`: the Bend port, written for this repository (MIT; the program
  it ports is under the QPL 1.0).

- `reference/boyer/boyer.ml`: copied unchanged apart from an origin header;
  INRIA's, under the Q Public License 1.0 (its own header; `LICENSES/ocaml-QPL-1.0`).
- `reference/boyer/boyer_run.ml`: written for this repository (MIT): the
  benchmark as a program, built beside `boyer.ml` and
  `reference/micro_bench_types.ml{i}`; its output is `boyer/expected.txt`.
- `reference/boyer/boyer_gen.py`: written for this repository (MIT): generates
  the data part of `boyer/main.bend` (heads, lemma table, substitution, term)
  from `boyer.ml`.
- `boyer/main.bend`: the Bend port, written for this repository (MIT; the
  program it ports is under the QPL 1.0).

- `reference/kb/terms.ml(i)`, `equations.ml(i)`, `orderings.ml(i)`, `kb.ml(i)`,
  `kbmain.ml`: copied unchanged apart from an origin header; INRIA's, under the Q
  Public License 1.0 (their own headers; `LICENSES/ocaml-QPL-1.0`).
- `reference/kb/result.ml`: copied unchanged apart from an origin header (MIT,
  `LICENSES/operf-micro-MIT`).
- `reference/kb/kb_run.ml`: written for this repository (MIT): the benchmark as
  a program, built beside the sources above and `reference/micro_bench_types.ml{i}`;
  its output is `kb/expected.txt`.
- `kb/main.bend`: the Bend port, written for this repository (MIT; the program
  it ports is under the QPL 1.0).

- `reference/fft/fft.ml`: copied unchanged apart from an origin header (INRIA, Q Public License 1.0, `LICENSES/ocaml-QPL-1.0`).
- `reference/fft/fft_f32.ml`: written for this repository: `fft.ml`'s `fft` and `test` copied (QPL 1.0, as a separate file beside the unchanged original) with every float operation in single precision (`open F32`) and `test` returning the error indices, plus a driver; built with `reference/f32.ml`, its output is `fft/expected.txt`.
- `fft/main.bend`: the Bend port, written for this repository (MIT; the program it ports is QPL 1.0).

- `reference/almabench/almabench.ml`: copied unchanged apart from an origin header (operf-micro's MIT; ALMABENCH is public domain, "No rights reserved").
- `reference/almabench/almabench_f32.ml`: written for this repository: `almabench.ml`'s code with every literal a float32, the Kepler test at 1e-6, and a driver; built with `reference/f32.ml`, its output is `almabench/expected.txt`.
- `almabench/main.bend`: the Bend port, written for this repository (MIT).

- `reference/nucleic/nucleic.ml`: copied unchanged apart from an origin header (INRIA, Q Public License 1.0, `LICENSES/ocaml-QPL-1.0`).
- `reference/nucleic/nucleic_f32.ml`: written for this repository: `nucleic.ml`'s code (QPL 1.0, as a separate file beside the unchanged original) with every literal a float32 (`open F32`) and a driver; built with `reference/f32.ml`, its output is `nucleic/expected.txt`.
- `nucleic/main.bend`: the Bend port, written for this repository (MIT; the program it ports is QPL 1.0); its data base is generated from `nucleic.ml`.

- `reference/num_analysis/benchmark.ml`, `simple_access.ml`, `simple_access_a.ml`, `rnd_access.ml`: copied unchanged apart from an origin header (operf-micro's MIT, `LICENSES/operf-micro-MIT`).
- `reference/num_analysis/k_means.ml`, `levinson_durbin.ml`, `lu_decomposition.ml`, `naive_multilayer.ml`: copied unchanged apart from an origin header (Akinori ABE, MIT, `LICENSES/operf-micro-num_analysis-MIT`).
- `reference/num_analysis/fft.ml`, `k_means_ds.ml`, `levinson_durbin_ds.ml`, `naive_multilayer_ds.ml`: copied unchanged apart from an origin header (no licence header of their own: operf-micro's MIT, `LICENSES/operf-micro-MIT`; the data sets' sources are in their headers).
- `reference/num_analysis/cplx.ml`: written for this repository (MIT): OCaml's `Complex` operations `fft.ml` uses, in single precision.
- `reference/num_analysis/fft_f32.ml`, `k_means_f32.ml`, `levinson_durbin_f32.ml`, `lu_decomposition_f32.ml`, `naive_multilayer_f32.ml`: written for this repository: the programs' functions copied (Akinori ABE's, MIT, or for `fft.ml` operf-micro's MIT, as separate files beside the unchanged originals) in single precision (`open F32`), with the changes listed above and a driver; built with `reference/f32.ml` (build line in each header), each one's output is `num_analysis/<name>/expected.txt`.
- `reference/num_analysis/simple_access_f32.ml`, `rnd_access_f32.ml`: written for this repository the same way from operf-micro's own files (MIT, `LICENSES/operf-micro-MIT`).
- `reference/num_analysis/gen_data.py`: written for this repository (MIT): generates the ports' data-set defs.
- `num_analysis/*/main.bend`: the Bend ports, written for this repository (MIT; the programs they port are Akinori ABE's, MIT, except `fft`, `simple_access` and `rnd_access`, operf-micro's MIT).
