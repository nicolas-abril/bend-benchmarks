# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/msort-strings/msort.sml,
# with the sort of MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/
# Mergesort.sml, Merge.sml, BinarySearch.sml and Quicksort.sml, and Util.sml
# (hash32, summarizeArraySlice); deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# msort-strings: Mergesort.sort String.compare of n words, n = 4,129,984 (the
# number of words of the harness's words64.txt) times the number of
# command-line words. The words are generated, not read from a file: like
# words64.txt, 64 copies of a list of 64,531 words, word u of the list being
# 1 to 15 capital letters drawn from hash32 (below). A word lives in a
# 16-character slot of one text array, ended by a newline; a string is its
# offset in the text, and String.compare compares two words character by
# character (the newline sorts below every letter, so a prefix comes first).
# Mergesort.sort copies the input into a result array and sorts it in place
# with a temporary array: halves are sorted in parallel into the other array
# and merged back by a parallel merge (split at the middle of the left run,
# binary search of its value in the right run, both halves merged in parallel;
# serial below 4000 elements). Runs of at most 1024 are sorted by mpllib's
# dual-pivot quicksort. Prints the result line (Util.summarizeArraySlice 8)
# and a checksum of every word of the result.
#
# The arrays are shared between the two sides of every fork with Base's
# @unsafe Array.fork and Array.join, as MaPLe's slices are: each side writes
# only its own slice. The text is read by every lane and written by none.

import Base

# Fork-join kit
# -------------

def depth(+n: U32) -> Nat:
  1n+U32.log2((n - 1 : U32))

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

@unsafe
def pfor(~T: Type, ~E: Data, ~split: T -> T & T, ~join: T -> T -> T, ~body: @+e:E -> @+lo:U32 -> @+hi:U32 -> T -> T, +e: E, +g: U32, +i: U32, +j: U32, s: T) -> T:
  pfor.go(~T, ~E, ~split, ~join, ~body, U32.is_le((j - i : U32), g), e, g, i, j, s)

# Shared arrays
# -------------

def a.split(a: Array<U32>) -> Array<U32> & Array<U32>:
  Array.fork(U32, a)

def a.join(a: Array<U32>, b: Array<U32>) -> Array<U32>:
  Array.join(U32, a, b)

def join2(l: Array<U32> & Array<U32>, r: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (la, lb) = l
  (ra, rb) = r
  (Array.join(U32, la, ra), Array.join(U32, lb, rb))

# the text w beside two arrays
type W3 is Type:
  W3{w: Array<U32>, a: Array<U32>, b: Array<U32>}

def join3(l: W3, r: W3) -> W3:
  W3{w0, a0, b0} = l
  W3{w1, a1, b1} = r
  W3{Array.join(U32, w0, w1), Array.join(U32, a0, a1), Array.join(U32, b0, b1)}

def flip3(p: W3) -> W3:
  W3{w, a, b} = p
  W3{w, b, a}

def w3(w: Array<U32>, p: Array<U32> & Array<U32>) -> W3:
  (a, b) = p
  W3{w, a, b}

# the text w, an array and an index
type R3 is Type:
  R3{w: Array<U32>, a: Array<U32>, r: U32}

# Input: words64.txt-like words
# -----------------------------

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

# word u of the list: 1 + hash(16 u) mod 15 letters, letter k being
# 'A' + hash(16 u + 1 + k) mod 26; written from slot o, then a newline
def word.go(+k: Nat, +h: U32, +o: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a[o] <- 10
    case 1n+p:
      word.go(p, (h + 1 : U32), (o + 1 : U32), a[o] <- (65 + hash(h) % 26 : U32))

def gen.loop(+k: Nat, +t: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      +u = (t % 64531 : U32)
      gen.loop(p, (t + 1 : U32), word.go(U32.to_nat((1 + hash((16 * u : U32)) % 15 : U32)), (16 * u + 1 : U32), (16 * t : U32), a))

# words [lo, hi) of the text
def gen.body(+e: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  gen.loop(U32.to_nat((hi - lo : U32)), lo, a)

def offs.loop(+k: Nat, +t: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      offs.loop(p, (t + 1 : U32), a[t] <- (16 * t : U32))

# the strings: word t at offset 16 t
def offs.body(+e: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  offs.loop(U32.to_nat((hi - lo : U32)), lo, a)

# String.compare
# --------------

@unsafe
def scmp.pick(c: Cmp, last: Bool, +x: U32, +y: U32, w: Array<U32>) -> Array<U32> & Cmp:
  match c last:
    case LT{} _:
      (w, LT{})
    case GT{} _:
      (w, GT{})
    case EQ{} True{}:
      (w, EQ{})
    case EQ{} False{}:
      scmp((x + 1 : U32), (y + 1 : U32), w)

def scmp.b(+x: U32, +y: U32, +c1: U32, q: Array<U32> & U32) -> Array<U32> & Cmp:
  (w, +c2) = q
  scmp.pick(U32.cmp(c1, c2), U32.is_eq(c1, 10), x, y, w)

def scmp.a(+x: U32, +y: U32, q: Array<U32> & U32) -> Array<U32> & Cmp:
  (w, +c1) = q
  scmp.b(x, y, c1, w[y])

# the words at offsets x and y, character by character
@unsafe
def scmp(+x: U32, +y: U32, w: Array<U32>) -> Array<U32> & Cmp:
  scmp.a(x, y, w[x])

def cmp.gt(r: Array<U32> & Cmp) -> Array<U32> & Bool:
  match r:
    case (w, GT{}):
      (w, True{})
    case (w, _):
      (w, False{})

def cmp.lt(r: Array<U32> & Cmp) -> Array<U32> & Bool:
  match r:
    case (w, LT{}):
      (w, True{})
    case (w, _):
      (w, False{})

# compare (x, y) = GREATER
def sgt(+x: U32, +y: U32, w: Array<U32>) -> Array<U32> & Bool:
  cmp.gt(scmp(x, y, w))

# compare (x, y) = LESS
def slt(+x: U32, +y: U32, w: Array<U32>) -> Array<U32> & Bool:
  cmp.lt(scmp(x, y, w))

# Copies
# ------

@unsafe
def copy.put(+k: Nat, +i: U32, +j: U32, dst: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (src, +x) = r
  copy.leaf(k, (i + 1 : U32), (j + 1 : U32), src, dst[j] <- x)

# src[i, i + k) to dst[j, j + k), one element at a time.
@unsafe
def copy.leaf(+k: Nat, +i: U32, +j: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (src, dst)
    case 1n+p:
      copy.put(p, i, j, dst, src[i])

# Util.foreach: a parallel for with grain 4096.
@unsafe
def copy(+i: U32, +j: U32, +k: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  copy.at(U32.is_le(k, 4096), i, j, k, src, dst)

@unsafe
def copy.at(small: Bool, +i: U32, +j: U32, +k: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  match small:
    case True{}:
      copy.leaf(U32.to_nat(k), i, j, src, dst)
    case False{}:
      copy.fork(i, j, U32.shr(k), k, Array.fork(U32, src), Array.fork(U32, dst))

@unsafe
def copy.fork(+i: U32, +j: U32, +h: U32, +k: U32, fs: Array<U32> & Array<U32>, fd: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (s0, s1) = fs
  (d0, d1) = fd
  l r = copy(i, j, h, s0, d0) copy((i + h : U32), (j + h : U32), (k - h : U32), s1, d1)
  join2(l, r)

# Quicksort (mpllib's dual-pivot quicksort, sequential below its grain)
# ----------------------------------------------------------------------
# Functions taking the text w return (w, a).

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
def ins.cmp(gt: Bool, +s: U32, +j: U32, +x: U32, +y: U32, w: Array<U32>, a: Array<U32>) -> Array<U32> & Array<U32>:
  match gt:
    case True{}:
      a = a[(j - 1 : U32)] <- y
      ins.inner(s, (j - 1 : U32), w, a[j] <- x)
    case False{}:
      (w, a)

@unsafe
def ins.gt(+s: U32, +j: U32, +x: U32, +y: U32, a: Array<U32>, r: Array<U32> & Bool) -> Array<U32> & Array<U32>:
  (w, gt) = r
  ins.cmp(gt, s, j, x, y, w, a)

@unsafe
def ins.pair(+s: U32, +j: U32, +x: U32, w: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (a, +y) = r
  ins.gt(s, j, x, y, a, sgt(x, y, w))

@unsafe
def ins.read(+s: U32, +j: U32, w: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (a, +x) = r
  ins.pair(s, j, x, w, a[j])

@unsafe
def ins.step(at_start: Bool, +s: U32, +j: U32, w: Array<U32>, a: Array<U32>) -> Array<U32> & Array<U32>:
  match at_start:
    case True{}:
      (w, a)
    case False{}:
      ins.read(s, j, w, a[(j - 1 : U32)])

# the inner loop: swaps a[j] down while compare (a[j - 1], a[j]) = GREATER
@unsafe
def ins.inner(+s: U32, +j: U32, w: Array<U32>, a: Array<U32>) -> Array<U32> & Array<U32>:
  ins.step(U32.is_eq(j, s), s, j, w, a)

def ins.outer(+k: Nat, +s: U32, +i: U32, wa: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      wa
    case 1n+p:
      (w, a) = wa
      ins.outer(p, s, (i + 1 : U32), ins.inner(s, i, w, a))

# insertion sort of a[s, s + n)
def insert_sort(+s: U32, +n: U32, w: Array<U32>, a: Array<U32>) -> Array<U32> & Array<U32>:
  ins.outer(U32.to_nat((U32.max(n, 1) - 1 : U32)), s, (s + 1 : U32), (w, a))

def front.go(+k: Nat, +i: U32, +s: U32, +m: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      front.go(p, (i + 1 : U32), s, m, swap((s + i : U32), (s + m * (i + 1) : U32), a))

def two_pivots.small(gt: Bool, +s: U32, +e: U32, w: Array<U32>, a: Array<U32>) -> Array<U32> & Array<U32>:
  match gt:
    case True{}:
      (w, swap(s, e, a))
    case False{}:
      (w, a)

def two_pivots.gt(+s: U32, +e: U32, a: Array<U32>, r: Array<U32> & Bool) -> Array<U32> & Array<U32>:
  (w, gt) = r
  two_pivots.small(gt, s, e, w, a)

def two_pivots.pair(+s: U32, +e: U32, +x: U32, w: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (a, +y) = r
  two_pivots.gt(s, e, a, sgt(x, y, w))

def two_pivots.read(+s: U32, +e: U32, w: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (a, +x) = r
  two_pivots.pair(s, e, x, w, a[e])

def two_pivots.five(+s: U32, +n: U32, wa: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (w, b) = wa
  (w, swap((s + 3 : U32), (s + n - 1 : U32), swap((s + 1 : U32), s, b)))

def two_pivots.at(lt80: Bool, +s: U32, +n: U32, w: Array<U32>, a: Array<U32>) -> Array<U32> & Array<U32>:
  match lt80:
    case True{}:
      two_pivots.read(s, (s + n - 1 : U32), w, a[s])
    case False{}:
      two_pivots.five(s, n, insert_sort(s, 5, w, front.go(5n, 0, s, (n / 6 : U32), a)))

# puts the lesser pivot at s and the larger at s + n - 1
def two_pivots(+s: U32, +n: U32, w: Array<U32>, a: Array<U32>) -> Array<U32> & Array<U32>:
  two_pivots.at((n < 80 : U32), s, n, w, a)

@unsafe
def right.at(gt: Bool, +r: U32, +p2: U32, w: Array<U32>, a: Array<U32>) -> R3:
  match gt:
    case True{}:
      right((r - 1 : U32), p2, w, a)
    case False{}:
      R3{w, a, r}

@unsafe
def right.gt(+r: U32, +p2: U32, a: Array<U32>, q: Array<U32> & Bool) -> R3:
  (w, gt) = q
  right.at(gt, r, p2, w, a)

@unsafe
def right.read(+r: U32, +p2: U32, w: Array<U32>, q: Array<U32> & U32) -> R3:
  (a, +x) = q
  right.gt(r, p2, a, sgt(x, p2, w))

# the first index from r down whose element is not GREATER than p2
@unsafe
def right(+r: U32, +p2: U32, w: Array<U32>, a: Array<U32>) -> R3:
  right.read(r, p2, w, a[r])

type Split is Type:
  Split{w: Array<U32>, a: Array<U32>, l: U32, m: U32}

@unsafe
def loop.r(+l: U32, +m: U32, +p1: U32, +p2: U32, q: R3) -> Split:
  R3{w, a, +k} = q
  loop(l, m, k, p1, p2, w, a)

def loop.hi(lt: Bool, +l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, w: Array<U32>, a: Array<U32>) -> Split:
  match lt:
    case True{}:
      loop.r((l + 1 : U32), (m + 1 : U32), p1, p2, right((r - 1 : U32), p2, w, rotate(l, m, r, a)))
    case False{}:
      loop.r(l, (m + 1 : U32), p1, p2, right((r - 1 : U32), p2, w, swap(m, r, a)))

def loop.hi.lt(+l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, a: Array<U32>, q: Array<U32> & Bool) -> Split:
  (w, lt) = q
  loop.hi(lt, l, m, r, p1, p2, w, a)

def loop.hi.read(+l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, w: Array<U32>, q: Array<U32> & U32) -> Split:
  (a, +z) = q
  loop.hi.lt(l, m, r, p1, p2, a, slt(z, p1, w))

@unsafe
def loop.mid(gt: Bool, +l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, w: Array<U32>, a: Array<U32>) -> Split:
  match gt:
    case True{}:
      loop.hi.read(l, m, r, p1, p2, w, a[r])
    case False{}:
      loop(l, (m + 1 : U32), r, p1, p2, w, a)

@unsafe
def loop.mid.gt(+l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, a: Array<U32>, q: Array<U32> & Bool) -> Split:
  (w, gt) = q
  loop.mid(gt, l, m, r, p1, p2, w, a)

@unsafe
def loop.lo(lt: Bool, +x: U32, +l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, w: Array<U32>, a: Array<U32>) -> Split:
  match lt:
    case True{}:
      loop((l + 1 : U32), (m + 1 : U32), r, p1, p2, w, swap(m, l, a))
    case False{}:
      loop.mid.gt(l, m, r, p1, p2, a, sgt(x, p2, w))

@unsafe
def loop.lo.lt(+x: U32, +l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, a: Array<U32>, q: Array<U32> & Bool) -> Split:
  (w, lt) = q
  loop.lo(lt, x, l, m, r, p1, p2, w, a)

@unsafe
def loop.read(+l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, w: Array<U32>, q: Array<U32> & U32) -> Split:
  (a, +x) = q
  loop.lo.lt(x, l, m, r, p1, p2, a, slt(x, p1, w))

@unsafe
def loop.at(done: Bool, +l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, w: Array<U32>, a: Array<U32>) -> Split:
  match done:
    case True{}:
      Split{w, a, l, m}
    case False{}:
      loop.read(l, m, r, p1, p2, w, a[m])

# split3's loop: [s + 1, l) LESS than p1, [l, m) between, (r, e) GREATER than p2
@unsafe
def loop(+l: U32, +m: U32, +r: U32, +p1: U32, +p2: U32, w: Array<U32>, a: Array<U32>) -> Split:
  loop.at((m > r : U32), l, m, r, p1, p2, w, a)

@unsafe
def qs(+s: U32, +n: U32, wa: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (w, a) = wa
  qsort(s, n, w, a)

@unsafe
def qsort.mid(go: Bool, +l: U32, +m: U32, wa: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  match go:
    case True{}:
      qs(l, (m - l : U32), wa)
    case False{}:
      wa

@unsafe
def qsort.lt(+s: U32, +n: U32, +l: U32, +m: U32, a: Array<U32>, q: Array<U32> & Bool) -> Array<U32> & Array<U32>:
  (w, lt) = q
  qs(m, (s + n - m : U32), qsort.mid(lt, l, m, qsort(s, (l - s : U32), w, a)))

# split3's result (l, m, compare (p1, p2) = LESS), then the three parts
@unsafe
def qsort.split(+s: U32, +n: U32, +p1: U32, +p2: U32, q: Split) -> Array<U32> & Array<U32>:
  Split{w, a, +l, +m} = q
  qsort.lt(s, n, l, m, a, slt(p1, p2, w))

@unsafe
def qsort.r(+s: U32, +n: U32, +p1: U32, +p2: U32, q: R3) -> Array<U32> & Array<U32>:
  R3{w, a, +r} = q
  qsort.split(s, n, p1, p2, loop((s + 1 : U32), (s + 1 : U32), r, p1, p2, w, a))

@unsafe
def qsort.p2(+s: U32, +n: U32, +p1: U32, w: Array<U32>, q: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (a, +p2) = q
  qsort.r(s, n, p1, p2, right((s + n - 2 : U32), p2, w, a))

@unsafe
def qsort.p1(+s: U32, +n: U32, w: Array<U32>, q: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (a, +p1) = q
  qsort.p2(s, n, p1, w, a[(s + n - 1 : U32)])

@unsafe
def qsort.piv(+s: U32, +n: U32, wa: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (w, a) = wa
  qsort.p1(s, n, w, a[s])

@unsafe
def qsort.at(small: Bool, +s: U32, +n: U32, w: Array<U32>, a: Array<U32>) -> Array<U32> & Array<U32>:
  match small:
    case True{}:
      insert_sort(s, n, w, a)
    case False{}:
      qsort.piv(s, n, two_pivots(s, n, w, a))

# qsort (s, n): sorts a[s, s + n) in place
@unsafe
def qsort(+s: U32, +n: U32, w: Array<U32>, a: Array<U32>) -> Array<U32> & Array<U32>:
  qsort.at((n < 16 : U32), s, n, w, a)

# Merge
# -----

@unsafe
def bsearch.at(c: Cmp, +lo: U32, +mid: U32, +hi: U32, +x: U32, w: Array<U32>, a: Array<U32>) -> R3:
  match c:
    case LT{}:
      bsearch(lo, mid, x, w, a)
    case EQ{}:
      R3{w, a, mid}
    case GT{}:
      bsearch((mid + 1 : U32), hi, x, w, a)

@unsafe
def bsearch.c(+lo: U32, +mid: U32, +hi: U32, +x: U32, a: Array<U32>, q: Array<U32> & Cmp) -> R3:
  (w, c) = q
  bsearch.at(c, lo, mid, hi, x, w, a)

@unsafe
def bsearch.read(+lo: U32, +mid: U32, +hi: U32, +x: U32, w: Array<U32>, q: Array<U32> & U32) -> R3:
  (a, +p) = q
  bsearch.c(lo, mid, hi, x, a, scmp(x, p, w))

@unsafe
def bsearch.go(empty: Bool, +lo: U32, +hi: U32, +x: U32, w: Array<U32>, a: Array<U32>) -> R3:
  match empty:
    case True{}:
      R3{w, a, lo}
    case False{}:
      +mid = (lo + U32.shr((hi - lo : U32)) : U32)
      bsearch.read(lo, mid, hi, x, w, a[mid])

# BinarySearch.search over a[lo, hi): an index of x, or where it would go
@unsafe
def bsearch(+lo: U32, +hi: U32, +x: U32, w: Array<U32>, a: Array<U32>) -> R3:
  bsearch.go(U32.is_eq(lo, hi), lo, hi, x, w, a)

@unsafe
def mloop.pick(lt: Bool, +x1: U32, +x2: U32, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, w: Array<U32>, src: Array<U32>, dst: Array<U32>) -> W3:
  match lt:
    case True{}:
      mloop((i1 + 1 : U32), e1, i2, e2, (j + 1 : U32), w, src, dst[j] <- x1)
    case False{}:
      mloop(i1, e1, (i2 + 1 : U32), e2, (j + 1 : U32), w, src, dst[j] <- x2)

@unsafe
def mloop.lt(+x1: U32, +x2: U32, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, src: Array<U32>, dst: Array<U32>, q: Array<U32> & Bool) -> W3:
  (w, lt) = q
  mloop.pick(lt, x1, x2, i1, e1, i2, e2, j, w, src, dst)

@unsafe
def mloop.x2(+x1: U32, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, w: Array<U32>, dst: Array<U32>, r: Array<U32> & U32) -> W3:
  (src, +x2) = r
  mloop.lt(x1, x2, i1, e1, i2, e2, j, src, dst, slt(x1, x2, w))

@unsafe
def mloop.x1(+i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, w: Array<U32>, dst: Array<U32>, r: Array<U32> & U32) -> W3:
  (src, +x1) = r
  mloop.x2(x1, i1, e1, i2, e2, j, w, dst, src[i2])

@unsafe
def mloop.at(d1: Bool, d2: Bool, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, w: Array<U32>, src: Array<U32>, dst: Array<U32>) -> W3:
  match d1 d2:
    case True{} _:
      w3(w, copy.leaf(U32.to_nat((e2 - i2 : U32)), i2, j, src, dst))
    case False{} True{}:
      w3(w, copy.leaf(U32.to_nat((e1 - i1 : U32)), i1, j, src, dst))
    case False{} False{}:
      mloop.x1(i1, e1, i2, e2, j, w, dst, src[i1])

# Merge.writeMergeSerial: src[i1, e1) and src[i2, e2) into dst from j
@unsafe
def mloop(+i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, w: Array<U32>, src: Array<U32>, dst: Array<U32>) -> W3:
  mloop.at(U32.is_eq(i1, e1), U32.is_eq(i2, e2), i1, e1, i2, e2, j, w, src, dst)

@unsafe
def merge.split(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, +mid1: U32, +pivot: U32, dst: Array<U32>, r: R3) -> W3:
  R3{w, src, +q} = r
  +mid2 = (q - i2 : U32)
  +k = (j + mid1 + mid2 : U32)
  merge.fork(i1, n1, i2, n2, j, mid1, q, mid2, k, Array.fork(U32, w), Array.fork(U32, src), Array.fork(U32, dst[k] <- pivot))

@unsafe
def merge.fork(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, +mid1: U32, +q: U32, +mid2: U32, +k: U32, fw: Array<U32> & Array<U32>, fs: Array<U32> & Array<U32>, fd: Array<U32> & Array<U32>) -> W3:
  (w0, w1) = fw
  (s0, s1) = fs
  (d0, d1) = fd
  l r = merge(i1, mid1, i2, mid2, j, w0, s0, d0) merge((i1 + mid1 + 1 : U32), (n1 - mid1 - 1 : U32), q, (n2 - mid2 : U32), (k + 1 : U32), w1, s1, d1)
  join3(l, r)

@unsafe
def merge.pivot(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, +mid1: U32, w: Array<U32>, dst: Array<U32>, r: Array<U32> & U32) -> W3:
  (src, +pivot) = r
  merge.split(i1, n1, i2, n2, j, mid1, pivot, dst, bsearch(i2, (i2 + n2 : U32), pivot, w, src))

@unsafe
def merge.at(small: Bool, empty: Bool, +i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, w: Array<U32>, src: Array<U32>, dst: Array<U32>) -> W3:
  match small empty:
    case True{} _:
      mloop(i1, (i1 + n1 : U32), i2, (i2 + n2 : U32), j, w, src, dst)
    case False{} True{}:
      w3(w, copy(i2, j, n2, src, dst))
    case False{} False{}:
      +mid1 = U32.shr(n1)
      merge.pivot(i1, n1, i2, n2, j, mid1, w, dst, src[(i1 + mid1 : U32)])

# Merge.writeMerge: src[i1, i1 + n1) and src[i2, i2 + n2), both sorted, into
# dst from j; returns W3{w, src, dst}
@unsafe
def merge(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, w: Array<U32>, src: Array<U32>, dst: Array<U32>) -> W3:
  merge.at((n1 + n2 <= 4000 : U32), U32.is_zero(n1), i1, n1, i2, n2, j, w, src, dst)

@unsafe
def merge.w3(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, p: W3) -> W3:
  W3{w, src, dst} = p
  merge(i1, n1, i2, n2, j, w, src, dst)

# Mergesort
# ---------

def sip.leaf(t: Array<U32>, wa: Array<U32> & Array<U32>) -> W3:
  (w, s) = wa
  W3{w, s, t}

@unsafe
def sip.at(small: Bool, +o: U32, +n: U32, w: Array<U32>, s: Array<U32>, t: Array<U32>) -> W3:
  match small:
    case True{}:
      sip.leaf(t, qsort(o, n, w, s))
    case False{}:
      sip.fork(o, U32.shr(n), n, Array.fork(U32, w), Array.fork(U32, s), Array.fork(U32, t))

@unsafe
def sip.fork(+o: U32, +h: U32, +n: U32, fw: Array<U32> & Array<U32>, fs: Array<U32> & Array<U32>, ft: Array<U32> & Array<U32>) -> W3:
  (w0, w1) = fw
  (s0, s1) = fs
  (t0, t1) = ft
  l r = write_sort(o, h, w0, s0, t0) write_sort((o + h : U32), (n - h : U32), w1, s1, t1)
  flip3(merge.w3(o, h, (o + h : U32), (n - h : U32), o, flip3(join3(l, r))))

# sortInPlace': sorts s[o, o + n) in place, with t[o, o + n) as scratch
@unsafe
def sort_in_place(+o: U32, +n: U32, w: Array<U32>, s: Array<U32>, t: Array<U32>) -> W3:
  sip.at((n <= 1024 : U32), o, n, w, s, t)

def ws.leaf2(s: Array<U32>, wt: Array<U32> & Array<U32>) -> W3:
  (w, t) = wt
  W3{w, s, t}

@unsafe
def ws.leaf(+o: U32, +n: U32, w: Array<U32>, p: Array<U32> & Array<U32>) -> W3:
  (s, t) = p
  ws.leaf2(s, qsort(o, n, w, t))

@unsafe
def ws.at(small: Bool, +o: U32, +n: U32, w: Array<U32>, s: Array<U32>, t: Array<U32>) -> W3:
  match small:
    case True{}:
      ws.leaf(o, n, w, copy(o, o, n, s, t))
    case False{}:
      ws.fork(o, U32.shr(n), n, Array.fork(U32, w), Array.fork(U32, s), Array.fork(U32, t))

@unsafe
def ws.fork(+o: U32, +h: U32, +n: U32, fw: Array<U32> & Array<U32>, fs: Array<U32> & Array<U32>, ft: Array<U32> & Array<U32>) -> W3:
  (w0, w1) = fw
  (s0, s1) = fs
  (t0, t1) = ft
  l r = sort_in_place(o, h, w0, s0, t0) sort_in_place((o + h : U32), (n - h : U32), w1, s1, t1)
  merge.w3(o, h, (o + h : U32), (n - h : U32), o, join3(l, r))

# writeSort: sorts s[o, o + n) into t[o, o + n), destroying s's slice
@unsafe
def write_sort(+o: U32, +n: U32, w: Array<U32>, s: Array<U32>, t: Array<U32>) -> W3:
  ws.at((n <= 1024 : U32), o, n, w, s, t)

# Mergesort.sort: the input is copied into the result, sorted in place;
# returns W3{w, input, result}
def sort.fin(inp: Array<U32>, p: W3) -> W3:
  W3{w, res, tmp} = p
  W3{w, inp, res}

def sort.go(+n: U32, w: Array<U32>, p: Array<U32> & Array<U32>) -> W3:
  (inp, res) = p
  sort.fin(inp, sort_in_place(0, n, w, res, Array.new(U32, depth(n), 0)))

def sort(+n: U32, w: Array<U32>, input: Array<U32>) -> W3:
  sort.go(n, w, copy(0, 0, n, input, Array.new(U32, depth(n), 0)))

# Output
# ------

@unsafe
def word.char(+x: U32, q: Array<U32> & U32) -> Array<U32> & String:
  (w, +c) = q
  word.at(U32.is_eq(c, 10), c, x, w)

@unsafe
def word.at(last: Bool, +c: U32, +x: U32, w: Array<U32>) -> Array<U32> & String:
  match last:
    case True{}:
      (w, "")
    case False{}:
      word.cons(c, word.char((x + 1 : U32), w[(x + 1 : U32)]))

def word.cons(+c: U32, r: Array<U32> & String) -> Array<U32> & String:
  (w, s) = r
  (w, SCon{Char.from_u32(c), s})

# the word at offset x
@unsafe
def word(+x: U32, w: Array<U32>) -> Array<U32> & String:
  word.char(x, w[x])

type Show is Type:
  Show{w: Array<U32>, a: Array<U32>, s: String}

def show.add(a: Array<U32>, acc: String, sep: String, r: Array<U32> & String) -> Show:
  (w, s) = r
  Show{w, a, acc ++ s ++ sep}

@unsafe
def show.elem(acc: String, sep: String, w: Array<U32>, r: Array<U32> & U32) -> Show:
  (a, +x) = r
  show.add(a, acc, sep, word(x, w))

@unsafe
def show.go(+k: Nat, +i: U32, s: Show) -> Show:
  match k:
    case 0n:
      s
    case 1n+p:
      Show{w, a, acc} = s
      show.go(p, (i + 1 : U32), show.elem(acc, ", ", w, a[i]))

@unsafe
def summary.fin(+n: U32, s: Show) -> Show:
  Show{w, a, acc} = s
  show.elem(acc ++ "..., ", "]", w, a[(n - 1 : U32)])

# Util.summarizeArraySlice 8 (fn x => x), for n > 8
@unsafe
def summary(+n: U32, w: Array<U32>, a: Array<U32>) -> Show:
  summary.fin(n, show.go(7n, 0, Show{w, a, "["}))

@unsafe
def hword.char(+k: Nat, +i: U32, +x: U32, +h: U32, a: Array<U32>, q: Array<U32> & U32) -> U32:
  (w, +c) = q
  hword.at(U32.is_eq(c, 10), k, i, x, (h * 31 + c : U32), a, w)

@unsafe
def hword.at(last: Bool, +k: Nat, +i: U32, +x: U32, +h: U32, a: Array<U32>, w: Array<U32>) -> U32:
  match last:
    case True{}:
      check.go(k, (i + 1 : U32), h, w, a)
    case False{}:
      hword.char(k, i, (x + 1 : U32), h, a, w[(x + 1 : U32)])

@unsafe
def check.word(+k: Nat, +i: U32, +h: U32, w: Array<U32>, r: Array<U32> & U32) -> U32:
  (a, +x) = r
  hword.char(k, i, x, h, a, w[x])

# not in the reference: every word of the result and its newline, hashed
# character by character with h = h * 31 + c
@unsafe
def check.go(+k: Nat, +i: U32, +h: U32, w: Array<U32>, a: Array<U32>) -> U32:
  match k:
    case 0n:
      h
    case 1n+p:
      check.word(p, i, h, w, a[i])

@unsafe
def report.sum(+n: U32, s: Show) -> String:
  Show{w, a, line} = s
  "result " ++ line ++ "\ncheck " ++ U32.show(check.go(U32.to_nat(n), 0, 0, w, a))

@unsafe
def report(+n: U32, p: W3) -> String:
  W3{w, inp, res} = p
  report.sum(n, summary(n, w, res))

@unsafe
def run(+n: U32) -> String:
  report(n, sort(n, pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~gen.body, 0, 1000, 0, n, Array.new(U32, depth((16 * n : U32)), 0)), pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~offs.body, 0, 10000, 0, n, Array.new(U32, depth(n), 0))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(4129984n, List.length(&1, String, args)))))
