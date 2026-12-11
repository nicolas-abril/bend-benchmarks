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

Inputs. calx's programs `csv`, `logs`, `wordcount`, `sort` and `hashmap` read files
that `bench/inputs.calx` makes from a seeded xorshift64* generator; `inputs.c` writes the
same files at any size (`inputs csv|log|words|words-fixed N`, `inputs numbers N S DIR`),
and at calx's full sizes the C references print, on `inputs.c`'s files, exactly the
output calx recorded (`bench/results/suite-linux.json`, sha256) for csv, logs,
wordcount, sort, hashmap, text and objects. The five Bend ports read the same files
as their C references, named by the same arguments (`IO.args`, the C's `argv`; each
program's `args.txt`), and parse them as the C does. `inputs.sh DIR` builds `inputs.c`
and writes the files at calx's sizes (about 250 MB, not committed); `tools/run.py` runs
it once into its inputs directory (`--inputs`, default
`~/.cache/bend-benchmarks/inputs`, then `calx/`) and passes the paths from
`args.txt` (see the top README's "Running"). By hand:

    sh calx/inputs.sh /tmp/calx-in
    ./csv +RTS --threads 1 -RTS /tmp/calx-in/sales.csv
    ./logs +RTS --threads 1 -RTS /tmp/calx-in/access.log
    ./wordcount +RTS --threads 1 -RTS /tmp/calx-in/words.txt
    ./sort +RTS --threads 1 -RTS /tmp/calx-in/numbers
    ./hashmap +RTS --threads 1 -RTS /tmp/calx-in/numbers 2000000

The ports read a file with bend2-libs' byte-words (`tools/lib/byte-words/`, a copy of
nicolas-abril/bend2-libs @ 6d75223 with its licence): `io.bend`'s `read` is a foreign C
effect (with a JS twin) that reads the whole file into an `Array<U32>` in one step,
straight into the array (sized from the file's size, no copy of the file beside it),
four bytes a word, little-endian, with three spare zero words after them; `words.bend`'s
`byte_at` reads a byte. Nothing beyond bendlang/bend main is needed. Reading takes 4 to
21 ms of each program (the table's "read" column, measured alone). `text` and
`objects` build their input in the program, as their C does, and the parallel three
have none.

Sizes. The five that read files take their size from the files (and `hashmap` its
n from its second argument, as the C); `text` and `objects` from the length of
`IO.args` (1 with no arguments, as in the rest of the repository), so no compiler sees
a literal size; the parallel three likewise. `expected.txt` is the C reference's output
at the port's size (the float copy's for the parallel three). Every port prints it on
bendlang/bend main 24cb8940 and on nicolas-abril/bend `opt/integration` (aec01f25; the
five that read files rechecked on 03b67027 after the change to reading), at one thread
and, for the parallel three, at ten.

Data structures. The owner's rule for these ports: where the C's work is on an
array, the Bend port works on a Bend `Array` (the C's representation is otherwise a
mix of arrays and structs, and records stay Bend datatypes). So the files the C reads
into a buffer and scans (csv, logs, wordcount, hashmap's and sort's) are the
`Array<U32>` byte-words reads them into, four bytes a word, little-endian, each byte
read with `byte_at` (a word read, a shift and a mask), and sort's and hashmap's 64-bit
numbers are that array's word pairs as the file has them (low half at 2i, high at
2i + 1); a C string is a run of those bytes with an explicit length or, where the C
relies on it (sort, hashmap), a 0 after it (the `\n`s made 0s by a read-modify-write
of their word). Unpacking each file once into a byte a slot instead was measured: it
costs 18 to 40 ms and saves about as much in the scans (csv 0.192 s, logs 0.286 s,
wordcount 0.171 s on main, against 0.200, 0.293 and 0.173 packed) but takes about
three times the memory (377, 797, 399 MB), so the ports stay on the packed words. The
buffers the C builds (text's three, csv's field buffers, logs' folded path) are
`Array<U32>`s holding a byte a slot (the representation of
`parallel-ml/ocaml-mandelbrot`'s and `parmandel`'s bitmaps); the C's hand-written hash tables are the same open-addressing tables on
arrays, with the same hash (FNV-1a's low 32 bits give the C's slots, see `hashmap`);
the arrays sort.c and wordcount.c hand to `qsort` are sorted by a bottom-up merge sort
written in the port (macOS's `qsort` is not a merge sort). Small arrays of structs that
are not the measured work (csv's 40 groups, logs' methods and paths) are read out into
lists at the end and sorted with Base's `List.sort`, a merge sort, as noted per
program; `objects` keeps its records, names and value lists as datatypes
(see there). A byte in a 32-bit slot takes four times the C's memory; a packed file
the same as the C's buffer.

Times: one M4 core, seconds, the second of two runs, through `tools/heavy.sh` and
`/usr/bin/time -l` (real; the five that read files: `hyperfine -N --warmup 1 --runs
1`, on the same files as the C); Bend built with `cc -std=c11 -O3`, run with
`+RTS --threads 1 --gpu off -RTS`; the C references with `cc -O3` (the parallel ones'
`float` copies with Homebrew clang `-O3 -ffp-contract=off -fopenmp`). For the
parallel three, after the slash: ten threads. "read" is a program that only reads
the port's files with byte-words (start-up included). "made in the program" is the
array ports before they read files (b77eab0, main 24cb8940 / integration aec01f25),
their times including making the input. The last column is the first ports'
(631ffeb, Lists and Base `String`, `Map`, `Set` and `List.sort`), main / integration
(0ddff6d2), at the size they ran.

| program | core | size (calx's) | read | Bend main | Bend opt/integration | C reference | made in the program (b77eab0) | list ports (631ffeb) |
|---|---|---|---:|---:|---:|---:|---|---|
| `csv` | yes | 1,000,000 rows, 37 MB (the same) | 0.009 | 0.200 | 0.197 | 0.156 | 0.15 / 0.14 | 0.80 / wrong output |
| `logs` | yes | 1,000,000 lines, 114 MB (the same) | 0.021 | 0.165* | 0.142* | 0.127* | 0.37 / 0.32 | 1.90 / 0.89 at 400,000 |
| `text` | yes | 1,000,000 lines (the same) | | 0.14 | 0.14 | 0.15 | | 0.96 / 0.50 at 400,000 |
| `objects` | yes | 20 rounds of 200,000 (the same) | | 0.78 | 0.23 | 0.38 | | unchanged |
| `hashmap` | no | 2,000,000 integer keys, 500,000 strings, 53 MB read (the same) | 0.013 | 0.350 | 0.336 | 0.275 | 0.44 / 0.42 | 0.97 / 0.58 |
| `sort` | no | 5,000,000 integers and doubles, 1,000,000 strings, 93 MB (the same) | 0.022 | 1.276 | 1.227 | 1.041 | 1.28 / 1.24 | 1.19 / 0.75 at 400,000 and 80,000 |
| `wordcount` | no | 5,000,000 words, 45 MB (the same) | 0.010 | 0.116* | 0.113* | 0.091* | 0.55 / 0.56 | 1.07 / 1.00 at 1,000,000 |
| `parmandel` | no | 6,000 by 6,000 (the same) | 1.23 / 0.26 | 1.22 / 0.25 | 1.22 / 0.24 | unchanged |
| `parspectral` | no | n = 5,500 (the same) | 0.76 / 0.13 | 0.70 / 0.12 | 0.78 / 0.16 | unchanged |
| `parsum` | no | 1,024,000,000 strips (2,000,000,000) | 0.60 / 0.09 | 0.59 / 0.09 | 0.59 / 0.10 | unchanged |

\* `logs` since its word-at-a-time search and key arena (main 698b3c90, integration
79d010ee): a cluster mini (M4), wall seconds, the median of 9 runs, the local machine
being busy; there the first version took 0.258 s on main, 0.234 s on integration, and
the C 0.127 s (locally 0.293, 0.293 and 0.139). `wordcount` since its table became
an array of `Slot` records with keys compared a word at a time and its ranking an
array sort (main 7b935ffd, integration 9bce56e6): likewise, a cluster mini, the
median of 9; there the earlier version took 0.152 s on main, 0.147 s on integration,
and the C 0.091 s (locally 0.173, 0.169 and 0.103).

`csv` reading its file (0.200 s) is slower than it was making the file in the program
(0.15 s, of which making the file about 0.06 s), with fewer instructions (2.52G
against 2.93G) but more cycles (0.79G against 0.63G); not looked into (a code
placement effect is likely; the unpacked variant above runs the same). Peak memory
on main: `sort` 233 MB (C 105 MB), `hashmap` 224 MB (285 MB), `logs` 149 MB (128 MB),
`wordcount` 75 MB (50 MB), `csv` 69 MB (39 MB), `text` 386 MB (78 MB), `objects`
124 MB (37 MB). The five that read files took 328, 279, 265, 130 and 108 MB with
byte-words at ac0ea0f, whose `read` held a buffer of the whole file beside the array
while it copied; since 6d75223 it reads straight into the array (a cluster mini, main
7b935ffd, the same on integration 9bce56e6; 0.02 to 0.06 G fewer instructions, cycles
within 1%, the same output). The ports that made their input took up to 525 MB, the list ports up
to 1.1 GB at their smaller sizes. The list ports are not kept beside the array ones: a program's directory has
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

Follows `csv.c`. Reads the file named by its argument (calx's sales file,
`inputs.calx`'s `sales`, seed 20261112, header included) with byte-words into an
`Array<U32>`, four bytes a word, as the C reads it into a byte buffer. Skips the
header to its `\n`, reads each row's five fields by hand into field buffers as the C's
`field()` does (a `"` at a field's start opens quotes, `""` inside them is one `"`, a
lone `"` closes them; line ends after the row are skipped), joins region and product
into the key buffer (the C's `snprintf("%s|%s")`), and sums rows, quantity and revenue
per key in arrays searched in order (the C's array of 64 `Group`s: key bytes, 128 a
group, key lengths, rows, quantity, revenue) and revenue by month in an `Array<Nat>`.
Prints `key|rows|quantity|revenue` per group sorted by key, then `month m revenue`.

Size: 1,000,000 rows (`inputs csv 1000000`, 37 MB), calx's size.

Deviations:
- Prices are read as whole cents (every price in the file has two decimals) and the
  revenue summed exactly in `Nat` cents, not in doubles; at this size the C's `%.2f`
  of its double sums prints the same digits.
- The six field buffers are slots 0, 64, ..., 320 of one `Array<U32>`, a byte a slot
  (the C: six `char` arrays); their length caps never bind on this file and are not
  checked.
- A key match compares lengths, then bytes (the C: `strcmp`).
- The 40 groups are read out into a list at the end and sorted with Base's
  `List.sort` (the C: `qsort` on the array); 40 elements, too few to matter.
- A `\r` is handled as in the C (the file has none).

expected.txt: `csv.c` on `inputs csv 1000000` (calx's file: the output's sha256 is the
one calx recorded).

## logs

Follows `logs.c`. Reads the access log named by its argument (calx's `access_log`,
seed 1112) with byte-words into an `Array<U32>`, four bytes a word, and takes each line
apart as the C does, with a `memchr` for each landmark, a word at a time as a C
library's (the word xor the byte repeated has a zero byte where the byte is, which
`(x - 0x01010101) & ~x & 0x80808080` flags): the line's `\n`;
the address up to the first space; the hour from the two digits after the next `:`;
the request between the next two `"` (the method up to its space, the path up to the
next space or a `?`, its last `/` found from the end, an all-digit last segment folded
to `{id}` in a copy, the C's `folded[128]`, a byte a slot); the status after the
spaces and the size after the next space. Requests are counted by status
(`Array<U32>`, the C's `statuses[600]`) and by hour (requests and bytes, arrays);
methods and paths go in arrays of names (64 bytes a name), lengths, requests and bytes
searched in order (the C's `Count` arrays; a name is compared with the text's bytes
for a method, the folded copy's for a path); the distinct addresses go in an
open-addressing set on arrays (1,024 slots to start, FNV-1a, doubled at half full), as
the C writes it, each key copied at the end of an arena (an `Array<U32>`, the C's
`malloc`ed copies one after another): its length, then its bytes four a word, a slot
holding where it starts. A key is compared by its length (the C's `strlen`), then a
word at a time (`memcmp`). Prints the C's lines in its order.

Size: 1,000,000 lines (`inputs log 1000000`, 114 MB), calx's size (the list port ran
400,000).

Deviations:
- The set's keys are copied into one arena, each with its length before it; the C
  `malloc`s each copy with a 0 after it. The hash is FNV-1a 64's low 32 bits, which
  give the C's slots (see `hashmap`).
- Method and path names compare lengths, then bytes (the C: `strlen` and `memcmp`).
- The methods and paths are read out into lists at the end and sorted with Base's
  `List.sort` (the C: `qsort`); 4 methods and a dozen paths.

expected.txt: `logs.c` on `inputs log 1000000`.

The first version (915befc) searched a byte at a time (`byte_at`, 13 instructions a
byte) and kept the set's keys as start and length into the text, in two arrays: 0.293
s on main, 2.1 times the C. By phase, cycles on one cluster mini (variant programs
that stop after each phase; Bend main / C): reading 0.07 / 0.04 G, finding the line
ends 0.25 / 0.05, the other fields 0.42 / 0.20, the address set 0.29 / 0.14, methods,
paths and counts 0.08 / 0.11; 1.11 / 0.53 in all. The word-at-a-time `memchr` takes
the line ends to 0.09 and the fields to 0.29 (libc's `memchr` hand-put in the emitted C
would save 0.02 G more), the arena takes the set to 0.14 (keys in the 114 MB text
missed the cache where the C's small copies hit: the C itself, its keys pointed into
its text, takes 0.21): 0.70 G in all, 1.3 times the C. On `opt/integration` (08b251a3)
the methods' and paths' searches compile to work-loop cases (#60's Bool split builds a
closure where `ct.add` passes `search(pk, ...)` as an argument): 0.78 G; with
nicolas-abril/bend's `opt/split-tail` (#73) merged, 0.59 G, 1.11 times the C. Peak
memory, 265 MB against the C's 128 while byte-words' `read` held its own buffer of the
file (128 MB) beside the array as it copied; since byte-words 6d75223 reads straight
into the array, 149 MB (and 0.01 G fewer cycles).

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

Follows `wordcount.c`. Reads the text named by its argument (calx's `words`, seed 777:
a vocabulary of 50,000 made-up words drawn by Zipf's law, one word in 10 capitalized,
one in 20 each followed by `.`, `,` or `'s`, twelve to a line) with byte-words into an
`Array<U32>`, four bytes a word. Then, as the C: lowercases it in place, splits it into
runs of ASCII letters (so `'s` counts as the word `s`), and counts them in an
open-addressing table, an `Array<Slot>` (the C's array of `Slot` structs, a `Slot`
record of three `U32`s in a 16-byte cell as the C's: the word's start + 1 in the text,
its length, its count; 1,024 slots to start, FNV-1a, linear probing, keys pointing
into the text and compared there by length then bytes, doubled at half full). Copies
the used slots into an `Array<Slot>` (the C's `top`), sorts it by count, more first,
then by the word (the C's `by_count`: `memcmp` of the shorter length, then the
lengths), and prints `words`, `distinct` and the first 20.

Size: 5,000,000 words (`inputs words 5000000`, 44.7 MB), calx's size (the list port
ran 1,000,000).

Deviations:
- The lowercasing goes a word (four bytes) at a time, branch-free: a byte's low seven
  bits plus 63 reach bit 7 from `A` up, plus 37 from `[` up, and bytes from 128 are
  kept (the C: a byte at a time, `A` to `Z`). The same bytes come out.
- The hash is FNV-1a 64's low 32 bits, which give the C's slots (see `hashmap`).
- The key compare (the C's `memcmp`) goes a word at a time, as a C library's: each
  side's next four bytes from its last aligned word and the one after, the last
  window masked to the bytes left. The ranking's tie compare goes a byte at a time.
- The ranking's sort is a bottom-up merge sort (the C: `qsort`); 48,556 entries.
- The split is one loop over the bytes holding where the current word started (the
  C: two loops, to a word's start and to its end); spelled as the C's two loops it
  ran 0.04 G cycles slower on main.
- An earlier version (915befc) kept the table in three `Array<U32>`s, compared keys a
  byte at a time and ranked a list of (word, count) records with Base's `List.sort`,
  building every word's `String`: 1.6 to 1.7 times the C (above). Bounded on a cluster
  mini (cycles, main / integration / C, by programs stopped after each phase): the
  table took 0.25 / 0.26 / 0.10 G and the ranking 0.08 / 0.05 / 0.02 G; now 0.13 /
  0.13 / 0.10 G and 0.03 / 0.03 / 0.03 G. The `Slot` array alone changed little; the
  word-at-a-time compare and the array sort took the rest. What is left (1.2 to 1.3
  times the C) is mostly reading bytes from the packed words: each `byte_at` is a
  word read, a shift and a mask where the C reads a byte, and the scan and the hash
  read every byte (scan 0.23 / 0.22 / 0.17 G, hash 0.07 / 0.07 / 0.05 G); with
  `byte_at` made one byte load by hand in the generated C the port runs at 1.1 times
  the C.

expected.txt: `wordcount.c` on `inputs words-fixed 5000000`, which at this size writes
the same bytes as `inputs words` (calx's f64 Zipf draw; `words-fixed` is the
fixed-point draw the earlier port, which made its text in the program, used).

## sort

Follows `sort.c`: reads `DIR/ints.bin` (N 64-bit integers), `DIR/floats.bin` (N
doubles) and `DIR/strings.txt` (a string a line), DIR its argument (calx's `numbers`,
seed 5150), each with byte-words into an `Array<U32>`, four bytes a word; sorts the
three arrays and prints the elements at k * len / 10 (k = 0 .. 10, the last clamped)
as `%lld %.6f %s`. The integers and the doubles are their files' arrays as read: an
element's low and high halves at words 2i and 2i + 1. The strings are split as the C
splits them (each `\n` made a 0, a 0 byte ending the text, `strs`, an `Array<U32>` of
where each starts, grown by doubling from 1,024 as the C's `char **`). Each array is
sorted by a bottom-up merge sort written in the port (runs of 1, 2, 4, ... merged into
a second array, the two swapped each pass); the numbers compare as `int64_t` and
`double` do, through a key made in the comparison (the high half's sign bit flipped,
and, for a double whose sign bit is set, every bit flipped); the strings' merge
compares as `strcmp` does, byte by byte up to a difference or a 0.

Size: N = 5,000,000, 1,000,000 strings (`inputs numbers 5000000 1000000`, 93 MB),
calx's sizes (the list port ran 400,000 and 80,000).

Deviations:
- The sort is a merge sort; the C calls `qsort` (on macOS not a merge sort), so the
  number of comparisons differs. The output is the same: equal elements are equal.
  A -0 sorts before a 0 (the C: equal, so in no set order); no NaN is ordered.
- `%.6f` is computed exactly from the double's bits with 16-bit limbs on `Nat`
  (significand M and exponent: M * 10^6 / 2^k rounded to an integer, ties to even, as
  printf rounds), so the output is the C's digit for digit; it is exact while that
  integer fits `Nat`'s compiled 48 bits (|x| below about 2.8e8; calx's doubles are
  below 10^6), and an inf or a NaN is not printed as the C does.
- 64-bit values are pairs of `U32` halves; `%lld` of a negative prints its two's
  complement's magnitude after a `-`.

expected.txt: `sort.c` on `inputs numbers 5000000 1000000`.

## hashmap

Follows `hashmap.c`: open addressing with linear probing, doubled at half full. Reads
`DIR/ints.bin` and, after the integer map's passes, `DIR/strings.txt`, DIR its first
argument and n its second (`atol`), each with byte-words into an `Array<U32>`, four
bytes a word. An integer map: n keys (the file's first n integers) inserted with their
index, the first 2n looked up (the second half missing) and the values found summed,
every other key of the first n removed (a tombstone), the first n looked up again and
the values left summed. A string map: the first half of the lines inserted with their
index, all looked up. Prints the `inserted`, `found`, `left` and `strings` lines.

Size: n = 2,000,000 on 5,000,000 integers and 1,000,000 strings (`inputs numbers
5000000 1000000`, args `DIR 2000000`), calx's size.

Data: a key is the file's word pair (low half at 2i, high at 2i + 1 of ints.bin's
array). Integer slots are four `U32` cells of one array (state, key high, key low,
value), like the C's struct, 16 slots to start. The strings are split as the C splits
them (each `\n` made a 0, `words` an `Array<U32>` of where each starts, grown by
doubling from 1,024); lengths are found by scanning to the 0, as `strlen` does. The
string map is three `Array<U32>`s for the C's slot fields: the key (its offset in the
text plus 1, 0 for an empty slot), its length and its value; a key matches when its
length and then its bytes are equal (memcmp), and growing rehashes each key to the
first empty slot from its home.

Deviations:
- `home()` (bits 32 and up of the low 64 bits of key * 0x9E3779B97F4A7C15) is computed
  exactly from 32-bit pieces.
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
