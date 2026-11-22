# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/seam-carve/
# main.sml and SC.sml (removeSeams, with triangularBlockedAllMinSeams);
# deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# seam-carve: removes s vertical seams from a w x h image, s = 100 times the
# number of command-line words, w = 2658 and h = 593 (pano.ppm's size). The
# image is generated: pixel k is the low 24 bits of hash(k), as red, green and
# blue bytes.
#
# A seam: the energy of every pixel, tabulated in parallel (grain 4000), is
# the colour gradient to the right and below (+inf in the last column, 0 in
# the last row); M(i, j) = E(i, j) + min(M(i-1, j-1), M(i-1, j), M(i-1, j+1))
# is filled by the triangular blocked DP: strips of 41 rows, each split into
# 80-wide upper triangles filled in parallel, then the lower triangles
# between them in parallel, each triangle row by row; the seam ends at the
# least M of the last row (a parallel reduce, grain 1000) and is traced back up
# sequentially; carving copies the image without the seam, in parallel (grain
# 4000). Prints the seam count and block width, as main.sml does, then the
# carved image's size and a checksum of its pixels.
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

def join2(~T: Type, ~U: Type, l: Array<T> & Array<U>, r: Array<T> & Array<U>) -> Array<T> & Array<U>:
  (la, lb) = l
  (ra, rb) = r
  (Array.join(T, la, ra), Array.join(U, lb, rb))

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

# Energies
# --------

# c x = x / 255
def chan(+p: U32, +s: Nat) -> F32:
  (U32.to_f32((U32.shrn(p, s) .&. 255 : U32)) / 255.0 : F32)

def sq(+x: F32) -> F32:
  (x * x : F32)

# d p1 p2: the squared colour difference
def diff(+p1: U32, +p2: U32) -> F32:
  ((sq((chan(p2, 0n) - chan(p1, 0n) : F32)) + sq((chan(p2, 8n) - chan(p1, 8n) : F32))) + sq((chan(p2, 16n) - chan(p1, 16n) : F32)) : F32)

def en.down(+p: U32, +pr: U32, r: Array<U32> & U32) -> Array<U32> & F32:
  (a, +pd) = r
  (a, F32.sqrt((diff(p, pr) + diff(p, pd) : F32)))

def en.right(+k: U32, +w: U32, +p: U32, r: Array<U32> & U32) -> Array<U32> & F32:
  (a, +pr) = r
  en.down(p, pr, a[(k + w : U32)])

def en.p(+k: U32, +w: U32, r: Array<U32> & U32) -> Array<U32> & F32:
  (a, +p) = r
  en.right(k, w, p, a[(k + 1 : U32)])

def en.at(right: Bool, bottom: Bool, +k: U32, +w: U32, a: Array<U32>) -> Array<U32> & F32:
  match right bottom:
    case True{} _:
      (a, inf())
    case False{} True{}:
      (a, 0.0)
    case False{} False{}:
      en.p(k, w, a[k])

# computeEnergy (k div w) (k mod w)
def energy(+k: U32, +w: U32, +h: U32, a: Array<U32>) -> Array<U32> & F32:
  en.at(U32.is_eq((k % w : U32), (w - 1 : U32)), U32.is_eq((k / w : U32), (h - 1 : U32)), k, w, a)

@unsafe
def en.put(+n: Nat, +k: U32, +w: U32, +h: U32, e: Array<F32>, r: Array<U32> & F32) -> Array<U32> & Array<F32>:
  (a, +x) = r
  en.leaf(n, (k + 1 : U32), w, h, a, Array.set(F32, e, k, x))

@unsafe
def en.leaf(+n: Nat, +k: U32, +w: U32, +h: U32, a: Array<U32>, e: Array<F32>) -> Array<U32> & Array<F32>:
  match n:
    case 0n:
      (a, e)
    case 1n+p:
      en.put(p, k, w, h, e, energy(k, w, h, a))

# SeqBasis.tabulate 4000 (0, w * h) computeEnergy
@unsafe
def ens(+lo: U32, +n: U32, +w: U32, +h: U32, a: Array<U32>, e: Array<F32>) -> Array<U32> & Array<F32>:
  ens.at(U32.is_le(n, 4000), lo, n, w, h, a, e)

@unsafe
def ens.at(small: Bool, +lo: U32, +n: U32, +w: U32, +h: U32, a: Array<U32>, e: Array<F32>) -> Array<U32> & Array<F32>:
  match small:
    case True{}:
      en.leaf(U32.to_nat(n), lo, w, h, a, e)
    case False{}:
      ens.fork(lo, U32.shr(n), n, w, h, Array.fork(U32, a), Array.fork(F32, e))

@unsafe
def ens.fork(+lo: U32, +hf: U32, +n: U32, +w: U32, +h: U32, fa: Array<U32> & Array<U32>, fe: Array<F32> & Array<F32>) -> Array<U32> & Array<F32>:
  (a0, a1) = fa
  (e0, e1) = fe
  x y = ens(lo, hf, w, h, a0, e0) ens((lo + hf : U32), (n - hf : U32), w, h, a1, e1)
  join2(~U32, ~F32, x, y)

# The DP: setM i j
# ----------------

type Dp is Type:
  Dp{e: Array<F32>, m: Array<F32>}

def dp.split(fe: Array<F32> & Array<F32>, fm: Array<F32> & Array<F32>) -> Dp & Dp:
  (e0, e1) = fe
  (m0, m1) = fm
  (Dp{e0, m0}, Dp{e1, m1})

def dp.fork(d: Dp) -> Dp & Dp:
  Dp{e, m} = d
  dp.split(Array.fork(F32, e), Array.fork(F32, m))

def dp.join(a: Dp, b: Dp) -> Dp:
  Dp{e0, m0} = a
  Dp{e1, m1} = b
  Dp{Array.join(F32, e0, e1), Array.join(F32, m0, m1)}

# M (i - 1) j, from row offset o (= (i - 1) * w): +inf off the image
def m.get.at(inside: Bool, +k: U32, m: Array<F32>) -> Array<F32> & F32:
  match inside:
    case True{}:
      Array.get(F32, m, k)
    case False{}:
      (m, inf())

def m.get(+o: U32, +j: U32, +w: U32, m: Array<F32>) -> Array<F32> & F32:
  m.get.at((j < w : U32), (o + j : U32), m)

def set.c(+k: U32, +ex: F32, +ma: F32, +mb: F32, e: Array<F32>, r: Array<F32> & F32) -> Dp:
  (m, +mc) = r
  Dp{e, Array.set(F32, m, k, (ex + fmin(ma, fmin(mb, mc)) : F32))}

def set.b(+k: U32, +o: U32, +j: U32, +w: U32, +ex: F32, +ma: F32, e: Array<F32>, r: Array<F32> & F32) -> Dp:
  (m, +mb) = r
  set.c(k, ex, ma, mb, e, m.get(o, (j + 1 : U32), w, m))

def set.a(+k: U32, +o: U32, +j: U32, +w: U32, +ex: F32, e: Array<F32>, r: Array<F32> & F32) -> Dp:
  (m, +ma) = r
  set.b(k, o, j, w, ex, ma, e, m.get(o, (j - 1 : U32), w, m))

def set.e(+k: U32, +o: U32, +j: U32, +w: U32, m: Array<F32>, r: Array<F32> & F32) -> Dp:
  (e, +ex) = r
  set.a(k, o, j, w, ex, e, m.get(o, j, w, m))

def set.at(top: Bool, +i: U32, +j: U32, +w: U32, d: Dp) -> Dp:
  match top:
    case True{}:
      Dp{e, m} = d
      Dp{e, Array.set(F32, m, (i * w + j : U32), 0.0)}
    case False{}:
      Dp{e, m} = d
      set.e((i * w + j : U32), ((i - 1) * w : U32), j, w, m, Array.get(F32, e, (i * w + j : U32)))

# setM i j
def set(+i: U32, +j: U32, +w: U32, d: Dp) -> Dp:
  set.at(U32.is_zero(i), i, j, w, d)

# setM i j for j in [j, j + n)
def row(+n: Nat, +i: U32, +j: U32, +w: U32, d: Dp) -> Dp:
  match n:
    case 0n:
      d
    case 1n+p:
      row(p, i, (j + 1 : U32), w, set(i, j, w, d))

def span(+i: U32, +lo: U32, +hi: U32, +w: U32, d: Dp) -> Dp:
  row(U32.to_nat(wpick((lo < hi : U32), (hi - lo : U32), 0)), i, lo, w, d)

# rows of a triangle from row i: min (h - i, bh) of them
def rows(+i: U32, +h: U32, +bh: U32) -> Nat:
  U32.to_nat(wpick((i < h : U32), U32.min((h - i : U32), bh), 0))

def upper.go(+n: Nat, +k: U32, +i: U32, +mid: U32, +w: U32, +bh: U32, d: Dp) -> Dp:
  match n:
    case 0n:
      d
    case 1n+p:
      upper.go(p, (k + 1 : U32), i, mid, w, bh, span((i + k : U32), (mid - bh + k : U32), U32.min(w, (mid + bh - k : U32)), w, d))

# upperTriangle i jMid: rows i + k from max(0, jMid - bh + k) to min(w, jMid + bh - k)
def upper(+i: U32, +mid: U32, +w: U32, +h: U32, +bh: U32, d: Dp) -> Dp:
  upper.go(rows(i, h, bh), 0, i, mid, w, bh, d)

def lower.go(+n: Nat, +k: U32, +i: U32, +mid: U32, +w: U32, +bh: U32, d: Dp) -> Dp:
  match n:
    case 0n:
      d
    case 1n+p:
      lower.go(p, (k + 1 : U32), i, mid, w, bh, span((i + k : U32), wpick((mid > k : U32), (mid - k - 1 : U32), 0), U32.min(w, (mid + k + 1 : U32)), w, d))

# lowerTriangle i jMid: rows i + k from max(0, jMid - k - 1) to min(w, jMid + k + 1)
def lower(+i: U32, +mid: U32, +w: U32, +h: U32, +bh: U32, d: Dp) -> Dp:
  lower.go(rows(i, h, bh), 0, i, mid, w, bh, d)

# parfor 1 (b0, b1) of upperTriangle i (b * bw + bh), or of lowerTriangle i (b * bw)
@unsafe
def tri(+up: Bool, +b0: U32, +b1: U32, +i: U32, +w: U32, +h: U32, +bh: U32, d: Dp) -> Dp:
  tri.at(U32.is_eq((b1 - b0 : U32), 1), up, b0, b1, i, w, h, bh, d)

def tri.one(up: Bool, +b: U32, +i: U32, +w: U32, +h: U32, +bh: U32, d: Dp) -> Dp:
  match up:
    case True{}:
      upper(i, (b * 2 * bh + bh : U32), w, h, bh, d)
    case False{}:
      lower(i, (b * 2 * bh : U32), w, h, bh, d)

@unsafe
def tri.at(one: Bool, +up: Bool, +b0: U32, +b1: U32, +i: U32, +w: U32, +h: U32, +bh: U32, d: Dp) -> Dp:
  match one:
    case True{}:
      tri.one(up, b0, i, w, h, bh, d)
    case False{}:
      tri.fork(up, b0, (b0 + U32.shr((b1 - b0 : U32)) : U32), b1, i, w, h, bh, dp.fork(d))

@unsafe
def tri.fork(+up: Bool, +b0: U32, +mid: U32, +b1: U32, +i: U32, +w: U32, +h: U32, +bh: U32, f: Dp & Dp) -> Dp:
  (d0, d1) = f
  x y = tri(up, b0, mid, i, w, h, bh, d0) tri(up, mid, b1, i, w, h, bh, d1)
  dp.join(x, y)

# computeMinSeamEnergies i: setStripStartingAt i, then on from i + bh + 1
@unsafe
def strips(+i: U32, +w: U32, +h: U32, +bh: U32, +nb: U32, d: Dp) -> Dp:
  strips.at((i >= h : U32), i, w, h, bh, nb, d)

@unsafe
def strips.at(done: Bool, +i: U32, +w: U32, +h: U32, +bh: U32, +nb: U32, d: Dp) -> Dp:
  match done:
    case True{}:
      d
    case False{}:
      strips((i + bh + 1 : U32), w, h, bh, nb, tri(False{}, 0, (nb + 1 : U32), (i + 1 : U32), w, h, bh, tri(True{}, 0, nb, i, w, h, bh, d)))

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
def back.d(+n: Nat, +i: U32, +w: U32, s: Array<U32>, m: Array<F32>, x: Min) -> Array<U32>:
  match x:
    case Min{+j2, y}:
      back(n, (i - 1 : U32), j2, w, s, m)

def back.c(+n: Nat, +i: U32, +j: U32, +w: U32, +ma: F32, +mb: F32, s: Array<U32>, r: Array<F32> & F32) -> Array<U32>:
  (m, +mc) = r
  back.d(n, i, w, s, m, min2(Min{j, ma}, min2(Min{(j - 1 : U32), mb}, Min{(j + 1 : U32), mc})))

def back.b(+n: Nat, +i: U32, +j: U32, +w: U32, +ma: F32, s: Array<U32>, r: Array<F32> & F32) -> Array<U32>:
  (m, +mb) = r
  back.c(n, i, j, w, ma, mb, s, m.get(((i - 1) * w : U32), (j + 1 : U32), w, m))

def back.a(+n: Nat, +i: U32, +j: U32, +w: U32, s: Array<U32>, r: Array<F32> & F32) -> Array<U32>:
  (m, +ma) = r
  back.b(n, i, j, w, ma, s, m.get(((i - 1) * w : U32), (j - 1 : U32), w, m))

# computeSeamBackwards: seam[i] = j, then up to the row above
@unsafe
def back(+n: Nat, +i: U32, +j: U32, +w: U32, s: Array<U32>, m: Array<F32>) -> Array<U32>:
  match n:
    case 0n:
      s[i] <- j
    case 1n+p:
      back.a(p, i, j, w, s[i] <- j, m.get(((i - 1) * w : U32), j, w, m))

# Carving
# -------

@unsafe
def carve.px(+n: Nat, +k: U32, +w: U32, s: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Array<U32> & (Array<U32> & Array<U32>):
  (a, +p) = r
  carve.leaf(n, (k + 1 : U32), w, a, s, out[k] <- p)

def carve.seam(+n: Nat, +k: U32, +i: U32, +j: U32, +w: U32, a: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Array<U32> & (Array<U32> & Array<U32>):
  (s, +sr) = r
  carve.px(n, k, w, s, out, a[(i * w + j + Bool.to_u32((j >= sr : U32)) : U32)])

# newElem k: pixel i j, or pixel i (j + 1) from the seam on
@unsafe
def carve.leaf(+n: Nat, +k: U32, +w: U32, a: Array<U32>, s: Array<U32>, out: Array<U32>) -> Array<U32> & (Array<U32> & Array<U32>):
  match n:
    case 0n:
      (a, (s, out))
    case 1n+p:
      +i = (k / (w - 1) : U32)
      carve.seam(p, k, i, (k % (w - 1) : U32), w, a, out, s[i])

def three.join(l: Array<U32> & (Array<U32> & Array<U32>), r: Array<U32> & (Array<U32> & Array<U32>)) -> Array<U32> & (Array<U32> & Array<U32>):
  (a0, p0) = l
  (a1, p1) = r
  (Array.join(U32, a0, a1), join2(~U32, ~U32, p0, p1))

# SeqBasis.tabulate 4000 (0, (w - 1) * h) newElem
@unsafe
def carve(+lo: U32, +n: U32, +w: U32, a: Array<U32>, s: Array<U32>, out: Array<U32>) -> Array<U32> & (Array<U32> & Array<U32>):
  carve.at(U32.is_le(n, 4000), lo, n, w, a, s, out)

@unsafe
def carve.at(small: Bool, +lo: U32, +n: U32, +w: U32, a: Array<U32>, s: Array<U32>, out: Array<U32>) -> Array<U32> & (Array<U32> & Array<U32>):
  match small:
    case True{}:
      carve.leaf(U32.to_nat(n), lo, w, a, s, out)
    case False{}:
      carve.fork(lo, U32.shr(n), n, w, Array.fork(U32, a), Array.fork(U32, s), Array.fork(U32, out))

@unsafe
def carve.fork(+lo: U32, +hf: U32, +n: U32, +w: U32, fa: Array<U32> & Array<U32>, fs: Array<U32> & Array<U32>, fo: Array<U32> & Array<U32>) -> Array<U32> & (Array<U32> & Array<U32>):
  (a0, a1) = fa
  (s0, s1) = fs
  (o0, o1) = fo
  x y = carve(lo, hf, w, a0, s0, o0) carve((lo + hf : U32), (n - hf : U32), w, a1, s1, o1)
  three.join(x, y)

# removeSeams
# -----------

def carved(r: Array<U32> & (Array<U32> & Array<U32>)) -> Array<U32>:
  (a, p) = r
  (s, out) = p
  out

def seam.min(+w: U32, +h: U32, a: Array<U32>, s: Array<U32>, m: Min, d: Dp) -> Array<U32>:
  match m:
    case Min{+j, x}:
      Dp{e, mm} = d
      carved(carve(0, ((w - 1) * h : U32), w, a, back(U32.to_nat((h - 1 : U32)), (h - 1 : U32), j, w, s, mm), Array.new(U32, depth(((w - 1) * h : U32)), 0)))

def seam.dp(+w: U32, +h: U32, a: Array<U32>, f: Dp & Dp) -> Array<U32>:
  (d0, d1) = f
  Dp{e1, m1} = d1
  seam.min(w, h, a, Array.new(U32, depth(h), 0), last(0, (1 + (w - 1) / 1000 : U32), ((h - 1) * w : U32), w, m1), d0)

def seam.en(+w: U32, +h: U32, r: Array<U32> & Array<F32>) -> Array<U32>:
  (a, e) = r
  seam.dp(w, h, a, dp.fork(strips(0, w, h, 40, (1 + (w - 1) / 80 : U32), Dp{e, Array.new(F32, depth((w * h : U32)), 0.0)})))

# carve image (minSeam image), for a w x h image
def seam(+w: U32, +h: U32, a: Array<U32>) -> Array<U32>:
  seam.en(w, h, ens(0, (w * h : U32), w, h, a, Array.new(F32, depth((w * h : U32)), 0.0)))

def seams(+n: Nat, +w: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (a, w)
    case 1n+p:
      seams(p, (w - 1 : U32), h, seam(w, h, a))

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

def report(+s: Nat, +h: U32, r: Array<U32> & U32) -> String:
  (a, +w) = r
  "num-seams " ++ Nat.show(s) ++ "\nblock-width 80\nwidth " ++ U32.show(w) ++ " height " ++ U32.show(h) ++ "\ncheck " ++ U32.show(check.go(U32.to_nat((w * h : U32)), 0, 0, a))

def run(+s: Nat) -> String:
  +w = {2658 : U32}
  +h = {593 : U32}
  report(s, h, seams(s, w, h, img(0, (w * h : U32), Array.new(U32, depth((w * h : U32)), 0))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(100n, List.length(&1, String, args))))
