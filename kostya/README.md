# kostya/benchmarks in Bend

Ports of programs from kostya/benchmarks (https://github.com/kostya/benchmarks at
5bc68b3705, MIT; see `ORIGIN.md`). That suite runs one task per directory in many
languages, written "as the average software developer would write them", each printing
its result and its own timings. Each port here follows one implementation, named below,
does the same work on the same input, and prints the reference's output less its timing
fields. Times are one M4 core: Bend at `+RTS --threads 1 --gpu off -RTS` built with
`cc -std=c11 -O3`, the references built as the suite's Makefiles build them.

| program | core | follows | size (no arguments) | Bend, 1 thread | reference |
|---|---|---|---|---:|---:|
| `bf` | yes | `brainfuck/bf.hs` | `bench.b`, once | 4.6 s | 1.4 s (OCaml `bf.ml`) |
| `base64` | yes | `base64/test-nolib.c` | 131,072 bytes, 8,192 encodes and 8,192 decodes | 1.0 s | 0.57 s (C, clang -O3) |
| `json` | no | `json/test.js` | a 57.6 MB file of 262,144 coordinates (`inputs.sh`), half the reference's 524,288 | 0.10 s | 0.17 s (node; bun 0.09 s) |
| `matmul` | no | `matmul/matmul.c` | n = 1500, as the reference | 2.6 s | 2.1 s (C, clang -O3, double) |
| `primes` | no | `primes/primes.cpp` | bound 5,000,000, prefix 32338, 16 searches (the reference: one) | 1.1 s | 0.04 s per search (C++, clang++ -O3) |

`core.txt` holds `bf` and `base64`. `json`, `matmul` and `primes` are ported too but left
out of core: they duplicate programs elsewhere in the repository (`awfy/json`;
`polybench/gemm` and `bend-runtime/tree-matmul`; `osprey/primes` and `awfy/sieve`).

`kostya/json` reads its input file, as the reference does: `inputs.sh DIR` writes it
(`DIR/1.json`, `json/generate.py 262144`, 57.6 MB, about 5 s, not committed), and
`tools/run.py` runs it once into its inputs directory and passes the path from
`json/args.txt` (see the top README's "Running"). By hand:

    sh kostya/inputs.sh /tmp/kostya-in
    ./json +RTS --threads 1 -RTS /tmp/kostya-in/1.json

Not ported: `brainfuck/mandel.b`, the suite's second Brainfuck program: the OCaml
interpreter takes 21 s on it here, and its size is the program text, which cannot be
scaled down.

## bf

A Brainfuck interpreter running `bench.b` (nested counting loops that print the alphabet
backwards). It follows the Haskell version, the suite's functional one: the program is
parsed into a tree of ops (`Inc`, `MoveLeft`, `MoveRight`, `Print`, `Loop` holding its
body), and run one op at a time, with no merging of runs, on a tape that is a zipper (the
cells left of the head as a list, the head, the cells right of it); a move off either end
adds a zero cell. A printer either prints each character or, in quiet mode, folds it into
a two-sum checksum. Before the run the interpreter checks itself on a Hello World program
(its quiet checksum against that of `"Hello World!\n"`), as the reference does. Prints
`ZYXWVUTSRQPONMLKJIHGFEDCBA`. The reference reads the program from a file named on the
command line; here `bench.b` is a string literal, and the run is repeated
`length(IO.args)` times (once with no arguments; the repeat keeps the literal program
from being run at compile time).

State: the tape is a `Tape{l, c, r}` with `List<U32>` sides, threaded through `run`
beside the printer; the program is a `List<&2, Op>`, shared (`+`) since a loop runs its
body many times. Deviations:
- Cells are `U32` that wrap (the reference's are unbounded `Int`); `bench.b`'s cells stay
  in 0..255, and only the test against 0 and the printed value are observed.
- The parser is one structural pass that keeps a stack of the enclosing loops' ops, where
  the reference's `parse` recurses into a loop's body and returns the rest of the text.
  Same op tree; the parse is 220 characters and takes no measurable time.
- A loop is run by a helper that runs the body while the head is not zero, then the ops
  after the loop (OCaml's local `loop`); the Haskell re-runs `run (op:ops)`, consing the
  loop back onto the rest. Same ops executed. `run` and the helpers are `@unsafe`: the
  loop is a `while`.
- The printed characters are collected (consed, then reversed) and written once at the
  end; the reference writes and flushes each one. 27 characters.
- The reference's `notify` calls (a TCP message to the suite's measuring harness) are
  left out, as in every port here.

Expected output: the OCaml reference's output on `bench.b` (`bf.ml`, built with
`ocamlfind ocamlopt -package unix -O3`; the Haskell needs packages not installed here).
`QUIET=1` there prints `Output checksum: 23280`.

## base64

Encode a buffer of 131,072 bytes of `a` to Base64 and decode the result, 8,192 times
each (`8192n * length(IO.args)`, the reference's `TRIES`), summing the output sizes.
Prints `encode aaaa... to YWFh...: 1431666688` and `decode YWFh... to aaaa...:
1073741824`. It follows `test-nolib.c`, the C program with its own encoder and decoder
(most of the suite's programs call a library, which would measure the library): the
encoder reads three bytes and writes four characters through a 64-entry table, padding
the last group with `=`; the decoder strips trailing `=` and line breaks, skips line
breaks between groups, and turns four characters into three bytes through a 256-entry
table, failing on a character outside the alphabet. Both are checked first on two
fixtures (`hello`, `world`), as in the reference.

State: a buffer is an `Array<U32>` with one byte per cell (C: a `char` array); the source
buffer, the output buffer and the table are threaded together in a record (`B` for the
encoder, `D` for the decoder, which also carries the failure flag). Deviations:
- Each try's output buffer is one array allocated before the loop and reused (C: a
  stack array declared in the loop body, which costs nothing).
- The decoder reads a group's four characters and codes, then tests them all at once
  (one test of the four codes or'ed together); C tests each after reading it and returns
  at the first bad one. A group with a bad character writes nothing in both. No character
  is bad in this run.
- The test for a line break at the start of a group reads the group's first character
  once for that test and again for its code (C's `while (*str == '\n' ...)` and
  `next_char`, the same two reads).
- The output omits the timings C prints after each count (`, 0.25`).
- The sums are `U32` (C: `int`), large enough at this size.

Expected output: the C reference's output at the same size (`clang -O3 -march=native`),
less its timing fields.

# Not in core

## json

Not in core: it duplicates `awfy/json` (a JSON parse into a tree of values). It follows
`json/test.js`, whose timed part is `calc(text)`: `JSON.parse` of a big document, then the
average of every coordinate's `x`, `y` and `z`. Prints `x: -5.503e-30, y: 5.498e+30, z:
5.009e-1`.

The input is the document of `json/generate_json.rb`: the same keys, values of the same
form (`-d.ddd...e-30`, `d.ddd...e+30`, `0.ddd...`, a six-letter name and a number below
10,000, `"opts": {"1": [1, true]}`), and the pretty-printing of Ruby's
`JSON.pretty_generate`, with 262,144 coordinates, half of the reference's 524,288
(57.6 MB of text). Ruby's `rand` is unseeded, so the reference's input differs on every
run; here draw j of coordinate i is a 32-bit hash (lowbias32) of 64i + j, and
`json/generate.py` (this repository) writes the text. `inputs.sh` makes the file and the
program reads the file named by its argument (`args.txt`: `$INPUTS/1.json`), as the
reference reads `/tmp/1.json`; the size is the file's.

`main.bend` reads the file with byte-words (`tools/lib/byte-words/`, as `calx/`'s ports)
into an `Array<U32>`, four bytes a word, and parses its bytes (`byte_at`; `le32_at` for
the literals `true`, `null`, `alse`), as V8's `JSON.parse` does its string: a recursive
descent whose values (`JV`: null, true, false, an `F32`, or a start and length) are pushed
on a value stack (an `Array<JV>`, doubled when full) as they are read; at an array's `]`
its values move off the stack into a run of slots of their own, and the array is that
run's start and length (V8: the stack's top copied into a `FixedArray` of exactly that
size). Every run is cut from one arena, an `Array<JV>` doubled when full; an object is
the same, its members (key, value) a run of pairs. A string, key or value, is the
start and length of its bytes in the text. `calc` takes the top object's `"coordinates"`
(the key compared as three four-byte windows), walks its run and takes each
coordinate's `x`, `y`, `z` in one walk of its five members (a one-byte key; the last of a
name wins, as in `JSON.parse`). Deviations:
- Numbers are `F32` (Bend has no 64-bit float). A number keeps its first nine
  significant digits exactly in a `U32` (further digits are read and ignored), and its
  value is `m / 10^(k-1) * 10^exponent`, through `F32.pow`, so that `1e-30` and `1e+30`
  stay in range. The sums and averages are `F32`.
- The averages print to four significant digits (JavaScript's `toExponential(3)`), not
  `console.log`'s 17. At this size `F32` and the reference's doubles agree to those four
  digits (they also agree at 32,768 coordinates).
- Strings point into the text (V8 copies them out, and makes keys internalized
  strings); escapes are checked but kept as written, which this document never needs.
  `\u` escapes fail; the document has none.
- Objects are runs of (key, value) pairs, looked up by a walk (V8: objects with hidden
  classes, the keys looked up through them).
- The generator: a deterministic hash replaces Ruby's `rand`; a name's six letters may
  repeat (Ruby's `sample(6)` picks distinct ones); digit counts are fixed (16
  significant digits for `x`, 17 for `y`, 16 decimals for `z`) where Ruby prints the
  shortest representation (15 to 17 digits).
- Kept from the reference: its two self-checks of `calc` on one-coordinate documents run
  first (their text packed into words as a file would be). Dropped: the `notify` calls.

`list.bend` is the first port (fffb9f4, apart from reading the file), kept as a
test of Bend's `String` and `List` handling: it reads the same file as one `String`
(`File.size`, then `File.read`; `readFileSync`'s string) and parses it into a tree of
lists: objects are lists of `Member{key, value}` in order, arrays lists, strings captured
`String`s, the parser a recursive descent like `awfy/json`'s on the rest of the input.
Same output; it needs about 1.4 GB resident (the text a cons list, about 24 bytes a
character). Until 2026-12-11 it built the document in the program instead (0.35 s of its
time), and was the only `json` program.

Times: a cluster mini (M4), one thread, the median of 5 (wall, then cycles), peak
resident; Bend main 7b935ffd and nicolas-abril/bend `opt/integration` 9bce56e6; the
reference `json/test.js` with the file path from its argument, on the same file (`bun`
1.x there, JavaScriptCore; node 26 on the local M4: 0.17 s, 329 MB):

| program | Bend main | Bend opt/integration | reference (bun) |
|---|---|---|---|
| `main.bend` (arrays) | 0.10 s, 0.44 G cycles, 2.92 G instructions, 258 MB | 0.09 s, 0.39 G, 2.23 G, 258 MB | 0.09 s, 0.42 G, 2.21 G, 175 MB |
| `list.bend` (reads the file as a `String`) | 0.67 s, 2.95 G, 12.2 G, 1,380 MB | 0.73 s, 3.20 G, 10.8 G, 1,492 MB | |
| first port (generated its text) | 0.53 s, 2.32 G, 7.8 G, 893 MB | 0.36 s, 1.61 G, 5.7 G, 305 MB | |

Expected output: node running `reference/javascript/json.js` (upstream `json/test.js`,
the file path changed in a scratch copy) on `generate.py 262144`'s text prints x
-5.5033293906582826e-30, y 5.49815829495309e+30, z 0.5008897391523387: with
`toExponential(3)`, the port's output. The reference is the only one with a toolchain
here (the Haskell needs aeson; there is no OCaml).

## matmul

Not in core: it duplicates `polybench/gemm` (and `bend-runtime/tree-matmul`).
Multiply two n x n matrices and print the centre cell of the product. Each matrix is built
by a formula, `a[i][j] = (seed / n / n) * (i - j) * (i + j)`, with seeds 1 and 2; the
second is transposed first, so both factors of each dot product are read along a row.
n = 1500 (`1500n * length(IO.args)`), the suite's own `MSIZE`. Prints `-287.000`. It
follows `matmul.c`, Attractive Chaos's plb program, from which the suite says most of
its versions were copied. Before the run it checks itself on n = 101 (the centre must be
-18.67 within 0.1), as the reference does.

State: a matrix is a flat `Array<F32>` of n * n cells, row-major (C: an array of row
pointers); the two factors of a dot product are threaded together in a record `M`, and
the product array rides beside it. Every loop is structural recursion on a `Nat` count.
Deviations:
- Numbers are `F32` (the reference: `double`), every operation in single precision in
  C's order; the result, -287.00027, equals that of the C program compiled with `float`.
  The double result is -287.000333, so the port prints three decimals, where the two
  agree (for every n from 101 to 1500). The reference prints `%f`, six decimals.
- `i - j` and `i + j` are `F32(i) - F32(j)` and `F32(i) + F32(j)`, exact below 2^24, so
  the values are C's.
- The matrices are arrays of a power-of-two number of cells (2^22 for n = 1500); the
  reference allocates n rows of n.

Expected output: the C reference's output at the same size (`-287.000333`, `clang -O3
-march=native`), rounded to three decimals; a copy compiled with `float` gives
-287.000275, which rounds the same.

## primes

Not in core: it duplicates the sieves elsewhere in the repository (`osprey/primes`,
`awfy/sieve`). Find
every prime below 5,000,000 whose decimal digits start with 32338: the sieve of Atkin up
to the bound, a trie of the decimal digits of every prime found, then a breadth-first
walk from the prefix's node collecting the primes below it, sorted. Prints `[323381,
323383, 3233803, 3233809, 3233851, 3233863, 3233873, 3233887, 3233897]`. It follows
`primes.cpp` (the Racket version, the functional one, has no toolchain here; the
JavaScript one sorts its result as strings). Before the run it checks itself on
find(100, 2) = [2, 23, 29], as the reference does. One search takes about 70 ms, so the
program runs it 16 times (`16n * length(IO.args)`), each building its own sieve and trie,
and prints the last result; the reference runs it once.

State: the sieve is an `Array<U32>` of 0/1 cells (C++: `vector<bool>`) of the next power
of two above the bound plus one (2^23 cells). A trie node is a `TNode{terminal, k0..k9}`
record with one child slot per digit, `TLeaf` for no child (C++: an `unordered_map` from
the digit character to a child pointer, allocated from a monotonic buffer); an insert
rebuilds the path it walks. The BFS queue is a pair of lists. The sieve's loops are
structural recursion on a `Nat` count; the BFS is a `while` loop and is `@unsafe`.
Deviations:
- The children are a ten-slot record indexed by the digit, where the reference hashes:
  no hashing, and children visited in digit order rather than hash order (the result is
  sorted either way).
- Walking down the prefix drops the rest of the trie, which Bend frees node by node; C++
  releases its monotonic buffer at the end of `find`.
- A prime's digits are a list of `Nat` computed by division (C++: `std::to_string`); the
  BFS carries each node's number, `10 * v + d`, rather than its prefix string, and does
  not parse it back with `stoi`.
- `step3`'s `x > y` test does not short-circuit: `3x^2 - y^2` is computed (it wraps when
  x <= y) and the whole test evaluated, with the same result.
- `to_list` walks the sieve from the top down, consing, and reads cell 4 once more than
  needed; the reference walks up with `push_back`.

Expected output: the C++ reference's output (`clang++ -O3 -march=native`, libc++).
