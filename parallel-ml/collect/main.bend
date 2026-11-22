# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/collect/main.sml
# and CollectSort.sml (-impl sort, the default), with MPLLang/mpllib @ 06b8a55d60,
# lib/github.com/mpllang/mpllib/Mergesort.sml, Merge.sml, BinarySearch.sml,
# Quicksort.sml, SeqBasis.sml (filter, reduce) and Util.sml (hash32);
# deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# collect: sums the values of each key of n key-value pairs, n = 10,000,000
# times the number of command-line words, k = 1000 keys, seed 15210. Pair i is
# (hash(seed + 2i) mod k, (hash(seed + 2i + 1) mod 10^8) / 10^8), tabulated in
# parallel (grain 5000). CollectSort.collect: the pairs are sorted by key with
# mpllib's Mergesort.sort (halves sorted in parallel, parallel merges above
# 4000 elements, the dual-pivot quicksort on runs of at most 1024), the key
# boundaries are a SeqBasis.filter 1000, and every key's values are summed by a
# parallel reduce (ForkJoin.reducem, here SeqBasis.reduce 5000), the keys in
# parallel (ForkJoin.parform, here parfor 1). Prints what main.sml prints and a
# checksum of the whole result.
#
# A pair is two slots of one array: the key, and its value's numerator
# hash(seed + 2i + 1) mod 10^8 (the value is numerator / 10^8, in F32, where
# it is summed). The arrays are shared between the sides of every fork with
# Base's @unsafe Array.fork and Array.join; each side writes only its own slots.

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

# Arrays
# ------

def join2(l: Array<U32> & Array<U32>, r: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (la, lb) = l
  (ra, rb) = r
  (Array.join(U32, la, ra), Array.join(U32, lb, rb))

def flip(p: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (a, b) = p
  (b, a)

# Input
# -----

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

# gen_elem i, with seed 15210 and k = 1000
def gen.loop(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      +s = (15210 + 2 * i : U32)
      a = a[(2 * i : U32)] <- (hash(s) % 1000 : U32)
      gen.loop(p, (i + 1 : U32), a[(2 * i + 1 : U32)] <- (hash((s + 1 : U32)) % 100000000 : U32))

def gen.body(+e: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  gen.loop(U32.to_nat((hi - lo : U32)), lo, a)

# Copies (of pairs: element i is slots 2i and 2i + 1)
# ---------------------------------------------------

@unsafe
def copy.put(+k: Nat, +i: U32, +j: U32, dst: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (src, +x) = r
  copy.leaf(k, (i + 1 : U32), (j + 1 : U32), src, dst[j] <- x)

# src[i, i + k) to dst[j, j + k), slot by slot
@unsafe
def copy.leaf(+k: Nat, +i: U32, +j: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (src, dst)
    case 1n+p:
      copy.put(p, i, j, dst, src[i])

# elements src[i, i + k) to dst[j, j + k)
def copy.el(+i: U32, +j: U32, +k: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  copy.leaf(U32.to_nat((2 * k : U32)), (2 * i : U32), (2 * j : U32), src, dst)

# Util.foreach: a parallel for with grain 4096, over elements
@unsafe
def copy(+i: U32, +j: U32, +k: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  copy.at(U32.is_le(k, 4096), i, j, k, src, dst)

@unsafe
def copy.at(small: Bool, +i: U32, +j: U32, +k: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  match small:
    case True{}:
      copy.el(i, j, k, src, dst)
    case False{}:
      copy.fork(i, j, U32.shr(k), k, Array.fork(U32, src), Array.fork(U32, dst))

@unsafe
def copy.fork(+i: U32, +j: U32, +h: U32, +k: U32, fs: Array<U32> & Array<U32>, fd: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (s0, s1) = fs
  (d0, d1) = fd
  l r = copy(i, j, h, s0, d0) copy((i + h : U32), (j + h : U32), (k - h : U32), s1, d1)
  join2(l, r)

# Quicksort (mpllib's dual-pivot quicksort, sequential below its grain), on
# the keys of pairs
# --------------------------------------------------------------------------

def w.swap.put(+i: U32, +j: U32, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +y) = r
  a = a[i] <- y
  a[j] <- x

def w.swap.get(+i: U32, +j: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  w.swap.put(i, j, x, a[j])

def w.swap(+i: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  w.swap.get(i, j, a[i])

# swaps elements i and j
def swap(+i: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  w.swap((2 * i + 1 : U32), (2 * j + 1 : U32), w.swap((2 * i : U32), (2 * j : U32), a))

def w.rotate.put(+i: U32, +j: U32, +k: U32, +z: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  a = a[j] <- x
  a[i] <- z

def w.rotate.mid(+i: U32, +j: U32, +k: U32, +z: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +y) = r
  w.rotate.put(i, j, k, z, (a[k] <- y)[i])

def w.rotate.get(+i: U32, +j: U32, +k: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +z) = r
  w.rotate.mid(i, j, k, z, a[j])

def w.rotate(+i: U32, +j: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  w.rotate.get(i, j, k, a[k])

# same as swap(j, k); swap(i, j), on elements
def rotate(+i: U32, +j: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  w.rotate((2 * i + 1 : U32), (2 * j + 1 : U32), (2 * k + 1 : U32), w.rotate((2 * i : U32), (2 * j : U32), (2 * k : U32), a))

@unsafe
def ins.cmp(gt: Bool, +s: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  match gt:
    case True{}:
      ins.inner(s, (j - 1 : U32), swap(j, (j - 1 : U32), a))
    case False{}:
      a

@unsafe
def ins.pair(+s: U32, +j: U32, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +y) = r
  ins.cmp((x > y : U32), s, j, a)

@unsafe
def ins.read(+s: U32, +j: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  ins.pair(s, j, x, a[(2 * j : U32)])

@unsafe
def ins.step(at_start: Bool, +s: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  match at_start:
    case True{}:
      a
    case False{}:
      ins.read(s, j, a[(2 * (j - 1) : U32)])

# the inner loop: swaps element j down while key j - 1 > key j
@unsafe
def ins.inner(+s: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  ins.step(U32.is_eq(j, s), s, j, a)

def ins.outer(+k: Nat, +s: U32, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      ins.outer(p, s, (i + 1 : U32), ins.inner(s, i, a))

# insertion sort of elements [s, s + n)
def insert_sort(+s: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  ins.outer(U32.to_nat((U32.max(n, 1) - 1 : U32)), s, (s + 1 : U32), a)

def front.go(+k: Nat, +i: U32, +s: U32, +m: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      front.go(p, (i + 1 : U32), s, m, swap((s + i : U32), (s + m * (i + 1) : U32), a))

def two_pivots.small(gt: Bool, +s: U32, +e: U32, a: Array<U32>) -> Array<U32>:
  match gt:
    case True{}:
      swap(s, e, a)
    case False{}:
      a

def two_pivots.pair(+s: U32, +e: U32, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +y) = r
  two_pivots.small((x > y : U32), s, e, a)

def two_pivots.read(+s: U32, +e: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  two_pivots.pair(s, e, x, a[(2 * e : U32)])

def two_pivots.at(lt80: Bool, +s: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  match lt80:
    case True{}:
      two_pivots.read(s, (s + n - 1 : U32), a[(2 * s : U32)])
    case False{}:
      b = insert_sort(s, 5, front.go(5n, 0, s, (n / 6 : U32), a))
      swap((s + 3 : U32), (s + n - 1 : U32), swap((s + 1 : U32), s, b))

# puts the lesser pivot at s and the larger at s + n - 1
def two_pivots(+s: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  two_pivots.at((n < 80 : U32), s, n, a)

@unsafe
def right.at(gt: Bool, +r: U32, +p2: U32, a: Array<U32>) -> Array<U32> & U32:
  match gt:
    case True{}:
      right((r - 1 : U32), p2, a)
    case False{}:
      (a, r)

# the first element from r down whose key is not above p2
@unsafe
def right(+r: U32, +p2: U32, a: Array<U32>) -> Array<U32> & U32:
  right.read(r, p2, a[(2 * r : U32)])

@unsafe
def right.read(+r: U32, +p2: U32, q: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = q
  right.at((x > p2 : U32), r, p2, a)

type Split is Type:
  Split{a: Array<U32>, l: U32, m: U32}

@unsafe
def loop.r(+l: U32, +m: U32, +p1: U32, +p2: U32, r: Array<U32> & U32) -> Split:
  (a, +k) = r
  loop(l, m, k, p1, p2, a)

def loop.hi(lt: Bool, +l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, a: Array<U32>) -> Split:
  match lt:
    case True{}:
      loop.r((l + 1 : U32), (m + 1 : U32), p1, p2, right((r - 1 : U32), p2, rotate(l, m, r, a)))
    case False{}:
      loop.r(l, (m + 1 : U32), p1, p2, right((r - 1 : U32), p2, swap(m, r, a)))

def loop.hi.read(+l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, q: Array<U32> & U32) -> Split:
  (a, +z) = q
  loop.hi((z < p1 : U32), l, m, r, p1, p2, a)

@unsafe
def loop.mid(gt: Bool, +l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, a: Array<U32>) -> Split:
  match gt:
    case True{}:
      loop.hi.read(l, m, r, p1, p2, a[(2 * r : U32)])
    case False{}:
      loop(l, (m + 1 : U32), r, p1, p2, a)

@unsafe
def loop.lo(lt: Bool, +x: U32, +l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, a: Array<U32>) -> Split:
  match lt:
    case True{}:
      loop((l + 1 : U32), (m + 1 : U32), r, p1, p2, swap(m, l, a))
    case False{}:
      loop.mid((x > p2 : U32), l, m, r, p1, p2, a)

def loop.read(+l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, q: Array<U32> & U32) -> Split:
  (a, +x) = q
  loop.lo((x < p1 : U32), x, l, m, r, p1, p2, a)

def loop.at(done: Bool, +l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, a: Array<U32>) -> Split:
  match done:
    case True{}:
      Split{a, l, m}
    case False{}:
      loop.read(l, m, r, p1, p2, a[(2 * m : U32)])

# split3's loop: [s + 1, l) below p1, [l, m) between, (r, e) above p2
@unsafe
def loop(+l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, a: Array<U32>) -> Split:
  loop.at((m > r : U32), l, m, r, p1, p2, a)

@unsafe
def qsort.mid(go: Bool, +l: U32, +m: U32, a: Array<U32>) -> Array<U32>:
  match go:
    case True{}:
      qsort(l, (m - l : U32), a)
    case False{}:
      a

@unsafe
def qsort.split(+s: U32, +n: U32, +lt: Bool, q: Split) -> Array<U32>:
  Split{a, +l, +m} = q
  qsort(m, (s + n - m : U32), qsort.mid(lt, l, m, qsort(s, (l - s : U32), a)))

def qsort.r(+s: U32, +n: U32, +p1: U32, +p2: U32, q: Array<U32> & U32) -> Array<U32>:
  (a, +r) = q
  qsort.split(s, n, (p1 < p2 : U32), loop((s + 1 : U32), (s + 1 : U32), r, p1, p2, a))

def qsort.p2(+s: U32, +n: U32, +p1: U32, q: Array<U32> & U32) -> Array<U32>:
  (a, +p2) = q
  qsort.r(s, n, p1, p2, right((s + n - 2 : U32), p2, a))

def qsort.p1(+s: U32, +n: U32, q: Array<U32> & U32) -> Array<U32>:
  (a, +p1) = q
  qsort.p2(s, n, p1, a[(2 * (s + n - 1) : U32)])

def qsort.at(small: Bool, +s: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      insert_sort(s, n, a)
    case False{}:
      qsort.p1(s, n, two_pivots(s, n, a)[(2 * s : U32)])

# qsort (s, n): sorts elements [s, s + n) in place by key
@unsafe
def qsort(+s: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  qsort.at((n < 16 : U32), s, n, a)

# Merge
# -----

@unsafe
def bsearch.at(c: Cmp, +lo: U32, +mid: U32, +hi: U32, +x: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case LT{}:
      bsearch(lo, mid, x, a)
    case EQ{}:
      (a, mid)
    case GT{}:
      bsearch((mid + 1 : U32), hi, x, a)

@unsafe
def bsearch.go(empty: Bool, +lo: U32, +hi: U32, +x: U32, a: Array<U32>) -> Array<U32> & U32:
  match empty:
    case True{}:
      (a, lo)
    case False{}:
      +mid = (lo + U32.shr((hi - lo : U32)) : U32)
      bsearch.read(lo, mid, hi, x, a[(2 * mid : U32)])

@unsafe
def bsearch.read(+lo: U32, +mid: U32, +hi: U32, +x: U32, q: Array<U32> & U32) -> Array<U32> & U32:
  (a, +p) = q
  bsearch.at(U32.cmp(x, p), lo, mid, hi, x, a)

# BinarySearch.search over elements [lo, hi): an index of key x, or where it
# would go
@unsafe
def bsearch(+lo: U32, +hi: U32, +x: U32, a: Array<U32>) -> Array<U32> & U32:
  bsearch.go(U32.is_eq(lo, hi), lo, hi, x, a)

@unsafe
def mloop.next(+i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, p: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (src, dst) = p
  mloop(i1, e1, i2, e2, j, src, dst)

def mloop.pick(lt: Bool, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  match lt:
    case True{}:
      mloop.next((i1 + 1 : U32), e1, i2, e2, (j + 1 : U32), copy.el(i1, j, 1, src, dst))
    case False{}:
      mloop.next(i1, e1, (i2 + 1 : U32), e2, (j + 1 : U32), copy.el(i2, j, 1, src, dst))

def mloop.x2(+x1: U32, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, dst: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (src, +x2) = r
  mloop.pick((x1 < x2 : U32), i1, e1, i2, e2, j, src, dst)

def mloop.x1(+i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, dst: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (src, +x1) = r
  mloop.x2(x1, i1, e1, i2, e2, j, dst, src[(2 * i2 : U32)])

def mloop.at(d1: Bool, d2: Bool, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  match d1 d2:
    case True{} _:
      copy.el(i2, j, (e2 - i2 : U32), src, dst)
    case False{} True{}:
      copy.el(i1, j, (e1 - i1 : U32), src, dst)
    case False{} False{}:
      mloop.x1(i1, e1, i2, e2, j, dst, src[(2 * i1 : U32)])

# Merge.writeMergeSerial: src[i1, e1) and src[i2, e2) into dst from j
@unsafe
def mloop(+i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  mloop.at(U32.is_eq(i1, e1), U32.is_eq(i2, e2), i1, e1, i2, e2, j, src, dst)

@unsafe
def merge.fork(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, +mid1: U32, +q: U32, +mid2: U32, +k: U32, fs: Array<U32> & Array<U32>, fd: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (s0, s1) = fs
  (d0, d1) = fd
  l r = merge(i1, mid1, i2, mid2, j, s0, d0) merge((i1 + mid1 + 1 : U32), (n1 - mid1 - 1 : U32), q, (n2 - mid2 : U32), (k + 1 : U32), s1, d1)
  join2(l, r)

@unsafe
def merge.put(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, +mid1: U32, +q: U32, +mid2: U32, +k: U32, p: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (src, dst) = p
  merge.fork(i1, n1, i2, n2, j, mid1, q, mid2, k, Array.fork(U32, src), Array.fork(U32, dst))

@unsafe
def merge.split(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, +mid1: U32, dst: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (src, +q) = r
  +mid2 = (q - i2 : U32)
  +k = (j + mid1 + mid2 : U32)
  merge.put(i1, n1, i2, n2, j, mid1, q, mid2, k, copy.el((i1 + mid1 : U32), k, 1, src, dst))

def merge.pivot(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, +mid1: U32, dst: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (src, +pivot) = r
  merge.split(i1, n1, i2, n2, j, mid1, dst, bsearch(i2, (i2 + n2 : U32), pivot, src))

def merge.at(small: Bool, empty: Bool, +i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  match small empty:
    case True{} _:
      mloop(i1, (i1 + n1 : U32), i2, (i2 + n2 : U32), j, src, dst)
    case False{} True{}:
      copy(i2, j, n2, src, dst)
    case False{} False{}:
      +mid1 = U32.shr(n1)
      merge.pivot(i1, n1, i2, n2, j, mid1, dst, src[(2 * (i1 + mid1) : U32)])

# Merge.writeMerge: src[i1, i1 + n1) and src[i2, i2 + n2), both sorted, into
# dst from j; returns (src, dst)
@unsafe
def merge(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  merge.at((n1 + n2 <= 4000 : U32), U32.is_zero(n1), i1, n1, i2, n2, j, src, dst)

@unsafe
def merge.pair(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, p: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (src, dst) = p
  merge(i1, n1, i2, n2, j, src, dst)

# Mergesort
# ---------

@unsafe
def sip.at(small: Bool, +o: U32, +n: U32, s: Array<U32>, t: Array<U32>) -> Array<U32> & Array<U32>:
  match small:
    case True{}:
      (qsort(o, n, s), t)
    case False{}:
      sip.fork(o, U32.shr(n), n, Array.fork(U32, s), Array.fork(U32, t))

@unsafe
def sip.fork(+o: U32, +h: U32, +n: U32, fs: Array<U32> & Array<U32>, ft: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (s0, s1) = fs
  (t0, t1) = ft
  l r = write_sort(o, h, s0, t0) write_sort((o + h : U32), (n - h : U32), s1, t1)
  flip(merge.pair(o, h, (o + h : U32), (n - h : U32), o, flip(join2(l, r))))

# sortInPlace': sorts s[o, o + n) in place, with t[o, o + n) as scratch
@unsafe
def sort_in_place(+o: U32, +n: U32, s: Array<U32>, t: Array<U32>) -> Array<U32> & Array<U32>:
  sip.at((n <= 1024 : U32), o, n, s, t)

def ws.leaf(+o: U32, +n: U32, p: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (s, t) = p
  (s, qsort(o, n, t))

@unsafe
def ws.at(small: Bool, +o: U32, +n: U32, s: Array<U32>, t: Array<U32>) -> Array<U32> & Array<U32>:
  match small:
    case True{}:
      ws.leaf(o, n, copy(o, o, n, s, t))
    case False{}:
      ws.fork(o, U32.shr(n), n, Array.fork(U32, s), Array.fork(U32, t))

@unsafe
def ws.fork(+o: U32, +h: U32, +n: U32, fs: Array<U32> & Array<U32>, ft: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (s0, s1) = fs
  (t0, t1) = ft
  l r = sort_in_place(o, h, s0, t0) sort_in_place((o + h : U32), (n - h : U32), s1, t1)
  merge.pair(o, h, (o + h : U32), (n - h : U32), o, join2(l, r))

# writeSort: sorts s[o, o + n) into t[o, o + n), destroying s's slice
@unsafe
def write_sort(+o: U32, +n: U32, s: Array<U32>, t: Array<U32>) -> Array<U32> & Array<U32>:
  ws.at((n <= 1024 : U32), o, n, s, t)

def sort.fin(p: Array<U32> & Array<U32>) -> Array<U32>:
  (res, tmp) = p
  res


def sort.go(+n: U32, p: Array<U32> & Array<U32>) -> Array<U32>:
  (inp, res) = p
  sort.fin(sort_in_place(0, n, res, Array.new(U32, depth((2 * n : U32)), 0)))

# Mergesort.sort: the input is copied into the result, sorted in place
def sort(+n: U32, input: Array<U32>) -> Array<U32>:
  sort.go(n, copy(0, 0, n, input, Array.new(U32, depth((2 * n : U32)), 0)))

# CollectSort
# -----------

def bnd.cmp(+i: U32, +x: U32, r: Array<U32> & U32) -> Array<U32> & U32 & Bool:
  (s, +y) = r
  (s, (i, U32.is_ne(x, y)))

def bnd.prev(+i: U32, r: Array<U32> & U32) -> Array<U32> & U32 & Bool:
  (s, +x) = r
  bnd.cmp(i, x, s[(2 * i : U32)])

def bnd.at(first: Bool, +i: U32, s: Array<U32>) -> Array<U32> & U32 & Bool:
  match first:
    case True{}:
      (s, (i, True{}))
    case False{}:
      bnd.prev(i, s[(2 * (i - 1) : U32)])

# i = 0 orelse key i - 1 <> key i, the index as the value
def bnd(+e: U32, +i: U32, s: Array<U32>) -> Array<U32> & U32 & Bool:
  bnd.at(U32.is_zero(i), i, s)

# the sorted pairs and a sum
type AF is Type:
  AF{a: Array<U32>, v: F32}

def af.join(l: AF, r: AF) -> AF:
  AF{a0, +v0} = l
  AF{a1, +v1} = r
  AF{Array.join(U32, a0, a1), (v0 + v1 : F32)}

@unsafe
def fold.add(+k: Nat, +j: U32, +b: F32, r: Array<U32> & U32) -> AF:
  (s, +x) = r
  fold(k, (j + 1 : U32), (b + U32.to_f32(x) / 100000000.0 : F32), s)

# SeqBasis.foldl op+ b over the values of elements [j, j + k)
@unsafe
def fold(+k: Nat, +j: U32, +b: F32, s: Array<U32>) -> AF:
  match k:
    case 0n:
      AF{s, b}
    case 1n+p:
      fold.add(p, j, b, s[(2 * j + 1 : U32)])

# a reduce's range
type LH is Data:
  LH{lo: U32, hi: U32}

# block b of SeqBasis.reduce 5000 over (lo, hi)
def red.leaf(+e: LH, +b: U32, s: Array<U32>) -> AF:
  match e:
    case LH{+lo, +hi}:
      +st = (lo + b * 5000 : U32)
      fold(U32.to_nat((U32.min((st + 5000 : U32), hi) - st : U32)), st, 0.0, s)

def red.at(small: Bool, +lo: U32, +hi: U32, s: Array<U32>) -> AF:
  match small:
    case True{}:
      fold(U32.to_nat((hi - lo : U32)), lo, 0.0, s)
    case False{}:
      pred(~Array<U32>, ~LH, ~AF, ~a.split, ~red.leaf, ~af.join, LH{lo, hi}, 0, (1 + (hi - lo - 1) / 5000 : U32), s)

# ForkJoin.reducem V.combine V.zero (lo, hi) value: SeqBasis.reduce 5000
def red(+lo: U32, +hi: U32, s: Array<U32>) -> AF:
  red.at(U32.is_le((hi - lo : U32), 5000), lo, hi, s)

# the sorted pairs, the boundaries, the output keys and values
type CO is Type:
  CO{s: Array<U32>, ids: Array<U32>, ok: Array<U32>, ov: Array<F32>}

def co.mk(fs: Array<U32> & Array<U32>, fi: Array<U32> & Array<U32>, fk: Array<U32> & Array<U32>, fv: Array<F32> & Array<F32>) -> CO & CO:
  (s0, s1) = fs
  (i0, i1) = fi
  (k0, k1) = fk
  (v0, v1) = fv
  (CO{s0, i0, k0, v0}, CO{s1, i1, k1, v1})

def co.split(c: CO) -> CO & CO:
  CO{s, ids, ok, ov} = c
  co.mk(Array.fork(U32, s), Array.fork(U32, ids), Array.fork(U32, ok), Array.fork(F32, ov))

def co.join(l: CO, r: CO) -> CO:
  CO{s0, i0, k0, v0} = l
  CO{s1, i1, k1, v1} = r
  CO{Array.join(U32, s0, s1), Array.join(U32, i0, i1), Array.join(U32, k0, k1), Array.join(F32, v0, v1)}

# n, the number of boundaries
type NB is Data:
  NB{n: U32, nb: U32}

def make.v(+i: U32, ids: Array<U32>, ok: Array<U32>, ov: Array<F32>, r: AF) -> CO:
  AF{s, +v} = r
  CO{s, ids, ok, Array.set(F32, ov, i, v)}

def make.k(+i: U32, +st: U32, +en: U32, ids: Array<U32>, ok: Array<U32>, ov: Array<F32>, r: Array<U32> & U32) -> CO:
  (s, +k) = r
  make.v(i, ids, ok[i] <- k, ov, red(st, en, s))

def make.end(last: Bool, +n: U32, +i: U32, ids: Array<U32>) -> Array<U32> & U32:
  match last:
    case True{}:
      (ids, n)
    case False{}:
      ids[(i + 1 : U32)]

def make.en(+i: U32, +st: U32, s: Array<U32>, ok: Array<U32>, ov: Array<F32>, r: Array<U32> & U32) -> CO:
  (ids, +en) = r
  make.k(i, st, en, ids, ok, ov, s[(2 * st : U32)])

def make.st(+e: NB, +i: U32, s: Array<U32>, ok: Array<U32>, ov: Array<F32>, r: Array<U32> & U32) -> CO:
  match e:
    case NB{+n, +nb}:
      (ids, +st) = r
      make.en(i, st, s, ok, ov, make.end(U32.is_eq((i + 1 : U32), nb), n, i, ids))

# output[i] = make i: (key of the first, the reduce of the values)
def make(+e: NB, +i: U32, +hi: U32, c: CO) -> CO:
  CO{s, ids, ok, ov} = c
  make.st(e, i, s, ok, ov, ids[i])

# Output
# ------

def pair.show.fin(+k: U32, ok: Array<U32>, r: Array<F32> & F32) -> Array<U32> & Array<F32> & String:
  (ov, +v) = r
  (ok, (ov, "(" ++ U32.show(k) ++ "," ++ F32.show(v) ++ ")"))


def pair.show.v(+i: U32, ov: Array<F32>, r: Array<U32> & U32) -> Array<U32> & Array<F32> & String:
  (ok, +k) = r
  pair.show.fin(k, ok, Array.get(F32, ov, i))


def pair.show(+i: U32, ok: Array<U32>, ov: Array<F32>) -> Array<U32> & Array<F32> & String:
  pair.show.v(i, ov, ok[i])

def sum.fin(acc: String, r: Array<U32> & Array<F32> & String) -> String:
  (ok, q) = r
  (ov, s) = q
  "[" ++ acc ++ "..., " ++ s ++ "]"


def sum.last(+last: U32, acc: String, ok: Array<U32>, ov: Array<F32>) -> String:
  sum.fin(acc, pair.show(last, ok, ov))


@unsafe
def sum.go(+k: Nat, +i: U32, +last: U32, acc: String, ok: Array<U32>, ov: Array<F32>) -> String:
  match k:
    case 0n:
      sum.last(last, acc, ok, ov)
    case 1n+p:
      sum.step(p, i, last, acc, pair.show(i, ok, ov))

def sum.step(+k: Nat, +i: U32, +last: U32, acc: String, r: Array<U32> & Array<F32> & String) -> String:
  (ok, q) = r
  (ov, s) = q
  sum.go(k, (i + 1 : U32), last, acc ++ s ++ ", ", ok, ov)

# Util.summarizeArraySlice 10, for more than 10 keys
def summary(+nb: U32, ok: Array<U32>, ov: Array<F32>) -> String:
  sum.go(9n, 0, (nb - 1 : U32), "", ok, ov)

@unsafe
def check.v(+k: Nat, +i: U32, +h: U32, ok: Array<U32>, r: Array<F32> & F32) -> U32:
  (ov, +v) = r
  check(k, (i + 1 : U32), (h * 31 + F32.bits(v) : U32), ok, ov)

def check.k(+k: Nat, +i: U32, +h: U32, ov: Array<F32>, r: Array<U32> & U32) -> U32:
  (ok, +x) = r
  check.v(k, i, (h * 31 + x : U32), ok, Array.get(F32, ov, i))

# not in the reference: h = h * 31 + key, then h * 31 + the value's bits
@unsafe
def check(+k: Nat, +i: U32, +h: U32, ok: Array<U32>, ov: Array<F32>) -> U32:
  match k:
    case 0n:
      h
    case 1n+p:
      check.k(p, i, h, ov, ok[i])

def report.go(+nb: U32, ka: Array<U32> & Array<U32>, va: Array<F32> & Array<F32>) -> String:
  (k0, k1) = ka
  (v0, v1) = va
  summary(nb, k0, v0) ++ "\ncheck " ++ U32.show(check(U32.to_nat(nb), 0, 0, k1, v1))

# Driver
# ------


def report.sum(+nb: U32, ok: Array<U32>, ov: Array<F32>) -> String:
  report.go(nb, Array.clone(U32, ok), Array.clone(F32, ov))


def report(+n: U32, +nb: U32, ok: Array<U32>, ov: Array<F32>) -> String:
  "n    " ++ U32.show(n) ++ "\nk    1000\nseed 15210\nimpl sort\nnum unique keys: " ++ U32.show(nb) ++ "\nresult: " ++ report.sum(nb, ok, ov)

def run.out(+n: U32, +nb: U32, c: CO) -> String:
  CO{s, ids, ok, ov} = c
  report(n, nb, ok, ov)

def run.ids(+n: U32, f: FR<Array<U32>>) -> String:
  FR{s, ids, +nb} = f
  run.out(n, nb, pfor(~CO, ~NB, ~co.split, ~co.join, ~make, NB{n, nb}, 1, 0, nb, CO{s, ids, Array.new(U32, depth(U32.max(nb, 2)), 0), Array.new(F32, depth(U32.max(nb, 2)), 0.0)}))

def run(+n: U32) -> String:
  run.ids(n, filter(~Array<U32>, ~U32, ~a.split, ~a.join, ~bnd, 0, 1000, n, sort(n, pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~gen.body, 0, 5000, 0, n, Array.new(U32, depth((2 * n : U32)), 0)))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(10000000n, List.length(&1, String, args)))))
