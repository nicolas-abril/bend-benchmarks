# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/bignum-add-opt/main.sml
# and Add.sml, with mpl/bench/bignum-add/Bignum.sml and MPLLang/mpllib @ 06b8a55d60,
# lib/github.com/mpllang/mpllib/SeqBasis.sml (tabulate, scan) and Util.sml
# (hash32_2); deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# bignum-add-opt: adds two bignums of n radix-128 digits, n = 100,000,000 times
# the number of command-line words, with Add.add, the hand-blocked version of
# bignum-add. Bignum.generate tabulates each input in parallel (grain 5000):
# digit i is hash32_2(seed + i) mod 128, the top one 1 + hash32_2(seed + i) mod
# 127, with seeds 15210 and 15210 + n. The digits are cut into blocks of 10000:
# the blocks fold their digit sums by copy(a, b) = if b = 127 then a else b in
# parallel (tabulate 1), SeqBasis.scan 5000 scans the block carries (blocked
# and parallel above 5000 blocks), and the blocks write their digits in
# parallel (parfor 1), digit i being ((carry >> 7) + x(i) + y(i)) mod 128. A last
# carry above 127 adds a top digit 1. Prints n, the result's length and a
# checksum of its digits.
#
# The arrays are shared between the sides of every fork with Base's @unsafe
# Array.fork and Array.join; each side writes only its own slots.

import Base

# Fork-join kit
# -------------

def depth(+n: U32) -> Nat:
  1n+U32.log2((n - 1 : U32))

# k(a, b) of a pair (a, b)
def pair.go(-A: Type, -B: Type, -R: Type, p: A & B, k: A -> B -> R) -> R:
  (a, b) = p
  k(a, b)

# ForkJoin.parfor g (i, j): halves down to ranges of at most g; body(e, lo, hi)
# runs one range; small says whether (i, j) is one
@unsafe
def pfor.go(~T: Type, ~E: Data, ~split: T -> T & T, ~join: T -> T -> T, ~body: @+e:E -> @+lo:U32 -> @+hi:U32 -> T -> T, small: Bool, +e: E, +g: U32, +i: U32, +j: U32, s: T) -> T:
  match small:
    case True{}:
      body(e, i, j, s)
    case False{}:
      +mid = (i + U32.shr((j - i : U32)) : U32)
      +sl = U32.is_le((mid - i : U32), g)
      +sr = U32.is_le((j - mid : U32), g)
      pair.go(T, T, T, split(s), a => b => (
        l r = pfor.go(T, E, split, join, body, sl, e, g, i, mid, a) pfor.go(T, E, split, join, body, sr, e, g, mid, j, b)
        join(l, r)))

# SeqBasis.reduce's block tree over blocks [i, j), j > i: leaf(e, b) folds block
# b; one says whether j - i is 1
@unsafe
def pred.go(~T: Type, ~E: Data, ~R: Type, ~split: T -> T & T, ~leaf: @+e:E -> @+b:U32 -> T -> R, ~comb: R -> R -> R, one: Bool, +e: E, +i: U32, +j: U32, s: T) -> R:
  match one:
    case True{}:
      leaf(e, i, s)
    case False{}:
      +mid = (i + U32.shr((j - i : U32)) : U32)
      +ol = U32.is_eq((mid - i : U32), 1)
      +or = U32.is_eq((j - mid : U32), 1)
      pair.go(T, T, R, split(s), a => b => (
        l r = pred.go(T, E, R, split, leaf, comb, ol, e, i, mid, a) pred.go(T, E, R, split, leaf, comb, or, e, mid, j, b)
        comb(l, r)))

@unsafe
def pfor(~T: Type, ~E: Data, ~split: T -> T & T, ~join: T -> T -> T, ~body: @+e:E -> @+lo:U32 -> @+hi:U32 -> T -> T, +e: E, +g: U32, +i: U32, +j: U32, s: T) -> T:
  pfor.go(~T, ~E, ~split, ~join, ~body, U32.is_le((j - i : U32), g), e, g, i, j, s)

@unsafe
def pred(~T: Type, ~E: Data, ~R: Type, ~split: T -> T & T, ~leaf: @+e:E -> @+b:U32 -> T -> R, ~comb: R -> R -> R, +e: E, +i: U32, +j: U32, s: T) -> R:
  pred.go(~T, ~E, ~R, ~split, ~leaf, ~comb, U32.is_eq((j - i : U32), 1), e, i, j, s)

# Shared arrays
# -------------

def a.split(a: Array<U32>) -> Array<U32> & Array<U32>:
  Array.fork(U32, a)

def a.join(a: Array<U32>, b: Array<U32>) -> Array<U32>:
  Array.join(U32, a, b)

# x, y: the inputs (read only), o: the array written
type Q is Type:
  Q{x: Array<U32>, y: Array<U32>, o: Array<U32>}

def q.mk(fx: Array<U32> & Array<U32>, fy: Array<U32> & Array<U32>, fo: Array<U32> & Array<U32>) -> Q & Q:
  (x0, x1) = fx
  (y0, y1) = fy
  (o0, o1) = fo
  (Q{x0, y0, o0}, Q{x1, y1, o1})

def q.split(q: Q) -> Q & Q:
  Q{x, y, o} = q
  q.mk(Array.fork(U32, x), Array.fork(U32, y), Array.fork(U32, o))

def q.join(l: Q, r: Q) -> Q:
  Q{x0, y0, o0} = l
  Q{x1, y1, o1} = r
  Q{Array.join(U32, x0, x1), Array.join(U32, y0, y1), Array.join(U32, o0, o1)}

# x, y, the block carries p (read only), and the result r
type Q4 is Type:
  Q4{x: Array<U32>, y: Array<U32>, p: Array<U32>, r: Array<U32>}

def q4.mk(fx: Array<U32> & Array<U32>, fy: Array<U32> & Array<U32>, fp: Array<U32> & Array<U32>, fr: Array<U32> & Array<U32>) -> Q4 & Q4:
  (x0, x1) = fx
  (y0, y1) = fy
  (p0, p1) = fp
  (r0, r1) = fr
  (Q4{x0, y0, p0, r0}, Q4{x1, y1, p1, r1})

def q4.split(q: Q4) -> Q4 & Q4:
  Q4{x, y, p, r} = q
  q4.mk(Array.fork(U32, x), Array.fork(U32, y), Array.fork(U32, p), Array.fork(U32, r))

def q4.join(l: Q4, r: Q4) -> Q4:
  Q4{x0, y0, p0, r0} = l
  Q4{x1, y1, p1, r1} = r
  Q4{Array.join(U32, x0, x1), Array.join(U32, y0, y1), Array.join(U32, p0, p1), Array.join(U32, r0, r1)}

# Bignum.generate
# ---------------

# Util.hash32_2
def hash2(+a: U32) -> U32:
  +z0 = (a + 1831565813 : U32)
  +z1 = ((z0 .^. U32.shrn(z0, 15n)) * (z0 .|. 1) : U32)
  +z2 = (z1 .^. (z1 + (z1 .^. U32.shrn(z1, 7n)) * (z1 .|. 61)) : U32)
  (z2 .^. U32.shrn(z2, 14n) : U32)

def digit.at(top: Bool, +h: U32) -> U32:
  match top:
    case False{}:
      U32.and(h, 127)
    case True{}:
      U32.and((1 + h % 127 : U32), 127)

# genByte, or genNonZeroByte for the top digit
def digit(+seed: U32, +n: U32, +i: U32) -> U32:
  digit.at(U32.is_eq(i, (n - 1 : U32)), hash2((seed + i : U32)))

type G is Data:
  G{seed: U32, n: U32}

def gen.loop(+k: Nat, +seed: U32, +n: U32, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      gen.loop(p, seed, n, (i + 1 : U32), a[i] <- digit(seed, n, i))

def gen.body(+g: G, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  match g:
    case G{+seed, +n}:
      gen.loop(U32.to_nat((hi - lo : U32)), seed, n, lo, a)

# Seq.tabulate (SeqBasis.tabulate 5000)
@unsafe
def generate(+n: U32, +seed: U32) -> Array<U32>:
  pfor(~Array<U32>, ~G, ~a.split, ~a.join, ~gen.body, G{seed, n}, 5000, 0, n, Array.new(U32, depth(n), 0))

# The digit sums
# --------------

type V is Type:
  V{x: Array<U32>, y: Array<U32>, v: U32}

def sum.y(+a: U32, x: Array<U32>, r: Array<U32> & U32) -> V:
  (y, +b) = r
  V{x, y, (a + b : U32)}

def sum.x(+i: U32, y: Array<U32>, r: Array<U32> & U32) -> V:
  (x, +a) = r
  sum.y(a, x, y[i])

def sum.at(lt: Bool, +i: U32, x: Array<U32>, y: Array<U32>) -> V:
  match lt:
    case True{}:
      sum.x(i, y, x[i])
    case False{}:
      V{x, y, 0}

# s(i) = nth' x i + nth' y i, for i in [0, n]
def sum(+i: U32, +n: U32, x: Array<U32>, y: Array<U32>) -> V:
  sum.at(U32.is_lt(i, n), i, x, y)

def copy.at(b127: Bool, +a: U32, +b: U32) -> U32:
  match b127:
    case True{}:
      a
    case False{}:
      b

def copy(+a: U32, +b: U32) -> U32:
  copy.at(U32.is_eq(b, 127), a, b)

def blk.end(+b: U32, +m: U32) -> U32:
  U32.min(((b + 1) * 5000 : U32), m)

def blk10.end(+b: U32, +n: U32) -> U32:
  U32.min(((b + 1) * 10000 : U32), n)

# Block carries: SeqBasis.tabulate 1 (0, numBlocks)
# -------------------------------------------------

@unsafe
def bsum.step(+k: Nat, +i: U32, +n: U32, +c: U32, o: Array<U32>, s: V) -> Q & U32:
  V{x, y, +v} = s
  bsum.loop(k, (i + 1 : U32), n, copy(c, v), Q{x, y, o})

def bsum.loop(+k: Nat, +i: U32, +n: U32, +c: U32, q: Q) -> Q & U32:
  match k:
    case 0n:
      (q, c)
    case 1n+p:
      Q{x, y, o} = q
      bsum.step(p, i, n, c, o, sum(i, n, x, y))

def bsum.put(+b: U32, r: Q & U32) -> Q:
  (q, +c) = r
  Q{x, y, o} = q
  Q{x, y, o[b] <- c}

# block b of 10000 digits: its carry into o[b]
def bsum.body(+n: U32, +b: U32, +hi: U32, q: Q) -> Q:
  +lo = (b * 10000 : U32)
  bsum.put(b, bsum.loop(U32.to_nat((blk10.end(b, n) - lo : U32)), lo, n, 0, q))

# SeqBasis.scan 5000 copy 0 (0, numBlocks) over the block carries
# ----------------------------------------------------------

@unsafe
def scan.put(+k: Nat, +j: U32, +c: U32, os: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (cs, +x) = r
  scan.seq(k, (j + 1 : U32), copy(c, x), cs, os[j] <- c)

# the sequential path: os[j] = the prefix before cs[j], os[k] = the total
def scan.seq(+k: Nat, +j: U32, +c: U32, cs: Array<U32>, os: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (cs, os[j] <- c)
    case 1n+p:
      scan.put(p, j, c, os, cs[j])

@unsafe
def fold.put(+k: Nat, +j: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (cs, +x) = r
  fold(k, (j + 1 : U32), copy(c, x), cs)

def fold(+k: Nat, +j: U32, +c: U32, cs: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (cs, c)
    case 1n+p:
      fold.put(p, j, c, cs[j])

# the blocked path: cs (read only), ts (the block totals, written)
type S is Type:
  S{cs: Array<U32>, ts: Array<U32>}

def s.mk(fc: Array<U32> & Array<U32>, ft: Array<U32> & Array<U32>) -> S & S:
  (c0, c1) = fc
  (t0, t1) = ft
  (S{c0, t0}, S{c1, t1})

def s.split(s: S) -> S & S:
  S{cs, ts} = s
  s.mk(Array.fork(U32, cs), Array.fork(U32, ts))

def s.join(l: S, r: S) -> S:
  S{c0, t0} = l
  S{c1, t1} = r
  S{Array.join(U32, c0, c1), Array.join(U32, t0, t1)}

def tot.put(+b: U32, ts: Array<U32>, r: Array<U32> & U32) -> S:
  (cs, +c) = r
  S{cs, ts[b] <- c}

def tot.body(+m: U32, +b: U32, +hi: U32, s: S) -> S:
  S{cs, ts} = s
  +lo = (b * 5000 : U32)
  tot.put(b, ts, fold(U32.to_nat((blk.end(b, m) - lo : U32)), lo, 0, cs))

# cs (read only), ps (the block prefixes, read only), os (written)
type W is Type:
  W{cs: Array<U32>, ps: Array<U32>, os: Array<U32>}

def w.mk(fc: Array<U32> & Array<U32>, fp: Array<U32> & Array<U32>, fo: Array<U32> & Array<U32>) -> W & W:
  (c0, c1) = fc
  (p0, p1) = fp
  (o0, o1) = fo
  (W{c0, p0, o0}, W{c1, p1, o1})

def w.split(w: W) -> W & W:
  W{cs, ps, os} = w
  w.mk(Array.fork(U32, cs), Array.fork(U32, ps), Array.fork(U32, os))

def w.join(l: W, r: W) -> W:
  W{c0, p0, o0} = l
  W{c1, p1, o1} = r
  W{Array.join(U32, c0, c1), Array.join(U32, p0, p1), Array.join(U32, o0, o1)}

@unsafe
def bump.put(+k: Nat, +j: U32, +c: U32, ps: Array<U32>, os: Array<U32>, r: Array<U32> & U32) -> W:
  (cs, +x) = r
  bump(k, (j + 1 : U32), copy(c, x), W{cs, ps, os[j] <- c})

# os[j] = c, then c = copy(c, cs[j]), over k slots
def bump(+k: Nat, +j: U32, +c: U32, w: W) -> W:
  match k:
    case 0n:
      w
    case 1n+p:
      W{cs, ps, os} = w
      bump.put(p, j, c, ps, os, cs[j])

def bump.from(+b: U32, +m: U32, cs: Array<U32>, os: Array<U32>, r: Array<U32> & U32) -> W:
  (ps, +c) = r
  +lo = (b * 5000 : U32)
  bump(U32.to_nat((blk.end(b, m) - lo : U32)), lo, c, W{cs, ps, os})

def bump.body(+m: U32, +b: U32, +hi: U32, w: W) -> W:
  W{cs, ps, os} = w
  bump.from(b, m, cs, os, ps[b])

def scan.fin(+m: U32, +t: U32, w: W) -> Array<U32> & Array<U32>:
  W{cs, ps, os} = w
  (cs, os[m] <- t)

def scan.total(+m: U32, +mb: U32, cs: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (ps, +t) = r
  scan.fin(m, t, pfor(~W, ~U32, ~w.split, ~w.join, ~bump.body, m, 1, 0, mb, W{cs, ps, Array.new(U32, depth((m + 1 : U32)), 0)}))

def scan.blocks(+m: U32, +mb: U32, cs: Array<U32>, r: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (ts, ps) = r
  scan.total(m, mb, cs, ps[mb])

def scan.par(+m: U32, +mb: U32, s: S) -> Array<U32> & Array<U32>:
  S{cs, ts} = s
  scan.blocks(m, mb, cs, scan.seq(U32.to_nat(mb), 0, 0, ts, Array.new(U32, depth((mb + 1 : U32)), 0)))

def scan.at(small: Bool, +m: U32, cs: Array<U32>) -> Array<U32> & Array<U32>:
  match small:
    case True{}:
      scan.seq(U32.to_nat(m), 0, 0, cs, Array.new(U32, depth((m + 1 : U32)), 0))
    case False{}:
      +mb = (1 + (m - 1) / 5000 : U32)
      scan.par(m, mb, pfor(~S, ~U32, ~s.split, ~s.join, ~tot.body, m, 1, 0, mb, S{cs, Array.new(U32, depth(mb), 0)}))

# (cs, ps): ps[j] is the exclusive prefix of cs, ps[m] the total. Above 5000
# blocks, SeqBasis.scan's blocked path, with its block totals scanned
# sequentially (they are fewer than 5000 here).
def scan(+m: U32, cs: Array<U32>) -> Array<U32> & Array<U32>:
  scan.at(U32.is_le(m, 5000), m, cs)

# The digits: ForkJoin.parfor 1 (0, numBlocks)
# --------------------------------------------

@unsafe
def dig.step(+k: Nat, +i: U32, +n: U32, +c: U32, p: Array<U32>, r: Array<U32>, s: V) -> Q4:
  V{x, y, +v} = s
  dig.loop(k, (i + 1 : U32), n, copy(c, v), Q4{x, y, p, r[i] <- U32.and((U32.shrn(c, 7n) + v : U32), 127)})

def dig.loop(+k: Nat, +i: U32, +n: U32, +c: U32, q: Q4) -> Q4:
  match k:
    case 0n:
      q
    case 1n+p:
      Q4{x, y, ps, r} = q
      dig.step(p, i, n, c, ps, r, sum(i, n, x, y))

def dig.from(+b: U32, +n: U32, x: Array<U32>, y: Array<U32>, r: Array<U32>, t: Array<U32> & U32) -> Q4:
  (p, +c) = t
  +lo = (b * 10000 : U32)
  dig.loop(U32.to_nat((blk10.end(b, n) - lo : U32)), lo, n, c, Q4{x, y, p, r})

def dig.body(+n: U32, +b: U32, +hi: U32, q: Q4) -> Q4:
  Q4{x, y, p, r} = q
  dig.from(b, n, x, y, r, p[b])

# Driver
# ------

@unsafe
def check.put(+k: Nat, +i: U32, +h: U32, t: Array<U32> & U32) -> Array<U32> & U32:
  (r, +v) = t
  check(k, (i + 1 : U32), (h * 31 + v : U32), r)

# h = h * 31 + digit, over the result's digits
def check(+k: Nat, +i: U32, +h: U32, r: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (r, h)
    case 1n+p:
      check.put(p, i, h, r[i])

def report(+len: U32, t: Array<U32> & U32) -> String:
  (r, +h) = t
  "result length " ++ U32.show(len) ++ "\ncheck " ++ U32.show(h)

def top.at(carry: Bool, +n: U32, r: Array<U32>) -> String:
  match carry:
    case True{}:
      report((n + 1 : U32), check(U32.to_nat((n + 1 : U32)), 0, 0, r[n] <- 1))
    case False{}:
      report(n, check(U32.to_nat(n), 0, 0, r))

def add.fin(+n: U32, +last: U32, q: Q4) -> String:
  Q4{x, y, p, r} = q
  top.at(U32.is_gt(last, 127), n, r)

def add.digits(+n: U32, +nb: U32, x: Array<U32>, y: Array<U32>, t: Array<U32> & U32) -> String:
  (p, +last) = t
  add.fin(n, last, pfor(~Q4, ~U32, ~q4.split, ~q4.join, ~dig.body, n, 1, 0, nb, Q4{x, y, p, Array.new(U32, depth((n + 1 : U32)), 0)}))

def add.last(+n: U32, +nb: U32, x: Array<U32>, y: Array<U32>, t: Array<U32> & Array<U32>) -> String:
  (bs, p) = t
  add.digits(n, nb, x, y, p[nb])

def add.scan(+n: U32, +nb: U32, q: Q) -> String:
  Q{x, y, bs} = q
  add.last(n, nb, x, y, scan(nb, bs))

# Add.add (x, y), both of n digits
def add(+n: U32, x: Array<U32>, y: Array<U32>) -> String:
  +nb = (1 + (n - 1) / 10000 : U32)
  add.scan(n, nb, pfor(~Q, ~U32, ~q.split, ~q.join, ~bsum.body, n, 1, 0, nb, Q{x, y, Array.new(U32, depth(nb), 0)}))

def run(+n: U32) -> String:
  "n " ++ U32.show(n) ++ "\n" ++ add(n, generate(n, 15210), generate(n, (15210 + n : U32)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(100000000n, List.length(&1, String, args)))))
