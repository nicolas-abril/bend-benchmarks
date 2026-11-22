# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/primes-segmented/
# main.sml, SegmentedPrimes.sml and TreeSeq.sml, with the reduce of MPLLang/mpllib
# @ 06b8a55d60, lib/github.com/mpllang/mpllib/SeqBasis.sml; deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# primes-segmented: every prime up to n, n = 300,000,000 times the number of
# command-line words, by a segmented sieve (block-size-factor 16). After the
# primes up to sqrt n (recursively), the range [2, n + 1) is cut into blocks of
# max (ceil (16 sqrt n), 1000) numbers, and a parallel reduce (SeqBasis.reduce,
# grain 1) over the blocks gives each its own flag array: the block unmarks the
# multiples of every sieving prime p with 2p below its end, counts its
# remaining numbers and writes them to an array of its own, a TreeSeq leaf.
# The reduce appends the leaves into a TreeSeq tree, which TreeSeq.to_array_seq
# flattens into one array (both halves of a node in parallel above 4096
# elements). Prints main.sml's parameter lines, the number of primes and
# Util.summarizeArraySlice 8 of them, then an added check: a hash of every
# prime (h = h * 31 + p).
#
# The sieving primes and the result array are shared between the sides of
# every fork with Base's @unsafe Array.fork and Array.join; each side writes
# only its own slots.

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

# TreeSeq (Elem is never built here: no singleton is appended)
# -------------------------------------------------------------

type Tree is Type:
  Leaf{}
  Flat{a: Array<U32>, len: U32}
  Node{n: U32, nb: U32, l: Tree, r: Tree}

type Len is Type:
  Len{t: Tree, n: U32, nb: U32}

def len(t: Tree) -> Len:
  match t:
    case Leaf{}:
      Len{Leaf{}, 0, 0}
    case Flat{a, +k}:
      Len{Flat{a, k}, k, 1}
    case Node{+k, +nb, l, r}:
      Len{Node{k, nb, l, r}, k, nb}

def append.go(a: Len, b: Len) -> Tree:
  Len{t1, +n1, +b1} = a
  Len{t2, +n2, +b2} = b
  Node{(n1 + n2 : U32), (b1 + b2 : U32), t1, t2}

def append(t1: Tree, t2: Tree) -> Tree:
  append.go(len(t1), len(t2))

# One block: [lo, hi)
# -------------------

type Two32 is Data:
  Two32{x: U32, y: U32}

# unmark (m * p): flags[m * p - lo] = 0w0
def unmark.body(+e: Two32, +m: U32, a: Array<U32>) -> Array<U32>:
  Two32{+p, +lo} = e
  a[(m * p - lo : U32)] <- 0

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
      blk.loop(q, (i + 1 : U32), lo, hi, sp, loop(~Array<U32>, ~Two32, ~unmark.body, U32.to_nat((ceil_div(hi, p) - lom : U32)), Two32{p, lo}, lom, fl))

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

@unsafe
def count.step(+k: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (fl, +x) = r
  count.go(k, (i + 1 : U32), (c + x : U32), fl)

# c plus the flags still 0w1 in fl[i, i + k)
@unsafe
def count.go(+k: Nat, +i: U32, +c: U32, fl: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (fl, c)
    case 1n+p:
      count.step(p, i, c, fl[i])

@unsafe
def out.at(b: Bool, +k: Nat, +i: U32, +lo: U32, +c: U32, fl: Array<U32>, o: Array<U32>) -> Array<U32>:
  match b:
    case True{}:
      out.go(k, (i + 1 : U32), lo, (c + 1 : U32), fl, o[c] <- i)
    case False{}:
      out.go(k, (i + 1 : U32), lo, c, fl, o)

@unsafe
def out.step(+k: Nat, +i: U32, +lo: U32, +c: U32, o: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  (fl, +x) = r
  out.at(U32.is_ne(x, 0), k, i, lo, c, fl, o)

# the numbers i in [i, i + k) still marked, written to o from c
@unsafe
def out.go(+k: Nat, +i: U32, +lo: U32, +c: U32, fl: Array<U32>, o: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      o
    case 1n+p:
      out.step(p, i, lo, c, o, fl[(i - lo : U32)])

@unsafe
def blk.out(+lo: U32, +hi: U32, r: Array<U32> & U32) -> Tree:
  (fl, +c) = r
  Flat{out.go(U32.to_nat((hi - lo : U32)), lo, lo, 0, fl, Array.new(U32, depth(c), 0)), c}

type Blk is Type:
  Blk{sp: Array<U32>, t: Tree}

@unsafe
def blk.count(+lo: U32, +hi: U32, t: Two) -> Blk:
  Two{sp, fl} = t
  Blk{sp, blk.out(lo, hi, count.go(U32.to_nat((hi - lo : U32)), 0, 0, fl))}

type Par is Data:
  Par{n: U32, bs: U32, m: U32}

# block b: lo = 2 + b bs, hi = min (lo + bs, n + 1); a flag array of hi - lo, all 0w1
@unsafe
def blk(+e: Par, +b: U32, sp: Array<U32>) -> Blk:
  Par{+n, +bs, +m} = e
  +lo = (2 + b * bs : U32)
  +hi = U32.min((lo + bs : U32), (n + 1 : U32))
  blk.count(lo, hi, blk.loop(U32.to_nat(m), 0, lo, hi, sp, Array.new(U32, depth((hi - lo : U32)), 1)))

# SeqBasis.reduce 1 TreeSeq.append Leaf (0, num_blocks) block
# ------------------------------------------------------------

def blk.join(x: Blk, y: Blk) -> Blk:
  Blk{s0, t0} = x
  Blk{s1, t1} = y
  Blk{Array.join(U32, s0, s1), append(t0, t1)}

@unsafe
def red.fork(+e: Par, +i: U32, +mid: U32, +j: U32, f: Array<U32> & Array<U32>) -> Blk:
  (s0, s1) = f
  x y = red(e, i, mid, s0) red(e, mid, j, s1)
  blk.join(x, y)

def red.one(r: Blk) -> Blk:
  Blk{sp, t} = r
  Blk{sp, append(Leaf{}, t)}

# red i j: the blocks [i, j), j - i >= 1; a block alone is foldl from Leaf
@unsafe
def red.at(one: Bool, +e: Par, +i: U32, +j: U32, sp: Array<U32>) -> Blk:
  match one:
    case True{}:
      red.one(blk(e, i, sp))
    case False{}:
      red.fork(e, i, (i + (j - i) / 2 : U32), j, Array.fork(U32, sp))

@unsafe
def red(+e: Par, +i: U32, +j: U32, sp: Array<U32>) -> Blk:
  red.at(U32.is_eq((j - i : U32), 1), e, i, j, sp)

# TreeSeq.to_array_seq
# --------------------

@unsafe
def copy.step(+k: Nat, +i: U32, +o: U32, a: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  (s, +x) = r
  copy.go(k, (i + 1 : U32), o, s, a[(o + i : U32)] <- x)

# Seq.foreach s (fn (i, x) => a[o + i] = x), from i, k more
@unsafe
def copy.go(+k: Nat, +i: U32, +o: U32, s: Array<U32>, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      copy.step(p, i, o, a, s[i])

@unsafe
def put.node(l: Len, big: Bool, +o: U32, r: Tree, a: Array<U32>) -> Array<U32>:
  Len{lt, +ln, +lb} = l
  match big:
    case True{}:
      put.fork(o, (o + ln : U32), lt, r, Array.fork(U32, a))
    case False{}:
      put((o + ln : U32), r, put(o, lt, a))

@unsafe
def put.fork(+o: U32, +o2: U32, l: Tree, r: Tree, f: Array<U32> & Array<U32>) -> Array<U32>:
  (a0, a1) = f
  x y = put(o, l, a0) put(o2, r, a1)
  Array.join(U32, x, y)

# put offset t: a node of more than 4096 elements puts its halves in parallel
@unsafe
def put(+o: U32, t: Tree, a: Array<U32>) -> Array<U32>:
  match t:
    case Leaf{}:
      a
    case Flat{s, +k}:
      copy.go(U32.to_nat(k), 0, o, s, a)
    case Node{+k, +nb, l, r}:
      put.node(len(l), U32.is_gt(k, 4096), o, r, a)

type Res is Type:
  Res{a: Array<U32>, len: U32}

@unsafe
def flatten(l: Len) -> Res:
  Len{t, +k, +nb} = l
  Res{put(0, t, Array.new(U32, depth(k), 0)), k}

# primes n
# --------

@unsafe
def primes.flat(b: Blk) -> Res:
  Blk{sp, t} = b
  flatten(len(t))

# Real.floor (Math.sqrt (Real.fromInt n))
def isqrt(+n: U32) -> U32:
  F32.to_u32(F32.floor(F32.sqrt(U32.to_f32(n))))

@unsafe
def primes.go(+n: U32, +sq: U32, r: Res) -> Res:
  Res{sp, +m} = r
  +bs = U32.max(F32.to_u32(F32.ceil((U32.to_f32(sq) * 16.0 : F32))), 1000)
  primes.flat(red(Par{n, bs, m}, 0, ceil_div((n - 1 : U32), bs), sp))

@unsafe
def primes.at(small: Bool, +n: U32) -> Res:
  match small:
    case True{}:
      Res{Array.new(U32, 0n, 0), 0}
    case False{}:
      +sq = isqrt(n)
      primes.go(n, sq, primes(sq))

# primes_with_params {block_size_factor = 16.0, ..} n
@unsafe
def primes(+n: U32) -> Res:
  primes.at(U32.is_lt(n, 2), n)

# Output: Util.summarizeArraySlice 8 I.to_string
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
def run(+n: U32) -> String:
  "N " ++ U32.show(n) ++ "\nblock-size-factor 16.0\nbits 64\nreport-times? no\n" ++ report(primes(n))

@unsafe
def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(300000000n, List.length(&1, String, args)))))
