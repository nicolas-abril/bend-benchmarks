# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/range-tree/main.sml
# and RangeTree.sml, with MPLLang/mpllib @ 06b8a55d60,
# lib/github.com/mpllang/mpllib/AugMap.sml (PAM: weight-balanced join, split,
# union, build, aug_project), Mergesort.sml, Merge.sml, BinarySearch.sml,
# Quicksort.sml, SeqBasis.sml and Util.sml (hash32); deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# range-tree: a 2D range tree of n weighted points answering q rectangle-sum
# queries, n = 1,000,000 times the number of command-line words (the harness's
# -n) and q = n / 20 (a twentieth of the harness's -q 1000000).
# generate_points n 0: 3n random numbers hash(i) mod (2^31 - 1), point i =
# ((get i, get (i + n)), get (i + 2n)), tabulated in parallel. RangeTree.build:
# the indices are sorted by x (Mergesort.sortInPlace), the points gathered in
# that order, and build_sorted makes the outer tree (a weight-balanced PAM keyed
# by x, halves in parallel above 1000 points), whose aug at every node is an
# inner tree (a PAM keyed by y, aug = the sum of the weights) made by union of
# the children's inner trees and the node's singleton (union: split, and both
# halves in parallel above 100 nodes). The queries (SeqBasis.tabulate 100, in
# parallel): query i sums the weights in the rectangle of randPt (4i) and
# randPt (4i + 2) by the outer tree's aug_project with the inner trees'
# aug_range. Prints n, q, Util.summarizeArray 10 of the results and a checksum
# of all of them.
#
# The trees are Bend datatypes (Data: an inner tree is shared by the outer
# nodes whose aug holds it, as MaPLe's persistent trees are). The sort works
# on (x, index) pairs, two slots of one array. The arrays are shared between
# the sides of every fork with Base's @unsafe Array.fork and Array.join; each
# side writes only its own slots.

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


# Mergesort.sortInPlace of n pairs
def sort_ip(+n: U32, s: Array<U32>) -> Array<U32>:
  sort.fin(sort_in_place(0, n, s, Array.new(U32, depth((2 * n : U32)), 0)))

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

# randRange 0 max_size seed
def rnd(+seed: U32) -> U32:
  (hash(seed) % 2147483647 : U32)

# Weight balance (WB 0.28): size_heavy s1 s2 = ratio * s1 > s2, ratio =
# 0.28 / (1 - 0.28) in doubles, which is 7 s1 >= 18 s2 (s1 > 0) for these sizes
# ------------------------------------------------------------------------------

def heavy(+s1: U32, +s2: U32) -> Bool:
  Bool.and(U32.is_ne(s1, 0), U32.is_ge((7 * s1 : U32), (18 * s2 : U32)))

def like(+s1: U32, +s2: U32) -> Bool:
  Bool.and(Bool.not(heavy(s1, s2)), Bool.not(heavy(s2, s1)))

# InnerRangeTree: PAM(IRTree), keyed by y, aug = the sum of the weights
# ---------------------------------------------------------------------

type IT is Data:
  ILeaf{}
  INode{l: IT, x: U32, y: U32, v: U32, a: U32, r: IT, s: U32}

def it.size(+m: IT) -> U32:
  match m:
    case ILeaf{}:
      0
    case INode{_, _, _, _, _, _, +s}:
      s

def it.aug(+m: IT) -> U32:
  match m:
    case ILeaf{}:
      0
    case INode{_, _, _, _, +a, _, _}:
      a

def it.lsize(+m: IT) -> U32:
  match m:
    case ILeaf{}:
      0
    case INode{+l, _, _, _, _, _, _}:
      it.size(l)

def it.rsize(+m: IT) -> U32:
  match m:
    case ILeaf{}:
      0
    case INode{_, _, _, _, _, +r, _}:
      it.size(r)

# compose
def it.node(+l: IT, +x: U32, +y: U32, +v: U32, +r: IT) -> IT:
  INode{l, x, y, v, (it.aug(l) + (v + it.aug(r)) : U32), r, (it.size(l) + it.size(r) + 1 : U32)}

def it.single(+x: U32, +y: U32, +v: U32) -> IT:
  INode{ILeaf{}, x, y, v, v, ILeaf{}, 1}

def it.rotl(+m: IT) -> IT:
  match m:
    case ILeaf{}:
      ILeaf{}
    case INode{+l, +x, +y, +v, +a, +r, +s}:
      match r:
        case ILeaf{}:
          INode{l, x, y, v, a, ILeaf{}, s}
        case INode{+rl, +rx, +ry, +rv, _, +rr, _}:
          it.node(it.node(l, x, y, v, rl), rx, ry, rv, rr)

def it.rotr(+m: IT) -> IT:
  match m:
    case ILeaf{}:
      ILeaf{}
    case INode{+l, +x, +y, +v, +a, +r, +s}:
      match l:
        case ILeaf{}:
          INode{ILeaf{}, x, y, v, a, r, s}
        case INode{+ll, +lx, +ly, +lv, _, +lr, _}:
          it.node(ll, lx, ly, lv, it.node(lr, x, y, v, r))

def it.jl.pick(a: Bool, b: Bool, +t: IT, +x: U32, +y: U32, +v: U32, +r: IT) -> IT:
  match a b:
    case True{} _:
      it.node(t, x, y, v, r)
    case False{} True{}:
      it.rotr(it.node(t, x, y, v, r))
    case False{} False{}:
      it.rotr(it.node(it.rotl(t), x, y, v, r))

def it.jl.fix(+t: IT, +x: U32, +y: U32, +v: U32, +r: IT) -> IT:
  +wr = it.size(r)
  it.jl.pick(like(it.size(t), wr), Bool.and(like(it.rsize(t), wr), like(it.lsize(t), (it.rsize(t) + wr : U32))), t, x, y, v, r)

@unsafe
def it.jl.at(lk: Bool, +m1: IT, +x: U32, +y: U32, +v: U32, +m2: IT) -> IT:
  match lk:
    case True{}:
      it.node(m1, x, y, v, m2)
    case False{}:
      match m2:
        case ILeaf{}:
          it.node(m1, x, y, v, ILeaf{})
        case INode{+l, +kx, +ky, +kv, _, +r, _}:
          it.jl.fix(it.jl(m1, x, y, v, l), kx, ky, kv, r)

# joinLeft: m2 the heavier
@unsafe
def it.jl(+m1: IT, +x: U32, +y: U32, +v: U32, +m2: IT) -> IT:
  it.jl.at(like(it.size(m1), it.size(m2)), m1, x, y, v, m2)

def it.jr.pick(a: Bool, b: Bool, +l: IT, +x: U32, +y: U32, +v: U32, +t: IT) -> IT:
  match a b:
    case True{} _:
      it.node(l, x, y, v, t)
    case False{} True{}:
      it.rotl(it.node(l, x, y, v, t))
    case False{} False{}:
      it.rotl(it.node(l, x, y, v, it.rotr(t)))

def it.jr.fix(+l: IT, +x: U32, +y: U32, +v: U32, +t: IT) -> IT:
  +wl = it.size(l)
  it.jr.pick(like(wl, it.size(t)), Bool.and(like(wl, it.lsize(t)), like((wl + it.lsize(t) : U32), it.rsize(t))), l, x, y, v, t)

@unsafe
def it.jr.at(lk: Bool, +m1: IT, +x: U32, +y: U32, +v: U32, +m2: IT) -> IT:
  match lk:
    case True{}:
      it.node(m1, x, y, v, m2)
    case False{}:
      match m1:
        case ILeaf{}:
          it.node(ILeaf{}, x, y, v, m2)
        case INode{+l, +kx, +ky, +kv, _, +r, _}:
          it.jr.fix(l, kx, ky, kv, it.jr(r, x, y, v, m2))

# joinRight: m1 the heavier
@unsafe
def it.jr(+m1: IT, +x: U32, +y: U32, +v: U32, +m2: IT) -> IT:
  it.jr.at(like(it.size(m1), it.size(m2)), m1, x, y, v, m2)

def it.join.at(h1: Bool, h2: Bool, +m1: IT, +x: U32, +y: U32, +v: U32, +m2: IT) -> IT:
  match h1 h2:
    case True{} _:
      it.jr(m1, x, y, v, m2)
    case False{} True{}:
      it.jl(m1, x, y, v, m2)
    case False{} False{}:
      it.node(m1, x, y, v, m2)

def it.join(+m1: IT, +x: U32, +y: U32, +v: U32, +m2: IT) -> IT:
  it.join.at(heavy(it.size(m1), it.size(m2)), heavy(it.size(m2), it.size(m1)), m1, x, y, v, m2)

# split's result: (left, SOME v or NONE, right)
type IS is Data:
  IS{l: IT, f: Bool, v: U32, r: IT}

def it.split.lt(+x: U32, +y: U32, +v: U32, +r: IT, +q: IS) -> IS:
  match q:
    case IS{+ll, +f, +sv, +lr}:
      IS{ll, f, sv, it.join(lr, x, y, v, r)}

def it.split.gt(+l: IT, +x: U32, +y: U32, +v: U32, +q: IS) -> IS:
  match q:
    case IS{+rl, +f, +sv, +rr}:
      IS{it.join(l, x, y, v, rl), f, sv, rr}

@unsafe
def it.split.at(c: Cmp, +ky: U32, +l: IT, +x: U32, +y: U32, +v: U32, +r: IT) -> IS:
  match c:
    case EQ{}:
      IS{l, True{}, v, r}
    case LT{}:
      it.split.lt(x, y, v, r, it.split(l, ky))
    case GT{}:
      it.split.gt(l, x, y, v, it.split(r, ky))

# split m (by y)
@unsafe
def it.split(+m: IT, +ky: U32) -> IS:
  match m:
    case ILeaf{}:
      IS{ILeaf{}, False{}, 0, ILeaf{}}
    case INode{+l, +x, +y, +v, _, +r, _}:
      it.split.at(U32.cmp(ky, y), ky, l, x, y, v, r)

def it.is_leaf(+m: IT) -> Bool:
  match m:
    case ILeaf{}:
      True{}
    case INode{_, _, _, _, _, _, _}:
      False{}

@unsafe
def it.union.par(big: Bool, +l1: IT, +l2: IT, +r1: IT, +r2: IT, +x: U32, +y: U32, +v: U32) -> IT:
  match big:
    case True{}:
      ul ur = it.union(l1, l2) it.union(r1, r2)
      it.join(ul, x, y, v, ur)
    case False{}:
      it.join(it.union(l1, l2), x, y, v, it.union(r1, r2))

@unsafe
def it.union.go(+s1: U32, +l1: IT, +x: U32, +y: U32, +v: U32, +r1: IT, +q: IS) -> IT:
  match q:
    case IS{+l2, +f, +sv, +r2}:
      it.union.par(U32.is_gt(s1, 100), l1, l2, r1, r2, x, y, Bool.pick(U32, f, (v + sv : U32), v))

@unsafe
def it.union.at(a: Bool, b: Bool, +m1: IT, +m2: IT) -> IT:
  match a b:
    case True{} _:
      m2
    case False{} True{}:
      m1
    case False{} False{}:
      match m1:
        case ILeaf{}:
          m2
        case INode{+l1, +x1, +y1, +v1, _, +r1, +s1}:
          it.union.go(s1, l1, x1, y1, v1, r1, it.split(m2, y1))

# union m1 m2 (Int.+): the halves in parallel above 100 nodes
@unsafe
def it.union(+m1: IT, +m2: IT) -> IT:
  it.union.at(it.is_leaf(m1), it.is_leaf(m2), m1, m2)

# aug_project id (op+) on y: aug_proj_left (keys <= ky)
@unsafe
def it.left.at(c: Cmp, +l: IT, +v: U32, +r: IT, +ky: U32, +acc: U32) -> U32:
  match c:
    case LT{}:
      it.left(l, ky, acc)
    case EQ{}:
      (acc + (it.aug(l) + v) : U32)
    case GT{}:
      it.left(r, ky, (acc + (it.aug(l) + v) : U32))

@unsafe
def it.left(+m: IT, +ky: U32, +acc: U32) -> U32:
  match m:
    case ILeaf{}:
      acc
    case INode{+l, _, +y, +v, _, +r, _}:
      it.left.at(U32.cmp(ky, y), l, v, r, ky, acc)

# aug_proj_right (keys >= ky)
@unsafe
def it.right.at(c: Cmp, +l: IT, +v: U32, +r: IT, +ky: U32, +acc: U32) -> U32:
  match c:
    case LT{}:
      it.right(l, ky, (acc + (v + it.aug(r)) : U32))
    case EQ{}:
      (acc + (v + it.aug(r)) : U32)
    case GT{}:
      it.right(r, ky, acc)

@unsafe
def it.right(+m: IT, +ky: U32, +acc: U32) -> U32:
  match m:
    case ILeaf{}:
      acc
    case INode{+l, _, +y, +v, _, +r, _}:
      it.right.at(U32.cmp(ky, y), l, v, r, ky, acc)

@unsafe
def it.range.at(lt: Bool, gt: Bool, +l: IT, +v: U32, +r: IT, +y1: U32, +y2: U32) -> U32:
  match lt gt:
    case True{} _:
      it.range(r, y1, y2)
    case False{} True{}:
      it.range(l, y1, y2)
    case False{} False{}:
      ((it.right(l, y1, 0) + v) + it.left(r, y2, 0) : U32)

# aug_range m k1 k2 on y: until_root_in_range, then the left and right sides
@unsafe
def it.range(+m: IT, +y1: U32, +y2: U32) -> U32:
  match m:
    case ILeaf{}:
      0
    case INode{+l, _, +y, +v, _, +r, _}:
      it.range.at(U32.is_lt(y, y1), U32.is_gt(y, y2), l, v, r, y1, y2)

# OuterRangeTree: PAM(ORTree), keyed by x, aug = the inner tree of the subtree
# ----------------------------------------------------------------------------

type OT is Data:
  OLeaf{}
  ONode{l: OT, x: U32, y: U32, v: U32, a: IT, r: OT, s: U32}

def ot.size(+m: OT) -> U32:
  match m:
    case OLeaf{}:
      0
    case ONode{_, _, _, _, _, _, +s}:
      s

def ot.aug(+m: OT) -> IT:
  match m:
    case OLeaf{}:
      ILeaf{}
    case ONode{_, _, _, _, +a, _, _}:
      a

def ot.lsize(+m: OT) -> U32:
  match m:
    case OLeaf{}:
      0
    case ONode{+l, _, _, _, _, _, _}:
      ot.size(l)

def ot.rsize(+m: OT) -> U32:
  match m:
    case OLeaf{}:
      0
    case ONode{_, _, _, _, _, +r, _}:
      ot.size(r)

# compose: a = union (aug l) (union (singleton k v) (aug r))
def ot.node(+l: OT, +x: U32, +y: U32, +v: U32, +r: OT) -> OT:
  ONode{l, x, y, v, it.union(ot.aug(l), it.union(it.single(x, y, v), ot.aug(r))), r, (ot.size(l) + ot.size(r) + 1 : U32)}

def ot.single(+x: U32, +y: U32, +v: U32) -> OT:
  ONode{OLeaf{}, x, y, v, it.single(x, y, v), OLeaf{}, 1}

def ot.rotl(+m: OT) -> OT:
  match m:
    case OLeaf{}:
      OLeaf{}
    case ONode{+l, +x, +y, +v, +a, +r, +s}:
      match r:
        case OLeaf{}:
          ONode{l, x, y, v, a, OLeaf{}, s}
        case ONode{+rl, +rx, +ry, +rv, _, +rr, _}:
          ot.node(ot.node(l, x, y, v, rl), rx, ry, rv, rr)

def ot.rotr(+m: OT) -> OT:
  match m:
    case OLeaf{}:
      OLeaf{}
    case ONode{+l, +x, +y, +v, +a, +r, +s}:
      match l:
        case OLeaf{}:
          ONode{OLeaf{}, x, y, v, a, r, s}
        case ONode{+ll, +lx, +ly, +lv, _, +lr, _}:
          ot.node(ll, lx, ly, lv, ot.node(lr, x, y, v, r))

def ot.jl.pick(a: Bool, b: Bool, +t: OT, +x: U32, +y: U32, +v: U32, +r: OT) -> OT:
  match a b:
    case True{} _:
      ot.node(t, x, y, v, r)
    case False{} True{}:
      ot.rotr(ot.node(t, x, y, v, r))
    case False{} False{}:
      ot.rotr(ot.node(ot.rotl(t), x, y, v, r))

def ot.jl.fix(+t: OT, +x: U32, +y: U32, +v: U32, +r: OT) -> OT:
  +wr = ot.size(r)
  ot.jl.pick(like(ot.size(t), wr), Bool.and(like(ot.rsize(t), wr), like(ot.lsize(t), (ot.rsize(t) + wr : U32))), t, x, y, v, r)

@unsafe
def ot.jl.at(lk: Bool, +m1: OT, +x: U32, +y: U32, +v: U32, +m2: OT) -> OT:
  match lk:
    case True{}:
      ot.node(m1, x, y, v, m2)
    case False{}:
      match m2:
        case OLeaf{}:
          ot.node(m1, x, y, v, OLeaf{})
        case ONode{+l, +kx, +ky, +kv, _, +r, _}:
          ot.jl.fix(ot.jl(m1, x, y, v, l), kx, ky, kv, r)

@unsafe
def ot.jl(+m1: OT, +x: U32, +y: U32, +v: U32, +m2: OT) -> OT:
  ot.jl.at(like(ot.size(m1), ot.size(m2)), m1, x, y, v, m2)

def ot.jr.pick(a: Bool, b: Bool, +l: OT, +x: U32, +y: U32, +v: U32, +t: OT) -> OT:
  match a b:
    case True{} _:
      ot.node(l, x, y, v, t)
    case False{} True{}:
      ot.rotl(ot.node(l, x, y, v, t))
    case False{} False{}:
      ot.rotl(ot.node(l, x, y, v, ot.rotr(t)))

def ot.jr.fix(+l: OT, +x: U32, +y: U32, +v: U32, +t: OT) -> OT:
  +wl = ot.size(l)
  ot.jr.pick(like(wl, ot.size(t)), Bool.and(like(wl, ot.lsize(t)), like((wl + ot.lsize(t) : U32), ot.rsize(t))), l, x, y, v, t)

@unsafe
def ot.jr.at(lk: Bool, +m1: OT, +x: U32, +y: U32, +v: U32, +m2: OT) -> OT:
  match lk:
    case True{}:
      ot.node(m1, x, y, v, m2)
    case False{}:
      match m1:
        case OLeaf{}:
          ot.node(OLeaf{}, x, y, v, m2)
        case ONode{+l, +kx, +ky, +kv, _, +r, _}:
          ot.jr.fix(l, kx, ky, kv, ot.jr(r, x, y, v, m2))

@unsafe
def ot.jr(+m1: OT, +x: U32, +y: U32, +v: U32, +m2: OT) -> OT:
  ot.jr.at(like(ot.size(m1), ot.size(m2)), m1, x, y, v, m2)

def ot.join.at(h1: Bool, h2: Bool, +m1: OT, +x: U32, +y: U32, +v: U32, +m2: OT) -> OT:
  match h1 h2:
    case True{} _:
      ot.jr(m1, x, y, v, m2)
    case False{} True{}:
      ot.jl(m1, x, y, v, m2)
    case False{} False{}:
      ot.node(m1, x, y, v, m2)

def ot.join(+m1: OT, +x: U32, +y: U32, +v: U32, +m2: OT) -> OT:
  ot.join.at(heavy(ot.size(m1), ot.size(m2)), heavy(ot.size(m2), ot.size(m1)), m1, x, y, v, m2)

# The query: aug_project g' (op+) on x, g' ri = InnerRangeTree.aug_range ri p1 p2
# ------------------------------------------------------------------------------

type QP is Data:
  QP{x1: U32, y1: U32, x2: U32, y2: U32}

def ga(+t: IT, +q: QP) -> U32:
  match q:
    case QP{+x1, +y1, +x2, +y2}:
      it.range(t, y1, y2)

# ga (T.g (k, v)): the inner range of a singleton
def gkv(+x: U32, +y: U32, +v: U32, +q: QP) -> U32:
  ga(it.single(x, y, v), q)

@unsafe
def ot.left.at(c: Cmp, +l: OT, +x: U32, +y: U32, +v: U32, +r: OT, +kx: U32, +acc: U32, +q: QP) -> U32:
  match c:
    case LT{}:
      ot.left(l, kx, acc, q)
    case EQ{}:
      (acc + (ga(ot.aug(l), q) + gkv(x, y, v, q)) : U32)
    case GT{}:
      ot.left(r, kx, (acc + (ga(ot.aug(l), q) + gkv(x, y, v, q)) : U32), q)

# aug_proj_left (keys <= kx)
@unsafe
def ot.left(+m: OT, +kx: U32, +acc: U32, +q: QP) -> U32:
  match m:
    case OLeaf{}:
      acc
    case ONode{+l, +x, +y, +v, _, +r, _}:
      ot.left.at(U32.cmp(kx, x), l, x, y, v, r, kx, acc, q)

@unsafe
def ot.right.at(c: Cmp, +l: OT, +x: U32, +y: U32, +v: U32, +r: OT, +kx: U32, +acc: U32, +q: QP) -> U32:
  match c:
    case LT{}:
      ot.right(l, kx, (acc + (gkv(x, y, v, q) + ga(ot.aug(r), q)) : U32), q)
    case EQ{}:
      (acc + (gkv(x, y, v, q) + ga(ot.aug(r), q)) : U32)
    case GT{}:
      ot.right(r, kx, acc, q)

# aug_proj_right (keys >= kx)
@unsafe
def ot.right(+m: OT, +kx: U32, +acc: U32, +q: QP) -> U32:
  match m:
    case OLeaf{}:
      acc
    case ONode{+l, +x, +y, +v, _, +r, _}:
      ot.right.at(U32.cmp(kx, x), l, x, y, v, r, kx, acc, q)

@unsafe
def ot.proj.at(lt: Bool, gt: Bool, +l: OT, +x: U32, +y: U32, +v: U32, +r: OT, +q: QP) -> U32:
  match lt gt:
    case True{} _:
      ot.proj(r, q)
    case False{} True{}:
      ot.proj(l, q)
    case False{} False{}:
      match q:
        case QP{+x1, +y1, +x2, +y2}:
          ((ot.right(l, x1, 0, q) + gkv(x, y, v, q)) + ot.left(r, x2, 0, q) : U32)

# aug_proj: until_root_in_range on x, then the two sides
@unsafe
def ot.proj(+m: OT, +q: QP) -> U32:
  match m:
    case OLeaf{}:
      0
    case ONode{+l, +x, +y, +v, _, +r, _}:
      match q:
        case QP{+x1, +y1, +x2, +y2}:
          ot.proj.at(U32.is_lt(x, x1), U32.is_gt(x, x2), l, x, y, v, r, q)

# The input and the build
# -----------------------

type T3 is Type:
  T3{a: Array<U32>, b: Array<U32>, c: Array<U32>}

def t3.mk(fa: Array<U32> & Array<U32>, fb: Array<U32> & Array<U32>, fc: Array<U32> & Array<U32>) -> T3 & T3:
  (a0, a1) = fa
  (b0, b1) = fb
  (c0, c1) = fc
  (T3{a0, b0, c0}, T3{a1, b1, c1})

def t3.split(t: T3) -> T3 & T3:
  T3{a, b, c} = t
  t3.mk(Array.fork(U32, a), Array.fork(U32, b), Array.fork(U32, c))

def t3.join(l: T3, r: T3) -> T3:
  T3{a0, b0, c0} = l
  T3{a1, b1, c1} = r
  T3{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1)}

def t3.new(+n: U32) -> T3:
  T3{Array.new(U32, depth(U32.max(n, 2)), 0), Array.new(U32, depth(U32.max(n, 2)), 0), Array.new(U32, depth(U32.max(n, 2)), 0)}

# a T3 and the three values of one of its slots
type G3 is Type:
  G3{t: T3, x: U32, y: U32, z: U32}

def get3.c(+x: U32, +y: U32, a: Array<U32>, b: Array<U32>, r: Array<U32> & U32) -> G3:
  (c, +z) = r
  G3{T3{a, b, c}, x, y, z}

def get3.b(+i: U32, +x: U32, a: Array<U32>, c: Array<U32>, r: Array<U32> & U32) -> G3:
  (b, +y) = r
  get3.c(x, y, a, b, c[i])

def get3.a(+i: U32, b: Array<U32>, c: Array<U32>, r: Array<U32> & U32) -> G3:
  (a, +x) = r
  get3.b(i, x, a, c, b[i])

def get3(+i: U32, t: T3) -> G3:
  T3{a, b, c} = t
  get3.a(i, b, c, a[i])

def set3(+i: U32, +x: U32, +y: U32, +z: U32, t: T3) -> T3:
  T3{a, b, c} = t
  T3{a[i] <- x, b[i] <- y, c[i] <- z}

def rn.loop(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      rn.loop(p, (i + 1 : U32), a[i] <- rnd(i))

# rand_coordinate i
def rn.body(+e: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  rn.loop(U32.to_nat((hi - lo : U32)), lo, a)

# the random numbers, the points
type RP is Type:
  RP{r: Array<U32>, p: T3}

def rp.mk(fa: Array<U32> & Array<U32>, fb: T3 & T3) -> RP & RP:
  (a0, a1) = fa
  (b0, b1) = fb
  (RP{a0, b0}, RP{a1, b1})

def rp.split(t: RP) -> RP & RP:
  RP{a, b} = t
  rp.mk(Array.fork(U32, a), t3.split(b))

def rp.join(l: RP, r: RP) -> RP:
  RP{a0, b0} = l
  RP{a1, b1} = r
  RP{Array.join(U32, a0, a1), t3.join(b0, b1)}

@unsafe
def pt.w(+k: Nat, +i: U32, +n: U32, +x: U32, +y: U32, p: T3, q: Array<U32> & U32) -> RP:
  (r, +w) = q
  pt.loop(k, (i + 1 : U32), n, RP{r, set3(i, x, y, w, p)})

def pt.y(+k: Nat, +i: U32, +n: U32, +x: U32, p: T3, q: Array<U32> & U32) -> RP:
  (r, +y) = q
  pt.w(k, i, n, x, y, p, r[(i + 2 * n : U32)])

def pt.x(+k: Nat, +i: U32, +n: U32, p: T3, q: Array<U32> & U32) -> RP:
  (r, +x) = q
  pt.y(k, i, n, x, p, r[(i + n : U32)])

# point i: ((get i, get (i + n)), get (i + 2n))
@unsafe
def pt.loop(+k: Nat, +i: U32, +n: U32, t: RP) -> RP:
  match k:
    case 0n:
      t
    case 1n+p:
      RP{r, ps} = t
      pt.x(p, i, n, ps, r[i])

def pt.body(+n: U32, +lo: U32, +hi: U32, t: RP) -> RP:
  pt.loop(U32.to_nat((hi - lo : U32)), lo, n, t)

# the points, the (x, index) pairs
type PI is Type:
  PI{p: T3, a: Array<U32>}

def pi.mk(fa: T3 & T3, fb: Array<U32> & Array<U32>) -> PI & PI:
  (a0, a1) = fa
  (b0, b1) = fb
  (PI{a0, b0}, PI{a1, b1})

def pi.split(t: PI) -> PI & PI:
  PI{a, b} = t
  pi.mk(t3.split(a), Array.fork(U32, b))

def pi.join(l: PI, r: PI) -> PI:
  PI{a0, b0} = l
  PI{a1, b1} = r
  PI{t3.join(a0, a1), Array.join(U32, b0, b1)}

@unsafe
def idx.put(+k: Nat, +i: U32, a: Array<U32>, g: G3) -> PI:
  G3{p, +x, +y, +w} = g
  a = a[(2 * i : U32)] <- x
  idx.loop(k, (i + 1 : U32), PI{p, a[(2 * i + 1 : U32)] <- i})

# idx = Seq.tabulate (fn i => i), as (x of point i, i) pairs for the sort
@unsafe
def idx.loop(+k: Nat, +i: U32, t: PI) -> PI:
  match k:
    case 0n:
      t
    case 1n+p:
      PI{ps, a} = t
      idx.put(p, i, a, get3(i, ps))

def idx.body(+e: U32, +lo: U32, +hi: U32, t: PI) -> PI:
  idx.loop(U32.to_nat((hi - lo : U32)), lo, t)

# the points, the sorted pairs, the sorted points
type PS is Type:
  PS{p: T3, a: Array<U32>, s: T3}

def ps.mk(fa: T3 & T3, fb: Array<U32> & Array<U32>, fc: T3 & T3) -> PS & PS:
  (a0, a1) = fa
  (b0, b1) = fb
  (c0, c1) = fc
  (PS{a0, b0, c0}, PS{a1, b1, c1})

def ps.split(t: PS) -> PS & PS:
  PS{a, b, c} = t
  ps.mk(t3.split(a), Array.fork(U32, b), t3.split(c))

def ps.join(l: PS, r: PS) -> PS:
  PS{a0, b0, c0} = l
  PS{a1, b1, c1} = r
  PS{t3.join(a0, a1), Array.join(U32, b0, b1), t3.join(c0, c1)}

@unsafe
def map.put(+k: Nat, +i: U32, a: Array<U32>, s: T3, g: G3) -> PS:
  G3{p, +x, +y, +w} = g
  map.loop(k, (i + 1 : U32), PS{p, a, set3(i, x, y, w, s)})

def map.j(+k: Nat, +i: U32, p: T3, s: T3, r: Array<U32> & U32) -> PS:
  (a, +j) = r
  map.put(k, i, a, s, get3(j, p))

# ss' = Seq.map (Seq.nth ss) idx'
@unsafe
def map.loop(+k: Nat, +i: U32, t: PS) -> PS:
  match k:
    case 0n:
      t
    case 1n+p:
      PS{ps, a, s} = t
      map.j(p, i, ps, s, a[(2 * i + 1 : U32)])

def map.body(+e: U32, +lo: U32, +hi: U32, t: PS) -> PS:
  map.loop(U32.to_nat((hi - lo : U32)), lo, t)

def bs.leaf(g: G3) -> T3 & OT:
  G3{t, +x, +y, +w} = g
  (t, ot.single(x, y, w))

def bs.mid(l: OT, r: OT, g: G3) -> T3 & OT:
  G3{t, +x, +y, +w} = g
  (t, ot.join(l, x, y, w, r))

def bs.join(+m: U32, l: T3 & OT, r: T3 & OT) -> T3 & OT:
  (t0, ol) = l
  (t1, or) = r
  bs.mid(ol, or, get3(m, t3.join(t0, t1)))

@unsafe
def bs.seq2(+m: U32, +j: U32, q: T3 & OT) -> T3 & OT:
  (t, ol) = q
  bs.seq3(m, ol, bs((m + 1 : U32), j, t))

def bs.seq3(+m: U32, ol: OT, q: T3 & OT) -> T3 & OT:
  (t, or) = q
  bs.mid(ol, or, get3(m, t))

@unsafe
def bs.par(+i: U32, +m: U32, +j: U32, f: T3 & T3) -> T3 & OT:
  (t0, t1) = f
  l r = bs(i, m, t0) bs((m + 1 : U32), j, t1)
  bs.join(m, l, r)

@unsafe
def bs.at(empty: Bool, one: Bool, big: Bool, +i: U32, +j: U32, t: T3) -> T3 & OT:
  match empty one big:
    case True{} _ _:
      (t, OLeaf{})
    case False{} True{} _:
      bs.leaf(get3(i, t))
    case False{} False{} True{}:
      bs.par(i, (i + (j - i) / 2 : U32), j, t3.split(t))
    case False{} False{} False{}:
      +m = (i + (j - i) / 2 : U32)
      bs.seq2(m, j, bs(i, m, t))

# build_sorted s i j: the halves in parallel above 1000 points
@unsafe
def bs(+i: U32, +j: U32, t: T3) -> T3 & OT:
  bs.at(U32.is_eq(i, j), U32.is_eq((i + 1 : U32), j), U32.is_gt((j - i : U32), 1000), i, j, t)

# The queries
# -----------

# query i: p1 = randPt (4i), p2 = randPt (4i + 2)
def query(+t: OT, +i: U32) -> U32:
  ot.proj(t, QP{rnd((4 * i : U32)), rnd((4 * i + 1 : U32)), rnd((4 * i + 2 : U32)), rnd((4 * i + 3 : U32))})

def q.loop(+k: Nat, +i: U32, +t: OT, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      q.loop(p, (i + 1 : U32), t, a[i] <- query(t, i))

def q.body(+t: OT, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  q.loop(U32.to_nat((hi - lo : U32)), lo, t, a)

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

# Util.summarizeArray 10 Int.toString, for n > 10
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

def report.go(+n: U32, +q: U32, r: Array<U32> & String) -> String:
  (a, s) = r
  "n " ++ U32.show(n) ++ "\nq " ++ U32.show(q) ++ "\nresult " ++ s ++ "\ncheck " ++ U32.show(check.go(U32.to_nat((q - 1 : U32)), 0, 0, a[0]))

# Driver
# ------

def run.tree(+n: U32, +q: U32, r: T3 & OT) -> String:
  (t, +tree) = r
  report.go(n, q, summary(q, pfor(~Array<U32>, ~OT, ~a.split, ~a.join, ~q.body, tree, 100, 0, q, Array.new(U32, depth(q), 0))))

def run.map(+n: U32, +q: U32, t: PS) -> String:
  PS{p, a, s} = t
  run.tree(n, q, bs(0, n, s))

def run.sort(+n: U32, +q: U32, t: PI) -> String:
  PI{p, a} = t
  run.map(n, q, pfor(~PS, ~U32, ~ps.split, ~ps.join, ~map.body, 0, 5000, 0, n, PS{p, sort_ip(n, a), t3.new(n)}))

def run.pts(+n: U32, +q: U32, t: RP) -> String:
  RP{r, p} = t
  run.sort(n, q, pfor(~PI, ~U32, ~pi.split, ~pi.join, ~idx.body, 0, 5000, 0, n, PI{p, Array.new(U32, depth((2 * n : U32)), 0)}))

def run(+n: U32, +q: U32) -> String:
  run.pts(n, q, pfor(~RP, ~U32, ~rp.split, ~rp.join, ~pt.body, n, 5000, 0, n, RP{pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~rn.body, 0, 5000, 0, (3 * n : U32), Array.new(U32, depth((3 * n : U32)), 0)), t3.new(n)}))

def run.nq(+n: U32) -> String:
  run(n, (n / 20 : U32))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run.nq(U32.from_nat(Nat.mul(1000000n, List.length(&1, String, args)))))
