# Origin

The five programs of the Perceus paper ("Perceus: Garbage Free Reference Counting with
Reuse", PLDI 2021). `reference/<language>/` holds the implementations from
https://github.com/koka-lang/koka, `test/bench/`, commit b66091b2a5a7ea20c5ed9498ad1e1f03caee9589 (Apache-2.0,
copyright Microsoft Research, Daan Leijen): Koka, C++, OCaml, Haskell, Swift, Java and
Lean where they exist. The Bend ports (`<name>/main.bend`) were written for the bend2
optimisation work, on branch `bench/perceus` of https://github.com/nicolas-abril/bend
at 50e89cd68dabcce9cf82ae2c73c0bcc598f75856; `README.md` lists every deviation from the Koka sources. The C++
`rbtree-ck` copies the whole map per checkpoint and is only usable at small sizes.
