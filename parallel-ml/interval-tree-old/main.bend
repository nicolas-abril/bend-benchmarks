# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/interval-tree-old/
# new-main.sml and IntervalTree.sml (the program interval-tree-old.mlb builds),
# with MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/AugMap.sml
# (PAM: weight-balanced join, join2, build, up_to, aug_filter), Mergesort.sml,
# Merge.sml, BinarySearch.sml, Quicksort.sml, SeqBasis.sml and Util.sml
# (hash32); deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# interval-tree-old: n intervals in an interval map and q stabbing queries,
# n = 1,000,000 and q = 100 times the number of command-line words
# (new-main.sml's defaults). Interval i is randSeg (2i), as in interval-tree.
# IntervalMap.interval_map: PAM.build sorts the indices by start
# (Mergesort.sortInPlace), gathers the intervals in that order, and
# build_sorted makes a weight-balanced tree keyed by start (aug: the largest
# end), its halves in parallel above 1000 intervals. Query i (SeqBasis.tabulate
# 1, in parallel) at x = randRange 1 max (2n + i) is the size of report_all:
# up_to x (the intervals starting at most at x, by joins down one path), then
# aug_filter (fn e => e > x), which rebuilds the whole of that tree with join
# and join2, its two sides in parallel above 100 nodes. Prints what
# new-main.sml prints (minus its timing lines).
#
# The tree is a Bend datatype (Data, shared by the queries). The sort works on
# (start, index) pairs, two slots of one array. The arrays are shared between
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
# Weight balance (WB 0.28): size_heavy s1 s2 = ratio * s1 > s2, ratio =
# 0.28 / (1 - 0.28) in doubles, which is 7 s1 >= 18 s2 (s1 > 0) for these sizes
# ------------------------------------------------------------------------------

def heavy(+s1: U32, +s2: U32) -> Bool:
  Bool.and(U32.is_ne(s1, 0), U32.is_ge((7 * s1 : U32), (18 * s2 : U32)))

def like(+s1: U32, +s2: U32) -> Bool:
  Bool.and(Bool.not(heavy(s1, s2)), Bool.not(heavy(s2, s1)))

# IntervalMap: PAM(ITree), keyed by the start, aug = the largest end
# ------------------------------------------------------------------

type IT is Data:
  ILeaf{}
  INode{l: IT, k: U32, v: U32, a: U32, r: IT, s: U32}

def it.size(+m: IT) -> U32:
  match m:
    case ILeaf{}:
      0
    case INode{_, _, _, _, _, +s}:
      s

def it.aug(+m: IT) -> U32:
  match m:
    case ILeaf{}:
      0
    case INode{_, _, _, +a, _, _}:
      a

def it.lsize(+m: IT) -> U32:
  match m:
    case ILeaf{}:
      0
    case INode{+l, _, _, _, _, _}:
      it.size(l)

def it.rsize(+m: IT) -> U32:
  match m:
    case ILeaf{}:
      0
    case INode{_, _, _, _, +r, _}:
      it.size(r)

# compose
def it.node(+l: IT, +k: U32, +v: U32, +r: IT) -> IT:
  INode{l, k, v, U32.max(it.aug(l), U32.max(v, it.aug(r))), r, (it.size(l) + it.size(r) + 1 : U32)}

def it.single(+k: U32, +v: U32) -> IT:
  INode{ILeaf{}, k, v, v, ILeaf{}, 1}

def it.rotl(+m: IT) -> IT:
  match m:
    case ILeaf{}:
      ILeaf{}
    case INode{+l, +k, +v, +a, +r, +s}:
      match r:
        case ILeaf{}:
          INode{l, k, v, a, ILeaf{}, s}
        case INode{+rl, +rk, +rv, _, +rr, _}:
          it.node(it.node(l, k, v, rl), rk, rv, rr)

def it.rotr(+m: IT) -> IT:
  match m:
    case ILeaf{}:
      ILeaf{}
    case INode{+l, +k, +v, +a, +r, +s}:
      match l:
        case ILeaf{}:
          INode{ILeaf{}, k, v, a, r, s}
        case INode{+ll, +lk, +lv, _, +lr, _}:
          it.node(ll, lk, lv, it.node(lr, k, v, r))

def it.jl.pick(a: Bool, b: Bool, +t: IT, +k: U32, +v: U32, +r: IT) -> IT:
  match a b:
    case True{} _:
      it.node(t, k, v, r)
    case False{} True{}:
      it.rotr(it.node(t, k, v, r))
    case False{} False{}:
      it.rotr(it.node(it.rotl(t), k, v, r))

def it.jl.fix(+t: IT, +k: U32, +v: U32, +r: IT) -> IT:
  +wr = it.size(r)
  it.jl.pick(like(it.size(t), wr), Bool.and(like(it.rsize(t), wr), like(it.lsize(t), (it.rsize(t) + wr : U32))), t, k, v, r)

@unsafe
def it.jl.at(lk: Bool, +m1: IT, +k: U32, +v: U32, +m2: IT) -> IT:
  match lk:
    case True{}:
      it.node(m1, k, v, m2)
    case False{}:
      match m2:
        case ILeaf{}:
          it.node(m1, k, v, ILeaf{})
        case INode{+l, +kk, +kv, _, +r, _}:
          it.jl.fix(it.jl(m1, k, v, l), kk, kv, r)

# joinLeft: m2 the heavier
@unsafe
def it.jl(+m1: IT, +k: U32, +v: U32, +m2: IT) -> IT:
  it.jl.at(like(it.size(m1), it.size(m2)), m1, k, v, m2)

def it.jr.pick(a: Bool, b: Bool, +l: IT, +k: U32, +v: U32, +t: IT) -> IT:
  match a b:
    case True{} _:
      it.node(l, k, v, t)
    case False{} True{}:
      it.rotl(it.node(l, k, v, t))
    case False{} False{}:
      it.rotl(it.node(l, k, v, it.rotr(t)))

def it.jr.fix(+l: IT, +k: U32, +v: U32, +t: IT) -> IT:
  +wl = it.size(l)
  it.jr.pick(like(wl, it.size(t)), Bool.and(like(wl, it.lsize(t)), like((wl + it.lsize(t) : U32), it.rsize(t))), l, k, v, t)

@unsafe
def it.jr.at(lk: Bool, +m1: IT, +k: U32, +v: U32, +m2: IT) -> IT:
  match lk:
    case True{}:
      it.node(m1, k, v, m2)
    case False{}:
      match m1:
        case ILeaf{}:
          it.node(ILeaf{}, k, v, m2)
        case INode{+l, +kk, +kv, _, +r, _}:
          it.jr.fix(l, kk, kv, it.jr(r, k, v, m2))

# joinRight: m1 the heavier
@unsafe
def it.jr(+m1: IT, +k: U32, +v: U32, +m2: IT) -> IT:
  it.jr.at(like(it.size(m1), it.size(m2)), m1, k, v, m2)

def it.join.at(h1: Bool, h2: Bool, +m1: IT, +k: U32, +v: U32, +m2: IT) -> IT:
  match h1 h2:
    case True{} _:
      it.jr(m1, k, v, m2)
    case False{} True{}:
      it.jl(m1, k, v, m2)
    case False{} False{}:
      it.node(m1, k, v, m2)

def it.join(+m1: IT, +k: U32, +v: U32, +m2: IT) -> IT:
  it.join.at(heavy(it.size(m1), it.size(m2)), heavy(it.size(m2), it.size(m1)), m1, k, v, m2)


# splitLast: (the tree without its greatest element, that element)
type SL is Data:
  SL{m: IT, k: U32, v: U32}

def it.sl.fin(+l: IT, +k: U32, +v: U32, +q: SL) -> SL:
  match q:
    case SL{+m, +k2, +v2}:
      SL{it.join(l, k, v, m), k2, v2}

@unsafe
def it.split_last(+l: IT, +k: U32, +v: U32, +r: IT) -> SL:
  match r:
    case ILeaf{}:
      SL{l, k, v}
    case INode{+rl, +rk, +rv, _, +rr, _}:
      it.sl.fin(l, k, v, it.split_last(rl, rk, rv, rr))

def it.join2.go(+m2: IT, +q: SL) -> IT:
  match q:
    case SL{+m, +k, +v}:
      it.join(m, k, v, m2)

# join2 m1 m2
def it.join2(+m1: IT, +m2: IT) -> IT:
  match m1:
    case ILeaf{}:
      m2
    case INode{+l, +k, +v, _, +r, _}:
      it.join2.go(m2, it.split_last(l, k, v, r))

@unsafe
def it.up_to.at(c: Cmp, +l: IT, +k: U32, +v: U32, +r: IT, +x: U32) -> IT:
  match c:
    case LT{}:
      it.up_to(l, x)
    case EQ{}:
      it.join2(l, it.single(k, v))
    case GT{}:
      it.join(l, k, v, it.up_to(r, x))

# up_to m x: the elements of key at most x
@unsafe
def it.up_to(+m: IT, +x: U32) -> IT:
  match m:
    case ILeaf{}:
      ILeaf{}
    case INode{+l, +k, +v, _, +r, _}:
      it.up_to.at(U32.cmp(x, k), l, k, v, r, x)

def it.af.fin(keep: Bool, +l: IT, +k: U32, +v: U32, +r: IT) -> IT:
  match keep:
    case True{}:
      it.join(l, k, v, r)
    case False{}:
      it.join2(l, r)

@unsafe
def it.af.at(big: Bool, +l: IT, +k: U32, +v: U32, +r: IT, +p: U32) -> IT:
  match big:
    case True{}:
      x y = it.aug_filter(l, p) it.aug_filter(r, p)
      it.af.fin(U32.is_gt(v, p), x, k, v, y)
    case False{}:
      it.af.fin(U32.is_gt(v, p), it.aug_filter(l, p), k, v, it.aug_filter(r, p))

# aug_filter m (fn q => q > p): both sides (in parallel above 100 nodes), then
# the node kept when its end is above p
@unsafe
def it.aug_filter(+m: IT, +p: U32) -> IT:
  match m:
    case ILeaf{}:
      ILeaf{}
    case INode{+l, +k, +v, _, +r, +s}:
      it.af.at(U32.is_gt(s, 100), l, k, v, r, p)

# The input and the build
# -----------------------

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

# randRange i j seed
def rrange(+i: U32, +j: U32, +seed: U32) -> U32:
  (i + hash(seed) % (j - i) : U32)

def seg.loop(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      +s = (2 * i : U32)
      +lo = rrange(1, 1000000000, s)
      a = a[(2 * i : U32)] <- lo
      seg.loop(p, (i + 1 : U32), a[(2 * i + 1 : U32)] <- rrange(lo, (lo + 1 + (1000000000 - lo) / 100 : U32), (s + 1 : U32)))

# input i = randSeg (2i), two slots: (start, end)
def seg.body(+e: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  seg.loop(U32.to_nat((hi - lo : U32)), lo, a)

type T2 is Type:
  T2{a: Array<U32>, b: Array<U32>}

def t2.mk(fa: Array<U32> & Array<U32>, fb: Array<U32> & Array<U32>) -> T2 & T2:
  (a0, a1) = fa
  (b0, b1) = fb
  (T2{a0, b0}, T2{a1, b1})

def t2.split(t: T2) -> T2 & T2:
  T2{a, b} = t
  t2.mk(Array.fork(U32, a), Array.fork(U32, b))

def t2.join(l: T2, r: T2) -> T2:
  T2{a0, b0} = l
  T2{a1, b1} = r
  T2{Array.join(U32, a0, a1), Array.join(U32, b0, b1)}

@unsafe
def idx.k(+k: Nat, +i: U32, p: Array<U32>, r: Array<U32> & U32) -> T2:
  (s, +x) = r
  p = p[(2 * i : U32)] <- x
  idx.loop(k, (i + 1 : U32), T2{s, p[(2 * i + 1 : U32)] <- i})

# idx = Seq.tabulate (fn i => i), over T2{input, pairs} as (key of i, i) pairs
# for the sort
@unsafe
def idx.loop(+k: Nat, +i: U32, t: T2) -> T2:
  match k:
    case 0n:
      t
    case 1n+p:
      T2{s, pr} = t
      idx.k(p, i, pr, s[(2 * i : U32)])

def idx.body(+e: U32, +lo: U32, +hi: U32, t: T2) -> T2:
  idx.loop(U32.to_nat((hi - lo : U32)), lo, t)

# the input, the sorted pairs, the sorted keys and values
type Q4 is Type:
  Q4{s: Array<U32>, p: Array<U32>, k: Array<U32>, v: Array<U32>}

def q4.mk(fa: Array<U32> & Array<U32>, fb: Array<U32> & Array<U32>, fc: Array<U32> & Array<U32>, fd: Array<U32> & Array<U32>) -> Q4 & Q4:
  (a0, a1) = fa
  (b0, b1) = fb
  (c0, c1) = fc
  (d0, d1) = fd
  (Q4{a0, b0, c0, d0}, Q4{a1, b1, c1, d1})

def q4.split(q: Q4) -> Q4 & Q4:
  Q4{a, b, c, d} = q
  q4.mk(Array.fork(U32, a), Array.fork(U32, b), Array.fork(U32, c), Array.fork(U32, d))

def q4.join(l: Q4, r: Q4) -> Q4:
  Q4{a0, b0, c0, d0} = l
  Q4{a1, b1, c1, d1} = r
  Q4{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1)}

@unsafe
def map.v(+k: Nat, +i: U32, +x: U32, p: Array<U32>, ks: Array<U32>, vs: Array<U32>, r: Array<U32> & U32) -> Q4:
  (s, +y) = r
  map.loop(k, (i + 1 : U32), Q4{s, p, ks[i] <- x, vs[i] <- y})

def map.k(+k: Nat, +i: U32, +j: U32, p: Array<U32>, ks: Array<U32>, vs: Array<U32>, r: Array<U32> & U32) -> Q4:
  (s, +x) = r
  map.v(k, i, x, p, ks, vs, s[(2 * j + 1 : U32)])

def map.j(+k: Nat, +i: U32, s: Array<U32>, ks: Array<U32>, vs: Array<U32>, r: Array<U32> & U32) -> Q4:
  (p, +j) = r
  map.k(k, i, j, p, ks, vs, s[(2 * j : U32)])

# ss' = Seq.map (Seq.nth ss) idx'
@unsafe
def map.loop(+k: Nat, +i: U32, t: Q4) -> Q4:
  match k:
    case 0n:
      t
    case 1n+p:
      Q4{s, pr, ks, vs} = t
      map.j(p, i, s, ks, vs, pr[(2 * i + 1 : U32)])

def map.body(+e: U32, +lo: U32, +hi: U32, t: Q4) -> Q4:
  map.loop(U32.to_nat((hi - lo : U32)), lo, t)

# T2{keys, values} and element i
type G2 is Type:
  G2{t: T2, k: U32, v: U32}

def get2.v(+k: U32, ks: Array<U32>, r: Array<U32> & U32) -> G2:
  (vs, +v) = r
  G2{T2{ks, vs}, k, v}

def get2.k(+i: U32, vs: Array<U32>, r: Array<U32> & U32) -> G2:
  (ks, +k) = r
  get2.v(k, ks, vs[i])

def get2(+i: U32, t: T2) -> G2:
  T2{ks, vs} = t
  get2.k(i, vs, ks[i])

def bs.leaf(g: G2) -> T2 & IT:
  G2{t, +k, +v} = g
  (t, it.single(k, v))

def bs.mid(+l: IT, +r: IT, g: G2) -> T2 & IT:
  G2{t, +k, +v} = g
  (t, it.join(l, k, v, r))

def bs.join(+m: U32, l: T2 & IT, r: T2 & IT) -> T2 & IT:
  (t0, +ol) = l
  (t1, +or) = r
  bs.mid(ol, or, get2(m, t2.join(t0, t1)))

def bs.seq3(+m: U32, +ol: IT, q: T2 & IT) -> T2 & IT:
  (t, +or) = q
  bs.mid(ol, or, get2(m, t))

@unsafe
def bs.seq2(+m: U32, +j: U32, q: T2 & IT) -> T2 & IT:
  (t, +ol) = q
  bs.seq3(m, ol, bs((m + 1 : U32), j, t))

@unsafe
def bs.par(+i: U32, +m: U32, +j: U32, f: T2 & T2) -> T2 & IT:
  (t0, t1) = f
  l r = bs(i, m, t0) bs((m + 1 : U32), j, t1)
  bs.join(m, l, r)

@unsafe
def bs.at(empty: Bool, one: Bool, big: Bool, +i: U32, +j: U32, t: T2) -> T2 & IT:
  match empty one big:
    case True{} _ _:
      (t, ILeaf{})
    case False{} True{} _:
      bs.leaf(get2(i, t))
    case False{} False{} True{}:
      bs.par(i, (i + (j - i) / 2 : U32), j, t2.split(t))
    case False{} False{} False{}:
      +m = (i + (j - i) / 2 : U32)
      bs.seq2(m, j, bs(i, m, t))

# build_sorted s i j: the halves in parallel above 1000 intervals
@unsafe
def bs(+i: U32, +j: U32, t: T2) -> T2 & IT:
  bs.at(U32.is_eq(i, j), U32.is_eq((i + 1 : U32), j), U32.is_gt((j - i : U32), 1000), i, j, t)

# The queries: SeqBasis.tabulate 1 (0, q), query tree (2n + i)
# ------------------------------------------------------------

# the tree, n
type TN is Data:
  TN{t: IT, n: U32}

# IntervalMap.size (IntervalMap.report_all tree x)
def query(+t: IT, +x: U32) -> U32:
  it.size(it.aug_filter(it.up_to(t, x), x))

def q.loop(+k: Nat, +i: U32, +e: TN, res: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      res
    case 1n+p:
      match e:
        case TN{+tr, +n}:
          q.loop(p, (i + 1 : U32), e, res[i] <- query(tr, rrange(1, 1000000000, (2 * n + i : U32))))

def q.body(+e: TN, +lo: U32, +hi: U32, res: Array<U32>) -> Array<U32>:
  q.loop(U32.to_nat((hi - lo : U32)), lo, e, res)

# Output
# ------

# hits, min, max
type HM is Data:
  HM{h: U32, mn: U32, mx: U32}

@unsafe
def sums.r(+k: Nat, +i: U32, +h: U32, +mn: U32, +mx: U32, r: Array<U32> & U32) -> HM:
  (a, +c) = r
  sums(k, (i + 1 : U32), (h + c : U32), U32.min(mn, c), U32.max(mx, c), a)

# hits, min and max of the results
@unsafe
def sums(+k: Nat, +i: U32, +h: U32, +mn: U32, +mx: U32, a: Array<U32>) -> HM:
  match k:
    case 0n:
      HM{h, mn, mx}
    case 1n+p:
      sums.r(p, i, h, mn, mx, a[i])

def avg.at(c: Cmp, +d: U32) -> U32:
  match c:
    case GT{}:
      (d + 1 : U32)
    case EQ{}:
      (d + U32.and(d, 1) : U32)
    case LT{}:
      d

# Real.round (hits / q): to nearest, ties to even
def avg(+h: U32, +q: U32) -> U32:
  avg.at(U32.cmp((2 * (h % q) : U32), q), (h / q : U32))

def report(+n: U32, +q: U32, r: HM) -> String:
  HM{+h, +mn, +mx} = r
  "n " ++ U32.show(n) ++ "\nq " ++ U32.show(q) ++ "\nhits " ++ U32.show(h) ++ "\nmin " ++ U32.show(mn) ++ "\navg " ++ U32.show(avg(h, q)) ++ "\nmax " ++ U32.show(mx)

# Driver
# ------

def run.tree(+n: U32, +q: U32, r: T2 & IT) -> String:
  (t, +tree) = r
  report(n, q, sums(U32.to_nat(q), 0, 0, 4294967295, 0, pfor(~Array<U32>, ~TN, ~a.split, ~a.join, ~q.body, TN{tree, n}, 1, 0, q, Array.new(U32, depth(U32.max(q, 2)), 0))))

def run.map(+n: U32, +q: U32, t: Q4) -> String:
  Q4{s, p, ks, vs} = t
  run.tree(n, q, bs(0, n, T2{ks, vs}))

def run.sort(+n: U32, +q: U32, t: T2) -> String:
  T2{s, p} = t
  run.map(n, q, pfor(~Q4, ~U32, ~q4.split, ~q4.join, ~map.body, 0, 5000, 0, n, Q4{s, sort_ip(n, p), Array.new(U32, depth(n), 0), Array.new(U32, depth(n), 0)}))

def run(+n: U32, +q: U32) -> String:
  run.sort(n, q, pfor(~T2, ~U32, ~t2.split, ~t2.join, ~idx.body, 0, 5000, 0, n, T2{pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~seg.body, 0, 5000, 0, n, Array.new(U32, depth((2 * n : U32)), 0)), Array.new(U32, depth((2 * n : U32)), 0)}))

def run.w(+w: Nat) -> String:
  run(U32.from_nat(Nat.mul(1000000n, w)), U32.from_nat(Nat.mul(100n, w)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run.w(List.length(&1, String, args)))
