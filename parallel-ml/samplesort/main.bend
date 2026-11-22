# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/samplesort/main.sml,
# with MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/SampleSort.sml,
# Quicksort.sml, ArraySequence.sml (tabulate, scan), SeqBasis.sml and Util.sml
# (hash32, summarizeArraySlice); deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# samplesort: sorts n integers with mpllib's SampleSort.sort, n = 10,000,000
# times the number of command-line words; element i is hash(i) mod n,
# tabulated in parallel (grain 10000). With s = floor(sqrt n): s / 2 blocks and
# s / 3 + 1 buckets. A regular sample of the input is sorted (mpllib's
# dual-pivot quicksort, parallel above 8192 elements) and subsampled into the
# bucket pivots; the blocks are copied, sorted and counted against the pivots
# in parallel (parfor 1); the counts are scanned, transposed (a parallel
# divide and conquer over the count matrix) and scanned again; transposeBlocks
# moves every (block, bucket) run to its bucket (the same divide and conquer),
# and the buckets are sorted in parallel (parfor 1). Prints n, the first seven
# and last elements of the result (Util.summarizeArraySlice 8) and a checksum
# of the whole result.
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

# four arrays
type Q is Type:
  Q{a: Array<U32>, b: Array<U32>, c: Array<U32>, d: Array<U32>}

def fork4(fa: Array<U32> & Array<U32>, fb: Array<U32> & Array<U32>, fc: Array<U32> & Array<U32>, fd: Array<U32> & Array<U32>) -> Q & Q:
  (a0, a1) = fa
  (b0, b1) = fb
  (c0, c1) = fc
  (d0, d1) = fd
  (Q{a0, b0, c0, d0}, Q{a1, b1, c1, d1})

def q.split(q: Q) -> Q & Q:
  Q{a, b, c, d} = q
  fork4(Array.fork(U32, a), Array.fork(U32, b), Array.fork(U32, c), Array.fork(U32, d))

def q.join(l: Q, r: Q) -> Q:
  Q{a0, b0, c0, d0} = l
  Q{a1, b1, c1, d1} = r
  Q{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1)}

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

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

def gen.loop(+k: Nat, +n: U32, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      gen.loop(p, n, (i + 1 : U32), a[i] <- (hash(i) % n : U32))

def gen.body(+n: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  gen.loop(U32.to_nat((hi - lo : U32)), n, lo, a)

# Quicksort (mpllib's dual-pivot quicksort, sequential below its grain)
# ----------------------------------------------------------------------

def swap.put(+i: U32, +j: U32, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +y) = r
  a = a[i] <- y
  a[j] <- x

def swap.get(+i: U32, +j: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  swap.put(i, j, x, a[j])

def swap(+i: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  swap.get(i, j, a[i])

def rotate.put(+i: U32, +j: U32, +k: U32, +z: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  a = a[j] <- x
  a[i] <- z

def rotate.mid(+i: U32, +j: U32, +k: U32, +z: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +y) = r
  rotate.put(i, j, k, z, (a[k] <- y)[i])

def rotate.get(+i: U32, +j: U32, +k: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +z) = r
  rotate.mid(i, j, k, z, a[j])

# same as swap(j, k); swap(i, j)
def rotate(+i: U32, +j: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  rotate.get(i, j, k, a[k])

@unsafe
def ins.cmp(gt: Bool, +s: U32, +j: U32, +x: U32, +y: U32, a: Array<U32>) -> Array<U32>:
  match gt:
    case True{}:
      a = a[(j - 1 : U32)] <- y
      ins.inner(s, (j - 1 : U32), a[j] <- x)
    case False{}:
      a

@unsafe
def ins.pair(+s: U32, +j: U32, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +y) = r
  ins.cmp((x > y : U32), s, j, x, y, a)

@unsafe
def ins.read(+s: U32, +j: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  ins.pair(s, j, x, a[j])

@unsafe
def ins.step(at_start: Bool, +s: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  match at_start:
    case True{}:
      a
    case False{}:
      ins.read(s, j, a[(j - 1 : U32)])

# the inner loop: swaps a[j] down while a[j - 1] > a[j]
@unsafe
def ins.inner(+s: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  ins.step(U32.is_eq(j, s), s, j, a)

def ins.outer(+k: Nat, +s: U32, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      ins.outer(p, s, (i + 1 : U32), ins.inner(s, i, a))

# insertion sort of a[s, s + n)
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
  two_pivots.pair(s, e, x, a[e])

def two_pivots.at(lt80: Bool, +s: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  match lt80:
    case True{}:
      two_pivots.read(s, (s + n - 1 : U32), a[s])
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

# the first index from r down whose element is not above p2
@unsafe
def right(+r: U32, +p2: U32, a: Array<U32>) -> Array<U32> & U32:
  right.read(r, p2, a[r])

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
      loop.hi.read(l, m, r, p1, p2, a[r])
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
      loop.read(l, m, r, p1, p2, a[m])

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
  qsort.p2(s, n, p1, a[(s + n - 1 : U32)])

def qsort.at(small: Bool, +s: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      insert_sort(s, n, a)
    case False{}:
      qsort.p1(s, n, two_pivots(s, n, a)[s])

# qsort (s, n): sorts a[s, s + n) in place
@unsafe
def qsort(+s: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  qsort.at((n < 16 : U32), s, n, a)

# Quicksort.sortInPlace: the parts in parallel above 8192 elements
@unsafe
def pq.right(mid: Bool, +l: U32, +m: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  match mid:
    case True{}:
      pair.go(Array<U32>, Array<U32>, Array<U32>, Array.fork(U32, a), a0 => a1 => (
        x y = pq(l, (m - l : U32), a0) pq(m, k, a1)
        Array.join(U32, x, y)))
    case False{}:
      pq(m, k, a)

@unsafe
def pq.split(+s: U32, +n: U32, lt: Bool, q: Split) -> Array<U32>:
  Split{a, +l, +m} = q
  pair.go(Array<U32>, Array<U32>, Array<U32>, Array.fork(U32, a), a0 => a1 => (
    x y = pq(s, (l - s : U32), a0) pq.right(lt, l, m, (s + n - m : U32), a1)
    Array.join(U32, x, y)))

@unsafe
def pq.r(+s: U32, +n: U32, +p1: U32, +p2: U32, q: Array<U32> & U32) -> Array<U32>:
  (a, +r) = q
  pq.split(s, n, (p1 < p2 : U32), loop((s + 1 : U32), (s + 1 : U32), r, p1, p2, a))

@unsafe
def pq.p2(+s: U32, +n: U32, +p1: U32, q: Array<U32> & U32) -> Array<U32>:
  (a, +p2) = q
  pq.r(s, n, p1, p2, right((s + n - 2 : U32), p2, a))

@unsafe
def pq.p1(+s: U32, +n: U32, q: Array<U32> & U32) -> Array<U32>:
  (a, +p1) = q
  pq.p2(s, n, p1, a[(s + n - 1 : U32)])

@unsafe
def pq.at(small: Bool, +s: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      qsort(s, n, a)
    case False{}:
      pq.p1(s, n, two_pivots(s, n, a)[s])

# sortInPlace (a[s, s + n)): sequential up to 8192 elements
@unsafe
def pq(+s: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  pq.at(U32.is_le(n, 8192), s, n, a)

# Gathers: r[i] = a[f(i)], in parallel
# ------------------------------------

@unsafe
def gat.put(+k: Nat, +i: U32, +st: U32, +o: U32, r: Array<U32>, q: Array<U32> & U32) -> Two:
  (a, +x) = q
  gat(k, (i + 1 : U32), st, o, Two{a, r[i] <- x})

# r[i] = a[(i + o) * st] over [i, i + k)
def gat(+k: Nat, +i: U32, +st: U32, +o: U32, t: Two) -> Two:
  match k:
    case 0n:
      t
    case 1n+p:
      Two{a, r} = t
      gat.put(p, i, st, o, r, a[((i + o) * st : U32)])

type SO is Data:
  SO{st: U32, o: U32}

def gat.body(+e: SO, +lo: U32, +hi: U32, t: Two) -> Two:
  match e:
    case SO{+st, +o}:
      gat(U32.to_nat((hi - lo : U32)), lo, st, o, t)

# The blocks: copy, sort, count against the pivots
# ------------------------------------------------

@unsafe
def cpy.put(+k: Nat, +j: U32, b: Array<U32>, r: Array<U32> & U32) -> Two:
  (a, +x) = r
  cpy(k, (j + 1 : U32), Two{a, b[j] <- x})

# B[j, j + k) = A[j, j + k)
def cpy(+k: Nat, +j: U32, t: Two) -> Two:
  match k:
    case 0n:
      t
    case 1n+p:
      Two{a, b} = t
      cpy.put(p, j, b, a[j])

# the counts of block B[st, st + len) against the ns pivots S, into C from co
type MW is Data:
  MW{st: U32, len: U32, ns: U32, co: U32}

def mw.put(+j: U32, +x: U32, +e: MW, q: Q) -> Q:
  match e:
    case MW{+st, +len, +ns, +co}:
      Q{a, b, s, c} = q
      Q{a, b, s, c[(co + j : U32)] <- x}

@unsafe
def mw.cmp(lt: Bool, +i: U32, +i0: U32, +j: U32, +e: MW, q: Q) -> Q:
  match lt:
    case True{}:
      mw.scan((i + 1 : U32), i0, j, e, q)
    case False{}:
      mws(i, (j + 1 : U32), e, mw.put(j, (i - i0 : U32), e, q))

@unsafe
def mw.y(+i: U32, +i0: U32, +j: U32, +e: MW, +x: U32, a: Array<U32>, b: Array<U32>, c: Array<U32>, r: Array<U32> & U32) -> Q:
  (s, +y) = r
  mw.cmp(U32.is_lt(x, y), i, i0, j, e, Q{a, b, s, c})

@unsafe
def mw.x(+i: U32, +i0: U32, +j: U32, +e: MW, a: Array<U32>, s: Array<U32>, c: Array<U32>, r: Array<U32> & U32) -> Q:
  (b, +x) = r
  mw.y(i, i0, j, e, x, a, b, c, s[j])

@unsafe
def mw.at(more: Bool, +i: U32, +i0: U32, +j: U32, +e: MW, q: Q) -> Q:
  match more:
    case True{}:
      match e:
        case MW{+st, +len, +ns, +co}:
          Q{a, b, s, c} = q
          mw.x(i, i0, j, e, a, s, c, b[(st + i : U32)])
    case False{}:
      mws(i, (j + 1 : U32), e, mw.put(j, (i - i0 : U32), e, q))

# merge' i: the first index from i whose element is not below S[j]
@unsafe
def mw.scan(+i: U32, +i0: U32, +j: U32, +e: MW, q: Q) -> Q:
  match e:
    case MW{+st, +len, +ns, +co}:
      mw.at(U32.is_lt(i, len), i, i0, j, e, q)

@unsafe
def mws.go(last: Bool, +i: U32, +j: U32, +e: MW, q: Q) -> Q:
  match last:
    case True{}:
      match e:
        case MW{+st, +len, +ns, +co}:
          mw.put(j, (len - i : U32), e, q)
    case False{}:
      mw.scan(i, i, j, e, q)

# mergeWithSamples's merge (i, j)
@unsafe
def mws(+i: U32, +j: U32, +e: MW, q: Q) -> Q:
  match e:
    case MW{+st, +len, +ns, +co}:
      mws.go(U32.is_eq(j, ns), i, j, e, q)

# n, block size, buckets
type P is Data:
  P{n: U32, bs: U32, nb: U32}

def blk.sorted(+e: MW, a: Array<U32>, s: Array<U32>, c: Array<U32>, b: Array<U32>) -> Q:
  match e:
    case MW{+st, +len, +ns, +co}:
      mws(0, 0, e, Q{a, pq(st, len, b), s, c})

def blk.copied(+e: MW, s: Array<U32>, c: Array<U32>, t: Two) -> Q:
  Two{a, b} = t
  blk.sorted(e, a, s, c, b)

# block i, over Q{A, B, the pivots, the counts}
def blk(+p: P, +i: U32, +hi: U32, q: Q) -> Q:
  match p:
    case P{+n, +bs, +nb}:
      Q{a, b, s, c} = q
      +st = (i * bs : U32)
      +len = (U32.min(((i + 1) * bs : U32), n) - st : U32)
      blk.copied(MW{st, len, (nb - 1 : U32), (i * nb : U32)}, s, c, cpy(U32.to_nat(len), st, Two{a, b}))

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

# The buckets: parfor 1 over Two{dest offsets, C}
# ------------------------------------------------

# n, blocks, buckets
type NB is Data:
  NB{n: U32, bl: U32, nb: U32}

def bk.end.at(last: Bool, +n: U32, +k: U32, d: Array<U32>) -> Array<U32> & U32:
  match last:
    case True{}:
      (d, n)
    case False{}:
      d[k]

# bucket_offset i
def bk.off(+e: NB, +i: U32, d: Array<U32>) -> Array<U32> & U32:
  match e:
    case NB{+n, +bl, +nb}:
      bk.end.at(U32.is_eq(i, nb), n, (i * bl : U32), d)

def bk.sort(+st: U32, c: Array<U32>, q: Array<U32> & U32) -> Two:
  (d, +en) = q
  Two{d, pq(st, (en - st : U32), c)}

def bk.start(+e: NB, +i: U32, c: Array<U32>, q: Array<U32> & U32) -> Two:
  (d, +st) = q
  bk.sort(st, c, bk.off(e, (i + 1 : U32), d))

def bk(+e: NB, +i: U32, +hi: U32, t: Two) -> Two:
  Two{d, c} = t
  bk.start(e, i, c, bk.off(e, i, d))

# Driver
# ------

@unsafe
def isqrt(k: Nat, +n: U32, +r: U32) -> U32:
  match k:
    case 0n:
      r
    case 1n+p:
      isqrt.at(U32.is_le(((r + 1) * (r + 1) : U32), n), p, n, r)

def isqrt.at(up: Bool, k: Nat, +n: U32, +r: U32) -> U32:
  match up:
    case True{}:
      isqrt(k, n, (r + 1 : U32))
    case False{}:
      r

def sample.sub(a: Array<U32>, t: Two) -> Two:
  Two{smp, sub} = t
  Two{a, sub}

def sample.fin(+ss: U32, +os: U32, +nb: U32, t: Two) -> Two:
  Two{a, smp} = t
  sample.sub(a, pfor(~Two, ~SO, ~two.split, ~two.join, ~gat.body, SO{os, 1}, 5000, 0, (nb - 1 : U32), Two{pq(0, ss, smp), Array.new(U32, depth(U32.max((nb - 1 : U32), 2)), 0)}))

def sorted.fin(r: Two) -> Array<U32>:
  Two{d, c} = r
  c

def sort.c(+e: NB, d: Array<U32>, q: Q5) -> Array<U32>:
  match e:
    case NB{+n, +bl, +nb}:
      Q5{b, so, d2, cnt, c} = q
      sorted.fin(pfor(~Two, ~NB, ~two.split, ~two.join, ~bk, e, 1, 0, nb, Two{d, c}))

def sort.d(+e: NB, b: Array<U32>, so: Array<U32>, cnt: Array<U32>, r: Array<U32> & Array<U32>) -> Array<U32>:
  match e:
    case NB{+n, +bl, +nb}:
      (tc, d) = r
      pair.go(Array<U32>, Array<U32>, Array<U32>, Array.fork(U32, d), d0 => d1 => sort.c(e, d1, mdc(~Q5, ~q5.split, ~q5.join, ~tb.base, U32.is_lt((bl * nb : U32), 500), U32.is_gt(nb, bl), RC{bl, nb}, 500, 0, bl, 0, nb, Q5{b, so, d0, cnt, Array.new(U32, depth(n), 0)})))

def sort.t(+e: NB, b: Array<U32>, so: Array<U32>, t: Two) -> Array<U32>:
  match e:
    case NB{+n, +bl, +nb}:
      Two{cnt, tc} = t
      sort.d(e, b, so, cnt, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~(+e => +i => t => t[i]), 0, 5000, 0, (bl * nb : U32), tc))

def sort.so(+e: NB, b: Array<U32>, r: Array<U32> & Array<U32>) -> Array<U32>:
  match e:
    case NB{+n, +bl, +nb}:
      (cnt, so) = r
      sort.t(e, b, so, mdc(~Two, ~two.split, ~two.join, ~tr.base, U32.is_lt((bl * nb : U32), 8000), U32.is_gt(nb, bl), RC{bl, nb}, 8000, 0, bl, 0, nb, Two{cnt, Array.new(U32, depth((bl * nb : U32)), 0)}))

def sort.blocks(+e: NB, q: Q) -> Array<U32>:
  match e:
    case NB{+n, +bl, +nb}:
      Q{a, b, s, cnt} = q
      sort.so(e, b, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~(+e => +i => t => t[i]), 0, 5000, 0, (bl * nb : U32), cnt))

def sort.pivots(+n: U32, +bl: U32, +bs: U32, +nb: U32, t: Two) -> Array<U32>:
  Two{a, sub} = t
  sort.blocks(NB{n, bl, nb}, pfor(~Q, ~P, ~q.split, ~q.join, ~blk, P{n, bs, nb}, 1, 0, bl, Q{a, Array.new(U32, depth(n), 0), sub, Array.new(U32, depth((bl * nb : U32)), 0)}))

# SampleSort.sort
def sort(+n: U32, a: Array<U32>) -> Array<U32>:
  +sq = isqrt(U32.to_nat(65536), n, 0)
  +bl = (sq / 2 : U32)
  +bs = ((n - 1) / bl + 1 : U32)
  +nb = (sq / 3 + 1 : U32)
  +os = (1 + (n / nb) / 500 : U32)
  +ss = (nb * os : U32)
  sort.pivots(n, bl, bs, nb, sample.fin(ss, os, nb, pfor(~Two, ~SO, ~two.split, ~two.join, ~gat.body, SO{(n / ss : U32), 0}, 5000, 0, ss, Two{a, Array.new(U32, depth(ss), 0)})))

# Output
# ------

def show.go(+k: Nat, +i: U32, acc: String, r: Array<U32> & U32) -> Array<U32> & String:
  match k:
    case 0n:
      (a, +x) = r
      (a, acc ++ U32.show(x) ++ ", ")
    case 1n+p:
      (a, +x) = r
      show.go(p, (i + 1 : U32), acc ++ U32.show(x) ++ ", ", a[(i + 1 : U32)])

def summary.fin(head: String, r: Array<U32> & U32) -> Array<U32> & String:
  (a, +x) = r
  (a, "[" ++ head ++ "..., " ++ U32.show(x) ++ "]")

def summary.last(+n: U32, r: Array<U32> & String) -> Array<U32> & String:
  (a, head) = r
  summary.fin(head, a[(n - 1 : U32)])

# Util.summarizeArraySlice 8 Int.toString, for n > 8
def summary(+n: U32, a: Array<U32>) -> Array<U32> & String:
  summary.last(n, show.go(6n, 0, "", a[0]))

def check.go(+k: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> U32:
  match k:
    case 0n:
      (a, +x) = r
      (h * 31 + x : U32)
    case 1n+p:
      (a, +x) = r
      check.go(p, (i + 1 : U32), (h * 31 + x : U32), a[(i + 1 : U32)])

def report(+n: U32, r: Array<U32> & String) -> String:
  (a, s) = r
  "result " ++ s ++ "\ncheck " ++ U32.show(check.go(U32.to_nat((n - 1 : U32)), 0, 0, a[0]))

def run(+n: U32) -> String:
  "N " ++ U32.show(n) ++ "\ngenerating " ++ U32.show(n) ++ " random integers\n" ++ report(n, summary(n, sort(n, pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~gen.body, n, 10000, 0, n, Array.new(U32, depth(n), 0)))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(10000000n, List.length(&1, String, args)))))
