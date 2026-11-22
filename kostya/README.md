# kostya/benchmarks in Bend

Ports of programs from kostya/benchmarks (https://github.com/kostya/benchmarks at
5bc68b3705, MIT; see `ORIGIN.md`). That suite runs one task per directory in many
languages, written "as the average software developer would write them", each printing
its result and its own timings. Each port here follows one implementation, named below,
does the same work on the same input, and prints the reference's output less its timing
fields. Times are one M4 core: Bend at `+RTS --threads 1 --gpu off -RTS` built with
`cc -std=c11 -O3`, the references built as the suite's Makefiles build them.

| program | follows | size (no arguments) | Bend, 1 thread | reference |
|---|---|---|---:|---:|
| `bf` | `brainfuck/bf.hs` | `bench.b`, once | 4.6 s | 1.4 s (OCaml `bf.ml`) |
| `base64` | `base64/test-nolib.c` | 131,072 bytes, 8,192 encodes and 8,192 decodes | 1.0 s | 0.57 s (C, clang -O3) |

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
