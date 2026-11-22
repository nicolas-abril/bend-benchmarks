# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/pure-quickhull/
# main.sml, Quickhull.sml, Split.sml and TreeSeq.sml, with MPLLang/mpllib @
# 06b8a55d60's PureSeq (tabulate, map, scan, fromSeq), SeqBasis.reduce and
# Geometry2D.Point.triArea; deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# pure-quickhull: the convex hull of n points, n = 20,000,000 times the number
# of command-line words, by parallel quickhull over PureSeq. The points are
# main.sml's (PureSeq.tabulate randPt, grain 5000): point i is
# (1 + r cos t, 1 + r sin t), r = sqrt(rand(2i)), t = 2 pi rand(2i + 1),
# rand(s) = (hash(s) mod 1000000) / 1000000, uniform in a disc.
#
# The leftmost and rightmost points (SeqBasis.reduce 10000) split the points
# into those above and below the line between them (Split.parSplit of the
# tabulated indices and flags). Each side is hulled in parallel: parHull finds
# the point farthest from its line (SeqBasis.reduce 10000), maps its points to
# flags (outside the left line, outside the right line, or thrown away;
# PureSeq.map, grain 5000), splits them, and recurses on both sides, in
# parallel when they hold more than 2048 points. Split.parSplit: blocks of
# 10000 count their left and right points in parallel (parfor 1), the two
# count arrays are scanned (PureSeq.scan), and the blocks write their points
# in parallel (parfor 1). The hull is a TreeSeq, flattened by
# Tree.toPureSeq (in parallel above 4096, then PureSeq.fromSeq). Prints
# main.sml's lines and a checksum of the hull's point indices in order.
#
# The arrays are shared between the sides of every fork with Base's @unsafe
# Array.fork and Array.join; each side writes only its own slots, and a lane
# that only reads drops its handle.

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

def blocks(+n: U32, +k: U32) -> U32:
  (1 + (U32.max(n, 1) - 1) / k : U32)

def join2(l: Array<U32> & Array<U32>, r: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (la, lb) = l
  (ra, rb) = r
  (Array.join(U32, la, ra), Array.join(U32, lb, rb))

# Points
# ------

type Pts is Type:
  Pts{xs: Array<F32>, ys: Array<F32>}

def pts.split(fx: Array<F32> & Array<F32>, fy: Array<F32> & Array<F32>) -> Pts & Pts:
  (x0, x1) = fx
  (y0, y1) = fy
  (Pts{x0, y0}, Pts{x1, y1})

# two handles to the points
def pts.fork(p: Pts) -> Pts & Pts:
  Pts{xs, ys} = p
  pts.split(Array.fork(F32, xs), Array.fork(F32, ys))

def pts.join(a: Pts, b: Pts) -> Pts:
  Pts{ax, ay} = a
  Pts{bx, by} = b
  Pts{Array.join(F32, ax, bx), Array.join(F32, ay, by)}

# a point, handed back with the points
type At is Type:
  At{p: Pts, x: F32, y: F32}

def at.y(xs: Array<F32>, +x: F32, r: Array<F32> & F32) -> At:
  (ys, +y) = r
  At{Pts{xs, ys}, x, y}

def at.x(+i: U32, ys: Array<F32>, r: Array<F32> & F32) -> At:
  (xs, +x) = r
  at.y(xs, x, Array.get(F32, ys, i))

def at(+i: U32, p: Pts) -> At:
  Pts{xs, ys} = p
  at.x(i, ys, Array.get(F32, xs, i))

# main.sml's randReal and randPt
def rand(+s: U32) -> F32:
  (U32.to_f32((hash(s) % 1000000 : U32)) / U32.to_f32(1000000) : F32)

def pt.x(+r: F32, +t: F32) -> F32:
  (1.0 + r * F32.cos(t) : F32)

def pt.y(+r: F32, +t: F32) -> F32:
  (1.0 + r * F32.sin(t) : F32)

@unsafe
def gen.put(+k: Nat, +i: U32, xs: Array<F32>, ys: Array<F32>, +r: F32, +t: F32) -> Pts:
  gen.leaf(k, (i + 1 : U32), Array.set(F32, xs, i, pt.x(r, t)), Array.set(F32, ys, i, pt.y(r, t)))

@unsafe
def gen.leaf(+k: Nat, +i: U32, xs: Array<F32>, ys: Array<F32>) -> Pts:
  match k:
    case 0n:
      Pts{xs, ys}
    case 1n+p:
      gen.put(p, i, xs, ys, F32.sqrt(rand((2 * i : U32))), (rand((2 * i + 1 : U32)) * 2.0 * F32.pi() : F32))

# PureSeq.tabulate randPt (SeqBasis.tabulate 5000)
@unsafe
def gen(+lo: U32, +k: U32, p: Pts) -> Pts:
  Pts{xs, ys} = p
  gen.at(U32.is_le(k, 5000), lo, k, xs, ys)

@unsafe
def gen.at(small: Bool, +lo: U32, +k: U32, xs: Array<F32>, ys: Array<F32>) -> Pts:
  match small:
    case True{}:
      gen.leaf(U32.to_nat(k), lo, xs, ys)
    case False{}:
      gen.fork(lo, U32.shr(k), k, pts.split(Array.fork(F32, xs), Array.fork(F32, ys)))

@unsafe
def gen.fork(+lo: U32, +h: U32, +k: U32, f: Pts & Pts) -> Pts:
  (p0, p1) = f
  a b = gen(lo, h, p0) gen((lo + h : U32), (k - h : U32), p1)
  pts.join(a, b)

# Geometry2D.Point.triArea (a, b, c) = cross (b - a, c - a)
def tri(+ax: F32, +ay: F32, +bx: F32, +by: F32, +cx: F32, +cy: F32) -> F32:
  ((bx - ax) * (cy - ay) - (by - ay) * (cx - ax) : F32)

# The line through two points rides as one record.
type Line is Data:
  Line{px: F32, py: F32, qx: F32, qy: F32}

def dist(l: Line, +x: F32, +y: F32) -> F32:
  match l:
    case Line{px, py, qx, qy}:
      tri(px, py, qx, qy, x, y)

# The endpoints: SeqBasis.reduce 10000 over (i, i), from (0, 0)
# -------------------------------------------------------------

type Ends is Data:
  Ends{l: U32, lx: F32, r: U32, rx: F32}

def pick(lt: Bool, +a: U32, +ax: F32, +b: U32, +bx: F32) -> U32 & F32:
  match lt:
    case True{}:
      (a, ax)
    case False{}:
      (b, bx)

def ends.mk(m: U32 & F32, n: U32 & F32) -> Ends:
  (l, lx) = m
  (r, rx) = n
  Ends{l, lx, r, rx}

# (if x l1 < x l2 then l1 else l2, if x r1 > x r2 then r1 else r2)
def ends(a: Ends, b: Ends) -> Ends:
  match a b:
    case Ends{+l1, +lx1, +r1, +rx1} Ends{+l2, +lx2, +r2, +rx2}:
      ends.mk(pick((lx1 < lx2 : F32), l1, lx1, l2, lx2), pick((rx1 > rx2 : F32), r1, rx1, r2, rx2))

@unsafe
def ends.put(+k: Nat, +i: U32, acc: Ends, r: Array<F32> & F32) -> Ends:
  (xs, +x) = r
  ends.fold(k, (i + 1 : U32), ends(acc, Ends{i, x, i, x}), xs)

@unsafe
def ends.fold(+k: Nat, +i: U32, acc: Ends, xs: Array<F32>) -> Ends:
  match k:
    case 0n:
      acc
    case 1n+p:
      ends.put(p, i, acc, Array.get(F32, xs, i))

def ends.id(+x0: F32) -> Ends:
  Ends{0, x0, 0, x0}

@unsafe
def ends.red(+i: U32, +j: U32, +n: U32, +x0: F32, xs: Array<F32>) -> Ends:
  ends.at(U32.is_eq((j - i : U32), 1), i, j, n, x0, xs)

@unsafe
def ends.at(one: Bool, +i: U32, +j: U32, +n: U32, +x0: F32, xs: Array<F32>) -> Ends:
  match one:
    case True{}:
      +lo = (i * 10000 : U32)
      ends.fold(U32.to_nat((U32.min((lo + 10000 : U32), n) - lo : U32)), lo, ends.id(x0), xs)
    case False{}:
      ends.fork(i, (i + U32.shr((j - i : U32)) : U32), j, n, x0, Array.fork(F32, xs))

@unsafe
def ends.fork(+i: U32, +mid: U32, +j: U32, +n: U32, +x0: F32, f: Array<F32> & Array<F32>) -> Ends:
  (a0, a1) = f
  a b = ends.red(i, mid, n, x0, a0) ends.red(mid, j, n, x0, a1)
  ends(a, b)

# The farthest point: SeqBasis.reduce 10000 max (~1, -inf)
# --------------------------------------------------------

type Far is Data:
  Far{i: U32, d: F32}

def far.at(gt: Bool, a: Far, b: Far) -> Far:
  match gt:
    case True{}:
      a
    case False{}:
      b

# max ((i, di), (j, dj)) = if di > dj then (i, di) else (j, dj)
def far(a: Far, b: Far) -> Far:
  match a b:
    case Far{+i, +di} Far{+j, +dj}:
      far.at((di > dj : F32), Far{i, di}, Far{j, dj})

@unsafe
def far.pt(+k: Nat, +t: U32, +ln: Line, acc: Far, idxs: Array<U32>, +i: U32, r: At) -> Far:
  At{p, +x, +y} = r
  far.fold(k, (t + 1 : U32), ln, far(acc, Far{i, dist(ln, x, y)}), idxs, p)

def far.idx(+k: Nat, +t: U32, +ln: Line, acc: Far, p: Pts, r: Array<U32> & U32) -> Far:
  (idxs, +i) = r
  far.pt(k, t, ln, acc, idxs, i, at(i, p))

# foldl max acc over idxs[t, t + k)
@unsafe
def far.fold(+k: Nat, +t: U32, +ln: Line, acc: Far, idxs: Array<U32>, p: Pts) -> Far:
  match k:
    case 0n:
      acc
    case 1n+q:
      far.idx(q, t, ln, acc, p, idxs[t])

def far.id() -> Far:
  Far{4294967295, (0.0 - 1.0 / 0.0 : F32)}

@unsafe
def far.red(+i: U32, +j: U32, +n: U32, +ln: Line, idxs: Array<U32>, p: Pts) -> Far:
  far.red.at(U32.is_eq((j - i : U32), 1), i, j, n, ln, idxs, p)

@unsafe
def far.red.at(one: Bool, +i: U32, +j: U32, +n: U32, +ln: Line, idxs: Array<U32>, p: Pts) -> Far:
  match one:
    case True{}:
      +lo = (i * 10000 : U32)
      far.fold(U32.to_nat((U32.min((lo + 10000 : U32), n) - lo : U32)), lo, ln, far.id(), idxs, p)
    case False{}:
      far.fork(i, (i + U32.shr((j - i : U32)) : U32), j, n, ln, Array.fork(U32, idxs), pts.fork(p))

@unsafe
def far.fork(+i: U32, +mid: U32, +j: U32, +n: U32, +ln: Line, fi: Array<U32> & Array<U32>, fp: Pts & Pts) -> Far:
  (i0, i1) = fi
  (p0, p1) = fp
  a b = far.red(i, mid, n, ln, i0, p0) far.red(mid, j, n, ln, i1, p1)
  far(a, b)

# Flags: PureSeq.map flag idxs (SeqBasis.tabulate 5000); 0 Left, 1 Right, 2 Throwaway
# -----------------------------------------------------------------

def word(c: Bool, +a: U32, +b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

def flag.top(+d: F32) -> U32:
  word((d > 0.0 : F32), 0, word((d < 0.0 : F32), 1, 2))

# Quickhull's flag: the top level splits on the sign of the distance to the
# line l r; parHull keeps the points above l mid (left) or above mid r (right).
def flag(top: Bool, +a: Line, +b: Line, +x: F32, +y: F32) -> U32:
  match top:
    case True{}:
      flag.top(dist(a, x, y))
    case False{}:
      word((dist(a, x, y) > 0.0 : F32), 0, word((dist(b, x, y) > 0.0 : F32), 1, 2))

type Fl is Type:
  Fl{idxs: Array<U32>, p: Pts, fl: Array<U32>}

def fl.join(a: Fl, b: Fl) -> Fl:
  Fl{i0, p0, f0} = a
  Fl{i1, p1, f1} = b
  Fl{Array.join(U32, i0, i1), pts.join(p0, p1), Array.join(U32, f0, f1)}

@unsafe
def flags.pt(+k: Nat, +t: U32, +top: Bool, +a: Line, +b: Line, idxs: Array<U32>, fl: Array<U32>, r: At) -> Fl:
  At{p, +x, +y} = r
  flags.leaf(k, (t + 1 : U32), top, a, b, Fl{idxs, p, fl[t] <- flag(top, a, b, x, y)})

def flags.idx(+k: Nat, +t: U32, +top: Bool, +a: Line, +b: Line, p: Pts, fl: Array<U32>, r: Array<U32> & U32) -> Fl:
  (idxs, +i) = r
  flags.pt(k, t, top, a, b, idxs, fl, at(i, p))

@unsafe
def flags.leaf(+k: Nat, +t: U32, +top: Bool, +a: Line, +b: Line, s: Fl) -> Fl:
  match k:
    case 0n:
      s
    case 1n+q:
      Fl{idxs, p, fl} = s
      flags.idx(q, t, top, a, b, p, fl, idxs[t])

@unsafe
def flags(+lo: U32, +k: U32, +top: Bool, +a: Line, +b: Line, s: Fl) -> Fl:
  flags.at(U32.is_le(k, 5000), lo, k, top, a, b, s)

@unsafe
def flags.at(small: Bool, +lo: U32, +k: U32, +top: Bool, +a: Line, +b: Line, s: Fl) -> Fl:
  match small:
    case True{}:
      flags.leaf(U32.to_nat(k), lo, top, a, b, s)
    case False{}:
      Fl{idxs, p, fl} = s
      flags.fork(lo, U32.shr(k), k, top, a, b, Array.fork(U32, idxs), pts.fork(p), Array.fork(U32, fl))

@unsafe
def flags.fork(+lo: U32, +h: U32, +k: U32, +top: Bool, +a: Line, +b: Line, fi: Array<U32> & Array<U32>, fp: Pts & Pts, ff: Array<U32> & Array<U32>) -> Fl:
  (i0, i1) = fi
  (p0, p1) = fp
  (f0, f1) = ff
  x y = flags(lo, h, top, a, b, Fl{i0, p0, f0}) flags((lo + h : U32), (k - h : U32), top, a, b, Fl{i1, p1, f1})
  fl.join(x, y)

# The split: Split.parSplit over blocks of 10000
# ----------------------------------------------

def bend.lo(+b: U32) -> U32:
  (b * 10000 : U32)

def bend.hi(+b: U32, +n: U32) -> U32:
  U32.min(((b + 1) * 10000 : U32), n)

# the counts of a block: left in cl[b], right in cr[b]
type Cnt is Type:
  Cnt{fl: Array<U32>, cl: Array<U32>, cr: Array<U32>}

def cnt.join(a: Cnt, b: Cnt) -> Cnt:
  Cnt{f0, l0, r0} = a
  Cnt{f1, l1, r1} = b
  Cnt{Array.join(U32, f0, f1), Array.join(U32, l0, l1), Array.join(U32, r0, r1)}

@unsafe
def cnt.put(+k: Nat, +t: U32, +b: U32, +l: U32, +r: U32, cl: Array<U32>, cr: Array<U32>, q: Array<U32> & U32) -> Cnt:
  (fl, +f) = q
  cnt.go(k, (t + 1 : U32), b, (l + Bool.to_u32(U32.is_eq(f, 0)) : U32), (r + Bool.to_u32(U32.is_eq(f, 1)) : U32), Cnt{fl, cl, cr})

@unsafe
def cnt.go(+k: Nat, +t: U32, +b: U32, +l: U32, +r: U32, s: Cnt) -> Cnt:
  match k:
    case 0n:
      Cnt{fl, cl, cr} = s
      Cnt{fl, cl[b] <- l, cr[b] <- r}
    case 1n+q:
      Cnt{fl, cl, cr} = s
      cnt.put(q, t, b, l, r, cl, cr, fl[t])

@unsafe
def cnt(+i: U32, +j: U32, +n: U32, s: Cnt) -> Cnt:
  cnt.at(U32.is_eq((j - i : U32), 1), i, j, n, s)

@unsafe
def cnt.at(one: Bool, +i: U32, +j: U32, +n: U32, s: Cnt) -> Cnt:
  match one:
    case True{}:
      cnt.go(U32.to_nat((bend.hi(i, n) - bend.lo(i) : U32)), bend.lo(i), i, 0, 0, s)
    case False{}:
      Cnt{fl, cl, cr} = s
      cnt.fork(i, (i + U32.shr((j - i : U32)) : U32), j, n, Array.fork(U32, fl), Array.fork(U32, cl), Array.fork(U32, cr))

@unsafe
def cnt.fork(+i: U32, +mid: U32, +j: U32, +n: U32, ff: Array<U32> & Array<U32>, fl: Array<U32> & Array<U32>, fr: Array<U32> & Array<U32>) -> Cnt:
  (f0, f1) = ff
  (l0, l1) = fl
  (r0, r1) = fr
  a b = cnt(i, mid, n, Cnt{f0, l0, r0}) cnt(mid, j, n, Cnt{f1, l1, r1})
  cnt.join(a, b)

# the exclusive scan of a block count array, in place; hands back the total
@unsafe
def scan.put(+k: Nat, +j: U32, +s: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (c, +x) = r
  scan(k, (j + 1 : U32), (s + x : U32), c[j] <- s)

@unsafe
def scan(+k: Nat, +j: U32, +s: U32, c: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (c, s)
    case 1n+q:
      scan.put(q, j, s, c[j])

# the writes of a block: its left points from ol, its right points from or
type Wr is Type:
  Wr{idxs: Array<U32>, fl: Array<U32>, ol: Array<U32>, or: Array<U32>, left: Array<U32>, right: Array<U32>}

def wr.join(a: Wr, b: Wr) -> Wr:
  Wr{a0, b0, c0, d0, e0, f0} = a
  Wr{a1, b1, c1, d1, e1, f1} = b
  Wr{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1), Array.join(U32, e0, e1), Array.join(U32, f0, f1)}

@unsafe
def wr.pick(+f: U32, +k: Nat, +t: U32, +l: U32, +r: U32, +i: U32, idxs: Array<U32>, fl: Array<U32>, ol: Array<U32>, or: Array<U32>, left: Array<U32>, right: Array<U32>) -> Wr:
  wr.pick.at(U32.is_eq(f, 0), U32.is_eq(f, 1), k, t, l, r, i, idxs, fl, ol, or, left, right)

@unsafe
def wr.pick.at(isl: Bool, isr: Bool, +k: Nat, +t: U32, +l: U32, +r: U32, +i: U32, idxs: Array<U32>, fl: Array<U32>, ol: Array<U32>, or: Array<U32>, left: Array<U32>, right: Array<U32>) -> Wr:
  match isl isr:
    case True{} _:
      wr.go(k, (t + 1 : U32), (l + 1 : U32), r, Wr{idxs, fl, ol, or, left[l] <- i, right})
    case False{} True{}:
      wr.go(k, (t + 1 : U32), l, (r + 1 : U32), Wr{idxs, fl, ol, or, left, right[r] <- i})
    case False{} False{}:
      wr.go(k, (t + 1 : U32), l, r, Wr{idxs, fl, ol, or, left, right})

@unsafe
def wr.idx(+f: U32, +k: Nat, +t: U32, +l: U32, +r: U32, fl: Array<U32>, ol: Array<U32>, or: Array<U32>, left: Array<U32>, right: Array<U32>, q: Array<U32> & U32) -> Wr:
  (idxs, +i) = q
  wr.pick(f, k, t, l, r, i, idxs, fl, ol, or, left, right)

@unsafe
def wr.fl(+k: Nat, +t: U32, +l: U32, +r: U32, idxs: Array<U32>, ol: Array<U32>, or: Array<U32>, left: Array<U32>, right: Array<U32>, q: Array<U32> & U32) -> Wr:
  (fl, +f) = q
  wr.idx(f, k, t, l, r, fl, ol, or, left, right, idxs[t])

# l and r: where this block's next left and right points go
@unsafe
def wr.go(+k: Nat, +t: U32, +l: U32, +r: U32, s: Wr) -> Wr:
  match k:
    case 0n:
      s
    case 1n+q:
      Wr{idxs, fl, ol, or, left, right} = s
      wr.fl(q, t, l, r, idxs, ol, or, left, right, fl[t])

def wr.r(+b: U32, +n: U32, +l: U32, idxs: Array<U32>, fl: Array<U32>, ol: Array<U32>, left: Array<U32>, right: Array<U32>, q: Array<U32> & U32) -> Wr:
  (or, +r) = q
  wr.go(U32.to_nat((bend.hi(b, n) - bend.lo(b) : U32)), bend.lo(b), l, r, Wr{idxs, fl, ol, or, left, right})

def wr.l(+b: U32, +n: U32, idxs: Array<U32>, fl: Array<U32>, or: Array<U32>, left: Array<U32>, right: Array<U32>, q: Array<U32> & U32) -> Wr:
  (ol, +l) = q
  wr.r(b, n, l, idxs, fl, ol, left, right, or[b])

@unsafe
def wr(+i: U32, +j: U32, +n: U32, s: Wr) -> Wr:
  wr.at(U32.is_eq((j - i : U32), 1), i, j, n, s)

@unsafe
def wr.at(one: Bool, +i: U32, +j: U32, +n: U32, s: Wr) -> Wr:
  match one:
    case True{}:
      Wr{idxs, fl, ol, or, left, right} = s
      wr.l(i, n, idxs, fl, or, left, right, ol[i])
    case False{}:
      Wr{idxs, fl, ol, or, left, right} = s
      wr.fork(i, (i + U32.shr((j - i : U32)) : U32), j, n, Array.fork(U32, idxs), Array.fork(U32, fl), Array.fork(U32, ol), Array.fork(U32, or), Array.fork(U32, left), Array.fork(U32, right))

@unsafe
def wr.fork(+i: U32, +mid: U32, +j: U32, +n: U32, fa: Array<U32> & Array<U32>, fb: Array<U32> & Array<U32>, fc: Array<U32> & Array<U32>, fd: Array<U32> & Array<U32>, fe: Array<U32> & Array<U32>, ff: Array<U32> & Array<U32>) -> Wr:
  (a0, a1) = fa
  (b0, b1) = fb
  (c0, c1) = fc
  (d0, d1) = fd
  (e0, e1) = fe
  (f0, f1) = ff
  x y = wr(i, mid, n, Wr{a0, b0, c0, d0, e0, f0}) wr(mid, j, n, Wr{a1, b1, c1, d1, e1, f1})
  wr.join(x, y)

# the two sides of a split, with their sizes
type Sides is Type:
  Sides{left: Array<U32>, nl: U32, right: Array<U32>, nr: U32}

def split.fin(+tl: U32, +tr: U32, w: Wr) -> Sides:
  Wr{idxs, fl, ol, or, left, right} = w
  Sides{left, tl, right, tr}

def split.tr(+n: U32, +nb: U32, idxs: Array<U32>, fl: Array<U32>, +tl: U32, ol: Array<U32>, q: Array<U32> & U32) -> Sides:
  (or, +tr) = q
  split.fin(tl, tr, wr(0, nb, n, Wr{idxs, fl, ol, or, Array.new(U32, depth(tl), 0), Array.new(U32, depth(tr), 0)}))

def split.tl(+n: U32, +nb: U32, idxs: Array<U32>, fl: Array<U32>, cr: Array<U32>, q: Array<U32> & U32) -> Sides:
  (ol, +tl) = q
  split.tr(n, nb, idxs, fl, tl, ol, scan(U32.to_nat(nb), 0, 0, cr))

def split.cnt(+n: U32, +nb: U32, idxs: Array<U32>, c: Cnt) -> Sides:
  Cnt{fl, cl, cr} = c
  split.tl(n, nb, idxs, fl, cr, scan(U32.to_nat(nb), 0, 0, cl))

# Split.parSplit idxs flags: the left and the right points, in order
def split(+n: U32, f: Fl) -> Pts & Sides:
  Fl{idxs, p, fl} = f
  +nb = blocks(n, 10000)
  (p, split.cnt(n, nb, idxs, cnt(0, nb, n, Cnt{fl, Array.new(U32, depth(nb), 0), Array.new(U32, depth(nb), 0)})))

# The hull
# --------

type Tree is Data:
  Leaf{}
  Elem{i: U32}
  Node{n: U32, l: Tree, r: Tree}

def size(t: Tree) -> U32:
  match t:
    case Leaf{}:
      0
    case Elem{i}:
      1
    case Node{+n, l, r}:
      n

def append(+a: Tree, +b: Tree) -> Tree:
  Node{(size(a) + size(b) : U32), a, b}

def flat.one(r: Array<U32> & U32) -> Tree:
  (idxs, +i) = r
  Elem{i}

# Tree.fromPureSeq idxs, for fewer than 2 points
def flat(zero: Bool, idxs: Array<U32>) -> Tree:
  match zero:
    case True{}:
      Leaf{}
    case False{}:
      flat.one(idxs[0])

def hull.join(+mid: U32, a: Tree, b: Tree) -> Tree:
  append(a, append(Elem{mid}, b))

@unsafe
def hull.seq(+l: U32, +mid: U32, +r: U32, s: Sides, f: Pts & Pts) -> Tree:
  Sides{left, +nl, right, +nr} = s
  (p0, p1) = f
  hull.join(mid, hull(left, nl, l, mid, p0), hull(right, nr, mid, r, p1))

@unsafe
def hull.par(+l: U32, +mid: U32, +r: U32, s: Sides, f: Pts & Pts) -> Tree:
  Sides{left, +nl, right, +nr} = s
  (p0, p1) = f
  a b = hull(left, nl, l, mid, p0) hull(right, nr, mid, r, p1)
  hull.join(mid, a, b)

@unsafe
def hull.sides(+l: U32, +mid: U32, +r: U32, q: Pts & Sides) -> Tree:
  (p, s) = q
  Sides{left, +nl, right, +nr} = s
  hull.go((nl + nr <= 2048 : U32), l, mid, r, Sides{left, nl, right, nr}, pts.fork(p))

@unsafe
def hull.go(small: Bool, +l: U32, +mid: U32, +r: U32, s: Sides, f: Pts & Pts) -> Tree:
  match small:
    case True{}:
      hull.seq(l, mid, r, s, f)
    case False{}:
      hull.par(l, mid, r, s, f)

def line(+px: F32, +py: F32, +qx: F32, +qy: F32) -> Line:
  Line{px, py, qx, qy}

@unsafe
def hull.midp(+n: U32, +l: U32, +mid: U32, +r: U32, +lp: Line, idxs: Array<U32>, fl: Array<U32>, q: At) -> Tree:
  match lp:
    case Line{+lx, +ly, +rx, +ry}:
      At{p, +mx, +my} = q
      hull.sides(l, mid, r, split(n, flags(0, n, False{}, line(lx, ly, mx, my), line(mx, my, rx, ry), Fl{idxs, p, fl})))

@unsafe
def hull.far(+n: U32, +l: U32, +r: U32, +lp: Line, idxs: Array<U32>, m: Far, f: Pts & Pts) -> Tree:
  match m:
    case Far{+mid, d}:
      (p0, p1) = f
      hull.midp(n, l, mid, r, lp, idxs, Array.new(U32, depth(n), 0), at(mid, p0))

@unsafe
def hull.reduce(+n: U32, +l: U32, +r: U32, +lp: Line, fi: Array<U32> & Array<U32>, f: Pts & Pts) -> Tree:
  (i0, i1) = fi
  (p0, p1) = f
  hull.far(n, l, r, lp, i0, far.red(0, blocks(n, 10000), n, lp, i1, p1), pts.fork(p0))

@unsafe
def hull.rp(+n: U32, +l: U32, +r: U32, +lx: F32, +ly: F32, idxs: Array<U32>, q: At) -> Tree:
  At{p, +rx, +ry} = q
  hull.reduce(n, l, r, line(lx, ly, rx, ry), Array.fork(U32, idxs), pts.fork(p))

@unsafe
def hull.lp(+n: U32, +l: U32, +r: U32, idxs: Array<U32>, q: At) -> Tree:
  At{p, +lx, +ly} = q
  hull.rp(n, l, r, lx, ly, idxs, at(r, p))

@unsafe
def hull.big(big: Bool, idxs: Array<U32>, +n: U32, +l: U32, +r: U32, p: Pts) -> Tree:
  match big:
    case False{}:
      flat(U32.is_zero(n), idxs)
    case True{}:
      hull.lp(n, l, r, idxs, at(l, p))

# parHull idxs l r: the hull of the n points idxs, outside the line l r, from l to r
@unsafe
def hull(idxs: Array<U32>, +n: U32, +l: U32, +r: U32, p: Pts) -> Tree:
  hull.big((n >= 2 : U32), idxs, n, l, r, p)

# Tree.toPureSeq
# --------------

@unsafe
def put.node(+o: U32, +l: Tree, r: Tree, f: Array<U32> & Array<U32>) -> Array<U32>:
  (a0, a1) = f
  +nl = size(l)
  x y = put(o, l, a0) put((o + nl : U32), r, a1)
  Array.join(U32, x, y)

@unsafe
def put.seq(+o: U32, +l: Tree, r: Tree, a: Array<U32>) -> Array<U32>:
  +nl = size(l)
  put((o + nl : U32), r, put(o, l, a))

@unsafe
def put.at(big: Bool, +o: U32, l: Tree, r: Tree, a: Array<U32>) -> Array<U32>:
  match big:
    case True{}:
      put.node(o, l, r, Array.fork(U32, a))
    case False{}:
      put.seq(o, l, r, a)

@unsafe
def put(+o: U32, t: Tree, a: Array<U32>) -> Array<U32>:
  match t:
    case Leaf{}:
      a
    case Elem{+i}:
      a[o] <- i
    case Node{+n, l, r}:
      put.at((n > 4096 : U32), o, l, r, a)

# Driver
# ------

def check.go(+k: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> U32:
  match k:
    case 0n:
      (a, +x) = r
      (h * 31 + x : U32)
    case 1n+p:
      (a, +x) = r
      check.go(p, (i + 1 : U32), (h * 31 + x : U32), a[(i + 1 : U32)])

def report(+m: U32, a: Array<U32>) -> String:
  "hull size " ++ U32.show(m) ++ "\nuse -outfile XXX to see result\ncheck " ++ U32.show(check.go(U32.to_nat((m - 1 : U32)), 0, 0, a[0]))

@unsafe
def cp.loop(+k: Nat, +i: U32, s: Array<U32>, d: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      d
    case 1n+p:
      cp.put(p, i, d, s[i])

def cp.put(+k: Nat, +i: U32, d: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  (s, +x) = r
  cp.loop(k, (i + 1 : U32), s, d[i] <- x)

# PureSeq.fromSeq (the flattened hull): SeqBasis.tabulate 5000 of a copy
@unsafe
def fs(+lo: U32, +k: U32, s: Array<U32>, d: Array<U32>) -> Array<U32>:
  fs.at(U32.is_le(k, 5000), lo, k, s, d)

@unsafe
def fs.at(small: Bool, +lo: U32, +k: U32, s: Array<U32>, d: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      cp.loop(U32.to_nat(k), lo, s, d)
    case False{}:
      fs.fork(lo, U32.shr(k), k, Array.fork(U32, s), Array.fork(U32, d))

@unsafe
def fs.fork(+lo: U32, +h: U32, +k: U32, fa: Array<U32> & Array<U32>, fd: Array<U32> & Array<U32>) -> Array<U32>:
  (s0, s1) = fa
  (d0, d1) = fd
  x y = fs(lo, h, s0, d0) fs((lo + h : U32), (k - h : U32), s1, d1)
  Array.join(U32, x, y)

# Tree.toPureSeq
@unsafe
def result(+t: Tree) -> String:
  +m = size(t)
  report(m, fs(0, m, put(0, t, Array.new(U32, depth(m), 0)), Array.new(U32, depth(m), 0)))

@unsafe
def top.hulls(+l: U32, +r: U32, q: Pts & Sides) -> String:
  (p, s) = q
  Sides{above, +na, below, +nb} = s
  top.par(l, r, above, na, below, nb, pts.fork(p))

@unsafe
def top.par(+l: U32, +r: U32, above: Array<U32>, +na: U32, below: Array<U32>, +nb: U32, f: Pts & Pts) -> String:
  (p0, p1) = f
  a b = hull(above, na, l, r, p0) hull(below, nb, r, l, p1)
  result(append(append(Elem{l}, a), append(Elem{r}, b)))

def iota.leaf(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      iota.leaf(p, (i + 1 : U32), a[i] <- i)

# PureSeq.tabulate (fn i => i) n
@unsafe
def iota(+lo: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  iota.at(U32.is_le(k, 5000), lo, k, a)

@unsafe
def iota.at(small: Bool, +lo: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      iota.leaf(U32.to_nat(k), lo, a)
    case False{}:
      iota.fork(lo, U32.shr(k), k, Array.fork(U32, a))

@unsafe
def iota.fork(+lo: U32, +h: U32, +k: U32, f: Array<U32> & Array<U32>) -> Array<U32>:
  (a0, a1) = f
  x y = iota(lo, h, a0) iota((lo + h : U32), (k - h : U32), a1)
  Array.join(U32, x, y)

@unsafe
def top.rp(+n: U32, +l: U32, +r: U32, +lx: F32, +ly: F32, q: At) -> String:
  At{p, +rx, +ry} = q
  +ln = line(lx, ly, rx, ry)
  top.hulls(l, r, split(n, flags(0, n, True{}, ln, ln, Fl{iota(0, n, Array.new(U32, depth(n), 0)), p, Array.new(U32, depth(n), 0)})))

@unsafe
def top.lp(+n: U32, +l: U32, +r: U32, q: At) -> String:
  At{p, +lx, +ly} = q
  top.rp(n, l, r, lx, ly, at(r, p))

@unsafe
def top.ends(+n: U32, p: Pts, e: Ends) -> String:
  match e:
    case Ends{+l, lx, +r, rx}:
      top.lp(n, l, r, at(l, p))

@unsafe
def top.x0(+n: U32, ys: Array<F32>, f: Array<F32> & Array<F32>) -> String:
  (x0, x1) = f
  top.x0.go(n, ys, x0, Array.get(F32, x1, 0))

@unsafe
def top.x0.go(+n: U32, ys: Array<F32>, xs: Array<F32>, r: Array<F32> & F32) -> String:
  (x1, +v) = r
  top.ends(n, Pts{xs, ys}, ends.red(0, blocks(n, 10000), n, v, x1))

# Quickhull.hull
@unsafe
def hull.top(+n: U32, p: Pts) -> String:
  Pts{xs, ys} = p
  top.x0(n, ys, Array.fork(F32, xs))

@unsafe
def run(+n: U32) -> String:
  "input size " ++ U32.show(n) ++ "\n" ++ hull.top(n, gen(0, n, Pts{Array.new(F32, depth(n), 0.0), Array.new(F32, depth(n), 0.0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(20000000n, List.length(&1, String, args)))))
