# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/grep/main.sml
# and MkGrep.sml (MkGrep(OldDelayedSeq)), with MPLLang/mpllib @ 06b8a55d60,
# lib/github.com/mpllang/mpllib/OldDelayedSeq.sml (filter, mapOption),
# SeqBasis.sml (tabulate, filter, scan), FindFirst.sml and Util.sml (hash32);
# deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# grep: the lines of a text of n characters that contain the pattern "EE" (the
# harness's), n = 64,000,000 times the number of command-line words. The text is
# generated (the reference reads a file of words, one per line): character i is
# a newline when hash(i) mod 8 is 0, else a capital letter from the same hash,
# tabulated in parallel (grain 5000). MkGrep.grep: the newline positions are a
# SeqBasis.filter 5000 (blocks count in parallel, a scan places them, the blocks
# write in parallel); line i runs from the newline before it (or 0) to the
# newline after it (or n); OldDelayedSeq.mapOption keeps the (start, stop) of
# the lines that contain the pattern: blocks of 10000 lines search their lines
# and pack the matches in parallel (tabulate 1), SeqBasis.scan 10000 sums the
# block counts, and the blocks copy their matches into the result in parallel
# (parfor, grain lines / matches). A line is searched for the first position
# where the pattern matches. Prints n, the number of matching lines and a
# checksum of their ranges.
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

# the text s, the pattern p, the newlines nl (read only), the packed starts and
# stops rs, re, and the block counts cs
type G is Type:
  G{s: Array<U32>, p: Array<U32>, nl: Array<U32>, rs: Array<U32>, re: Array<U32>, cs: Array<U32>}

def g.mk(fs: Array<U32> & Array<U32>, fp: Array<U32> & Array<U32>, fn: Array<U32> & Array<U32>, fa: Array<U32> & Array<U32>, fb: Array<U32> & Array<U32>, fc: Array<U32> & Array<U32>) -> G & G:
  (s0, s1) = fs
  (p0, p1) = fp
  (n0, n1) = fn
  (a0, a1) = fa
  (b0, b1) = fb
  (c0, c1) = fc
  (G{s0, p0, n0, a0, b0, c0}, G{s1, p1, n1, a1, b1, c1})

def g.split(g: G) -> G & G:
  G{s, p, nl, rs, re, cs} = g
  g.mk(Array.fork(U32, s), Array.fork(U32, p), Array.fork(U32, nl), Array.fork(U32, rs), Array.fork(U32, re), Array.fork(U32, cs))

def g.join(l: G, r: G) -> G:
  G{s0, p0, n0, a0, b0, c0} = l
  G{s1, p1, n1, a1, b1, c1} = r
  G{Array.join(U32, s0, s1), Array.join(U32, p0, p1), Array.join(U32, n0, n1), Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1)}

# the packed rs, re and their offsets os (read only), the results fs, fe
type C is Type:
  C{rs: Array<U32>, re: Array<U32>, os: Array<U32>, fs: Array<U32>, fe: Array<U32>}

def c.mk(fa: Array<U32> & Array<U32>, fb: Array<U32> & Array<U32>, fo: Array<U32> & Array<U32>, fs: Array<U32> & Array<U32>, fe: Array<U32> & Array<U32>) -> C & C:
  (a0, a1) = fa
  (b0, b1) = fb
  (o0, o1) = fo
  (s0, s1) = fs
  (e0, e1) = fe
  (C{a0, b0, o0, s0, e0}, C{a1, b1, o1, s1, e1})

def c.split(c: C) -> C & C:
  C{rs, re, os, fs, fe} = c
  c.mk(Array.fork(U32, rs), Array.fork(U32, re), Array.fork(U32, os), Array.fork(U32, fs), Array.fork(U32, fe))

def c.join(l: C, r: C) -> C:
  C{a0, b0, o0, s0, e0} = l
  C{a1, b1, o1, s1, e1} = r
  C{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, o0, o1), Array.join(U32, s0, s1), Array.join(U32, e0, e1)}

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

def char.at(nl: Bool, +h: U32) -> U32:
  match nl:
    case True{}:
      10
    case False{}:
      (65 + U32.shrn(h, 3n) % 26 : U32)

# character i: a newline one time in eight, else 'A' to 'Z'
def char(+i: U32) -> U32:
  +h = hash(i)
  char.at(U32.is_zero(U32.and(h, 7)), h)

def text.loop(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      text.loop(p, (i + 1 : U32), a[i] <- char(i))

def text.body(+e: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  text.loop(U32.to_nat((hi - lo : U32)), lo, a)

# isNewline o nth s, the index as the value
def newline.at(+i: U32, r: Array<U32> & U32) -> Array<U32> & U32 & Bool:
  (s, +c) = r
  (s, (i, U32.is_eq(c, 10)))

def newline(+e: U32, +i: U32, s: Array<U32>) -> Array<U32> & U32 & Bool:
  newline.at(i, s[i])

# Searching a line
# ----------------

type LS is Type:
  LS{s: Array<U32>, p: Array<U32>}

@unsafe
def match.eq(eq: Bool, +j: U32, +m: U32, +at: U32, s: Array<U32>, p: Array<U32>) -> LS & Bool:
  match eq:
    case True{}:
      match.from((j + 1 : U32), m, at, s, p)
    case False{}:
      (LS{s, p}, False{})

@unsafe
def match.pat(+j: U32, +m: U32, +at: U32, +a: U32, s: Array<U32>, r: Array<U32> & U32) -> LS & Bool:
  (p, +b) = r
  match.eq(U32.is_eq(a, b), j, m, at, s, p)

@unsafe
def match.txt(+j: U32, +m: U32, +at: U32, p: Array<U32>, r: Array<U32> & U32) -> LS & Bool:
  (s, +a) = r
  match.pat(j, m, at, a, s, p[j])

@unsafe
def match.at(done: Bool, +j: U32, +m: U32, +at: U32, s: Array<U32>, p: Array<U32>) -> LS & Bool:
  match done:
    case True{}:
      (LS{s, p}, True{})
    case False{}:
      match.txt(j, m, at, p, s[(at + j : U32)])

# matchesFrom j: pattern[j..] matches line[i + j..]; at = the line's start + i
@unsafe
def match.from(+j: U32, +m: U32, +at: U32, s: Array<U32>, p: Array<U32>) -> LS & Bool:
  match.at(U32.is_ge(j, m), j, m, at, s, p)

@unsafe
def check.at(fits: Bool, +m: U32, +at: U32, s: Array<U32>, p: Array<U32>) -> LS & Bool:
  match fits:
    case True{}:
      match.from(0, m, at, s, p)
    case False{}:
      (LS{s, p}, False{})

# checkMatch pattern line i
@unsafe
def check(+i: U32, +len: U32, +m: U32, +start: U32, t: LS) -> LS & Bool:
  LS{s, p} = t
  check.at(U32.is_le((i + m : U32), len), m, (start + i : U32), s, p)

@unsafe
def ff.next(found: Bool, +k: Nat, +i: U32, +len: U32, +m: U32, +start: U32, t: LS) -> LS & Bool:
  match found:
    case True{}:
      (t, True{})
    case False{}:
      ff(k, (i + 1 : U32), len, m, start, t)

@unsafe
def ff.step(+k: Nat, +i: U32, +len: U32, +m: U32, +start: U32, r: LS & Bool) -> LS & Bool:
  (t, found) = r
  ff.next(found, k, i, len, m, start, t)

# the first position in [i, i + k) where checkMatch holds: is there one?
@unsafe
def ff(+k: Nat, +i: U32, +len: U32, +m: U32, +start: U32, t: LS) -> LS & Bool:
  match k:
    case 0n:
      (t, False{})
    case 1n+p:
      ff.step(p, i, len, m, start, check(i, len, m, start, t))

# OldDelayedSeq.mapOption containsPat over the lines
# -------------------------------------------------

# n characters, m newlines, pm pattern characters
type E is Data:
  E{n: U32, m: U32, pm: U32}

type P is Type:
  P{s: Array<U32>, p: Array<U32>, nl: Array<U32>, rs: Array<U32>, re: Array<U32>, o: U32}

def pack.at(found: Bool, +o: U32, +start: U32, +stop: U32, s: Array<U32>, p: Array<U32>, nl: Array<U32>, rs: Array<U32>, re: Array<U32>) -> P:
  match found:
    case True{}:
      P{s, p, nl, rs[o] <- start, re[o] <- stop, (o + 1 : U32)}
    case False{}:
      P{s, p, nl, rs, re, o}

@unsafe
def pack.found(+k: Nat, +i: U32, +o: U32, +start: U32, +stop: U32, +e: E, nl: Array<U32>, rs: Array<U32>, re: Array<U32>, r: LS & Bool) -> P:
  (t, found) = r
  LS{s, p} = t
  pack(k, (i + 1 : U32), e, pack.at(found, o, start, stop, s, p, nl, rs, re))

@unsafe
def pack.line(+k: Nat, +i: U32, +o: U32, +start: U32, +stop: U32, +e: E, s: Array<U32>, p: Array<U32>, nl: Array<U32>, rs: Array<U32>, re: Array<U32>) -> P:
  match e:
    case E{+n, +m, +pm}:
      pack.found(k, i, o, start, stop, e, nl, rs, re, ff(U32.to_nat((stop - start : U32)), 0, (stop - start : U32), pm, start, LS{s, p}))

@unsafe
def pack.stop(+k: Nat, +i: U32, +o: U32, +start: U32, +e: E, s: Array<U32>, p: Array<U32>, rs: Array<U32>, re: Array<U32>, r: Array<U32> & U32) -> P:
  (nl, +stop) = r
  pack.line(k, i, o, start, stop, e, s, p, nl, rs, re)

@unsafe
def pack.last(last: Bool, +k: Nat, +i: U32, +o: U32, +start: U32, +e: E, s: Array<U32>, p: Array<U32>, nl: Array<U32>, rs: Array<U32>, re: Array<U32>) -> P:
  match last:
    case True{}:
      match e:
        case E{+n, +m, +pm}:
          pack.line(k, i, o, start, n, e, s, p, nl, rs, re)
    case False{}:
      pack.stop(k, i, o, start, e, s, p, rs, re, nl[i])

@unsafe
def pack.start(+k: Nat, +i: U32, +o: U32, +e: E, s: Array<U32>, p: Array<U32>, rs: Array<U32>, re: Array<U32>, r: Array<U32> & U32) -> P:
  match e:
    case E{+n, +m, +pm}:
      (nl, +start) = r
      pack.last(U32.is_eq(i, m), k, i, o, start, e, s, p, nl, rs, re)

@unsafe
def pack.first(first: Bool, +k: Nat, +i: U32, +o: U32, +e: E, s: Array<U32>, p: Array<U32>, nl: Array<U32>, rs: Array<U32>, re: Array<U32>) -> P:
  match first:
    case True{}:
      pack.start(k, i, o, e, s, p, rs, re, (nl, 0))
    case False{}:
      pack.start(k, i, o, e, s, p, rs, re, nl[(i - 1 : U32)])

# lines [i, i + k): line i is (if i = 0 then 0 else nl[i - 1], if i = m then n
# else nl[i]); a line with the pattern goes to rs[o], re[o]
@unsafe
def pack(+k: Nat, +i: U32, +e: E, q: P) -> P:
  match k:
    case 0n:
      q
    case 1n+p:
      P{s, pat, nl, rs, re, +o} = q
      pack.first(U32.is_zero(i), p, i, o, e, s, pat, nl, rs, re)

def pack.fin(+b: U32, +lo: U32, cs: Array<U32>, q: P) -> G:
  P{s, p, nl, rs, re, +o} = q
  G{s, p, nl, rs, re, cs[b] <- (o - lo : U32)}

# mapOption2's packBlock b
def pack.body(+e: E, +b: U32, +hi: U32, g: G) -> G:
  match e:
    case E{+n, +m, +pm}:
      G{s, p, nl, rs, re, cs} = g
      +lo = (b * 10000 : U32)
      pack.fin(b, lo, cs, pack(U32.to_nat((U32.min((lo + 10000 : U32), (m + 1 : U32)) - lo : U32)), lo, e, P{s, p, nl, rs, re, lo}))

# The copy: block b's matches from rs, re into fs, fe from os[b]
# --------------------------------------------------------------

@unsafe
def copy.e(+k: Nat, +j: U32, +d: U32, +x: U32, rs: Array<U32>, os: Array<U32>, fs: Array<U32>, fe: Array<U32>, r: Array<U32> & U32) -> C:
  (re, +y) = r
  copy(k, (j + 1 : U32), (d + 1 : U32), C{rs, re, os, fs[d] <- x, fe[d] <- y})

@unsafe
def copy.s(+k: Nat, +j: U32, +d: U32, re: Array<U32>, os: Array<U32>, fs: Array<U32>, fe: Array<U32>, r: Array<U32> & U32) -> C:
  (rs, +x) = r
  copy.e(k, j, d, x, rs, os, fs, fe, re[j])

# k entries from j to d
@unsafe
def copy(+k: Nat, +j: U32, +d: U32, c: C) -> C:
  match k:
    case 0n:
      c
    case 1n+p:
      C{rs, re, os, fs, fe} = c
      copy.s(p, j, d, re, os, fs, fe, rs[j])

@unsafe
def copy.b2(+k: Nat, +b: U32, +doff: U32, rs: Array<U32>, re: Array<U32>, fs: Array<U32>, fe: Array<U32>, r: Array<U32> & U32) -> C:
  (os, +end) = r
  copy.blocks(k, (b + 1 : U32), copy(U32.to_nat((end - doff : U32)), (b * 10000 : U32), doff, C{rs, re, os, fs, fe}))

@unsafe
def copy.b1(+k: Nat, +b: U32, rs: Array<U32>, re: Array<U32>, fs: Array<U32>, fe: Array<U32>, r: Array<U32> & U32) -> C:
  (os, +doff) = r
  copy.b2(k, b, doff, rs, re, fs, fe, os[(b + 1 : U32)])

# blocks [b, b + k)
@unsafe
def copy.blocks(+k: Nat, +b: U32, c: C) -> C:
  match k:
    case 0n:
      c
    case 1n+p:
      C{rs, re, os, fs, fe} = c
      copy.b1(p, b, rs, re, fs, fe, os[b])

def copy.body(+e: U32, +lo: U32, +hi: U32, c: C) -> C:
  copy.blocks(U32.to_nat((hi - lo : U32)), lo, c)

# Driver
# ------

@unsafe
def sum.e(+k: Nat, +j: U32, +h: U32, rs: Array<U32>, r: Array<U32> & U32) -> U32:
  (re, +y) = r
  sum(k, (j + 1 : U32), (h * 31 + y : U32), rs, re)

@unsafe
def sum.s(+k: Nat, +j: U32, +h: U32, re: Array<U32>, r: Array<U32> & U32) -> U32:
  (rs, +x) = r
  sum.e(k, j, (h * 31 + x : U32), rs, re[j])

# h = h * 31 + start, then h * 31 + stop, over the matching lines
@unsafe
def sum(+k: Nat, +j: U32, +h: U32, rs: Array<U32>, re: Array<U32>) -> U32:
  match k:
    case 0n:
      h
    case 1n+p:
      sum.s(p, j, h, re, rs[j])

def report(+n: U32, +t: U32, c: C) -> String:
  C{rs, re, os, fs, fe} = c
  "n " ++ U32.show(n) ++ "\nnum matching lines " ++ U32.show(t) ++ "\ncheck " ++ U32.show(sum(U32.to_nat(t), 0, 0, fs, fe))

def run.copy(+n: U32, +nb: U32, +l: U32, rs: Array<U32>, re: Array<U32>, r: Array<U32> & U32) -> String:
  (os, +t) = r
  report(n, t, pfor(~C, ~U32, ~c.split, ~c.join, ~copy.body, 0, U32.max((l / U32.max(t, 1) : U32), 1), 0, nb, C{rs, re, os, Array.new(U32, depth(U32.max(t, 2)), 0), Array.new(U32, depth(U32.max(t, 2)), 0)}))

def run.total(+n: U32, +nb: U32, +l: U32, rs: Array<U32>, re: Array<U32>, r: Array<U32> & Array<U32>) -> String:
  (cs, os) = r
  run.copy(n, nb, l, rs, re, os[nb])

def run.scan(+n: U32, +nb: U32, +l: U32, g: G) -> String:
  G{s, p, nl, rs, re, cs} = g
  run.total(n, nb, l, rs, re, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~(+e => +i => t => t[i]), 0, 10000, 0, nb, cs))

def run.lines(+n: U32, f: FR<Array<U32>>) -> String:
  FR{s, nl, +m} = f
  +l = (m + 1 : U32)
  +nb = (1 + (l - 1) / 10000 : U32)
  run.scan(n, nb, l, pfor(~G, ~E, ~g.split, ~g.join, ~pack.body, E{n, m, 2}, 1, 0, nb, G{s, Array.new(U32, 1n, 69), nl, Array.new(U32, depth(l), 0), Array.new(U32, depth(l), 0), Array.new(U32, depth(U32.max(nb, 2)), 0)}))

def run(+n: U32) -> String:
  run.lines(n, filter(~Array<U32>, ~U32, ~a.split, ~a.join, ~newline, 0, 5000, n, pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~text.body, 0, 5000, 0, n, Array.new(U32, depth(n), 0))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(64000000n, List.length(&1, String, args)))))
