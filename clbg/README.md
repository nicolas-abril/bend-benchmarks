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
lane sees a literal size and folds the work. Run with no arguments:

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
