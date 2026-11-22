# Origin

Are We Fast Yet (Stefan Marr, Benoit Daloze, Hanspeter Mössenböck, "Cross-Language
Compiler Benchmarking: Are We Fast Yet?", DLS 2016): https://github.com/smarr/are-we-fast-yet
at commit f35aed0a61171594804a44efe9d75f1f35360700 (2026-11-15).

The Bend ports (`<name>/main.bend`) were written for this repository; each follows the
JavaScript implementation in `benchmarks/JavaScript/` (the version closest to a functional
language among those in the repository, which has no OCaml or Haskell port), and
`README.md` lists every deviation from it. `expected.txt` is the Bend program's output at
the size it runs with no arguments. Where it can, a program prints the values AWFY's own
`verifyResult` checks, and the JavaScript reference was run here (node 26) to confirm
them; `README.md` says, per program, where the output comes from instead (DeltaBlue's
check count and checksum, from the reference with prints added; Mandelbrot's and NBody's
single-precision results, from a copy of the reference rounded with `Math.fround`).

`reference/javascript/` holds the JavaScript sources the ports follow, copied unchanged
apart from a header, with the shared `som.js` (AWFY's collection library and `Random`) and
`benchmark.js`. Their licences, from AWFY's `LICENSE.md` and each file's header:

- `bounce.js`, `json.js`, `som.js`, `benchmark.js` and the other SOM-derived benchmarks: MIT,
  copyright Stefan Marr (`LICENSES/awfy-MIT`).
- `cd.js`: BSD 3-clause, copyright Purdue University and Apple Inc.
  (`LICENSES/awfy-cd-BSD-3-Clause`).
- `havlak.js`: Apache-2.0, copyright Google Inc. (`LICENSES/awfy-havlak-Apache-2.0`).
- `mandelbrot.js` and `nbody.js`: from the Computer Language Benchmarks Game, Revised BSD
  licence (`LICENSES/awfy-clbg-BSD-3-Clause`, the Benchmarks Game section of AWFY's
  `LICENSE.md`; `mandelbrot.js` also carries its own BSD header).
- `richards.js` and `deltablue.js`: derived from Mario Wolczko's Smalltalk versions, whose
  licence AWFY only links to (http://web.archive.org/web/20050825101121/http://www.sunlabs.com/people/mario/java_benchmarking/index.html,
  whose terms sit behind a further link to a Sun licence agreement that AWFY does not
  reproduce). They are not copied here:
  https://github.com/smarr/are-we-fast-yet/blob/f35aed0a61171594804a44efe9d75f1f35360700/benchmarks/JavaScript/richards.js
  and `.../deltablue.js` at the same commit. `LICENSES/awfy-LICENSE.md` is AWFY's own
  licence overview.

`reference/javascript/check.js` (this repository, MIT) runs one of them the way the port runs:
`node check.js bounce 36000` runs `innerBenchmarkLoop(1)` 36,000 times and reports whether
every run verified.
