# calx's benchmark suite in Bend

Ports of programs from calx's benchmark suite (https://github.com/ellipog/calx,
`bench/suite/` at 662de4a008, MIT; see `ORIGIN.md`). That suite times Calx against C,
Rust, Go and Python on 25 programs; each language's version is in `<name>/reference/`
with a header comment describing its workload, and `reference/suite.calx` gives the
arguments every program is run with. These are the ten whose C version uses only libc
(OpenMP for the three parallel ones) and that Bend's IO can do. Each port follows the C
version's algorithm and the header's workload and prints what the C prints.

Not ported: `files` (2,000 files of 1 to 16 KB written into 20 folders, read back, then
removed with their folders). Bend's IO (Base on main f089c3da) opens, reads, writes and
closes files, but has no way to make or remove a folder or to remove a file.

Inputs. calx's programs read files that `bench/inputs.calx` makes from a seeded
xorshift64* generator; a Bend program here takes no input file, so each port makes its
input in the program with the same generator, seeds and formats (64-bit arithmetic on
two `U32` halves), as `clbg/k-nucleotide` makes fasta's. `inputs.c` writes the same files
at any size for the C references (`inputs csv|log|words|words-fixed N`, `inputs numbers
N S DIR`). At calx's full sizes the C references print, on `inputs.c`'s files, exactly
the output calx recorded (`bench/results/suite-linux.json`, sha256) for csv, logs,
wordcount, sort, hashmap, text and objects. The Bend times include making the input;
the C times do not (the C reads a file).

Sizes come from the length of `IO.args` (1 with no arguments, as in the rest of the
repository), so no compiler sees a literal size; run with no arguments. `expected.txt`
is the C reference's output at the port's size (the float copy's for the parallel
three), and every port prints it on bendlang/bend main f089c3da, at one thread and, for
the parallel three, at ten. On nicolas-abril/bend `opt/integration` (0ddff6d2) nine of
ten do; `csv` does not (see below).

Times: one M4 core, seconds, the second of two runs; Bend built with
`cc -std=c11 -O3`, run with `+RTS --threads 1 --gpu off -RTS`; the C references with
`cc -O3` (the parallel ones' `float` copies with Homebrew clang `-O3 -ffp-contract=off
-fopenmp`). For the parallel three, after the slash: ten threads.

| program | core | size (calx's) | Bend main | Bend opt/integration | C reference |
|---|---|---|---:|---:|---:|
| `csv` | yes | 1,000,000 rows (the same) | 0.80 | wrong output | 0.15 |
| `logs` | yes | 400,000 lines (1,000,000) | 1.90 | 0.89 | 0.06 |
| `text` | yes | 400,000 lines (1,000,000) | 0.96 | 0.50 | 0.06 |
| `objects` | yes | 20 rounds of 200,000 (the same) | 0.73 | 0.21 | 0.35 |
| `hashmap` | no | 2,000,000 integer keys, 500,000 strings (the same) | 0.97 | 0.58 | 0.28 |
| `sort` | no | 400,000 integers and doubles, 80,000 strings (5,000,000 and 1,000,000) | 1.19 | 0.75 | 0.07 |
| `wordcount` | no | 1,000,000 words (5,000,000) | 1.07 | 1.00 | 0.02 |
| `parmandel` | no | 6,000 by 6,000 (the same) | 1.20 / 0.22 | 1.20 / 0.22 | 1.22 / 0.22 |
| `parspectral` | no | n = 5,500 (the same) | 0.76 / 0.11 | 0.69 / 0.10 | 0.78 / 0.16 |
| `parsum` | no | 1,024,000,000 strips (2,000,000,000) | 0.58 / 0.08 | 0.58 / 0.08 | 0.59 / 0.08 |

Peak memory on main: `logs` 1.1 GB, `csv` 600 MB, `text` 550 MB, `hashmap` 490 MB (the
inputs are `String`s, cons cells); on opt/integration 190 to 450 MB.

`core.txt` holds csv, logs, text and objects, the kinds of work the repository had no
program for; it says why the others are left out.

opt/integration (0ddff6d2), two compiler bugs found here, neither on main:
- `csv` prints `gizmo "pro"""` for the five `gizmo "pro"` groups (main: `gizmo "pro"`).
  A string taken from a list literal and then parsed by a match with the nested pattern
  `SCon{'"', SCon{'"', t}}` loses the `""` unquoting; a 40-line repro is kept with the
  work notes (`bend-opt-results/calx/forkA/integ-bug.bend`: `parse("a," ++ nth(["x",
  p()], 1n) ++ ",24", ...)` prints `a|gizmo "pro"""|24` on integration).
- `sort`'s first spelling of `pick` (a cons around the recursive call) failed to emit
  ("a constructor outside a datatype", `comp.ts` `ctr_adt`); the port builds that list
  with an accumulator instead, which emits on both.

Common to all ports: a 64-bit value is a pair of `U32` halves (Bend has no 64-bit
integer; `Nat` stops at 2^48 - 1); sums that fit are `Nat`; the C's `double`s are F32
in the parallel three and exact integers elsewhere.

## csv

Follows `csv.c`. Generates calx's sales file (`inputs.calx`'s `sales`, seed 20261112,
header included) as a `String`, then reads the fields by hand a character at a time as
the C's `field()` does (a `"` at a field's start opens quotes, `""` inside them is one
`"`, a lone `"` closes them), and sums rows, quantity and revenue by `region|product`
in a list searched in order (the C's array of 64 groups) and revenue by month in an
`Array<Nat>`. Sorts the groups by key with `List.sort`; prints `key|rows|quantity|revenue`
per group, then `month m revenue`.

Size: 1,000,000 rows, calx's size.

Deviations:
- Prices are read as whole cents (every price in the file has two decimals) and the
  revenue summed exactly in `Nat` cents, not in doubles; at this size the C's `%.2f`
  of its double sums prints the same digits.
- The input is a `String` generated in the program, not a file; a `\r` gets no special
  handling (the generator writes none).

expected.txt: `csv.c` on `inputs csv 1000000` (calx's file: the output's sha256 is the
one calx recorded).

## logs

Follows `logs.c`. Generates calx's access log (`access_log`, seed 1112, every draw in
calx's order) and takes each line apart in one scan per character where the C calls
`memchr`: the address up to the first space, the hour from the two digits after the
first `:`, method and path from the request between quotes (the query string dropped,
an all-digit last segment folded to `{id}`), then status and size. Counts requests by
status (an `Array<U32>`), by method and by path (lists searched in order, the C's
arrays), requests and bytes by hour (arrays), and distinct addresses. Prints the C's
lines in its order.

Size: 400,000 lines (calx: 1,000,000).

Deviations:
- The distinct addresses go in Base's `Set` (a string trie), not a hand-written
  FNV-1a open-addressing set: the workload asks for the language's set, and the C
  writes its own only because C has none.
- The input is a `String` generated in the program. About 1.1 GB resident on main.

expected.txt: `logs.c` on `inputs log 400000`.

## text

Follows `text.c` for the work and `text.calx` / `text.py` for the data: n CSV-like lines
`i,user<i % 1000>,<i * 7 % 10007>.<i % 100 as two digits>,<word>` are built onto one
string; each line is split at its commas, its fourth field upper-cased and joined with
the second and third by `" | "` onto a second string; the lines whose second field is
`user42` counted; every `user` in the second string replaced by `u`. Prints the three
lengths and the count.

Size: n = 400,000 (calx: 1,000,000). Prints `built 11480769`, `out 10391879`,
`matches 400`, `replaced 9191879`.

Deviations:
- The strings are Base's `String` (a list of characters), built with `++` and taken
  apart with `String.lines`, `String.split` and `String.to_upper`, as the Calx and
  Python versions use their language's strings; the C reference writes into byte
  buffers it grows by doubling. The replacement walks the string once, testing
  `String.starts_with(t, "user")` at every character.
- The pieces of the second string are put together from the last line back
  (each line's piece goes in front of the rest's), not appended in order; the string
  is the same.
- About 550 MB resident on main (the whole text is cons cells).

expected.txt: `text.c` at 400,000.

## objects

Follows `objects.c`: 20 rounds of `per` records, each an id, a name `item-<id>` made
with formatting and a list of 1 + id % 8 numbers id * k; a round's records are built,
then summed (values and name lengths into one total), then the ones whose id is a
multiple of 16 kept to the end and the rest dropped. Prints the total and the kept
records' count, name lengths and values.

Size: 20 rounds of 200,000, calx's size. Prints `total 120000121888890` and
`kept 250000 2930554 499998000000`.

Deviations:
- A record is a `Record{id, name, values}` with a `String` name and a `List` of
  values (the C: a malloc'd struct, a malloc'd name and a malloc'd array); a round's
  batch is a list (the C: an array of pointers grown by doubling), and the kept
  records a list the kept ones are pushed onto, so they come out in reverse; the sums
  are the same. A dropped record is freed when its round's list is consumed.
- The summing pass hands each record back (rebuilt from its fields) for the keeping
  pass, since a list is consumed by reading it.
- The numbers are `Nat` (the C: int64). The total passes compiled `Nat`'s 2^48 - 1
  above about 6 million records (30 rounds of 200,000), so the program stops there:
  it runs only with no arguments (one argument doubles per).

expected.txt: `objects.c` at 20 200000 (the same as calx's recorded output hash).

## wordcount

Follows `wordcount.c`. Generates calx's text (`words`, seed 777: a vocabulary of 50,000
made-up words in an `Array<String>`, then n words drawn by Zipf's law with calx's
binary search, 17 probes of an `Array<Nat>`; one word in 10 capitalized, one in 20 each
followed by `.`, `,` or `'s`, twelve to a line), lowercases it and splits it into runs
of ASCII letters (so `'s` counts as the word `s`, as in the C), counts them, and prints
`words`, `distinct` and the 20 most common, ties by the word.

Size: 1,000,000 words (calx: 5,000,000).

Deviations:
- The Zipf draw is in 43-bit fixed point instead of f64: term r of the harmonic sum
  is 2^43 / (r + 1) rounded to nearest, cum[r] the running sum, and a draw
  u = next() >> 11 maps to x = floor(u * total / 2^53), the product exact in 16-bit
  digits on `Nat` (`inputs words-fixed`). At 1,000,000 words, `inputs words` (calx's
  f64 draw) and `words-fixed` write the same bytes, so the text is calx's.
- The counts go in Base's `Map` (a string trie), not a hand-written FNV-1a table: the
  workload asks for the language's hash map.
- Lowercasing happens in the scan, not in a pass over the text first.

expected.txt: `wordcount.c` on `inputs words-fixed 1000000`.

## sort

Follows `sort.c`: N 63-bit integers, N doubles in [0, 1e6) and S strings of 8 to 16
lowercase letters (`numbers`, seed 5150: an integer and a double per index, then the
strings), each list sorted with the language's own sort, and the elements at
k * len / 10 (k = 0 .. 10, the last clamped) printed as `%lld %.6f %s`.

Size: N = 400,000, S = 80,000 (calx: 5,000,000 and 1,000,000).

Deviations:
- 64-bit values are pairs of `U32` halves; the generator's 64-bit multiply is built
  from 16-bit partial products.
- Bend has no f64: each double is kept as m = next() >> 11, the 53-bit integer it is
  m / 2^53 * 1e6 of, so sorting by m is the doubles' order; `%.6f` is computed exactly
  with 16-bit limbs on `Nat` (m * 10^6 rounded to 53 bits, ties to even, then to six
  decimals, ties to even), so the output is the C's digit for digit.
- The sorts are Base's `List.sort` (a merge sort) with a comparator template; the C
  calls `qsort`. Strings compare with `String.is_le` (strcmp's order).
- The 11 elements are picked in one walk of each sorted list. On opt/integration
  (0ddff6d2) a cons around the recursive call (`h <> pick(...)`) failed to emit ("a
  constructor outside a datatype", `comp.ts` `ctr_adt`); `pick` builds its list with an
  accumulator and reverses it, which emits on both.

expected.txt: `sort.c` on `inputs numbers 400000 80000`.

## hashmap

Follows `hashmap.c`: open addressing with linear probing, doubled at half full. An
integer map: n keys (the first n integers) inserted with their index, the first 2n
looked up (the second half missing) and the values found summed, every other key of the
first n removed (a tombstone), the first n looked up again and the values left summed.
A string map: the first half of the strings inserted with their index, all looked up.
Prints the `inserted`, `found`, `left` and `strings` lines.

Size: n = 2,000,000 on 5,000,000 integers and 1,000,000 strings, calx's size.

Deviations:
- Only the first 2n integers are stored; the other draws are made and dropped, so the
  strings come out the same.
- Keys are `(hi, lo)` `U32` pairs; `home()` (bits 32 and up of the low 64 bits of
  key * 0x9E3779B97F4A7C15) is computed exactly from 32-bit pieces.
- The string hash is FNV-1a 64's low 32 bits (offset 0x84222325, prime 435): the low
  bits of the 64-bit hash depend only on those of the offset and the prime, and the
  table mask is below 2^32, so every slot is the C's.
- Integer slots are four `U32` cells of one array (state, key high, key low, value),
  like the C's struct; the string map is an `Array<String>` of keys (empty: a free slot)
  beside an `Array<U32>` of values, the keys shared, not copied. Growing reuses the
  probe, which also compares keys (the new table's keys are distinct, so it stops at
  the first free slot, as the C's). Sums are `Nat`.

expected.txt: `hashmap.c` on `inputs numbers 5000000 1000000` with n = 2000000 (calx's
file and size: the output's sha256 is the one calx recorded).

## parmandel

Follows `parmandel.c`: the Benchmarks Game's mandelbrot bitmap, n by n, c =
(2x / n - 1.5) + (2y / n - 1)i, up to 50 iterations while |z|^2 <= 4, eight pixels a
byte, then the bitmap's 64-bit FNV-1a hash. Prints `P4 6000 6000` and
`fnv1a 0a4501e8491beb38`.

Size: n = 6,000, calx's size.

Deviations:
- F32 (calx: double). `expected.txt` is `reference/parmandel-f32.c` (the C with every
  double a float, built with `-ffp-contract=off`) at 6000, the same at 1 and 10 threads;
  the double original prints `fnv1a 6359c5069040fe52`.
- The rows are cut into 256 blocks down a balanced binary tree of parallel calls (the
  C: an OpenMP dynamic schedule over rows); the bitmap is one `Array<U32>`, a byte a
  slot, shared by the two sides of every fork through Base's `@unsafe` `Array.fork` /
  `Array.join` (as `parallel-ml/ocaml-mandelbrot`), each side writing only its rows.
- The 64-bit FNV-1a runs on two `U32` halves (the prime is 2^40 + 435).

## parspectral

Follows `parspectral.c`: the Benchmarks Game's spectral-norm power method, ten rounds
of v = AᵀA u, u = AᵀA v, 40 matrix-vector products each split by rows, every element
summed in order by one call, so the result does not depend on the thread count.
Prints sqrt(u·v / v·v) to nine decimals and its bits.

Size: n = 5,500, calx's size. Prints `1.274222493` and `info bits 3fa319b9`.

Deviations:
- F32 (calx: double; the original prints `1.274224153`). `expected.txt` is
  `reference/parspectral-f32.c` at 5500 (every double a float, `-ffp-contract=off`), the
  same at 1 and 10 threads. The bits printed are the F32's 32 (the C: the double's 64).
- Rows cut into 256 blocks down a balanced tree of parallel calls (the C: OpenMP's
  static schedule); the three vectors are `Array<F32>`, shared by the two sides of each
  fork through `Array.fork` / `Array.join`, each side writing only its rows. A and Aᵀ
  are one template `dot` instantiated with `a` and its transpose.
- `%.9f` is done exactly in `Nat` arithmetic (the F32's mantissa times 5^9, shifted
  and rounded half to even, as printf rounds).

## parsum

Follows `parsum.c`'s workload with `parsum.calx`'s cut: pi by the midpoint rule,
4 / (1 + x^2) at x = (i + 0.5) / n over n strips, times 1 / n. The strips are cut into
1,024 chunks of c, each summed in order; the chunks' sums are added up a balanced
binary tree whose two sides are parallel calls, so the result is the same at any thread
count (the C's OpenMP `reduction` is not: its last bits change with the thread count).
Prints the sum to six decimals and its bits.

Size: c = 1,000,000, n = 1,024,000,000 (calx: 2,000,000,000, not a multiple of 1,024).
Prints `3.143454` and `info bits 40492e5b`.

Deviations:
- F32 (calx: double; the original prints `3.141593` at this n). In F32, (float)i is
  rounded once i passes 2^24 and every chunk's running sum loses low bits, hence
  3.143454; the point is the reduction, not the digits. `expected.txt` is
  `reference/parsum-f32.c` at 1024000000 (float, the same chunks and tree,
  `-ffp-contract=off`), the same at 1 and 10 threads.
- The fixed chunk tree replaces the OpenMP reduction (see above).
