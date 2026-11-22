# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/pure-skyline/main.sml,
# Skyline.sml, CityGen.sml and FastHashRand.sml, with MPLLang/mpllib @ 06b8a55d60,
# lib/github.com/mpllang/mpllib/PureSeq.sml (tabulate, map, merge, search,
# scanIncl, filterIdx), SeqBasis.sml and Util.sml (hash32); deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# pure-skyline: skyline over mpllib's PureSeq (immutable array slices) in place
# of Seq: the skyline of a city of n buildings, n = 2,000,000 times the number
# of command-line words, seed 15210, grain 1000. CityGen.city: the 2n x
# coordinates are a Knuth shuffle of [0, 2n) (sequential, FastHashRand), and
# building i spans xs[2i], xs[2i + 1] with a random height (PureSeq.tabulate,
# in parallel, grain 5000). Skyline.skyline: the buildings are halved down to
# one (a two-point skyline), the halves in parallel above 1000 buildings;
# combine marks the two skylines' points (PureSeq.map), merges them by x
# (PureSeq.merge: serial up to 5000 points, else the middle of the left run
# placed by PureSeq.search and both sides in parallel), takes an inclusive scan
# of the last left and right heights (SeqBasis.scan 5000, blocked and parallel)
# and the max of the two (PureSeq.map); a final PureSeq.filterIdx drops points
# that repeat the previous height. Prints what main.sml prints (minus its timing
# line and the hint about -output) and a checksum of the skyline.
#
# A skyline is its x and y arrays and its length; a marked point is three
# arrays (x, left height, right height; NONE is 2^32 - 1). Every PureSeq
# operation makes a new array, as here. The arrays are shared between the
# sides of every fork with Base's @unsafe Array.fork and Array.join; each side
# writes only its own slots.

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

# a T2 and the two values of one of its slots
type G2 is Type:
  G2{t: T2, x: U32, y: U32}

def get2.b(+x: U32, a: Array<U32>, r: Array<U32> & U32) -> G2:
  (b, +y) = r
  G2{T2{a, b}, x, y}

def get2.a(+i: U32, b: Array<U32>, r: Array<U32> & U32) -> G2:
  (a, +x) = r
  get2.b(x, a, b[i])

def get2(+i: U32, t: T2) -> G2:
  T2{a, b} = t
  get2.a(i, b, a[i])

# CityGen.city with FastHashRand
# ------------------------------

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

# FastHashRand.boundedInt (a, b) r, with int r = r >> 1 (a 32-bit int)
def bounded(+a: U32, +b: U32, +r: U32) -> U32:
  (a + U32.shr(r) % (b - a) : U32)

def swap.put(+i: U32, +j: U32, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +y) = r
  a = a[i] <- y
  a[j] <- x

def swap.get(+i: U32, +j: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  swap.put(i, j, x, a[j])

def swap(+i: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  swap.get(i, j, a[i])

# CityGen.shuffle's swapLoop over [i, i + k) of m: (data, the last rand)
def shuf(+k: Nat, +i: U32, +m: U32, +r: U32, a: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (a, r)
    case 1n+p:
      shuf(p, (i + 1 : U32), m, hash(r), swap(i, bounded(i, m, r), a))

def idx.loop(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      idx.loop(p, (i + 1 : U32), a[i] <- i)

def idx.body(+e: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  idx.loop(U32.to_nat((hi - lo : U32)), lo, a)

@unsafe
def tab.put(+k: Nat, +i: U32, d: Array<U32>, r: Array<U32> & U32) -> T2:
  (s, +x) = r
  tab.loop(k, (i + 1 : U32), T2{s, d[i] <- x})

# over T2{data, xs}: xs[i] = data[i]
def tab.loop(+k: Nat, +i: U32, t: T2) -> T2:
  match k:
    case 0n:
      t
    case 1n+p:
      T2{s, d} = t
      tab.put(p, i, d, s[i])

def tab.body(+e: U32, +lo: U32, +hi: U32, t: T2) -> T2:
  tab.loop(U32.to_nat((hi - lo : U32)), lo, t)

# xs, then the buildings' l, h, r
type B4 is Type:
  B4{xs: Array<U32>, b: T3}

def b4.mk(fa: Array<U32> & Array<U32>, fb: T3 & T3) -> B4 & B4:
  (a0, a1) = fa
  (b0, b1) = fb
  (B4{a0, b0}, B4{a1, b1})

def b4.split(t: B4) -> B4 & B4:
  B4{a, b} = t
  b4.mk(Array.fork(U32, a), t3.split(b))

def b4.join(l: B4, r: B4) -> B4:
  B4{a0, b0} = l
  B4{a1, b1} = r
  B4{Array.join(U32, a0, a1), t3.join(b0, b1)}

# n, the rand after the shuffle
type NR is Data:
  NR{n: U32, r: U32}

def mh.at(big: Bool, +mh: U32, +l: U32) -> U32:
  match big:
    case True{}:
      (1 + l * l : U32)
    case False{}:
      (mh + l * l : U32)

@unsafe
def mb.put(+k: Nat, +i: U32, +e: NR, +lo: U32, +hi: U32, +mh: U32, xs: Array<U32>, b: T3) -> B4:
  match e:
    case NR{+n, +rr}:
      mb.loop(k, (i + 1 : U32), e, B4{xs, set3(i, lo, bounded(U32.max((mh - U32.min(mh, (n / 100 : U32)) : U32), 1), (mh + 1 : U32), hash((rr + i + 1 : U32))), hi, b)})

def mb.mh(+k: Nat, +i: U32, +e: NR, +lo: U32, +hi: U32, +mh: U32, xs: Array<U32>, b: T3) -> B4:
  match e:
    case NR{+n, +rr}:
      +l = (1 + U32.from_nat(U32.log2(mh)) : U32)
      mb.put(k, i, e, lo, hi, mh.at(U32.is_ge(mh, n), mh, l), xs, b)

def mb.b(+k: Nat, +i: U32, +e: NR, +x: U32, b: T3, r: Array<U32> & U32) -> B4:
  match e:
    case NR{+n, +rr}:
      (xs, +y) = r
      +lo = U32.min(x, y)
      +hi = U32.max(x, y)
      mb.mh(k, i, e, lo, hi, U32.max((2 * n / (hi - lo) : U32), 1), xs, b)

def mb.a(+k: Nat, +i: U32, +e: NR, b: T3, r: Array<U32> & U32) -> B4:
  (xs, +x) = r
  mb.b(k, i, e, x, b, xs[(2 * i + 1 : U32)])

# makeBuilding i over [i, i + k)
@unsafe
def mb.loop(+k: Nat, +i: U32, +e: NR, t: B4) -> B4:
  match k:
    case 0n:
      t
    case 1n+p:
      B4{xs, b} = t
      mb.a(p, i, e, b, xs[(2 * i : U32)])

def mb.body(+e: NR, +lo: U32, +hi: U32, t: B4) -> B4:
  mb.loop(U32.to_nat((hi - lo : U32)), lo, e, t)

# Skyline.combine
# ---------------

# a skyline: its points' x and y, and their number
type Sky is Type:
  Sky{x: Array<U32>, y: Array<U32>, n: U32}

# the source skyline's x and y, the marked points
type MK is Type:
  MK{s: T2, m: T3}

def mk.mk(fs: T2 & T2, fm: T3 & T3) -> MK & MK:
  (s0, s1) = fs
  (m0, m1) = fm
  (MK{s0, m0}, MK{s1, m1})

def mk.split(t: MK) -> MK & MK:
  MK{s, m} = t
  mk.mk(t2.split(s), t3.split(m))

def mk.join(l: MK, r: MK) -> MK:
  MK{s0, m0} = l
  MK{s1, m1} = r
  MK{t2.join(s0, s1), t3.join(m0, m1)}

@unsafe
def mark.l.put(+k: Nat, +i: U32, +o: U32, m: T3, g: G2) -> MK:
  G2{s, +x, +y} = g
  mark.l(k, (i + 1 : U32), o, MK{s, set3((o + i : U32), x, y, 4294967295, m)})

# lMarked: (x, SOME y, NONE), at o + i
@unsafe
def mark.l(+k: Nat, +i: U32, +o: U32, t: MK) -> MK:
  match k:
    case 0n:
      t
    case 1n+p:
      MK{s, m} = t
      mark.l.put(p, i, o, m, get2(i, s))

@unsafe
def mark.r.put(+k: Nat, +i: U32, +o: U32, m: T3, g: G2) -> MK:
  G2{s, +x, +y} = g
  mark.r(k, (i + 1 : U32), o, MK{s, set3((o + i : U32), x, 4294967295, y, m)})

# rMarked: (x, NONE, SOME y), at o + i
@unsafe
def mark.r(+k: Nat, +i: U32, +o: U32, t: MK) -> MK:
  match k:
    case 0n:
      t
    case 1n+p:
      MK{s, m} = t
      mark.r.put(p, i, o, m, get2(i, s))

def mark.l.body(+o: U32, +lo: U32, +hi: U32, t: MK) -> MK:
  mark.l(U32.to_nat((hi - lo : U32)), lo, o, t)

def mark.r.body(+o: U32, +lo: U32, +hi: U32, t: MK) -> MK:
  mark.r(U32.to_nat((hi - lo : U32)), lo, o, t)

# PureSeq.merge of the marked points by x
# ------------------------------------------

# the source points, the destination
type SD is Type:
  SD{s: T3, d: T3}

def sd.mk(fs: T3 & T3, fd: T3 & T3) -> SD & SD:
  (s0, s1) = fs
  (d0, d1) = fd
  (SD{s0, d0}, SD{s1, d1})

def sd.split(t: SD) -> SD & SD:
  SD{s, d} = t
  sd.mk(t3.split(s), t3.split(d))

def sd.join(l: SD, r: SD) -> SD:
  SD{s0, d0} = l
  SD{s1, d1} = r
  SD{t3.join(s0, s1), t3.join(d0, d1)}

def mv.put(+j: U32, d: T3, g: G3) -> SD:
  G3{s, +x, +y, +z} = g
  SD{s, set3(j, x, y, z, d)}

# d[j] = s[i]
def mv(+i: U32, +j: U32, t: SD) -> SD:
  SD{s, d} = t
  mv.put(j, d, get3(i, s))

# d[j, j + k) = s[i, i + k)
def mvs(+k: Nat, +i: U32, +j: U32, t: SD) -> SD:
  match k:
    case 0n:
      t
    case 1n+p:
      mvs(p, (i + 1 : U32), (j + 1 : U32), mv(i, j, t))

# the copy's offset: d[j + i] = s[o + i]
type OJ is Data:
  OJ{o: U32, j: U32}

def mvs.body(+e: OJ, +lo: U32, +hi: U32, t: SD) -> SD:
  match e:
    case OJ{+o, +j}:
      mvs(U32.to_nat((hi - lo : U32)), (o + lo : U32), (j + lo : U32), t)

def key.fin(d: T3, b: Array<U32>, c: Array<U32>, r: Array<U32> & U32) -> SD & U32:
  (a, +x) = r
  (SD{T3{a, b, c}, d}, x)

# the x of source point i
def key(+i: U32, t: SD) -> SD & U32:
  SD{s, d} = t
  T3{a, b, c} = s
  key.fin(d, b, c, a[i])

@unsafe
def bs.at(c: Cmp, +lo: U32, +mid: U32, +hi: U32, +x: U32, t: SD) -> SD & U32:
  match c:
    case LT{}:
      bs(lo, mid, x, t)
    case EQ{}:
      (t, mid)
    case GT{}:
      bs((mid + 1 : U32), hi, x, t)

@unsafe
def bs.read(+lo: U32, +mid: U32, +hi: U32, +x: U32, q: SD & U32) -> SD & U32:
  (t, +p) = q
  bs.at(U32.cmp(x, p), lo, mid, hi, x, t)

@unsafe
def bs.go(empty: Bool, +lo: U32, +hi: U32, +x: U32, t: SD) -> SD & U32:
  match empty:
    case True{}:
      (t, lo)
    case False{}:
      +mid = (lo + U32.shr((hi - lo : U32)) : U32)
      bs.read(lo, mid, hi, x, key(mid, t))

# PureSeq.search over source points [lo, hi) by x
@unsafe
def bs(+lo: U32, +hi: U32, +x: U32, t: SD) -> SD & U32:
  bs.go(U32.is_eq(lo, hi), lo, hi, x, t)

@unsafe
def ml.pick(lt: Bool, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, t: SD) -> SD:
  match lt:
    case True{}:
      ml((i1 + 1 : U32), e1, i2, e2, (j + 1 : U32), mv(i1, j, t))
    case False{}:
      ml(i1, e1, (i2 + 1 : U32), e2, (j + 1 : U32), mv(i2, j, t))

@unsafe
def ml.x2(+x1: U32, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, q: SD & U32) -> SD:
  (t, +x2) = q
  ml.pick((x1 < x2 : U32), i1, e1, i2, e2, j, t)

@unsafe
def ml.x1(+i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, q: SD & U32) -> SD:
  (t, +x1) = q
  ml.x2(x1, i1, e1, i2, e2, j, key(i2, t))

@unsafe
def ml.at(d1: Bool, d2: Bool, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, t: SD) -> SD:
  match d1 d2:
    case True{} _:
      mvs(U32.to_nat((e2 - i2 : U32)), i2, j, t)
    case False{} True{}:
      mvs(U32.to_nat((e1 - i1 : U32)), i1, j, t)
    case False{} False{}:
      ml.x1(i1, e1, i2, e2, j, key(i1, t))

# PureSeq.writeMergeSerial: s[i1, e1) and s[i2, e2) into d from j
@unsafe
def ml(+i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, t: SD) -> SD:
  ml.at(U32.is_eq(i1, e1), U32.is_eq(i2, e2), i1, e1, i2, e2, j, t)

@unsafe
def merge.fork(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, +mid1: U32, +q: U32, +mid2: U32, +k: U32, f: SD & SD) -> SD:
  (t0, t1) = f
  l r = merge(i1, mid1, i2, mid2, j, t0) merge((i1 + mid1 + 1 : U32), (n1 - mid1 - 1 : U32), q, (n2 - mid2 : U32), (k + 1 : U32), t1)
  sd.join(l, r)

@unsafe
def merge.split(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, +mid1: U32, r: SD & U32) -> SD:
  (t, +q) = r
  +mid2 = (q - i2 : U32)
  +k = (j + mid1 + mid2 : U32)
  merge.fork(i1, n1, i2, n2, j, mid1, q, mid2, k, sd.split(mv((i1 + mid1 : U32), k, t)))

@unsafe
def merge.pivot(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, +mid1: U32, r: SD & U32) -> SD:
  (t, +pivot) = r
  merge.split(i1, n1, i2, n2, j, mid1, bs(i2, (i2 + n2 : U32), pivot, t))

@unsafe
def merge.at(small: Bool, empty: Bool, +i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, t: SD) -> SD:
  match small empty:
    case True{} _:
      ml(i1, (i1 + n1 : U32), i2, (i2 + n2 : U32), j, t)
    case False{} True{}:
      pfor(~SD, ~OJ, ~sd.split, ~sd.join, ~mvs.body, OJ{i2, j}, 5000, 0, n2, t)
    case False{} False{}:
      +mid1 = U32.shr(n1)
      merge.pivot(i1, n1, i2, n2, j, mid1, key((i1 + mid1 : U32), t))

# PureSeq's writeMerge: s[i1, i1 + n1) and s[i2, i2 + n2), both sorted by x,
# into d from j (serial up to 5000 points; the right run copied by a parallel
# foreach, grain 5000, when the left one is empty)
@unsafe
def merge(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, t: SD) -> SD:
  merge.at((n1 + n2 <= 5000 : U32), U32.is_zero(n1), i1, n1, i2, n2, j, t)

# PureSeq.scanIncl copyFused (0, NONE, NONE) (SeqBasis.scan 5000)
# ----------------------------------------------------------

# copy (a, b): b if it is SOME, else a
def cpy(+a: U32, +b: U32) -> U32:
  Bool.pick(U32, U32.is_eq(b, 4294967295), a, b)

# the accumulator (x, left, right)
type AC is Data:
  AC{x: U32, l: U32, r: U32}

@unsafe
def fold.add(+k: Nat, +i: U32, +acc: AC, g: G3) -> T3 & AC:
  match acc:
    case AC{+x, +l, +r}:
      G3{s, +x2, +l2, +r2} = g
      fold(k, (i + 1 : U32), AC{x2, cpy(l, l2), cpy(r, r2)}, s)

# copyFused folded over s[i, i + k)
@unsafe
def fold(+k: Nat, +i: U32, +acc: AC, s: T3) -> T3 & AC:
  match k:
    case 0n:
      (s, acc)
    case 1n+p:
      fold.add(p, i, acc, get3(i, s))

@unsafe
def bump.add(+k: Nat, +i: U32, +acc: AC, d: T3, g: G3) -> SD & AC:
  match acc:
    case AC{+x, +l, +r}:
      G3{s, +x2, +l2, +r2} = g
      bump(k, (i + 1 : U32), AC{x2, cpy(l, l2), cpy(r, r2)}, SD{s, set3(i, x, l, r, d)})

# over [i, i + k): d[i] = acc, then acc = copyFused (acc, s[i])
@unsafe
def bump(+k: Nat, +i: U32, +acc: AC, t: SD) -> SD & AC:
  match k:
    case 0n:
      (t, acc)
    case 1n+p:
      SD{s, d} = t
      bump.add(p, i, acc, d, get3(i, s))

def ac.put(+i: U32, d: T3, q: T3 & AC) -> SD:
  (s, acc) = q
  match acc:
    case AC{+x, +l, +r}:
      SD{s, set3(i, x, l, r, d)}

# n
def blk.lo(+b: U32) -> U32:
  (b * 5000 : U32)

def blk.len(+b: U32, +n: U32) -> U32:
  (U32.min(((b + 1) * 5000 : U32), n) - b * 5000 : U32)

# block b's total into sums[b] (tabulate 1)
def sc.sum(+n: U32, +b: U32, +hi: U32, t: SD) -> SD:
  SD{s, d} = t
  ac.put(b, d, fold(U32.to_nat(blk.len(b, n)), blk.lo(b), AC{0, 4294967295, 4294967295}, s))

def acc.fin(+i: U32, q: SD & AC) -> SD:
  (t, acc) = q
  SD{s, d} = t
  match acc:
    case AC{+x, +l, +r}:
      SD{s, set3(i, x, l, r, d)}

# block prefixes, merged points, result
type PS is Type:
  PS{p: T3, t: SD}

def ps.mk(fp: T3 & T3, ft: SD & SD) -> PS & PS:
  (p0, p1) = fp
  (t0, t1) = ft
  (PS{p0, t0}, PS{p1, t1})

def ps.split(q: PS) -> PS & PS:
  PS{p, t} = q
  ps.mk(t3.split(p), sd.split(t))

def ps.join(l: PS, r: PS) -> PS:
  PS{p0, t0} = l
  PS{p1, t1} = r
  PS{t3.join(p0, p1), sd.join(t0, t1)}

def sc.put.fin(q: SD & AC) -> SD:
  (t, acc) = q
  t

# block b written from its prefix (parfor 1)
def sc.put.go(+n: U32, +b: U32, t: SD, g: G3) -> PS:
  G3{p2, +x, +l, +r} = g
  PS{p2, sc.put.fin(bump(U32.to_nat(blk.len(b, n)), blk.lo(b), AC{x, l, r}, t))}

def sc.put(+n: U32, +b: U32, +hi: U32, q: PS) -> PS:
  PS{p, t} = q
  sc.put.go(n, b, t, get3(b, p))

def sc.blocked.fin(+n: U32, +x: U32, +l: U32, +r: U32, q: PS) -> SD:
  PS{p, t} = q
  SD{s, d} = t
  SD{s, set3(n, x, l, r, d)}

def sc.blocked.acc(+n: U32, +m: U32, s: T3, acc: AC, t: SD) -> SD:
  match acc:
    case AC{+x, +l, +r}:
      SD{sums, p} = t
      sc.blocked.fin(n, x, l, r, pfor(~PS, ~U32, ~ps.split, ~ps.join, ~sc.put, n, 1, 0, m, PS{set3(m, x, l, r, p), SD{s, t3.new((n + 1 : U32))}}))

def sc.blocked.go(+n: U32, +m: U32, s: T3, q: SD & AC) -> SD:
  (t, acc) = q
  sc.blocked.acc(n, m, s, acc, t)

def sc.blocked.sums(+n: U32, +m: U32, t: SD) -> SD:
  SD{s, sums} = t
  sc.blocked.go(n, m, s, bump(U32.to_nat(m), 0, AC{0, 4294967295, 4294967295}, SD{sums, t3.new((m + 1 : U32))}))

def sc.at(small: Bool, +n: U32, s: T3) -> SD:
  match small:
    case True{}:
      acc.fin(n, bump(U32.to_nat(n), 0, AC{0, 4294967295, 4294967295}, SD{s, t3.new((n + 1 : U32))}))
    case False{}:
      +m = (1 + (n - 1) / 5000 : U32)
      sc.blocked.sums(n, m, pfor(~SD, ~U32, ~sd.split, ~sd.join, ~sc.sum, n, 1, 0, m, SD{s, t3.new(m)}))

# SeqBasis.scan 5000 copyFused over the n merged points: SD{merged, r}, r[i]
# the prefix before point i, r[n] the total (scanIncl drops r[0]); the block
# sums are scanned sequentially (at most 5000 of them here)
def scan3(+n: U32, s: T3) -> SD:
  sc.at(U32.is_le(n, 5000), n, s)

# squish, of allHeights[i] = r[i + 1]
# ------------------------------------

type SQ is Type:
  SQ{a: T3, s: T2}

def sq.mk(fa: T3 & T3, fs: T2 & T2) -> SQ & SQ:
  (a0, a1) = fa
  (s0, s1) = fs
  (SQ{a0, s0}, SQ{a1, s1})

def sq.split(q: SQ) -> SQ & SQ:
  SQ{a, s} = q
  sq.mk(t3.split(a), t2.split(s))

def sq.join(l: SQ, r: SQ) -> SQ:
  SQ{a0, s0} = l
  SQ{a1, s1} = r
  SQ{t3.join(a0, a1), t2.join(s0, s1)}

def opt0(+y: U32) -> U32:
  Bool.pick(U32, U32.is_eq(y, 4294967295), 0, y)

@unsafe
def sq.put(+k: Nat, +i: U32, s: T2, g: G3) -> SQ:
  T2{sx, sy} = s
  G3{a, +x, +l, +r} = g
  sq.loop(k, (i + 1 : U32), SQ{a, T2{sx[i] <- x, sy[i] <- U32.max(opt0(l), opt0(r))}})

@unsafe
def sq.loop(+k: Nat, +i: U32, q: SQ) -> SQ:
  match k:
    case 0n:
      q
    case 1n+p:
      SQ{a, s} = q
      sq.put(p, i, s, get3((i + 1 : U32), a))

def sq.body(+e: U32, +lo: U32, +hi: U32, q: SQ) -> SQ:
  sq.loop(U32.to_nat((hi - lo : U32)), lo, q)

# combine
# -------

def cb.sq(+n: U32, q: SQ) -> Sky:
  SQ{a, s} = q
  T2{x, y} = s
  Sky{x, y, n}

def cb.scan(+n: U32, t: SD) -> Sky:
  SD{m, a} = t
  cb.sq(n, pfor(~SQ, ~U32, ~sq.split, ~sq.join, ~sq.body, 0, 5000, 0, n, SQ{a, T2{Array.new(U32, depth(U32.max(n, 2)), 0), Array.new(U32, depth(U32.max(n, 2)), 0)}}))

def cb.merge(+n: U32, t: SD) -> Sky:
  SD{s, d} = t
  cb.scan(n, scan3(n, d))

def cb.r(+n1: U32, +n2: U32, q: MK) -> Sky:
  MK{s, m} = q
  cb.merge((n1 + n2 : U32), merge(0, n1, n1, n2, 0, SD{m, t3.new((n1 + n2 : U32))}))

def cb.l(+n1: U32, +n2: U32, x2: Array<U32>, y2: Array<U32>, q: MK) -> Sky:
  MK{s, m} = q
  cb.r(n1, n2, pfor(~MK, ~U32, ~mk.split, ~mk.join, ~mark.r.body, n1, 5000, 0, n2, MK{T2{x2, y2}, m}))

# Skyline.combine (sky1, sky2)
def combine(s1: Sky, s2: Sky) -> Sky:
  Sky{x1, y1, +n1} = s1
  Sky{x2, y2, +n2} = s2
  cb.l(n1, n2, x2, y2, pfor(~MK, ~U32, ~mk.split, ~mk.join, ~mark.l.body, 0, 5000, 0, n1, MK{T2{x1, y1}, t3.new((n1 + n2 : U32))}))

# Skyline.skyline
# ---------------

def two(+a: U32, +b: U32) -> Array<U32>:
  x = Array.new(U32, 1n, 0)
  x = x[0] <- a
  x[1] <- b

# singleton (l, h, r) = [(l, h), (r, 0)]
def single(g: G3) -> T3 & Sky:
  G3{b, +l, +h, +r} = g
  (b, Sky{two(l, r), two(h, 0), 2})

def sk.join(l: T3 & Sky, r: T3 & Sky) -> T3 & Sky:
  (b0, s1) = l
  (b1, s2) = r
  (t3.join(b0, b1), combine(s1, s2))

def sk.seq3(s1: Sky, q: T3 & Sky) -> T3 & Sky:
  (b, s2) = q
  (b, combine(s1, s2))

@unsafe
def sk.seq2(+mid: U32, +hi: U32, q: T3 & Sky) -> T3 & Sky:
  (b, s1) = q
  sk.seq3(s1, sk(mid, hi, b))

@unsafe
def sk.par(+lo: U32, +mid: U32, +hi: U32, f: T3 & T3) -> T3 & Sky:
  (b0, b1) = f
  l r = sk(lo, mid, b0) sk(mid, hi, b1)
  sk.join(l, r)

@unsafe
def sk.at(one: Bool, small: Bool, +lo: U32, +hi: U32, b: T3) -> T3 & Sky:
  match one small:
    case True{} _:
      single(get3(lo, b))
    case False{} True{}:
      +mid = (lo + (hi - lo) / 2 : U32)
      sk.seq2(mid, hi, sk(lo, mid, b))
    case False{} False{}:
      +mid = (lo + (hi - lo) / 2 : U32)
      sk.par(lo, mid, hi, t3.split(b))

# skyline' over buildings [lo, hi), hi > lo: the halves in parallel above the
# grain (1000)
@unsafe
def sk(+lo: U32, +hi: U32, b: T3) -> T3 & Sky:
  sk.at(U32.is_eq((hi - lo : U32), 1), U32.is_le((hi - lo : U32), 1000), lo, hi, b)

def uq.cmp(+i: U32, +y: U32, x: Array<U32>, r: Array<U32> & U32) -> T2 & U32 & Bool:
  (ys, +p) = r
  (T2{x, ys}, (i, U32.is_ne(y, p)))

def uq.y(+i: U32, x: Array<U32>, r: Array<U32> & U32) -> T2 & U32 & Bool:
  (ys, +y) = r
  uq.cmp(i, y, x, ys[(i - 1 : U32)])

def uq.at(first: Bool, +i: U32, t: T2) -> T2 & U32 & Bool:
  match first:
    case True{}:
      (t, (i, True{}))
    case False{}:
      T2{x, ys} = t
      uq.y(i, x, ys[i])

# isUnique (i, (x, h)), the index as the value
def uq(+e: U32, +i: U32, t: T2) -> T2 & U32 & Bool:
  uq.at(U32.is_zero(i), i, t)

# Output
# ------

@unsafe
def ck.y(+k: Nat, +i: U32, +h: U32, ids: Array<U32>, g: G2) -> U32:
  G2{t, +x, +y} = g
  ck(k, (i + 1 : U32), (((h * 31 + x) * 31 + y) : U32), ids, t)

@unsafe
def ck.i(+k: Nat, +i: U32, +h: U32, t: T2, r: Array<U32> & U32) -> U32:
  (ids, +j) = r
  ck.y(k, i, h, ids, get2(j, t))

# not in the reference: h = h * 31 + x, then h * 31 + y, over the skyline
@unsafe
def ck(+k: Nat, +i: U32, +h: U32, ids: Array<U32>, t: T2) -> U32:
  match k:
    case 0n:
      h
    case 1n+p:
      ck.i(p, i, h, t, ids[i])

def report(+n: U32, f: FR<T2>) -> String:
  FR{t, ids, +c} = f
  "size " ++ U32.show(n) ++ "\nseed 15210\ngrain 1000\nresult-len " ++ U32.show(c) ++ "\ncheck " ++ U32.show(ck(U32.to_nat(c), 0, 0, ids, t))

# Driver
# ------

def run.sky(+n: U32, q: T3 & Sky) -> String:
  (b, s) = q
  Sky{x, y, +m} = s
  report(n, filter(~T2, ~U32, ~t2.split, ~t2.join, ~uq, 0, 5000, m, T2{x, y}))

def run.city(+n: U32, t: B4) -> String:
  B4{xs, b} = t
  run.sky(n, sk(0, n, b))

def run.xs(+n: U32, +r1: U32, t: T2) -> String:
  T2{d, xs} = t
  run.city(n, pfor(~B4, ~NR, ~b4.split, ~b4.join, ~mb.body, NR{n, r1}, 5000, 0, n, B4{xs, t3.new(n)}))

def run.shuf(+n: U32, q: Array<U32> & U32) -> String:
  (d, +r1) = q
  run.xs(n, r1, pfor(~T2, ~U32, ~t2.split, ~t2.join, ~tab.body, 0, 5000, 0, (2 * n : U32), T2{d, Array.new(U32, depth((2 * n : U32)), 0)}))

def run(+n: U32) -> String:
  run.shuf(n, shuf(U32.to_nat((2 * n : U32)), 0, (2 * n : U32), hash(15210), pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~idx.body, 0, 5000, 0, (2 * n : U32), Array.new(U32, depth((2 * n : U32)), 0))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(2000000n, List.length(&1, String, args)))))
