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

## qsort

`test/fip/src/qsort/qsort-std.kk`, the FP^2 paper's "std" quicksort (the
`fip` variant is `qsort-fip`); `reference/` also has `qsort-std-check.c`, a C
transcription written for this repository to check the output. (The
`qsort.hs`, `.ml` and `.swift` in `test/bench/` are another program, an
in-place quicksort on arrays.)

Build a list of n + 1 int32s from the generator `s = 22695477 s + 1` (seed
13); then 10,000,000 / n times, quicksort it: take the head as the pivot,
partition the rest into two new lists (not tail-recursive, a pair per
element), sort the high part onto the accumulated result, cons the pivot,
sort the low part onto that. Print the sum (int32, wrapping) of the last
element of each sorted list.

Size: n = 100,000, 100 sorts, the paper's size. Prints `total: -1490400`.
Bend, one thread: 3.1 s (9 MB); the C transcription (`cc -O2`, `malloc` and
`free` per cell): 3.6 s.

Deviations:
- Elements are int32 bit patterns in `U32`s; `y < x` is the signed
  comparison (both sign bits flipped, then an unsigned compare), and the
  total is printed as a signed int32.
- `quicksort` is `@unsafe`: it recurses on the two halves of a partition,
  which the termination checker does not see shrink. Koka marks it `div`
  (`<pure>`).
- `partition` returns a pair that a helper (`part.put`) opens to cons the
  element onto one side; Koka's `val (lo, hi) = partition(x, yy)` in each
  branch is the same recursion. The comparison is computed before the
  recursive call, as in Koka.
- The input list is a `List<&2, U32>` (shared by the 100 sorts), as in Koka,
  where it is shared too.

Expected output: the C transcription prints `total: -1490400` at 100,000 and
`total: -1663073520` at 1000, as the port does (the interpreter too, at 1000).

## splay

`test/perf/sets/splay-trees-fbip.kk` (`count-splay-trees-fbip`), with the
input of `test/perf/sets/testsuite.kk` (`rand-list`); both are in
`reference/`, with `splay-check.py`, a Python transcription of the two written
for this repository to check the output. There is no other version in the
Koka repository.

Draw n integers in [0, 10n) with the Wichmann-Hill generator (each consed onto
a list), insert them into a splay tree from the head of the list, then for
i = 1..n test membership, counting the hits. Insert and member walk down
building a zipper (`LeftChild`/`RightChild` with the parent's key and the
other subtree) and then `splay` the node found, or the new node, or the last
node on the path, to the root by zig-zig and zig-zag steps; the tree each
operation returns is the next one's input.

Size: n = 1,000,000 (testsuite.kk runs 1, 5 and 10 million). Prints `95312`.
Bend, one thread: 0.83 s (48 MB); the Python transcription: 6.7 s.

Deviations:
- The draws are computed exactly in integers. Koka computes r = (s1/30269 +
  s2/30307 + s3/30323) mod 1.0 and the draw floor(max r) in float64; the port
  takes r as the fraction F / D, D = 30269 * 30307 * 30323 (below 2^45),
  and the draw as floor(F max / D) by decimal long division in `Nat`s (max is
  10^7 times the length of `IO.args`; each step stays below 10 D < 2^48). For
  every one of the 1,000,000 draws this equals the float64 result (checked in
  Python); the two would differ only when max r is within about 1e-9 of an
  integer.
- Koka's local functions `go`/`go2` (capturing `v`) are top-level defs taking
  `v`; their `if v <= b` and `if v == b` choices are a `Bool` or `Cmp`
  parameter computed one level up (the patterns look at the child's key), as
  in `perceus/rbtree`.
- `splay` takes the zipper first and the node second (the zipper is what
  shrinks); Koka's `container` is `Top`.
- `member` returns a pair that the counting loop takes as a parameter.

Expected output: `splay-check.py` prints 95312 at 1,000,000 (and the number of
distinct draws in 1..n, counted with a Python set, is 95312 too). At n = 1000
(draws below 10,000) the port, compiled and on the interpreter, prints 100,
as `splay-check.py 1000` does.

## finger-tree

`test/fip/src/ftree/ftree-std.kk`, the FP^2 paper's "std" finger tree
(Claessen's "Finger Trees Explained Anew, and Slightly Simplified"; the `fip`
variant is `finger-tree-fip`); `reference/` also has `ftree-check.py`, a
Python transcription written for this repository to check the output.

A sequence is `Empty`, `Unit(x)`, or `More(front, middle, back)` with one to
three elements at each end and a sequence of pairs and triples in the middle
(a nested datatype: `seq<a>` holds a `seq<tuple<a>>`). 10,000,000 / n times:
snoc n, n-1, ..., 1 onto an empty sequence, then 3n times uncons the front
element and snoc it at the back (`more0` rebuilds the front from the middle
when it runs out), then take the head. Print the sum of the heads.

Size: n = 100,000, 100 rounds, the paper's size. Prints `total: 10000000`
(each round's 3n rotations bring the sequence back to n, ..., 1). Bend, one
thread: 0.45 s (3 MB); the Python transcription: 13 s.

Deviations:
- The types are Bend's nested datatypes with polymorphic recursion, as in
  Koka: `Seq<A>` holds a `Seq<Tuple<A>>`, and `snoc` and `more0` call
  themselves at `Tuple<A>`. Koka's `Unit` and `Empty` constructors are
  `Single` and `Nought` (Base has `Unit` and Bend has `Empty`).
- Koka's `head` and `uncons` raise on an empty sequence; here they take a
  default (0) and return it, which never happens in the benchmark.
- `iterate`'s `val (x, s') = uncons(s)` is a helper (`rotate.fin`) that
  takes `uncons`'s pair as a parameter and snocs.
- `cons`, `append`, `glue`, `to-list` and `to-tuples` are not ported: the
  benchmark does not call them.
- The elements are `U32` (Koka: `int32`); the total is a `U32` (never past
  2^31 here).

Expected output: `ftree-check.py 100000` prints `total: 10000000`. As a check
of the order of the elements, the sum over the first round's 3n rotations of
x (i + 1), x the i-th element taken off the front, is 2003001000 at n = 1000
in both the transcription and a variant of the port (compiled and on the
interpreter).

## tmap

`test/fip/src/tmap/tmap-fip.kk`, the FP^2 paper's fully-in-place tree map, a
zipper traversal (the plain recursive map is `tmap-std`); `reference/` also has
the paper's C versions, `tmap-fip.c` (the same traversal with pointer
reversal) and `tmap-std.c`.

Build the balanced binary tree of 1..n; then 100,000,000 / n times map +1 over
it and sum the result. The map is two functions calling each other over an
explicit zipper (`Hole`, `BinR(k, x, r)` for a node whose right subtree is
still to map, `BinL(l, x, k)` for one whose left subtree is mapped):
`tmap-acc` walks down the left spine pushing `BinR`; `tmap-app` pops, and on a
`BinR` maps the node's value and walks down its right subtree, on a `BinL`
rebuilds the node. The input tree is shared by every round, so each round
allocates a new tree (and frees it in the sum); with an unshared tree Koka
would reuse its nodes in place.

Size: n = 100,000, 1000 rounds, the paper's size. Prints `total: 808067456`.
Bend, one thread: 1.4 s (10 MB); `tmap-fip.c` (`cc -O3`): 1.8 s,
`tmap-std.c`: 1.7 s.

Deviations:
- `tmap_acc` and `tmap_app` call each other, as in Koka: both are `@unsafe`
  (Bend does not check mutual recursion; Koka proves these terminate).
- The function mapped is `U32.inc`, written in `tmap_app`: Koka passes it as
  a closure `f` (borrowed, `^f`), and a Bend template, the way to pass a
  function applied many times, cannot be called from a def above it, which
  mutual recursion needs.
- `tree32` recurses on computed bounds; it counts down a depth of 32 (the
  bounds halve at each level) and takes `lo > hi` as a parameter.
- Elements and sums are int32 bit patterns in `U32`s (the per-round sum
  wraps), printed as a signed int32.

Expected output: `tmap-fip.c` and `tmap-std.c` (`cc -O3`) print
`total: 808067456` at 100,000 and `total: -1389607552` at 1000, as the port
does (the interpreter too, at 1000).

## hamming (not in core)

`test/bench/koka/hamming.kk` (`reference/` also has `hamming-int.kk`, the
same program on `int`, and `hamming-check.c`, a C transcription written for
this repository).

The last i in 1..n with gcd(i, 42) = 1, each gcd by Euclid's subtraction
(`gcd(x - y, y)` or `gcd(x, y - x)` until they are equal).

Size: n = 300,000, Koka's size. Prints `299995`. Bend, one thread: 0.37 s;
the C transcription (`cc -O2`): 0.28 s.

Deviations:
- `gcd` is `@unsafe` (Koka marks it `div`); it takes the comparison of x
  with y as a `Cmp` parameter.
- The fold over 1..n counts down a `Nat`.

Expected output: the C transcription prints 299995 at 300,000 and 2999 at
3000, as the port does (the interpreter too, at 3000).

## pyth (not in core)

`test/bench/koka/pyth.kk` (`reference/` also has `pyth-int.kk` and
`pyth-check.c`, a C transcription written for this repository).

Count the Pythagorean triples: x from 1 to n/3, y from x+1 to n/2, and z from
y+1 to n/2 while x^2 + y^2 >= z^2 and x + y + z <= n (Koka's
`fold-while-int32`: the loop stops at the first z that fails both tests),
counting x^2 + y^2 = z^2. Koka's range folds include both ends.

Size: n = 8000 (Koka: 4000, which runs for 0.08 s here; the work grows
about as n^3). Prints `3764`. Bend, one thread: 0.60 s; the C
transcription: 0.46 s.

Deviations:
- The z loop takes its two tests at the current z (equal; within bounds) as
  `Bool` parameters, computed by the caller: Koka's `Just(c + 1)`,
  `Just(c)` and `Nothing` are the three non-final cases.
- Every loop counts down a `Nat` (the number of values in its range).

Expected output: the C transcription prints 3764 at 8000, 1688 at 4000 and
105 at 400, as the port does.

## sfib (not in core)

`test/bench/koka/sfib.kk` (`reference/` also has `sfib-int.kk` and
`sfib-check.c`, a C transcription written for this repository).

n steps of (x1, x2) -> (x2 - x1, x1 x2 + x1) in wrapping int32 arithmetic,
going back to (1, 2) whenever x2 > 10^9 (signed); print x1.

Size: n = 500,000,000 (Koka: 50,000,000, which runs for 0.07 s here).
Prints `14`. Bend, one thread: 0.65 s; the C transcription: 0.65 s.

Deviations:
- int32 values are `U32` bit patterns; the test x2 > 10^9 is signed (sign
  bits flipped, then unsigned), and it is passed into the next step as a
  parameter.

Expected output: the C transcription prints 14 at 500,000,000 and at
50,000,000, and 1 at 1000, as the port does (the interpreter too, at 1000).

## lookup (not in core)

`test/bench/koka/lookup-owned.kk`, which is `lookup-borrow.kk` without the
borrow mark on `xs`; both are in `reference/`, with `borrowlist.kk`, which
runs the two side by side (100 times, searching for n) and is not ported
separately: in Bend the three are the same program.

Build the list [1 .. n] once; 1000 times, search it for an element equal to 0
with a predicate passed as a function (`lookup` returns `Just` the first
match or `Nothing`). There is none, so every search walks the whole shared
list. Koka measures what borrowing the list (no reference count changes
during the walk) saves against owning it.

Size: n = 1,000,000, 1000 searches, Koka's size. Prints `0`, the number of
searches that found something (the Koka program prints nothing). Bend, one
thread: 0.63 s (34 MB).

Deviations:
- The predicate is a template (`~pred`, here `is_zero`); Koka passes a
  closure.
- `lookup` tests the predicate one step ahead: `lookup.go` takes the test
  of the element it holds as a parameter, so a hit stops the walk one cell
  later than Koka's.
- The port prints the count of searches that found an element; Koka's
  `main` discards the results.

Expected output: no element of [1 .. n] is 0, so every search returns
`Nothing` and the count is 0 (the port prints 0 compiled and, at n = 1000,
on the interpreter).

## rbtree-fip (not in core)

`test/fip/src/rbtree/rbtree-fip.kk`, the FP^2 paper's `fip` red-black tree
(insertion with a zipper, the frame-limited algorithm of ICFP'22);
`reference/` also has `rbtree-fip-icfp.kk` (the same algorithm with the
balanced node passed as separate fields plus a unit token),
`test/bench/koka/rbtree-fbip.kk` (the same algorithm again, under its ICFP'22
name, run once at 4,200,000 keys) and `rbtree-fip-check.py`, a Python
transcription written for this repository. Those two Koka files are not
ported separately.

`ins` walks down to the key, pushing each node it leaves on a zipper
(`NodeL` keeps the right subtree, `NodeR` the left one); at a leaf, `balance`
goes back up with a new red node, fixing red-red violations by recoloring and
rotating through the zipper, and `rebuild` zips the rest of the path back
without changes. 10,000,000 / n times: insert n-1 down to 0 into an empty
tree and count the keys whose value is true.

Size: n = 100,000, 100 trees, the paper's size. Prints `total: 1000000`.
Bend, one thread: 1.3 s (8 MB).

Deviations:
- `ins` takes the comparison of the key with the node's key as a `Cmp`
  parameter, its patterns looking one level down, as in `perceus/rbtree`.
- Koka's `Done` is `Top` (Base has a `Done`); Koka's `Balance(...)` node,
  which exists to be reused in place, is kept.
- The count is a fold specialised to counting true values (Koka passes a
  closure to a generic `fold`).

Expected output: the transcription prints `total: 1000000` at 1000 (10,000
trees), as the port does compiled and on the interpreter. Because that count
does not depend on the tree's shape, the transcription's `shape` mode (sum of
key times depth over one tree of 100,000 keys) was compared with a variant of
the port: both print 4250143808.

## rbtree-clrs (not in core)

`test/fip/src/rbtree/rbtree-fip-clrs.kk`, the FP^2 paper's own fully-in-place
red-black tree (the algorithm of the paper, which the artifact calls
`fip-clrs`); `reference/` also has the paper's C versions of Cormen et
al.'s imperative algorithm (`rbtree-clrs.c`, `rbtree-clrs-full.c`) and its C++
`std::map` version (`rbtree-stl.cpp`), with the same driver.

`ins` walks down with a zipper as in `rbtree-fip`; `balance` then follows
CLRS's insertion fix-up on the zipper: with a red parent and a red uncle,
recolor and continue two levels up; with a black uncle, rotate (once or
twice) and `rebuild` the rest of the path; the root is not recolored.
10,000,000 / n times: insert n-1 down to 0 and count the true values.

Size: n = 100,000, 100 trees, the paper's size. Prints `total: 1000000`.
Bend, one thread: 1.6 s (8 MB); `rbtree-clrs.c` and `rbtree-clrs-full.c`
(`cc -O3`): 0.60 s; `rbtree-stl.cpp`: 0.36 s.

Deviations:
- Koka's `is-red` tests on the uncle are patterns (a red uncle's case
  first, then the general one).
- The black-uncle cases that end in `match t` (the double rotations) are
  helpers, `rot.rl` and `rot.lr`; Koka's match on `t` is partial (a `Leaf`
  raises, which never happens), the helpers return a tree for it.
- `ins` takes the comparison as a `Cmp` parameter, as in `rbtree-fip`;
  Koka's `Done` is `Top`.

Expected output: the C versions print `total: 1000000`. The tree's shape is
checked against `rbtree-clrs.c`: the sum of key times depth over one tree is
3773225458 at 100,000 keys and 4359318 at 1000 in both the C program
(modified to print it) and a variant of the port (also on the interpreter,
at 1000).

## tmap-std (not in core)

`test/fip/src/tmap/tmap-std.kk`, the FP^2 paper's "std" tree map, the plain
recursive map `Bin(map(l), f(x), map(r))`, with `tmap`'s driver; `tmap/reference/`
has the paper's C versions of both.

Size: n = 100,000, 1000 rounds. Prints `total: 808067456`. Bend, one thread:
0.69 s (8 MB); `tmap-std.c`: 1.7 s.

Deviations: as `tmap` (no zipper here: the map recurses on both subtrees,
`U32.inc` written in place of Koka's closure, as a closure is affine and is
applied once per node).

Expected output: as `tmap` (`tmap-std.c` prints the same line); the port
prints `total: -1389607552` at 1000 on the interpreter, as `tmap-std.c` does.

## msort (not in core)

`test/fip/src/msort/msort-std.kk`, the FP^2 paper's "std" merge sort (Haskell's
`Data.List.sort`: natural runs, then pairwise merges); the `fip` variant is
`msort-fip`. No version in another language: checked against Python's sort
(below). Not in core: `parallel-ml/msort` is a merge sort too.

Split the input into maximal runs (`sequences`: a descending run is
collected reversed, an ascending one reversed back), then merge adjacent runs
pairwise until one list is left. Same input and driver as `qsort`.

Size: n = 100,000, 100 sorts, the paper's size. Prints `total: -1490400` (the
largest element times 100, as `qsort`). Bend, one thread: 3.1 s (9 MB).

Deviations:
- `sequences`, `descending` and `ascending` call each other, and `merge`
  and `merge-all` recurse on values the checker does not see shrink: Koka
  marks all of them `div`; here they are `@unsafe`.
- Koka's pattern guards (`Cons(b, bs1) | a > b`) are helpers taking the
  test as a `Bool` (`desc.at`, `asc.at`), with the list rebuilt for the
  fall-through case (`sequences(b <> bs1)`).
- `merge` holds both heads and takes Koka's test `x > y` as its first
  parameter (`merge.go`), looking at the next head of the list it took
  from; Koka's `merge(xs, yy)` re-matches `xs`. The same merge, without
  rebuilding the head it keeps (the first spelling, which re-consed it,
  ran in 4.5 s).
- int32 comparisons are signed on `U32` bit patterns.

Expected output: the largest element times 100 is the `qsort` total, which
the C transcription in `qsort/reference/` prints. That the sort is a sort: a
variant of the port printing the sum of x times (i + 1) over the sorted list
(i from 0) prints 2251650523 at 100,000 and 1373813705 at 1000 (on the
interpreter too), as Python's `sorted` on the same int32s does.

## msort-fip (not in core)

`test/fip/src/msort/msort-fip.kk`, the FP^2 paper's fully-in-place merge sort:
`msort`'s algorithm with the runs in a type of at least two elements
(`SCons`/`STuple`) and lone elements apart (`Singleton`), so that each step
can reuse the cell it consumes. No version in another language.

Size: n = 100,000, 100 sorts, the paper's size. Prints `total: -1490400`.
Bend, one thread: 2.2 s (8 MB).

Deviations:
- Koka's `unit2`/`pad` arguments (`Unit2(Pad, Pad)`), which exist to give
  the reuse analysis cells of the right size, and its `Pair` are left out
  (`merge-right` and `merge-left` take three elements).
- Every pattern guard or `if` that chooses a recursive call is a helper
  taking the test as its first parameter (`desc.at`, `asc.at`, `mlr.at`,
  `mll.at`, `merge.cc` / `.ct` / `.tc` / `.tt`); the recursion through them
  is mutual, so they and the functions they call back are `@unsafe`
  (Koka checks `descending`, `ascending` and the `merge-last` functions as
  total and marks `sequences`, `merge` and `merge-all` `div`).
- `merge-all` has a case for `End` (an empty input), on which Koka's would
  not stop; the input is never empty here.

Expected output: as `msort` (the `qsort` total; the sorted-list checksum of
a variant of the port is 2251650523 at 100,000 and 1373813705 at 1000, on
the interpreter too, as Python's `sorted` gives).

## qsort-fip (not in core)

`test/fip/src/qsort/qsort-fip.kk`, the FP^2 paper's fully-in-place quicksort.
No version in another language.

`qsort`'s algorithm without the call stack: what remains to sort is an
explicit list (`Sublist` of a run still to sort, `Singleton` of a pivot in
place, `End`); a partition step walks the input marking each element low or
high on an accumulator (`MkLo`/`MkHi`), then `split-app1`/`split-app2` turn
that into the low list (sorted next) and the high run (pushed with the pivot).
Runs are of at least two elements (`SCons`/`STuple`), and a run of two is
put in order directly. Same input and driver as `qsort`.

Size: n = 100,000, 100 sorts, the paper's size. Prints `total: -1490400`.
Bend, one thread: 2.0 s (8 MB).

Deviations:
- Koka's `unit2`/`pad` arguments are left out (they give the reuse
  analysis cells of the right size), Koka's `maybe2` is Base's `Maybe`,
  `Done` is `Fin`, and the returned pair is a `Split`.
- The guards (`x < p`, `a <= b`) are helpers taking the test as their first
  parameter; with them the recursion is mutual and those functions are
  `@unsafe` (Koka marks `quicksort-go`, `quicksort-app` and the splits
  `div` or checks them as fip).

Expected output: as `msort` (the `qsort` total; the sorted-list checksum of a
variant of the port is 2251650523 at 100,000 and 1373813705 at 1000, on the
interpreter too, as Python's `sorted` gives).

## finger-tree-fip (not in core)

`test/fip/src/ftree/ftree-fip.kk`, the FP^2 paper's fully-in-place finger
tree. No version in another language; `finger-tree/reference/ftree-check.py`
transcribes the std variant, which must give the same element order.

The finger tree of `finger-tree`, with a front of one element held apart
(`More0(x, middle, back)`) from a front of a pair or a triple (`More(tuple,
middle, back)`), so that `uncons` and `snoc` can reuse the cell they consume;
the same benchmark.

Size: n = 100,000, 100 rounds, the paper's size. Prints `total: 10000000`.
Bend, one thread: 0.48 s (3 MB).

Deviations:
- Koka's reuse devices are left out: the `pad` fields that give every
  constructor three fields, the `reuse3` tokens passed along, and the
  `buffer`, a list of padding cells threaded through every operation (its
  cells are allocated by one operation to be consumed by a later one). None
  holds data; in Bend they would be allocations with no purpose.
- `cons`, `append`, `glue` and the `list3` helpers are not ported: the
  benchmark does not call them. `head` and `uncons` take a default for an
  empty sequence (Koka's matches are partial).
- Koka's `Unit` and `Empty` are `Single` and `Nought`, as in `finger-tree`.

Expected output: each round's rotations bring the sequence back, so the
total is 100 n. The order of the elements is checked as for `finger-tree`:
the sum over the first round's 3n rotations of x (i + 1) is 2003001000 at
n = 1000 in a variant of this port (compiled and on the interpreter), as in
the std transcription.

## binarytrees-fbip (not in core)

`test/bench/koka/binarytrees-fbip.kk`; `reference/` also has
`binarytrees.kk` and `binarytrees32.kk` (the same driver with the plain
recursive `make`; not ported separately, the plain recursion is
`clbg/binary-trees`), the C++, Haskell, OCaml, Java and Swift
`binarytrees` from `test/bench/` (the Benchmarks Game program; they count
2^k trees per depth, see below), and `binarytrees-check.py`, a Python
transcription of the Koka driver written for this repository.

The Benchmarks Game's binary-trees, with every tree built by `make-fbip`, a
loop that goes down a left spine pushing `BuildRight` frames and back up
building nodes (`BuildNode`), and counted by `checkv`, a loop over a visitor
stack of right subtrees: neither uses the call stack.

Size: N = 21, Koka's default (N is 20 plus the length of `IO.args`). Bend,
one thread: 3.3 s (69 MB).

Deviations:
- Sequential. Koka runs each depth's count as a task and splits it into
  eight sub-tasks (`psum-count`); the port runs the same nine sums one after
  the other, so it builds the same trees.
- Koka's `sum-count` folds over `count + 1` values (`fold(count + 1, ...)`
  covers 0..count), so each depth builds 2^k + 9 trees, not the 2^k it
  prints (eight parts of 2^k / 8 + 1 trees, and one of 1 tree). The port
  does the same, so its checks are those of the Koka program, not of the
  Benchmarks Game (65011991 at depth 4, not 65011712).
- `make_fbip`, `checkv` and the functions above them are `@unsafe` (Koka
  marks them `div`). Koka's `Done` is `Done0`.

Expected output: `binarytrees-check.py 21` prints the same lines, and at
N = 10 the port on the interpreter prints what `binarytrees-check.py 10`
does.

## Not ported

From `test/bench/koka/`:
- `rbtree`, `rbtree-ck`, `deriv`, `cfold`, `nqueens`: in `perceus/`.
- `rbtree-int`, `rbtree-del32`, `nqueens-int`, `hamming-int`, `pyth-int`,
  `sfib-int`, `tak-int`, `binarytrees32`: the same programs on `int` and
  `int32`; in Bend both are `U32`, so each is the same port as its twin
  (`perceus/rbtree`, `rbtree-del`, `perceus/nqueens`, `hamming`, `pyth`,
  `sfib`, `tak` below, `binarytrees-fbip`).
- `rbtree-poly` (keys of any type with a comparison function) and `rbtreex`
  (keys without values): `perceus/rbtree`'s insertion on other node types.
- `rbtree-fbip`: the algorithm of `rbtree-fip` (see there), run once at
  4,200,000 keys. `rbtree-fbip-ck`: the same insertion with
  `perceus/rbtree-ck`'s checkpoints; both halves are in the repository.
- `binarytrees`: `binarytrees-fbip`'s driver with the plain recursive
  `make`, which is `clbg/binary-trees`.
- `tak`: `osprey/tak` is the same function.
- `borrowlist`: `lookup`'s search run with and without Koka's borrow mark;
  in Bend both are `lookup`.
- `counter`, `counter1`, `counter10`, `counter-int`, `mstate`,
  `mstate-int`: they measure Koka's effect handlers (a state effect handled
  by a `var` or by `ctl` operations with resumptions). Bend has no effect
  handlers; a port would be a loop over a counter and measure nothing of
  what these programs are for.
- `kkfree`: it measures Koka's runtime marking a structure as shared and
  freeing it (`extern kk_box_mark_shared_recx`); Bend has neither.

From `test/bench/` in the other languages:
- `haskell/qsort.hs`, `ocaml/qsort.ml`, `swift/qsort.swift`: an in-place
  quicksort on arrays from Lean's benchmarks, with no Koka version in the
  repository (Koka's `qsort` is the list program above). Not ported.
- `cpp/binarytrees2.c` ... `binarytrees9.cpp`: other C and C++ versions of
  the Benchmarks Game's binary-trees (`clbg/binary-trees`).

From `test/fip/src/`:
- `rbtree/rbtree-std.kk`: Okasaki's insertion, `perceus/rbtree`'s algorithm
  (with the FP^2 driver, 100 trees of 100,000 keys).
- `rbtree/rbtree-fip-icfp.kk`: `rbtree-fip`'s algorithm (see there).
- `tmap/tmap-std.kk` is `tmap-std`, `msort-std.kk` is `msort`, `qsort-std.kk`
  is `qsort`, `ftree-std.kk` is `finger-tree`.

From `test/perf/` only the splay tree is ported (the brief's choice); the
other set and heap implementations there (B-trees, Patricia trees, weight-
balanced trees, skip lists, heaps) are Koka's own performance tests, not part
of a paper's benchmark set.
