# Origin

Programs from kostya/benchmarks (Konstantin Makarchev and contributors),
https://github.com/kostya/benchmarks at commit 5bc68b3705fddd0fdb16b8748c4f2c73e1032a43
(2026-07-19), MIT licence (`LICENSES/kostya-benchmarks-MIT`).

The Bend ports (`<name>/main.bend`) were written for this repository; `README.md` names the
implementation each one follows and lists every deviation from it. `expected.txt` is the
Bend program's output at the size it runs with no arguments, checked against a run of the
reference here (the reference's timing fields left out).

`reference/<language>/` holds the implementations followed or run for comparison, copied
unchanged apart from a header (`haskell/bf.hs`, `ocaml/bf.ml`, `c/base64-nolib.c` from
`base64/test-nolib.c`, `javascript/json.js` from `json/test.js`, `ruby/generate_json.rb`,
`c/matmul.c`, `cpp/primes.cpp`); `reference/brainfuck/bench.b` is the Brainfuck program
`bf` runs (also embedded in `bf/main.bend`), copied unchanged. `json/generate.py` was
written for this repository (MIT): it writes the document `kostya/json` reads, for the
port and the reference to read; `inputs.sh` (this repository, MIT) runs it.
