# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/linearrec-opt/main.sml
# and LinearRec.sml, with MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/
# ArraySequence.sml and SeqBasis.sml (scan); deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# linearrec-opt: the linear recurrence y_i = y_(i-1) x_i + b_i over n pairs
# (x_i, b_i) = (1.0, 1.0), n = 100,000,000 times the number of command-line
# words, by LinearRec.scanMap 5000 combine id (0, n) (nth s) #2 with combine
# ((x1, y1), (x2, y2)) = (x1 x2, y1 x2 + y2): the input is tabulated in
# parallel (grain 5000); the pairs are cut into blocks of 5000, folded in
# parallel (tabulate 1); the block sums are scanned with SeqBasis.scan 5000
# (above 5000 blocks: block sums of 5000 in parallel, their scan, each block
# scanned in parallel); and every block writes #2 of its exclusive prefixes in
# parallel (parfor 1) into an array of n + 1, whose last slot is the total;
# the result drops slot 0. Prints n and the last element, then an added check:
# a hash of every element.
#
# A pair array is one F32 array, pair i at 2i and 2i + 1 (MLton flattens the
# tuples of an array the same way). The arrays are shared between the sides
# of every fork with Base's @unsafe Array.fork and Array.join; each side writes
# only its own slots.

import Base

def depth(+n: U32) -> Nat:
  1n+U32.log2((U32.max(n, 2) - 1 : U32))

# Two and three arrays, forked and joined together
# ------------------------------------------------

type Two is Type:
  Two{a: Array<F32>, b: Array<F32>}

type Three is Type:
  Three{a: Array<F32>, b: Array<F32>, c: Array<F32>}

@unsafe
def fork1(a: Array<F32>) -> Array<F32> & Array<F32>:
  Array.fork(F32, a)

@unsafe
def join1(a: Array<F32>, b: Array<F32>) -> Array<F32>:
  Array.join(F32, a, b)

def fork2.go(fa: Array<F32> & Array<F32>, fb: Array<F32> & Array<F32>) -> Two & Two:
  (a0, a1) = fa
  (b0, b1) = fb
  (Two{a0, b0}, Two{a1, b1})

@unsafe
def fork2(t: Two) -> Two & Two:
  Two{a, b} = t
  fork2.go(Array.fork(F32, a), Array.fork(F32, b))

@unsafe
def join2(l: Two, r: Two) -> Two:
  Two{la, lb} = l
  Two{ra, rb} = r
  Two{Array.join(F32, la, ra), Array.join(F32, lb, rb)}

def fork3.go(fa: Array<F32> & Array<F32>, fb: Array<F32> & Array<F32>, fc: Array<F32> & Array<F32>) -> Three & Three:
  (a0, a1) = fa
  (b0, b1) = fb
  (c0, c1) = fc
  (Three{a0, b0, c0}, Three{a1, b1, c1})

@unsafe
def fork3(t: Three) -> Three & Three:
  Three{a, b, c} = t
  fork3.go(Array.fork(F32, a), Array.fork(F32, b), Array.fork(F32, c))

@unsafe
def join3(l: Three, r: Three) -> Three:
  Three{la, lb, lc} = l
  Three{ra, rb, rc} = r
  Three{Array.join(F32, la, ra), Array.join(F32, lb, rb), Array.join(F32, lc, rc)}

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

# Pairs of reals, stored flat: element i of a pair array is at 2i and 2i + 1
# ---------------------------------------------------------------------------

type P is Data:
  P{x: F32, y: F32}

# combine ((x1, y1), (x2, y2)) = (x1 * x2, y1 * x2 + y2)
def comb(p: P, q: P) -> P:
  match p q:
    case P{+x1, +y1} P{+x2, +y2}:
      P{(x1 * x2 : F32), (y1 * x2 + y2 : F32)}

def id() -> P:
  P{1.0, 0.0}

type AP is Type:
  AP{a: Array<F32>, p: P}

def get2.y(+x: F32, r: Array<F32> & F32) -> AP:
  (a, +y) = r
  AP{a, P{x, y}}

def get2.x(+i: U32, r: Array<F32> & F32) -> AP:
  (a, +x) = r
  get2.y(x, Array.get(F32, a, (2 * i + 1 : U32)))

def get2(a: Array<F32>, +i: U32) -> AP:
  get2.x(i, Array.get(F32, a, (2 * i : U32)))

def set2(a: Array<F32>, +i: U32, p: P) -> Array<F32>:
  P{+x, +y} = p
  Array.set(F32, Array.set(F32, a, (2 * i : U32), x), (2 * i + 1 : U32), y)

# SeqBasis.foldl combine acc (i, i + k) (nth a)
@unsafe
def fold.s(+k: Nat, +i: U32, +acc: P, r: AP) -> AP:
  AP{a, +p} = r
  fold(k, (i + 1 : U32), comb(acc, p), a)

@unsafe
def fold(+k: Nat, +i: U32, +acc: P, a: Array<F32>) -> AP:
  match k:
    case 0n:
      AP{a, acc}
    case 1n+q:
      fold.s(q, i, acc, get2(a, i))

# Block sums: SeqBasis.tabulate 1 (0, m) (fn b => foldl combine id (block b))
# of the blocks of k of the n pairs of xs, into ss
type KN is Data:
  KN{k: U32, n: U32}

def blk.len(+e: KN, +b: U32) -> U32:
  KN{+k, +n} = e
  (U32.min(((b + 1) * k : U32), n) - b * k : U32)

def blk.lo(+e: KN, +b: U32) -> U32:
  KN{+k, +n} = e
  (b * k : U32)

def sums.put(+b: U32, ss: Array<F32>, r: AP) -> Two:
  AP{xs, +p} = r
  Two{xs, set2(ss, b, p)}

@unsafe
def sums.body(+e: KN, +b: U32, t: Two) -> Two:
  Two{xs, ss} = t
  sums.put(b, ss, fold(U32.to_nat(blk.len(e, b)), blk.lo(e, b), id(), xs))

@unsafe
def sums.leaf(+e: KN, +i: U32, +j: U32, t: Two) -> Two:
  loop(~Two, ~KN, ~sums.body, U32.to_nat((j - i : U32)), e, i, t)

@unsafe
def sums(+k: U32, +n: U32, +m: U32, xs: Array<F32>) -> Two:
  pfor(~Two, ~KN, ~sums.leaf, ~fork2, ~join2, U32.is_le(m, 1), 1, KN{k, n}, 0, m, Two{xs, Array.new(F32, depth((2 * m : U32)), 0.0)})

# A block's scan from acc: for each j, write, then acc = combine (acc, xs[j]).
# The write is, by mode: 0, the pair acc at j (an exclusive scan); 1, the
# second of combine (acc, xs[j]) at j (inclusive, map #2); 2, the second of
# acc at j (exclusive, map #2).
type W is Type:
  W{xs: Array<F32>, out: Array<F32>, acc: P}

def put.at(c: Cmp, +j: U32, +acc: P, +nx: P, out: Array<F32>) -> Array<F32>:
  match c:
    case LT{}:
      set2(out, j, acc)
    case EQ{}:
      P{_, +y} = nx
      Array.set(F32, out, j, y)
    case GT{}:
      P{_, +y} = acc
      Array.set(F32, out, j, y)

@unsafe
def bump.s(+k: Nat, +mode: U32, +j: U32, +acc: P, out: Array<F32>, r: AP) -> W:
  AP{xs, +x} = r
  +nx = comb(acc, x)
  bump(k, mode, (j + 1 : U32), nx, xs, put.at(U32.cmp(mode, 1), j, acc, nx, out))

@unsafe
def bump(+k: Nat, +mode: U32, +j: U32, +acc: P, xs: Array<F32>, out: Array<F32>) -> W:
  match k:
    case 0n:
      W{xs, out, acc}
    case 1n+q:
      bump.s(q, mode, j, acc, out, get2(xs, j))

type KNM is Data:
  KNM{k: U32, n: U32, mode: U32}

def w.fin(ps: Array<F32>, w: W) -> Three:
  W{xs, out, _} = w
  Three{xs, ps, out}

@unsafe
def w.go(+e: KNM, +b: U32, xs: Array<F32>, out: Array<F32>, r: AP) -> Three:
  KNM{+k, +n, +mode} = e
  AP{ps, +acc} = r
  w.fin(ps, bump(U32.to_nat(blk.len(KN{k, n}, b)), mode, blk.lo(KN{k, n}, b), acc, xs, out))

@unsafe
def w.body(+e: KNM, +b: U32, t: Three) -> Three:
  Three{xs, ps, out} = t
  w.go(e, b, xs, out, get2(ps, b))

@unsafe
def w.leaf(+e: KNM, +i: U32, +j: U32, t: Three) -> Three:
  loop(~Three, ~KNM, ~w.body, U32.to_nat((j - i : U32)), e, i, t)

# parfor 1 (0, m) over the blocks of k of xs, block b scanning from ps[b] into out
@unsafe
def writes(+k: U32, +n: U32, +mode: U32, +m: U32, t: Three) -> Three:
  pfor(~Three, ~KNM, ~w.leaf, ~fork3, ~join3, U32.is_le(m, 1), 1, KNM{k, n, mode}, 0, m, t)

# SeqBasis.scan 5000 combine id (0, m) (nth ss): (ss, ps), ps of m + 1 pairs
# ---------------------------------------------------------------------------

def scan.seq(w: W, +m: U32) -> Two:
  W{ss, ps, +acc} = w
  Two{ss, set2(ps, m, acc)}

def scan.end(+m: U32, +m2: U32, t: Three, r: AP) -> Two:
  Three{ss, _, ps} = t
  AP{p2, +tot} = r
  Two{ss, set2(ps, m, tot)}

def scan.fin(+m: U32, +m2: U32, t: Three) -> Two:
  Three{ss, p2, ps} = t
  scan.end(m, m2, Three{ss, Array.new(F32, 0n, 0.0), ps}, get2(p2, m2))

@unsafe
def scan.parts(+m: U32, +m2: U32, ss: Array<F32>, t: Two) -> Two:
  Two{s2, p2} = t
  scan.fin(m, m2, writes(5000, m, 0, m2, Three{ss, p2, Array.new(F32, depth((2 * m + 2 : U32)), 0.0)}))

@unsafe
def scan.sums(+m: U32, +m2: U32, t: Two) -> Two:
  Two{ss, s2} = t
  scan.parts(m, m2, ss, scan(m2, s2))

@unsafe
def scan.at(small: Bool, +m: U32, ss: Array<F32>) -> Two:
  match small:
    case True{}:
      scan.seq(bump(U32.to_nat(m), 0, 0, id(), ss, Array.new(F32, depth((2 * m + 2 : U32)), 0.0)), m)
    case False{}:
      +m2 = (1 + (m - 1) / 5000 : U32)
      scan.sums(m, m2, sums(5000, m, m2, ss))

@unsafe
def scan(+m: U32, ss: Array<F32>) -> Two:
  scan.at(U32.is_le(m, 5000), m, ss)

# The input: ArraySequence.tabulate (fn i => (1.0, 1.0)) n, grain 5000
# --------------------------------------------------------------------

def ones.body(+e: U32, +i: U32, a: Array<F32>) -> Array<F32>:
  set2(a, i, P{1.0, 1.0})

def ones.leaf(+e: U32, +i: U32, +j: U32, a: Array<F32>) -> Array<F32>:
  loop(~Array<F32>, ~U32, ~ones.body, U32.to_nat((j - i : U32)), e, i, a)

@unsafe
def input(+n: U32) -> Array<F32>:
  pfor(~Array<F32>, ~U32, ~ones.leaf, ~fork1, ~join1, U32.is_le(n, 5000), 5000, 0, 0, n, Array.new(F32, depth((2 * n : U32)), 0.0))

# check: h = h * 31 + bits (x) over a[i, i + k)
@unsafe
def hash.step(+k: Nat, +i: U32, +h: U32, r: Array<F32> & F32) -> Array<F32> & U32:
  (a, +x) = r
  hash.go(k, (i + 1 : U32), (h * 31 + F32.bits(x) : U32), a)

@unsafe
def hash.go(+k: Nat, +i: U32, +h: U32, a: Array<F32>) -> Array<F32> & U32:
  match k:
    case 0n:
      (a, h)
    case 1n+p:
      hash.step(p, i, h, Array.get(F32, a, i))

# LinearRec.linearRec: Seq.drop (scanMap 5000 combine id (0, n) (nth s) #2) 1
# --------------------------------------------------------------------------

def last.go(+h: U32, r: Array<F32> & F32) -> String:
  (out, +x) = r
  "result " ++ F32.show(x) ++ "\ncheck " ++ U32.show(h)

@unsafe
def last(+n: U32, r: Array<F32> & U32) -> String:
  (out, +h) = r
  last.go(h, Array.get(F32, out, n))

def rec.tot(+n: U32, out: Array<F32>, r: AP) -> Array<F32>:
  AP{ps, +p} = r
  P{_, +y} = p
  Array.set(F32, out, n, y)

@unsafe
def rec.out(+n: U32, +m: U32, t: Three) -> String:
  Three{xs, ps, out} = t
  last(n, hash.go(U32.to_nat(n), 1, 0, rec.tot(n, out, get2(ps, m))))

@unsafe
def rec.scan(+n: U32, +m: U32, xs: Array<F32>, t: Two) -> String:
  Two{ss, ps} = t
  rec.out(n, m, writes(5000, n, 2, m, Three{xs, ps, Array.new(F32, depth((n + 1 : U32)), 0.0)}))

@unsafe
def rec.sums(+n: U32, +m: U32, t: Two) -> String:
  Two{xs, ss} = t
  rec.scan(n, m, xs, scan(m, ss))

@unsafe
def run(+n: U32) -> String:
  +m = (1 + (n - 1) / 5000 : U32)
  "n " ++ U32.show(n) ++ "\n" ++ rec.sums(n, m, sums(5000, n, m, input(n)))

@unsafe
def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(100000000n, List.length(&1, String, args)))))
