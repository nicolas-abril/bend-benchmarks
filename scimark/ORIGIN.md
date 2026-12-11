# Origin

SciMark 2.0, the ANSI C version, by Roldan Pozo and Bruce Miller (NIST):
`scimark2_1c.zip` from https://math.nist.gov/scimark2/ (linked from
`download_c.html`; fetched 2026-12-09, 13,792 bytes, sha256
`223464cd7e90b4c22e2af08dbae6f6faa33e65b01e1c58e5a176837bc67958be`; its `.c`
files are dated 2006-07-25, its headers 1999-09-28, `scimark2.h` says
`VERSION 2.0`). SciMark is in the public domain, as a work of the US
Government: the source files carry no notice, and the credits page
(https://math.nist.gov/scimark2/credits.html) says so; its words are in
`LICENSES/scimark-public-domain`. The same page says the Java FFT kernel, from
which `FFT.c` was translated, was based on components of the GNU Scientific
Library (Brian Gough's C code).

- `reference/scimark2/`: the 21 `.c` and `.h` files of the zip, copied
  unchanged apart from an origin header, and its `README`, unchanged. The
  zip's `Makefile` is not copied (`cc -O3 *.c -lm` builds the program).
- `reference/float/`: the five kernels, `Random` and `array` with every
  `double` a `float` (float literals, `fabsf`, and `sin` as `(float) sin(x)`,
  which is what Bend's `F32.sin` computes), changed for this repository and
  saying so in their header; public domain, as the originals.
- `reference/float/driver.c`: written for this repository (MIT,
  `LICENSES/this-repo-MIT`). It replaces SciMark's `kernel.c` and
  `scimark2.c`: it sets up each kernel's data as `kernel.c` does, runs it a
  fixed number of times and prints what the Bend port prints. The
  `expected.txt` files are its output.
- `<kernel>/main.bend`: the Bend ports, written for this repository (MIT);
  `README.md` lists every deviation from SciMark.
- `README.md`, `core.txt` and the `expected.txt` files: written for this
  repository.
