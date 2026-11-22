# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/suffix-array/
# main.sml (--benchmark) and PrefixDoubling.sml, with MPLLang/mpllib @ 06b8a55d60,
# lib/github.com/mpllang/mpllib/Mergesort.sml, Merge.sml, BinarySearch.sml,
# Quicksort.sml and SeqBasis.sml (scan, filter); deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# suffix-array: the suffix array of a string of n bytes by prefix doubling,
# n = 10,000,000 times the number of command-line words. Byte i is
# hash(i) mod 256.
#
# initSampleSort: suffix i becomes the word (its first four bytes, zero past
# the end; i), and the words are sorted (in parallel, here by mpllib's
# mergesort). A word is a pair of U32 (prefix, index), and pair i sits at
# slots 2i and 2i + 1 of one array. A parallel inclusive max-scan of
# "i, or 0 if the prefix equals the previous one" gives each position the
# start of its group, the group number of its suffix; a parallel for writes
# the group numbers and the groups (start, length), and a parallel filter
# keeps the active groups, those of more than one suffix. Then rounds,
# k = 4, 8, ...: every suffix's rank is the group number of the suffix k
# after it (past the end: -1, stored as 0, the others plus one), copied in
# parallel; each active group's new groups go at an exclusive scan of the
# group sizes; in a parallel for over the active groups, each sorts its
# suffixes by rank (mpllib's dual-pivot quicksort) and splits where the rank
# changes, renumbering its suffixes and writing its new groups; a parallel
# filter keeps the active new groups. Prints N and, each round, the grain,
# average group size and group count PrefixDoubling.sml prints, then a
# checksum of the suffix array.
#
# The arrays are shared between the sides of every fork with Base's @unsafe
# Array.fork and Array.join; each side writes only its own slots.

import Base

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

def depth(+n: U32) -> Nat:
  1n+U32.log2((U32.max(n, 2) - 1 : U32))

def join2(l: Array<U32> & Array<U32>, r: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (la, lb) = l
  (ra, rb) = r
  (Array.join(U32, la, ra), Array.join(U32, lb, rb))

type T3 is Type:
  T3{a: Array<U32>, b: Array<U32>, c: Array<U32>}

def t3.join(x: T3, y: T3) -> T3:
  T3{a0, b0, c0} = x
  T3{a1, b1, c1} = y
  T3{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1)}

type T4 is Type:
  T4{a: Array<U32>, b: Array<U32>, c: Array<U32>, d: Array<U32>}

def t4.join(x: T4, y: T4) -> T4:
  T4{a0, b0, c0, d0} = x
  T4{a1, b1, c1, d1} = y
  T4{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1)}

# two arrays and a count
type A2U is Type:
  A2U{a: Array<U32>, b: Array<U32>, x: U32}

# Pairs: a word (prefix, index), later (rank, index), or a group (start, length)
# ----------------------------------------------------------------------------

type Pr is Data:
  Pr{h: U32, l: U32}

def get.l(+h: U32, r: Array<U32> & U32) -> Array<U32> & Pr:
  (a, +l) = r
  (a, Pr{h, l})

def get.h(+i: U32, r: Array<U32> & U32) -> Array<U32> & Pr:
  (a, +h) = r
  get.l(h, a[(2 * i + 1 : U32)])

# pair i: slots 2i and 2i + 1
def get(+i: U32, a: Array<U32>) -> Array<U32> & Pr:
  get.h(i, a[(2 * i : U32)])

def set(+i: U32, +h: U32, +l: U32, a: Array<U32>) -> Array<U32>:
  a = a[(2 * i : U32)] <- h
  a[(2 * i + 1 : U32)] <- l

# Word64.compare: prefix first, then index
def lt(+h1: U32, +l1: U32, +h2: U32, +l2: U32) -> Bool:
  (h1 < h2 : U32) || (U32.is_eq(h1, h2) && (l1 < l2 : U32))

def cmp.at(c: Cmp, +l1: U32, +l2: U32) -> Cmp:
  match c:
    case EQ{}:
      U32.cmp(l1, l2)
    case LT{}:
      LT{}
    case GT{}:
      GT{}

def cmp(+h1: U32, +l1: U32, +h2: U32, +l2: U32) -> Cmp:
  cmp.at(U32.cmp(h1, h2), l1, l2)

# Copies: Util.foreach (parfor 4096)
# ---------------------------------

@unsafe
def copy.put(+k: Nat, +i: U32, +j: U32, dst: Array<U32>, r: Array<U32> & Pr) -> Array<U32> & Array<U32>:
  (src, Pr{+h, +l}) = r
  copy.leaf(k, (i + 1 : U32), (j + 1 : U32), src, set(j, h, l, dst))

# pairs src[i, i + k) to dst[j, j + k), one at a time
def copy.leaf(+k: Nat, +i: U32, +j: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (src, dst)
    case 1n+p:
      copy.put(p, i, j, dst, get(i, src))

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

def copy.fork(+i: U32, +j: U32, +h: U32, +k: U32, fs: Array<U32> & Array<U32>, fd: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (s0, s1) = fs
  (d0, d1) = fd
  l r = copy(i, j, h, s0, d0) copy((i + h : U32), (j + h : U32), (k - h : U32), s1, d1)
  join2(l, r)

# Quicksort.sortRange, sequential (dual pivot; insertion sort below 16)
# --------------------------------------------------------------------

def swap.b(+i: U32, +j: U32, +hi: U32, +li: U32, r: Array<U32> & Pr) -> Array<U32>:
  (a, Pr{+hj, +lj}) = r
  set(j, hi, li, set(i, hj, lj, a))

def swap.a(+i: U32, +j: U32, r: Array<U32> & Pr) -> Array<U32>:
  (a, Pr{+hi, +li}) = r
  swap.b(i, j, hi, li, get(j, a))

def swap(+i: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  swap.a(i, j, get(i, a))

def rotate.c(+i: U32, +j: U32, +hk: U32, +lk: U32, r: Array<U32> & Pr) -> Array<U32>:
  (a, Pr{+hi, +li}) = r
  set(i, hk, lk, set(j, hi, li, a))

def rotate.b(+i: U32, +j: U32, +k: U32, +hk: U32, +lk: U32, r: Array<U32> & Pr) -> Array<U32>:
  (a, Pr{+hj, +lj}) = r
  rotate.c(i, j, hk, lk, get(i, set(k, hj, lj, a)))

def rotate.a(+i: U32, +j: U32, +k: U32, r: Array<U32> & Pr) -> Array<U32>:
  (a, Pr{+hk, +lk}) = r
  rotate.b(i, j, k, hk, lk, get(j, a))

# same as swap(j, k); swap(i, j)
def rotate(+i: U32, +j: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  rotate.a(i, j, k, get(k, a))

@unsafe
def ins.cmp(gt: Bool, +s: U32, +j: U32, +xh: U32, +xl: U32, +yh: U32, +yl: U32, a: Array<U32>) -> Array<U32>:
  match gt:
    case True{}:
      ins.inner(s, (j - 1 : U32), set(j, xh, xl, set((j - 1 : U32), yh, yl, a)))
    case False{}:
      a

def ins.pair(+s: U32, +j: U32, +xh: U32, +xl: U32, r: Array<U32> & Pr) -> Array<U32>:
  (a, Pr{+yh, +yl}) = r
  ins.cmp(lt(yh, yl, xh, xl), s, j, xh, xl, yh, yl, a)

def ins.read(+s: U32, +j: U32, r: Array<U32> & Pr) -> Array<U32>:
  (a, Pr{+xh, +xl}) = r
  ins.pair(s, j, xh, xl, get(j, a))

def ins.step(at_start: Bool, +s: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  match at_start:
    case True{}:
      a
    case False{}:
      ins.read(s, j, get((j - 1 : U32), a))

# swaps pair j down while pair j - 1 is greater
def ins.inner(+s: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  ins.step(U32.is_eq(j, s), s, j, a)

def ins.outer(+k: Nat, +s: U32, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      ins.outer(p, s, (i + 1 : U32), ins.inner(s, i, a))

# insertion sort of pairs [s, s + n)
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

def two_pivots.pair(+s: U32, +e: U32, +xh: U32, +xl: U32, r: Array<U32> & Pr) -> Array<U32>:
  (a, Pr{+yh, +yl}) = r
  two_pivots.small(lt(yh, yl, xh, xl), s, e, a)

def two_pivots.read(+s: U32, +e: U32, r: Array<U32> & Pr) -> Array<U32>:
  (a, Pr{+xh, +xl}) = r
  two_pivots.pair(s, e, xh, xl, get(e, a))

def two_pivots.at(lt80: Bool, +s: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  match lt80:
    case True{}:
      two_pivots.read(s, (s + n - 1 : U32), get(s, a))
    case False{}:
      b = insert_sort(s, 5, front.go(5n, 0, s, (n / 6 : U32), a))
      swap((s + 3 : U32), (s + n - 1 : U32), swap((s + 1 : U32), s, b))

# puts the lesser pivot at s and the larger at s + n - 1
def two_pivots(+s: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  two_pivots.at((n < 80 : U32), s, n, a)

@unsafe
def right.at(gt: Bool, +r: U32, +bh: U32, +bl: U32, a: Array<U32>) -> Array<U32> & U32:
  match gt:
    case True{}:
      right((r - 1 : U32), bh, bl, a)
    case False{}:
      (a, r)

def right.read(+r: U32, +bh: U32, +bl: U32, q: Array<U32> & Pr) -> Array<U32> & U32:
  (a, Pr{+xh, +xl}) = q
  right.at(lt(bh, bl, xh, xl), r, bh, bl, a)

# the first index from r down whose pair is not above the pivot (bh, bl)
def right(+r: U32, +bh: U32, +bl: U32, a: Array<U32>) -> Array<U32> & U32:
  right.read(r, bh, bl, get(r, a))

type Split is Type:
  Split{a: Array<U32>, l: U32, m: U32}

@unsafe
def loop.r(+l: U32, +m: U32, +ah: U32, +al: U32, +bh: U32, +bl: U32, r: Array<U32> & U32) -> Split:
  (a, +k) = r
  loop(l, m, k, ah, al, bh, bl, a)

def loop.hi(lo: Bool, +l: U32, +m: U32, +r: U32, +ah: U32, +al: U32, +bh: U32, +bl: U32, a: Array<U32>) -> Split:
  match lo:
    case True{}:
      loop.r((l + 1 : U32), (m + 1 : U32), ah, al, bh, bl, right((r - 1 : U32), bh, bl, rotate(l, m, r, a)))
    case False{}:
      loop.r(l, (m + 1 : U32), ah, al, bh, bl, right((r - 1 : U32), bh, bl, swap(m, r, a)))

def loop.hi.read(+l: U32, +m: U32, +r: U32, +ah: U32, +al: U32, +bh: U32, +bl: U32, q: Array<U32> & Pr) -> Split:
  (a, Pr{+zh, +zl}) = q
  loop.hi(lt(zh, zl, ah, al), l, m, r, ah, al, bh, bl, a)

@unsafe
def loop.mid(gt: Bool, +l: U32, +m: U32, +r: U32, +ah: U32, +al: U32, +bh: U32, +bl: U32, a: Array<U32>) -> Split:
  match gt:
    case True{}:
      loop.hi.read(l, m, r, ah, al, bh, bl, get(r, a))
    case False{}:
      loop(l, (m + 1 : U32), r, ah, al, bh, bl, a)

@unsafe
def loop.lo(lo: Bool, +xh: U32, +xl: U32, +l: U32, +m: U32, +r: U32, +ah: U32, +al: U32, +bh: U32, +bl: U32, a: Array<U32>) -> Split:
  match lo:
    case True{}:
      loop((l + 1 : U32), (m + 1 : U32), r, ah, al, bh, bl, swap(m, l, a))
    case False{}:
      loop.mid(lt(bh, bl, xh, xl), l, m, r, ah, al, bh, bl, a)

def loop.read(+l: U32, +m: U32, +r: U32, +ah: U32, +al: U32, +bh: U32, +bl: U32, q: Array<U32> & Pr) -> Split:
  (a, Pr{+xh, +xl}) = q
  loop.lo(lt(xh, xl, ah, al), xh, xl, l, m, r, ah, al, bh, bl, a)

def loop.at(done: Bool, +l: U32, +m: U32, +r: U32, +ah: U32, +al: U32, +bh: U32, +bl: U32, a: Array<U32>) -> Split:
  match done:
    case True{}:
      Split{a, l, m}
    case False{}:
      loop.read(l, m, r, ah, al, bh, bl, get(m, a))

# split3's loop, pivots (ah, al) and (bh, bl): [s + 1, l) below the first,
# [l, m) between, (r, e) above the second
def loop(+l: U32, +m: U32, +r: U32, +ah: U32, +al: U32, +bh: U32, +bl: U32, a: Array<U32>) -> Split:
  loop.at((m > r : U32), l, m, r, ah, al, bh, bl, a)

@unsafe
def qsort.mid(go: Bool, +l: U32, +m: U32, a: Array<U32>) -> Array<U32>:
  match go:
    case True{}:
      qsort(l, (m - l : U32), a)
    case False{}:
      a

@unsafe
def qsort.split(+s: U32, +n: U32, +lo: Bool, q: Split) -> Array<U32>:
  Split{a, +l, +m} = q
  qsort(m, (s + n - m : U32), qsort.mid(lo, l, m, qsort(s, (l - s : U32), a)))

def qsort.r(+s: U32, +n: U32, +ah: U32, +al: U32, +bh: U32, +bl: U32, q: Array<U32> & U32) -> Array<U32>:
  (a, +r) = q
  qsort.split(s, n, lt(ah, al, bh, bl), loop((s + 1 : U32), (s + 1 : U32), r, ah, al, bh, bl, a))

def qsort.p2(+s: U32, +n: U32, +ah: U32, +al: U32, q: Array<U32> & Pr) -> Array<U32>:
  (a, Pr{+bh, +bl}) = q
  qsort.r(s, n, ah, al, bh, bl, right((s + n - 2 : U32), bh, bl, a))

def qsort.p1(+s: U32, +n: U32, q: Array<U32> & Pr) -> Array<U32>:
  (a, Pr{+ah, +al}) = q
  qsort.p2(s, n, ah, al, get((s + n - 1 : U32), a))

def qsort.at(small: Bool, +s: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      insert_sort(s, n, a)
    case False{}:
      qsort.p1(s, n, get(s, two_pivots(s, n, a)))

# qsort (s, n): sorts pairs [s, s + n) in place
def qsort(+s: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  qsort.at((n < 16 : U32), s, n, a)

# Merge
# -----

@unsafe
def bsearch.at(c: Cmp, +lo: U32, +mid: U32, +hi: U32, +xh: U32, +xl: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case LT{}:
      bsearch(lo, mid, xh, xl, a)
    case EQ{}:
      (a, mid)
    case GT{}:
      bsearch((mid + 1 : U32), hi, xh, xl, a)

def bsearch.read(+lo: U32, +mid: U32, +hi: U32, +xh: U32, +xl: U32, q: Array<U32> & Pr) -> Array<U32> & U32:
  (a, Pr{+ph, +pl}) = q
  bsearch.at(cmp(xh, xl, ph, pl), lo, mid, hi, xh, xl, a)

def bsearch.go(empty: Bool, +lo: U32, +hi: U32, +xh: U32, +xl: U32, a: Array<U32>) -> Array<U32> & U32:
  match empty:
    case True{}:
      (a, lo)
    case False{}:
      +mid = (lo + U32.shr((hi - lo : U32)) : U32)
      bsearch.read(lo, mid, hi, xh, xl, get(mid, a))

# BinarySearch.search over pairs [lo, hi): an index of x, or where it would go
def bsearch(+lo: U32, +hi: U32, +xh: U32, +xl: U32, a: Array<U32>) -> Array<U32> & U32:
  bsearch.go(U32.is_eq(lo, hi), lo, hi, xh, xl, a)

@unsafe
def mloop.pick(lo: Bool, +ah: U32, +al: U32, +bh: U32, +bl: U32, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  match lo:
    case True{}:
      mloop((i1 + 1 : U32), e1, i2, e2, (j + 1 : U32), src, set(j, ah, al, dst))
    case False{}:
      mloop(i1, e1, (i2 + 1 : U32), e2, (j + 1 : U32), src, set(j, bh, bl, dst))

def mloop.x2(+ah: U32, +al: U32, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, dst: Array<U32>, r: Array<U32> & Pr) -> Array<U32> & Array<U32>:
  (src, Pr{+bh, +bl}) = r
  mloop.pick(lt(ah, al, bh, bl), ah, al, bh, bl, i1, e1, i2, e2, j, src, dst)

def mloop.x1(+i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, dst: Array<U32>, r: Array<U32> & Pr) -> Array<U32> & Array<U32>:
  (src, Pr{+ah, +al}) = r
  mloop.x2(ah, al, i1, e1, i2, e2, j, dst, get(i2, src))

def mloop.at(d1: Bool, d2: Bool, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  match d1 d2:
    case True{} _:
      copy.leaf(U32.to_nat((e2 - i2 : U32)), i2, j, src, dst)
    case False{} True{}:
      copy.leaf(U32.to_nat((e1 - i1 : U32)), i1, j, src, dst)
    case False{} False{}:
      mloop.x1(i1, e1, i2, e2, j, dst, get(i1, src))

# Merge.writeMergeSerial: src[i1, e1) and src[i2, e2) into dst from j
def mloop(+i1: U32, +e1: U32, +i2: U32, +e2: U32, +j: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  mloop.at(U32.is_eq(i1, e1), U32.is_eq(i2, e2), i1, e1, i2, e2, j, src, dst)

@unsafe
def merge.fork(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, +mid1: U32, +q: U32, +mid2: U32, +k: U32, fs: Array<U32> & Array<U32>, fd: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (s0, s1) = fs
  (d0, d1) = fd
  l r = merge(i1, mid1, i2, mid2, j, s0, d0) merge((i1 + mid1 + 1 : U32), (n1 - mid1 - 1 : U32), q, (n2 - mid2 : U32), (k + 1 : U32), s1, d1)
  join2(l, r)

def merge.split(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, +mid1: U32, +ph: U32, +pl: U32, dst: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (src, +q) = r
  +mid2 = (q - i2 : U32)
  +k = (j + mid1 + mid2 : U32)
  merge.fork(i1, n1, i2, n2, j, mid1, q, mid2, k, Array.fork(U32, src), Array.fork(U32, set(k, ph, pl, dst)))

def merge.pivot(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, +mid1: U32, dst: Array<U32>, r: Array<U32> & Pr) -> Array<U32> & Array<U32>:
  (src, Pr{+ph, +pl}) = r
  merge.split(i1, n1, i2, n2, j, mid1, ph, pl, dst, bsearch(i2, (i2 + n2 : U32), ph, pl, src))

def merge.at(small: Bool, empty: Bool, +i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  match small empty:
    case True{} _:
      mloop(i1, (i1 + n1 : U32), i2, (i2 + n2 : U32), j, src, dst)
    case False{} True{}:
      copy(i2, j, n2, src, dst)
    case False{} False{}:
      +mid1 = U32.shr(n1)
      merge.pivot(i1, n1, i2, n2, j, mid1, dst, get((i1 + mid1 : U32), src))

# Merge.writeMerge: src[i1, i1 + n1) and src[i2, i2 + n2), both sorted, into
# dst from j; returns (src, dst)
def merge(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  merge.at((n1 + n2 <= 4000 : U32), U32.is_zero(n1), i1, n1, i2, n2, j, src, dst)

def merge.pair(+i1: U32, +n1: U32, +i2: U32, +n2: U32, +j: U32, p: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (src, dst) = p
  merge(i1, n1, i2, n2, j, src, dst)

def flip(p: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (a, b) = p
  (b, a)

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

def ws.fork(+o: U32, +h: U32, +n: U32, fs: Array<U32> & Array<U32>, ft: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (s0, s1) = fs
  (t0, t1) = ft
  l r = sort_in_place(o, h, s0, t0) sort_in_place((o + h : U32), (n - h : U32), s1, t1)
  merge.pair(o, h, (o + h : U32), (n - h : U32), o, join2(l, r))

# writeSort: sorts s[o, o + n) into t[o, o + n), destroying s's slice
def write_sort(+o: U32, +n: U32, s: Array<U32>, t: Array<U32>) -> Array<U32> & Array<U32>:
  ws.at((n <= 1024 : U32), o, n, s, t)

# The string and its words
# ------------------------

def byte(+i: U32) -> U32:
  (hash(i) % 256 : U32)

def str.leaf(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      str.leaf(p, (i + 1 : U32), a[i] <- byte(i))

# randString: CharVector.tabulate (n, randChar), here a parallel for (grain 10000)
@unsafe
def str(+lo: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  str.at(U32.is_le(k, 10000), lo, k, a)

@unsafe
def str.at(small: Bool, +lo: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      str.leaf(U32.to_nat(k), lo, a)
    case False{}:
      str.fork(lo, U32.shr(k), k, Array.fork(U32, a))

def str.fork(+lo: U32, +h: U32, +k: U32, f: Array<U32> & Array<U32>) -> Array<U32>:
  (a0, a1) = f
  x y = str(lo, h, a0) str((lo + h : U32), (k - h : U32), a1)
  Array.join(U32, x, y)

# getChar i: the byte at i, or Char.minChar past the end
def char.at(inside: Bool, +i: U32, s: Array<U32>) -> Array<U32> & U32:
  match inside:
    case True{}:
      s[i]
    case False{}:
      (s, 0)

def char(+i: U32, +n: U32, s: Array<U32>) -> Array<U32> & U32:
  char.at((i < n : U32), i, s)

def pack.d(+c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (s, +d) = r
  (s, (c .|. d : U32))

def pack.c(+i: U32, +n: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (s, +d) = r
  pack.d((c .|. U32.shln(d, 8n) : U32), char((i + 3 : U32), n, s))

def pack.b(+i: U32, +n: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (s, +d) = r
  pack.c(i, n, (c .|. U32.shln(d, 16n) : U32), char((i + 2 : U32), n, s))

def pack.a(+i: U32, +n: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (s, +c) = r
  pack.b(i, n, U32.shln(c, 24n), char((i + 1 : U32), n, s))

# pack i, the high word: bytes i to i + 3 (the low word is i)
def pack(+i: U32, +n: U32, s: Array<U32>) -> Array<U32> & U32:
  pack.a(i, n, s[i])

@unsafe
def words.put(+k: Nat, +i: U32, +n: U32, p: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (s, +x) = r
  words.leaf(k, (i + 1 : U32), n, s, set(i, x, i, p))

def words.leaf(+k: Nat, +i: U32, +n: U32, s: Array<U32>, p: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (s, p)
    case 1n+q:
      words.put(q, i, n, p, pack(i, n, s))

# AS.tabulate pack n (SeqBasis.tabulate 5000) into the pairs p; returns (s, p)
@unsafe
def words(+lo: U32, +k: U32, +n: U32, s: Array<U32>, p: Array<U32>) -> Array<U32> & Array<U32>:
  words.at(U32.is_le(k, 5000), lo, k, n, s, p)

@unsafe
def words.at(small: Bool, +lo: U32, +k: U32, +n: U32, s: Array<U32>, p: Array<U32>) -> Array<U32> & Array<U32>:
  match small:
    case True{}:
      words.leaf(U32.to_nat(k), lo, n, s, p)
    case False{}:
      words.fork(lo, U32.shr(k), k, n, Array.fork(U32, s), Array.fork(U32, p))

def words.fork(+lo: U32, +h: U32, +k: U32, +n: U32, fs: Array<U32> & Array<U32>, fp: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (s0, s1) = fs
  (p0, p1) = fp
  x y = words(lo, h, n, s0, p0) words((lo + h : U32), (k - h : U32), n, s1, p1)
  join2(x, y)

# Scans and filters (SeqBasis, grain 10000)
# -----------------------------------------

def blk.end(+b: U32, +n: U32) -> U32:
  U32.min(((b + 1) * 10000 : U32), n)

def comb(+mx: Bool, +a: U32, +b: U32) -> U32:
  match mx:
    case True{}:
      U32.max(a, b)
    case False{}:
      (a + b : U32)

@unsafe
def scan.put(+k: Nat, +mx: Bool, +j: U32, +b: U32, os: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (cs, +x) = r
  scan.go(k, mx, (j + 1 : U32), comb(mx, b, x), cs, os[j] <- b)

# SeqBasis.scan below its grain, from 0, with max (mx) or +: os[j] = the
# scan of cs[0, j), os[m] = the total; returns (cs, os)
def scan.go(+k: Nat, +mx: Bool, +j: U32, +b: U32, cs: Array<U32>, os: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (cs, os[j] <- b)
    case 1n+p:
      scan.put(p, mx, j, b, os, cs[j])

# f i = if i > 0 and word i's prefix equals word i - 1's then 0 else i
def f.val(+i: U32, r: Array<U32> & Bool) -> Array<U32> & U32:
  (p, same) = r
  (p, (i * Bool.to_u32(Bool.not(same)) : U32))

def f.eq(+x: U32, r: Array<U32> & U32) -> Array<U32> & Bool:
  (p, +y) = r
  (p, U32.is_eq(x, y))

def f.prev(+i: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (p, +x) = r
  f.val(i, f.eq(x, p[(2 * i - 2 : U32)]))

def f.at(first: Bool, +i: U32, p: Array<U32>) -> Array<U32> & U32:
  match first:
    case True{}:
      (p, 0)
    case False{}:
      f.prev(i, p[(2 * i : U32)])

def f(+i: U32, p: Array<U32>) -> Array<U32> & U32:
  f.at(U32.is_zero(i), i, p)

@unsafe
def bmax.step(+k: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (p, +x) = r
  bmax.go(k, (i + 1 : U32), U32.max(c, x), p)

# max (c, f i, ..., f (i + k - 1))
def bmax.go(+k: Nat, +i: U32, +c: U32, p: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (p, c)
    case 1n+q:
      bmax.step(q, i, c, f(i, p))

def bmax.put(+b: U32, cs: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (p, +c) = r
  (p, cs[b] <- c)

def bmax.block(+b: U32, +n: U32, p: Array<U32>, cs: Array<U32>) -> Array<U32> & Array<U32>:
  +lo = (b * 10000 : U32)
  bmax.put(b, cs, bmax.go(U32.to_nat((blk.end(b, n) - lo : U32)), lo, 0, p))

# the scan's block sums: SeqBasis.tabulate 1 over the blocks [i, j)
@unsafe
def bmaxs(+i: U32, +j: U32, +n: U32, p: Array<U32>, cs: Array<U32>) -> Array<U32> & Array<U32>:
  bmaxs.at(((j - i : U32) <= 1 : U32), i, j, n, p, cs)

@unsafe
def bmaxs.at(one: Bool, +i: U32, +j: U32, +n: U32, p: Array<U32>, cs: Array<U32>) -> Array<U32> & Array<U32>:
  match one:
    case True{}:
      bmax.block(i, n, p, cs)
    case False{}:
      bmaxs.fork(i, (i + U32.shr((j - i : U32)) : U32), j, n, Array.fork(U32, p), Array.fork(U32, cs))

def bmaxs.fork(+i: U32, +mid: U32, +j: U32, +n: U32, fp: Array<U32> & Array<U32>, fc: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (p0, p1) = fp
  (c0, c1) = fc
  l r = bmaxs(i, mid, n, p0, c0) bmaxs(mid, j, n, p1, c1)
  join2(l, r)

@unsafe
def ow.step(+k: Nat, +i: U32, +c: U32, o: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (p, +x) = r
  +d = U32.max(c, x)
  ow.go(k, (i + 1 : U32), d, p, o[i] <- d)

# o[i] = max (c, f lo, ..., f i) for i in [lo, lo + k)
def ow.go(+k: Nat, +i: U32, +c: U32, p: Array<U32>, o: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (p, o)
    case 1n+q:
      ow.step(q, i, c, o, f(i, p))

def ow.fin(os: Array<U32>, r: Array<U32> & Array<U32>) -> T3:
  (p, o) = r
  T3{p, os, o}

def ow.block(+b: U32, +n: U32, p: Array<U32>, o: Array<U32>, r: Array<U32> & U32) -> T3:
  (os, +c) = r
  +lo = (b * 10000 : U32)
  ow.fin(os, ow.go(U32.to_nat((blk.end(b, n) - lo : U32)), lo, c, p, o))

# the scan's second pass, parfor 1 over the blocks [i, j): T3{words, partials, offsets}
@unsafe
def ows(+i: U32, +j: U32, +n: U32, t: T3) -> T3:
  T3{p, os, o} = t
  ows.at(((j - i : U32) <= 1 : U32), i, j, n, p, os, o)

@unsafe
def ows.at(one: Bool, +i: U32, +j: U32, +n: U32, p: Array<U32>, os: Array<U32>, o: Array<U32>) -> T3:
  match one:
    case True{}:
      ow.block(i, n, p, o, os[i])
    case False{}:
      ows.fork(i, (i + U32.shr((j - i : U32)) : U32), j, n, Array.fork(U32, p), Array.fork(U32, os), Array.fork(U32, o))

def ows.fork(+i: U32, +mid: U32, +j: U32, +n: U32, fp: Array<U32> & Array<U32>, fs: Array<U32> & Array<U32>, fo: Array<U32> & Array<U32>) -> T3:
  (p0, p1) = fp
  (s0, s1) = fs
  (o0, o1) = fo
  l r = ows(i, mid, n, T3{p0, s0, o0}) ows(mid, j, n, T3{p1, s1, o1})
  t3.join(l, r)

# isActive: a group (start, length) of more than one suffix
def active.val(r: Array<U32> & U32) -> Array<U32> & Bool:
  (a, +len) = r
  (a, (len > 1 : U32))

def active(+i: U32, a: Array<U32>) -> Array<U32> & Bool:
  active.val(a[(2 * i + 1 : U32)])

@unsafe
def fc.step(+k: Nat, +i: U32, +c: U32, r: Array<U32> & Bool) -> Array<U32> & U32:
  (a, b) = r
  fc.go(k, (i + 1 : U32), (c + Bool.to_u32(b) : U32), a)

# c plus the active groups among [i, i + k)
def fc.go(+k: Nat, +i: U32, +c: U32, a: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (a, c)
    case 1n+q:
      fc.step(q, i, c, active(i, a))

def fc.block(+b: U32, +m: U32, a: Array<U32>, cs: Array<U32>) -> Array<U32> & Array<U32>:
  +lo = (b * 10000 : U32)
  bmax.put(b, cs, fc.go(U32.to_nat((blk.end(b, m) - lo : U32)), lo, 0, a))

# the filter's counts: SeqBasis.tabulate 1 over the blocks [i, j)
@unsafe
def fcs(+i: U32, +j: U32, +m: U32, a: Array<U32>, cs: Array<U32>) -> Array<U32> & Array<U32>:
  fcs.at(((j - i : U32) <= 1 : U32), i, j, m, a, cs)

@unsafe
def fcs.at(one: Bool, +i: U32, +j: U32, +m: U32, a: Array<U32>, cs: Array<U32>) -> Array<U32> & Array<U32>:
  match one:
    case True{}:
      fc.block(i, m, a, cs)
    case False{}:
      fcs.fork(i, (i + U32.shr((j - i : U32)) : U32), j, m, Array.fork(U32, a), Array.fork(U32, cs))

def fcs.fork(+i: U32, +mid: U32, +j: U32, +m: U32, fa: Array<U32> & Array<U32>, fc: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (a0, a1) = fa
  (c0, c1) = fc
  l r = fcs(i, mid, m, a0, c0) fcs(mid, j, m, a1, c1)
  join2(l, r)

@unsafe
def fw.put(+k: Nat, +i: U32, +c: U32, dst: Array<U32>, r: Array<U32> & Pr) -> Array<U32> & Array<U32>:
  (src, Pr{+x, +y}) = r
  fw.go(k, (i + 1 : U32), (c + 1 : U32), src, set(c, x, y, dst))

@unsafe
def fw.pick(b: Bool, +k: Nat, +i: U32, +c: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  match b:
    case True{}:
      fw.put(k, i, c, dst, get(i, src))
    case False{}:
      fw.go(k, (i + 1 : U32), c, src, dst)

def fw.step(+k: Nat, +i: U32, +c: U32, dst: Array<U32>, r: Array<U32> & Bool) -> Array<U32> & Array<U32>:
  (src, b) = r
  fw.pick(b, k, i, c, src, dst)

# filterSeq: the active groups of [i, i + k), written from dst[c]
def fw.go(+k: Nat, +i: U32, +c: U32, src: Array<U32>, dst: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (src, dst)
    case 1n+q:
      fw.step(q, i, c, dst, active(i, src))

def fw.fin(os: Array<U32>, r: Array<U32> & Array<U32>) -> T3:
  (src, dst) = r
  T3{src, os, dst}

def fw.block(+b: U32, +m: U32, src: Array<U32>, dst: Array<U32>, r: Array<U32> & U32) -> T3:
  (os, +c) = r
  +lo = (b * 10000 : U32)
  fw.fin(os, fw.go(U32.to_nat((blk.end(b, m) - lo : U32)), lo, c, src, dst))

# the filter's writes, parfor 1 over the blocks [i, j): T3{src, offsets, dst}
@unsafe
def fws(+i: U32, +j: U32, +m: U32, t: T3) -> T3:
  T3{src, os, dst} = t
  fws.at(((j - i : U32) <= 1 : U32), i, j, m, src, os, dst)

@unsafe
def fws.at(one: Bool, +i: U32, +j: U32, +m: U32, src: Array<U32>, os: Array<U32>, dst: Array<U32>) -> T3:
  match one:
    case True{}:
      fw.block(i, m, src, dst, os[i])
    case False{}:
      fws.fork(i, (i + U32.shr((j - i : U32)) : U32), j, m, Array.fork(U32, src), Array.fork(U32, os), Array.fork(U32, dst))

def fws.fork(+i: U32, +mid: U32, +j: U32, +m: U32, fa: Array<U32> & Array<U32>, fs: Array<U32> & Array<U32>, fd: Array<U32> & Array<U32>) -> T3:
  (a0, a1) = fa
  (s0, s1) = fs
  (d0, d1) = fd
  l r = fws(i, mid, m, T3{a0, s0, d0}) fws(mid, j, m, T3{a1, s1, d1})
  t3.join(l, r)

def filter.done(+total: U32, t: T3) -> A2U:
  T3{src, os, dst} = t
  A2U{src, dst, total}

def filter.total(+m: U32, +nb: U32, src: Array<U32>, dst: Array<U32>, r: Array<U32> & U32) -> A2U:
  (os, +total) = r
  filter.done(total, fws(0, nb, m, T3{src, os, dst}))

def filter.scanned(+m: U32, +nb: U32, src: Array<U32>, dst: Array<U32>, r: Array<U32> & Array<U32>) -> A2U:
  (cs, os) = r
  filter.total(m, nb, src, dst, os[nb])

def filter.counted(+m: U32, +nb: U32, dst: Array<U32>, r: Array<U32> & Array<U32>) -> A2U:
  (src, cs) = r
  filter.scanned(m, nb, src, dst, scan.go(U32.to_nat(nb), False{}, 0, 0, cs, Array.new(U32, depth((nb + 1 : U32)), 0)))

# AS.filter isActive (SeqBasis.filter 10000) of the groups src[0, m) (m > 0)
# into dst: A2U{src, dst, count}
def filter(+m: U32, src: Array<U32>, dst: Array<U32>) -> A2U:
  +nb = ((m + 9999) / 10000 : U32)
  filter.counted(m, nb, dst, fcs(0, nb, m, src, Array.new(U32, depth((nb + 1 : U32)), 0)))

# The initial groups
# ------------------

@unsafe
def gi.c(+k: Nat, +i: U32, +off1: U32, +off2: U32, o: Array<U32>, g: Array<U32>, gr: Array<U32>, r: Array<U32> & U32) -> T4:
  (p, +si) = r
  +ne = Bool.to_u32(U32.is_ne(off1, off2))
  gi.go(k, (i + 1 : U32), o, p, g[si] <- off2, set((i - 1 : U32), (off1 * ne : U32), (off2 - off1 : U32), gr))

def gi.b(+k: Nat, +i: U32, +off1: U32, p: Array<U32>, g: Array<U32>, gr: Array<U32>, r: Array<U32> & U32) -> T4:
  (o, +off2) = r
  gi.c(k, i, off1, off2, o, g, gr, p[(2 * i + 1 : U32)])

def gi.a(+k: Nat, +i: U32, p: Array<U32>, g: Array<U32>, gr: Array<U32>, r: Array<U32> & U32) -> T4:
  (o, +off1) = r
  gi.b(k, i, off1, p, g, gr, o[i])

# position i: groupNum[sa[i]] = offsets[i]; groups[i - 1] = (offsets[i - 1],
# offsets[i] - offsets[i - 1]) where they differ, else (0, 0)
def gi.go(+k: Nat, +i: U32, o: Array<U32>, p: Array<U32>, g: Array<U32>, gr: Array<U32>) -> T4:
  match k:
    case 0n:
      T4{o, p, g, gr}
    case 1n+q:
      gi.a(q, i, p, g, gr, o[(i - 1 : U32)])

# ForkJoin.parfor GRAIN (lo, hi): T4{offsets, words, groupNum, groups}
@unsafe
def gis(+lo: U32, +hi: U32, t: T4) -> T4:
  T4{o, p, g, gr} = t
  gis.at(((hi - lo : U32) <= 10000 : U32), lo, hi, o, p, g, gr)

@unsafe
def gis.at(small: Bool, +lo: U32, +hi: U32, o: Array<U32>, p: Array<U32>, g: Array<U32>, gr: Array<U32>) -> T4:
  match small:
    case True{}:
      gi.go(U32.to_nat((hi - lo : U32)), lo, o, p, g, gr)
    case False{}:
      gis.fork(lo, (lo + U32.shr((hi - lo : U32)) : U32), hi, Array.fork(U32, o), Array.fork(U32, p), Array.fork(U32, g), Array.fork(U32, gr))

def gis.fork(+lo: U32, +mid: U32, +hi: U32, fo: Array<U32> & Array<U32>, fp: Array<U32> & Array<U32>, fg: Array<U32> & Array<U32>, fr: Array<U32> & Array<U32>) -> T4:
  (o0, o1) = fo
  (p0, p1) = fp
  (g0, g1) = fg
  (r0, r1) = fr
  l r = gis(lo, mid, T4{o0, p0, g0, r0}) gis(mid, hi, T4{o1, p1, g1, r1})
  t4.join(l, r)

# Rounds
# ------

@unsafe
def rk.put(+k: Nat, +i: U32, +kk: U32, +n: U32, rs: Array<U32>, q: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (g, +x) = q
  rk.go(k, (i + 1 : U32), kk, n, g, rs[i] <- ((x + 1) * Bool.to_u32(((i + kk : U32) < n : U32)) : U32))

# ranks[i] = groupNum[i + k] + 1, or 0 (for -1) when i + k >= n
def rk.go(+k: Nat, +i: U32, +kk: U32, +n: U32, g: Array<U32>, rs: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (g, rs)
    case 1n+q:
      rk.put(q, i, kk, n, rs, g[(i + kk : U32)])

# ForkJoin.parfor GRAIN (lo, hi) of the ranks; returns (groupNum, ranks)
@unsafe
def ranks(+lo: U32, +hi: U32, +kk: U32, +n: U32, g: Array<U32>, rs: Array<U32>) -> Array<U32> & Array<U32>:
  ranks.at(((hi - lo : U32) <= 10000 : U32), lo, hi, kk, n, g, rs)

@unsafe
def ranks.at(small: Bool, +lo: U32, +hi: U32, +kk: U32, +n: U32, g: Array<U32>, rs: Array<U32>) -> Array<U32> & Array<U32>:
  match small:
    case True{}:
      rk.go(U32.to_nat((hi - lo : U32)), lo, kk, n, g, rs)
    case False{}:
      ranks.fork(lo, (lo + U32.shr((hi - lo : U32)) : U32), hi, kk, n, Array.fork(U32, g), Array.fork(U32, rs))

def ranks.fork(+lo: U32, +mid: U32, +hi: U32, +kk: U32, +n: U32, fg: Array<U32> & Array<U32>, fr: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (g0, g1) = fg
  (r0, r1) = fr
  l r = ranks(lo, mid, kk, n, g0, r0) ranks(mid, hi, kk, n, g1, r1)
  join2(l, r)

@unsafe
def st.put(+k: Nat, +j: U32, +b: U32, st: Array<U32>, r: Array<U32> & U32) -> A2U:
  (act, +len) = r
  st.go(k, (j + 1 : U32), (b + len : U32), act, st[j] <- b)

# groupStarts: the exclusive scan of the active groups' lengths, and the total
def st.go(+k: Nat, +j: U32, +b: U32, act: Array<U32>, st: Array<U32>) -> A2U:
  match k:
    case 0n:
      A2U{act, st, b}
    case 1n+q:
      st.put(q, j, b, st, act[(2 * j + 1 : U32)])

def grain.at(a: Bool, b: Bool, c: Bool) -> U32:
  match a b c:
    case True{} _ _:
      1
    case False{} True{} _:
      32
    case False{} False{} True{}:
      64
    case False{} False{} False{}:
      4096

def grain(+avg: U32) -> U32:
  grain.at((avg >= 256 : U32), (avg >= 64 : U32), (avg >= 16 : U32))

@unsafe
def fill.b(+k: Nat, +j: U32, p: Array<U32>, q: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (rs, +x) = q
  fill.go(k, (j + 1 : U32), rs, p[(2 * j : U32)] <- x)

def fill.a(+k: Nat, +j: U32, rs: Array<U32>, q: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (p, +si) = q
  fill.b(k, j, p, rs[si])

# the sort key of pairs [j, j + k): the rank of their suffix; returns (ranks, p)
def fill.go(+k: Nat, +j: U32, rs: Array<U32>, p: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (rs, p)
    case 1n+q:
      fill.a(q, j, rs, p[(2 * j + 1 : U32)])

def zero.go(+k: Nat, +j: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+q:
      zero.go(q, (j + 1 : U32), set(j, 0, 0, a))

def ex.end(+i: U32, +t: U32, +s0: U32, +off: U32, g: Array<U32>, aux: Array<U32>, r: Array<U32> & U32) -> T3:
  (p, +s) = r
  T3{p, g[s] <- off, zero.go(U32.to_nat((i - off - t - 1 : U32)), (s0 + t + 1 : U32), aux)}

@unsafe
def ex.pick(same: Bool, +k: Nat, +i: U32, +t: U32, +start: U32, +s0: U32, +off: U32, g: Array<U32>, aux: Array<U32>, r: Array<U32> & U32) -> T3:
  match same:
    case True{}:
      (p, +si) = r
      ex.go(k, (i + 1 : U32), t, start, s0, off, p, g[si] <- start, aux)
    case False{}:
      (p, +si) = r
      ex.go(k, (i + 1 : U32), (t + 1 : U32), i, s0, off, p, g[si] <- i, set((s0 + t : U32), start, (i - start : U32), aux))

def ex.b(+k: Nat, +i: U32, +t: U32, +start: U32, +s0: U32, +off: U32, +x: U32, g: Array<U32>, aux: Array<U32>, r: Array<U32> & U32) -> T3:
  (p, +y) = r
  ex.pick(U32.is_eq(x, y), k, i, t, start, s0, off, g, aux, p[(2 * i + 1 : U32)])

def ex.a(+k: Nat, +i: U32, +t: U32, +start: U32, +s0: U32, +off: U32, g: Array<U32>, aux: Array<U32>, r: Array<U32> & U32) -> T3:
  (p, +x) = r
  ex.b(k, i, t, start, s0, off, x, g, aux, p[(2 * i - 2 : U32)])

# expandGroupSeq's loop at position i: t groups written so far, the current
# one from start; the new groups go to aux from s0
def ex.go(+k: Nat, +i: U32, +t: U32, +start: U32, +s0: U32, +off: U32, p: Array<U32>, g: Array<U32>, aux: Array<U32>) -> T3:
  match k:
    case 0n:
      ex.end(i, t, s0, off, g, set((s0 + t : U32), start, (i - start : U32), aux), p[(2 * off + 1 : U32)])
    case 1n+q:
      ex.a(q, i, t, start, s0, off, g, aux, p[(2 * i : U32)])

# expandGroupSeq of the sorted group (off, len): T3{p, groupNum, aux}
def expand(+off: U32, +len: U32, +s0: U32, p: Array<U32>, g: Array<U32>, aux: Array<U32>) -> T3:
  ex.go(U32.to_nat((len - 1 : U32)), (off + 1 : U32), 0, off, s0, off, p, g, aux)

type Rd is Type:
  Rd{act: Array<U32>, st: Array<U32>, rs: Array<U32>, p: Array<U32>, g: Array<U32>, aux: Array<U32>}

def rd.join(x: Rd, y: Rd) -> Rd:
  Rd{a0, b0, c0, d0, e0, f0} = x
  Rd{a1, b1, c1, d1, e1, f1} = y
  Rd{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1), Array.join(U32, e0, e1), Array.join(U32, f0, f1)}

@unsafe
def gl.next(+k: Nat, +gi: U32, act: Array<U32>, st: Array<U32>, rs: Array<U32>, q: T3) -> Rd:
  T3{p, g, aux} = q
  gl.go(k, (gi + 1 : U32), act, st, rs, p, g, aux)

# sortGroup, then expandGroup
def gl.work(+k: Nat, +gi: U32, +off: U32, +len: U32, +s0: U32, act: Array<U32>, st: Array<U32>, g: Array<U32>, aux: Array<U32>, q: Array<U32> & Array<U32>) -> Rd:
  (rs, p) = q
  gl.next(k, gi, act, st, rs, expand(off, len, s0, qsort(off, len, p), g, aux))

def gl.st(+k: Nat, +gi: U32, +off: U32, +len: U32, act: Array<U32>, rs: Array<U32>, p: Array<U32>, g: Array<U32>, aux: Array<U32>, q: Array<U32> & U32) -> Rd:
  (st, +s0) = q
  gl.work(k, gi, off, len, s0, act, st, g, aux, fill.go(U32.to_nat(len), off, rs, p))

def gl.len(+k: Nat, +gi: U32, +off: U32, st: Array<U32>, rs: Array<U32>, p: Array<U32>, g: Array<U32>, aux: Array<U32>, q: Array<U32> & U32) -> Rd:
  (act, +len) = q
  gl.st(k, gi, off, len, act, rs, p, g, aux, st[gi])

def gl.off(+k: Nat, +gi: U32, st: Array<U32>, rs: Array<U32>, p: Array<U32>, g: Array<U32>, aux: Array<U32>, q: Array<U32> & U32) -> Rd:
  (act, +off) = q
  gl.len(k, gi, off, st, rs, p, g, aux, act[(2 * gi + 1 : U32)])

# the active groups [gi, gi + k), one after the other
def gl.go(+k: Nat, +gi: U32, act: Array<U32>, st: Array<U32>, rs: Array<U32>, p: Array<U32>, g: Array<U32>, aux: Array<U32>) -> Rd:
  match k:
    case 0n:
      Rd{act, st, rs, p, g, aux}
    case 1n+q:
      gl.off(q, gi, st, rs, p, g, aux, act[(2 * gi : U32)])

# ForkJoin.parfor grain (lo, hi) over the active groups
@unsafe
def groups(+lo: U32, +hi: U32, +gr: U32, q: Rd) -> Rd:
  Rd{act, st, rs, p, g, aux} = q
  groups.at(((hi - lo : U32) <= gr : U32), lo, hi, gr, act, st, rs, p, g, aux)

@unsafe
def groups.at(small: Bool, +lo: U32, +hi: U32, +gr: U32, act: Array<U32>, st: Array<U32>, rs: Array<U32>, p: Array<U32>, g: Array<U32>, aux: Array<U32>) -> Rd:
  match small:
    case True{}:
      gl.go(U32.to_nat((hi - lo : U32)), lo, act, st, rs, p, g, aux)
    case False{}:
      groups.fork(lo, (lo + U32.shr((hi - lo : U32)) : U32), hi, gr, Array.fork(U32, act), Array.fork(U32, st), Array.fork(U32, rs), Array.fork(U32, p), Array.fork(U32, g), Array.fork(U32, aux))

def groups.fork(+lo: U32, +mid: U32, +hi: U32, +gr: U32, fa: Array<U32> & Array<U32>, fs: Array<U32> & Array<U32>, fr: Array<U32> & Array<U32>, fp: Array<U32> & Array<U32>, fg: Array<U32> & Array<U32>, fx: Array<U32> & Array<U32>) -> Rd:
  (a0, a1) = fa
  (s0, s1) = fs
  (r0, r1) = fr
  (p0, p1) = fp
  (g0, g1) = fg
  (x0, x1) = fx
  l r = groups(lo, mid, gr, Rd{a0, s0, r0, p0, g0, x0}) groups(mid, hi, gr, Rd{a1, s1, r1, p1, g1, x1})
  rd.join(l, r)

# Output
# ------

@unsafe
def check.step(+k: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> U32:
  (p, +x) = r
  check.go(k, (i + 1 : U32), (h * 31 + x : U32), p)

# not in the reference: a checksum of the suffix array, h = h * 31 + sa[i]
def check.go(+k: Nat, +i: U32, +h: U32, p: Array<U32>) -> U32:
  match k:
    case 0n:
      h
    case 1n+q:
      check.step(q, i, h, p[(2 * i + 1 : U32)])

# Driver
# ------

@unsafe
def round.filtered(+k: U32, +n: U32, out: String, p: Array<U32>, g: Array<U32>, rs: Array<U32>, st: Array<U32>, q: A2U) -> String:
  A2U{aux, act, +c} = q
  rounds((2 * k : U32), c, n, out, p, g, rs, act, aux, st)

def round.after(+k: U32, +n: U32, +m: U32, out: String, q: Rd) -> String:
  Rd{act, st, rs, p, g, aux} = q
  round.filtered(k, n, out, p, g, rs, st, filter(m, aux, act))

def round.ranked(+k: U32, +c: U32, +n: U32, +m: U32, +gr: U32, out: String, act: Array<U32>, st: Array<U32>, p: Array<U32>, aux: Array<U32>, q: Array<U32> & Array<U32>) -> String:
  (g, rs) = q
  round.after(k, n, m, out, groups(0, c, gr, Rd{act, st, rs, p, g, aux}))

def round.started(+k: U32, +c: U32, +n: U32, out: String, p: Array<U32>, g: Array<U32>, rs: Array<U32>, aux: Array<U32>, q: A2U) -> String:
  A2U{act, st, +m} = q
  +avg = (m / c : U32)
  +gr = grain(avg)
  line = "grain is " ++ U32.show(gr) ++ "\navgLen is " ++ U32.show(avg) ++ "\nnumGroups is " ++ U32.show(c) ++ "\n"
  round.ranked(k, c, n, m, gr, out ++ line, act, st, p, aux, ranks(0, n, k, n, g, rs))

def rounds.at(stop: Bool, +k: U32, +c: U32, +n: U32, out: String, p: Array<U32>, g: Array<U32>, rs: Array<U32>, act: Array<U32>, aux: Array<U32>, st: Array<U32>) -> String:
  match stop:
    case True{}:
      out ++ "check " ++ U32.show(check.go(U32.to_nat(n), 0, 0, p))
    case False{}:
      round.started(k, c, n, out, p, g, rs, aux, st.go(U32.to_nat(c), 0, 0, act, st))

# makeSuffixArray's loop: c active groups in act, the suffixes sorted by
# their first k bytes
def rounds(+k: U32, +c: U32, +n: U32, out: String, p: Array<U32>, g: Array<U32>, rs: Array<U32>, act: Array<U32>, aux: Array<U32>, st: Array<U32>) -> String:
  rounds.at(U32.is_zero(c) || (k > n : U32), k, c, n, out, p, g, rs, act, aux, st)

def init.active(+n: U32, p: Array<U32>, g: Array<U32>, o: Array<U32>, q: A2U) -> String:
  A2U{gr, act, +c} = q
  rounds(4, c, n, "N " ++ U32.show(n) ++ "\n", p, g, o, act, gr, Array.new(U32, depth(n), 0))

def init.first(+n: U32, g: Array<U32>, gr: Array<U32>, q: Array<U32> & U32, r: Array<U32> & U32) -> String:
  (o, +o0) = q
  (p, +sa0) = r
  init.active(n, p, g[sa0] <- o0, o, filter(n, gr, Array.new(U32, depth(n), 0)))

def init.last(+n: U32, p: Array<U32>, g: Array<U32>, gr: Array<U32>, q: Array<U32> & U32) -> String:
  (o, +mx) = q
  init.first(n, g, set((n - 1 : U32), mx, (n - mx : U32), gr), o[0], p[1])

def init.groups(+n: U32, q: T4) -> String:
  T4{o, p, g, gr} = q
  init.last(n, p, g, gr, o[(n - 1 : U32)])

def init.offsets(+n: U32, t: Array<U32>, q: T3) -> String:
  T3{p, os, o} = q
  init.groups(n, gis(1, n, T4{o, p, Array.new(U32, depth(n), 0), t}))

def init.scanned(+n: U32, +nb: U32, p: Array<U32>, t: Array<U32>, q: Array<U32> & Array<U32>) -> String:
  (cs, os) = q
  init.offsets(n, t, ows(0, nb, n, T3{p, os, Array.new(U32, depth(n), 0)}))

def init.sums(+n: U32, +nb: U32, t: Array<U32>, q: Array<U32> & Array<U32>) -> String:
  (p, cs) = q
  init.scanned(n, nb, p, t, scan.go(U32.to_nat(nb), True{}, 0, 0, cs, Array.new(U32, depth((nb + 1 : U32)), 0)))

# offsets: AS.scanIncl Int.max 0 (AS.tabulate f n), SeqBasis.scan 10000
def init.sorted(+n: U32, q: Array<U32> & Array<U32>) -> String:
  (p, t) = q
  +nb = ((n + 9999) / 10000 : U32)
  init.sums(n, nb, t, bmaxs(0, nb, n, p, Array.new(U32, depth((nb + 1 : U32)), 0)))

def init.words(+n: U32, q: Array<U32> & Array<U32>) -> String:
  (s, p) = q
  init.sorted(n, sort_in_place(0, n, p, Array.new(U32, depth((2 * n : U32)), 0)))

def run(+n: U32) -> String:
  init.words(n, words(0, n, n, str(0, n, Array.new(U32, depth(n), 0)), Array.new(U32, depth((2 * n : U32)), 0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(10000000n, List.length(&1, String, args)))))
