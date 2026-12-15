# bend-benchmarks

Benchmark programs for Bend (bend2), gathered in one place for measuring the
compiler and runtime: Bend's own runtime suite, and Bend ports of the Osprey
compute kernels, the Perceus set and the rest of Koka's benchmarks, Are We Fast
Yet, kostya/benchmarks, the Computer Language Benchmarks Game, MaPLe's parallel
ML suite, PolyBench/C and SciMark 2.0. 233 Bend programs; each builds with current bend2 and
prints its expected output (last checked on bendlang/bend main 0e2f38f7,
2026-11-22: 230 of 230 at one thread, about 6 minutes of run time on an M4).
`closures/` (2026-11-23) adds 14 programs that pass lambdas to defs, kept out of
the 233 the other notes count: 9 closure spellings and 5 helper-def spellings.
`scimark/` (2026-12-09) adds SciMark 2.0's five kernels, also kept out of the
233 (checked on bendlang/bend main 7ac3ae51: 5 of 5 at one thread).
`calx/` (2026-12-10) adds ten programs of calx's benchmark suite (CSV, logs,
text, objects, hash maps, sorting, word count, and three parallel kernels), also kept
out of the 233 (re-ported on Arrays the same day; checked on bendlang/bend main
24cb8940: 10 of 10 at one thread, the parallel three also at ten).
On 2026-12-11 twelve ports were re-ported where the reference's array is the
measured work, on Bend `Array`s instead of lists and cons `String`s (`clbg/pidigits`,
`reverse-complement`, `regex-redux`; `kostya/json`; `awfy/json`, `bounce`;
`osprey/listops`; `parallel-ml/interval-tree`, `nearest-nbrs`, `pure-nn`, `delaunay`,
`delaunay-animation`, and `closures/delaunay-animation` with it; each suite's README
says what changed), and three spellings were added beside them, which make the 233:
`kostya/json/list.bend` and `awfy/json/list.bend` (the list ports, kept as a test of
Bend's `String` and `List` handling) and `osprey/listops/bend/listops-array.bend`
(an array spelling beside Osprey's list workload). Each re-ported program and each
added spelling prints its expected output on bendlang/bend main 7b935ffd and
nicolas-abril/bend `opt/integration` 9bce56e6 at one thread, the parallel ones also
at ten.
`tacle/` and `operf-micro/` (2026-12-15) add three programs whose hot `match` is on a
datatype's tag with no pattern: TACLeBench's Huffman encoder and decoder, and
operf-micro's array of optional values; also kept out of the 233 (checked on
bendlang/bend main 7b935ffd and nicolas-abril/bend `opt/integration` 3487eead: 3 of 3
at one thread).

Later on 2026-12-15 `operf-micro/` grew to the whole of operf-micro (37 programs, 36
of them new): every benchmark of its 18 that Bend can express, and every group of a
benchmark that is distinct work in Bend (lists, Knuth-Bendix completion, BDDs, Boyer's
prover, lazy-stream Hamming numbers made strict, FFTs, almabench, nucleic and Akinori
ABE's numerical programs, in F32 where the OCaml is double); `operf-micro/README.md`
lists what was not ported and why (`format`, and two numerical programs that break in
single precision). Also kept out of the 233; checked on bendlang/bend main 7b935ffd and
nicolas-abril/bend `opt/integration` 8ffe1f67: 37 of 37 at one thread.

Later on 2026-12-15 `tacle/` grew to the whole of TACLeBench that Bend can express and
its licences allow (57 programs, 55 of them new): all 29 kernels (sorts, searches,
float and fixed-point DSP, matrix kernels, fdlibm's float math, MD5, SHA), 21 of the 23
sequential programs (speech, image and video codecs, AES, DES, statecharts, a Petri
net, Dijkstra, anagrams, ammunition's bignums), both apps (a lift and a power-window
controller), and from the parallel set DEBIE, ROSACE's two meaningful threads and
PapaBench's autopilot and fly-by-wire, each repeated over a varied input to run about a
second; `tacle/README.md` lists what was not ported and why (`epic` and `susan` for
their licences, three ROSACE threads that compute nothing on their own, and `test/`'s
three analyser tests). Also kept out of the 233; checked on bendlang/bend main 7b935ffd
(57 of 57 at one thread) and nicolas-abril/bend `opt/integration` 8ffe1f67 (56 of 57:
clang crashes in its backend on the C that integration emits for `tacle/debie`).

`run.py` runs a core set of 76 (102 with `closures/`, `scimark/`, `calx/`, `tacle/` and `operf-micro/`) by default: one program per kind of work, so that
a test run stays short and does not repeat itself. Each suite's `core.txt` says
which programs are core and why the others are left out; `--set all` runs all 356.

Every source file starts with a header naming its origin, its licence and whether
it was changed. Data files (`expected.txt`, `bench.json`, READMEs) have no header;
the `ORIGIN.md` of their directory covers them. Licences are in `LICENSES/`.

## Layout

| directory | what | programs (core / all) | references | origin |
|---|---|---:|---|---|
| `bend-runtime/` | Bend's own runtime suite, the programs the perf gate grades | 17 / 17 | twins in C, TypeScript, Lean | bendlang/bend `bench/runtime`, Apache-2.0 |
| `osprey/` | the 22 Osprey compute kernels: small recursive and loop kernels | 23 / 40 (23 sequential in `bend/`, among them `listops`' array spelling, 17 forked in `bend-par/`) | Osprey, Rust, C, OCaml, Haskell, some C3, Odin, Mojo | references from Nimblesite/osprey (MIT); Bend ports and C3 / Odin / Mojo from korulang/koru-benchmarks (MIT) |
| `perceus/` | the five Perceus paper programs, plus two `-unsafe` spellings in Koka's shape | 5 / 7 | Koka, C++, OCaml, Haskell, Swift, Java, Lean | koka-lang/koka `test/bench`, Apache-2.0 |
| `koka-extra/` | Koka's other benchmarks and the FP^2 fully-in-place programs: red-black deletion, sorts, splay and finger trees, zipper traversals | 5 / 17 | Koka and every other version in the Koka repository; C or Python transcriptions where none exists | koka-lang/koka `test/bench`, `test/fip`, `test/perf`, Apache-2.0 |
| `awfy/` | Are We Fast Yet: the object-oriented macro benchmarks (Richards, DeltaBlue, CD, Havlak, JSON) and the micro ones | 6 / 15 (`json` with its list spelling) | JavaScript (Richards and DeltaBlue not copied, licence unclear) | smarr/are-we-fast-yet; MIT, BSD-3, Apache-2.0 per program |
| `kostya/` | kostya/benchmarks: a Brainfuck interpreter, Base64, JSON, matmul, primes | 2 / 6 (`json` with its list spelling) | Haskell, OCaml, C, C++, JavaScript | kostya/benchmarks, MIT |
| `clbg/` | the Computer Language Benchmarks Game, all ten programs | 6 / 10 | C, OCaml, GHC, Python; `float` copies of the C for the F32 ports | benchmarksgame-team/benchmarksgame, BSD-3 |
| `parallel-ml/` | MaPLe's parallel ML suite: 81 of its 87 benchmarks (sorting, geometry, graphs, text, numerics, audio and image) | 8 / 81 | the MaPLe sources and mpllib; a sequential C version of each, which made `expected.txt` | MPLLang/parallel-ml-bench and mpllib, MIT |
| `polybench/` | PolyBench/C 4.2.1, all 30 loop-nest kernels | 4 / 30 | the PolyBench C, built to print the port's hash | PolyBench/C 4.2.1-beta, Ohio State licence |
| `scimark/` | SciMark 2.0, its five kernels: FFT, SOR, Monte Carlo, sparse matrix-vector product, LU with pivoting | 3 / 5 | SciMark's C; a `float` copy of its kernels with a driver, which made `expected.txt` | NIST SciMark 2.0 (ANSI C, `scimark2_1c.zip`), public domain |
| `calx/` | ten programs of calx's suite: a CSV report, log analysis, building and splitting text, many small objects, hash maps, sorting, word count; parallel mandelbrot, spectral-norm and a float sum (`files` not ported: Bend's IO cannot make or remove folders and files) | 4 / 10 | C, Calx, Go, Rust, Python; `float` copies of the parallel C; `inputs.c`, calx's input generator in C | ellipog/calx `bench/suite`, MIT |
| `tacle/` | TACLeBench, the WCET suite: small integer and float kernels (sorts, searches, filters, FFT, matrix inversion, fdlibm's `cosf`, MD5, SHA), speech, image and video codecs (ADPCM, G.723, GSM, JPEG, H.264, MPEG-2 motion estimation), AES and DES, Huffman coding, generated control code (statecharts, Simulink, a Petri net), and three embedded controllers (DEBIE, ROSACE, PapaBench) on simulated hardware (`epic` and `susan` not ported: their licences) | 10 / 57 | TACLeBench's C; copies with a driver that runs them many times over a varied input, which made `expected.txt` | tacle/tacle-bench at c6a0d73e47; a licence per program (free-use notices, MIT, BSD, ISC, IJG, GPL, LGPL, the debie1 terms; see `tacle/ORIGIN.md`) |
| `operf-micro/` | operf-micro, OCamlPro's OCaml micro-benchmarks: lists, a sieve, Hamming numbers, BDDs, Boyer's prover, Knuth-Bendix completion, arrays of optional values, FFTs, almabench, nucleic, Kahan sums, closures in records, numerical analysis (k-means, LU, Levinson-Durbin, a small neural network) | 4 / 37 | operf-micro's OCaml; copies that run it as a program, in single precision where the port is F32, which made `expected.txt` | OCamlPro/operf-micro, MIT; its OCaml test-suite programs INRIA's QPL 1.0; Akinori ABE's (MIT); lens.ml Alessandro Strada's (MIT) |
| `respelled/` | programs from the suites above written the way current Bend reads best: `queens` (3 versions), `powmod`, `factorial`, `exprtree`, `pascal`, `isqrt`, `mutual`, `listops` | 0 / 10 | the program they respell | the bend2 optimisation work |
| `closures/` | programs that pass lambdas to defs: the closure spellings of parallel-ml's palindrome, wc and delaunay-animation, and six written for the suite (bind chains, a lambda through two defs, a continuation a recursion passes on, Base's searches, a parallel loop with a lambda body, and a closure-free control), each but the control with a helper-def spelling | 5 / 14 (9 closure spellings, 5 `helpers.bend`) | the helper-def spellings | parallel-ml ports (MIT); the rest this repository, MIT |
| `tools/` | `run.py` (build, run and check), `import.py` (how the first four suites were imported) | | | this repository, MIT |

Each suite's `ORIGIN.md` gives the exact upstream commit and licence of every file,
and its `README.md` lists, per program, the size it runs at, every deviation from
the original and how `expected.txt` was checked. The ports in `koka-extra/`,
`awfy/`, `kostya/`, `clbg/`, `parallel-ml/`, `polybench/`, `scimark/`, `calx/`, `tacle/` and `operf-micro/` were written for
this repository.

## Running

    python3 tools/run.py ~/path/to/bend2-checkout                 # the 76 core programs, one thread, GPU off
    python3 tools/run.py ~/path/to/bend2-checkout --set all       # all 356
    python3 tools/run.py ~/path/to/bend2-checkout --filter perceus --time
    python3 tools/run.py ~/path/to/bend2-checkout --threads 10 --gpu on
    python3 tools/run.py ~/path/to/bend2-checkout --set all --list  # print the selection only

`run.py` compiles each program to C with the checkout's `bend2/main.ts`, builds it
with `cc -std=c11 -O3 -w` (the flags of `bend file.bend -o file`), runs it with
`+RTS --threads N --gpu off|on -RTS`, and compares stdout with the `expected.txt`
next to it (or one level up). `--time` adds instructions retired, cycles and peak
memory from macOS `/usr/bin/time -l`. It needs `bun` and a C compiler.

One program by hand:

    bun <bend2>/bend2/main.ts perceus/rbtree/main.bend -o x.c
    cc -std=c11 -O3 -w x.c -o x -lpthread
    ./x +RTS --threads 1 --gpu off -RTS

Sizes. The `bend-runtime` programs run at the size their header calls big. The
ports written for this repository (`perceus` and every suite after it in the table)
take their size from `IO.args` (most multiply a base size by its length, which is
1 with no arguments: the size `expected.txt` holds), so that no compiler
sees a literal size and folds the work; run them with no arguments (but see input
files below). They are sized
to run for 0.5 to 3 s on one M4 thread (`kostya/bf` takes 5 s, `clbg/pidigits` 3.5 s at the Benchmarks Game's 10,000 digits); each suite's README gives the upstream size
next to the one used. The `osprey` ports use fixed sizes and run for a few
milliseconds, so start-up (about 1 ms, 12M instructions) is a visible part of them.

Input files. A program that reads files, as its reference does, has an
`args.txt` beside it: its command-line arguments on one line, `$INPUTS` standing
for its suite's input directory. Before the first such program of a suite,
`run.py` runs `<suite>/inputs.sh DIR`, which makes the suite's files in `DIR`
(`--inputs ROOT`, default `~/.cache/bend-benchmarks/inputs`, gives `DIR =
ROOT/<suite>`; files already there are kept), and then runs the program with
those arguments after `-RTS`. The files are not committed (calx's are about
250 MB). Today `calx/` has them (`csv`, `logs`, `wordcount`, `sort`,
`hashmap`; see `calx/README.md`), `kostya/` (`json`'s 57.6 MB document; see
`kostya/README.md`), and `clbg/` (`reverse-complement` and `regex-redux` read
fasta's output, 264 MB, written by the C fasta reference; see `clbg/README.md`). By hand:

    sh calx/inputs.sh /tmp/calx-in
    ./x +RTS --threads 1 --gpu off -RTS /tmp/calx-in/words.txt   # calx/wordcount

The parallel ports (`parallel-ml/`, `osprey/*/bend-par/`) are checked at 1 and at
10 threads; `polybench/` and most other ports are sequential.

## Comparing with the references: what is not like for like

Measured during the bend2 optimisation work (one M4, one thread). Read these
before drawing conclusions from a ratio to a reference:

- `bend-runtime/raytrace`: the C twin built with plain `-O3` fuses multiply-adds
  and prints a different checksum; with `-ffp-contract=off` it prints Bend's
  number and runs at Bend's speed.
- `bend-runtime/merkle`: the twin's `#pragma clang loop unroll_count(6)` is the
  whole gap; without it the twin runs at Bend's speed.
- `bend-runtime/nbody` and `raytrace`: the twins print numbers that differ from
  Bend's.
- `bend-runtime/mandelbrot`: Bend has no signed shift, so the program spells
  `asr8` in a way clang does not fold; the twin uses `(int32_t)v >> 8`.
- `bend-runtime/queens`: the port's tagged `Stats` accumulator costs about 15% of
  cycles on main; `respelled/queens/r1.bend` is the same search with a pair.
- `osprey/powmod`, `factorial`, `exprtree`: the ports emulate `(a*b) mod p` with a
  30-step doubling loop because `Nat` stops at 2^48 - 1 and Bend has no 64-bit
  integer; `respelled/` has a two-limb multiply (powmod 2.7x of C instead of 41x).
- `osprey/pascal`: the port recurses past `k == n`; `respelled/pascal` follows the
  reference.
- `osprey/mutual`: the port folds the two functions into one def that clang
  collapses, so it does less work than the reference; `respelled/mutual` is the
  reference's shape.
- `osprey/coins`, `ackermann`: same work as the C references, but the references
  lose a factor of 4 to 7 to deep recursion (the return predictor); a C version
  with an explicit stack is the fairer comparison.
- `perceus`: the C++ `rbtree` is a mutable `std::map`; the C++ `deriv`, `cfold`
  and `nqueens` never free; the C++ `rbtree-ck` copies the whole map per
  checkpoint and has no working version at the full size. OCaml, Haskell and
  Java do not free `rbtree-ck`'s checkpoints.
- `perceus/rbtree-ck`: the program keeps every fifth tree alive and nothing reads
  them; a compiler that drops dead values (bend2 draft #2223) removes what the
  program is built to stress.
- Bend has no 64-bit float or integer. Every port of a `double` program computes in
  F32, and its `expected.txt` comes from a `float` copy of the reference, so it
  differs from the original's output: `clbg/mandelbrot` (762 of 36M pixels),
  `clbg/spectral-norm` and `n-body` (printed to 5 and 4 decimals), `awfy/mandelbrot`
  (18, not 191), `awfy/nbody`, `parallel-ml/linefit` (`correct? no`), all of
  `polybench` and `scimark`. 64-bit hashes became 32-bit ones (`parallel-ml`: mpllib's own
  `hash32`).
- Outputs too big for `expected.txt` are printed as a byte count and FNV-1a hash:
  `clbg/fasta`, `reverse-complement`, `mandelbrot`; `clbg/digest.c` computes the same
  from a reference's output. `parallel-ml`, `polybench` and `scimark` print a hash of the
  result where the original prints nothing checkable (SciMark prints Mflops).
- Inputs are generated in the program, not read: `clbg/k-nucleotide`
  (fasta's generator), `parallel-ml/tokens`,
  `seam-carve` and the graph benchmarks (mpllib's generators, not the files MaPLe's
  harness reads).
- Some ports run below the upstream size, to stay near a second:
  `clbg/fannkuch-redux` (11, not 12), `k-nucleotide`, `regex-redux` (fasta's output
  at 1,000,000, not 5,000,000), `n-body` (5M steps).
- `clbg/pidigits` and `regex-redux` bring their own bignum and regex engine, written
  in Bend; the references call GMP and a regex library.
- `koka-extra`: Koka was not installed; each output was checked against the
  repository's other-language versions or a C or Python transcription. Koka's
  effect-handler benchmarks (`counter`, `mstate`) are not ported.
- `parallel-ml`: MaPLe was not installed; each output was checked against a
  sequential C version written from the SML. Scheduler findings from the ports
  (round-based algorithms that do not speed up with threads, closures in hot loops)
  are in its README.
- `awfy/storage`, like `perceus/rbtree-ck`, builds a structure nothing reads.
- `calx`: the ports generate their input in the program with calx's generator
  (xorshift64* on two `U32` halves; `calx/inputs.c` writes the same files for the C);
  that generation is part of the Bend run and not of the C's. Where the C works on an
  array (its byte buffers, its hash tables' slots, the arrays it sorts) the port uses a
  Bend `Array` (a byte a `U32` slot), with the C's hash tables and a merge sort where
  the C calls `qsort`; records stay datatypes. `parmandel`, `parspectral` and `parsum`
  are F32, checked against `float` copies of the C; only `parsum` runs below calx's
  size.
- The `osprey` Bend ports were written for bend 2.0.5 and some of their comments
  are stale (mutual recursion is allowed under `@unsafe`; `Nat` is still 48-bit).

## Measuring

On a shared machine, run every heavy command (a bun emit, a C build, a benchmark
run) through `tools/heavy.sh SECONDS [MEGABYTES] -- command...`: it takes a lock
so that one heavy command runs at a time, waits until enough memory is free, and
caps the run's time and resident memory (default 4096 MB; it needs
`supgen-bend/limit`). Emitting the larger programs with bun takes 4-7 GB unless
`BUN_JSC_forceRAMSize=3000000000` is set (same output, about 3.7-4.9 GB on
`perceus/deriv`).


Lessons from the bend2 optimisation work: trust instructions retired over cycles
on a loaded machine; a cycles change at equal instructions needs a placement sweep
(shift the hot code over 16 positions in 4-byte steps) before it is believed, since
one tight loop lost 25% of its cycles to code placement alone on an M4; and the
M4's efficiency cores make parallel timings depend on where threads land.
