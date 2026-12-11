# closures

Programs that pass lambdas to defs. Bend closures are affine (called at most
once), so the idiomatic uses are continuations and one-shot callbacks: a pair read
through `pair.go(p, a => b => ...)`, a chain of `Result.bind`s, a lambda handed
through defs, a continuation a recursion passes on, and Base's own `List.any`,
`List.all` and `List.find`, which go on to the rest of the list through a lambda.
A lambda that captures variables cannot reach a def that calls it twice (`List.map`
and the like are `~` templates, whose lambdas must be closed and which already get
a copy per lambda), so there is no "map with a capturing lambda" here; `mapfold` is
that case as Bend writes it, a control.

The other suites underuse closures: the parallel-ml ports were respelled as helper
defs while being ported (palindrome ran 4.0 s with lambdas, 0.99 s with helper defs),
and among the 230 programs no closure is built in an innermost loop. This suite
keeps the closure spellings, and next to each a `helpers.bend` (or, for the three
ports, the `parallel-ml/` program) with the same work written as helper defs, which
bounds what compiling the closures away can gain.

All sizes take `IO.args` as the other ports do: run with no arguments.

| program | what | size | helper-def spelling |
|---|---|---|---|
| `palindrome` | parallel-ml's palindrome as first ported: hash reads through `pair.go`, `with.go`, `with2.go` lambdas | 1,000,000 characters | `parallel-ml/palindrome` |
| `wc` | parallel-ml's wc, the fold's two reads through `pair.go` lambdas | 100,000,000 characters | `parallel-ml/wc` |
| `delaunay-animation` | parallel-ml's delaunay-animation, 12 continuation helpers (points, cavity fill, remap, LZW) as `pair.go` / `at.go` lambdas | 20,000 points | `parallel-ml/delaunay-animation` |
| `pipeline` | three nested `Result.bind`s per reading, each lambda capturing the window, scale and index | 20,000,000 readings | `helpers.bend` |
| `twolevel` | a lambda capturing three variables, handed through `locate` to `cell`, called once | 30,000,000 points | `helpers.bend` |
| `cps` | Collatz walks by a recursion that passes its continuation on unchanged | 3,000,000 walks | `helpers.bend` |
| `search` | `List.any`, `List.all`, `List.find` per row (Base builds a closure per element) | 400,000 rows of 48 | `helpers.bend` |
| `pfor` | parallel tabulate with a lambda body, then a parallel block reduce whose fold reads through `pair.go` lambdas | 40,000,000 words | `helpers.bend` |
| `mapfold` | `List.map`, `List.filter`, `List.foldl` with closed template lambdas: no closure (control) | 300,000 rows of 64 | — |

`expected.txt`: the three ports print their `parallel-ml/` originals' expected
output. The others' was recorded from the closure spelling, and the helper-def
spelling prints the same, both built with bendlang/bend main (0e2f38f7) and with
`opt/integration` (bae64757); `pfor` is checked at 1 and 10 threads.

`delaunay-animation`'s quadtree leaves are array slices since 2026-12-11, as in
`parallel-ml/delaunay-animation` (one change to both, so the pair stays like for
like). On one cluster M4 then (main 7b935ffd, `opt/integration` 9bce56e6, median of
5) the closure spelling ran 5.29 s on main (5.00 s with the list leaves; 129.4G
instructions against 126.2G) and 1.26 s on `opt/integration` (unchanged), and
the helper-def spelling 1.74 s and 1.26 s. The table below is from before.

## Results (2026-11-23, one M4, one thread, GPU off)

bendlang/bend `opt/integration` (bae64757) against `opt/closure-elim` on
nicolas-abril/bend (closure elimination, stacked on it). Instructions and cycles are
medians of 5 runs under `/usr/bin/time -l`; "helper defs" is the helper-def spelling
on `opt/integration` (closure elimination leaves its C unchanged, except `pfor`'s).

| program | instructions, integration | closure-elim | helper defs | cycles, integration | closure-elim | helper defs |
|---|---:|---:|---:|---:|---:|---:|
| `palindrome` | 81.60G | 2.31G | 3.53G | 15.49G | 0.95G | 1.17G |
| `wc` | 60.77G | 3.60G | 3.25G | 11.37G | 0.54G * | 0.56G * |
| `delaunay-animation` | 113.97G | 19.95G | 21.40G | 19.80G | 4.96G | 5.12G |
| `pipeline` | 10.24G | 0.68G | 0.68G | 1.48G | 0.22G | 0.22G |
| `twolevel` | 11.48G | 1.19G | 1.18G | 1.74G | 0.31G | 0.31G |
| `cps` | 5.56G | 4.80G | 4.35G | 1.52G | 1.49G | 1.40G |
| `search` | 8.84G | 1.80G | 1.83G | 1.53G | 0.44G | 0.44G |
| `pfor` | 22.44G | 1.24G | 1.20G | 3.54G | 0.23G * | 0.23G * |
| `mapfold` | 2.87G | 2.87G (same C) | | | | |

\* P-core cycles, median of a 16-position placement sweep (2 rounds); the plain
medians of 5 (wc 1.20G against 0.59G, pfor 0.32G against 0.25G) did not repeat
under the sweep, which counts only runs on performance cores.

The closure spellings run as their helper-def spellings do, and palindrome and
delaunay-animation faster: the copies also take the call's type arguments, so a
generic `pair.go` reads its fields as words. `cps` keeps about 10%: its copy carries
the captured start through every step of the walk, which the helper spelling
applies once at the end.
