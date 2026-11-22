# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/shuf/main.sml,
# with MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/Shuffle.sml,
# CountingSort.sml, SampleSort.sml (transpose, transposeBlocks), Tokenize.sml
# (tokens), ArraySequence.sml (tabulate, scan), SeqBasis.sml and Util.sml
# (hash32); deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# shuf: shuffles the lines of a text of n characters, n = 64,000,000 times the
# number of command-line words. The text is generated (the reference reads a
# file): character i is a newline when hash(i) mod 8 is 0, else a capital
# letter from the same hash, tabulated in parallel (grain 5000).
# Tokenize.tokens (fn c => c = #"\n"): the line boundaries are a
# SeqBasis.filter 10000 over the positions [0, n], and every line is copied
# out of the text in parallel (tabulate 1024). Shuffle.shuffle of the line
# indices (seed 15210): CountingSort.sort puts index i in bucket
# hash(seed + i) mod 2^bits (blocks counted and sorted in parallel, parfor 1;
# the counts scanned, transposed and scanned; the runs moved by transposeBlocks),
# and each bucket gets a Knuth shuffle with hash(seed + i), in parallel
# (parfor 1). The shuffled lines are tabulated in parallel (grain 5000).
# Prints the number of lines and a checksum of what shuf -o writes (every
# line, then a newline).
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

# Tokenize.tokens (fn c => c = #"\n")
# ----------------------------------

def nl(+c: U32) -> Bool:
  U32.is_eq(c, 10)

def bnd.two(+i: U32, +a: U32, r: Array<U32> & U32) -> Array<U32> & U32 & Bool:
  (s, +b) = r
  (s, (i, Bool.xor(nl(a), nl(b))))

def bnd.prev(+i: U32, r: Array<U32> & U32) -> Array<U32> & U32 & Bool:
  (s, +a) = r
  bnd.two(i, a, s[(i - 1 : U32)])

def bnd.one(+i: U32, r: Array<U32> & U32) -> Array<U32> & U32 & Bool:
  (s, +a) = r
  (s, (i, Bool.not(nl(a))))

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

# over Three{text, ids, lines}: lines[j, j + k) = text[j, j + k)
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

# lines [t, t + k): CharVector.tabulate of line t's characters, at the line's
# own positions of a new array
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

def idx.loop(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      idx.loop(p, (i + 1 : U32), a[i] <- i)

def idx.body(+e: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  idx.loop(U32.to_nat((hi - lo : U32)), lo, a)

# CountingSort.sort, the blocked path
# -----------------------------------

# rand_pos i
def key(+seed: U32, +mask: U32, +i: U32) -> U32:
  U32.and(hash((seed + i : U32)), mask)

# n, block size, padded buckets, the mask, the seed
type CE is Data:
  CE{n: U32, bs: U32, nbp: U32, mask: U32, seed: U32}

def zero(+k: Nat, +i: U32, c: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      c
    case 1n+p:
      zero(p, (i + 1 : U32), c[i] <- 0)

def inc(+i: U32, r: Array<U32> & U32) -> Array<U32>:
  (c, +x) = r
  c[i] <- (x + 1 : U32)

# Counts[Keys j] += 1 over [j, j + k)
def count(+k: Nat, +j: U32, +co: U32, +seed: U32, +mask: U32, c: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      c
    case 1n+p:
      +i = (co + key(seed, mask, j) : U32)
      count(p, (j + 1 : U32), co, seed, mask, inc(i, c[i]))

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
def dist.x(+k: Nat, +j: U32, +st: U32, +co: U32, +seed: U32, +mask: U32, +pos: U32, b: Array<U32>, c: Array<U32>, r: Array<U32> & U32) -> Three:
  (a, +x) = r
  dist(k, (j + 1 : U32), st, co, seed, mask, Three{a, b[(st + pos : U32)] <- x, c})

@unsafe
def dist.pos(+k: Nat, +j: U32, +st: U32, +co: U32, +seed: U32, +mask: U32, +ci: U32, a: Array<U32>, b: Array<U32>, r: Array<U32> & U32) -> Three:
  (c, +pos) = r
  dist.x(k, j, st, co, seed, mask, pos, b, c[ci] <- (pos + 1 : U32), a[j])

# over Three{In, Out, Counts}, j in [j, j + k): Out[Counts[Keys j]++] = In[j]
@unsafe
def dist(+k: Nat, +j: U32, +st: U32, +co: U32, +seed: U32, +mask: U32, t: Three) -> Three:
  match k:
    case 0n:
      t
    case 1n+p:
      Three{a, b, c} = t
      +ci = (co + key(seed, mask, j) : U32)
      dist.pos(p, j, st, co, seed, mask, ci, a, b, c[ci])

def blk.back(+nbp: U32, +co: U32, t: Three) -> Three:
  Three{a, b, c} = t
  Three{a, b, back(U32.to_nat(nbp), co, 0, c)}

# block i: seqSortInternal of In[st, st + len) into Out, counts at co
def blk(+e: CE, +i: U32, +hi: U32, t: Three) -> Three:
  match e:
    case CE{+n, +bs, +nbp, +mask, +seed}:
      Three{a, b, c} = t
      +st = U32.min((i * bs : U32), n)
      +len = (U32.min(((i + 1) * bs : U32), n) - st : U32)
      +co = (i * nbp : U32)
      c = zero(U32.to_nat(nbp), co, c)
      c = count(U32.to_nat(len), st, co, seed, mask, c)
      c = excl(U32.to_nat(nbp), co, 0, c)
      blk.back(nbp, co, dist(U32.to_nat(len), st, st, co, seed, mask, Three{a, b, c}))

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

# Shuffle: the buckets
# --------------------

def swap.put(+i: U32, +j: U32, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +y) = r
  a = a[i] <- y
  a[j] <- x

def swap.get(+i: U32, +j: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  swap.put(i, j, x, a[j])

def swap(+i: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  swap.get(i, j, a[i])

# inplace_seq_shuffle's shuffle_helper from li, k steps: swap (li, rand_idx li)
def knuth(+k: Nat, +li: U32, +l: U32, +seed: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      knuth(p, (li + 1 : U32), l, seed, swap(li, (hash((seed + li : U32)) % (li - l + 1) + l : U32), a))

# n, the bucket count, the blocks, the seed
type BE is Data:
  BE{n: U32, nb: U32, bl: U32, seed: U32}

def bkt.go(+l: U32, +r: U32, +seed: U32, a: Array<U32>) -> Array<U32>:
  knuth(U32.to_nat((U32.max(r, (l + 1 : U32)) - l - 1 : U32)), l, l, seed, a)

def bkt.r(+l: U32, +seed: U32, a: Array<U32>, q: Array<U32> & U32) -> Two:
  (o, +r) = q
  Two{o, bkt.go(l, r, seed, a)}

def bkt.l(+i: U32, +seed: U32, a: Array<U32>, q: Array<U32> & U32) -> Two:
  (o, +l) = q
  bkt.r(l, seed, a, o[(i + 1 : U32)])

# bucket i over Two{the bucket offsets, s'}
def bkt(+e: BE, +i: U32, +hi: U32, t: Two) -> Two:
  match e:
    case BE{+n, +nb, +bl, +seed}:
      Two{o, a} = t
      bkt.l(i, seed, a, o[i])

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
@unsafe
def off.loop(+k: Nat, +i: U32, +e: BE, t: Two) -> Two:
  match k:
    case 0n:
      t
    case 1n+p:
      match e:
        case BE{+n, +nb, +bl, +seed}:
          Two{d, o} = t
          off.put(p, i, e, o, off.at(U32.is_eq(i, nb), n, (i * bl : U32), d))

def off.body(+e: BE, +lo: U32, +hi: U32, t: Two) -> Two:
  off.loop(U32.to_nat((hi - lo : U32)), lo, e, t)

# The result and the output
# -------------------------

@unsafe
def res.b(+k: Nat, +i: U32, +a: U32, p: Array<U32>, rs: Array<U32>, re: Array<U32>, r: Array<U32> & U32) -> Q:
  (ids, +b) = r
  res(k, (i + 1 : U32), Q{p, ids, rs[i] <- a, re[i] <- b})

@unsafe
def res.a(+k: Nat, +i: U32, +x: U32, p: Array<U32>, rs: Array<U32>, re: Array<U32>, r: Array<U32> & U32) -> Q:
  (ids, +a) = r
  res.b(k, i, a, p, rs, re, ids[(2 * x + 1 : U32)])

@unsafe
def res.x(+k: Nat, +i: U32, ids: Array<U32>, rs: Array<U32>, re: Array<U32>, r: Array<U32> & U32) -> Q:
  (p, +x) = r
  res.a(k, i, x, p, rs, re, ids[(2 * x : U32)])

# over Q{perm, ids, starts, stops}: line i of the result is line perm[i]
@unsafe
def res(+k: Nat, +i: U32, q: Q) -> Q:
  match k:
    case 0n:
      q
    case 1n+p:
      Q{pm, ids, rs, re} = q
      res.x(p, i, ids, rs, re, pm[i])

def res.body(+e: U32, +lo: U32, +hi: U32, q: Q) -> Q:
  res(U32.to_nat((hi - lo : U32)), lo, q)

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

@unsafe
def ck.h(+k: Nat, +i: U32, rs: Array<U32>, re: Array<U32>, r: Array<U32> & U32) -> U32:
  (cs, +h) = r
  ck(k, (i + 1 : U32), (h * 31 + 10 : U32), Three{rs, re, cs})

@unsafe
def ck.b(+k: Nat, +i: U32, +h: U32, +a: U32, rs: Array<U32>, cs: Array<U32>, r: Array<U32> & U32) -> U32:
  (re, +b) = r
  ck.h(k, i, rs, re, h.chars(U32.to_nat((b - a : U32)), a, h, cs))

@unsafe
def ck.a(+k: Nat, +i: U32, +h: U32, re: Array<U32>, cs: Array<U32>, r: Array<U32> & U32) -> U32:
  (rs, +a) = r
  ck.b(k, i, h, a, rs, cs, re[i])

# what shuf -o writes, hashed: every line of the result, then a newline
@unsafe
def ck(+k: Nat, +i: U32, +h: U32, t: Three) -> U32:
  match k:
    case 0n:
      h
    case 1n+p:
      Three{rs, re, cs} = t
      ck.a(p, i, h, re, cs, rs[i])

def report(+n: U32, +m: U32, +h: U32) -> String:
  "n " ++ U32.show(n) ++ "\nlines " ++ U32.show(m) ++ "\ncheck " ++ U32.show(h)

# Driver
# ------

def sh.bkt(+e: BE, t: Two) -> Array<U32>:
  Two{o, r} = t
  r

def sh.fin(+e: BE, b: Array<U32>, so: Array<U32>, c: Array<U32>, r: Array<U32>, t: Two) -> Array<U32>:
  match e:
    case BE{+n, +nb, +bl, +seed}:
      Two{d, o} = t
      sh.bkt(e, pfor(~Two, ~BE, ~two.split, ~two.join, ~bkt, e, 1, 0, nb, Two{o, r}))

def sh.go(+e: BE, q: Q5) -> Array<U32>:
  match e:
    case BE{+n, +nb, +bl, +seed}:
      Q5{b, so, dof, c, r} = q
      sh.fin(e, b, so, c, r, pfor(~Two, ~BE, ~two.split, ~two.join, ~off.body, e, 5000, 0, (nb + 1 : U32), Two{dof, Array.new(U32, depth((nb + 1 : U32)), 0)}))

def sh.tb(+e: BE, +nbp: U32, so: Array<U32>, b: Array<U32>, c: Array<U32>, r: Array<U32> & Array<U32>) -> Array<U32>:
  match e:
    case BE{+n, +nb, +bl, +seed}:
      (tc, dof) = r
      sh.go(e, mdc(~Q5, ~q5.split, ~q5.join, ~tb.base, U32.is_lt((bl * nbp : U32), 500), U32.is_gt(nbp, bl), RC{bl, nbp}, 500, 0, bl, 0, nbp, Q5{b, so, dof, c, Array.new(U32, depth(n), 0)}))

def sh.tr(+e: BE, +nbp: U32, so: Array<U32>, b: Array<U32>, t: Two) -> Array<U32>:
  match e:
    case BE{+n, +nb, +bl, +seed}:
      Two{c, tc} = t
      sh.tb(e, nbp, so, b, c, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~(+e => +i => t => t[i]), 0, 5000, 0, (bl * nbp : U32), tc))

def sh.so(+e: BE, +nbp: U32, b: Array<U32>, r: Array<U32> & Array<U32>) -> Array<U32>:
  match e:
    case BE{+n, +nb, +bl, +seed}:
      (c, so) = r
      sh.tr(e, nbp, so, b, mdc(~Two, ~two.split, ~two.join, ~tr.base, U32.is_lt((bl * nbp : U32), 8000), U32.is_gt(nbp, bl), RC{bl, nbp}, 8000, 0, bl, 0, nbp, Two{c, Array.new(U32, depth((bl * nbp : U32)), 0)}))

def sh.blocks(+e: BE, +nbp: U32, t: Three) -> Array<U32>:
  match e:
    case BE{+n, +nb, +bl, +seed}:
      Three{a, b, c} = t
      sh.so(e, nbp, b, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~(+e => +i => t => t[i]), 0, 5000, 0, (bl * nbp : U32), c))

def bits.at(big: Bool, +l: U32) -> U32:
  match big:
    case True{}:
      (l - 17 : U32)
    case False{}:
      ((l - 7) / 2 : U32)

# Shuffle.bucket_shuffle (n lines, at least 1000) with CountingSort.sort's
# blocked path: numBuckets = 2^bits, numBlocks = n div (numBuckets * 32)
# (at least 1: one block sorts as seqSort does)
def shuffle(+n: U32, +seed: U32, a: Array<U32>) -> Array<U32>:
  +l = U32.from_nat(depth(n))
  +nb = U32.shln(1, U32.to_nat(bits.at(U32.is_ge(n, 134217728), l)))
  +nbp = U32.max(nb, 16)
  +bl = U32.max((n / (nb * 32) : U32), 1)
  +bs = ((n - 1) / bl + 1 : U32)
  sh.blocks(BE{n, nb, bl, seed}, nbp, pfor(~Three, ~CE, ~three.split, ~three.join, ~blk, CE{n, bs, nbp, (nb - 1 : U32), seed}, 1, 0, bl, Three{a, Array.new(U32, depth(n), 0), Array.new(U32, depth((bl * nbp : U32)), 0)}))

def run.res(+n: U32, +m: U32, cs: Array<U32>, q: Q) -> String:
  Q{p, ids, rs, re} = q
  report(n, m, ck(U32.to_nat(m), 0, 0, Three{rs, re, cs}))

def run.toks(+n: U32, +m: U32, t: Three) -> String:
  Three{s, ids, cs} = t
  run.res(n, m, cs, pfor(~Q, ~U32, ~q.split, ~q.join, ~res.body, 0, 5000, 0, m, Q{shuffle(m, 15210, pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~idx.body, 0, 5000, 0, m, Array.new(U32, depth(m), 0))), ids, Array.new(U32, depth(m), 0), Array.new(U32, depth(m), 0)}))

def run.lines(+n: U32, f: FR<Array<U32>>) -> String:
  FR{s, ids, +c} = f
  +m = (c / 2 : U32)
  run.toks(n, m, pfor(~Three, ~U32, ~three.split, ~three.join, ~toks.body, 0, 1024, 0, m, Three{s, ids, Array.new(U32, depth(n), 0)}))

def run(+n: U32) -> String:
  run.lines(n, filter(~Array<U32>, ~U32, ~a.split, ~a.join, ~bnd, n, 10000, (n + 1 : U32), pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~text.body, 0, 5000, 0, n, Array.new(U32, depth(n), 0))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(64000000n, List.length(&1, String, args)))))
