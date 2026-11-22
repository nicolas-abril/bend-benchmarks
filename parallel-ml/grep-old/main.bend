# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/grep-old/main.sml
# and Grep.sml, with MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/
# SeqBasis.sml (tabulate, filter, scan), FindFirst.sml and Util.sml (hash32);
# deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# grep-old: the lines of a text of n characters that contain the pattern "EE",
# n = 64,000,000 times the number of command-line words, written out as grep
# does. The text is generated (the reference reads a file): character i is a
# newline when hash(i) mod 8 is 0, else a capital letter from the same hash,
# tabulated in parallel (grain 5000). Grep.grep: the newline positions are a
# SeqBasis.filter 10000; line i runs from just after the newline before it (or
# 0) to the newline after it (or n); a parallel tabulate (grain 1000) flags the
# lines that contain the pattern (searched for the first position where it
# matches); SeqBasis.filter 4096 collects the flagged lines, SeqBasis.scan 4096
# places each line and a newline in the output, and a parallel for (grain 1000)
# copies them there. Prints the number of matched lines, the output's length
# and a checksum of the output.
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

# the text s, the pattern p, the newlines nl (read only), the flags fl
type F is Type:
  F{s: Array<U32>, p: Array<U32>, nl: Array<U32>, fl: Array<U32>}

def f.mk(fs: Array<U32> & Array<U32>, fp: Array<U32> & Array<U32>, fn: Array<U32> & Array<U32>, ff: Array<U32> & Array<U32>) -> F & F:
  (s0, s1) = fs
  (p0, p1) = fp
  (n0, n1) = fn
  (f0, f1) = ff
  (F{s0, p0, n0, f0}, F{s1, p1, n1, f1})

def f.split(t: F) -> F & F:
  F{s, p, nl, fl} = t
  f.mk(Array.fork(U32, s), Array.fork(U32, p), Array.fork(U32, nl), Array.fork(U32, fl))

def f.join(l: F, r: F) -> F:
  F{s0, p0, n0, f0} = l
  F{s1, p1, n1, f1} = r
  F{Array.join(U32, s0, s1), Array.join(U32, p0, p1), Array.join(U32, n0, n1), Array.join(U32, f0, f1)}

# the text s, the newlines nl, the matched lines lw, their offsets os (read
# only) and the output out
type O is Type:
  O{s: Array<U32>, nl: Array<U32>, lw: Array<U32>, os: Array<U32>, out: Array<U32>}

def o.mk(fs: Array<U32> & Array<U32>, fn: Array<U32> & Array<U32>, fl: Array<U32> & Array<U32>, fo: Array<U32> & Array<U32>, fu: Array<U32> & Array<U32>) -> O & O:
  (s0, s1) = fs
  (n0, n1) = fn
  (l0, l1) = fl
  (o0, o1) = fo
  (u0, u1) = fu
  (O{s0, n0, l0, o0, u0}, O{s1, n1, l1, o1, u1})

def o.split(t: O) -> O & O:
  O{s, nl, lw, os, out} = t
  o.mk(Array.fork(U32, s), Array.fork(U32, nl), Array.fork(U32, lw), Array.fork(U32, os), Array.fork(U32, out))

def o.join(l: O, r: O) -> O:
  O{s0, n0, l0, o0, u0} = l
  O{s1, n1, l1, o1, u1} = r
  O{Array.join(U32, s0, s1), Array.join(U32, n0, n1), Array.join(U32, l0, l1), Array.join(U32, o0, o1), Array.join(U32, u0, u1)}

type Two is Type:
  Two{nl: Array<U32>, lw: Array<U32>}

def two.mk(fn: Array<U32> & Array<U32>, fl: Array<U32> & Array<U32>) -> Two & Two:
  (n0, n1) = fn
  (l0, l1) = fl
  (Two{n0, l0}, Two{n1, l1})

def two.split(t: Two) -> Two & Two:
  Two{nl, lw} = t
  two.mk(Array.fork(U32, nl), Array.fork(U32, lw))

def two.join(l: Two, r: Two) -> Two:
  Two{n0, l0} = l
  Two{n1, l1} = r
  Two{Array.join(U32, n0, n1), Array.join(U32, l0, l1)}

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

# Lines
# -----

# n characters, m newlines
type E is Data:
  E{n: U32, m: U32}

def line.end.at(last: Bool, +n: U32, +i: U32, nl: Array<U32>) -> Array<U32> & U32:
  match last:
    case True{}:
      (nl, n)
    case False{}:
      nl[i]

# lineEnd i
def line.end(+e: E, +i: U32, nl: Array<U32>) -> Array<U32> & U32:
  match e:
    case E{+n, +m}:
      line.end.at(U32.is_eq(i, m), n, i, nl)

def line.start.at(+i: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (nl, +x) = r
  (nl, (x + 1 : U32))

def line.start.go(first: Bool, +i: U32, nl: Array<U32>) -> Array<U32> & U32:
  match first:
    case True{}:
      (nl, 0)
    case False{}:
      line.start.at(i, nl[(i - 1 : U32)])

# lineStart i
def line.start(+i: U32, nl: Array<U32>) -> Array<U32> & U32:
  line.start.go(U32.is_zero(i), i, nl)

# The flags: SeqBasis.tabulate 1000 (0, numLines)
# -----------------------------------------------

@unsafe
def flag.found(+k: Nat, +i: U32, +e: E, nl: Array<U32>, fl: Array<U32>, r: LS & Bool) -> F:
  (t, found) = r
  LS{s, p} = t
  flags(k, (i + 1 : U32), e, F{s, p, nl, fl[i] <- Bool.to_u32(found)})

@unsafe
def flag.stop(+k: Nat, +i: U32, +start: U32, +e: E, s: Array<U32>, p: Array<U32>, fl: Array<U32>, r: Array<U32> & U32) -> F:
  (nl, +stop) = r
  flag.found(k, i, e, nl, fl, ff(U32.to_nat((stop - start : U32)), 0, (stop - start : U32), 2, start, LS{s, p}))

@unsafe
def flag.start(+k: Nat, +i: U32, +e: E, s: Array<U32>, p: Array<U32>, fl: Array<U32>, r: Array<U32> & U32) -> F:
  (nl, +start) = r
  flag.stop(k, i, start, e, s, p, fl, line.end(e, i, nl))

# the lines [i, i + k)
@unsafe
def flags(+k: Nat, +i: U32, +e: E, t: F) -> F:
  match k:
    case 0n:
      t
    case 1n+q:
      F{s, p, nl, fl} = t
      flag.start(q, i, e, s, p, fl, line.start(i, nl))

def flags.body(+e: E, +lo: U32, +hi: U32, t: F) -> F:
  flags(U32.to_nat((hi - lo : U32)), lo, e, t)

# linesWithPat: SeqBasis.filter 4096 (0, numLines) id (nth hasPatFlags)
def flagged.at(+i: U32, r: Array<U32> & U32) -> Array<U32> & U32 & Bool:
  (fl, +b) = r
  (fl, (i, U32.is_ne(b, 0)))

def flagged(+e: U32, +i: U32, fl: Array<U32>) -> Array<U32> & U32 & Bool:
  flagged.at(i, fl[i])

# The output
# ----------

def size.stop(+start: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (nl, +stop) = r
  (nl, (1 + stop - start : U32))

def size.start(+e: E, +j: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (nl, +start) = r
  size.stop(start, line.end(e, j, nl))

# 1 + Seq.length (line (nth linesWithPat i))
def size(+e: E, +i: U32, t: Two) -> Two & U32:
  Two{nl, lw} = t
  pair.go(Array<U32>, U32, Two & U32, lw[i], lw2 => +j => pair.go(Array<U32>, U32, Two & U32, size.start(e, j, line.start(j, nl)), nl2 => +v => (Two{nl2, lw2}, v)))

@unsafe
def put.char(+k: Nat, +j: U32, +d: U32, nl: Array<U32>, lw: Array<U32>, os: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> O:
  (s, +c) = r
  put.line(k, (j + 1 : U32), (d + 1 : U32), O{s, nl, lw, os, out[d] <- c})

# copy k characters from s[j] to out[d], then a newline
@unsafe
def put.line(+k: Nat, +j: U32, +d: U32, o: O) -> O:
  match k:
    case 0n:
      O{s, nl, lw, os, out} = o
      O{s, nl, lw, os, out[d] <- 10}
    case 1n+q:
      O{s, nl, lw, os, out} = o
      put.char(q, j, d, nl, lw, os, out, s[j])

@unsafe
def put.stop(+k: Nat, +i: U32, +start: U32, +off: U32, +e: E, s: Array<U32>, lw: Array<U32>, os: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> O:
  (nl, +stop) = r
  puts(k, (i + 1 : U32), e, put.line(U32.to_nat((stop - start : U32)), start, off, O{s, nl, lw, os, out}))

@unsafe
def put.start(+k: Nat, +i: U32, +x: U32, +off: U32, +e: E, s: Array<U32>, lw: Array<U32>, os: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> O:
  (nl, +start) = r
  put.stop(k, i, start, off, e, s, lw, os, out, line.end(e, x, nl))

@unsafe
def put.off(+k: Nat, +i: U32, +x: U32, +e: E, s: Array<U32>, nl: Array<U32>, lw: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> O:
  (os, +off) = r
  put.start(k, i, x, off, e, s, lw, os, out, line.start(x, nl))

@unsafe
def put.x(+k: Nat, +i: U32, +e: E, s: Array<U32>, nl: Array<U32>, os: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> O:
  (lw, +x) = r
  put.off(k, i, x, e, s, nl, lw, out, os[i])

# the matched lines [i, i + k): line lw[i] and a newline at os[i]
@unsafe
def puts(+k: Nat, +i: U32, +e: E, o: O) -> O:
  match k:
    case 0n:
      o
    case 1n+q:
      O{s, nl, lw, os, out} = o
      put.x(q, i, e, s, nl, os, out, lw[i])

def puts.body(+e: E, +lo: U32, +hi: U32, o: O) -> O:
  puts(U32.to_nat((hi - lo : U32)), lo, e, o)

# Driver
# ------

@unsafe
def sum.put(+k: Nat, +j: U32, +h: U32, r: Array<U32> & U32) -> U32:
  (a, +c) = r
  sum(k, (j + 1 : U32), (h * 31 + c : U32), a)

# h = h * 31 + c over the output
@unsafe
def sum(+k: Nat, +j: U32, +h: U32, a: Array<U32>) -> U32:
  match k:
    case 0n:
      h
    case 1n+q:
      sum.put(q, j, h, a[j])

def report(+t: U32, +len: U32, o: O) -> String:
  O{s, nl, lw, os, out} = o
  "number of matched lines: " ++ U32.show(t) ++ "\nlength of output: " ++ U32.show(len) ++ "\ncheck " ++ U32.show(sum(U32.to_nat(len), 0, 0, out))

def run.put(+e: E, +t: U32, s: Array<U32>, w: Two, r: Array<U32> & U32) -> String:
  Two{nl, lw} = w
  (os, +len) = r
  report(t, len, pfor(~O, ~E, ~o.split, ~o.join, ~puts.body, e, 1000, 0, t, O{s, nl, lw, os, Array.new(U32, depth(U32.max(len, 2)), 0)}))

def run.offs(+e: E, +t: U32, s: Array<U32>, r: Two & Array<U32>) -> String:
  (w, os) = r
  run.put(e, t, s, w, os[t])

def run.lw(+e: E, s: Array<U32>, nl: Array<U32>, f: FR<Array<U32>>) -> String:
  FR{fl, lw, +t} = f
  run.offs(e, t, s, scan(~Two, ~E, ~two.split, ~two.join, ~add32, ~size, e, 4096, 0, t, Two{nl, lw}))

def run.flags(+e: E, +l: U32, t: F) -> String:
  F{s, p, nl, fl} = t
  run.lw(e, s, nl, filter(~Array<U32>, ~U32, ~a.split, ~a.join, ~flagged, 0, 4096, l, fl))

def run.lines(+n: U32, f: FR<Array<U32>>) -> String:
  FR{s, nl, +m} = f
  +l = (m + 1 : U32)
  run.flags(E{n, m}, l, pfor(~F, ~E, ~f.split, ~f.join, ~flags.body, E{n, m}, 1000, 0, l, F{s, Array.new(U32, 1n, 69), nl, Array.new(U32, depth(l), 0)}))

def run(+n: U32) -> String:
  run.lines(n, filter(~Array<U32>, ~U32, ~a.split, ~a.join, ~newline, 0, 10000, n, pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~text.body, 0, 5000, 0, n, Array.new(U32, depth(n), 0))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(64000000n, List.length(&1, String, args)))))
