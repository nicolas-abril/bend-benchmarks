# operf-micro in Bend

Ports of operf-micro, OCamlPro's micro-benchmarks for the OCaml compiler
(https://github.com/OCamlPro/operf-micro at 037f56c493, 2025-01-08, its latest
commit; see `ORIGIN.md`): every one of its 18 benchmarks that Bend can express,
and within each benchmark every group (and spelling) that is distinct work in
Bend. 37 programs. Not ported: `format`, two `num_analysis` programs that do not
survive single precision, and the spellings that are the same Bend code as a
ported one (each benchmark's section names them; the full list is at the end).

Bend has no 64-bit float or integer: the float programs compute in F32 and the
integer ones in `U32` (or in limbs where a value needs more). Every
`expected.txt` is the output of an OCaml reference under `reference/`, built
with OCaml 4.10.2 (flambda) `ocamlfind ocamlopt`: the upstream code where the
port computes what it computes, or a copy written for this repository where it
had to change (an LCG for `Random`, single precision, a driver that runs the
benchmark and prints a check). The single-precision references `open F32`
(`reference/f32.ml`): every operation is done in double and rounded to
float32, which is exact for `+ - * /` and `sqrt`, and the library functions are
the double ones rounded, as Bend's C runtime computes them; `F32.show`'s
printing is copied too. Upstream files are kept unchanged apart from an origin
header (the INRIA ones are under the QPL 1.0, which asks for that); changes are
in separate files. Several references share `reference/micro_bench_types.ml{,i}`
(operf-micro's harness types, unchanged).

operf-micro times one call of a benchmark function per measurement, at sizes
from a range; each port runs the function many times (a base count times the
number of command-line words, 1 with none) and prints a check of its results.
Every repetition depends on the run's index or on the previous run's result,
so that no compiler can compute one run and reuse it (bend2's
`opt/integration` hoists a pure call repeated with the same arguments out of a
benchmark loop: the first list ports ran 1/250 of their work there).
Times are one M4 core, the cluster minis: Bend at `+RTS --threads 1 --gpu off
-RTS` built with `cc -std=c11 -O3`; the reference column is OCaml on the
(loaded) development Mac, double precision unless it says otherwise.

| program | core | follows | size (no arguments) | Bend, 1 thread | reference |
|---|---|---|---|---:|---:|
| `nullable_array` | yes | `nullable_array/benchmark.ml`, "sum 0.30" on `Option_array` | 100,000 slots, 30,000 values, 16,000 sums | 0.84 s | 4.4 s (`sum.ml`, OCaml 4.10 `ocamlopt`, on a loaded machine) |
| `nullable_array/walk/walk` | yes | `nullable_array/benchmark.ml`, "walk 1.00" / "option_array" | 100,000 slots, a 99,998-step path, 1,500 walks | 0.98 s | 1.05 s (`walk.ml`) |
| `nullable_array/walk/walk_k` | no (walk with two closures a step) | the same, "option_array_k" | the same | 2.15 s | (the same run) |
| `fibonnaci` | no (osprey/fib) | `fibonnaci/benchmark.ml`, "fib" | fib 40, 39, 40, 39, 40 | 0.97 s | 1.01 s (`reference/fibonnaci/main.ml`) |
| `bigarray_rev` | no (polybench, clbg reverse-complement) | `bigarray_rev/utils.ml`, "reverse int bigarray" | 10,000,000 values, 625 reversals | 0.91 s | 38.16 s (`utils.ml`'s polymorphic Bigarray access) |
| `list/interval/direct` | no (list building and folding: osprey/listops, koka-extra, perceus) | `list/benchmark.ml`, "interval" / "direct" | interval k (k + 1,000,000) for run k, 250 runs | 1.21 s | 6.56 s |
| `list/interval/tail_rec` | no (list building and folding: osprey/listops, koka-extra, perceus) | `list/benchmark.ml`, "interval" / "tail_rec" | interval k (k + 1,000,000) for run k, 250 runs | 1.02 s | 3.80 s |
| `list/rev/main` | no (list building and folding: osprey/listops, koka-extra, perceus) | `list/benchmark.ml`, "rev" / "rec" | 1,000,001 elements, 250 chained runs | 1.10 s | 4.22 s |
| `list/map/direct` | no (list building and folding: osprey/listops, koka-extra, perceus) | `list/benchmark.ml`, "map succ" / "direct" | 1,000,001 elements, 250 chained runs | 1.25 s | 8.36 s |
| `list/map/tail_rec` | no (list building and folding: osprey/listops, koka-extra, perceus) | `list/benchmark.ml`, "map succ" / "tail_rec" | 1,000,001 elements, 250 chained runs | 1.19 s | 8.69 s |
| `list/rev_map/main` | no (list building and folding: osprey/listops, koka-extra, perceus) | `list/benchmark.ml`, "rev_map succ" / "rev_map_tail_rec succ" | 1,000,001 elements, 250 chained runs | 1.09 s | 4.43 s |
| `list/fold_left/main` | no (list building and folding: osprey/listops, koka-extra, perceus) | `list/benchmark.ml`, "fold_left add" / "tail_rec" | 1,000,001 elements, 2,500 runs, each from the last total | 0.92 s | 4.03 s |
| `list/fold_left_float/main` | no (list building and folding: osprey/listops, koka-extra, perceus) | `list/benchmark.ml`, "fold_left add_float" / "tail_rec" | 1,000,001 elements, 1,500 runs, each from the last total | 0.98 s | 13.29 s (float32 emulated: not comparable) |
| `sequence/flat_map_fold` | no (a counted double loop, as polybench's) | `sequence/benchmark.ml`, "flat_map_fold" / "baseline" | n = 130,000 | 0.95 s | 25.08 s (also runs the `Sequence` spelling) |
| `sieve` | no (osprey/primes, kostya primes) | `sieve/sieve.ml`, "Eratosthene" | max 50,000 + k for run k, 1,200 runs | 1.11 s | 3.43 s |
| `hamming` | no (overlaps the collection, as the owner noted) | `hamming/hamming.ml`, "hamming_test" | 20,001 numbers, 4,000 runs | 1.11 s | 22.17 s |
| `lens` | no (closures: `closures/` covers them; here records of closures built and called once each) | `lens/benchmark.ml` and `lens.ml`, "rect_area" / "lens" | 16,000,000 rects | 1.01 s | 0.27 s |
| `vector_functor/vec2_record/functor` | no (an F32 sum loop of a few multiplies; the spellings are the same code) | `vector_functor/vect_abstr.ml`, "vec2 record dot product" / "functor" | 2,000,000,000 vectors | 1.13 s | 34.11 s (float32 emulated: not comparable) |
| `vector_functor/vec2_record/direct` | no (an F32 sum loop of a few multiplies; the spellings are the same code) | `vector_functor/vect_abstr.ml`, "vec2 record dot product" / "direct" | 2,000,000,000 vectors | 1.13 s | 34.11 s (float32 emulated: not comparable) |
| `vector_functor/vec2_tuple/main` | no (an F32 sum loop of a few multiplies; the spellings are the same code) | `vector_functor/vect_abstr.ml`, "vec2 tuple dot product" / "(functor)" | 2,000,000,000 vectors | 1.13 s | 34.42 s (float32 emulated: not comparable) |
| `vector_functor/vec3_tuple/main` | no (an F32 sum loop of a few multiplies; the spellings are the same code) | `vector_functor/vect_abstr.ml`, "vec3 tuple dot product" / "(functor)" | 2,000,000,000 vectors | 1.16 s | 47.19 s (float32 emulated: not comparable) |
| `vector_functor/vec3_record/main` | no (an F32 sum loop of a few multiplies; the spellings are the same code) | `vector_functor/vect_abstr.ml`, "vec3 record dot product" / "(functor)" | 2,000,000,000 vectors | 1.16 s | 46.55 s (float32 emulated: not comparable) |
| `kahan_sum/baseline` | no (polybench/scimark float loops over an array) | `kahan_sum/kahan_sum.ml`, "kahan_sum" / "baseline" | 1,000,000 floats, 600 sums | 1.17 s | 23.95 s (float32 emulated: not comparable) (`sum.ml`, both) |
| `kahan_sum/array_fold` | no (the same loop with a record accumulator) | the same, "array_fold" | the same | 1.17 s | |
| `bdd` | no (overlaps the collection: hash-consing and memo tables, as the owner noted) | `bdd/bdd.ml`, its "build" group (hwb n) with its check, which is the "eval" group's work | hwb 20 (26,116 nodes), built 16 times | 1.5-1.75 s (cluster M4 minis) | 0.49 s (`bdd_run.ml`, OCaml 4.10.2+flambda `ocamlopt`) |
| `boyer` | no (unification and rewriting over terms: `kb`) | `boyer/boyer.ml`, its one function (`tautp (apply_subst subst term)`) | 320 proofs | 1.75-1.85 s (cluster M4 minis) | 0.83 s user (`boyer_run.ml`, OCaml 4.10.2+flambda `ocamlopt`) |
| `kb` | yes | `kb/kbmain.ml` with `terms.ml`, `equations.ml`, `orderings.ml`, `kb.ml`: its one function ("kb geom_rules") | 100 completions | 2.0 s (cluster M4 minis) | 0.85 s user (`kb_run.ml`, OCaml 4.10.2+flambda `ocamlopt`) |
| `fft` | no (scimark's FFT) | `fft/fft.ml`, its `test` at 2^20 points | 2^20 points (two arrays of 2^21 F32 slots), 12 tests | 1.07 s | 1.43 s (double, unchanged `fft.ml` driven 12 times at 2^20, OCaml 4.10 `ocamlopt`, loaded machine) |
| `almabench` | no (scalar float and trigonometry: clbg/n-body, bend-runtime/raytrace, polybench) | `almabench/almabench.ml`, `run` | 250,000 days x 8 planets | 1.10 s | 0.99 s (double, unchanged `almabench.ml`'s `run` for 250,000 days, OCaml 4.10 `ocamlopt`, loaded machine) |
| `nucleic` | yes | `nucleic/nucleic.ml`, `run` (the pseudoknot problem) | 80 searches (50 solutions each) | 0.76 s | 0.16 s (double, unchanged `nucleic.ml`'s `run` 80 times, OCaml 4.10 `ocamlopt`, loaded machine) |
| `num_analysis/fft` | no (the radix-2 complex FFT; `fft` and scimark's FFT cover it) | `num_analysis/fft.ml`, "fft" (`Fft.main`) | 2^20 points, 50 runs | 1.43 s | 48.94 s (boxed `Complex.t` records) |
| `num_analysis/k_means` | no (bend-runtime/kmeans is the same clustering) | `num_analysis/k_means.ml`, "k-means" | the data set's 4,990 samples (as upstream), 6,000 runs | 1.05 s | 19.66 s |
| `num_analysis/levinson_durbin` | no (an O(n^2) recursion over F32 arrays; polybench's durbin is the same algorithm) | `num_analysis/levinson_durbin.ml`, "levinson-durbin" | order 1,000 (upstream: 1,000 to 10,000) for the five recordings, 120 runs | 1.09 s | 2.28 s |
| `num_analysis/lu_decomposition` | no (LU with pivoting: polybench/lu, scimark/lu, parallel-ml/lu) | `num_analysis/lu_decomposition.ml`, "lu-decomposition" | the file's 2730 x 18 matrix (as upstream), 12 runs | 1.01 s | 4.29 s |
| `num_analysis/naive_multilayer` | no (a small dense network trained by backpropagation: parallel-ml/pure-nn) | `num_analysis/naive_multilayer.ml`, "naive-multilayer" | 1,000 epochs over the data set's 351 samples (as upstream), 4 runs | 0.70 s | 4.94 s |
| `num_analysis/rnd_access` | no (a branch on a random bit over an array; a microbenchmark of OCaml's array access) | `num_analysis/rnd_access.ml`, "rnd-access" | 1,000,000 booleans (upstream: 1M to 2M), 200 runs | 0.71 s | 2.10 s |
| `num_analysis/simple_access` | no (an array build and sum; a microbenchmark of OCaml's float arrays) | `num_analysis/simple_access.ml`, "simple-access" | 1,000,000 rows of 9 (upstream: 1M to 2M), 400 runs | 0.99 s | 18.38 s (a 9-float array allocated per row) |

`core.txt` holds the four programs no other suite covers: the unpredictable
match on an optional value (`nullable_array`), a pointer chase through an array
of optional values (`nullable_array/walk/walk`), Knuth-Bendix completion
(`kb`) and a backtracking search over large float records (`nucleic`). The
others repeat kinds of work the collection already has; the core column names
which.

## nullable_array (sum)

Fills an array of 100,000 `None`s with `Some i` at 30,000 slots i: the first
30,000 of a Fisher-Yates shuffle of 0..99,999, as the reference's
`random_selection`. Then sums the array 16,000 times, walking it in order and
matching each slot (`None` adds nothing, `Some v` adds v), as `Option_array`'s
`iteri_sparse` with `sum`'s function. The array is an `Array<Maybe<&2, U32>>`
(the reference's array; it holds each `Maybe` unboxed, a tag and a value), of
2^17 slots, the first 100,000 used.

Deviations:
- The shuffle draws from an LCG (s' = s * 1664525 + 1013904223 mod 2^32, a draw
  below n is (s' >> 8) mod n, seeded with the size), not OCaml's
  `Random.State`, so that the port draws the same slots;
  `reference/nullable_array/sum.ml` is the reference with that LCG, and its
  output is `expected.txt`.
- The reference times one sum per measurement under operf-micro's harness and
  checks it; the port runs 16,000 sums and prints the size, the number of
  values, one sum and the total of all sums mod 2^32.
- Values are `U32` (OCaml's `int`); the sum of one pass, 1,501,240,138, fits.

## nullable_array/walk

An array of 100,000 optional values holding one random path
(`prepare_random_path` at density 1.0): slot 0 holds Some (s0 + 1), slot
s_i + 1 holds Some (s_(i+1) + 1) along a random permutation s of
0 .. 99,997 (a Fisher-Yates shuffle, its first 99,998), None elsewhere. A
walk follows the path from slot 0 until a None and counts its steps; 1,500
walks. `walk.bend` matches on each slot (`walk`); `walk_k.bend` hands each slot
to one of two closures (`walk_k`: `Option_array.get_k a i none some`). Prints
the size, one walk's length and the total of the lengths.

Deviations:
- The permutation draws from the LCG of `nullable_array/main.bend`, seeded
  with the size, not `Random.State`; `reference/nullable_array/walk.ml` is the
  reference with that LCG, and its output is `walk/expected.txt`.
- Density 1.0 only: the 0.30 and 0.01 groups are the same walk, shorter.
- The walks are `@unsafe` (they follow the path, not a pattern-matched part).
  In `walk_k` the array goes into the continuation that runs (a closure may
  not capture it and leave it to the other), and the continuations capture the
  count.
- `walk_k` runs about twice as long as `walk`: its closures are built on the
  heap each step.

Not ported: the `Nullable_array_marker` and `Nullable_array_closure` versions
(an `Obj.magic` marker for None; the closure one is commented out upstream).

## fibonnaci

`fib n = if n < 2 then 1 else fib (n-1) + fib (n-2)` on U32 (OCaml's int;
fib 40 = 165,580,141 fits): run k computes fib (40 - k mod 2) (40 is the
top of operf-micro's "Long" range, 29-40), five runs, so that no run
repeats the one before (a compiler may compute identical pure calls once,
and opt/integration did). Prints n, the runs and the total of the results
mod 2^32.

Deviations:
- U32 for OCaml's int, and the recursion is `@unsafe` (it recurses on n - 1
  and n - 2, not on a pattern-matched part).
- operf-micro times one fib i per measurement for i in its ranges; the port
  runs five (times the number of command-line words).
- `expected.txt` is the output of `reference/fibonnaci/main.ml`, which runs
  `benchmark.ml`'s (unchanged) fib.

## bigarray_rev

An array of 10,000,000 integers, a[i] = i (`create_int`), reversed in place
625 times by `utils.ml`'s rev: for i = 0 to (n - 1) / 2, swap a[i] and
a[n - 1 - i]. Prints the size, the reversals, the first and last values and
a checksum (the sum of a[i] * (i + 1) mod 2^32).

Deviations:
- A Bend `Array<U32>` (2^24 slots, the first 10,000,000 used) for the
  Bigarray. The "reverse int32 bigarray" group is the same program in Bend
  (both element types are U32), so it is not ported separately.
- operf-micro times one reversal per measurement (sizes up to 100,000,000);
  the port runs 625 at 10,000,000 (in its "Longer" range, 1,000,001 to
  100,000,000).
- `expected.txt` is the output of `reference/bigarray_rev/main.ml`, which
  calls `utils.ml`'s (unchanged) create_int and rev.

## list

operf-micro's list functions, each group of `list/benchmark.ml` on the list
[0; 1; ..; 1,000,000] (`interval_tail_rec 0 n`, n = 1,000,000, the top of its
"Long" range), as one program per group and one file per spelling that is
different code in Bend; spellings of one group share the group's
`expected.txt`. No run repeats another, since a compiler may compute
identical pure calls once (opt/integration did, retiring 1/RUNS of the
instructions): run k of interval builds [k; ..; k + n]; rev, map and rev_map
take the previous run's result (the first [0; ..; n]), and read its head only
after the run, so the input stays alive and shared during it (a reusable
`List<&2, U32>`, as OCaml's immutable list) and the run makes a new list; each
fold starts from the previous fold's result. Results are dropped when no
longer used (the drop frees them, where OCaml's GC collects them). The
higher-order functions take their function as a template (`~f`, as Base's
`List.map`). Each prints the size, the runs, the length and sum of [0; ..; n]
(interval) or of the last result (rev, map, rev_map) and the total of the
heads read; or one fold from 0 and the last total (folds).

- `interval/direct.bend`: `interval_direct`, the non-tail recursion
  i :: interval_direct (i+1) j; 250 runs.
- `interval/tail_rec.bend`: `interval_tail_rec`, consing from j down onto an
  accumulator; `interval_tail_rec_with_closure` is the same Bend code (its
  closure only captures i). 250 runs.
- `rev/main.bend`: `list_rev`; `list_rev_while` (refs and a while loop) is the
  same Bend code. 250 runs.
- `map/direct.bend`: `map_direct succ`; `map_direct_closure` is the same Bend
  code. 250 runs.
- `map/tail_rec.bend`: `map_tail_rec succ` (a reversed accumulator, then
  `list_rev`). 250 runs.
- `rev_map/main.bend`: `rev_map_tail_rec succ`; `rev_map_while` is the same
  Bend code. 250 runs.
- `fold_left/main.bend`: `fold_left (+) 0`; `fold_left_while` and
  `fold_left_while_exn` (a loop left by an exception) are the same Bend code.
  2,500 runs.
- `fold_left_float/main.bend`: `fold_left (fun acc i -> acc +. float i) 0.`,
  the same three spellings. 1,500 runs.

Deviations:
- U32 for OCaml's int: sums are printed mod 2^32. The loops count down a
  `Nat` (n + 1 steps) where OCaml compares i <= j.
- `fold_left_float` adds in F32, where OCaml's float is a double: its
  `expected.txt` comes from the same fold in float32 (`reference/f32.ml`), so it
  differs from the double sum (499,941,380,000 for one fold, not
  500,000,500,000).
- operf-micro times one call per measurement; the ports run the call 250 to
  2,500 times (times the number of command-line words).
- `expected.txt` of each group is the output of `reference/list/main.ml GROUP`,
  which runs `benchmark.ml`'s (unchanged) functions the same way
  (`interval_tail_rec` and `map_tail_rec` print the same as `interval_direct`
  and `map_direct`, checked).

## sequence

`flat_map_fold_base n`: for i = 1 to n, for j = i to n, if j mod 10 <> 0 then
sum := !sum + j, n = 130,000 (8.5 billion inner steps; clang vectorises the
inner loop). Prints n and the sum mod 2^32.

Deviations:
- U32 for OCaml's int: the sum is printed mod 2^32.
- operf-micro times one call per measurement, n from 100,000 to 1,000,000; the
  port's n is 130,000.
- `expected.txt` is the output of `reference/sequence/main.ml`, which calls
  `benchmark.ml`'s (unchanged) `flat_map_fold_base` and checks that
  `flat_map_fold` (the `Sequence` spelling) gives the same.

Not ported:
- the `Sequence` spellings of both groups (`map_fold` "sequence",
  `flat_map_fold` "sequence"): a `Sequence.t` is a function that calls its
  continuation once per element, and Bend closures are affine (callable
  once); a template may be called freely but must be closed, and the
  pipeline's functions capture n. Written with n passed as an argument, the
  templates inline into exactly the baseline's loop, so there is no other
  work to port.
- `map_fold` "baseline" (sum := !sum + (n - i) for i = 1 to n): clang turns the
  loop into its closed form (n = 1,000,000,000 ran in 0.00 s), so there is
  nothing to time.

## sieve

Eratosthenes' sieve on lists, as `sieve.ml` (from OCaml's test suite):
`interval 2 max`, then `filter_again` keeps the head n and filters its
multiples out of the rest until n * n > max; run k sieves to
max = 50,000 + k (50,000 is the benchmark's "Eratosthene_test" size), 1,200
runs, so that no run repeats another (a compiler may compute identical pure
calls once, and opt/integration did). Prints max, the runs, the number of
primes to 50,000, their sum, the last one, and the total of the counts.

Deviations:
- `filter p` takes its predicate as a template (`~p`); the predicate's captured
  n (`fun m -> m mod n <> 0`) is passed as an argument, since a template is
  closed. `filter_again` is `@unsafe` (it recurses on a filtered list, not on
  a pattern-matched part). U32 for OCaml's int.
- `filter_again`'s `n :: r as l` hands back l; the port rebuilds `n <> r`.
- `expected.txt` is the output of `reference/sieve/main.ml`, which calls
  `sieve.ml`'s (unchanged) sieve and checks it against `result.ml`.

## hamming

The Hamming numbers (2^i 3^j 5^k) in order, as `hamming.ml` (from OCaml's
test suite) makes them with lazy streams: hamming = 1 :: merge ham2 (merge
ham3 ham5), ham_k = map (k *) hamming, merge dropping equal heads. A run
makes the first 20,001 numbers (`run 20000` and the head it hands back) and
adds the low 8 digits of the last; 4,000 runs. Prints the runs, that total,
and `hamming.ml`'s check string: the 100 numbers after the first 20,000
(the same text as its `result.ml`).

Deviations:
- Bend has no lazy values: the streams are the strict structure they
  evaluate to. The numbers made so far are an `Array<U32>`; ham2, ham3 and
  ham5 are positions in it with their mapped heads (each multiplication done
  once, as the memoised map cells), and the inner merge keeps its head and
  where it came from. Each step makes the next number with the same
  comparisons and multiplications, in the same order. There is no thunk
  allocation or forcing, which is much of what the OCaml run does.
- A number is five base-10^8 `U32` limbs (40 digits); `hamming.ml` rolls its
  own 37-digit numbers from two `Int64`s (base 10^18).
- One array is reused by every run; OCaml makes a new stream each run.
- `expected.txt` is the output of `reference/hamming/main.ml`, which calls
  `hamming.ml`'s (unchanged) run and check_string and checks the latter
  against `result.ml`.

## lens

For i = 0 to 15,999,999, `prepare i` (a rect of two points, x = 1111 + i,
y = 2222 + i, ..) and `lens_rect_area`: the four coordinates read through
composed lenses (`r |. (p1 |-- x)`), each lens a record of a getter and a
setter closure; the areas are added. Prints the count and the total mod
2^32 (every area is 2222 * 2222, as in operf-micro).

Deviations:
- A closure is called at most once in Bend, so `compose l1 l2`, whose getter
  and setter both use l2, takes l2 twice (two lenses made by the same def);
  `|--` passes it so. The setters are built and dropped, as in OCaml.
- U32 for OCaml's int: the differences wrap and `abs` reads the top bit as
  the sign.
- operf-micro times one call per measurement; the port runs 16,000,000.

Not ported:
- the "baseline" spelling (`direct_rect_area`, the fields read directly): every
  area is the same constant, and clang folds the whole loop to a closed form
  (40,000,000 rects in 0.00 s), so there is nothing to time. The lens
  spelling's closures keep it from folding.

`expected.txt` is the output of `reference/lens/main.ml`, which calls
`benchmark.ml`'s (unchanged) prepare and lens_rect_area (and checks one
against direct_rect_area).

## vector_functor

For i = 0 to 1,999,999,999, the vector of `benchmark.ml`'s prepare
((float i, float (i + 1)), or with float (i + 2) for vec3, as a tuple or a
record) and its dot product with itself; the products are added. Each group
is a program, and "vec2 record" has its two spellings: `functor.bend`
(`Vector_operations (Vect2_record)`'s dot, a `fold_index_2` with two
functions) and `direct.bend` (`VR2.dot`, written on the fields). Prints the
count and the total.

Deviations:
- F32, where OCaml's float is a double: `expected.txt` comes from the same
  sums in float32 (`reference/f32.ml`).
- The functor is applied by hand: each vector module's `fold_index_2` is a
  template and `Vector_operations`' dot passes its two functions to it as
  templates. Templates inline, so the spellings are the same code: all three
  vec2 programs retire the same instructions (7.264G), both vec3 ones 9.264G.
  They are kept to mirror the benchmark's groups.
- A Bend pair is not `Data`, so `dot x x` on a tuple makes its two copies from
  the fields; a triple's tail is split in its own def (Bend's checker asks it).
- operf-micro times one call per measurement; the ports run 2,000,000,000.

Not ported: the "nothing" group (it does nothing).

`expected.txt` is the output of `reference/vector_functor/main.ml GROUP`,
which computes the same dot products in float32 (`vect_abstr.ml`'s functor
body uses OCaml's double operators, so it is not called).

## kahan_sum

The Kahan (compensated) sum of an array of 1,000,000 floats drawn below 1e10
(`main.ml`'s prepare), 600 times. `baseline.bend` is `sum_baseline` (the
correction and the sum in two variables); `array_fold.bend` is
`sum_with_array_fold` (`Array.fold_left Kahan.update Kahan.empty`, the two in a
record, the fold's function a template). Both print the same: the size, the
runs, one sum and the total of the sums. Bend compiles both to the same code
(6.636G instructions each): the record is unboxed, which is what the benchmark
asks of OCaml's compiler.

Deviations:
- F32, where OCaml's float is a double, in a Bend `Array<F32>` (2^20 slots):
  `expected.txt` comes from `reference/kahan_sum/sum.ml`, the two sums in
  float32 (`reference/f32.ml`), which also checks that they agree.
- The draws come from an LCG (s' = s * 1664525 + 1013904223 mod 2^32, a float
  below b is (s' >> 8) * (b / 2^24), seeded with n), not `Random.State`.
- operf-micro times one sum per measurement (n up to 100,000,000); the port
  runs 600 at 1,000,000.

## bdd

Builds the binary decision diagram of the hidden weighted bit function of 20
variables (operf-micro's `hwb`, the largest size of its "build" group, 10 to
20) with hash-consed nodes: a unique table of buckets that doubles when it holds
more nodes than slots, and the memo caches of `not` and `and2` (`xor` reads and
writes `and2`'s cache, as the original does). Each build starts from a fresh
table and caches, as `run_build` instantiates a fresh `Build` module. The
diagram is then evaluated on the original's pseudo-random assignment
(`random_vars`, its own LCG) and checked against the bit it must select, as
`check_build` / `check_eval` do; that evaluation is the whole of the "eval"
group's measured work (one walk of at most 22 nodes), so it is a phase of this
program rather than a program of its own. Prints the node counter, the table's
items and slots, the evaluation and its expected value of the last build, and
the sum of the node counters over all builds.

Nodes are a `Data` datatype (`BZero | BOne | BNode{l, v, id, h}`), shared by
reference count between the table, the caches and the diagram, as the
original's are shared by pointer; the table is an `Array<List<Bdd>>` and the
caches are `Array<U32>` / `Array<Bdd>`, threaded through every operation (the
original's module-level mutable state). `not` / `and2` / `xor` / `hwb` compute
their arguments right to left, as ocamlopt evaluates the original's calls, so
that nodes are numbered in the same order: the node counter, the table size and
the items match the reference's at every size tried (14, 16, 18, 20).

Deviations:
- `and2` and `xor` are one def with a flag (their recursions are the same; the
  terminal cases differ), and `h` and `g` of `hwb` one def with a flag (Bend has
  no mutual recursion).
- The cache arrays have 2048 slots of which the original's 1999 are used.
- OCaml `int` is `U32`: node ids stay far below 2^32, the hashes are masked or
  taken mod 1999 from values below 2^32, and `random_vars` reads only the seed's
  low bit, which 32-bit arithmetic draws the same.
- The program runs 16 builds of hwb 20 and prints the counts above; operf-micro
  times one build (or one evaluation) per measurement.

`expected.txt` is the output of `reference/bdd/bdd_run.ml`, which runs the
unchanged `bdd.ml`'s `Build` functor, `random_vars`, `count_true` and `eval` the
same 16 times.

## boyer

The Boyer-Moore theorem-prover benchmark (the OCaml testsuite's version):
rewrites a term with 106 lemmas, innermost arguments first, each head's lemmas
tried in turn until one's left side unifies with the term, and checks the result
is a tautology by case analysis on its `if`s, keeping lists of the tests known
true and false. The term is the original's chain of implications with its
substitution applied. Prints the size of the rewritten term (27,745 nodes), the
verdict and the number of proofs found.

Deviations:
- A head is an integer id. The original's heads are records, one per name
  (`get` creates them), compared by address (`==`) in `unify1` and by name
  (`head.name = "true"`) in the checker; ids give the same answers. The
  original's structural `=` on terms (`List.mem`, `get_binding v s = term1`)
  compares heads field by field, which for unique heads is id equality.
- A head's lemmas (its mutable `props` field, filled at start-up by `add`) are
  one slot of an `Array<List<Lemma>>` threaded through `rewrite`; each slot
  holds the head's lemmas in the order of `props` (the last added first).
  `reference/boyer/boyer_gen.py` generated the lemma table, the substitution and
  the term from `boyer.ml` mechanically, as one def per head (a list literal of
  all 106 lemmas would overflow the compiler).
- The `Unify` and `Failure "unbound"` exceptions are `Maybe` results. The
  original's quirk is kept: `apply_subst` replaces an unbound variable by the
  whole term being substituted (its `as_rec` answers `term`), not by itself.
- The checker's `assert false` on an `if`-free head with other than three
  arguments answers false (it is never reached).
- The program runs the proof 320 times; operf-micro times one per measurement.

`expected.txt` is the output of `reference/boyer/boyer_run.ml`, which runs the
unchanged `boyer.ml`'s `rewrite` and `tautologyp` (`tautp` split in two so that
the size of the rewritten term can be printed) the same 320 times.

## kb

Knuth-Bendix completion (the OCaml testsuite's `kb`) of `kbmain.ml`'s seven
`geom_rules`, a group with three constants, under the recursive path ordering
with the lexicographic extension and the precedence U < * < I < B < C < A:
critical pairs by superposition and unification, both sides rewritten to normal
form leftmost-outermost, the pair oriented into a new rule, rules whose left side
the new rule reduces turned back into equations, the others' right sides
renormalised, until no critical pair is left. Prints the canonical system (24
rules, the same text as operf-micro's `result.ml`) and the number of rules found
over all runs.

Terms, rules, equations, substitutions and superpositions are datatypes and
lists, as in the original; the algorithm is the original's function by function.

Deviations:
- Operator names are numbers, equal to their rank in `group_rank` (U 0, * 1,
  I 2, B 3, C 4, A 5), and printed back by name.
- `rpo` and `lex_ext` are specialised to the instance `kbmain.ml` builds
  (`rpo group_precedence lex_ext`): Bend's closures are called at most once, and
  the ordering calls itself through `ext`. `mult_ext` and `diff_eq`, which
  `kbmain.ml` does not use, are not ported; nor are `kb_complete`'s and
  `kb_completion`'s messages for non-orientable equations (geom_rules has none:
  the port returns the rules where the original would print them and fail).
- `failwith` / `Not_found` and the `try`s that catch them are `Maybe` results;
  `replace`'s unreachable failures answer the term unchanged.
- `kbrec` / `process` / `next_criticals` are mutually recursive defs marked
  `@unsafe`, as is `mrewrite_all` (which, as the original says, may loop).
- OCaml `int` is `U32` (rule numbers below 200, variable numbers small).
- The program runs the completion 100 times; operf-micro times one per
  measurement.

`expected.txt` is the output of `reference/kb/kb_run.ml`, which runs the
unchanged sources' `Kbmain.complete Kbmain.greater [] Kbmain.geom_rules` the same
100 times and prints with `Equations.pretty_rules`; its rules are `result.ml`'s.

## fft

The OCaml test suite's FFT (`fft.ml`, INRIA, QPL 1.0): a split-radix transform
of two arrays, real and imaginary parts, indexed from 1 like the Fortran it
comes from: m - 1 radix-4 stages, each with its twiddle factors computed by
`cos` and `sin` per column, then a last length-2 stage and a bit-reversal
counter that swaps the elements in place. `test np` fills the arrays with the
input whose transform is 0, 1, .., np - 1 (real) and 0 (imaginary), using
`cos z / sin z`, transforms it and scans the result for the largest error of
each part. The port runs 12 tests at np = 2^20 (operf-micro: np = 2^4 to 2^22,
one test a measurement), each on fresh arrays, and prints np, the runs, the
last test's errors with their indices and the sum of the errors of every test.
`px` and `py` are two `Array<F32>` of 2^21 slots (np + 2 rounded up), carried
together in a `P{x, y}`; every loop of the OCaml (`for` and `while` with refs)
is a recursion with a `Nat` fuel bound.

Deviations:
- F32, not double: `expected.txt` is `reference/fft/fft_f32.ml`, the OCaml's
  `fft` and `test` with every float operation rounded to single precision
  (`reference/f32.ml`; `cos` and `sin` in double rounded to float, as Bend's
  runtime does). In F32 the errors are 1.0 (real, at 1048571) and 0.39
  (imaginary) instead of 2e-9 and 7e-10, so operf-micro's check (errors
  below 1e-8) would fail; the port prints them instead of checking them.
- `test` returns the indices of the largest errors too (the OCaml computes
  them and drops them).
- np is always a power of two, so `fft`'s padding branch (np not a power of
  two: zero the tail and print "Use n point fft") is left out, and m is
  passed in rather than found by doubling.
- Ints are `U32` (no index or count passes 2^23).

## almabench

ALMABENCH 1.0.1 in Shawn Wagner's OCaml (public domain): for each day at noon
from J2000 + 1 and each of the eight planets, `planetpv` computes the mean
Keplerian elements as polynomials in time, adds 9 + 10 trigonometric
perturbation terms (`cos` and `sin` each), solves Kepler's equation by
Newton's iteration, and returns the position and velocity; `radecdist` turns
the position into right ascension and declination (`sqrt`, `atan2`, `asin`).
The port runs 250,000 days (operf-micro: 20 to 100 days a run) and prints the
first day's right ascension and declination of each planet (the values
operf-micro's check compares, which the F32 run matches to 0.01), then the
sums over all days and planets of the right ascensions, the declinations and
the velocities' components. The planets' rows of the tables are a `Planet`
record (six `Tri{x0, x1, x2}` rows, `amas`, and the perturbation terms as two
lists of `Term{k, c, s}`, the reference's `kp`/`ca`/`sa` and `kq`/`cl`/`sl`
columns zipped), built once and walked each day.

Deviations:
- F32, not double; `expected.txt` is `reference/almabench/almabench_f32.ml`,
  the OCaml in single precision (`reference/f32.ml`, every literal read as a
  float32).
- Kepler's iteration stops at |dae| < 1e-6, not 1e-12: in F32 it reaches a
  fixed point with dae about 1e-7 to 1e-8 (ae + dae rounds back to ae), so
  the original test never holds and the loop never ends. With 1e-6 it runs
  exactly 10 times at every day and planet of the run, as the double version
  does at every day of 2000-2099 (both counted). The Bend loop also has a
  fuel of 100 iterations, never reached.
- `planetpv`'s velocity, which `radecdist` does not read, is summed into the
  output so that the work is not dropped as dead (the OCaml stores it in an
  array).
- The day loop and the output are the port's (the reference returns an
  array of (ra, dec) pairs per day).

## nucleic

The OCaml version of the Gambit `nucleic` benchmark (`nucleic.ml`, INRIA, QPL
1.0): the pseudoknot problem (Science 253:1255, figure 4). A sequential
backtracking search places 23 domains of nucleotides one after another; each
candidate's position is a 3x4 transformation computed from the nucleotide it
attaches to (`tfo_align`: `atan2`, `sin`, `cos`; `tfo_combine`: matrix
products; `tfo_inv_ortho`), and a candidate is kept when its O3' lies within
4 or 4.5 Angstroms of an earlier P. Over every solution it finds the atom
farthest from the origin. The port runs the search 80 times (operf-micro: once
a measurement) and prints the runs, the solutions (50), the largest distance
(33.797596; operf-micro checks 33.7976 within 1e-4) and the sum over the runs.
Points, transformations, nucleotides (`N{..}`: 4 transformations, 25 common
atoms, and an `SA`/`SC`/`SG`/`SU` record of the type's own atoms) and
variables are datatypes; the conformation data base (36 nucleotides) is
generated mechanically from `nucleic.ml` into defs (a nucleotide's four
transformations and its type's atoms in defs of their own).

Deviations:
- F32, not double; `expected.txt` is `reference/nucleic/nucleic_f32.ml`, the
  OCaml in single precision (`reference/f32.ml`). F32 finds the same 50
  solutions.
- Only the pseudoknot problem is ported: operf-micro's `run` never calls the
  anticodon problem (`anticodon_domains`, its domain kinds `wc`, `helix5'`,
  `stacked3'` and the `rG01`..`rG10` conformations are unused).
- The domains are a datatype (`Ref`, `Wcd`, `H3`, `S5`, `P3`, each with its
  nucleotides and i, j) applied by one function, not partially applied
  closures: the search reuses the list of remaining domains in every branch,
  and Bend closures can be called once.
- The search's `assert false` cases (a missing variable) answer a dummy;
  they never happen.
- Bend unboxes a nucleotide into 151 words and a variable into 164, and the
  compiler accepts at most 247 words in a call's parameters or live across a
  call ("an arity over 247"); so `dgf_base` takes the looked-up variable's
  inverse alignment (computed where `get_var` finds it) and the
  nucleotide's `dgf_base_tfo` rather than the variable and the nucleotide,
  and the distance check and `p_o3'`'s generation compute one value per call.
  The arithmetic is the same, in the same order.

## num_analysis

Akinori ABE's numerical-analysis programs (MIT) and two of operf-micro's own
array microbenchmarks. All the float programs compute in F32, not double; each
`expected.txt` is the output of a written reference,
`reference/num_analysis/<name>_f32.ml`: the OCaml's functions in single
precision (`open F32`, `reference/f32.ml`; every literal and data-set value
rounded to float32), run as many times as the port runs them, printing what
the port prints. Data sets (`*_ds.ml` and `lu_decomposition.ml`'s matrix) are
Bend defs generated by `reference/num_analysis/gen_data.py` (`gen_data.py
PROGRAM DATA.ml` prints the section between a port's data-set heading and its
`main`): lists of at most 500 literals (a longer literal list overflows the
Bend compiler's stack), negative ones as `F32.neg(..)`, stored once into an
`Array`. Every run's result feeds the printed output (a hash h = h * 31 + bits
over a result, summed over the runs), and every run depends on the previous
one or on the run's own draws, so that no run can be computed once and reused.
Matrices are flat `Array<F32>`s in row order (OCaml: arrays of float arrays),
and loops are recursions with a `Nat` count. operf-micro's `*_result.ml`
checks (double results, bit for bit) are not ported: each port's output is
compared with its F32 reference instead. The table's reference times are
the written drivers (`reference/num_analysis/*_f32.ml`) computing in double
(built with an `f32.ml` whose `r` is the identity, so the operators are
OCaml's own) at the port's size, OCaml 4.10 `ocamlopt`, on a loaded machine.

### num_analysis/fft

`Fft.main`: x = [| {re = i; im = 0} |] of 2^20 complex numbers, then
`ifft (fft x)`: the radix-2 decimation-in-time transform with a table of
twiddle factors (`Complex.exp`) and a bit-reversed copy of its input, the
butterflies in place; `ifft` scales by 1/len and conjugates before its `fft`
(as `fft.ml` does). 50 runs (operf-micro: 1024 to 2^20 points, one a
measurement); prints the length, five values of the last result, its hash and
the sum of the runs' hashes. Complex numbers are `Cx{re, im}` in an
`Array<Cx>`.

Deviations:
- F32, not double (`reference/num_analysis/fft_f32.ml`, with `Complex` as
  `reference/num_analysis/cplx.ml`: OCaml's stdlib formulas in single
  precision); the round trip loses some bits at 2^20 (x.(3) = 3 comes back
  as 2.875, x.(1048575) as 1048574.94).
- `fft.ml`'s `Gc.set` (a 32M-word minor heap) is left out.
- `main` returns the result, which the port hashes (operf-micro drops it).

### num_analysis/k_means

`K_means.main`: k-means clustering of the data set's 4,990 two-dimensional
samples into 3 classes, from the assignment i mod 3: each round computes the
classes' means (`calc_means`) and moves every sample to the class of the
nearest mean (`update`: squared distance, the first of equal minima), until no
sample moves (9 rounds in F32). 6,000 runs; prints the last run's rounds,
means and table of predicted against true classes, and the sum of the runs'
rounds. The samples are one `Array<F32>` (sample i at 2i, 2i + 1), the
assignment an `Array<U32>`.

Deviations:
- F32, not double (`reference/num_analysis/k_means_f32.ml`).
- `update`'s `Gc.minor ()` is left out.
- `show_result` (commented out in `k_means.ml`) is printed for the last run,
  with the rounds; the loop has a fuel of 1,000 rounds, never reached.

### num_analysis/levinson_durbin

`Levinson_durbin.main order`: for each of the data set's five vowel
recordings (/a/ /i/ /u/ /e/ /o/, 1957 to 3439 samples), the autocorrelation
r(0) .. r(order + 1) (`autocorr`), then the AR coefficients and error variance
by the Levinson-Durbin recursion (`levinson`, a new coefficient array each
step). order = 1,000 (operf-micro: 1,000 to 10,000), 120 runs; prints, per
recording, sigma^2, the first three coefficients and a hash of all of them
from the last run, and the sum of the runs' hashes.

Deviations:
- F32, not double (`reference/num_analysis/levinson_durbin_f32.ml`). At order
  1,000 the recursion is unstable in F32 for /u/: sigma^2 = -55.3 and
  coefficients in the hundreds (the other four's sigma^2 are between 0.13 and 0.49).
  The port and the reference agree bit for bit; it is printed as it comes.
- The recordings are loaded once into `Array<F32>`s; `levinson_durbin.ml`
  takes them from the data set's float arrays.

### num_analysis/lu_decomposition

`Lu_decomposition.main`: the LUP decomposition of the file's 2730 x 18 matrix
A (`lup`: Crout's method with partial pivoting, rows swapped by swapping the
row pointers of A and LU), then L (2730 x 18), U (18 x 18) and the
2730 x 2730 permutation matrix P as matrices, and A' = P (L U) by two naive
products (`gemm`): 134M multiply-adds, most of them by P's zeros. 12 runs;
prints the last run's permutation (its first entries and a hash), A''s first
two rows, its hash and the sum of the runs' hashes. A's and LU's rows are
reached through row tables (`Array<U32>`s) that `lup` swaps, as OCaml swaps
row pointers.

Deviations:
- F32, not double (`reference/num_analysis/lu_decomposition_f32.ml`, whose
  `main` also returns the permutation).
- operf-micro checks A' against the double result bit for bit
  (`lu_decomposition_result.ml`); the port prints A''s first rows and hash
  instead, which match the F32 reference.

### num_analysis/naive_multilayer

`Naive_multilayer.main`: a 34-10-5-2 network (tanh, tanh, softmax; weights
and biases drawn uniformly in [-1, 1)) trained by stochastic gradient descent
(eta = 0.01, cross-entropy error) for 1,000 epochs on the data set's 351
Ionosphere samples: per sample a forward pass, backpropagation of the error
(deltas through each activation's derivative matrix and the upper layer's
weights, `gemv_t`) and the update of every weight and bias (`ger`, `axpy`).
4 runs, each a new network from the generator; prints the error over the
samples every 100 epochs and, after each run, the error and a hash of the
weights. The layers are flat `Array<F32>` weights and biases (OCaml: records
holding the activation functions, in a list).

Deviations:
- F32, not double (`reference/num_analysis/naive_multilayer_f32.ml`).
- `Random.float` is the LCG (`(s' >> 8) * (b / 2^24)`, seeded with 0, going on
  from run to run), drawn in the order ocamlopt evaluates `main`'s list and
  `make_layer`'s record (right to left: the output layer first, each layer's
  bias before its weights).
- The error report every 100 epochs (commented out in
  `naive_multilayer.ml`) is printed; `main` returns the network, which the
  port hashes.
- `ger`'s matrix is not built: each weight's update computes its entry where
  it is used (the same products, the same rounding).
- The gradient check (`check_gradient`, which `main` does not call) is not
  ported.

### num_analysis/rnd_access

`Rnd_access.main len`: an array of len random booleans, then for every slot
in order, read a.(0) (a = [|1|]) if it is true, else b.(0) (b = [|1.0|]): a
branch on a random bit. len = 1,000,000 (operf-micro: 1M to 2M), 200 runs;
prints the last run's two sums and their totals over the runs. The booleans
are an `Array<Bool>`.

Deviations:
- `Random.self_init` / `Random.bool` are the LCG, seeded with len and going on
  from run to run, its top bit a boolean (its low bits repeat with short
  periods: bit 8 every 512 draws); `reference/num_analysis/rnd_access_f32.ml`.
- The values read are added up (a's in a `U32`, b's in an `F32`) and printed,
  so that the reads are not dead (OCaml ignores them).

### num_analysis/simple_access

`Simple_access.main len`: arr = Array.init len (fun i -> Array.make 9
(float i)), then r += a.(0) + .. + a.(8) (left to right) for every row a.
len = 1,000,000 (operf-micro: 1M to 2M); the build and the sum run 400 times;
prints len, the last run's r and the sum of the runs' r. The rows are one flat
`Array<F32>`, row i at slots 9i .. 9i + 8 (Bend's `Array.get` takes `Data`
elements, so an array of arrays would be read by swapping rows out and back).

Deviations:
- F32, not double (`reference/num_analysis/simple_access_f32.ml`); r is a
  sum of 9M terms up to 9 x 10^6 each, so in F32 it is 4.4996e12 rather than
  4.4999955e12.
- r is printed (operf-micro computes and drops it).

### Not ported

- `durand_kerner_aberth` (the Durand-Kerner-Aberth roots of a degree-~100
  polynomial): in F32 the iteration overflows from its starting radius of
  1,000 (1000^48 is past F32's range) and gives NaN from the second step on,
  so it never converges (in double it converges in 332 steps at degree 48).
- `qr_decomposition` (Householder QR of a 219 x 30 matrix): the matrix has
  rank at most 5 (its rows repeat), and in F32 a Householder vector comes out exactly
  zero, so its scaling divides 2 by 0 and Q R is all NaN (in double the
  vector is tiny but not zero and Q R gives back A). A Bend port that
  matches the F32 reference (NaN included) is kept outside the repository.

## Not ported

Not ported: `format` (format/benchmark.ml) times OCaml's own Printf and Format
libraries: interpreting a format string ("%d + %d = %d", "%a" with printers, Format's
boxes and break hints), their continuation forms (kfprintf, ikfprintf) and their
no-op forms (ifprintf), writing to /dev/null. Bend has no format strings or
pretty-printing engine; a port would time string concatenation and U32.show, which
other ports already do, not the work the benchmark measures.

The rest, each explained in its benchmark's section:
- `num_analysis/durand_kerner_aberth` and `num_analysis/qr_decomposition`:
  they break in single precision (overflow to NaN; a Householder vector that
  rounds to exactly zero).
- `nullable_array`'s `Nullable_array_marker` and `Nullable_array_closure`
  (`Obj.magic`; the closure one is commented out upstream) and its other
  densities (the same work).
- Spellings that are the same Bend code as a ported one: `list`'s closure,
  `while` and exception variants; `bigarray_rev`'s int32 version; `hamming`'s
  "hamming var".
- `sequence`'s `Sequence` spellings (affine closures; a template must be
  closed, and with its environment passed it is the baseline loop) and its
  `map_fold` baseline, `lens`'s baseline and `vector_functor`'s "nothing" (clang
  folds them to a constant, or there is nothing to do).
