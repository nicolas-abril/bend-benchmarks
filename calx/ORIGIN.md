# Origin

Programs of calx's benchmark suite (Elliot, https://github.com/ellipog/calx), from
`bench/suite/` at commit 662de4a00836b14a391767b695b0416e49cd67d3 (2026-12-09), MIT
licence (the repository's `LICENSE`, copied to `LICENSES/calx-MIT`). The suite times
Calx against C, Rust, Go and Python on 25 programs; this directory takes the ten whose
C version uses only libc (plus OpenMP for the three parallel ones) and that Bend's IO
can express (`files`, the eleventh, is not ported: see `README.md`).

`<name>/reference/` holds that program's C, Calx, Go, Rust and (but for the parallel
ones) Python versions, copied unchanged apart from an origin header.
`reference/inputs.calx` and `reference/suite.calx` are calx's input generator and its
suite runner (the arguments and sizes of every program), copied the same way.

Written for this repository:
- the Bend ports (`<name>/main.bend`), MIT (`LICENSES/calx-MIT`, for the programs
  they port); `README.md` lists every deviation;
- `inputs.c` (MIT, `LICENSES/this-repo-MIT`), a C transcription of `inputs.calx`'s
  generators (xorshift64*, its seeds and formats) at any size, to run the C references
  on the input each Bend port generates in the program. At calx's full sizes the C
  references print, on its output, exactly the output calx recorded
  (`bench/results/suite-linux.json`, sha256) for csv, logs, wordcount, sort and
  hashmap, so its files are calx's byte for byte;
- `parmandel/reference/parmandel-f32.c`, `parspectral/reference/parspectral-f32.c` and
  `parsum/reference/parsum-f32.c`: the C reference with every double a float (and, for
  parsum, the sum cut into calx's fixed 1,024 chunks), each saying so in its header;
  they made the parallel ports' `expected.txt`.

The `expected.txt` files are the output of the C reference (or its float copy) at the
Bend port's size, on `inputs.c`'s files where the program reads input; the Bend ports
print the same (`README.md` says how each was checked).
