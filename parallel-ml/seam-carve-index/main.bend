# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8,
# mpl/bench/seam-carve-index/ main.sml, SCI.sml (makeSeamCarveIndex, with
# triangularBlockedWriteAllMinSeams) and VerticalSeamIndexMap.sml; adapted
# from ../seam-carve/main.bend; deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# seam-carve-index: the order in which s vertical seams are carved out of a
# w x h image, s = 200 times the number of command-line words, w = 2658 and
# h = 593; the image is ../seam-carve's (pixel k is the low 24 bits of
# hash(k), as red, green and blue bytes). The image is never copied: a
# displacement map sends (i, j) of the carved image to (i, j + d(i, j)) of
# the original.
#
# A seam: the least seam energies M(i, j) = E(i, j) + min(M(i-1, j-1),
# M(i-1, j), M(i-1, j+1)) are filled by the triangular blocked DP: strips of
# 41 rows, each split into 80-wide upper triangles filled in parallel, then
# the lower triangles between them in parallel, each triangle row by row; the
# energy E(i, j) (the colour distances to the right and below, through the
# map) is computed as the cell is filled. The seam ends at the least M of the
# last row (a parallel reduce, grain 1000) and is traced back up
# sequentially; each of its pixels is marked with the seam's number in the
# index X, and the map is shifted left past the seam, rows in parallel
# (parfor 1). Prints what SCI.sml and main.sml print, then a hash of X.
#
# The arrays are shared between the sides of every fork with Base's @unsafe
# Array.fork and Array.join; each side writes only its own cells, and reads
# only cells written before the fork.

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

def fpick(c: Bool, +a: F32, +b: F32) -> F32:
  match c:
    case True{}:
      a
    case False{}:
      b

def wpick(c: Bool, +a: U32, +b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

# Real.min
def fmin(+a: F32, +b: F32) -> F32:
  fpick((a < b : F32), a, b)

def inf() -> F32:
  (1.0 / 0.0 : F32)

# The image
# ---------

def img.leaf(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      img.leaf(p, (i + 1 : U32), a[i] <- (hash(i) .&. 16777215 : U32))

@unsafe
def img(+lo: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  img.at(U32.is_le(k, 4000), lo, k, a)

@unsafe
def img.at(small: Bool, +lo: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      img.leaf(U32.to_nat(k), lo, a)
    case False{}:
      img.fork(lo, U32.shr(k), k, Array.fork(U32, a))

@unsafe
def img.fork(+lo: U32, +h: U32, +k: U32, f: Array<U32> & Array<U32>) -> Array<U32>:
  (a0, a1) = f
  x y = img(lo, h, a0) img((lo + h : U32), (k - h : U32), a1)
  Array.join(U32, x, y)

# The DP state: the image, the displacement map, M
# ------------------------------------------------

type Dp is Type:
  Dp{img: Array<U32>, disp: Array<U32>, m: Array<F32>}

def dp.split(fi: Array<U32> & Array<U32>, fd: Array<U32> & Array<U32>, fm: Array<F32> & Array<F32>) -> Dp & Dp:
  (i0, i1) = fi
  (d0, d1) = fd
  (m0, m1) = fm
  (Dp{i0, d0, m0}, Dp{i1, d1, m1})

def dp.fork(d: Dp) -> Dp & Dp:
  Dp{i, ds, m} = d
  dp.split(Array.fork(U32, i), Array.fork(U32, ds), Array.fork(F32, m))

def dp.join(a: Dp, b: Dp) -> Dp:
  Dp{i0, d0, m0} = a
  Dp{i1, d1, m1} = b
  Dp{Array.join(U32, i0, i1), Array.join(U32, d0, d1), Array.join(F32, m0, m1)}

# Energies, through the map
# -------------------------

def sqd(+p1: U32, +p2: U32, +s: Nat) -> U32:
  +a = (U32.shrn(p1, s) .&. 255 : U32)
  +b = (U32.shrn(p2, s) .&. 255 : U32)
  +d = wpick((a > b : U32), (a - b : U32), (b - a : U32))
  (d * d : U32)

# Color.distance (p1, p2)
def dist(+p1: U32, +p2: U32) -> F32:
  F32.sqrt(U32.to_f32(((sqd(p1, p2, 16n) + sqd(p1, p2, 8n) : U32) + sqd(p1, p2, 0n) : U32)))

type Px is Type:
  Px{d: Dp, p: U32}

def px.img(dsp: Array<U32>, m: Array<F32>, r: Array<U32> & U32) -> Px:
  (i, +p) = r
  Px{Dp{i, dsp, m}, p}

def px.d(+k: U32, i: Array<U32>, m: Array<F32>, r: Array<U32> & U32) -> Px:
  (dsp, +dk) = r
  px.img(dsp, m, i[(k + dk : U32)])

# pixel idx (i, j): the image at (i, j + displacement), k = i * w0 + j
def px(+k: U32, d: Dp) -> Px:
  Dp{i, ds, m} = d
  px.d(k, i, m, ds[k])

type Pe is Type:
  Pe{d: Dp, e: F32}

def en.c(+p: U32, +pr: U32, r: Px) -> Pe:
  Px{d, +pd} = r
  Pe{d, F32.sqrt((dist(p, pr) + dist(p, pd) : F32))}

def en.b(+k: U32, +w0: U32, +p: U32, r: Px) -> Pe:
  Px{d, +pr} = r
  en.c(p, pr, px((k + w0 : U32), d))

def en.a(+k: U32, +w0: U32, r: Px) -> Pe:
  Px{d, +p} = r
  en.b(k, w0, p, px((k + 1 : U32), d))

def en.at(right: Bool, bottom: Bool, +k: U32, +w0: U32, d: Dp) -> Pe:
  match right bottom:
    case True{} _:
      Pe{d, inf()}
    case False{} True{}:
      Pe{d, 0.0}
    case False{} False{}:
      en.a(k, w0, px(k, d))

# energy idx (i, j), beside the state (h, w the current size)
def energy(+i: U32, +j: U32, +w: U32, +h: U32, +w0: U32, d: Dp) -> Pe:
  en.at(U32.is_eq(j, (w - 1 : U32)), U32.is_eq(i, (h - 1 : U32)), (i * w0 + j : U32), w0, d)

# The DP: setM i j
# ----------------

# M (i - 1) j, from row offset o (= (i - 1) * w): +inf off the image
def m.get.at(inside: Bool, +k: U32, m: Array<F32>) -> Array<F32> & F32:
  match inside:
    case True{}:
      Array.get(F32, m, k)
    case False{}:
      (m, inf())

def m.get(+o: U32, +j: U32, +w: U32, m: Array<F32>) -> Array<F32> & F32:
  m.get.at((j < w : U32), (o + j : U32), m)

def set.c(+k: U32, +ex: F32, +ma: F32, +mb: F32, i: Array<U32>, ds: Array<U32>, r: Array<F32> & F32) -> Dp:
  (m, +mc) = r
  Dp{i, ds, Array.set(F32, m, k, (ex + fmin(ma, fmin(mb, mc)) : F32))}

def set.b(+k: U32, +o: U32, +j: U32, +w: U32, +ex: F32, +ma: F32, i: Array<U32>, ds: Array<U32>, r: Array<F32> & F32) -> Dp:
  (m, +mb) = r
  set.c(k, ex, ma, mb, i, ds, m.get(o, (j + 1 : U32), w, m))

def set.a(+k: U32, +o: U32, +j: U32, +w: U32, +ex: F32, i: Array<U32>, ds: Array<U32>, r: Array<F32> & F32) -> Dp:
  (m, +ma) = r
  set.b(k, o, j, w, ex, ma, i, ds, m.get(o, (j - 1 : U32), w, m))

def set.d(+k: U32, +o: U32, +j: U32, +w: U32, +ex: F32, d: Dp) -> Dp:
  Dp{i, ds, m} = d
  set.a(k, o, j, w, ex, i, ds, m.get(o, j, w, m))

def set.e(+k: U32, +o: U32, +j: U32, +w: U32, r: Pe) -> Dp:
  Pe{d, +ex} = r
  set.d(k, o, j, w, ex, d)

def set.at(top: Bool, +i: U32, +j: U32, +w: U32, +h: U32, +w0: U32, d: Dp) -> Dp:
  match top:
    case True{}:
      Dp{im, ds, m} = d
      Dp{im, ds, Array.set(F32, m, (i * w + j : U32), 0.0)}
    case False{}:
      set.e((i * w + j : U32), ((i - 1) * w : U32), j, w, energy(i, j, w, h, w0, d))

# setM i j
def set(+i: U32, +j: U32, +w: U32, +h: U32, +w0: U32, d: Dp) -> Dp:
  set.at(U32.is_zero(i), i, j, w, h, w0, d)

# setM i j for j in [j, j + n)
def row(+n: Nat, +i: U32, +j: U32, +w: U32, +h: U32, +w0: U32, d: Dp) -> Dp:
  match n:
    case 0n:
      d
    case 1n+p:
      row(p, i, (j + 1 : U32), w, h, w0, set(i, j, w, h, w0, d))

def span(+i: U32, +lo: U32, +hi: U32, +w: U32, +h: U32, +w0: U32, d: Dp) -> Dp:
  row(U32.to_nat(wpick((lo < hi : U32), (hi - lo : U32), 0)), i, lo, w, h, w0, d)

# rows of a triangle from row i: min (h - i, bh) of them
def rows(+i: U32, +h: U32, +bh: U32) -> Nat:
  U32.to_nat(wpick((i < h : U32), U32.min((h - i : U32), bh), 0))

def upper.go(+n: Nat, +k: U32, +i: U32, +mid: U32, +w: U32, +h: U32, +w0: U32, +bh: U32, d: Dp) -> Dp:
  match n:
    case 0n:
      d
    case 1n+p:
      upper.go(p, (k + 1 : U32), i, mid, w, h, w0, bh, span((i + k : U32), (mid - bh + k : U32), U32.min(w, (mid + bh - k : U32)), w, h, w0, d))

# upperTriangle i jMid: rows i + k from max(0, jMid - bh + k) to min(w, jMid + bh - k)
def upper(+i: U32, +mid: U32, +w: U32, +h: U32, +w0: U32, +bh: U32, d: Dp) -> Dp:
  upper.go(rows(i, h, bh), 0, i, mid, w, h, w0, bh, d)

def lower.go(+n: Nat, +k: U32, +i: U32, +mid: U32, +w: U32, +h: U32, +w0: U32, +bh: U32, d: Dp) -> Dp:
  match n:
    case 0n:
      d
    case 1n+p:
      lower.go(p, (k + 1 : U32), i, mid, w, h, w0, bh, span((i + k : U32), wpick((mid > k : U32), (mid - k - 1 : U32), 0), U32.min(w, (mid + k + 1 : U32)), w, h, w0, d))

# lowerTriangle i jMid: rows i + k from max(0, jMid - k - 1) to min(w, jMid + k + 1)
def lower(+i: U32, +mid: U32, +w: U32, +h: U32, +w0: U32, +bh: U32, d: Dp) -> Dp:
  lower.go(rows(i, h, bh), 0, i, mid, w, h, w0, bh, d)

def tri.one(up: Bool, +b: U32, +i: U32, +w: U32, +h: U32, +w0: U32, +bh: U32, d: Dp) -> Dp:
  match up:
    case True{}:
      upper(i, (b * 2 * bh + bh : U32), w, h, w0, bh, d)
    case False{}:
      lower(i, (b * 2 * bh : U32), w, h, w0, bh, d)

# parfor 1 (b0, b1) of upperTriangle i (b * bw + bh), or of lowerTriangle i (b * bw)
@unsafe
def tri(+up: Bool, +b0: U32, +b1: U32, +i: U32, +w: U32, +h: U32, +w0: U32, +bh: U32, d: Dp) -> Dp:
  tri.at(U32.is_eq((b1 - b0 : U32), 1), up, b0, b1, i, w, h, w0, bh, d)

@unsafe
def tri.at(one: Bool, +up: Bool, +b0: U32, +b1: U32, +i: U32, +w: U32, +h: U32, +w0: U32, +bh: U32, d: Dp) -> Dp:
  match one:
    case True{}:
      tri.one(up, b0, i, w, h, w0, bh, d)
    case False{}:
      tri.fork(up, b0, (b0 + U32.shr((b1 - b0 : U32)) : U32), b1, i, w, h, w0, bh, dp.fork(d))

@unsafe
def tri.fork(+up: Bool, +b0: U32, +mid: U32, +b1: U32, +i: U32, +w: U32, +h: U32, +w0: U32, +bh: U32, f: Dp & Dp) -> Dp:
  (d0, d1) = f
  x y = tri(up, b0, mid, i, w, h, w0, bh, d0) tri(up, mid, b1, i, w, h, w0, bh, d1)
  dp.join(x, y)

# loop i: setStripStartingAt i, then on from i + bh + 1
@unsafe
def strips(+i: U32, +w: U32, +h: U32, +w0: U32, +bh: U32, +nb: U32, d: Dp) -> Dp:
  strips.at((i >= h : U32), i, w, h, w0, bh, nb, d)

@unsafe
def strips.at(done: Bool, +i: U32, +w: U32, +h: U32, +w0: U32, +bh: U32, +nb: U32, d: Dp) -> Dp:
  match done:
    case True{}:
      d
    case False{}:
      strips((i + bh + 1 : U32), w, h, w0, bh, nb, tri(False{}, 0, (nb + 1 : U32), (i + 1 : U32), w, h, w0, bh, tri(True{}, 0, nb, i, w, h, w0, bh, d)))

# The seam
# --------

type Min is Data:
  Min{j: U32, m: F32}

# idxMin2: the second only when strictly less
def min2.at(gt: Bool, a: Min, b: Min) -> Min:
  match gt:
    case True{}:
      b
    case False{}:
      a

def min2(a: Min, b: Min) -> Min:
  match a b:
    case Min{+j1, +m1} Min{+j2, +m2}:
      min2.at((m1 > m2 : F32), Min{j1, m1}, Min{j2, m2})

@unsafe
def last.put(+n: Nat, +j: U32, +o: U32, acc: Min, r: Array<F32> & F32) -> Min:
  (m, +x) = r
  last.leaf(n, (j + 1 : U32), o, min2(acc, Min{j, x}), m)

@unsafe
def last.leaf(+n: Nat, +j: U32, +o: U32, acc: Min, m: Array<F32>) -> Min:
  match n:
    case 0n:
      acc
    case 1n+p:
      last.put(p, j, o, acc, Array.get(F32, m, (o + j : U32)))

# SeqBasis.reduce 1000 idxMin2 (~1, +inf) (0, w) over the last row (from o)
@unsafe
def last(+b0: U32, +b1: U32, +o: U32, +w: U32, m: Array<F32>) -> Min:
  last.at(U32.is_eq((b1 - b0 : U32), 1), b0, b1, o, w, m)

@unsafe
def last.at(one: Bool, +b0: U32, +b1: U32, +o: U32, +w: U32, m: Array<F32>) -> Min:
  match one:
    case True{}:
      +lo = (b0 * 1000 : U32)
      last.leaf(U32.to_nat((U32.min((lo + 1000 : U32), w) - lo : U32)), lo, o, Min{4294967295, inf()}, m)
    case False{}:
      last.fork(b0, (b0 + U32.shr((b1 - b0 : U32)) : U32), b1, o, w, Array.fork(F32, m))

@unsafe
def last.fork(+b0: U32, +mid: U32, +b1: U32, +o: U32, +w: U32, f: Array<F32> & Array<F32>) -> Min:
  (m0, m1) = f
  x y = last(b0, mid, o, w, m0) last(mid, b1, o, w, m1)
  min2(x, y)

@unsafe
def back.d(+n: Nat, +i: U32, +w: U32, s: Array<U32>, m: Array<F32>, x: Min) -> Array<U32> & Array<F32>:
  match x:
    case Min{+j2, y}:
      back(n, (i - 1 : U32), j2, w, s, m)

def back.c(+n: Nat, +i: U32, +j: U32, +w: U32, +ma: F32, +mb: F32, s: Array<U32>, r: Array<F32> & F32) -> Array<U32> & Array<F32>:
  (m, +mc) = r
  back.d(n, i, w, s, m, min2(Min{j, ma}, min2(Min{(j - 1 : U32), mb}, Min{(j + 1 : U32), mc})))

def back.b(+n: Nat, +i: U32, +j: U32, +w: U32, +ma: F32, s: Array<U32>, r: Array<F32> & F32) -> Array<U32> & Array<F32>:
  (m, +mb) = r
  back.c(n, i, j, w, ma, mb, s, m.get(((i - 1) * w : U32), (j + 1 : U32), w, m))

def back.a(+n: Nat, +i: U32, +j: U32, +w: U32, s: Array<U32>, r: Array<F32> & F32) -> Array<U32> & Array<F32>:
  (m, +ma) = r
  back.b(n, i, j, w, ma, s, m.get(((i - 1) * w : U32), (j - 1 : U32), w, m))

# computeSeamBackwards: seam[i] = j, then up to the row above
@unsafe
def back(+n: Nat, +i: U32, +j: U32, +w: U32, s: Array<U32>, m: Array<F32>) -> Array<U32> & Array<F32>:
  match n:
    case 0n:
      (s[i] <- j, m)
    case 1n+p:
      back.a(p, i, j, w, s[i] <- j, m.get(((i - 1) * w : U32), j, w, m))

# Marking the seam, carving the map
# ---------------------------------

@unsafe
def mark.put(+k: Nat, +i: U32, +o: U32, +r: U32, +w0: U32, x: Array<U32>, s: Array<U32>, q: Array<U32> & U32) -> Array<U32> & (Array<U32> & Array<U32>):
  (ds, +dk) = q
  mark(k, (i + 1 : U32), r, w0, x[(o + dk : U32)] <- r, s, ds)

def mark.s(+k: Nat, +i: U32, +r: U32, +w0: U32, x: Array<U32>, ds: Array<U32>, q: Array<U32> & U32) -> Array<U32> & (Array<U32> & Array<U32>):
  (s, +j) = q
  mark.put(k, i, (i * w0 + j : U32), r, w0, x, s, ds[(i * w0 + j : U32)])

# Seq.foreach seam (fn (i, j) => setX (VSIM.remap idx (i, j)) r), sequential
# (grain 5000 > h)
def mark(+k: Nat, +i: U32, +r: U32, +w0: U32, x: Array<U32>, s: Array<U32>, ds: Array<U32>) -> Array<U32> & (Array<U32> & Array<U32>):
  match k:
    case 0n:
      (x, (s, ds))
    case 1n+p:
      mark.s(p, i, r, w0, x, ds, s[i])

@unsafe
def shift.put(+k: Nat, +o: U32, +j: U32, q: Array<U32> & U32) -> Array<U32>:
  (d, +v) = q
  shift(k, o, (j + 1 : U32), d[(o + j - 1 : U32)] <- (1 + v : U32))

# Util.for (s + 1, w): displacement (i, j - 1) := 1 + displacement (i, j)
def shift(+k: Nat, +o: U32, +j: U32, ds: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      ds
    case 1n+p:
      shift.put(p, o, j, ds[(o + j : U32)])

def carve.row(+i: U32, +w: U32, +w0: U32, d: Array<U32>, q: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (s, +j) = q
  (s, shift(U32.to_nat(wpick((j + 1 < w : U32), (w - j - 1 : U32), 0)), (i * w0 : U32), (j + 1 : U32), d))

def join2(l: Array<U32> & Array<U32>, r: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (la, lb) = l
  (ra, rb) = r
  (Array.join(U32, la, ra), Array.join(U32, lb, rb))

# VSIM.carve idx seam: ForkJoin.parfor 1 (lo, lo + k) over the rows
@unsafe
def carve(+lo: U32, +k: U32, +w: U32, +w0: U32, s: Array<U32>, ds: Array<U32>) -> Array<U32> & Array<U32>:
  carve.at(U32.is_le(k, 1), lo, k, w, w0, s, ds)

@unsafe
def carve.at(small: Bool, +lo: U32, +k: U32, +w: U32, +w0: U32, s: Array<U32>, ds: Array<U32>) -> Array<U32> & Array<U32>:
  match small:
    case True{}:
      carve.one(U32.is_zero(k), lo, w, w0, s, ds)
    case False{}:
      carve.fork(lo, U32.shr(k), k, w, w0, Array.fork(U32, s), Array.fork(U32, ds))

def carve.one(none: Bool, +lo: U32, +w: U32, +w0: U32, s: Array<U32>, ds: Array<U32>) -> Array<U32> & Array<U32>:
  match none:
    case True{}:
      (s, ds)
    case False{}:
      carve.row(lo, w, w0, ds, s[lo])

@unsafe
def carve.fork(+lo: U32, +hf: U32, +k: U32, +w: U32, +w0: U32, fs: Array<U32> & Array<U32>, fd: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (s0, s1) = fs
  (d0, d1) = fd
  x y = carve(lo, hf, w, w0, s0, d0) carve((lo + hf : U32), (k - hf : U32), w, w0, s1, d1)
  join2(x, y)

# makeSeamCarveIndex
# ------------------

type St is Type:
  St{img: Array<U32>, disp: Array<U32>, m: Array<F32>, x: Array<U32>, s: Array<U32>}

def seam.carved(i: Array<U32>, m: Array<F32>, x: Array<U32>, q: Array<U32> & Array<U32>) -> St:
  (s, ds) = q
  St{i, ds, m, x, s}

@unsafe
def seam.marked(+w: U32, +h: U32, +w0: U32, i: Array<U32>, m: Array<F32>, q: Array<U32> & (Array<U32> & Array<U32>)) -> St:
  (x, sd) = q
  (s, ds) = sd
  seam.carved(i, m, x, carve(0, h, w, w0, s, ds))

@unsafe
def seam.back(+r: U32, +w: U32, +h: U32, +w0: U32, i: Array<U32>, ds: Array<U32>, x: Array<U32>, q: Array<U32> & Array<F32>) -> St:
  (s, m) = q
  seam.marked(w, h, w0, i, m, mark(U32.to_nat(h), 0, r, w0, x, s, ds))

@unsafe
def seam.min(+r: U32, +w: U32, +h: U32, +w0: U32, x: Array<U32>, s: Array<U32>, mn: Min, d: Dp) -> St:
  match mn:
    case Min{+j, y}:
      Dp{i, ds, m} = d
      seam.back(r, w, h, w0, i, ds, x, back(U32.to_nat((h - 1 : U32)), (h - 1 : U32), j, w, s, m))

@unsafe
def seam.dp(+r: U32, +w: U32, +h: U32, +w0: U32, x: Array<U32>, s: Array<U32>, f: Dp & Dp) -> St:
  (d0, d1) = f
  Dp{i1, ds1, m1} = d1
  seam.min(r, w, h, w0, x, s, last(0, (1 + (w - 1) / 1000 : U32), ((h - 1) * w : U32), w, m1), d0)

# seam number r, of a w x h image (w = w0 - r)
@unsafe
def seam(+r: U32, +w: U32, +h: U32, +w0: U32, st: St) -> St:
  St{i, ds, m, x, s} = st
  seam.dp(r, w, h, w0, x, s, dp.fork(strips(0, w, h, w0, 40, (1 + (w - 1) / 80 : U32), Dp{i, ds, m})))

@unsafe
def seams(+n: Nat, +r: U32, +w0: U32, +h: U32, st: St) -> St:
  match n:
    case 0n:
      st
    case 1n+p:
      seams(p, (r + 1 : U32), w0, h, seam(r, (w0 - r : U32), h, w0, st))

# Driver
# ------

@unsafe
def check.go(+k: Nat, +i: U32, +c: U32, a: Array<U32>) -> U32:
  match k:
    case 0n:
      c
    case 1n+p:
      check.put(p, i, c, a[i])

def check.put(+k: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> U32:
  (a, +x) = r
  check.go(k, (i + 1 : U32), (c * 31 + x : U32), a)

@unsafe
def report(+n: U32, st: St) -> String:
  St{i, ds, m, x, s} = st
  "use -output XXX.gif to see result\ncheck " ++ U32.show(check.go(U32.to_nat(n), 0, 0, x))

@unsafe
def run(+s: Nat) -> String:
  +w = {2658 : U32}
  +h = {593 : U32}
  +n = (w * h : U32)
  +d = depth(n)
  "block-width 80\nnum-seams " ++ Nat.show(s) ++ "\nheight " ++ U32.show(h) ++ "\nwidth " ++ U32.show(w) ++ "\n" ++ report(n, seams(s, 0, w, h, St{img(0, n, Array.new(U32, d, 0)), Array.new(U32, d, 0), Array.new(F32, d, 0.0), Array.new(U32, d, 4294967295), Array.new(U32, depth(h), 0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(200n, List.length(&1, String, args))))
