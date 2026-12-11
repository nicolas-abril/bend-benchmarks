# The Computer Language Benchmarks Game in Bend

Ports of the Benchmarks Game programs
(https://benchmarksgame-team.pages.debian.net/benchmarksgame/), from the
sources in `benchmarksgame-team/benchmarksgame` at commit 40296663ed (see
`ORIGIN.md`). Each port follows one reference program, named in its header and
copied to `<name>/reference/` with one or two others; this file says what each
program does, its size, and every way the port differs from its reference.

Every port is sequential, as its reference is: the Benchmarks Game's fastest
programs are multi-threaded, the ones followed here are the plain single-threaded
ones.

Sizes come from the length of `IO.args` (1 with no arguments), so no compiler
lane sees a literal size and folds the work, except in `reverse-complement` and
`regex-redux`, which read fasta's output from the file their argument names
(`args.txt`, `$INPUTS/fasta-N.txt`), as their references read it from stdin;
`inputs.sh DIR` writes the files with the C fasta reference (`tools/run.py`
runs it, see the top README's "Input files"). Run the others with no
arguments:

    bun <bend2>/bend2/main.ts clbg/fannkuch-redux/main.bend -o x.c
    cc -std=c11 -O3 -w x.c -o x -lpthread
    ./x +RTS --threads 1 --gpu off -RTS

Run times below are one M4 core, `--threads 1`, on bend2 main 0e2f38f7.

Common to all ports:
- A `match` in Bend inspects a parameter, not a computed value, and a read
  from an `Array` hands back the array beside the element. A loop whose body
  reads an array and tests what it read is therefore a chain of small defs,
  each taking the previous one's result as a parameter, and a loop whose
  continuation depends on such a test is one def that takes the test's
  outcome as a parameter (a small sum type, `Peek`, `Next`, ...).
- A `while` loop counts down a `Nat` fuel that bounds its iterations (the
  termination checker needs one); the bound is stated where it is not obvious.
- The C programs' `int` is a `U32` with wrapping arithmetic; a signed result
  is printed as two's complement.

## fannkuch-redux

Follows `fannkuchredux.gcc` (C, by Joseph Piché, from the Java program by
Oleg Mazurov and Isaac Gouy); `reference/` also has `fannkuchredux.ghc`
(Haskell, by Miha Vučkovič, lists).

For every permutation of 0..n-1, in the order of the reference's count-array
walk (rotate the first r+1 elements, count down `count[r]`), copy it and
reverse its first k+1 elements while k = perm[0] is not 0; print the checksum
(flip counts summed with alternating signs, by permutation index) and the
largest flip count.

Size: n = 11 (the Benchmarks Game runs n = 12). n is 10 plus the length of
`IO.args`, so one argument runs n = 12 (28 s in Bend, 26 s for the C
reference). Prints `556355` and `Pfannkuchen(11) = 51`. Bend, one thread:
2.3 s; the C reference (`cc -O3`): 2.0 s.

Deviations:
- `perm`, `perm1` and `count` are `Array<U32>` of 16 slots (the C program's
  are `int[n]`); n is at most 16.
- The copy of `perm1` into `perm` is `Array.clone` of all 16 slots.
- The flip loop counts down a fuel of 2^n (the flip count of a permutation of
  n is below the Fibonacci number F(n+1)); the outer loop a fuel of n!, the
  number of permutations; the `while (1)` that advances the permutation a
  fuel of n, the largest r.
- The outer loop's three phases (fill `count`, flip a copy, advance) are one
  def, `iter`, returning a `Step`; `run` accumulates the checksum and the
  maximum. The reference prints the checksum inside `fannkuchredux` and the
  maximum in `main`; the port prints both at the end.
- The checksum's sign is a multiplication by 1 or -1 (wrapping), not a
  branch.

Expected output: the C reference built here with Apple clang (`cc -O3`) and
run with `11` prints the same two lines; the Haskell reference (`ghc -O2`)
prints them too, and both print the archive's `7_out` at n = 7.

## spectral-norm

Follows `spectralnorm.gcc-8.gcc` (C, by Sebastien Loisel); `reference/` also
has `spectralnorm.ocaml-2.ocaml` (OCaml, the same program with arrays) and
`spectralnorm-f32.c`, the C program with every `double` a `float`, written for
this repository as the check of the port's arithmetic.

Ten rounds of the power method on At A, where A(i, j) = 1 / ((i+j)(i+j+1)/2 +
i + 1) cut to N x N: `v = At(A u)`, `u = At(A v)`, each product a double loop
over i and j with A computed on the fly; then print sqrt(u.v / v.v).

Size: N = 5500, the Benchmarks Game's size. Prints `1.27422`. Bend, one
thread: 0.86 s; the C reference (`cc -O3`): 0.78 s.

Deviations:
- F32 instead of double: Bend has no 64-bit float. In F32 the result is
  1.2742225 (the C program in `float` prints 1.274222493) where the double
  reference prints 1.274224153: the sums of 5500 terms lose about 1.5e-6.
  The port prints five decimals, `1.27422`, where the two agree (a sixth
  would print 1.274222 against 1.274224). The reference prints nine
  (`%0.9f`). At N = 5500, (i+j)(i+j+1)/2 + i + 1 reaches 6e7, past 2^24,
  so its conversion to F32 rounds, as the `float` C program's does; in the
  double reference it is exact.
- The decimals are printed by `show.fixed`: the value times 10^5, rounded
  half up, as an integer with a point (Bend's `F32.show` prints the shortest
  decimal that reads back to the same F32).
- `u`, `v` and the temporary are `Array<F32>` of 8192 slots (the next power
  of two). The temporary is allocated once and passed along (the C program
  allocates it on the stack per call).
- The inner loop reads `u[j+1]` one step ahead (a read hands back the array
  beside the element, and the loop's next step takes that pair as its
  parameter), so each row reads one slot past its end, never used.
- The two products are one def, `times`, with the matrix element as a
  template (`~eval_A` or `~eval_At`).

Expected output: the C reference (`cc -O3`, with and without
`-ffp-contract=off`) and the OCaml reference (`ocamlopt`) print
`1.274224153` at 5500; rounded to five decimals, `1.27422`. The Bend port's
unrounded F32, printed with `F32.show`, is `1.2742225`, the `float` C
program's 1.274222493 to F32 precision (also at N = 100, 1000 and 2000).
At N = 100 the port prints `1.27422` and the archive's `100_out` is
`1.274219991`.

## fasta

Follows `fasta.gcc` (C, by Paul Hsieh); `reference/` also has
`fasta.ocaml-3.ocaml` (OCaml, by Troestler Christophe and others).

Writes three DNA sequences in FASTA format with lines of 60 letters: `ONE`,
2n letters cycling through the 287-letter ALU sequence; `TWO`, 3n letters drawn
from the 15-letter IUB alphabet; `THREE`, 5n letters drawn from 4 letters with
human frequencies. A draw steps the linear congruential generator `s = (s *
3877 + 29573) mod 139968` (seed 42, carried from `TWO` into `THREE`) and finds
the letter by a binary search over the cumulative probabilities.

Size: n = 25,000,000, the Benchmarks Game's size (254,166,745 bytes of output).
Prints `bytes 254166745` and `fnv1a 1001223121`. Bend, one thread: 1.3 s; the C
reference (`cc -O3`) writing to `/dev/null`: 1.7 s.

Deviations:
- The output is not written. The port prints the byte count and the 32-bit
  FNV-1a hash of the output it generates, and `clbg/digest.c` computes the
  same two numbers from a reference's output (`./fasta 25000000 |
  ./digest`). The output is 254 MB at this size, too large for an
  `expected.txt`, and a size small enough to store would run for
  milliseconds. Each letter is hashed as it is generated; the reference
  collects a line in a buffer and `puts` it.
- The generator and the search are in integers. The reference draws `r =
  s / 139968` in double and compares it with cumulative probabilities summed
  in double; the port compares `s` with integer thresholds, the count of
  states `s` in 0..139967 for which the reference's `r` is below each
  cumulative probability (computed once, in double, with the reference's
  order of summation; for each cumulative probability those states are a
  prefix of 0..139967, so the comparison is exact). Bend has no 64-bit float,
  and in F32 the draws would differ near the boundaries.
  `fasta.gcc-7.gcc` in the archive does the same with `float`
  thresholds.
- The alphabets are `Array<U32>` (thresholds, letter codes); ALU is an
  `Array<U32>` of letter codes, and the repeat walks it with an index that
  wraps at 287, where the reference prints the tail of the string from the
  index and then the head.
- The binary search counts down a fuel of 5 (15 entries need at most 4
  halvings).

Expected output: the C reference (`cc -O3`) and the OCaml reference
(`ocamlopt`) print the archive's `1000_out` at n = 1000; at 25,000,000 both
piped through `clbg/digest.c` print the two lines above. At n = 1000 the port
prints `bytes 10245`, `fnv1a 1656148202`, the digest of `1000_out`.

## k-nucleotide

Follows `knucleotide.ocaml` (OCaml, by Troestler Christophe, modified by
Mauricio Fernandez and glacialthinker); `reference/` also has
`knucleotide.gcc` (C, with klib's `khash.h` and OpenMP; not built here).

Takes the sequence `THREE` of fasta's output, upper-cased, and for k = 1 and 2
counts every k-letter substring in a hash table keyed by strings and prints
each with its percentage of the total, sorted by count descending, then key
ascending (`%.3f`); then for each of GGT, GGTA, GGTATT, GGTATTTTAATT and
GGTATTTTAATTTATAGT counts every substring of its length and prints its
count.

Size: the input is fasta's at n = 250,000, a sequence of 1,250,000 letters
(the Benchmarks Game reads fasta's output at n = 25,000,000). Bend, one thread:
1.4 s; the OCaml reference (`ocamlopt`, reading the input from a file): 0.14 s.

Deviations:
- The input is generated in the program, not read from stdin: the 3n draws
  of fasta's `TWO` advance the generator (no letters are picked), then the
  5n letters of `THREE` are drawn with fasta's generator and selection, the
  code of `clbg/fasta` (see its deviations). The reference reads the lines of
  fasta's output from stdin, skips to `>THREE`, and joins the lines.
- The sequence is an `Array<U32>` of letter codes, upper-cased as they are
  stored (the reference's `String.uppercase_ascii`); a key is a `String` of k
  letters read from it (the reference blits k bytes into a buffer).
- The hash table is an `Array<Chain>` of 2^18 buckets (OCaml's `Hashtbl`
  starts with 0x40000 and grows; this one does not grow), each a chain of
  (key, count) cells; the hash is the reference's `h * 5 + code` (in U32;
  the bucket is its low 18 bits, as in OCaml before it grows). A count is
  incremented by taking the bucket's chain out of the array (`Array.swap`),
  rebuilding it with the count one higher (a new key goes at the end of the
  chain, OCaml's `Hashtbl.add` puts it at the front), and putting it back.
  The reference increments a `ref` in place. A new table is made for each k
  (the reference clears one table).
- The percentages are computed in integers: `(200000 * n + t) / (2 t)`, the
  exact 100 n / t rounded half up to three decimals. The reference prints
  the double `100 n / t` with `%.3f`. They agree here (and at the archive's
  n = 1000 and at n = 1,000,000).
- The sort is Base's `List.sort`, a merge sort, as OCaml's `List.sort` is.
- The output is written with one `IO.write` at the end.

Expected output: the OCaml reference (`ocamlopt`) reading the C fasta
reference's output at 250,000 prints the same lines (also at 1,000,000). At
n = 1000 the port prints the archive's `1000_out`.

## reverse-complement

Follows `revcomp.gcc-4.gcc` (C, by Bob W); `reference/` also has
`revcomp.ocaml-2.ocaml` (OCaml, by glacialthinker), which the first port
followed.

Reads fasta's output and, for each sequence, writes its header and then the
sequence reversed, each letter replaced by its upper-case complement (from
the C's 256-entry table: A-T, C-G, M-K, R-Y, V-B, H-D, either case; every
other byte, the newline among them, to 0, which is dropped), in lines of 60.

Size: the input is fasta's output at n = 25,000,000 (254,166,745 bytes), the
Benchmarks Game's; the output is as long. The file is `$INPUTS/fasta-25000000.txt`
(`args.txt`), which `clbg/inputs.sh` writes with the C fasta reference (see
the top README's "Input files"). Prints `bytes 254166745` and
`fnv1a 1366151672`. On a cluster mini (M4, one thread, the median
of 5 wall times; main 7b935ffd, integration 9bce56e6): Bend 0.54 s on main,
0.53 s on integration (9.8G instructions, 450 MB peak: the input's array, 256
MB, and the output buffers, 64 and 128 MB, the first kept by the allocator);
the C reference (`cc -O3`) piped into `digest.c`, 0.45 s (123 MB).

Data structures, as the C's: the input is read with byte-words
(`tools/lib/byte-words/`, as `calx/`) into an `Array<U32>`, four bytes a
word, little-endian; the output buffer is one packed `Array<U32>`, reused
from sequence to sequence and replaced by a larger one when a sequence needs
more (the C `realloc`s by 12,777,888 bytes).
- Each sequence's header is found by its `\n` and its end by the next `>`,
  each with a word-at-a-time `memchr` (calx/logs's); the C reads line by
  line with `fgets`.
- Pass 1 (the C's `*(--pr) = xtab[c]` loop): a word of the text at a time,
  its bytes outside the sequence masked to 0, each byte looked up in the
  table (an `Array<U32>` of 256), the non-zero results gathered into one
  value (a multiply by 1 or 256, no branch), and those bytes put below the
  ones before them in the buffer, filled from its end down; a word goes into
  the array when it fills.
- Pass 2 (the C's `memmove` of 60 bytes and a `\n` per line to the buffer's
  start): four bytes at a time (`le32_at`, two word reads at any offset) put
  at the output's end, a newline after each 60; the output stays behind the
  bytes still to move, as in the C.
- The output is not written: the port prints the byte count and the 32-bit
  FNV-1a hash of the bytes the C writes (each header, then each formatted
  sequence from its buffer), and `clbg/digest.c` computes the two numbers
  from the reference's output; the C reference is timed piped into it. The
  reference's first-character check (`1st char not '>'`) is left out.

Expected output: the C reference (`cc -O3`) and the OCaml reference
(`ocamlopt`), each reading the C fasta reference's output at 25,000,000 and
piped through `clbg/digest.c`, print the two lines above (and the first
port's at 5,000,000; at n = 1000 the port prints `bytes 10245`,
`fnv1a 3542197540`, the digest of the archive's `1000_out`).

The first port (in git before this one: fasta's generator in the program,
each line a cons-list `String`, the lines a `List`, walked from each line's
end) is not kept: at 25,000,000 its largest sequence would take about 2 GB
as cons strings. It ran 5,000,000 (50,833,411
bytes): 0.46 s on main, 0.43 s on integration (389 MB on main), against the C
reference's 0.08 s there.

## pidigits

Follows `pidigits.gcc` (C on GMP, by Mr Ledrug); `reference/` also has
`pidigits.ghc` (Haskell on `Integer`, by Einar Karttunen, the 4-tuple form of
the same spigot).

Gibbons' unbounded spigot for pi, in the reference's form: three integers
acc, den, num; for k = 1, 2, ...: acc = (acc + 2 num)(2k + 1), den = den (2k
+ 1), num = num k; if num <= acc and (3 num + acc) / den equals (4 num + acc) /
den, that quotient is the next digit d, and acc = 10 (acc - d den), num =
10 num. Digits are printed ten to a line, each line followed by `\t:` and the
count.

Size: N = 10,000 digits, the Benchmarks Game's (N is 10,000 times the length
of `IO.args`). The integers reach about 484,000 bits (32,300 limbs) over
33,200 terms. On a cluster mini (M4, one thread,
the median of 5 wall times; bendlang/bend main 7b935ffd and nicolas-abril/bend
`opt/integration` 9bce56e6): Bend 3.48 s on main, 3.48 s on integration (55.1G
instructions, 3.8 MB peak); the C reference on GMP (statically linked,
Homebrew GMP 6.3) 0.24 s (4.4G instructions). The port is the repository's
second program past 3 s (with `kostya/bf`), kept at the Benchmarks Game's size
so that the ratio to GMP is the published one. Most of the gap is the limbs:
15 bits against GMP's 64 is 4.3 times the limbs, at roughly 13 instructions
a limb a pass against GMP's 4 (estimated from the instruction counts and the
passes a term makes).

The bignums, written for this port (the benchmark measures them), are GMP's
layout: an `mpz` is a limb array and a size, and the spigot's operations are
the `mpn` loops GMP runs, in place.
- A number is an `Array<U32>` of 15-bit limbs, least significant first, and
  its size (no zero limb at the top; 0 has size 0); every limb from the size
  up is 0, so a loop may run over the longer operand's limbs. acc, den, num
  and a scratch number (the C's `tmp1`/`tmp2`) are four arrays allocated once,
  each with room for the largest value (2^17 limbs: a term multiplies by less
  than 2^17), where GMP reallocates as they grow.
- 15-bit limbs, not GMP's 64: Bend has no 64-bit integer and no high half of
  a 32-bit product. A limb times a multiplier below 2^17, plus a limb, plus a
  carry, fits a `U32`, so 2k + 1 may reach 131,071 (about 19,700 digits). The
  first port's 16-bit limbs held multipliers below 2^16, about 9,800 digits.
- `mul1` (`mpn_mul_1`: `den *= 2k + 1`, `num *= k`, `acc *= 10`, ...), `addm`
  and `subm` (`mpn_addmul_1` / `mpn_submul_1`: a word times one number added
  to or taken from another, in place), `neg` (`mpn_neg`), a top-down compare,
  and a normalization that drops top zero limbs.
- acc goes negative (after a digit is eliminated, and then for a few terms),
  so it has a sign beside its magnitude, as an `mpz` does: `acc += 2 num` and
  `acc -= d den` add the magnitudes when the signs agree, and otherwise
  subtract (`subm`) and, on a borrow out, negate the limbs and flip the sign
  (GMP's `mpz_aorsmul_1`).
- `extract_digit` writes `num * nth + acc` into the scratch array in one pass
  (`mpz_mul_ui` and `mpz_add`), then divides it by den for a quotient below
  16 (`mpz_tdiv_q`): N / (D + 1), with D den's top two limbs and N the
  numerator's three limbs from den's top one down (in `Nat`), is the quotient
  or one less (D is at least 2^15 once den has two limbs; a one-limb den gives
  a lower bound), and passes of `numerator - k den`, done for the borrow
  alone, for k = q + 1, q + 2, ..., correct it (one pass, almost always).
  The first port subtracted den up to nine times.

Other deviations:
- The reference prints each digit with `putchar`; the port collects the
  output in a `String` (last character first) and writes it at the end.
- The loop counts down a fuel of 10 N + 100 terms (the k-th term comes at
  about 3.3 times the digits printed).
- The reference does not finish a last line of fewer than ten digits (the
  archive's `27_out` pads it; `pidigits.ghc` does); N is a multiple of 10
  here, so the outputs agree.

Expected output: the C reference built here against Homebrew's GMP prints
the same 10,000 digits (and the first port's 1,000 at 1000, which the
Haskell reference and a Python transcription also printed).

The first port (in git before this one; `Big`, a list of 16-bit limbs, each
operation a fresh list) is not kept beside it: it cannot reach 10,000 digits
(its multipliers stop at 2^16) and took 1.1 s at 1,000; on the cluster mini 0.92 s on main and
0.56 s on integration (GMP: under 0.01 s).

## binary-trees (not in core)

Follows `binarytrees.gcc` (C, by Kevin Carson, `malloc`/`free` per node);
`reference/` also has `binarytrees.ghc` (Haskell, by Don Stewart). Not in
`core.txt`: `osprey/binarytrees` and `perceus/` already build and walk
binary trees.

Build and check (count the nodes of) a tree of depth N + 1; build a tree of
depth N and keep it; for d = 4, 6, ..., N, build and check 2^(N - d + 4) trees
of depth d, printing the count and the sum of the checks; then check the
long-lived tree.

Size: N = 21, the Benchmarks Game's size. N is 20 plus the length of
`IO.args`. Bend, one thread: 2.1 s (69 MB); the C reference (`cc -O3`,
`malloc`/`free`): 7.7 s; the Haskell reference (`ghc -O2`): 5.7 s.

Deviations:
- A leaf is a `Leaf` constructor where the C program has a node with two
  NULL children; `check` counts nodes (a `Leaf` counts 0), so the numbers
  are the same. `make` at depth 0 is a node of two leaves, as
  `BottomUpTree(0)` is.
- Nothing is freed explicitly: a tree is consumed by `check` (the C program
  calls `DeleteTree`).
- The output is built as a string per section and written with `IO.write`
  (the reference prints each line as it goes).

Expected output: the C reference (with `#include <malloc.h>` removed, for
macOS) and the Haskell reference print the same lines at 21; at N = 10 the
port (compiled and on the interpreter) prints the archive's `10_out`.

## mandelbrot (not in core)

Follows `mandelbrot.gcc-8.gcc` (C, by Greg Buchholz, one pixel at a time);
`reference/` also has `mandelbrot.ocaml-6.ocaml` (OCaml, by Paolo Ribeca) and
`mandelbrot-f32.c`, the C program with every `double` a `float`, written for
this repository as the check of the port. Not in `core.txt`:
`bend-runtime/mandelbrot` is the same kind of work.

For each pixel of an N x N grid over [-1.5, 0.5] x [-1, 1], iterate z = z^2 + c
up to 50 times while |z|^2 <= 4; a pixel is set if it never escaped. The
bitmap goes out in PBM's binary format (`P4`, eight pixels a byte, each row
padded to a byte).

Size: N = 6000 (the Benchmarks Game draws 16000). Prints `bytes 4500013`,
`fnv1a 633074302`. Bend, one thread: 1.25 s; the C reference: 1.3 s.

Deviations:
- F32 instead of double. In F32, 762 of the 36,000,000 pixels (in 761 bytes)
  come out differently from the double reference at 6000 (points near the
  boundary that escape at a different iteration, or not at all), so the
  port's output is not the reference's: it equals `mandelbrot-f32.c`'s,
  which runs the reference's operations in the same order in `float`.
  The double reference's digest at 6000 is `bytes 4500013`, `fnv1a
  1400150236`.
- The bitmap is not written: the port prints the byte count and FNV-1a hash
  of the PBM file, as `clbg/digest.c` computes them from a program's output
  (the file is 4.5 MB at 6000, and binary).
- The inner loop counts down a fuel of 50 iterations and takes the escape
  test as a parameter; the last test is the pixel's bit, as in the
  reference.

Expected output: `mandelbrot-f32.c` (`cc -O3 -ffp-contract=off`) piped through
`clbg/digest.c` prints the two lines above at 6000, and the archive's
`200_out`'s size at 200 (the port's hash at 200, `1624217099`, is the f32
program's; the double C and OCaml references print the archive's `200_out`
exactly).

## n-body (not in core)

Follows `nbody.gcc` (C, by Christoph Bauer); `reference/` also has
`nbody.ocaml` (OCaml) and `nbody-f32.c`, the C program in `float`, written
for this repository as the check of the port's arithmetic. Not in
`core.txt`: `bend-runtime/nbody` is the same kind of work.

The sun and the four Jovian planets: offset the sun's momentum, print the
total energy, advance N steps of dt = 0.01 (for every pair i < j, update both
velocities from the distance; then move every body), print the energy again.

Size: N = 5,000,000 steps (the Benchmarks Game runs 50,000,000). Prints
`-0.1691` twice. Bend, one thread: 0.64 s; the C reference: 0.17 s.

Deviations:
- F32 instead of double, and so a smaller N and fewer decimals. The F32
  trajectory drifts from the double one: the final energy is -0.169065177
  in F32 against -0.169083134 in double at 5,000,000 steps; they agree to
  five decimals only up to about 1,000,000 steps (0.13 s here) and to four
  at 5,000,000. The port prints four decimals (the reference nine). The
  initial state is the reference's, computed in double and rounded to F32
  once (the literals in `init`; negative ones are `F32.neg` of a literal).
- The bodies are a list (`Bodies`), not an array of structs: the pair loop
  takes each body off the front, runs it against every body after it in
  order (both velocities change, so the updated bodies after it are
  collected and put back in order), and goes on with the next; the order of
  every floating-point operation is the reference's. The outer loop counts
  down a fuel of 5 bodies.
- `show` prints four decimals of the F32 value, rounded half up, by scaling
  (Bend's `F32.show` prints the shortest decimal that reads back).

Expected output: the double C reference prints -0.169075164 and -0.169083134
at 5,000,000 (the OCaml reference too, and both print the archive's
`1000_out` at 1000); to four decimals, `-0.1691` and `-0.1691`. A variant of
the port printing its F32 values with `F32.show` prints -0.16907512 and
-0.16906518, the values `nbody-f32.c` prints as -0.169075117 and
-0.169065177 (at 1000 steps: -0.16908653 and -0.169086531, compiled and on
the interpreter).

## regex-redux (not in core)

Follows `regexredux.python3` (Python, by Dominique Wahli, Ahmad Syukri and
Justin Peel); `reference/` also has `regexredux.ocaml-2.ocaml` (OCaml, on the
`Str` library). Not in core: most of its time is scans of a text, which the
core programs cover.

Read fasta's output; delete the header lines and newlines (`>.*\n|\n`
replaced by nothing); count the non-overlapping matches of nine patterns of
DNA variants (`agggtaaa|tttaccct`, `[cgt]gggtaaa|tttaccc[acg]`, ...); then
apply five substitutions in turn (`tHa[Nt]` to `<4>`, `aND|caN|Ha[DS]|WaS`
to `<3>`, `a[NSt]|BY` to `<2>`, `<[^>]*>` to `|`, `\|[^|][^|]*\|` to `-`);
print the counts, the input's length, the cleaned length and the final
length.

Size: the input is fasta's output at n = 1,000,000 (10,166,745 bytes; the
Benchmarks Game reads fasta's output at 5,000,000), the file
`$INPUTS/fasta-1000000.txt` (`args.txt`), which `clbg/inputs.sh` writes with
the C fasta reference. On a cluster mini (M4, one thread, the median of 5 wall times;
main 7b935ffd, integration 9bce56e6): Bend 1.34 s on main, 1.12 s on
integration (31.1G and 22.5G instructions, 82 MB peak); the Python reference
0.82 s (on four processes, 1.9 s of CPU), the OCaml reference not timed there
(no OCaml on the minis; 0.29 s at 250,000 on the local M4).

Data structures: every text is a packed byte array, as the references'
strings are byte buffers: the input is read with byte-words into an
`Array<U32>`, four bytes a word, and each substitution (the clean-up
included) writes its result into a new one (room for three times the
text's length, a replacement being at most three bytes), the previous one
then freed. The patterns, a handful of items each, are lists.

The regex engine, written for this port (the benchmark measures it): a
pattern is parsed into alternatives of items, each item a literal byte (or
`\x`), `.` (any byte but newline), a class `[...]` or `[^...]`, and a flag for
a following `*`; there are no groups, which none of the patterns uses.
Matching backtracks the way Python's `re` does: alternatives in order, `*`
greedy (the run found first) and giving back one byte at a time. Each
pattern also has a table of the bytes a match can start with (an
`Array<U32>` of 256, sre's charset prefix check): `findall` and `sub` read
the text a byte at a time (`byte_at`) and try a match only where that byte
can start one, going on from a match's end after one. `sub` copies the
other bytes into its output four to a word (the word being built is stored
at every byte, so a byte costs no branch). The matching and parsing
functions are `@unsafe` (the recursion through a starred item keeps the item
while the position moves, and backtracks).

Other deviations:
- Sequential: the reference counts the nine variants in a process pool.

Expected output: the Python reference, reading the C fasta reference's
output at 1,000,000, prints the lines in `expected.txt`; at 250,000 the
Python and OCaml references print the first port's, and at n = 1000 the
first port, compiled and on the interpreter, printed the archive's
`1000_out`.

The first port (in git before this one: fasta's generator in the program,
every text a cons-list `String`, `sub` building its result last character
first) is not kept: at 1,000,000 it would take about 5 s and 350 MB.
It ran 250,000 (2,541,745 bytes): 1.19 s on main, 0.94 s on integration, against
Python's 0.43 s there; the array port runs about 3.5 times as fast a byte.
