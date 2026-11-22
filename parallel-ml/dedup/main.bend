# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/dedup/dedup.sml,
# with MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/CountingSort.sml,
# SampleSort.sml (transpose, transposeBlocks), Tokenize.sml (tokens),
# ArraySequence.sml (scan), SeqBasis.sml and Util.sml (hash32); deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# dedup: the distinct tokens of a text of n characters, n = 96,000,000 times
# the number of command-line words. The text is generated (the reference reads
# a file of words, one per line, each 256 times): it is n / 12 slots of 12
# characters, slot t holding word hash(t) mod 65536 of a generated vocabulary
# (3 to 11 capital letters) and newlines after it; tabulated in parallel (grain
# 5000). Tokenize.tokens Char.isSpace: the token boundaries are a
# SeqBasis.filter 10000 over the positions [0, n], and every token is copied
# out of the text in parallel (tabulate 1024). dedup: the tokens go to 2^(b+1)
# buckets by hash1 (CountingSort.sort: blocks counted and sorted in parallel,
# parfor 1; the counts scanned, transposed and scanned; the runs moved by
# transposeBlocks); a bucketTree is built by ForkJoin.par over the buckets, each
# leaf the bucket deduplicated by serialHistogram (a linear-probing table keyed
# by hash2, then compactFilter), and indexApp writes the leaves into the result
# in parallel. Prints the numbers of tokens and of distinct tokens and a
# checksum of what dedup writes without --no-output (each token, then a newline).
#
# The arrays are shared between the sides of every fork with Base's @unsafe
# Array.fork and Array.join; each side writes only its own slots.

import Base

# Fork-join kit
# -------------

def depth(+n: U32) -> Nat:
  1n+U32.log2((n - 1 : U32))

def a.split(a: Array<U32>) -> Array<U32> & Array<U32>:
  Array.fork(U32, a)

def a.join(a: Array<U32>, b: Array<U32>) -> Array<U32>:
  Array.join(U32, a, b)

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

# A state t with one more array a
type With<-A: Type> is Type:
  With{t: A, a: Array<U32>}

def with.mk(-A: Type, ft: A & A, fa: Array<U32> & Array<U32>) -> With<A> & With<A>:
  (t0, t1) = ft
  (a0, a1) = fa
  (With{t0, a0}, With{t1, a1})

def with.split(~A: Type, ~split: A -> A & A, w: With<A>) -> With<A> & With<A>:
  With{t, a} = w
  with.mk(A, split(t), Array.fork(U32, a))

def with.join(~A: Type, ~join: A -> A -> A, l: With<A>, r: With<A>) -> With<A>:
  With{t0, a0} = l
  With{t1, a1} = r
  With{join(t0, t1), Array.join(U32, a0, a1)}

# k(t, a) of With{t, a}
def with.go(-A: Type, -R: Type, w: With<A>, k: A -> Array<U32> -> R) -> R:
  With{t, a} = w
  k(t, a)

# The scan's environment: the caller's, the grain k, the length n, the identity z
type SE<-E: Data> is Data:
  SE{e: E, k: U32, n: U32, z: U32}

# foldl op acc over f(i), i in [i, i + k), with r = (t, v) holding the value
# not yet added
@unsafe
def scan.fold(~T: Type, ~E: Data, ~op: @+a:U32 -> @+b:U32 -> U32, ~f: @+e:E -> @+i:U32 -> T -> T & U32, r: T & U32, k: Nat, +e: E, +i: U32, +acc: U32) -> T & U32:
  (t, +v) = r
  match k:
    case 0n:
      (t, op(acc, v))
    case 1n+p:
      scan.fold(T, E, op, f, f(e, i, t), p, e, (i + 1 : U32), op(acc, v))

# over [i, i + k): a[j] = acc, then acc = op(acc, f(i)), j counting from j;
# r = (t, v) holds the value not yet added
@unsafe
def scan.bump(~T: Type, ~E: Data, ~op: @+a:U32 -> @+b:U32 -> U32, ~f: @+e:E -> @+i:U32 -> T -> T & U32, r: T & U32, k: Nat, +e: E, +i: U32, +j: U32, +acc: U32, a: Array<U32>) -> With<T> & U32:
  (t, +v) = r
  match k:
    case 0n:
      (With{t, a}, op(acc, v))
    case 1n+p:
      +acc2 = op(acc, v)
      scan.bump(T, E, op, f, f(e, i, t), p, e, (i + 1 : U32), (j + 1 : U32), acc2, a[j] <- acc2)

def scan.lo(+b: U32, +k: U32) -> U32:
  (b * k : U32)

def scan.hi(+b: U32, +k: U32, +n: U32) -> U32:
  U32.min(((b + 1) * k : U32), n)

# block b's total into a[b] (SeqBasis.scan's tabulate 1 of the block sums)
def scan.sum(~T: Type, ~E: Data, ~op: @+a:U32 -> @+b:U32 -> U32, ~f: @+e:E -> @+i:U32 -> T -> T & U32, +se: SE<E>, +b: U32, +hi: U32, w: With<T>) -> With<T>:
  match se:
    case SE{+e, +k, +n, +z}:
      With{t, a} = w
      pair.go(T, U32, With<T>, scan.fold(~T, ~E, ~op, ~f, (t, z), U32.to_nat((scan.hi(b, k, n) - scan.lo(b, k) : U32)), e, scan.lo(b, k), z), t2 => +s => With{t2, a[b] <- s})

# The state with the block prefixes p (read only) and the result r
type With2<-A: Type> is Type:
  With2{t: A, p: Array<U32>, r: Array<U32>}

def with2.mk(-A: Type, ft: A & A, fp: Array<U32> & Array<U32>, fr: Array<U32> & Array<U32>) -> With2<A> & With2<A>:
  (t0, t1) = ft
  (p0, p1) = fp
  (r0, r1) = fr
  (With2{t0, p0, r0}, With2{t1, p1, r1})

def with2.split(~A: Type, ~split: A -> A & A, w: With2<A>) -> With2<A> & With2<A>:
  With2{t, p, r} = w
  with2.mk(A, split(t), Array.fork(U32, p), Array.fork(U32, r))

def with2.join(~A: Type, ~join: A -> A -> A, l: With2<A>, r: With2<A>) -> With2<A>:
  With2{t0, p0, r0} = l
  With2{t1, p1, r1} = r
  With2{join(t0, t1), Array.join(U32, p0, p1), Array.join(U32, r0, r1)}

# block b writes its prefixes from p[b] (SeqBasis.scan's parfor 1)
def scan.put(~T: Type, ~E: Data, ~op: @+a:U32 -> @+b:U32 -> U32, ~f: @+e:E -> @+i:U32 -> T -> T & U32, +se: SE<E>, +b: U32, +hi: U32, w: With2<T>) -> With2<T>:
  match se:
    case SE{+e, +k, +n, +z}:
      With2{t, p, r} = w
      pair.go(Array<U32>, U32, With2<T>, p[b], p2 => +c => pair.go(With<T>, U32, With2<T>, scan.bump(~T, ~E, ~op, ~f, (t, z), U32.to_nat((scan.hi(b, k, n) - scan.lo(b, k) : U32)), e, scan.lo(b, k), scan.lo(b, k), c, r), w2 => +x => with.go(T, With2<T>, w2, t2 => r2 => With2{t2, p2, r2})))

# the sequential scan of the block sums: (sums, prefixes of m + 1)
def scan.sums(~op: @+a:U32 -> @+b:U32 -> U32, +m: U32, +z: U32, s: Array<U32>) -> Array<U32> & Array<U32>:
  pair.go(With<Array<U32>>, U32, Array<U32> & Array<U32>, scan.bump(~Array<U32>, ~U32, ~op, ~(+e => +i => t => t[i]), (s, z), U32.to_nat(m), 0, 0, 0, z, Array.new(U32, depth((m + 1 : U32)), 0)), w => +tot => with.go(Array<U32>, Array<U32> & Array<U32>, w, s2 => ps => (s2, ps[m] <- tot)))

def with2.go(-A: Type, -R: Type, w: With2<A>, k: A -> Array<U32> -> Array<U32> -> R) -> R:
  With2{t, p, r} = w
  k(t, p, r)

@unsafe
def scan.at(~T: Type, ~E: Data, ~split: T -> T & T, ~join: T -> T -> T, ~op: @+a:U32 -> @+b:U32 -> U32, ~f: @+e:E -> @+i:U32 -> T -> T & U32, small: Bool, +e: E, +k: U32, +z: U32, +n: U32, t: T) -> T & Array<U32>:
  match small:
    case True{}:
      pair.go(With<T>, U32, T & Array<U32>, scan.bump(~T, ~E, ~op, ~f, (t, z), U32.to_nat(n), e, 0, 0, z, Array.new(U32, depth((n + 1 : U32)), 0)), w => +tot => with.go(T, T & Array<U32>, w, t2 => r => (t2, r[n] <- tot)))
    case False{}:
      +m = (1 + (n - 1) / k : U32)
      +se = {SE{e, k, n, z} : SE<E>}
      with.go(T, T & Array<U32>, pfor(~With<T>, ~SE<E>, ~(w => with.split(~T, ~split, w)), ~(l => r => with.join(~T, ~join, l, r)), ~(+se => +b => +hi => w => scan.sum(~T, ~E, ~op, ~f, se, b, hi, w)), se, 1, 0, m, With{t, Array.new(U32, depth(m), 0)}), t2 => sums =>
        pair.go(Array<U32>, Array<U32>, T & Array<U32>, scan.sums(~op, m, z, sums), s2 => ps =>
          pair.go(Array<U32>, U32, T & Array<U32>, ps[m], ps2 => +tot =>
            with2.go(T, T & Array<U32>, pfor(~With2<T>, ~SE<E>, ~(w => with2.split(~T, ~split, w)), ~(l => r => with2.join(~T, ~join, l, r)), ~(+se => +b => +hi => w => scan.put(~T, ~E, ~op, ~f, se, b, hi, w)), se, 1, 0, m, With2{t2, ps2, Array.new(U32, depth((n + 1 : U32)), 0)}), t3 => p3 => r => (t3, r[n] <- tot)))))

# SeqBasis.scan k op z (0, n) f, f(e, i, t) reading element i from the state t:
# (t, r) with r[i] the op-prefix before element i and r[n] the total. Above k
# elements: blocks of k summed in parallel (tabulate 1), the block sums scanned
# sequentially (SeqBasis recurses; here they are at most k), and the blocks
# written in parallel (parfor 1).
@unsafe
def scan(~T: Type, ~E: Data, ~split: T -> T & T, ~join: T -> T -> T, ~op: @+a:U32 -> @+b:U32 -> U32, ~f: @+e:E -> @+i:U32 -> T -> T & U32, +e: E, +k: U32, +z: U32, +n: U32, t: T) -> T & Array<U32>:
  scan.at(~T, ~E, ~split, ~join, ~op, ~f, U32.is_le(n, k), e, k, z, n, t)

# SeqBasis.filter
# ---------------

# over [i, i + k): count the kept elements; r holds gf of the element before
@unsafe
def filt.count(~T: Type, ~E: Data, ~gf: @+e:E -> @+i:U32 -> T -> T & U32 & Bool, k: Nat, r: T & U32 & Bool, +e: E, +i: U32, +c: U32) -> T & U32:
  match k:
    case 0n:
      (t, vb) = r
      (+v, b) = vb
      (t, (c + Bool.to_u32(b) : U32))
    case 1n+p:
      (t, vb) = r
      (+v, b) = vb
      filt.count(T, E, gf, p, gf(e, i, t), e, (i + 1 : U32), (c + Bool.to_u32(b) : U32))

# over [i, i + k): write the kept values from a[c]; r holds gf of the element before
@unsafe
def filt.write(~T: Type, ~E: Data, ~gf: @+e:E -> @+i:U32 -> T -> T & U32 & Bool, k: Nat, r: T & U32 & Bool, +e: E, +i: U32, +c: U32, a: Array<U32>) -> With<T>:
  match k:
    case 0n:
      (t, vb) = r
      (+v, b) = vb
      With{t, filt.put(b, c, v, a)}
    case 1n+p:
      (t, vb) = r
      (+v, b) = vb
      match b:
        case True{}:
          filt.write(T, E, gf, p, gf(e, i, t), e, (i + 1 : U32), (c + 1 : U32), a[c] <- v)
        case False{}:
          filt.write(T, E, gf, p, gf(e, i, t), e, (i + 1 : U32), c, a)

def filt.put(b: Bool, +c: U32, +v: U32, a: Array<U32>) -> Array<U32>:
  match b:
    case True{}:
      a[c] <- v
    case False{}:
      a

def filt.body1(~T: Type, ~E: Data, ~gf: @+e:E -> @+i:U32 -> T -> T & U32 & Bool, +se: SE<E>, +b: U32, +hi: U32, w: With<T>) -> With<T>:
  match se:
    case SE{+e, +k, +n, +z}:
      With{t, a} = w
      pair.go(T, U32, With<T>, filt.count(~T, ~E, ~gf, U32.to_nat((scan.hi(b, k, n) - scan.lo(b, k) : U32)), (t, (0, False{})), e, scan.lo(b, k), 0), t2 => +c => With{t2, a[b] <- c})

def filt.body2(~T: Type, ~E: Data, ~gf: @+e:E -> @+i:U32 -> T -> T & U32 & Bool, +se: SE<E>, +b: U32, +hi: U32, w: With2<T>) -> With2<T>:
  match se:
    case SE{+e, +k, +n, +z}:
      With2{t, p, r} = w
      pair.go(Array<U32>, U32, With2<T>, p[b], p2 => +c => with.go(T, With2<T>, filt.write(~T, ~E, ~gf, U32.to_nat((scan.hi(b, k, n) - scan.lo(b, k) : U32)), (t, (0, False{})), e, scan.lo(b, k), c, r), t2 => r2 => With2{t2, p2, r2}))

def add32(+a: U32, +b: U32) -> U32:
  (a + b : U32)

# the result of a filter: the state, the kept values and their count
type FR<-A: Type> is Type:
  FR{t: A, r: Array<U32>, n: U32}

# SeqBasis.filter k (0, n) f g, with gf(e, i, t) = (t, f i, g i): blocks of k
# count their kept elements in parallel (tabulate 1), SeqBasis.scan k sums the
# counts, and the blocks write their kept values in parallel (parfor 1).
@unsafe
def filter(~T: Type, ~E: Data, ~split: T -> T & T, ~join: T -> T -> T, ~gf: @+e:E -> @+i:U32 -> T -> T & U32 & Bool, +e: E, +k: U32, +n: U32, t: T) -> FR<T>:
  +m = (1 + (n - 1) / k : U32)
  +se = {SE{e, k, n, 0} : SE<E>}
  with.go(T, FR<T>, pfor(~With<T>, ~SE<E>, ~(w => with.split(~T, ~split, w)), ~(l => r => with.join(~T, ~join, l, r)), ~(+se => +b => +hi => w => filt.body1(~T, ~E, ~gf, se, b, hi, w)), se, 1, 0, m, With{t, Array.new(U32, depth(m), 0)}), t2 => cs =>
    pair.go(Array<U32>, Array<U32>, FR<T>, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~(+e => +i => t => t[i]), 0, k, 0, m, cs), cs2 => os =>
      pair.go(Array<U32>, U32, FR<T>, os[m], os2 => +tot =>
        with2.go(T, FR<T>, pfor(~With2<T>, ~SE<E>, ~(w => with2.split(~T, ~split, w)), ~(l => r => with2.join(~T, ~join, l, r)), ~(+se => +b => +hi => w => filt.body2(~T, ~E, ~gf, se, b, hi, w)), se, 1, 0, m, With2{t2, os2, Array.new(U32, depth(U32.max(tot, 1)), 0)}), t3 => p3 => r => FR{t3, r, tot}))))
# Shared arrays
# -------------

type Two is Type:
  Two{a: Array<U32>, b: Array<U32>}

def two.mk(fa: Array<U32> & Array<U32>, fb: Array<U32> & Array<U32>) -> Two & Two:
  (a0, a1) = fa
  (b0, b1) = fb
  (Two{a0, b0}, Two{a1, b1})

def two.split(t: Two) -> Two & Two:
  Two{a, b} = t
  two.mk(Array.fork(U32, a), Array.fork(U32, b))

def two.join(l: Two, r: Two) -> Two:
  Two{a0, b0} = l
  Two{a1, b1} = r
  Two{Array.join(U32, a0, a1), Array.join(U32, b0, b1)}

type Three is Type:
  Three{a: Array<U32>, b: Array<U32>, c: Array<U32>}

def three.mk(fa: Array<U32> & Array<U32>, fb: Array<U32> & Array<U32>, fc: Array<U32> & Array<U32>) -> Three & Three:
  (a0, a1) = fa
  (b0, b1) = fb
  (c0, c1) = fc
  (Three{a0, b0, c0}, Three{a1, b1, c1})

def three.split(t: Three) -> Three & Three:
  Three{a, b, c} = t
  three.mk(Array.fork(U32, a), Array.fork(U32, b), Array.fork(U32, c))

def three.join(l: Three, r: Three) -> Three:
  Three{a0, b0, c0} = l
  Three{a1, b1, c1} = r
  Three{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1)}

# The text
# --------

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

def char.at(letter: Bool, +v: U32, +o: U32) -> U32:
  match letter:
    case True{}:
      (65 + U32.shrn(hash((v * 16 + o + 2000000 : U32)), 3n) % 26 : U32)
    case False{}:
      10

def char.word(+v: U32, +o: U32) -> U32:
  char.at(U32.is_lt(o, (3 + hash((v + 1000000 : U32)) % 9 : U32)), v, o)

# character i: slot i / 12 holds word hash(i / 12) mod 65536, then newlines;
# word v has 3 + hash(v + 10^6) mod 9 letters, letter o from hash(16 v + o + 2 10^6)
def char(+i: U32) -> U32:
  char.word(U32.and(hash((i / 12 : U32)), 65535), (i % 12 : U32))

def text.loop(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      text.loop(p, (i + 1 : U32), a[i] <- char(i))

def text.body(+e: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  text.loop(U32.to_nat((hi - lo : U32)), lo, a)

# Tokenize.tokens Char.isSpace
# ----------------------------

def sp(+c: U32) -> Bool:
  Bool.or(U32.is_eq(c, 32), Bool.and(U32.is_ge(c, 9), U32.is_le(c, 13)))

def bnd.two(+i: U32, +a: U32, r: Array<U32> & U32) -> Array<U32> & U32 & Bool:
  (s, +b) = r
  (s, (i, Bool.xor(sp(a), sp(b))))

def bnd.prev(+i: U32, r: Array<U32> & U32) -> Array<U32> & U32 & Bool:
  (s, +a) = r
  bnd.two(i, a, s[(i - 1 : U32)])

def bnd.one(+i: U32, r: Array<U32> & U32) -> Array<U32> & U32 & Bool:
  (s, +a) = r
  (s, (i, Bool.not(sp(a))))

def bnd.at(last: Bool, first: Bool, +n: U32, +i: U32, s: Array<U32>) -> Array<U32> & U32 & Bool:
  match last first:
    case True{} _:
      bnd.one(i, s[(n - 1 : U32)])
    case False{} True{}:
      bnd.one(i, s[0])
    case False{} False{}:
      bnd.prev(i, s[i])

# tokenRanges's check i, the index as the value
def bnd(+n: U32, +i: U32, s: Array<U32>) -> Array<U32> & U32 & Bool:
  bnd.at(U32.is_eq(i, n), U32.is_zero(i), n, i, s)

@unsafe
def cp.put(+k: Nat, +j: U32, ids: Array<U32>, cs: Array<U32>, r: Array<U32> & U32) -> Three:
  (s, +x) = r
  cp(k, (j + 1 : U32), Three{s, ids, cs[j] <- x})

# over Three{text, ids, tokens}: tokens[j, j + k) = text[j, j + k)
def cp(+k: Nat, +j: U32, t: Three) -> Three:
  match k:
    case 0n:
      t
    case 1n+p:
      Three{s, ids, cs} = t
      cp.put(p, j, ids, cs, s[j])

@unsafe
def tok.b(+k: Nat, +t: U32, +a: U32, s: Array<U32>, cs: Array<U32>, r: Array<U32> & U32) -> Three:
  (ids, +b) = r
  toks(k, (t + 1 : U32), cp(U32.to_nat((b - a : U32)), a, Three{s, ids, cs}))

@unsafe
def tok.a(+k: Nat, +t: U32, s: Array<U32>, cs: Array<U32>, r: Array<U32> & U32) -> Three:
  (ids, +a) = r
  tok.b(k, t, a, s, cs, ids[(2 * t + 1 : U32)])

# tokens [t, t + k): CharVector.tabulate of token t's characters, at the
# token's own positions of a new array
@unsafe
def toks(+k: Nat, +t: U32, q: Three) -> Three:
  match k:
    case 0n:
      q
    case 1n+p:
      Three{s, ids, cs} = q
      tok.a(p, t, s, cs, ids[(2 * t : U32)])

def toks.body(+e: U32, +lo: U32, +hi: U32, q: Three) -> Three:
  toks(U32.to_nat((hi - lo : U32)), lo, q)

# The tokens: token t is cs[ids[2t], ids[2t + 1])
# ------------------------------------------------

type TX is Type:
  TX{ids: Array<U32>, cs: Array<U32>}

def tx.mk(fa: Array<U32> & Array<U32>, fb: Array<U32> & Array<U32>) -> TX & TX:
  (a0, a1) = fa
  (b0, b1) = fb
  (TX{a0, b0}, TX{a1, b1})

def tx.split(t: TX) -> TX & TX:
  TX{a, b} = t
  tx.mk(Array.fork(U32, a), Array.fork(U32, b))

def tx.join(l: TX, r: TX) -> TX:
  TX{a0, b0} = l
  TX{a1, b1} = r
  TX{Array.join(U32, a0, a1), Array.join(U32, b0, b1)}

# h = h * 31 + c over cs[j, j + k)
@unsafe
def h.chars(+k: Nat, +j: U32, +h: U32, cs: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (cs, h)
    case 1n+p:
      h.char(p, j, h, cs[j])

def h.char(+k: Nat, +j: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (cs, +c) = r
  h.chars(k, (j + 1 : U32), (h * 31 + c : U32), cs)

def word.fin(ids: Array<U32>, r: Array<U32> & U32) -> TX & U32:
  (cs, +h) = r
  (TX{ids, cs}, h)

def word.b(+a: U32, cs: Array<U32>, r: Array<U32> & U32) -> TX & U32:
  (ids, +b) = r
  word.fin(ids, h.chars(U32.to_nat(U32.min((b - a : U32), 32)), a, 7, cs))

def word.a(+t: U32, cs: Array<U32>, r: Array<U32> & U32) -> TX & U32:
  (ids, +a) = r
  word.b(a, cs, ids[(2 * t + 1 : U32)])

# toWord of token t: h = h * 31 + c over its first 32 characters, from 7
def word(+t: U32, x: TX) -> TX & U32:
  TX{ids, cs} = x
  word.a(t, cs, ids[(2 * t : U32)])

@unsafe
def eq.next(same: Bool, +k: Nat, +i: U32, +j: U32, cs: Array<U32>) -> Array<U32> & Bool:
  match same:
    case True{}:
      eq.loop(k, (i + 1 : U32), (j + 1 : U32), cs)
    case False{}:
      (cs, False{})

def eq.c2(+k: Nat, +i: U32, +j: U32, +x: U32, r: Array<U32> & U32) -> Array<U32> & Bool:
  (cs, +y) = r
  eq.next(U32.is_eq(x, y), k, i, j, cs)

def eq.c1(+k: Nat, +i: U32, +j: U32, r: Array<U32> & U32) -> Array<U32> & Bool:
  (cs, +x) = r
  eq.c2(k, i, j, x, cs[j])

# cs[i, i + k) = cs[j, j + k)
def eq.loop(+k: Nat, +i: U32, +j: U32, cs: Array<U32>) -> Array<U32> & Bool:
  match k:
    case 0n:
      (cs, True{})
    case 1n+p:
      eq.c1(p, i, j, cs[i])

def eq.fin(ids: Array<U32>, r: Array<U32> & Bool) -> TX & Bool:
  (cs, b) = r
  (TX{ids, cs}, b)

def eq.len(same: Bool, +a: U32, +c: U32, +len: U32, ids: Array<U32>, cs: Array<U32>) -> TX & Bool:
  match same:
    case True{}:
      eq.fin(ids, eq.loop(U32.to_nat(len), a, c, cs))
    case False{}:
      (TX{ids, cs}, False{})

def eq.d(+a: U32, +b: U32, +c: U32, cs: Array<U32>, r: Array<U32> & U32) -> TX & Bool:
  (ids, +d) = r
  eq.len(U32.is_eq((b - a : U32), (d - c : U32)), a, c, (b - a : U32), ids, cs)

def eq.cc(+a: U32, +b: U32, +y: U32, cs: Array<U32>, r: Array<U32> & U32) -> TX & Bool:
  (ids, +c) = r
  eq.d(a, b, c, cs, ids[(2 * y + 1 : U32)])

def eq.b(+a: U32, +y: U32, cs: Array<U32>, r: Array<U32> & U32) -> TX & Bool:
  (ids, +b) = r
  eq.cc(a, b, y, cs, ids[(2 * y : U32)])

def eq.a(+x: U32, +y: U32, cs: Array<U32>, r: Array<U32> & U32) -> TX & Bool:
  (ids, +a) = r
  eq.b(a, y, cs, ids[(2 * x + 1 : U32)])

# op= on tokens x and y
def eq(+x: U32, +y: U32, t: TX) -> TX & Bool:
  TX{ids, cs} = t
  eq.a(x, y, cs, ids[(2 * x : U32)])

# CountingSort.sort, the blocked path, of the tokens by ithKeyBucket
# -----------------------------------------------------------------

# the tokens, Out, Counts
type BS is Type:
  BS{x: TX, b: Array<U32>, c: Array<U32>}

def bs.mk(fx: TX & TX, fb: Array<U32> & Array<U32>, fc: Array<U32> & Array<U32>) -> BS & BS:
  (x0, x1) = fx
  (b0, b1) = fb
  (c0, c1) = fc
  (BS{x0, b0, c0}, BS{x1, b1, c1})

def bs.split(t: BS) -> BS & BS:
  BS{x, b, c} = t
  bs.mk(tx.split(x), Array.fork(U32, b), Array.fork(U32, c))

def bs.join(l: BS, r: BS) -> BS:
  BS{x0, b0, c0} = l
  BS{x1, b1, c1} = r
  BS{tx.join(x0, x1), Array.join(U32, b0, b1), Array.join(U32, c0, c1)}

def bkey.fin(+mask: U32, r: TX & U32) -> TX & U32:
  (x, +w) = r
  (x, U32.and(hash(w), mask))

# getBucket of token t: hash1 t, masked
def bkey(+t: U32, +mask: U32, x: TX) -> TX & U32:
  bkey.fin(mask, word(t, x))

# n, block size, padded buckets, the mask
type CE is Data:
  CE{n: U32, bs: U32, nbp: U32, mask: U32}

def zero(+k: Nat, +i: U32, c: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      c
    case 1n+p:
      zero(p, (i + 1 : U32), c[i] <- 0)

def inc(+i: U32, r: Array<U32> & U32) -> Array<U32>:
  (c, +x) = r
  c[i] <- (x + 1 : U32)

type XC is Type:
  XC{x: TX, c: Array<U32>}

@unsafe
def count.k(+k: Nat, +j: U32, +co: U32, +mask: U32, c: Array<U32>, r: TX & U32) -> XC:
  (x, +key) = r
  count(k, (j + 1 : U32), co, mask, x, inc((co + key : U32), c[(co + key : U32)]))

# Counts[Keys j] += 1 over [j, j + k)
def count(+k: Nat, +j: U32, +co: U32, +mask: U32, x: TX, c: Array<U32>) -> XC:
  match k:
    case 0n:
      XC{x, c}
    case 1n+p:
      count.k(p, j, co, mask, c, bkey(j, mask, x))

@unsafe
def excl.put(+k: Nat, +i: U32, +s: U32, r: Array<U32> & U32) -> Array<U32>:
  (c, +t) = r
  excl(k, (i + 1 : U32), (s + t : U32), c[i] <- s)

# Counts[i] = s; s + Counts[i], over [i, i + k)
def excl(+k: Nat, +i: U32, +s: U32, c: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      c
    case 1n+p:
      excl.put(p, i, s, c[i])

@unsafe
def back.put(+k: Nat, +i: U32, +s: U32, r: Array<U32> & U32) -> Array<U32>:
  (c, +t) = r
  back(k, (i + 1 : U32), t, c[i] <- (t - s : U32))

# Counts[i] = Counts[i] - s, s the old Counts[i], over [i, i + k)
def back(+k: Nat, +i: U32, +s: U32, c: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      c
    case 1n+p:
      back.put(p, i, s, c[i])

@unsafe
def dist.pos(+k: Nat, +j: U32, +st: U32, +co: U32, +mask: U32, +ci: U32, x: TX, b: Array<U32>, r: Array<U32> & U32) -> BS:
  (c, +pos) = r
  dist(k, (j + 1 : U32), st, co, mask, BS{x, b[(st + pos : U32)] <- j, c[ci] <- (pos + 1 : U32)})

@unsafe
def dist.k(+k: Nat, +j: U32, +st: U32, +co: U32, +mask: U32, b: Array<U32>, c: Array<U32>, r: TX & U32) -> BS:
  (x, +key) = r
  dist.pos(k, j, st, co, mask, (co + key : U32), x, b, c[(co + key : U32)])

# j in [j, j + k): Out[Counts[Keys j]++] = token j
def dist(+k: Nat, +j: U32, +st: U32, +co: U32, +mask: U32, t: BS) -> BS:
  match k:
    case 0n:
      t
    case 1n+p:
      BS{x, b, c} = t
      dist.k(p, j, st, co, mask, b, c, bkey(j, mask, x))

def blk.back(+nbp: U32, +co: U32, t: BS) -> BS:
  BS{x, b, c} = t
  BS{x, b, back(U32.to_nat(nbp), co, 0, c)}

def blk.excl(+nbp: U32, +co: U32, b: Array<U32>, t: XC) -> BS:
  XC{x, c} = t
  BS{x, b, excl(U32.to_nat(nbp), co, 0, c)}

# block i: seqSortInternal of tokens [st, st + len) into Out, counts at co
def blk(+e: CE, +i: U32, +hi: U32, t: BS) -> BS:
  match e:
    case CE{+n, +bs, +nbp, +mask}:
      BS{x, b, c} = t
      +st = U32.min((i * bs : U32), n)
      +len = (U32.min(((i + 1) * bs : U32), n) - st : U32)
      +co = (i * nbp : U32)
      blk.back(nbp, co, dist(U32.to_nat(len), st, st, co, mask, blk.excl(nbp, co, b, count(U32.to_nat(len), st, co, mask, x, zero(U32.to_nat(nbp), co, c)))))
# matrixDandC
# -----------

# rows, cols
type RC is Data:
  RC{rows: U32, cols: U32}

# r (rs, rl, cs, cl): the base case below thr cells, else the longer side halved
@unsafe
def mdc(~T: Type, ~split: T -> T & T, ~join: T -> T -> T, ~base: @+e:RC -> @+rs:U32 -> @+rl:U32 -> @+cs:U32 -> @+cl:U32 -> T -> T, small: Bool, cols: Bool, +e: RC, +thr: U32, +rs: U32, +rl: U32, +cs: U32, +cl: U32, t: T) -> T:
  match small cols:
    case True{} _:
      base(e, rs, rl, cs, cl, t)
    case False{} True{}:
      +h = U32.shr(cl)
      pair.go(T, T, T, split(t), t0 => t1 => (
        x y = mdc(T, split, join, base, U32.is_lt((rl * h : U32), thr), U32.is_gt(h, rl), e, thr, rs, rl, cs, h, t0) mdc(T, split, join, base, U32.is_lt((rl * (cl - h) : U32), thr), U32.is_gt((cl - h : U32), rl), e, thr, rs, rl, (cs + h : U32), (cl - h : U32), t1)
        join(x, y)))
    case False{} False{}:
      +h = U32.shr(rl)
      pair.go(T, T, T, split(t), t0 => t1 => (
        x y = mdc(T, split, join, base, U32.is_lt((h * cl : U32), thr), U32.is_gt(cl, h), e, thr, rs, h, cs, cl, t0) mdc(T, split, join, base, U32.is_lt(((rl - h) * cl : U32), thr), U32.is_gt(cl, (rl - h : U32)), e, thr, (rs + h : U32), (rl - h : U32), cs, cl, t1)
        join(x, y)))

# transpose: R[j * rows + i] = S[i * cols + j], over Two{S, R}
@unsafe
def tr.w(+k: Nat, +i: U32, +j: U32, +e: RC, r: Array<U32>, q: Array<U32> & U32) -> Two:
  match e:
    case RC{+rows, +cols}:
      (s, +x) = q
      tr.cols(k, i, (j + 1 : U32), e, Two{s, r[(j * rows + i : U32)] <- x})

def tr.cols(+k: Nat, +i: U32, +j: U32, +e: RC, t: Two) -> Two:
  match k:
    case 0n:
      t
    case 1n+p:
      match e:
        case RC{+rows, +cols}:
          Two{s, r} = t
          tr.w(p, i, j, e, r, s[(i * cols + j : U32)])

def tr.rows(+k: Nat, +i: U32, +cs: U32, +cl: U32, +e: RC, t: Two) -> Two:
  match k:
    case 0n:
      t
    case 1n+p:
      tr.rows(p, (i + 1 : U32), cs, cl, e, tr.cols(U32.to_nat(cl), i, cs, e, t))

def tr.base(+e: RC, +rs: U32, +rl: U32, +cs: U32, +cl: U32, t: Two) -> Two:
  tr.rows(U32.to_nat(rl), rs, cs, cl, e, t)

# transposeBlocks, over Q5{B, the source offsets, the dest offsets, the counts, C}
type Q5 is Type:
  Q5{b: Array<U32>, so: Array<U32>, dof: Array<U32>, c: Array<U32>, r: Array<U32>}

def q5.mk(fa: Array<U32> & Array<U32>, fb: Array<U32> & Array<U32>, fc: Array<U32> & Array<U32>, fd: Array<U32> & Array<U32>, fe: Array<U32> & Array<U32>) -> Q5 & Q5:
  (a0, a1) = fa
  (b0, b1) = fb
  (c0, c1) = fc
  (d0, d1) = fd
  (e0, e1) = fe
  (Q5{a0, b0, c0, d0, e0}, Q5{a1, b1, c1, d1, e1})

def q5.split(q: Q5) -> Q5 & Q5:
  Q5{a, b, c, d, e} = q
  q5.mk(Array.fork(U32, a), Array.fork(U32, b), Array.fork(U32, c), Array.fork(U32, d), Array.fork(U32, e))

def q5.join(l: Q5, r: Q5) -> Q5:
  Q5{a0, b0, c0, d0, e0} = l
  Q5{a1, b1, c1, d1, e1} = r
  Q5{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1), Array.join(U32, e0, e1)}

@unsafe
def run.put(+k: Nat, +pa: U32, +pb: U32, r: Array<U32>, q: Array<U32> & U32) -> Two:
  (b, +x) = q
  run.copy(k, (pa + 1 : U32), (pb + 1 : U32), Two{b, r[pb] <- x})

# R[pb + k] = B[pa + k], k < l
def run.copy(+k: Nat, +pa: U32, +pb: U32, t: Two) -> Two:
  match k:
    case 0n:
      t
    case 1n+p:
      Two{b, r} = t
      run.put(p, pa, pb, r, b[pa])

@unsafe
def tb.fin(+k: Nat, +i: U32, +j: U32, +e: RC, so: Array<U32>, dof: Array<U32>, c: Array<U32>, t: Two) -> Q5:
  Two{b, r} = t
  tb.cols(k, i, (j + 1 : U32), e, Q5{b, so, dof, c, r})

def tb.l(+k: Nat, +i: U32, +j: U32, +e: RC, +pa: U32, +pb: U32, b: Array<U32>, so: Array<U32>, dof: Array<U32>, r: Array<U32>, q: Array<U32> & U32) -> Q5:
  match e:
    case RC{+rows, +cols}:
      (c, +l) = q
      tb.fin(k, i, j, e, so, dof, c, run.copy(U32.to_nat(l), pa, pb, Two{b, r}))

def tb.pb(+k: Nat, +i: U32, +j: U32, +e: RC, +pa: U32, b: Array<U32>, so: Array<U32>, c: Array<U32>, r: Array<U32>, q: Array<U32> & U32) -> Q5:
  match e:
    case RC{+rows, +cols}:
      (dof, +pb) = q
      tb.l(k, i, j, e, pa, pb, b, so, dof, r, c[(i * cols + j : U32)])

def tb.pa(+k: Nat, +i: U32, +j: U32, +e: RC, b: Array<U32>, dof: Array<U32>, c: Array<U32>, r: Array<U32>, q: Array<U32> & U32) -> Q5:
  match e:
    case RC{+rows, +cols}:
      (so, +pa) = q
      tb.pb(k, i, j, e, pa, b, so, c, r, dof[(j * rows + i : U32)])

def tb.cols(+k: Nat, +i: U32, +j: U32, +e: RC, q: Q5) -> Q5:
  match k:
    case 0n:
      q
    case 1n+p:
      match e:
        case RC{+rows, +cols}:
          Q5{b, so, dof, c, r} = q
          tb.pa(p, i, j, e, b, dof, c, r, so[(i * cols + j : U32)])

def tb.rows(+k: Nat, +i: U32, +cs: U32, +cl: U32, +e: RC, q: Q5) -> Q5:
  match k:
    case 0n:
      q
    case 1n+p:
      tb.rows(p, (i + 1 : U32), cs, cl, e, tb.cols(U32.to_nat(cl), i, cs, e, q))

def tb.base(+e: RC, +rs: U32, +rl: U32, +cs: U32, +cl: U32, q: Q5) -> Q5:
  tb.rows(U32.to_nat(rl), rs, cs, cl, e, q)

# The bucket offsets
# ------------------

# n, the bucket count, the blocks
type BE is Data:
  BE{n: U32, nb: U32, bl: U32}

def off.at(last: Bool, +n: U32, +k: U32, d: Array<U32>) -> Array<U32> & U32:
  match last:
    case True{}:
      (d, n)
    case False{}:
      d[k]

@unsafe
def off.put(+k: Nat, +i: U32, +e: BE, o: Array<U32>, r: Array<U32> & U32) -> Two:
  (d, +x) = r
  off.loop(k, (i + 1 : U32), e, Two{d, o[i] <- x})

# bucketOffsets over Two{destOffsets, offsets}: i = numBuckets then n, else
# destOffsets[i * numBlocks]
def off.loop(+k: Nat, +i: U32, +e: BE, t: Two) -> Two:
  match k:
    case 0n:
      t
    case 1n+p:
      match e:
        case BE{+n, +nb, +bl}:
          Two{d, o} = t
          off.put(p, i, e, o, off.at(U32.is_eq(i, nb), n, (i * bl : U32), d))

def off.body(+e: BE, +lo: U32, +hi: U32, t: Two) -> Two:
  off.loop(U32.to_nat((hi - lo : U32)), lo, e, t)

# serialHistogram
# ---------------

# the bucketed tokens, the tokens, the table
type HS is Type:
  HS{r: Array<U32>, x: TX, t: Array<U32>}

type XT is Type:
  XT{x: TX, t: Array<U32>}

@unsafe
def probe.eq(+i: U32, +y: U32, +mask: U32, t: Array<U32>, q: TX & Bool) -> XT & Bool:
  (x, same) = q
  match same:
    case True{}:
      (XT{x, t}, False{})
    case False{}:
      probe(U32.and((i + 1 : U32), mask), y, mask, x, t)

@unsafe
def probe.at(empty: Bool, +i: U32, +y: U32, +v: U32, +mask: U32, x: TX, t: Array<U32>) -> XT & Bool:
  match empty:
    case True{}:
      (XT{x, t[i] <- y}, True{})
    case False{}:
      probe.eq(i, y, mask, t, eq(v, y, x))

@unsafe
def probe.r(+i: U32, +y: U32, +mask: U32, x: TX, q: Array<U32> & U32) -> XT & Bool:
  (t, +v) = q
  probe.at(U32.is_eq(v, 4294967295), i, y, v, mask, x, t)

# insert's probe i of token y: true when y was not in the table
@unsafe
def probe(+i: U32, +y: U32, +mask: U32, x: TX, t: Array<U32>) -> XT & Bool:
  probe.r(i, y, mask, x, t[i])

@unsafe
def hist.done(+k: Nat, +j: U32, +mask: U32, +c: U32, r: Array<U32>, q: XT & Bool) -> HS & U32:
  (xt, ins) = q
  XT{x, t} = xt
  hist(k, (j + 1 : U32), mask, (c + Bool.to_u32(ins) : U32), HS{r, x, t})

@unsafe
def hist.w(+k: Nat, +j: U32, +mask: U32, +c: U32, +y: U32, r: Array<U32>, t: Array<U32>, q: TX & U32) -> HS & U32:
  (x, +w) = q
  hist.done(k, j, mask, c, r, probe(U32.and(hash((w + 1111111 : U32)), mask), y, mask, x, t))

@unsafe
def hist.r(+k: Nat, +j: U32, +mask: U32, +c: U32, x: TX, t: Array<U32>, q: Array<U32> & U32) -> HS & U32:
  (r, +y) = q
  hist.w(k, j, mask, c, y, r, t, word(y, x))

# inserts bucketed[j, j + k); c counts the new keys
@unsafe
def hist(+k: Nat, +j: U32, +mask: U32, +c: U32, s: HS) -> HS & U32:
  match k:
    case 0n:
      (s, c)
    case 1n+p:
      HS{r, x, t} = s
      hist.r(p, j, mask, c, x, t, r[j])

@unsafe
def comp.at(full: Bool, +k: Nat, +si: U32, +ti: U32, +v: U32, out: Array<U32>, t: Array<U32>) -> Array<U32>:
  match full:
    case True{}:
      comp(k, (si + 1 : U32), (ti + 1 : U32), out[ti] <- v, t)
    case False{}:
      comp(k, (si + 1 : U32), ti, out, t)

@unsafe
def comp.r(+k: Nat, +si: U32, +ti: U32, out: Array<U32>, q: Array<U32> & U32) -> Array<U32>:
  (t, +v) = q
  comp.at(U32.is_ne(v, 4294967295), k, si, ti, v, out, t)

# compactFilter: the keys of table slots [si, si + k), in order, from out[ti]
@unsafe
def comp(+k: Nat, +si: U32, +ti: U32, out: Array<U32>, t: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      out
    case 1n+p:
      comp.r(p, si, ti, out, t[si])

# The bucket tree
# ---------------

type BT is Type:
  Leaf{a: Array<U32>, n: U32}
  Node{c: U32, l: BT, r: BT}

def cnt(t: BT) -> BT & U32:
  match t:
    case Leaf{a, +n}:
      (Leaf{a, n}, n)
    case Node{+c, l, r}:
      (Node{c, l, r}, c)

# the bucketed tokens, the bucket offsets, the tokens
type TS is Type:
  TS{r: Array<U32>, o: Array<U32>, x: TX}

def ts.mk(fr: Array<U32> & Array<U32>, fo: Array<U32> & Array<U32>, fx: TX & TX) -> TS & TS:
  (r0, r1) = fr
  (o0, o1) = fo
  (x0, x1) = fx
  (TS{r0, o0, x0}, TS{r1, o1, x1})

def ts.split(s: TS) -> TS & TS:
  TS{r, o, x} = s
  ts.mk(Array.fork(U32, r), Array.fork(U32, o), tx.split(x))

def ts.join(l: TS, r: TS) -> TS:
  TS{r0, o0, x0} = l
  TS{r1, o1, x1} = r
  TS{Array.join(U32, r0, r1), Array.join(U32, o0, o1), tx.join(x0, x1)}

def leaf.fin(o: Array<U32>, +tn: U32, q: HS & U32) -> TS & BT:
  (s, +c) = q
  HS{r, x, t} = s
  (TS{r, o, x}, Leaf{comp(U32.to_nat(tn), 0, 0, Array.new(U32, depth(U32.max(c, 2)), 0), t), c})

def tn.at(small: Bool, +len: U32) -> U32:
  match small:
    case True{}:
      1
    case False{}:
      U32.shln(1, depth(len))

def leaf.go(+lo: U32, +hi: U32, +tn: U32, r: Array<U32>, x: TX, o: Array<U32>) -> TS & BT:
  leaf.fin(o, tn, hist(U32.to_nat((hi - lo : U32)), lo, (tn - 1 : U32), 0, HS{r, x, Array.new(U32, depth(U32.max(tn, 2)), 4294967295)}))

def leaf.hi(+lo: U32, r: Array<U32>, x: TX, q: Array<U32> & U32) -> TS & BT:
  (o, +hi) = q
  leaf.go(lo, hi, tn.at(U32.is_le((hi - lo : U32), 1), (hi - lo : U32)), r, x, o)

def leaf.lo(+b: U32, r: Array<U32>, x: TX, q: Array<U32> & U32) -> TS & BT:
  (o, +lo) = q
  leaf.hi(lo, r, x, o[(b + 1 : U32)])

# bucket b: serialHistogram eq hash2 of its tokens, then compactFilter 1024
def leaf(+b: U32, s: TS) -> TS & BT:
  TS{r, o, x} = s
  leaf.lo(b, r, x, o[b])

def tree.node(s: TS, l: BT & U32, r: BT & U32) -> TS & BT:
  (tl, +cl) = l
  (tr, +cr) = r
  (s, Node{(cl + cr : U32), tl, tr})

def tree.join(l: TS & BT, r: TS & BT) -> TS & BT:
  (sl, tl) = l
  (sr, tr) = r
  tree.node(ts.join(sl, sr), cnt(tl), cnt(tr))

# bucketTree's tree (lo, hi), hi > lo: ForkJoin.par at every split
@unsafe
def tree.at(one: Bool, +lo: U32, +hi: U32, s: TS) -> TS & BT:
  match one:
    case True{}:
      leaf(lo, s)
    case False{}:
      +mid = (lo + (hi - lo) / 2 : U32)
      pair.go(TS, TS, TS & BT, ts.split(s), a => b => (
        l r = tree(lo, mid, a) tree(mid, hi, b)
        tree.join(l, r)))

@unsafe
def tree(+lo: U32, +hi: U32, s: TS) -> TS & BT:
  tree.at(U32.is_eq((hi - lo : U32), 1), lo, hi, s)

# indexApp
# --------

@unsafe
def lc.put(+k: Nat, +i: U32, +o: U32, r: Array<U32>, q: Array<U32> & U32) -> Array<U32>:
  (a, +v) = q
  lc(k, (i + 1 : U32), o, a, r[(o + i : U32)] <- v)

# r[o + i] = a[i] over [i, i + k)
def lc(+k: Nat, +i: U32, +o: U32, a: Array<U32>, r: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      r
    case 1n+p:
      lc.put(p, i, o, r, a[i])

@unsafe
def app.node(+off: U32, q: BT & U32, r: BT, res: Array<U32>) -> Array<U32>:
  (l, +cl) = q
  pair.go(Array<U32>, Array<U32>, Array<U32>, Array.fork(U32, res), a => b => (
    x y = app(off, l, a) app((off + cl : U32), r, b)
    Array.join(U32, x, y)))

# indexApp 1024 (fn (i, x) => update (result, i, x)): the leaves copy their
# keys (chunkedfor, sequential), the nodes run their sides in parallel
@unsafe
def app(+off: U32, t: BT, res: Array<U32>) -> Array<U32>:
  match t:
    case Leaf{a, +n}:
      lc(U32.to_nat(n), 0, off, a, res)
    case Node{+c, l, r}:
      app.node(off, cnt(l), r, res)

# Output
# ------

@unsafe
def ck.h(+k: Nat, +i: U32, ids: Array<U32>, res: Array<U32>, r: Array<U32> & U32) -> U32:
  (cs, +h) = r
  ck(k, (i + 1 : U32), (h * 31 + 10 : U32), res, TX{ids, cs})

@unsafe
def ck.b(+k: Nat, +i: U32, +h: U32, +a: U32, res: Array<U32>, cs: Array<U32>, r: Array<U32> & U32) -> U32:
  (ids, +b) = r
  ck.h(k, i, ids, res, h.chars(U32.to_nat((b - a : U32)), a, h, cs))

@unsafe
def ck.a(+k: Nat, +i: U32, +h: U32, +y: U32, res: Array<U32>, cs: Array<U32>, r: Array<U32> & U32) -> U32:
  (ids, +a) = r
  ck.b(k, i, h, a, res, cs, ids[(2 * y + 1 : U32)])

@unsafe
def ck.y(+k: Nat, +i: U32, +h: U32, x: TX, r: Array<U32> & U32) -> U32:
  TX{ids, cs} = x
  (res, +y) = r
  ck.a(k, i, h, y, res, cs, ids[(2 * y : U32)])

# what dedup writes without --no-output, hashed: every token of the result,
# then a newline
@unsafe
def ck(+k: Nat, +i: U32, +h: U32, res: Array<U32>, x: TX) -> U32:
  match k:
    case 0n:
      h
    case 1n+p:
      ck.y(p, i, h, x, res[i])

def report(+m: U32, +u: U32, +h: U32) -> String:
  "tokens " ++ U32.show(m) ++ "\nunique " ++ U32.show(u) ++ "\ncheck " ++ U32.show(h)

# Driver
# ------

def dd.app(+m: U32, x: TX, q: BT & U32) -> String:
  (t, +u) = q
  report(m, u, ck(U32.to_nat(u), 0, 0, app(0, t, Array.new(U32, depth(U32.max(u, 2)), 0)), x))

def dd.tree(+m: U32, q: TS & BT) -> String:
  (s, t) = q
  TS{r, o, x} = s
  dd.app(m, x, cnt(t))

def dd.off(+e: BE, r: Array<U32>, x: TX, t: Two) -> String:
  match e:
    case BE{+n, +nb, +bl}:
      Two{d, o} = t
      dd.tree(n, tree(0, nb, TS{r, o, x}))

def dd.tb(+e: BE, x: TX, q: Q5) -> String:
  match e:
    case BE{+n, +nb, +bl}:
      Q5{b, so, dof, c, r} = q
      dd.off(e, r, x, pfor(~Two, ~BE, ~two.split, ~two.join, ~off.body, e, 5000, 0, (nb + 1 : U32), Two{dof, Array.new(U32, depth((nb + 1 : U32)), 0)}))

def dd.dof(+e: BE, +nbp: U32, x: TX, so: Array<U32>, b: Array<U32>, c: Array<U32>, r: Array<U32> & Array<U32>) -> String:
  match e:
    case BE{+n, +nb, +bl}:
      (tc, dof) = r
      dd.tb(e, x, mdc(~Q5, ~q5.split, ~q5.join, ~tb.base, U32.is_lt((bl * nbp : U32), 500), U32.is_gt(nbp, bl), RC{bl, nbp}, 500, 0, bl, 0, nbp, Q5{b, so, dof, c, Array.new(U32, depth(n), 0)}))

def dd.tr(+e: BE, +nbp: U32, x: TX, so: Array<U32>, b: Array<U32>, t: Two) -> String:
  match e:
    case BE{+n, +nb, +bl}:
      Two{c, tc} = t
      dd.dof(e, nbp, x, so, b, c, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~(+e => +i => t => t[i]), 0, 5000, 0, (bl * nbp : U32), tc))

def dd.so(+e: BE, +nbp: U32, x: TX, b: Array<U32>, r: Array<U32> & Array<U32>) -> String:
  match e:
    case BE{+n, +nb, +bl}:
      (c, so) = r
      dd.tr(e, nbp, x, so, b, mdc(~Two, ~two.split, ~two.join, ~tr.base, U32.is_lt((bl * nbp : U32), 8000), U32.is_gt(nbp, bl), RC{bl, nbp}, 8000, 0, bl, 0, nbp, Two{c, Array.new(U32, depth((bl * nbp : U32)), 0)}))

def dd.blocks(+e: BE, +nbp: U32, t: BS) -> String:
  match e:
    case BE{+n, +nb, +bl}:
      BS{x, b, c} = t
      dd.so(e, nbp, x, b, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~(+e => +i => t => t[i]), 0, 5000, 0, (bl * nbp : U32), c))

def bits.at(big: Bool, +l: U32) -> U32:
  match big:
    case True{}:
      (l - 17 : U32)
    case False{}:
      ((l - 7) / 2 : U32)

# dedup of m tokens: numBuckets = 2^(bucketBits + 1); CountingSort's blocked
# path with numBlocks = m div (numBuckets * 32) (at least 1: one block sorts
# as seqSort does)
def dedup(+m: U32, x: TX) -> String:
  +l = (1 + U32.from_nat(U32.log2(m)) : U32)
  +nb = U32.shln(1, U32.to_nat((bits.at(U32.is_ge(m, 134217728), l) + 1 : U32)))
  +nbp = U32.max(nb, 16)
  +bl = U32.max((m / (nb * 32) : U32), 1)
  +bs = ((m - 1) / bl + 1 : U32)
  dd.blocks(BE{m, nb, bl}, nbp, pfor(~BS, ~CE, ~bs.split, ~bs.join, ~blk, CE{m, bs, nbp, (nb - 1 : U32)}, 1, 0, bl, BS{x, Array.new(U32, depth(m), 0), Array.new(U32, depth((bl * nbp : U32)), 0)}))

def run.toks(+m: U32, t: Three) -> String:
  Three{s, ids, cs} = t
  dedup(m, TX{ids, cs})

def run.lines(+n: U32, f: FR<Array<U32>>) -> String:
  FR{s, ids, +c} = f
  +m = (c / 2 : U32)
  run.toks(m, pfor(~Three, ~U32, ~three.split, ~three.join, ~toks.body, 0, 1024, 0, m, Three{s, ids, Array.new(U32, depth(n), 0)}))

def run(+n: U32) -> String:
  run.lines(n, filter(~Array<U32>, ~U32, ~a.split, ~a.join, ~bnd, n, 10000, (n + 1 : U32), pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~text.body, 0, 5000, 0, n, Array.new(U32, depth(n), 0))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(96000000n, List.length(&1, String, args)))))
