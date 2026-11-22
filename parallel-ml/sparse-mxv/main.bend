# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/sparse-mxv/main.sml
# and MkMXV.sml (with DelayedSeq, as main.sml builds it), with MPLLang/mpllib @
# 06b8a55d60, lib/github.com/mpllang/mpllib/DelayedSeq.sml, ArraySequence.sml and
# SeqBasis.sml; deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# sparse-mxv: a sparse matrix of n / 100 rows of 100 entries times a vector of
# ones, n = 200,000,000 times the number of command-line words. Entry j of row
# i is (hash (100 i + j) mod rows, 1.0); the rows are tabulated in parallel
# (grain 5000), each row sequentially. MkMXV(DelayedSeq).sparseMxV maps rowSum
# over the rows and forces the result: DelayedSeq.toArraySeq writes it in
# parallel over blocks of 5000 rows (parfor 1); rowSum folds the row's
# vec[col] * value from 0.0 (a reduce of 100 elements, under its grain of
# 5000). main.sml prints nothing but its timings; the port runs its -check,
# a parallel reduce (grain 5000) of whether every row sums to 100, and prints
# "correct? yes".
#
# The matrix is two flat arrays (the column and the value of every entry, row
# i at [100 i, 100 i + 100)). The arrays are shared between the sides of every
# fork with Base's @unsafe Array.fork and Array.join: the matrix and the vector
# are read only, and each side writes only its own rows of the result.

import Base

def depth(+n: U32) -> Nat:
  1n+U32.log2((U32.max(n, 2) - 1 : U32))

# mpllib's Util.hash32, for Util.hash (hash64 on MaPLe's 64-bit int).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

# The matrix (column and value of every entry, row i at [100 i, 100 i + 100)),
# the vector and the result, forked and joined together
type St is Type:
  St{c: Array<U32>, v: Array<F32>, x: Array<F32>, r: Array<F32>}

def fork.go(fc: Array<U32> & Array<U32>, fv: Array<F32> & Array<F32>, fx: Array<F32> & Array<F32>, fr: Array<F32> & Array<F32>) -> St & St:
  (c0, c1) = fc
  (v0, v1) = fv
  (x0, x1) = fx
  (r0, r1) = fr
  (St{c0, v0, x0, r0}, St{c1, v1, x1, r1})

@unsafe
def fork(t: St) -> St & St:
  St{c, v, x, r} = t
  fork.go(Array.fork(U32, c), Array.fork(F32, v), Array.fork(F32, x), Array.fork(F32, r))

@unsafe
def join(l: St, r: St) -> St:
  St{c0, v0, x0, r0} = l
  St{c1, v1, x1, r1} = r
  St{Array.join(U32, c0, c1), Array.join(F32, v0, v1), Array.join(F32, x0, x1), Array.join(F32, r0, r1)}

# Loops
# -----

# loop (i, i + k) body, sequentially, threading the state s
def loop(~S: Type, ~E: Data, ~body: @+e:E -> @+i:U32 -> S -> S, +k: Nat, +e: E, +i: U32, s: S) -> S:
  match k:
    case 0n:
      s
    case 1n+p:
      loop(~S, ~E, ~body, p, e, (i + 1 : U32), body(e, i, s))

# both halves of a fork, in parallel
def par(~S: Type, ~join: S -> S -> S, f: S & S, x: S -> S, y: S -> S) -> S:
  (s0, s1) = f
  l r = x(s0) y(s1)
  join(l, r)

# ForkJoin.parfor g (i, j): ranges of at most g run leaf (i, j); bigger ones
# split at the middle, both halves in parallel
@unsafe
def pfor(~S: Type, ~E: Data, ~leaf: @+e:E -> @+i:U32 -> @+j:U32 -> S -> S, ~fork: S -> S & S, ~join: S -> S -> S, small: Bool, +g: U32, +e: E, +i: U32, +j: U32, s: S) -> S:
  match small:
    case True{}:
      leaf(e, i, j, s)
    case False{}:
      +mid = (i + (j - i) / 2 : U32)
      par(~S, ~join, fork(s), s0 => pfor(~S, ~E, ~leaf, ~fork, ~join, U32.is_le((mid - i : U32), g), g, e, i, mid, s0), s1 => pfor(~S, ~E, ~leaf, ~fork, ~join, U32.is_le((j - mid : U32), g), g, e, mid, j, s1))

# The input
# ---------

# vec = Seq.tabulate (fn i => 1.0) numRows (grain 5000)
def vec.body(+e: U32, +i: U32, t: St) -> St:
  St{c, v, x, r} = t
  St{c, v, Array.set(F32, x, i, 1.0), r}

def vec.leaf(+e: U32, +i: U32, +j: U32, t: St) -> St:
  loop(~St, ~U32, ~vec.body, U32.to_nat((j - i : U32)), e, i, t)

# gen i j = (hash (i * rowLen + j) mod numRows, 1.0), at k = 100 i + j
def gen.body(+rows: U32, +k: U32, t: St) -> St:
  St{c, v, x, r} = t
  St{c[k] <- (hash(k) % rows : U32), Array.set(F32, v, k, 1.0), x, r}

# row i: Seq.tabulate (gen i) rowLen, sequential (100 is under the grain)
def mat.body(+rows: U32, +i: U32, t: St) -> St:
  loop(~St, ~U32, ~gen.body, 100n, rows, (100 * i : U32), t)

def mat.leaf(+rows: U32, +i: U32, +j: U32, t: St) -> St:
  loop(~St, ~U32, ~mat.body, U32.to_nat((j - i : U32)), rows, i, t)

# rowSum: foldl op+ 0.0 over the row of f (i, x) = vec[i] * x
# -----------------------------------------------------------

type Acc is Type:
  Acc{t: St, s: F32}

@unsafe
def row.x(+k: Nat, +j: U32, +s: F32, +x: F32, c: Array<U32>, v: Array<F32>, r: Array<F32>, q: Array<F32> & F32) -> Acc:
  (xs, +y) = q
  row(k, (j + 1 : U32), (s + y * x : F32), St{c, v, xs, r})

def row.v(+k: Nat, +j: U32, +s: F32, +i: U32, c: Array<U32>, xs: Array<F32>, r: Array<F32>, q: Array<F32> & F32) -> Acc:
  (v, +x) = q
  row.x(k, j, s, x, c, v, r, Array.get(F32, xs, i))

def row.c(+k: Nat, +j: U32, +s: F32, v: Array<F32>, xs: Array<F32>, r: Array<F32>, q: Array<U32> & U32) -> Acc:
  (c, +i) = q
  row.v(k, j, s, i, c, xs, r, Array.get(F32, v, j))

@unsafe
def row(+k: Nat, +j: U32, +s: F32, t: St) -> Acc:
  match k:
    case 0n:
      Acc{t, s}
    case 1n+p:
      St{c, v, xs, r} = t
      row.c(p, j, s, v, xs, r, c[j])

def row.put(+i: U32, a: Acc) -> St:
  Acc{t, +s} = a
  St{c, v, x, r} = t
  St{c, v, x, Array.set(F32, r, i, s)}

# result[i] = rowSum (nth mat i)
@unsafe
def mxv.body(+e: U32, +i: U32, t: St) -> St:
  row.put(i, row(100n, (100 * i : U32), 0.0, t))

# The check (main.sml's -check): DelayedSeq.reduce andalso true over the
# rows of closeEnough (result[i], 100.0), SeqBasis.reduce 5000
# ----------------------------------------------------------------------

def close(+a: F32) -> Bool:
  F32.is_lt(F32.abs((a - 100.0 : F32)), 0.000001)

@unsafe
def chk.put(+k: Nat, +i: U32, +acc: Bool, q: Array<F32> & F32) -> Bool:
  (r, +x) = q
  chk.fold(k, (i + 1 : U32), (acc && close(x)), r)

@unsafe
def chk.fold(+k: Nat, +i: U32, +acc: Bool, r: Array<F32>) -> Bool:
  match k:
    case 0n:
      acc
    case 1n+p:
      chk.put(p, i, acc, Array.get(F32, r, i))

@unsafe
def chk.fork(+i: U32, +mid: U32, +j: U32, +m: U32, f: Array<F32> & Array<F32>) -> Bool:
  (r0, r1) = f
  x y = chk(i, mid, m, r0) chk(mid, j, m, r1)
  x && y

@unsafe
def chk.at(one: Bool, +i: U32, +j: U32, +m: U32, r: Array<F32>) -> Bool:
  match one:
    case True{}:
      chk.fold(U32.to_nat((U32.min(((i + 1) * 5000 : U32), m) - i * 5000 : U32)), (i * 5000 : U32), True{}, r)
    case False{}:
      chk.fork(i, (i + (j - i) / 2 : U32), j, m, Array.fork(F32, r))

@unsafe
def chk(+i: U32, +j: U32, +m: U32, r: Array<F32>) -> Bool:
  chk.at(U32.is_eq((j - i : U32), 1), i, j, m, r)

@unsafe
def check.at(small: Bool, +m: U32, r: Array<F32>) -> Bool:
  match small:
    case True{}:
      chk.fold(U32.to_nat(m), 0, True{}, r)
    case False{}:
      chk(0, (1 + (m - 1) / 5000 : U32), m, r)

def yes(b: Bool) -> String:
  match b:
    case True{}:
      "yes"
    case False{}:
      "no"

@unsafe
def report(+rows: U32, t: St) -> String:
  St{c, v, x, r} = t
  "correct? " ++ yes(check.at(U32.is_le(rows, 5000), rows, r))

@unsafe
def input(+n: U32, +rows: U32) -> St:
  pfor(~St, ~U32, ~mat.leaf, ~fork, ~join, U32.is_le(rows, 5000), 5000, rows, 0, rows, pfor(~St, ~U32, ~vec.leaf, ~fork, ~join, U32.is_le(rows, 5000), 5000, 0, 0, rows, St{Array.new(U32, depth(n), 0), Array.new(F32, depth(n), 0.0), Array.new(F32, depth(rows), 0.0), Array.new(F32, depth(rows), 0.0)}))

# MkMXV(DelayedSeq).sparseMxV: Seq.toArraySeq (Seq.map rowSum mat)
# ----------------------------------------------------------------

# DelayedSeq's block b: rows [5000 b, min (5000 (b + 1), rows))
@unsafe
def mxv.blk(+rows: U32, +b: U32, t: St) -> St:
  +lo = (b * 5000 : U32)
  loop(~St, ~U32, ~mxv.body, U32.to_nat((U32.min((lo + 5000 : U32), rows) - lo : U32)), rows, lo, t)

@unsafe
def mxv.leaf(+rows: U32, +i: U32, +j: U32, t: St) -> St:
  loop(~St, ~U32, ~mxv.blk, U32.to_nat((j - i : U32)), rows, i, t)

# DelayedSeq.reify: parfor 1 (0, numBlocks rows)
@unsafe
def mxv(+rows: U32, t: St) -> St:
  +nb = (1 + (rows - 1) / 5000 : U32)
  pfor(~St, ~U32, ~mxv.leaf, ~fork, ~join, U32.is_le(nb, 1), 1, rows, 0, nb, t)

@unsafe
def run(+n: U32) -> String:
  +rows = (n / 100 : U32)
  report(rows, mxv(rows, input(n, rows)))

@unsafe
def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(200000000n, List.length(&1, String, args)))))
