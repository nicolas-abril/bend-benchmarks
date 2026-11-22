# Origin

Koka's benchmarks and fully-in-place programs other than the five Perceus
programs (which are in `perceus/`), from https://github.com/koka-lang/koka at commit
b66091b2a5a7ea20c5ed9498ad1e1f03caee9589, the commit `perceus/` uses (Apache-2.0,
copyright Microsoft Research, Daan Leijen; `LICENSES/koka-Apache-2.0`):

- `test/bench/koka/` and the other languages' versions beside it
  (`test/bench/{haskell,ocaml,cpp,swift,java,lean}/`): the benchmarks of the
  Perceus paper (PLDI 2021) and of "Reference Counting with Frame-Limited
  Reuse" (ICFP 2022).
- `test/fip/src/`: the benchmarks of "FP^2: Fully in-Place Functional
  Programming" (Lorenzen, Leijen, Swierstra; ICFP 2023), with their C and C++
  versions.
- `test/perf/`: Koka's set and heap performance tests (the splay tree).

`<name>/reference/` holds the Koka source and every other version of it in that
repository, copied unchanged apart from an origin header, plus, where no version
in another language exists, a C or Python transcription of the Koka source
written for this repository to check the output (its header says so). The Bend
ports (`<name>/main.bend`) were written for this repository; `README.md` lists
every deviation and how each `expected.txt` was checked (Koka itself is not
installed here).
