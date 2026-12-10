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
three), and every port prints it on bendlang/bend main 24cb8940 and on
nicolas-abril/bend `opt/integration` aec01f25, at one thread and, for the parallel
three, at ten.

Data structures. The owner's rule for these ports: where the C's work is on an
array, the Bend port works on a Bend `Array` (the C's representation is otherwise a
mix of arrays and structs, and records stay Bend datatypes). So the buffers the C
scans and splits (csv, logs, text, wordcount, hashmap's and sort's strings) are
`Array<U32>`s holding a byte a slot (the representation of
`parallel-ml/ocaml-mandelbrot`'s and `parmandel`'s bitmaps); a C string is a run of
those bytes with an explicit length or, where the C relies on it (sort, hashmap), a
0 after it; the C's hand-written hash tables are the same open-addressing tables on
arrays, with the same hash (FNV-1a's low 32 bits give the C's slots, see `hashmap`);
the arrays sort.c hands to `qsort` are sorted by a bottom-up merge sort written in the
port (macOS's `qsort` is not a merge sort). Small arrays of structs that are not the
measured work (csv's 40 groups, logs' methods and paths, wordcount's top list) are
read out into lists at the end and sorted with Base's `List.sort`, a merge sort, as
noted per program; `objects` keeps its records, names and value lists as datatypes
(see there). A byte in a 32-bit slot takes four times the C's memory.

Times: one M4 core, seconds, the second of two runs, through `tools/heavy.sh` and
`/usr/bin/time -l` (real); Bend built with `cc -std=c11 -O3`, run with
`+RTS --threads 1 --gpu off -RTS`; the C references with `cc -O3` (the parallel ones'
`float` copies with Homebrew clang `-O3 -ffp-contract=off -fopenmp`). For the
parallel three, after the slash: ten threads. The last column is the first ports'
(631ffeb, Lists and Base `String`, `Map`, `Set` and `List.sort`), main / integration
(0ddff6d2), at the size they ran.

| program | core | size (calx's) | Bend main | Bend opt/integration | C reference | list ports (631ffeb) |
|---|---|---|---:|---:|---:|---|
| `csv` | yes | 1,000,000 rows (the same) | 0.15 | 0.14 | 0.15 | 0.80 / wrong output |
| `logs` | yes | 1,000,000 lines (the same) | 0.37 | 0.32 | 0.13 | 1.90 / 0.89 at 400,000 |
| `text` | yes | 1,000,000 lines (the same) | 0.14 | 0.14 | 0.15 | 0.96 / 0.50 at 400,000 |
| `objects` | yes | 20 rounds of 200,000 (the same) | 0.78 | 0.23 | 0.38 | unchanged |
| `hashmap` | no | 2,000,000 integer keys, 500,000 strings (the same) | 0.44 | 0.42 | 0.31 | 0.97 / 0.58 |
| `sort` | no | 5,000,000 integers and doubles, 1,000,000 strings (the same) | 1.28 | 1.24 | 1.04 | 1.19 / 0.75 at 400,000 and 80,000 |
| `wordcount` | no | 5,000,000 words (the same) | 0.55 | 0.56 | 0.10 | 1.07 / 1.00 at 1,000,000 |
| `parmandel` | no | 6,000 by 6,000 (the same) | 1.23 / 0.26 | 1.22 / 0.25 | 1.22 / 0.24 | unchanged |
| `parspectral` | no | n = 5,500 (the same) | 0.76 / 0.13 | 0.70 / 0.12 | 0.78 / 0.16 | unchanged |
| `parsum` | no | 1,024,000,000 strips (2,000,000,000) | 0.60 / 0.09 | 0.59 / 0.09 | 0.59 / 0.10 | unchanged |

The Bend times include making the input (csv's alone takes about 0.06 s); the C's do
not. Peak memory on main: `logs` 520 MB (C 122 MB), `wordcount` 525 MB (48 MB), `text`
386 MB (78 MB), `sort` 330 MB (100 MB), `hashmap` 310 MB (272 MB), `csv` 258 MB
(37 MB), `objects` 124 MB (37 MB); the list ports took up to 1.1 GB at their smaller
sizes. The list ports are not kept beside the array ones: a program's directory has
one `expected.txt`, so a kept `list.bend` would have to run at the new sizes (5 to 15
times the array port's time and up to a few GB), and what they measured (Base's
`String`, `Map`, `Set` and `List.sort`) is in git at 631ffeb and in the column above.

`core.txt` holds csv, logs, text and objects, the kinds of work the repository had no
program for; it says why the others are left out.

opt/integration, a compiler bug found here, not on main: the list port of `csv`
(631ffeb) prints `gizmo "pro"""` for the five `gizmo "pro"` groups (main:
`gizmo "pro"`), still on aec01f25. A string taken from a list literal and then parsed
by a match with the nested pattern `SCon{'"', SCon{'"', t}}` loses the `""`
unquoting; a 40-line repro is kept with the work notes
(`bend-opt-results/calx/forkA/integ-bug.bend`). The array port does not hit it.

Common to all ports: a 64-bit value is a pair of `U32` halves (Bend has no 64-bit
integer; `Nat` stops at 2^48 - 1); sums that fit are `Nat`; the C's `double`s are F32
in the parallel three and exact integers elsewhere.

## csv

Follows `csv.c`. Generates calx's sales file (`inputs.calx`'s `sales`, seed 20261112,
header included) in an `Array<U32>`, a byte a slot (2^26 slots), as the C reads the
file into a byte buffer. Reads each row's five fields by hand into field buffers as the
C's `field()` does (a `"` at a field's start opens quotes, `""` inside them is one `"`,
a lone `"` closes them; line ends after the row are skipped), joins region and product
into the key buffer (the C's `snprintf("%s|%s")`), and sums rows, quantity and revenue
per key in arrays searched in order (the C's array of 64 `Group`s: key bytes, 128 a
group, key lengths, rows, quantity, revenue) and revenue by month in an `Array<Nat>`.
Prints `key|rows|quantity|revenue` per group sorted by key, then `month m revenue`.

Size: 1,000,000 rows, calx's size.

Deviations:
- Prices are read as whole cents (every price in the file has two decimals) and the
  revenue summed exactly in `Nat` cents, not in doubles; at this size the C's `%.2f`
  of its double sums prints the same digits.
- The six field buffers are slots 0, 64, ..., 320 of one `Array<U32>` (the C: six
  `char` arrays); their length caps never bind on this file and are not checked.
- A key match compares lengths, then bytes (the C: `strcmp`).
- The 40 groups are read out into a list at the end and sorted with Base's
  `List.sort` (the C: `qsort` on the array); 40 elements, too few to matter.
- The input is generated in the program; a `\r` is handled as in the C (the
  generator writes none).

expected.txt: `csv.c` on `inputs csv 1000000` (calx's file: the output's sha256 is the
one calx recorded).

## logs

Follows `logs.c`. Generates calx's access log (`access_log`, seed 1112, every draw in
calx's order) in an `Array<U32>`, a byte a slot (128 slots a line: a line is at most
139 bytes, 114 on average), and takes each line apart as the C does, with a
`memchr`-style search for each landmark: the line's `\n`; the address up to the first
space; the hour from the two digits after the next `:`; the request between the next
two `"` (the method up to its space, the path up to the next space or a `?`, its last
`/` found from the end, an all-digit last segment folded to `{id}` in a copy, the C's
`folded[128]`); the status after the spaces and the size after the next space.
Requests are counted by status (`Array<U32>`, the C's `statuses[600]`) and by hour
(requests and bytes, arrays); methods and paths go in arrays of names (64 bytes a
name), lengths, requests and bytes searched in order (the C's `Count` arrays); the
distinct addresses go in an open-addressing set on arrays (key start + 1 and length a
slot, 1,024 slots to start, FNV-1a, doubled at half full), as the C writes it. Prints
the C's lines in its order.

Size: 1,000,000 lines, calx's size (the list port ran 400,000).

Deviations:
- The set's keys point into the text (start and length); the C `malloc`s a copy of
  each. The hash is FNV-1a 64's low 32 bits, which give the C's slots (see `hashmap`).
- Method and path names compare lengths, then bytes (the C: `strlen` and `memcmp`).
- The methods and paths are read out into lists at the end and sorted with Base's
  `List.sort` (the C: `qsort`); 4 methods and a dozen paths.
- About 520 MB resident (four bytes a text byte).

expected.txt: `logs.c` on `inputs log 1000000`.

## text

Follows `text.c`: n CSV-like lines `i,user<i % 1000>,<i * 7 % 10007>.<i % 100 as two
digits>,<word>` are formatted byte by byte onto one buffer; each line is split at its
commas (a forward scan for `\n` and `,`, the C's `memchr`), its fourth field copied
upper-cased and joined with the second and third by `" | "` onto a second buffer; the
lines whose second field is `user42` counted (length 6, then a byte compare); every
`user` in the second buffer replaced by `u` in a third (a scan for `u`, then four
bytes compared, as the C's loop). Prints the three lengths and the count. Each of the
C's three `Buf`s is an `Array<U32>` (a byte a slot) with its length and capacity,
grown by doubling from 64 when a write would pass the capacity, copied into an array
one level deeper (the C's `realloc`).

Size: n = 1,000,000, calx's size (the list port ran 400,000). Prints `built 28868589`,
`out 25979699`, `matches 1000`, `replaced 22979699`.

Deviations:
- About 390 MB resident (the C: 78 MB), a byte taking a 32-bit slot.
- The five words and the literals (`,user`, `" | "`, `u`) are written from `String`
  literals a character at a time, where the C's `snprintf` and `memcpy` copy from its
  constant strings.
- Each loop that stops on a byte it reads (the scans, the line loop, the replacement
  loop) carries a fuel bound (the buffer's length) and a step datatype: Bend checks
  termination and refuses a match on a computed value.

expected.txt: `text.c` at 1000000.

## objects

Follows `objects.c`: 20 rounds of `per` records, each an id, a name `item-<id>` made
with formatting and a list of 1 + id % 8 numbers id * k; a round's records are built,
then summed (values and name lengths into one total), then the ones whose id is a
multiple of 16 kept to the end and the rest dropped. Prints the total and the kept
records' count, name lengths and values.

Size: 20 rounds of 200,000, calx's size. Prints `total 120000121888890` and
`kept 250000 2930554 499998000000`.

Data structures: kept as datatypes, not Arrays. A record is a `Record{id, name,
values}` constructor (the C's malloc'd struct) with a `String` name and a `List` of
values; a round's batch and the kept records are lists, where the C keeps arrays of
pointers grown by doubling. The workload is many small allocations and their release,
and the list does the same work: one cell a record, walked in order, a dropped record
freed when its round's list is consumed. A Bend `Array` of records would add work the
C does not do: `Array.new` needs a `Data` element and a record is a `Type`, so the
array would be a hand-built tree of empty/full slots, read by swapping a record out
and back, and copied slot by slot at every doubling.

Deviations:
- The kept records are pushed onto a list, so they come out in reverse; the sums are
  the same.
- The summing pass hands each record back (rebuilt from its fields) for the keeping
  pass, since a list is consumed by reading it.
- The numbers are `Nat` (the C: int64). The total passes compiled `Nat`'s 2^48 - 1
  above about 6 million records (30 rounds of 200,000), so the program stops there:
  it runs only with no arguments (one argument doubles per).

expected.txt: `objects.c` at 20 200000 (the same as calx's recorded output hash).

## wordcount

Follows `wordcount.c`. Generates calx's text (`words`, seed 777: a vocabulary of 50,000
made-up words, their letters in an `Array<U32>` at 16 a word and their lengths in
another, then n words drawn by Zipf's law with calx's binary search, 17 probes of an
`Array<Nat>`; one word in 10 capitalized, one in 20 each followed by `.`, `,` or `'s`,
twelve to a line) as bytes in an `Array<U32>`, a byte a slot, grown by doubling from
2^20 slots when a word might not fit. Then, as the C: lowercases it in place, splits it
into runs of ASCII letters (so `'s` counts as the word `s`), and counts them in an
open-addressing table on three `Array<U32>`s (the C's `Slot`: the word's start + 1 in
the text, its length, its count; 1,024 slots to start, FNV-1a, linear probing, keys
compared by length then bytes, doubled at half full). Prints `words`, `distinct` and
the 20 most common, ties by the word.

Size: 5,000,000 words, calx's size (the list port ran 1,000,000; the text is 44.7 MB).

Deviations:
- The Zipf draw is in 43-bit fixed point instead of f64: term r of the harmonic sum
  is 2^43 / (r + 1) rounded to nearest, cum[r] the running sum, and a draw
  u = next() >> 11 maps to x = floor(u * total / 2^53), the product exact in 16-bit
  digits on `Nat` (`inputs words-fixed`). At 5,000,000 words, `inputs words` (calx's
  f64 draw) and `words-fixed` write the same bytes, so the text is calx's.
- The hash is FNV-1a 64's low 32 bits, which give the C's slots (see `hashmap`).
- The ranking: the table's words are read out into a list of (word, count) records
  and sorted with Base's `List.sort` (the C: copies the slots into an array and
  `qsort`s it); 48,556 entries.

expected.txt: `wordcount.c` on `inputs words-fixed 5000000`.

## sort

Follows `sort.c`: N 63-bit integers, N doubles in [0, 1e6) and S strings of 8 to 16
lowercase letters (`numbers`, seed 5150: an integer and a double per index, then the
strings), each array sorted, and the elements at k * len / 10 (k = 0 .. 10, the last
clamped) printed as `%lld %.6f %s`. The integers and the doubles are each an
`Array<U32>` (an element's high and low halves at 2i and 2i + 1); the strings are
bytes in one `Array<U32>`, a byte a slot, each ended by a 0 (sort.c's strings.txt
once its `\n`s are 0s), and `strs` an `Array<U32>` of where each starts (the C's
`char **`). Each array is sorted by a bottom-up merge sort written in the port (runs
of 1, 2, 4, ... merged into a second array, the two swapped each pass); the strings'
merge compares as `strcmp` does, byte by byte up to a difference or a 0.

Size: N = 5,000,000, S = 1,000,000, calx's sizes (the list port ran 400,000 and
80,000).

Deviations:
- The sort is a merge sort; the C calls `qsort` (on macOS not a merge sort), so the
  number of comparisons differs. The output is the same: equal elements are equal.
- 64-bit values are pairs of `U32` halves; the generator's 64-bit multiply is built
  from 16-bit partial products.
- Bend has no f64: each double is kept as m = next() >> 11, the 53-bit integer it is
  m / 2^53 * 1e6 of, so sorting by m is the doubles' order; `%.6f` is computed exactly
  with 16-bit limbs on `Nat` (m * 10^6 rounded to 53 bits, ties to even, then to six
  decimals, ties to even), so the output is the C's digit for digit.
- The text array has room for 17 bytes a string (16 letters and the 0).

expected.txt: `sort.c` on `inputs numbers 5000000 1000000`.

## hashmap

Follows `hashmap.c`: open addressing with linear probing, doubled at half full. An
integer map: n keys (the first n integers) inserted with their index, the first 2n
looked up (the second half missing) and the values found summed, every other key of
the first n removed (a tombstone), the first n looked up again and the values left
summed. A string map: the first half of the strings inserted with their index, all
looked up. Prints the `inserted`, `found`, `left` and `strings` lines.

Size: n = 2,000,000 on 5,000,000 integers and 1,000,000 strings, calx's size.

Data: integer slots are four `U32` cells of one array (state, key high, key low,
value), like the C's struct, 16 slots to start. The strings are bytes in one
`Array<U32>`, a byte a slot, each ended by a 0 (hashmap.c reads strings.txt and turns
each `\n` into a 0; room for 17 bytes a string), and `words` is an `Array<U32>` of
their offsets; lengths are found by scanning to the 0, as `strlen` does. The string
map is three `Array<U32>`s for the C's slot fields: the key (its offset in the text
plus 1, 0 for an empty slot), its length and its value; a key matches when its length
and then its bytes are equal (memcmp), and growing rehashes each key to the first
empty slot from its home.

Deviations:
- Only the first 2n integers are stored; the other draws are made and dropped, so the
  strings come out the same.
- Keys are `(hi, lo)` `U32` pairs; `home()` (bits 32 and up of the low 64 bits of
  key * 0x9E3779B97F4A7C15) is computed exactly from 32-bit pieces.
- The string hash is FNV-1a 64's low 32 bits (offset 0x84222325, prime 435): the low
  bits of the 64-bit hash depend only on those of the offset and the prime, and the
  table mask is below 2^32, so every slot is the C's.
- A string key points into the text; the C copies it into a malloc'd string. Sums are
  `Nat`.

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
