# bend-benchmarks

Benchmark programs for Bend (bend2), gathered in one place for measuring the
compiler and runtime: Bend's own runtime suite, the Osprey compute kernels with
their Bend ports, the Perceus set ported to Bend, and respelled versions of some
of them. Every Bend program here builds with current bend2 and prints its
expected output (last checked on bendlang/bend main 0e2f38f7, 2026-11-22: 73 of 73).

Every source file starts with a header naming its origin, its licence and whether
it was changed. Data files (`expected.txt`, `bench.json`, READMEs) have no header;
the `ORIGIN.md` of their directory covers them. Licences are in `LICENSES/`.

## Layout

| directory | what | Bend programs | references | origin |
|---|---|---:|---|---|
| `bend-runtime/<name>/` | Bend's own runtime suite, the 17 programs the perf gate grades | 17 | twins in C, TypeScript, Lean (`main.c`, `main.ts`, `main.lean`) | bendlang/bend `bench/runtime`, Apache-2.0 |
| `osprey/<name>/` | the 22 Osprey compute kernels | 22 sequential (`bend/`), 17 forked (`bend-par/`) | `reference/`: Osprey, Rust, C, OCaml, Haskell, and some C3, Odin, Mojo | references from Nimblesite/osprey (MIT); Bend ports and the C3 / Odin / Mojo references from korulang/koru-benchmarks (MIT) |
| `perceus/<name>/` | the five Perceus paper programs (`rbtree`, `rbtree-ck`, `deriv`, `cfold`, `nqueens`), plus `rbtree-unsafe` and `rbtree-ck-unsafe`, Koka's own shape | 7 | `perceus/reference/<language>/`: Koka, C++, OCaml, Haskell, Swift, Java, Lean | ports written in the bend2 optimisation work; references from koka-lang/koka `test/bench`, Apache-2.0 |
| `respelled/<name>/` | the same algorithms written the way current Bend reads best: `queens` (3 versions), and `powmod`, `factorial`, `exprtree`, `pascal`, `isqrt`, `mutual`, `listops` | 10 | the original they respell | the bend2 optimisation work |
| `tools/` | `run.py` (build, run and check everything), `import.py` (how the tree was imported) | | | this repository, MIT |

## Running

    python3 tools/run.py ~/path/to/bend2-checkout                 # everything, one thread, GPU off
    python3 tools/run.py ~/path/to/bend2-checkout --filter perceus --time
    python3 tools/run.py ~/path/to/bend2-checkout --threads 10 --gpu on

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
`perceus` ports multiply every size by the length of `IO.args` (1 with no
arguments), so that no compiler sees a literal size and folds the work; run them
with no arguments. The `osprey` ports use fixed sizes and run for a few
milliseconds, so start-up (about 1 ms, 12M instructions) is a visible part of them.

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
- The `osprey` Bend ports were written for bend 2.0.5 and some of their comments
  are stale (mutual recursion is allowed under `@unsafe`; `Nat` is still 48-bit).

## Measuring

Lessons from the bend2 optimisation work: trust instructions retired over cycles
on a loaded machine; a cycles change at equal instructions needs a placement sweep
(shift the hot code over 16 positions in 4-byte steps) before it is believed, since
one tight loop lost 25% of its cycles to code placement alone on an M4; and the
M4's efficiency cores make parallel timings depend on where threads land.
