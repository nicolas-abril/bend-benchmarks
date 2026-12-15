# operf-micro in Bend

A port of one benchmark of operf-micro, OCamlPro's micro-benchmarks for the
OCaml compiler (https://github.com/OCamlPro/operf-micro at 037f56c493; see
`ORIGIN.md`). Its `nullable_array` benchmark compares ways of keeping optional
values in an array; the port is its plain one, `Option_array` (an `int option
array`), in its "sum 0.30" group: 30% of the slots, drawn at random, hold a
value, and the benchmark sums them. It was added for its hot `match` on a
`Maybe` whose tag has no pattern. Times are one M4 core: Bend at
`+RTS --threads 1 --gpu off -RTS` built with `cc -std=c11 -O3`, the reference
built with `ocamlfind ocamlopt`.

| program | core | follows | size (no arguments) | Bend, 1 thread | reference |
|---|---|---|---|---:|---:|
| `nullable_array` | yes | `nullable_array/benchmark.ml`, "sum 0.30" on `Option_array` | 100,000 slots, 30,000 values, 16,000 sums | 0.84 s | 4.4 s (`sum.ml`, OCaml 4.10 `ocamlopt`, on a loaded machine) |

## nullable_array

Fills an array of 100,000 `None`s with `Some i` at 30,000 slots i: the first
30,000 of a Fisher-Yates shuffle of 0..99,999, as the reference's
`random_selection`. Then sums the array 16,000 times, walking it in order and
matching each slot (`None` adds nothing, `Some v` adds v), as `Option_array`'s
`iteri_sparse` with `sum`'s function. The array is an `Array<Maybe<&2, U32>>`
(the reference's array; it holds each `Maybe` unboxed, a tag and a value), of
2^17 slots, the first 100,000 used.

Deviations:
- The shuffle draws from an LCG (s' = s * 1664525 + 1013904223 mod 2^32, a draw
  below n is (s' >> 8) mod n, seeded with the size), not OCaml's
  `Random.State`, so that the port draws the same slots;
  `reference/nullable_array/sum.ml` is the reference with that LCG, and its
  output is `expected.txt`.
- The reference times one sum per measurement under operf-micro's harness and
  checks it; the port runs 16,000 sums and prints the size, the number of
  values, one sum and the total of all sums mod 2^32.
- Values are `U32` (OCaml's `int`); the sum of one pass, 1,501,240,138, fits.
