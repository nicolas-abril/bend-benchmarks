# Origin

Programs of The Computer Language Benchmarks Game
(https://benchmarksgame-team.pages.debian.net/benchmarksgame/). The sources are
in https://salsa.debian.org/benchmarksgame-team/benchmarksgame at commit
40296663ed350d5fe4a6ab5e367bab61cb77c219 (2025-03-07), in the archive
`public/download/benchmarksgame-sourcecode.zip`, one directory per benchmark
(`fannkuchredux/`, `spectralnorm/`, ...). Licence: revised BSD (3-clause), the
archive's `LICENSE`, copied to `LICENSES/benchmarksgame-BSD-3-Clause`; copyright
Brent Fulgham (2004-2008), Isaac Gouy (2005-2024) and the programs' contributors,
named in each program's own comment.

`<name>/reference/` holds one or two of the archive's programs per benchmark,
copied unchanged apart from an origin header. Three files there are changed
copies, written for this repository and saying so in their header:
`spectral-norm/reference/spectralnorm-f32.c`, `mandelbrot/reference/mandelbrot-f32.c`
and `n-body/reference/nbody-f32.c`, the C reference in `float`, the check of
the F32 ports. `digest.c` (MIT, `LICENSES/this-repo-MIT`) was written for this
repository: it prints the byte count and FNV-1a hash of its input, which the
ports of fasta, reverse-complement and mandelbrot print instead of their
output. `inputs.sh` (MIT) was written for this repository too: it
builds `fasta/reference/fasta.c` and writes the fasta outputs that
reverse-complement and regex-redux read. The Bend ports (`<name>/main.bend`)
were written for this repository; `README.md` lists every deviation. The
`expected.txt` files are the Bend programs' output at their default size, checked
against a reference built and run here (`README.md` says which).
