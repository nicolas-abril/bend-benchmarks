# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/primes-blocked/primes-blocked.sml,
# with the filter of MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/
# SeqBasis.sml (filter, scan) and MaPLe's ForkJoin.parfor; deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# primes-blocked: every prime up to n, n = 200,000,000 times the number of
# command-line words, by a blocked parallel sieve. blockedPrimes n first finds
# the primes up to sqrt n (recursively), then marks every flag 0 .. n (parfor,
# grain 10000), and cuts 0 .. n into blocks of max (sqrt n, 1000) numbers: in
# parallel over the blocks (parfor, grain 1), each block unmarks, for each
# sieving prime p with 2p below its end, the multiples of p (from 2p) that fall
# in it, sequentially. SeqBasis.filter 4096 collects the marked numbers in
# 2 .. n: blocks of 4096 count their marked flags in parallel, a scan (blocked
# and parallel above 4096 blocks) gives each block its offset, and the blocks
# write their primes in parallel. Prints the number of primes and
# Util.summarizeArray 8 of them, then an added check: a hash of every prime
# (h = h * 31 + p).
#
# The arrays are shared between the sides of every fork with Base's @unsafe
# Array.fork and Array.join; each sieving block writes only its own flags.

import Base

def depth(+n: U32) -> Nat:
  1n+U32.log2((U32.max(n, 2) - 1 : U32))

# Two and three arrays, forked and joined together
# ------------------------------------------------

type Two is Type:
  Two{a: Array<U32>, b: Array<U32>}

type Three is Type:
  Three{a: Array<U32>, b: Array<U32>, c: Array<U32>}

@unsafe
def fork1(a: Array<U32>) -> Array<U32> & Array<U32>:
  Array.fork(U32, a)

@unsafe
def join1(a: Array<U32>, b: Array<U32>) -> Array<U32>:
  Array.join(U32, a, b)

def fork2.go(fa: Array<U32> & Array<U32>, fb: Array<U32> & Array<U32>) -> Two & Two:
  (a0, a1) = fa
  (b0, b1) = fb
  (Two{a0, b0}, Two{a1, b1})

@unsafe
def fork2(t: Two) -> Two & Two:
  Two{a, b} = t
  fork2.go(Array.fork(U32, a), Array.fork(U32, b))

@unsafe
def join2(l: Two, r: Two) -> Two:
  Two{la, lb} = l
  Two{ra, rb} = r
  Two{Array.join(U32, la, ra), Array.join(U32, lb, rb)}

def fork3.go(fa: Array<U32> & Array<U32>, fb: Array<U32> & Array<U32>, fc: Array<U32> & Array<U32>) -> Three & Three:
  (a0, a1) = fa
  (b0, b1) = fb
  (c0, c1) = fc
  (Three{a0, b0, c0}, Three{a1, b1, c1})

@unsafe
def fork3(t: Three) -> Three & Three:
  Three{a, b, c} = t
  fork3.go(Array.fork(U32, a), Array.fork(U32, b), Array.fork(U32, c))

@unsafe
def join3(l: Three, r: Three) -> Three:
  Three{la, lb, lc} = l
  Three{ra, rb, rc} = r
  Three{Array.join(U32, la, ra), Array.join(U32, lb, rb), Array.join(U32, lc, rc)}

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

# The sieve
# ---------

def mark.body(+e: U32, +i: U32, a: Array<U32>) -> Array<U32>:
  a[i] <- 0

def mark.leaf(+e: U32, +i: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  loop(~Array<U32>, ~U32, ~mark.body, U32.to_nat((j - i : U32)), e, i, a)

# The blocks: block b of size bs is [b bs, min (b bs + bs, n + 1))
type NB is Data:
  NB{n: U32, bs: U32}

# unmark (m * p)
def unmark.body(+p: U32, +m: U32, a: Array<U32>) -> Array<U32>:
  a[(m * p : U32)] <- 1

# Util.ceilDiv x k, for x >= 0
def ceil_div(+x: U32, +k: U32) -> U32:
  ((x + k - 1) / k : U32)

@unsafe
def blk.at(stop: Bool, +q: Nat, +i: U32, +p: U32, +lo: U32, +hi: U32, sp: Array<U32>, fl: Array<U32>) -> Two:
  match stop:
    case True{}:
      Two{sp, fl}
    case False{}:
      +lom = U32.max(2, ceil_div(lo, p))
      blk.loop(q, (i + 1 : U32), lo, hi, sp, loop(~Array<U32>, ~U32, ~unmark.body, U32.to_nat((ceil_div(hi, p) - lom : U32)), p, lom, fl))

@unsafe
def blk.p(+q: Nat, +i: U32, +lo: U32, +hi: U32, fl: Array<U32>, r: Array<U32> & U32) -> Two:
  (sp, +p) = r
  blk.at(U32.is_ge((2 * p : U32), hi), q, i, p, lo, hi, sp, fl)

# loop i: the sieving primes from i on, k of them left, until 2p >= hi
@unsafe
def blk.loop(+k: Nat, +i: U32, +lo: U32, +hi: U32, sp: Array<U32>, fl: Array<U32>) -> Two:
  match k:
    case 0n:
      Two{sp, fl}
    case 1n+q:
      blk.p(q, i, lo, hi, fl, sp[i])

type NBM is Data:
  NBM{n: U32, bs: U32, m: U32}

@unsafe
def sieve.body(+e: NBM, +b: U32, t: Two) -> Two:
  NBM{+n, +bs, +m} = e
  Two{sp, fl} = t
  +lo = (b * bs : U32)
  blk.loop(U32.to_nat(m), 0, lo, U32.min((lo + bs : U32), (n + 1 : U32)), sp, fl)

@unsafe
def sieve.leaf(+e: NBM, +i: U32, +j: U32, t: Two) -> Two:
  loop(~Two, ~NBM, ~sieve.body, U32.to_nat((j - i : U32)), e, i, t)

# SeqBasis.filter 4096 (2, n+1) (fn i => i) isMarked
# ---------------------------------------------------

def blk.lo(+b: U32) -> U32:
  (2 + b * 4096 : U32)

def blk.hi(+b: U32, +n: U32) -> U32:
  U32.min((2 + (b + 1) * 4096 : U32), (n + 1 : U32))

@unsafe
def count.step(+k: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (fl, +x) = r
  count.go(k, (i + 1 : U32), (c + Bool.to_u32(U32.is_zero(x)) : U32), fl)

# c plus the marked flags in [i, i + k)
@unsafe
def count.go(+k: Nat, +i: U32, +c: U32, fl: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (fl, c)
    case 1n+p:
      count.step(p, i, c, fl[i])

def count.put(+b: U32, cs: Array<U32>, r: Array<U32> & U32) -> Two:
  (fl, +c) = r
  Two{fl, cs[b] <- c}

@unsafe
def count.body(+n: U32, +b: U32, t: Two) -> Two:
  Two{fl, cs} = t
  count.put(b, cs, count.go(U32.to_nat((blk.hi(b, n) - blk.lo(b) : U32)), blk.lo(b), 0, fl))

@unsafe
def count.leaf(+n: U32, +i: U32, +j: U32, t: Two) -> Two:
  loop(~Two, ~U32, ~count.body, U32.to_nat((j - i : U32)), n, i, t)

# SeqBasis.scan below its grain: os[j] = cs[0] + .. + cs[j-1], from j, k more, then the total
@unsafe
def sscan.put(+k: Nat, +j: U32, +b: U32, os: Array<U32>, r: Array<U32> & U32) -> Two:
  (cs, +x) = r
  sscan(k, (j + 1 : U32), (b + x : U32), cs, os[j] <- b)

@unsafe
def sscan(+k: Nat, +j: U32, +b: U32, cs: Array<U32>, os: Array<U32>) -> Two:
  match k:
    case 0n:
      Two{cs, os[j] <- b}
    case 1n+p:
      sscan.put(p, j, b, os, cs[j])

@unsafe
def sum.step(+k: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (cs, +x) = r
  sum.go(k, (i + 1 : U32), (c + x : U32), cs)

# c plus cs[i, i + k)
@unsafe
def sum.go(+k: Nat, +i: U32, +c: U32, cs: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (cs, c)
    case 1n+p:
      sum.step(p, i, c, cs[i])

# the blocked scan: block b holds counts [4096 b, min(4096 (b + 1), m))
def sblk.len(+b: U32, +m: U32) -> U32:
  (U32.min(((b + 1) * 4096 : U32), m) - b * 4096 : U32)

def sums.put(+b: U32, ss: Array<U32>, r: Array<U32> & U32) -> Two:
  (cs, +c) = r
  Two{cs, ss[b] <- c}

@unsafe
def sums.body(+m: U32, +b: U32, t: Two) -> Two:
  Two{cs, ss} = t
  sums.put(b, ss, sum.go(U32.to_nat(sblk.len(b, m)), (b * 4096 : U32), 0, cs))

@unsafe
def sums.leaf(+m: U32, +i: U32, +j: U32, t: Two) -> Two:
  loop(~Two, ~U32, ~sums.body, U32.to_nat((j - i : U32)), m, i, t)

@unsafe
def bump.put(+k: Nat, +j: U32, +b: U32, os: Array<U32>, r: Array<U32> & U32) -> Two:
  (cs, +x) = r
  bump(k, (j + 1 : U32), (b + x : U32), cs, os[j] <- b)

# os[j] = b, b += cs[j], for j in [j, j + k)
@unsafe
def bump(+k: Nat, +j: U32, +b: U32, cs: Array<U32>, os: Array<U32>) -> Two:
  match k:
    case 0n:
      Two{cs, os}
    case 1n+p:
      bump.put(p, j, b, os, cs[j])

def part.fin(ps: Array<U32>, t: Two) -> Three:
  Two{cs, os} = t
  Three{cs, ps, os}

@unsafe
def part.go(+m: U32, +b: U32, cs: Array<U32>, os: Array<U32>, r: Array<U32> & U32) -> Three:
  (ps, +x) = r
  part.fin(ps, bump(U32.to_nat(sblk.len(b, m)), (b * 4096 : U32), x, cs, os))

@unsafe
def part.body(+m: U32, +b: U32, t: Three) -> Three:
  Three{cs, ps, os} = t
  part.go(m, b, cs, os, ps[b])

@unsafe
def part.leaf(+m: U32, +i: U32, +j: U32, t: Three) -> Three:
  loop(~Three, ~U32, ~part.body, U32.to_nat((j - i : U32)), m, i, t)

def scan.end(+m: U32, cs: Array<U32>, os: Array<U32>, r: Array<U32> & U32) -> Two:
  (ps, +x) = r
  Two{cs, os[m] <- x}

def scan.fin(+m: U32, +m2: U32, t: Three) -> Two:
  Three{cs, ps, os} = t
  scan.end(m, cs, os, ps[m2])

@unsafe
def scan.parts(+m: U32, +m2: U32, cs: Array<U32>, t: Two, os: Array<U32>) -> Two:
  Two{ss, ps} = t
  scan.fin(m, m2, pfor(~Three, ~U32, ~part.leaf, ~fork3, ~join3, U32.is_le(m2, 1), 1, m, 0, m2, Three{cs, ps, os}))

@unsafe
def scan.sums(+m: U32, +m2: U32, t: Two) -> Two:
  Two{cs, ss} = t
  scan.parts(m, m2, cs, sscan(U32.to_nat(m2), 0, 0, ss, Array.new(U32, depth((m2 + 1 : U32)), 0)), Array.new(U32, depth((m + 1 : U32)), 0))

# SeqBasis.scan 4096 op+ 0 (0, m) (nth cs): (cs, os), os of m + 1. Above the
# grain: the block sums in parallel (tabulate 1), their scan (sequential: at
# most 4096 blocks for any U32 n), and each block's scan in parallel (parfor 1).
@unsafe
def scan.at(small: Bool, +m: U32, cs: Array<U32>) -> Two:
  match small:
    case True{}:
      sscan(U32.to_nat(m), 0, 0, cs, Array.new(U32, depth((m + 1 : U32)), 0))
    case False{}:
      +m2 = (1 + (m - 1) / 4096 : U32)
      scan.sums(m, m2, pfor(~Two, ~U32, ~sums.leaf, ~fork2, ~join2, U32.is_le(m2, 1), 1, m, 0, m2, Two{cs, Array.new(U32, depth(m2), 0)}))

@unsafe
def write.go.at(b: Bool, +k: Nat, +i: U32, +c: U32, fl: Array<U32>, res: Array<U32>) -> Two:
  match b:
    case True{}:
      write.go(k, (i + 1 : U32), (c + 1 : U32), fl, res[c] <- i)
    case False{}:
      write.go(k, (i + 1 : U32), c, fl, res)

@unsafe
def write.step(+k: Nat, +i: U32, +c: U32, res: Array<U32>, r: Array<U32> & U32) -> Two:
  (fl, +x) = r
  write.go.at(U32.is_zero(x), k, i, c, fl, res)

# filterSeq (i, i + k) c
@unsafe
def write.go(+k: Nat, +i: U32, +c: U32, fl: Array<U32>, res: Array<U32>) -> Two:
  match k:
    case 0n:
      Two{fl, res}
    case 1n+p:
      write.step(p, i, c, res, fl[i])

def write.fin(os: Array<U32>, t: Two) -> Three:
  Two{fl, res} = t
  Three{fl, os, res}

@unsafe
def write.blk(+n: U32, +b: U32, fl: Array<U32>, res: Array<U32>, r: Array<U32> & U32) -> Three:
  (os, +c) = r
  write.fin(os, write.go(U32.to_nat((blk.hi(b, n) - blk.lo(b) : U32)), blk.lo(b), c, fl, res))

@unsafe
def write.body(+n: U32, +b: U32, t: Three) -> Three:
  Three{fl, os, res} = t
  write.blk(n, b, fl, res, os[b])

@unsafe
def write.leaf(+n: U32, +i: U32, +j: U32, t: Three) -> Three:
  loop(~Three, ~U32, ~write.body, U32.to_nat((j - i : U32)), n, i, t)

type Res is Type:
  Res{a: Array<U32>, len: U32}

def filter.fin(+total: U32, t: Three) -> Res:
  Three{fl, os, res} = t
  Res{res, total}

@unsafe
def filter.total(+n: U32, +m: U32, fl: Array<U32>, r: Array<U32> & U32) -> Res:
  (os, +total) = r
  filter.fin(total, pfor(~Three, ~U32, ~write.leaf, ~fork3, ~join3, U32.is_le(m, 1), 1, n, 0, m, Three{fl, os, Array.new(U32, depth(total), 0)}))

@unsafe
def filter.scan(+n: U32, +m: U32, fl: Array<U32>, t: Two) -> Res:
  Two{cs, os} = t
  filter.total(n, m, fl, os[m])

@unsafe
def filter.counts(+n: U32, +m: U32, t: Two) -> Res:
  Two{fl, cs} = t
  filter.scan(n, m, fl, scan.at(U32.is_le(m, 4096), m, cs))

# the blocks of 4096 of (2, n + 1): m = 1 + (n - 2) div 4096
@unsafe
def filter(+n: U32, fl: Array<U32>) -> Res:
  +m = (1 + (n - 2) / 4096 : U32)
  filter.counts(n, m, pfor(~Two, ~U32, ~count.leaf, ~fork2, ~join2, U32.is_le(m, 1), 1, n, 0, m, Two{fl, Array.new(U32, depth(m), 0)}))

# primes n
# --------

@unsafe
def filter.marked(+n: U32, t: Two) -> Res:
  Two{sp, fl} = t
  filter(n, fl)

# sqrtPrimes first, then the flags (marked in parallel), then the sieve
@unsafe
def primes.sieve(+n: U32, +sq: U32, r: Res) -> Res:
  Res{sp, +m} = r
  +bs = U32.max(sq, 1000)
  +nb = ceil_div((n + 1 : U32), bs)
  fl = pfor(~Array<U32>, ~U32, ~mark.leaf, ~fork1, ~join1, U32.is_le((n + 1 : U32), 10000), 10000, 0, 0, (n + 1 : U32), Array.new(U32, depth((n + 1 : U32)), 1))
  filter.marked(n, pfor(~Two, ~NBM, ~sieve.leaf, ~fork2, ~join2, U32.is_le(nb, 1), 1, NBM{n, bs, m}, 0, nb, Two{sp, fl}))

# Real.floor (Math.sqrt (Real.fromInt n))
def isqrt(+n: U32) -> U32:
  F32.to_u32(F32.floor(F32.sqrt(U32.to_f32(n))))

@unsafe
def primes.at(small: Bool, +n: U32) -> Res:
  match small:
    case True{}:
      Res{Array.new(U32, 0n, 0), 0}
    case False{}:
      +sq = isqrt(n)
      primes.sieve(n, sq, primes(sq))

# primes n: every prime up to (and including) n
@unsafe
def primes(+n: U32) -> Res:
  primes.at(U32.is_lt(n, 2), n)

# Output: Util.summarizeArray 8 Int.toString
# ------------------------------------------

@unsafe
def show.step(+k: Nat, +i: U32, end: String, r: Array<U32> & U32) -> String:
  (a, +x) = r
  ", " ++ U32.show(x) ++ show.go(k, (i + 1 : U32), end, a)

# ", x" for x in a[i, i + k), then end
@unsafe
def show.go(+k: Nat, +i: U32, end: String, a: Array<U32>) -> String:
  match k:
    case 0n:
      end
    case 1n+p:
      show.step(p, i, end, a[i])

@unsafe
def show.head(+k: Nat, end: String, r: Array<U32> & U32) -> String:
  (a, +x) = r
  "[" ++ U32.show(x) ++ show.go(k, 1, end, a)

@unsafe
def show.big(r: Array<U32> & U32) -> String:
  (a, +l) = r
  show.head(6n, ", ..., " ++ U32.show(l) ++ "]", a[0])

@unsafe
def show.at(empty: Bool, big: Bool, +n: U32, a: Array<U32>) -> String:
  match empty big:
    case True{} _:
      "[]"
    case False{} True{}:
      show.big(a[(n - 1 : U32)])
    case False{} False{}:
      show.head(U32.to_nat((n - 1 : U32)), "]", a[0])

@unsafe
def hash.step(+k: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  hash.go(k, (i + 1 : U32), (h * 31 + x : U32), a)

# check: h = h * 31 + x over a[i, i + k)
@unsafe
def hash.go(+k: Nat, +i: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (a, h)
    case 1n+p:
      hash.step(p, i, h, a[i])

@unsafe
def report.fin(+n: U32, r: Array<U32> & U32) -> String:
  (a, +h) = r
  "number of primes " ++ U32.show(n) ++ "\nresult " ++ show.at(U32.is_zero(n), U32.is_gt(n, 8), n, a) ++ "\ncheck " ++ U32.show(h)

@unsafe
def report(r: Res) -> String:
  Res{a, +n} = r
  report.fin(n, hash.go(U32.to_nat(n), 0, 0, a))

@unsafe
def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(report(primes(U32.from_nat(Nat.mul(200000000n, List.length(&1, String, args))))))
