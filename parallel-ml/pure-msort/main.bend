# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/pure-msort/msort.sml,
# with MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/PureSeq.sml
# (tabulate, take, drop, merge, quicksort, summarize), Quicksort.sml,
# SeqBasis.sml (tabulate) and Util.sml (hash32); deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# pure-msort: a purely functional mergesort of n integers, n = 10,000,000 times
# the number of command-line words; element i is hash(i) mod n, tabulated in
# parallel (grain 5000). PureSeq sequences are immutable arrays: take and drop
# are views of one array, and every merge and every quicksort allocates a new
# one. A sequence of at most 1024 elements is copied and sorted by mpllib's
# dual-pivot quicksort; a longer one has its halves sorted in parallel and
# merged by PureSeq.merge into a new array: below 5000 output elements a serial
# merge, else the middle element of the left run is placed by a binary search
# in the right run and both sides are merged in parallel. Prints n and the
# first nine and last elements of the result (PureSeq.summarize 10), and a
# checksum of the whole result.
#
# A sequence is shared, read only, by the lanes that view it through Base's
# @unsafe Array.fork; a merge's two sides write their own slots of its output.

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

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

# PureSeq.tabulate elem n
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

# PureSeq.merge
# -------------

# the serial merge: a[i, e) and b[k, f) into t from j
@unsafe
def ms.pick(lt: Bool, +x: U32, +y: U32, +i: U32, +e: U32, +k: U32, +f: U32, +j: U32, a: Array<U32>, b: Array<U32>, t: Array<U32>) -> Array<U32>:
  match lt:
    case True{}:
      ms((i + 1 : U32), e, k, f, (j + 1 : U32), a, b, t[j] <- x)
    case False{}:
      ms(i, e, (k + 1 : U32), f, (j + 1 : U32), a, b, t[j] <- y)

@unsafe
def ms.y(+x: U32, +i: U32, +e: U32, +k: U32, +f: U32, +j: U32, a: Array<U32>, t: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  (b, +y) = r
  ms.pick(U32.is_lt(x, y), x, y, i, e, k, f, j, a, b, t)

@unsafe
def ms.x(+i: U32, +e: U32, +k: U32, +f: U32, +j: U32, b: Array<U32>, t: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  ms.y(x, i, e, k, f, j, a, t, b[k])

# copies a[i, i + k) to t from j, one element at a time
@unsafe
def cp.put(+k: Nat, +i: U32, +j: U32, t: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  cp(k, (i + 1 : U32), (j + 1 : U32), a, t[j] <- x)

@unsafe
def cp(+k: Nat, +i: U32, +j: U32, a: Array<U32>, t: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      t
    case 1n+p:
      cp.put(p, i, j, t, a[i])

@unsafe
def ms.at(d1: Bool, d2: Bool, +i: U32, +e: U32, +k: U32, +f: U32, +j: U32, a: Array<U32>, b: Array<U32>, t: Array<U32>) -> Array<U32>:
  match d1 d2:
    case True{} _:
      cp(U32.to_nat((f - k : U32)), k, j, b, t)
    case False{} True{}:
      cp(U32.to_nat((e - i : U32)), i, j, a, t)
    case False{} False{}:
      ms.x(i, e, k, f, j, b, t, a[i])

# writeMergeSerial
@unsafe
def ms(+i: U32, +e: U32, +k: U32, +f: U32, +j: U32, a: Array<U32>, b: Array<U32>, t: Array<U32>) -> Array<U32>:
  ms.at(U32.is_eq(i, e), U32.is_eq(k, f), i, e, k, f, j, a, b, t)

@unsafe
def search.at(c: Cmp, +lo: U32, +mid: U32, +hi: U32, +x: U32, b: Array<U32>) -> Array<U32> & U32:
  match c:
    case LT{}:
      search(lo, mid, x, b)
    case EQ{}:
      (b, mid)
    case GT{}:
      search((mid + 1 : U32), hi, x, b)

@unsafe
def search.read(+lo: U32, +mid: U32, +hi: U32, +x: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (b, +p) = r
  search.at(U32.cmp(x, p), lo, mid, hi, x, b)

@unsafe
def search.go(empty: Bool, +lo: U32, +hi: U32, +x: U32, b: Array<U32>) -> Array<U32> & U32:
  match empty:
    case True{}:
      (b, lo)
    case False{}:
      +mid = (lo + (hi - lo) / 2 : U32)
      search.read(lo, mid, hi, x, b[mid])

# PureSeq.search over b[lo, hi): an index of x, or where it would go
@unsafe
def search(+lo: U32, +hi: U32, +x: U32, b: Array<U32>) -> Array<U32> & U32:
  search.go(U32.is_eq(lo, hi), lo, hi, x, b)

# foreach s2 (copy into t): a parallel for of grain 5000
@unsafe
def fe.at(small: Bool, +k: U32, +n: U32, +j: U32, b: Array<U32>, t: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      cp(U32.to_nat(n), k, j, b, t)
    case False{}:
      +h = U32.shr(n)
      pair.go(Array<U32>, Array<U32>, Array<U32>, Array.fork(U32, b), b0 => b1 => pair.go(Array<U32>, Array<U32>, Array<U32>, Array.fork(U32, t), t0 => t1 => (
        l r = fe(k, h, j, b0, t0) fe((k + h : U32), (n - h : U32), (j + h : U32), b1, t1)
        Array.join(U32, l, r))))

@unsafe
def fe(+k: U32, +n: U32, +j: U32, b: Array<U32>, t: Array<U32>) -> Array<U32>:
  fe.at(U32.is_le(n, 5000), k, n, j, b, t)

@unsafe
def wm.split(+i: U32, +n1: U32, +k: U32, +n2: U32, +j: U32, +mid1: U32, +pivot: U32, a: Array<U32>, t: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  (b, +s) = r
  +mid2 = (s - k : U32)
  pair.go(Array<U32>, Array<U32>, Array<U32>, Array.fork(U32, a), a0 => a1 => pair.go(Array<U32>, Array<U32>, Array<U32>, Array.fork(U32, b), b0 => b1 => pair.go(Array<U32>, Array<U32>, Array<U32>, Array.fork(U32, t[(j + mid1 + mid2 : U32)] <- pivot), t0 => t1 => (
    l r = wm(i, mid1, k, mid2, j, a0, b0, t0) wm((i + mid1 + 1 : U32), (n1 - mid1 - 1 : U32), s, (n2 - mid2 : U32), (j + mid1 + mid2 + 1 : U32), a1, b1, t1)
    Array.join(U32, l, r)))))

@unsafe
def wm.pivot(+i: U32, +n1: U32, +k: U32, +n2: U32, +j: U32, +mid1: U32, b: Array<U32>, t: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  (a, +pivot) = r
  wm.split(i, n1, k, n2, j, mid1, pivot, a, t, search(k, (k + n2 : U32), pivot, b))

@unsafe
def wm.at(small: Bool, empty: Bool, +i: U32, +n1: U32, +k: U32, +n2: U32, +j: U32, a: Array<U32>, b: Array<U32>, t: Array<U32>) -> Array<U32>:
  match small empty:
    case True{} _:
      ms(i, (i + n1 : U32), k, (k + n2 : U32), j, a, b, t)
    case False{} True{}:
      fe(k, n2, j, b, t)
    case False{} False{}:
      +mid1 = U32.shr(n1)
      wm.pivot(i, n1, k, n2, j, mid1, b, t, a[(i + mid1 : U32)])

# writeMerge: a[i, i + n1) and b[k, k + n2), both sorted, into t from j
@unsafe
def wm(+i: U32, +n1: U32, +k: U32, +n2: U32, +j: U32, a: Array<U32>, b: Array<U32>, t: Array<U32>) -> Array<U32>:
  wm.at(U32.is_le((n1 + n2 : U32), 5000), U32.is_zero(n1), i, n1, k, n2, j, a, b, t)

# Mergesort
# ---------

@unsafe
def sort.at(small: Bool, +lo: U32, +n: U32, s: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      qsort(0, n, cp(U32.to_nat(n), lo, 0, s, Array.new(U32, depth(U32.max(n, 2)), 0)))
    case False{}:
      +h = U32.shr(n)
      pair.go(Array<U32>, Array<U32>, Array<U32>, Array.fork(U32, s), s0 => s1 => (
        l r = sort(lo, h, s0) sort((lo + h : U32), (n - h : U32), s1)
        wm(0, h, 0, (n - h : U32), 0, l, r, Array.new(U32, depth(n), 0))))

# sort cmp (s[lo, lo + n)): a new sorted array; at most 1024 by quicksort,
# else the halves in parallel (grain 1024), then PureSeq.merge
@unsafe
def sort(+lo: U32, +n: U32, s: Array<U32>) -> Array<U32>:
  sort.at(U32.is_le(n, 1024), lo, n, s)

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

# PureSeq.summarize 10 Int.toString, for n > 10
def summary(+n: U32, a: Array<U32>) -> Array<U32> & String:
  summary.last(n, show.go(8n, 0, "", a[0]))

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
  "N " ++ U32.show(n) ++ "\ngenerating " ++ U32.show(n) ++ " random integers\n" ++ report(n, summary(n, sort(0, n, pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~gen.body, n, 5000, 0, n, Array.new(U32, depth(n), 0)))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(10000000n, List.length(&1, String, args)))))
