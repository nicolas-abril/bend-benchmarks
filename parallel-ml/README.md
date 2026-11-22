# The parallel ML benchmarks in Bend

Ports of the benchmarks of MaPLe's suite, https://github.com/MPLLang/parallel-ml-bench
(`mpl/bench/<name>/`, commit 3831357ad8d1e1929feea8c4d81443302cbc0698, MIT), with
the parts of mpllib they use (https://github.com/MPLLang/mpllib at
06b8a55d60aad20453d987bcbc79784807dda0ad, the version the suite's `mpl/sml.pkg` pins,
MIT). Each port is the same algorithm as the MaPLe program and is parallel the way
it is: every `ForkJoin.par` and every parallel loop of the reference is a parallel
`let` in Bend, so the programs exercise Bend's scheduler. `core.txt` lists the eight
programs that make the quick set.

| port | MaPLe source | size (no arguments) | harness size (`exp.json`) | Bend, 1 thread | Bend, default threads |
|---|---|---|---|---:|---:|
| `msort` | `msort/msort.sml`, mpllib `Mergesort` | 20,000,000 integers | `-N 20000000` | 1.9 s | 0.37 s |
| `mcss` | `mcss/main.sml`, `MkMapReduceMCSS.sml` | 100,000,000 reals | `-n 500000000` (of `mcss-opt`) | 1.0 s | 0.12 s |
| `tokens` | `tokens/tokens.sml`, mpllib `Tokenize` | 64,000,000 generated characters | `words256.txt` (154 MB) | 0.65 s | 0.22 s |
| `quickhull` | `quickhull/main.sml`, `MkQuickhull.sml` | 20,000,000 points in a disc | `uniform-circle-20M` | 1.1 s | 0.19 s |
| `nearest-nbrs` | `nearest-nbrs/main.sml`, mpllib `NearestNeighbors` | 2,000,000 points in a square | `uniform-circle-1M` | 0.8 s | 0.3 s |
| `triangle-count` | `triangle-count/TriangleCount.sml` | `randSymmGraph` of 1,000,000 vertices, degree 10 | `rmat-1M-symm-bin` | 0.9 s | 0.2 s |
| `seam-carve` | `seam-carve/SC.sml` | 100 seams of a generated 2658 x 593 image | `pano.ppm` (2658 x 593), `-num-seams 100` | 1.1 s | 0.3 s |
| `fib` | `fib/fib.sml` | n = 42 | (not in `exp.json`; default `-N 39`) | 1.1 s | 0.23 s |
| `parens` | `parens/main.sml`, `MkParens.sml` | 100,000,000 parens | (not in `exp.json`; default `-n 100000000`) | 0.51 s | 0.09 s |
| `nqueens` | `nqueens/nqueens.sml`, mpllib `FuncSequence` | 13 x 13 board | `-N 13` | 1.5 s | 0.25 s |
| `nqueens-simple` | `nqueens-simple/main.sml` | 13 x 13 board | (not in `exp.json`; default `-N 13`) | 1.5 s | 0.24 s |
| `bignum-add` | `bignum-add/main.sml`, `MkAdd.sml`, `Bignum.sml` | two 100,000,000-digit bignums | (not in `exp.json`; default `-n 100000000`) | 0.97 s | 0.29 s |
| `bignum-add-opt` | `bignum-add-opt/Add.sml`, `bignum-add/Bignum.sml` | two 100,000,000-digit bignums | `-n 500000000` | 0.77 s | 0.25 s |
| `primes` | `primes/primes.sml`, mpllib `SeqBasis.filter` | primes up to 100,000,000 | `-N 100000000` | 0.95 s | 0.70 s |
| `primes-simple-bool` | `primes-simple-bool/primes.sml`, mpllib `SeqBasis.filter` | primes up to 100,000,000 | (not in `exp.json`; default `-N 100000000`) | 0.96 s | 0.70 s |
| `palindrome` | `palindrome/Pal.sml`, `main.sml` | `abab...` of 1,000,000 characters | `-N 1000000` | 4.0 s | 1.1 s |
| `wc` | `wc/MkWC.sml`, `main.sml` | 100,000,000 generated characters | (not in `exp.json`; default `-n 100000000`) | 0.44 s | 0.16 s |
| `wc-opt` | `wc-opt/WC.sml`, `main.sml` | 100,000,000 generated characters | `-infile rmat-10M-symm` | 0.47 s | 0.12 s |

Times are wall-clock seconds on an M4 (10 cores), `+RTS --gpu off`.

## Running

    bun <bend2>/bend2/main.ts parallel-ml/msort/main.bend -o x.c
    cc -std=c11 -O3 -w x.c -o x -lpthread
    ./x +RTS --threads 1 --gpu off -RTS

Run with no arguments: every size is multiplied by the number of command-line
words (1 with no arguments), as in `perceus/`, so that no compiler sees a literal
size and folds the work. A program prints the same at any thread count.

## Expected outputs

MaPLe and MLton are not installed on the machine these were made on, so no MaPLe
program was run. For each program, `reference/c/main.c` is a second implementation,
written from the SML for this repository: sequential C that follows the reference
step by step (every `par` run in order) on the port's input. `expected.txt` is its
output, and the Bend port prints the same. `reference/mpl/` holds the MaPLe
benchmark's own sources and `../reference/mpllib/` the mpllib modules the ports
follow, copied unchanged apart from a header.

`common/` holds two headers the C checks share: `hash32.h` (mpllib's
`Util.hash32`) and `f32show.h` (Bend's `F32.show`, so that a check prints a float
as the port does).

## Deviations shared by every port

- Bend has no 64-bit integer, so the inputs that MaPLe draws from
  `Util.hash64` (a 64-bit hash) or `Util.hash` (which is `hash64` on MaPLe's
  64-bit `int`) are drawn from `Util.hash32`, the 32-bit hash mpllib itself uses
  for `Util.hash` when `int` is 32 bits, and reduced with an unsigned `mod`.
  Integers are `U32` where they cannot go negative.
- Bend's only float is `F32`: MaPLe's `real` (64-bit) is `F32`, and the C checks
  compute in `float` with `-ffp-contract=off`, in the port's order, so that they
  print the port's exact numbers. A real is printed as Bend's `F32.show` prints
  it (the fewest digits that read back as the same float), not as SML's
  `Real.toString`.
- Sizes come from the command line as above; the MaPLe programs read `-N` style
  options.
- MaPLe's arrays are shared by both sides of a fork, each side writing its own
  slice. The ports do the same with Base's `@unsafe` `Array.fork` and
  `Array.join` (as `bend-runtime/histogram` does): two handles to one array, each
  side reading and writing only its own slots. Loops whose end is not a structure
  the termination checker sees (a binary search, a partition loop, the size
  splits of a divide and conquer) are `@unsafe` defs too. A Bend `match`
  inspects only a parameter, so every test on a computed value is a small helper
  def (`.at`, `.read`, `.pick` suffixes).
- `Benchmark.run`'s timing lines (`warmup`, `average`, ...) are not printed; the
  ports run the work once, as one MaPLe repetition does.

## `msort`

Sorts n = 20,000,000 integers, element i being `hash(i) mod n`, with mpllib's
`Mergesort.sort`: the input is tabulated in parallel (grain 10,000), copied into
the result array (`Util.foreach`, grain 4096) and sorted in place with a
temporary array of the same size. `sortInPlace'` sorts the two halves in
parallel into the temporary array (`writeSort`) and merges them back;
`writeSort` sorts the halves in place in parallel and merges them into the
temporary array. Runs of at most 1024 elements are sorted by mpllib's dual-pivot
quicksort (`Quicksort.sortRange`, sequential at that size). `Merge.writeMerge` is
the parallel merge: below 4000 elements a serial merge, else the middle element of
the left run is placed by a binary search in the right run and the two sides are
merged in parallel. Prints `N`, `Util.summarizeArraySlice 8` of the input and the
result, as `msort.sml` does.

Deviations:
- `Util.hash32` for `hash64` (above); the elements are `U32`.
- An added last line, `check`, a checksum of the whole result (`h = h * 31 + x`
  over every element, wrapping), so that a wrong sort cannot pass on the eight
  printed elements alone.
- The arrays are Bend arrays of the next power of two above n, used up to n.
- `insertSort` in the quicksort swaps with the two values it just compared rather
  than reading them again; the same writes.
- The MaPLe harness runs `-N 20000000`, the size here; `msort.sml` defaults to
  100,000,000.

Reference: C (`reference/c/main.c`, sequential, `cc -O2`) takes 1.05 s at this
size.

## `mcss`

The maximum contiguous subsequence sum of n = 100,000,000 reals, element i being
`(hash(i) mod 1000 - 500) / 500.0`, by `main.sml`'s `MkMapReduceMCSS(DelayedSeq)`:
the input is tabulated in parallel, then one parallel reduce maps each element to
a summary (best prefix, best suffix, best segment, total) and combines summaries
with the associative `combine`. `DelayedSeq.reduce` is `SeqBasis.reduce 5000`: the
range is cut into blocks of 5000, each folded left from the identity, and the
blocks are combined up a fork tree that splits at the middle block. Prints
`result` and the best segment's sum.

Deviations:
- `Util.hash32` for `Util.hash` (64-bit on MaPLe), with an unsigned `mod`
  (`mcss-opt` too reduces its hash unsigned).
- `F32` for `real`: the sum is a float sum in the same tree, so it is not
  MaPLe's double result; printed by `F32.show`.
- Size: `main.sml`'s default, 100,000,000. The MaPLe harness runs `mcss-opt`
  (the same reduce over `SeqBasis.reduce` directly) at 500,000,000.

Reference: C (`reference/c/main.c`, sequential, `cc -O2`) takes 0.23 s.

## `tokens`

Splits a text of n = 64,000,000 characters into its whitespace-separated tokens
with mpllib's `Tokenize.tokensSeq Char.isSpace`. A position i in [0, n] is a token
boundary when exactly one of characters i - 1 and i is a space (the two ends
count as spaces outside the text); `SeqBasis.filter 10000` collects the
boundaries in order: the positions are cut into blocks of 10,000, the blocks count
their boundaries in parallel (`tabulate 1`), an exclusive scan of the counts gives
each block its offset (`SeqBasis.scan`, sequential below its grain of 10,000
blocks), and the blocks write their boundaries in parallel (`parfor 1`).
Boundaries 2t and 2t + 1 delimit token t, and the tokens are tabulated in
parallel as slices (start, length) of the text. Prints the number of tokens (the
line `--verbose` writes) and a hash of what `tokens.sml` writes without
`--no-output`: every token followed by a newline, hashed byte by byte with
`h = h * 31 + byte`.

Deviations:
- The text is generated, not read from a file: character i is a space or a
  newline (one in eight, chosen by `hash32(i)`), else a capital letter from the
  same hash; about 7 million tokens of mean length 8. The MaPLe harness reads
  `words256.txt`, 256 copies of a 600 KB word list (154 MB, one word per line),
  and runs with `--no-output`.
- The printed tokens are hashed, not printed; the hash is computed sequentially
  after the tokenizing, as the output loop is.
- Bend's text is an `Array<U32>` of character codes, not a `char` sequence.
- The scan over the block counts is only the sequential path of
  `SeqBasis.scan`: at this size the 6,401 blocks are under its grain of 10,000.
  (`words256.txt`'s 15,400 blocks would take its blocked parallel path.)

Reference: C (`reference/c/main.c`, sequential, `cc -O2`) takes 0.22 s.

## `quickhull`

The convex hull of n = 20,000,000 points by `MkQuickhull(OldDelayedSeq)`, the
version `quickhull.mlb` builds. The points are `main.sml`'s own generator (used
when no `-infile` is given): point i is `(1 + r cos t, 1 + r sin t)` with
`r = sqrt(rand(2i))` and `t = 2 pi rand(2i + 1)`, `rand(s) = (hash(s) mod 10^6) /
10^6`, uniform in a disc of radius 1. The leftmost and rightmost points come from
one parallel reduce (`SeqBasis.reduce 5000` over `(i, i)`, from `(0, 0)`); every
point is flagged by the side of the line between them and `MkPurishSplit.parSplit`
splits the indices into the points above and below; the two sides are hulled in
parallel. `parHull` finds the point farthest from its line (a parallel
`SeqBasis.reduce 5000`, ties to the later point), forces the flags of its points
(outside the left line, outside the right line, or thrown away) into an array,
splits them, and recurses on both sides, in parallel when they hold more than 2048
points. The split counts the left and right points of each block of 10,000 in
parallel, scans the counts, and writes each block's points in parallel. The hull
is a `TreeSeq` (`Leaf`, `Elem`, `Node` with its size), flattened by
`Tree.toArraySeq` (in parallel above 4096 elements). Prints `hull size`, as
`main.sml` does.

Deviations:
- `Util.hash32` for `Util.hash`; coordinates are `F32` (`Math.sqrt`, `cos` and
  `sin` are Bend's `F32` functions, computed in double and rounded, as the C
  check does), so the points and the hull are not MaPLe's. `Math.pi` is
  `F32.pi` (3.14159265).
- An added last line, `check`, a hash of the hull's point indices in order
  (`h = h * 31 + i`), so that a wrong hull of the right size cannot pass.
- `allIdx` is a materialized array of 0 to n - 1 (in MaPLe it is a delayed
  `tabulate`), so the top-level flags and split read indices from it like every
  other level. The scan of the block counts is sequential (`OldDelayedSeq.scan`
  scans its block sums in parallel above 5000 blocks; there are 2,000 here).
- `Tree.fromArraySeq idxs` for fewer than two points is a `Leaf` or an `Elem`
  rather than a `Flat` slice of zero or one index.
- The MaPLe harness reads `uniform-circle-20M`, 20,000,000 points from PBBS's
  generator, as a file; this port generates the same number of points with
  `main.sml`'s generator.

Reference: C (`reference/c/main.c`, sequential, `cc -O2`) takes 0.55 s.

## `nearest-nbrs`

The nearest neighbour of each of n = 2,000,000 points through mpllib's
`NearestNeighbors` quadtree. The points are `main.sml`'s generator: point i is
`(rand(2i), rand(2i + 1))`, `rand(s) = (hash(15210 + s) mod 10^6) / 10^6`.
`makeTree` takes the bounding box with two parallel reduces (grain 10,000) and
builds the tree: a square of at most 50 points is a leaf; a bigger one sorts its
points by quadrant with `CountingSort.sort` (stable; above 8192 points in
parallel blocks of about 128: the blocks count their quadrants in parallel, a scan
places each (quadrant, block), and the blocks move their points in parallel) and
builds its four quadrants, in parallel (`par4`) above 100 points.
`allNearestNeighbors` flattens the tree's points in tree order (in parallel
above 10,000) and runs a parallel for (grain 1000) over them: each point searches
the tree for the nearest other point, skipping a subtree whose box is farther
than the best so far and searching first the quadrant that holds the point.
Prints `Util.summarizeArraySlice 12` of the neighbours, as `main.sml` does.

Deviations:
- `Util.hash32` for `Util.hash64`; coordinates are `F32`.
- An added last line, `check`, a hash of every neighbour (`h = h * 31 + j`).
- A leaf holds its point indices as a list (with its size), not a slice of the
  sorted index array; the tree is a Bend datatype shared by every lane of the
  search.
- `CountingSort`'s parallel path keeps its block count (n div 128) and block
  size; its scan over the (quadrant, block) counts is sequential, and the
  counts are not padded to 16 buckets (padding only avoids false sharing). The
  result is the same stable sort.
- Size: twice `main.sml`'s default of 1,000,000 (and the harness's
  `uniform-circle-1M` file, points in a disc), so that a run takes more than
  half a second.

Reference: C (`reference/c/main.c`, sequential, `cc -O2`) takes 0.44 s.

## `triangle-count`

Counts the triangles of a symmetric graph with `TriangleCount.triangle_count`: a
parallel reduce (grain 100) over the vertices u; each takes its sorted neighbour
list from u on (`bin_search`) and, in a parallel reduce (grain 100) over it,
counts for each neighbour v > u the common neighbours above v
(`intersection_count_thresh`). An intersection of two sorted lists is a merge
count below 10,000 elements in all, a binary search of each element of the short
list in the long one when the short one is under 10,000 / 64, and otherwise a
split at the middle of the short list (its element searched in the long one)
whose halves are counted in parallel. `bin_search` is the reference's, with its
quirk: on a range of one element it answers that element's index whether or not
the key is larger, so a threshold can let one element at or below v through, as
in MaPLe. Prints `num vertices`, `num edges` and `num-triangles`, as `main.sml`
does.

The graph is mpllib's own generator, `AdjacencyGraph.randSymmGraph n d` (the
one `main.sml` has commented out), at n = 1,000,000 and d = 10: edge i of
`ceil(n d / 2)` joins `u = 2i div d` to `v = hash(i) mod (n - 1)` (moved up by
one when not below u), taken in both directions, with duplicates removed and
each vertex's neighbours sorted. It has 9,999,952 directed edges and 134
triangles.

Deviations:
- The graph: the MaPLe harness reads `rmat-1M-symm-bin`, an R-MAT graph of
  about a million vertices (a power-law graph with long neighbour lists and many
  triangles), from a file; this port generates `randSymmGraph`'s uniform graph
  instead, whose neighbour lists are short, so every intersection takes the
  merge path. The parallel split of long intersections is ported but not
  exercised at this input.
- The graph is built sequentially, before the count, by counting degrees,
  placing both directions of every edge, and sorting (insertion sort) and
  deduplicating each list; `randSymmGraph` sorts the edge pairs with a
  parallel mergesort and filters repeats. The result is the same graph. (MaPLe
  times only the count; building takes about 0.1 s of the port's run.)
- `Util.hash32` for `Util.hash`; vertex ids and counts are `U32`.

Reference: C (`reference/c/main.c`, sequential, `cc -O2`, building the graph
with `qsort` as `randSymmGraph` does) takes 1.2 s, most of it the sort.

## `seam-carve`

Removes 100 vertical seams from a 2658 x 593 image with `SC.removeSeams`, as the
harness runs it on `pano.ppm` (whose size this is). For each seam: the energy of
every pixel is tabulated in parallel (grain 4000): the root of the summed squared
colour differences (channels scaled to [0, 1]) to the pixel on the right and the
one below, +inf in the last column and 0 in the last row. The least seam energies
`M(i, j) = E(i, j) + min(M(i-1, j), M(i-1, j-1), M(i-1, j+1))` (row 0 is 0, +inf
off the sides) are filled by `triangularBlockedAllMinSeams`, the version `SC.sml`
uses: strips of 41 rows, each filled by the 80-wide upper triangles in parallel
(`parfor 1`), then by the lower triangles between them in parallel, each
triangle row by row. The seam ends at the least `M` of the last row (a parallel
reduce, grain 1000, ties to the left) and is traced up sequentially
(`computeSeamBackwards`); `carve` tabulates the image without it in parallel
(grain 4000). Prints `num-seams` and `block-width`, as `main.sml` and `SC.sml`
do.

Deviations:
- The image is generated: pixel k is the low 24 bits of `hash32(k)`, read as red,
  green and blue bytes, a 2658 x 593 noise image; the harness reads
  `pano.ppm`, a photograph of that size (not copied here).
- `real` is `F32`; a pixel is one `U32` holding its three bytes.
- Added last lines: the carved image's size and a hash of its pixels
  (`h = h * 31 + pixel`, row by row), since `main.sml` prints the result only
  to a file (`-output`).

Reference: C (`reference/c/main.c`, sequential, `cc -O2`, with `SC.sml`'s
row-wise DP, which gives the same values) takes 0.85 s.

## `fib`

The 42nd Fibonacci number by `fib.sml`'s doubly recursive `fib`: above the
grain of 20 the two recursive calls run in parallel (`ForkJoin.par`), at or below
it `sfib` is sequential. Prints `N`, `result` and the hint line `fib.sml` prints
when run without `--check`.

Deviations:
- `n` is a `Nat`, the result a `U32` (fib(42) = 267,914,296 fits).
- Size: n = 42 rather than `fib.sml`'s default of 39 (the suite's harness does
  not run `fib`), so that one thread takes about a second; the work grows by
  about 1.6 per unit of n.

Reference: C (`reference/c/main.c`, sequential, `cc -O2`) takes 0.72 s.

## `parens`

Checks that the n = 100,000,000 parens `()()()...` (`main.sml`'s `gen`: `Left`
at even i) are balanced with `MkParens(DelayedSeq).parenMatch`: the input is
tabulated in parallel (`ArraySequence.tabulate`, grain 5000), each paren maps to
the pair (unmatched rights, unmatched lefts) (`Left` is (0, 1), `Right` is
(1, 0)), and the pairs combine with `combine` in one parallel reduce
(`DelayedSeq.reduce` over a full sequence is `SeqBasis.reduce 5000`: blocks of
5000 folded left from (0, 0), combined up a fork tree that splits at the middle
block). The sequence is balanced when the result is (0, 0). Prints `result`, the
boolean with the pair, and the line `--check` prints (`correct? yes`).

Deviations:
- A paren is a `U32` (0 for `Left`, 1 for `Right`) in an `Array<U32>`, not a
  datatype; the counts are `U32` (they cannot go negative).
- The output: `main.sml` prints nothing but `Benchmark.run`'s timings (and,
  with `--check`, `correct? yes`); the port prints the result with its pair
  and the check line.
- Size: `main.sml`'s default (the harness does not run `parens`).

Reference: C (`reference/c/main.c`, sequential, `cc -O2`) takes 0.43 s.

## `nqueens`

Counts the solutions of the 13-queens problem with `nqueens.sml`'s `countSol`.
The board is the list of the queens placed so far, (row, column) pairs;
`search i b` tries every column `j` of row `i` and recurses on the ones no queen
of `b` threatens (same row, column or diagonal). In rows 0 to 2 the columns are
summed by `FuncSequence.reduce`, which halves its range and runs both halves in
parallel down to single columns; from row 3 on by `FuncSequence.iterate`, a
sequential left fold. Prints `N` and `result`, as `nqueens.sml` does.

Deviations:
- Rows, columns and the count are `U32`; the diagonal test `i - j = x - y`
  is on wrapping `U32` differences, which are equal exactly when the integer
  differences are.
- The board is a Bend list of a `Data` pair type, shared, read only, by the
  lanes that extend it.

Size: the harness's `-N 13` (also `nqueens.sml`'s default).

Reference: C (`reference/c/main.c`, sequential, `cc -O2`, the board a linked
list on the stack) takes 0.40 s.

## `nqueens-simple`

Counts the solutions of the 13-queens problem with `main.sml`'s version 1,
`nqueens_count_solutions`, the one it runs without `-do-gran-control`: no
granularity control. `search i queens` sums `do_column j` over the columns of
row `i` with `sum (lo, hi, f)`, which splits its range at the middle and runs
both halves in parallel down to single columns, at every row; a column that no
queen of the board threatens (`List.exists` over the (row, column) list) recurses
on the next row. Prints `N`, `do-gran-control? no` and `result`, as `main.sml`
does. The same search as `nqueens`, without its switch to a sequential loop from
row 3 on.

Deviations:
- As in `nqueens`: `U32` rows, columns and count, wrapping diagonal
  differences, and a Bend list of `Data` pairs shared by the lanes.

Size: `main.sml`'s default, `-N 13` (the harness does not run this program).

Reference: C (`reference/c/main.c`, sequential, `cc -O2`) takes 0.48 s.

## `bignum-add`

Adds two bignums of n = 100,000,000 radix-128 digits with `MkAdd(DelayedSeq).add`.
The inputs are `Bignum.generate n seed`, tabulated in parallel (grain 5000): digit
i is `hash32_2(seed + i) mod 128`, the top one `1 + hash32_2(seed + i) mod 127`, with
seeds 15210 and 15210 + n. The digit sums `s(i) = x(i) + y(i)` (0 at i = n) are a
delayed sequence of n + 1; the carries are its exclusive scan by
`propagate (a, b) = if b = 127 then a else b`, the way `DelayedSeq.scan` does it
in blocks of 5000: the blocks fold their sums in parallel (`tabulate 1`),
`SeqBasis.scan 5000` scans the 20,001 block sums (its blocked path: five blocks
folded in parallel, their totals scanned, and the five written in parallel), and
the forced `zipWith` runs the blocks in parallel (`parfor 1`), each prefixing
from its block's carry and writing digit i as `((carry >> 7) + s(i)) mod 128`. A
zero top digit is cut off. Prints `n`, as `main.sml` does.

Deviations:
- Added last lines: the result's length and `check`, a hash of its digits
  (`h = h * 31 + digit`), since `main.sml` prints only `n` (and, with
  `--check`, whether the result equals `SequentialAdd`'s).
- Digits are `U32` in `Array<U32>`, not `Word8`; every sum stays below 256, so
  the `Word8` arithmetic never wraps and the values are the same.
- `SeqBasis.scan`'s recursive scan of the block totals is its sequential path
  (5 totals here, under its grain).
- Size: `main.sml`'s default. The harness runs `bignum-add-opt` at
  `-n 500000000` instead.

Reference: C (`reference/c/main.c`, sequential, `cc -O2`, adding with
`SequentialAdd.sml`'s carry loop, which gives the same digits) takes 0.37 s.

## `bignum-add-opt`

The same addition as `bignum-add`, by `Add.add`, the hand-blocked version the
harness runs: the same inputs (`bignum-add/Bignum.sml`'s `generate`), the digits
cut into blocks of 10,000. The blocks fold their digit sums by
`copy (a, b) = if b = 127 then a else b` in parallel (`SeqBasis.tabulate 1`),
`SeqBasis.scan 5000` scans the 10,000 block carries (its blocked path: two
blocks folded in parallel, their totals scanned, both written in parallel), and
the blocks write their digits in parallel (`parfor 1`), digit i being
`((carry >> 7) + x(i) + y(i)) mod 128`. A last carry above 127 adds a top digit 1.
Prints `n`, as `main.sml` does.

Deviations: as `bignum-add` (added result length and `check` lines, `U32`
digits, the scan of the block totals sequential). Size: `main.sml`'s default of
100,000,000; the harness runs `-n 500000000`, whose three arrays (rounded up to
2^29 slots) do not fit the 6 GB this repository's runs allow.

Reference: C (`reference/c/main.c`, sequential, `cc -O2`, with
`SequentialAdd.sml`'s carry loop) takes 0.39 s.

## `primes`

Every prime up to n = 100,000,000 by `primes.sml`'s recursive parallel sieve:
`primes n` finds the primes up to `floor (sqrt n)` recursively, marks every flag
0 to n (`parfor`, grain 10,000), and, in parallel over those primes (`parfor 1`),
unmarks the multiples `2p, 3p, ..` of each prime p (`parfor`, grain 4096). Then
`SeqBasis.filter 4096` collects the marked numbers of 2 to n: blocks of 4096
count their marked flags in parallel (`tabulate 1`), `SeqBasis.scan 4096` gives
each block its offset (with 24,415 blocks, above its grain, it takes its blocked
path: block sums in parallel, a scan of the sums, each block scanned in
parallel), and the blocks write their primes in parallel (`parfor 1`). Prints
`number of primes` and `Util.summarizeArray 8` of the primes, as `primes.sml`
does.

`ForkJoin.parfor g (i, j)` is MaPLe's: a range of at most g elements is a
sequential loop, a longer one is split at its middle and both halves run in
parallel. The port writes it once, as a template over the state the lanes
share (one, two or three arrays, forked and joined together), as are the
other parallel loops of the `primes*` ports.

Deviations:
- The flags are `U32` (0 marked, 1 unmarked), not `Word8`: Bend has no byte
  array. The primes are `U32`.
- `Math.sqrt` is `F32.sqrt` of the `F32` nearest n (computed in double and
  rounded); for large n its floor can be one off the integer square root, and
  either bounds the sieving primes correctly. At n = 10^8 it is 10,000.
- As in MaPLe, the lanes of two primes can unmark the same flag (a number with
  both as factors); they write the same value. Bend's `@unsafe`
  `Array.fork` hands both lanes the same array, as MaPLe's shared array is.
- The scan of the block sums in `SeqBasis.scan`'s blocked path is sequential:
  for any `U32` n there are at most 4096 sums, under the scan's grain, which is
  where MaPLe's recursion would stop too.
- An added last line, `check`, a hash of every prime (`h = h * 31 + p`, in order).
- Parallel speedup is low (about 1.4x on 10 threads): the unmarking is
  dominated by the first primes (p = 2 alone writes 50 million flags), which
  the `parfor 1` over the primes puts in one corner of its fork tree; MaPLe's
  work stealing rebalances that, while Bend's scheduler hands every task to a
  core once. The one-thread time includes about 0.25 s of `Array.new` for the
  2^27 flags (MaPLe's `ForkJoin.alloc` does not initialize).

Size: the harness's `-N 100000000` (also `primes.sml`'s default).

Reference: C (`reference/c/main.c`, sequential, `cc -O2`, byte flags, the
filter as one counting pass and one writing pass, which gives the same array)
takes 0.44 s.

## `primes-simple-bool`

`primes` with `bool` flags (`true` marked) in place of `Word8` ones (`0w0`
marked); otherwise the same program, sieve, filter and output. In MaPLe the
two differ in the flag array's layout (a `bool` takes 4 bytes, a `Word8` one,
as the benchmark's README says); in Bend both are `U32` arrays, so this port
differs from `primes` only in the flag values (1 marked, 0 unmarked) and runs
in the same time.

Deviations: those of `primes`.

Size: `primes.sml`'s default, `-N 100000000` (the harness does not run this
program).

Reference: C (`reference/c/main.c`, sequential, `cc -O2`, `_Bool` flags)
takes 0.45 s.

## `palindrome`

The longest palindrome in the n = 1,000,000 characters `ababab...` (`main.sml`'s
`gen`), by `Pal.longest`. The string is tabulated in parallel (grain 5000).
`Pal.check` builds polynomial hashes modulo p = 1045678717 with base 500000000:
the powers of the base are a parallel `SeqBasis.scan 10000` by multiplication,
and the prefix hashes of the string and of its reverse two more by addition
(each scan: blocks of 10,000 summed in parallel, the 100 block sums scanned, the
blocks written in parallel). `H (i, j) = (P[j] - P[i]) * base^(n-i-1) mod p`, and
`str[i, j)` may be a palindrome when its forward and backward hashes agree. For
every centre i, `binarySearch` doubles and then bisects the half-length of the
longest odd palindrome around i (then, in a second pass, the longest even one),
each pass a parallel `SeqBasis.reduce 1000` keeping the longest (ties to the
later centre). The answer is checked by `verify`, a parallel reduce (grain
10,000) comparing its two halves. Prints the answer `(i, l)` and `main.sml`'s
`correct? yes`.

Deviations:
- The hashes are computed in 32-bit words: the values stay below p < 2^30, and a
  product modulo p goes through Bend's 48-bit `Nat` with the second factor
  split in 16-bit halves (`(a * b_hi mod p) * 2^16 + a * b_lo`, then mod p),
  which gives the `Int64` results. `P[j] - P[i]` is taken modulo p before the
  product (SML's `mod` of a negative value is non-negative, so the result is the
  same).
- The answer is printed as `result (i, l)`; `main.sml` prints only its
  correctness line and timings.
- `getMax`'s `(i, binarySearch ...)` and `checkOdd`/`checkEven` are one search
  with a flag for odd or even.

Reference: C (`reference/c/main.c`, sequential, `cc -O2`, the same hashes in
`int64_t`) takes 0.36 s.

## `wc`

Counts the lines, words and characters of a text of n = 100,000,000 characters
with `MkWC(DelayedSeq).wc`. The text is `main.sml`'s own, the one it makes when
no `-infile` is given: character i is `hash(i) mod 255`, tabulated in parallel
(`ArraySequence.tabulate`, grain 5000). Position i maps to the pair (1 if it is a
newline, 1 if a word starts there: i is 0 or follows a space, tab or newline, and
is not one), and the pairs are summed in one parallel reduce (`DelayedSeq.reduce`
of a delayed `tabulate` is `SeqBasis.reduce 5000`: blocks of 5000 folded left
from (0, 0), combined up a fork tree that splits at the middle block). Prints
`lines`, `words` and `chars`, as `main.sml` does.

Deviations:
- `Util.hash32` for `Util.hash` (64-bit on MaPLe), so the text is not MaPLe's;
  characters are `U32` codes.
- `main.sml`'s `correct?` line (`checker for wc not implemented yet`) is not
  printed.
- Size: `main.sml`'s default (the harness runs `wc-opt`, below, on a file).

Reference: C (`reference/c/main.c`, sequential, `cc -O2`) takes 0.26 s.

## `wc-opt`

The same count as `wc`, by `WC.wc`, which calls `SeqBasis.reduce 5000` directly
instead of reducing a delayed `tabulate`; the work and the fork tree are the
same. The same generated text of 100,000,000 characters.

Deviations: as `wc`. The harness reads `rmat-10M-symm`, PBBS's R-MAT graph of
10 million vertices in its text format, as the input; this port counts
`main.sml`'s generated text, at its default size.

Reference: C (`reference/c/main.c`, the same as `wc`'s) takes 0.26 s.
