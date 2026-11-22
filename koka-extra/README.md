# Koka's other benchmarks in Bend

Ports of the programs in Koka's benchmark directories that `perceus/` does not
already have: from `test/bench/koka/` (the Perceus and frame-limited-reuse
benchmarks), `test/fip/src/` (the FP^2 paper's fully-in-place programs) and
`test/perf/` (Koka's set benchmarks), all at commit b66091b2a5 (see
`ORIGIN.md`). Koka is not installed here, so each expected output was checked
against another language's version from the Koka repository where one exists,
or against a C or Python transcription of the Koka source written for this
repository (in `reference/`, its header says so).

Sizes come from the length of `IO.args` (1 with no arguments), so no compiler
lane sees a literal size and folds the work; run with no arguments. Run times
are one M4 core, `--threads 1`, on bend2 main 0e2f38f7.

Common to all ports (as in `perceus/`):
- Koka's `int` keys and counters are `U32` (no value here leaves 32 bits).
- A `match` in Bend inspects a parameter, not a computed value: a Koka
  `match(f(x))` becomes a helper def that takes `f(x)` as a parameter, and a
  comparison that chooses a recursive call is passed down as a `Cmp`
  parameter, with the patterns looking one level down to compute it for the
  child (the idiom of `perceus/rbtree` and Base's `Map`).
- A countdown on an `int` is a `Nat` matched as `1n+p`.
- Koka's `fip`/`fbip` annotations and borrow marks (`^x`) have no Bend
  counterpart: Bend reuses a matched node's memory when it can, and the
  compiler decides.

## rbtree-del

`test/bench/koka/rbtree-del.kk`; `reference/` also has the Haskell, OCaml and
C++ versions (`rbtree-del.hs`, `.ml`, `.cpp`; the C++ one is `std::map`, a
mutable tree).

Insert the keys n-1 down to 0 into a red-black tree with Okasaki's balancing;
after every fourth insert (key divisible by 4), delete the key a fifth of the
way from it to n, `n1 + (n - n1) / 5`, with llrbtree's deletion
(`Data.Set.RBTree.delete`, after Kahrs: `del`, `del-min`,
`rebalance-left/right`, with a flag for a dropped black height). Count the
keys whose value is true (the key is divisible by 10).

Size: n = 4,200,000, Koka's size. Prints `294000`. Bend, one thread: 1.4 s
(203 MB); OCaml 0.90 s, Haskell 1.3 s, C++ (`std::map`) 0.52 s.

Deviations:
- `balance_left`, `balance_right` and `ins` are `perceus/rbtree`'s (the
  same functions in `rbtree.kk`), with `ins` taking the comparison as a
  parameter; `del` does the same, its patterns looking one level down. The
  two ways a recursive `del` result comes back up are `del.left` and
  `del.right`, and the replacement by the right subtree's minimum is
  `del.min`.
- `insert` sets the root black only when it was red, as `rbtree-del.kk`
  does (`perceus/rbtree`'s `insert` always does).
- In `del_min`, Koka's `Node(Black, Leaf, k, v, r)` case with its inner
  `match(r)` is two patterns, `r` a `Leaf` or not.
- `is-red`/`is-bnode` tests are patterns on the color.

Expected output: the OCaml (`ocamlopt -O3`), Haskell (`ghc -O2`) and C++
(`c++ -O3`) versions print 294000. The set of keys left, summed, also equals
a Python simulation of the inserts and deletes (2131995648 mod 2^32, from a
variant of the port that sums the keys).
