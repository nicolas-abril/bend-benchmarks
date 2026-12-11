# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/nearest-nbrs/
# main.sml, with MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/
# NearestNeighbors.sml, CountingSort.sml and Geometry2D.sml; deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# nearest-nbrs: the nearest neighbour of each of n points, n = 2,000,000 times
# the number of command-line words, through a quadtree. Point i is
# (rand(2i), rand(2i + 1)), rand(s) = (hash(15210 + s) mod 10^6) / 10^6.
#
# makeTree: the bounding box (two parallel reduces), then makeTreeBounded: a
# square holding at most 50 points is a leaf; a bigger one counting-sorts its
# points by quadrant (CountingSort.sort: in parallel blocks above 8192 points)
# and builds its four quadrants, in parallel above 100 points.
# allNearestNeighbors: the tree's points are flattened in tree order (in
# parallel above 10000), and a parallel for (grain 1000) over them searches the
# tree for each point's nearest other point: a subtree whose box is farther
# than the best so far is skipped, and a node searches the quadrant holding
# the point first. Prints Util.summarizeArraySlice 12 of the neighbours, as
# main.sml does, and a checksum of all of them.
#
# The arrays are shared between the sides of every fork with Base's @unsafe
# Array.fork and Array.join; each side writes only its own slots, and a lane
# that only reads drops its handle. The tree is Data, shared by every lane.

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

# Real.min, Real.max
def fmin(+a: F32, +b: F32) -> F32:
  fpick((a < b : F32), a, b)

def fmax(+a: F32, +b: F32) -> F32:
  fpick((a > b : F32), a, b)

# Points
# ------

type Pts is Type:
  Pts{xs: Array<F32>, ys: Array<F32>}

def pts.split(fx: Array<F32> & Array<F32>, fy: Array<F32> & Array<F32>) -> Pts & Pts:
  (x0, x1) = fx
  (y0, y1) = fy
  (Pts{x0, y0}, Pts{x1, y1})

def pts.fork(p: Pts) -> Pts & Pts:
  Pts{xs, ys} = p
  pts.split(Array.fork(F32, xs), Array.fork(F32, ys))

def pts.join(a: Pts, b: Pts) -> Pts:
  Pts{ax, ay} = a
  Pts{bx, by} = b
  Pts{Array.join(F32, ax, bx), Array.join(F32, ay, by)}

type At is Type:
  At{p: Pts, x: F32, y: F32}

def at.y(xs: Array<F32>, +x: F32, r: Array<F32> & F32) -> At:
  (ys, +y) = r
  At{Pts{xs, ys}, x, y}

def at.x(+i: U32, ys: Array<F32>, r: Array<F32> & F32) -> At:
  (xs, +x) = r
  at.y(xs, x, Array.get(F32, ys, i))

# point i, handed back with the points
def at(+i: U32, p: Pts) -> At:
  Pts{xs, ys} = p
  at.x(i, ys, Array.get(F32, xs, i))

# main.sml's genReal
def rand(+s: U32) -> F32:
  (U32.to_f32((hash((15210 + s : U32)) % 1000000 : U32)) / 1000000.0 : F32)

def gen.leaf(+k: Nat, +i: U32, p: Pts) -> Pts:
  match k:
    case 0n:
      p
    case 1n+q:
      Pts{xs, ys} = p
      gen.leaf(q, (i + 1 : U32), Pts{Array.set(F32, xs, i, rand((2 * i : U32))), Array.set(F32, ys, i, rand((2 * i + 1 : U32)))})

# Seq.tabulate genPoint n (SeqBasis.tabulate 5000)
@unsafe
def gen(+lo: U32, +k: U32, p: Pts) -> Pts:
  gen.at(U32.is_le(k, 5000), lo, k, p)

@unsafe
def gen.at(small: Bool, +lo: U32, +k: U32, p: Pts) -> Pts:
  match small:
    case True{}:
      gen.leaf(U32.to_nat(k), lo, p)
    case False{}:
      gen.fork(lo, U32.shr(k), k, pts.fork(p))

@unsafe
def gen.fork(+lo: U32, +h: U32, +k: U32, f: Pts & Pts) -> Pts:
  (p0, p1) = f
  a b = gen(lo, h, p0) gen((lo + h : U32), (k - h : U32), p1)
  pts.join(a, b)

# The bounding box: NearestNeighbors.reduce 10000, from (+inf, +inf) and (-inf, -inf)
# ----------------------------------------------------------------------------------

type Pt is Data:
  Pt{x: F32, y: F32}

def pt.min(a: Pt, b: Pt) -> Pt:
  match a b:
    case Pt{+x1, +y1} Pt{+x2, +y2}:
      Pt{fmin(x1, x2), fmin(y1, y2)}

def pt.max(a: Pt, b: Pt) -> Pt:
  match a b:
    case Pt{+x1, +y1} Pt{+x2, +y2}:
      Pt{fmax(x1, x2), fmax(y1, y2)}

def pt.op(hi: Bool, a: Pt, b: Pt) -> Pt:
  match hi:
    case True{}:
      pt.max(a, b)
    case False{}:
      pt.min(a, b)

@unsafe
def box.pt(+k: Nat, +i: U32, +hi: Bool, acc: Pt, r: At) -> Pt:
  At{p, +x, +y} = r
  box.loop(k, (i + 1 : U32), hi, pt.op(hi, acc, Pt{x, y}), p)

@unsafe
def box.loop(+k: Nat, +i: U32, +hi: Bool, acc: Pt, p: Pts) -> Pt:
  match k:
    case 0n:
      acc
    case 1n+q:
      box.pt(q, i, hi, acc, at(i, p))

def box.id(hi: Bool) -> Pt:
  match hi:
    case True{}:
      Pt{(0.0 - 1.0 / 0.0 : F32), (0.0 - 1.0 / 0.0 : F32)}
    case False{}:
      Pt{(1.0 / 0.0 : F32), (1.0 / 0.0 : F32)}

@unsafe
def box(+lo: U32, +hi: U32, +up: Bool, p: Pts) -> Pt:
  box.at(((hi - lo : U32) <= 10000 : U32), lo, hi, up, p)

@unsafe
def box.at(small: Bool, +lo: U32, +hi: U32, +up: Bool, p: Pts) -> Pt:
  match small:
    case True{}:
      box.loop(U32.to_nat((hi - lo : U32)), lo, up, box.id(up), p)
    case False{}:
      box.fork(lo, (lo + U32.shr((hi - lo : U32)) : U32), hi, up, pts.fork(p))

@unsafe
def box.fork(+lo: U32, +mid: U32, +hi: U32, +up: Bool, f: Pts & Pts) -> Pt:
  (p0, p1) = f
  a b = box(lo, mid, up, p0) box(mid, hi, up, p1)
  pt.op(up, a, b)

# The tree
# --------

type Tree is Data:
  Leaf{ax: F32, ay: F32, w: F32, n: U32, at: U32}
  Node{ax: F32, ay: F32, w: F32, n: U32, a: Tree, b: Tree, c: Tree, d: Tree}

# The points a tree is over, and its leaves' vertices: leaf Leaf{.., n, at}'s
# vertices are vs[at, at + n) (MaPLe's `vertices : int seq`, a slice)
type Qt is Type:
  Qt{p: Pts, vs: Array<U32>}

def qt.split(fp: Pts & Pts, fv: Array<U32> & Array<U32>) -> Qt & Qt:
  (p0, p1) = fp
  (v0, v1) = fv
  (Qt{p0, v0}, Qt{p1, v1})

def qt.fork(q: Qt) -> Qt & Qt:
  Qt{p, vs} = q
  qt.split(pts.fork(p), Array.fork(U32, vs))

def qt.join(a: Qt, b: Qt) -> Qt:
  Qt{p0, v0} = a
  Qt{p1, v1} = b
  Qt{pts.join(p0, p1), Array.join(U32, v0, v1)}

def count(t: Tree) -> U32:
  match t:
    case Leaf{ax, ay, w, +n, at}:
      n
    case Node{ax, ay, w, +n, a, b, c, d}:
      n

# Geometry2D.quadrant (cx, cy) (x, y)
def quadrant(+cx: F32, +cy: F32, +x: F32, +y: F32) -> U32:
  wpick((y < cy : F32), wpick((x < cx : F32), 2, 3), wpick((x < cx : F32), 1, 0))

# CountingSort.sort idx (quadrant of each point) 4: a stable sort by quadrant.
# The slice idx[lo, lo + n) is cut into nb blocks of bs; the blocks count
# their quadrants in parallel into cs[q * nb + b], an exclusive scan of cs gives
# each (quadrant, block) its place, and the blocks write their indices in
# parallel into out. With one block it is CountingSort.seqSort.

type Srt is Type:
  Srt{p: Pts, idx: Array<U32>, cs: Array<U32>}

def srt.join(a: Srt, b: Srt) -> Srt:
  Srt{p0, i0, c0} = a
  Srt{p1, i1, c1} = b
  Srt{pts.join(p0, p1), Array.join(U32, i0, i1), Array.join(U32, c0, c1)}

def srt.split(fp: Pts & Pts, fi: Array<U32> & Array<U32>, fc: Array<U32> & Array<U32>) -> Srt & Srt:
  (p0, p1) = fp
  (i0, i1) = fi
  (c0, c1) = fc
  (Srt{p0, i0, c0}, Srt{p1, i1, c1})

def srt.fork(s: Srt) -> Srt & Srt:
  Srt{p, idx, cs} = s
  srt.split(pts.fork(p), Array.fork(U32, idx), Array.fork(U32, cs))

# the counts of one block, then written at cs[q * nb + b]
type C4 is Data:
  C4{c0: U32, c1: U32, c2: U32, c3: U32}

def c4.inc(+q: U32, c: C4) -> C4:
  match c:
    case C4{a, b, d, e}:
      C4{(a + Bool.to_u32(U32.is_eq(q, 0)) : U32), (b + Bool.to_u32(U32.is_eq(q, 1)) : U32), (d + Bool.to_u32(U32.is_eq(q, 2)) : U32), (e + Bool.to_u32(U32.is_eq(q, 3)) : U32)}

def c4.get(+q: U32, c: C4) -> U32:
  match c:
    case C4{a, b, d, e}:
      wpick(U32.is_lt(q, 2), wpick(U32.is_zero(q), a, b), wpick(U32.is_eq(q, 2), d, e))

type Cr is Type:
  Cr{p: Pts, idx: Array<U32>, c: C4}

@unsafe
def cnt.put(+k: Nat, +t: U32, +cx: F32, +cy: F32, idx: Array<U32>, c: C4, r: At) -> Cr:
  At{p, +x, +y} = r
  cnt.loop(k, (t + 1 : U32), cx, cy, idx, c4.inc(quadrant(cx, cy, x, y), c), p)

def cnt.idx(+k: Nat, +t: U32, +cx: F32, +cy: F32, c: C4, p: Pts, r: Array<U32> & U32) -> Cr:
  (idx, +i) = r
  cnt.put(k, t, cx, cy, idx, c, at(i, p))

@unsafe
def cnt.loop(+k: Nat, +t: U32, +cx: F32, +cy: F32, idx: Array<U32>, c: C4, p: Pts) -> Cr:
  match k:
    case 0n:
      Cr{p, idx, c}
    case 1n+q:
      cnt.idx(q, t, cx, cy, c, p, idx[t])

def cnt.fin(+b: U32, +nb: U32, cs: Array<U32>, r: Cr) -> Srt:
  Cr{p, idx, c} = r
  match c:
    case C4{c0, c1, c2, c3}:
      Srt{p, idx, (((cs[b] <- c0)[(nb + b : U32)] <- c1)[(2 * nb + b : U32)] <- c2)[(3 * nb + b : U32)] <- c3}

def block.lo(+lo: U32, +n: U32, +bs: U32, +b: U32) -> U32:
  (lo + U32.min((b * bs : U32), n) : U32)

def block.len(+n: U32, +bs: U32, +b: U32) -> U32:
  (U32.min(((b + 1) * bs : U32), n) - U32.min((b * bs : U32), n) : U32)

def cnt.block(+lo: U32, +n: U32, +bs: U32, +nb: U32, +b: U32, +cx: F32, +cy: F32, s: Srt) -> Srt:
  Srt{p, idx, cs} = s
  cnt.fin(b, nb, cs, cnt.loop(U32.to_nat(block.len(n, bs, b)), block.lo(lo, n, bs, b), cx, cy, idx, C4{0, 0, 0, 0}, p))

# parfor 1 (i, j) over the blocks
@unsafe
def cnt(+i: U32, +j: U32, +lo: U32, +n: U32, +bs: U32, +nb: U32, +cx: F32, +cy: F32, s: Srt) -> Srt:
  cnt.at(U32.is_eq((j - i : U32), 1), i, j, lo, n, bs, nb, cx, cy, s)

@unsafe
def cnt.at(one: Bool, +i: U32, +j: U32, +lo: U32, +n: U32, +bs: U32, +nb: U32, +cx: F32, +cy: F32, s: Srt) -> Srt:
  match one:
    case True{}:
      cnt.block(lo, n, bs, nb, i, cx, cy, s)
    case False{}:
      cnt.fork(i, (i + U32.shr((j - i : U32)) : U32), j, lo, n, bs, nb, cx, cy, srt.fork(s))

@unsafe
def cnt.fork(+i: U32, +mid: U32, +j: U32, +lo: U32, +n: U32, +bs: U32, +nb: U32, +cx: F32, +cy: F32, f: Srt & Srt) -> Srt:
  (s0, s1) = f
  a b = cnt(i, mid, lo, n, bs, nb, cx, cy, s0) cnt(mid, j, lo, n, bs, nb, cx, cy, s1)
  srt.join(a, b)

# the exclusive scan of cs, in place
@unsafe
def scan.put(+k: Nat, +j: U32, +s: U32, r: Array<U32> & U32) -> Array<U32>:
  (c, +x) = r
  scan(k, (j + 1 : U32), (s + x : U32), c[j] <- s)

@unsafe
def scan(+k: Nat, +j: U32, +s: U32, c: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      c
    case 1n+q:
      scan.put(q, j, s, c[j])

# the writes of a block: quadrant q's next index goes to out[o.q]
type Wr is Type:
  Wr{p: Pts, idx: Array<U32>, out: Array<U32>}

def wr.join(a: Wr, b: Wr) -> Wr:
  Wr{p0, i0, o0} = a
  Wr{p1, i1, o1} = b
  Wr{pts.join(p0, p1), Array.join(U32, i0, i1), Array.join(U32, o0, o1)}

@unsafe
def wr.put(+k: Nat, +t: U32, +cx: F32, +cy: F32, +i: U32, idx: Array<U32>, out: Array<U32>, +o: C4, r: At) -> Wr:
  At{p, +x, +y} = r
  +q = quadrant(cx, cy, x, y)
  +at = c4.get(q, o)
  wr.loop(k, (t + 1 : U32), cx, cy, c4.inc(q, o), Wr{p, idx, out[at] <- i})

def wr.idx(+k: Nat, +t: U32, +cx: F32, +cy: F32, out: Array<U32>, o: C4, p: Pts, r: Array<U32> & U32) -> Wr:
  (idx, +i) = r
  wr.put(k, t, cx, cy, i, idx, out, o, at(i, p))

@unsafe
def wr.loop(+k: Nat, +t: U32, +cx: F32, +cy: F32, o: C4, w: Wr) -> Wr:
  match k:
    case 0n:
      w
    case 1n+q:
      Wr{p, idx, out} = w
      wr.idx(q, t, cx, cy, out, o, p, idx[t])

def wr.o3(+lo: U32, +n: U32, +bs: U32, +b: U32, +cx: F32, +cy: F32, +o0: U32, +o1: U32, +o2: U32, p: Pts, idx: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Wr & Array<U32>:
  (offs, +o3) = r
  (wr.loop(U32.to_nat(block.len(n, bs, b)), block.lo(lo, n, bs, b), cx, cy, C4{o0, o1, o2, o3}, Wr{p, idx, out}), offs)

def wr.o2(+lo: U32, +n: U32, +bs: U32, +nb: U32, +b: U32, +cx: F32, +cy: F32, +o0: U32, +o1: U32, p: Pts, idx: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Wr & Array<U32>:
  (offs, +o2) = r
  wr.o3(lo, n, bs, b, cx, cy, o0, o1, o2, p, idx, out, offs[(3 * nb + b : U32)])

def wr.o1(+lo: U32, +n: U32, +bs: U32, +nb: U32, +b: U32, +cx: F32, +cy: F32, +o0: U32, p: Pts, idx: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Wr & Array<U32>:
  (offs, +o1) = r
  wr.o2(lo, n, bs, nb, b, cx, cy, o0, o1, p, idx, out, offs[(2 * nb + b : U32)])

def wr.o0(+lo: U32, +n: U32, +bs: U32, +nb: U32, +b: U32, +cx: F32, +cy: F32, p: Pts, idx: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Wr & Array<U32>:
  (offs, +o0) = r
  wr.o1(lo, n, bs, nb, b, cx, cy, o0, p, idx, out, offs[(nb + b : U32)])

def wr.block(+lo: U32, +n: U32, +bs: U32, +nb: U32, +b: U32, +cx: F32, +cy: F32, w: Wr, offs: Array<U32>) -> Wr & Array<U32>:
  Wr{p, idx, out} = w
  wr.o0(lo, n, bs, nb, b, cx, cy, p, idx, out, offs[b])

def wr.join2(l: Wr & Array<U32>, r: Wr & Array<U32>) -> Wr & Array<U32>:
  (a, x) = l
  (b, y) = r
  (wr.join(a, b), Array.join(U32, x, y))

def wr.split(fp: Pts & Pts, fi: Array<U32> & Array<U32>, fo: Array<U32> & Array<U32>, ff: Array<U32> & Array<U32>) -> (Wr & Array<U32>) & (Wr & Array<U32>):
  (p0, p1) = fp
  (i0, i1) = fi
  (o0, o1) = fo
  (f0, f1) = ff
  ((Wr{p0, i0, o0}, f0), (Wr{p1, i1, o1}, f1))

def wr.fork(w: Wr, offs: Array<U32>) -> (Wr & Array<U32>) & (Wr & Array<U32>):
  Wr{p, idx, out} = w
  wr.split(pts.fork(p), Array.fork(U32, idx), Array.fork(U32, out), Array.fork(U32, offs))

@unsafe
def wrs(+i: U32, +j: U32, +lo: U32, +n: U32, +bs: U32, +nb: U32, +cx: F32, +cy: F32, s: Wr & Array<U32>) -> Wr & Array<U32>:
  (w, offs) = s
  wrs.at(U32.is_eq((j - i : U32), 1), i, j, lo, n, bs, nb, cx, cy, w, offs)

@unsafe
def wrs.at(one: Bool, +i: U32, +j: U32, +lo: U32, +n: U32, +bs: U32, +nb: U32, +cx: F32, +cy: F32, w: Wr, offs: Array<U32>) -> Wr & Array<U32>:
  match one:
    case True{}:
      wr.block(lo, n, bs, nb, i, cx, cy, w, offs)
    case False{}:
      wrs.fork(i, (i + U32.shr((j - i : U32)) : U32), j, lo, n, bs, nb, cx, cy, wr.fork(w, offs))

@unsafe
def wrs.fork(+i: U32, +mid: U32, +j: U32, +lo: U32, +n: U32, +bs: U32, +nb: U32, +cx: F32, +cy: F32, f: (Wr & Array<U32>) & (Wr & Array<U32>)) -> Wr & Array<U32>:
  (s0, s1) = f
  a b = wrs(i, mid, lo, n, bs, nb, cx, cy, s0) wrs(mid, j, lo, n, bs, nb, cx, cy, s1)
  wr.join2(a, b)

# Quadrant offsets of the sorted slice: offs[q * nb] for q in 0..3
type Q4 is Data:
  Q4{o1: U32, o2: U32, o3: U32}

type Sorted is Type:
  Sorted{p: Pts, out: Array<U32>, q: Q4}

def sorted.o3(+o1: U32, +o2: U32, p: Pts, out: Array<U32>, r: Array<U32> & U32) -> Sorted:
  (offs, +o3) = r
  Sorted{p, out, Q4{o1, o2, o3}}

def sorted.o2(+nb: U32, +o1: U32, p: Pts, out: Array<U32>, r: Array<U32> & U32) -> Sorted:
  (offs, +o2) = r
  sorted.o3(o1, o2, p, out, offs[(3 * nb : U32)])

def sorted.o1(+nb: U32, p: Pts, out: Array<U32>, r: Array<U32> & U32) -> Sorted:
  (offs, +o1) = r
  sorted.o2(nb, o1, p, out, offs[(2 * nb : U32)])

def sorted.fin(+nb: U32, r: Wr & Array<U32>) -> Sorted:
  (w, offs) = r
  Wr{p, idx, out} = w
  sorted.o1(nb, p, out, offs[nb])

def sort.cnt(+lo: U32, +n: U32, +bs: U32, +nb: U32, +cx: F32, +cy: F32, s: Srt) -> Sorted:
  Srt{p, idx, cs} = s
  sorted.fin(nb, wrs(0, nb, lo, n, bs, nb, cx, cy, (Wr{p, idx, Array.new(U32, depth(n), 0)}, scan(U32.to_nat((4 * nb : U32)), 0, 0, cs))))

def sort.blocks(+n: U32) -> U32:
  wpick((n < 8192 : U32) || (n / 128 <= 1 : U32), 1, (n / 128 : U32))

# the slice idx[lo, lo + n), sorted by quadrant around (cx, cy) into a new array
def sort(+lo: U32, +n: U32, +cx: F32, +cy: F32, p: Pts, idx: Array<U32>) -> Sorted:
  +nb = sort.blocks(n)
  +bs = ((n - 1) / nb + 1 : U32)
  sort.cnt(lo, n, bs, nb, cx, cy, cnt(0, nb, lo, n, bs, nb, cx, cy, Srt{p, idx, Array.new(U32, depth((4 * nb : U32)), 0)}))

# makeTreeBounded
# ---------------

# idx[lo, lo + n) copied to vs[g, g + n), in order: the leaf's vertices
@unsafe
def leaf.put(+k: Nat, +t: U32, +g: U32, p: Pts, vs: Array<U32>, r: Array<U32> & U32) -> Qt:
  (idx, +i) = r
  leaf.go(k, (t + 1 : U32), (g + 1 : U32), p, vs[g] <- i, idx)

@unsafe
def leaf.go(+k: Nat, +t: U32, +g: U32, p: Pts, vs: Array<U32>, idx: Array<U32>) -> Qt:
  match k:
    case 0n:
      Qt{p, vs}
    case 1n+m:
      leaf.put(m, t, g, p, vs, idx[t])

def leaf(+g: U32, +lo: U32, +n: U32, q: Qt, idx: Array<U32>) -> Qt:
  Qt{p, vs} = q
  leaf.go(U32.to_nat(n), lo, g, p, vs, idx)

# the four children, and the handles their builds give back, joined
type Kids is Type:
  Kids{a: Tree, b: Tree, c: Tree, d: Tree, q: Qt}

def kids(ra: Tree & Qt, rb: Tree & Qt, rc: Tree & Qt, rd: Tree & Qt) -> Kids:
  (a, qa) = ra
  (b, qb) = rb
  (c, qc) = rc
  (d, qd) = rd
  Kids{a, b, c, d, qt.join(qt.join(qa, qb), qt.join(qc, qd))}

def node(+ax: F32, +ay: F32, +w: F32, +n: U32, k: Kids) -> Tree & Qt:
  Kids{a, b, c, d, q} = k
  (Node{ax, ay, w, n, a, b, c, d}, q)

type Fork4 is Type:
  Fork4{a: Qt & Array<U32>, b: Qt & Array<U32>, c: Qt & Array<U32>, d: Qt & Array<U32>}

def fork4.go(fp: Qt & Qt, fq: Qt & Qt, fi: Array<U32> & Array<U32>, fj: Array<U32> & Array<U32>) -> Fork4:
  (p0, p1) = fp
  (q0, q1) = fq
  (i0, i1) = fi
  (j0, j1) = fj
  Fork4{(p0, i0), (p1, i1), (q0, j0), (q1, j1)}

def fork4.two(f: Qt & Qt, g: Array<U32> & Array<U32>) -> Fork4:
  (p, q) = f
  (i, j) = g
  fork4.go(qt.fork(p), qt.fork(q), Array.fork(U32, i), Array.fork(U32, j))

# four handles to the points and leaf vertices, and to the sorted indices
def fork4(q: Qt, out: Array<U32>) -> Fork4:
  fork4.two(qt.fork(q), Array.fork(U32, out))

@unsafe
def quad.par(+g: U32, +ax: F32, +ay: F32, +qw: F32, +o1: U32, +o2: U32, +o3: U32, +n: U32, f: Fork4) -> Kids:
  Fork4{fa, fb, fc, fd} = f
  (pa, ia) = fa
  (pb, ib) = fb
  (pc, ic) = fc
  (pd, id) = fd
  a b c d = build(g, 0, o1, (ax + qw : F32), (ay + qw : F32), qw, pa, ia) build((g + o1 : U32), o1, (o2 - o1 : U32), ax, (ay + qw : F32), qw, pb, ib)
    build((g + o2 : U32), o2, (o3 - o2 : U32), ax, ay, qw, pc, ic) build((g + o3 : U32), o3, (n - o3 : U32), (ax + qw : F32), ay, qw, pd, id)
  kids(a, b, c, d)

@unsafe
def quad.seq(+g: U32, +ax: F32, +ay: F32, +qw: F32, +o1: U32, +o2: U32, +o3: U32, +n: U32, f: Fork4) -> Kids:
  Fork4{fa, fb, fc, fd} = f
  (pa, ia) = fa
  (pb, ib) = fb
  (pc, ic) = fc
  (pd, id) = fd
  kids(build(g, 0, o1, (ax + qw : F32), (ay + qw : F32), qw, pa, ia), build((g + o1 : U32), o1, (o2 - o1 : U32), ax, (ay + qw : F32), qw, pb, ib),
    build((g + o2 : U32), o2, (o3 - o2 : U32), ax, ay, qw, pc, ic), build((g + o3 : U32), o3, (n - o3 : U32), (ax + qw : F32), ay, qw, pd, id))

@unsafe
def quads.at(small: Bool, +g: U32, +ax: F32, +ay: F32, +qw: F32, +o1: U32, +o2: U32, +o3: U32, +n: U32, f: Fork4) -> Kids:
  match small:
    case True{}:
      quad.seq(g, ax, ay, qw, o1, o2, o3, n, f)
    case False{}:
      quad.par(g, ax, ay, qw, o1, o2, o3, n, f)

@unsafe
def quads(+g: U32, +ax: F32, +ay: F32, +w: F32, +qw: F32, +n: U32, vs: Array<U32>, s: Sorted) -> Tree & Qt:
  Sorted{p, out, q} = s
  match q:
    case Q4{+o1, +o2, +o3}:
      node(ax, ay, w, n, quads.at((n <= 100 : U32), g, ax, ay, qw, o1, o2, o3, n, fork4(Qt{p, vs}, out)))

@unsafe
def build.at(small: Bool, +g: U32, +lo: U32, +n: U32, +ax: F32, +ay: F32, +w: F32, q: Qt, idx: Array<U32>) -> Tree & Qt:
  match small:
    case True{}:
      (Leaf{ax, ay, w, n, g}, leaf(g, lo, n, q, idx))
    case False{}:
      Qt{p, vs} = q
      +qw = (w / 2.0 : F32)
      quads(g, ax, ay, w, qw, n, vs, sort(lo, n, (ax + qw : F32), (ay + qw : F32), p, idx))

# makeTreeBounded 50 verts idx[lo, lo + n) (ax, ay) w, its vertices
# (in tree order) written to vs from g; the handles come back with the tree
@unsafe
def build(+g: U32, +lo: U32, +n: U32, +ax: F32, +ay: F32, +w: F32, q: Qt, idx: Array<U32>) -> Tree & Qt:
  build.at((n <= 50 : U32), g, lo, n, ax, ay, w, q, idx)

# flatten 10000: the tree's points in order, into out from o
# ---------------------------------------------------------

# the leaves' vertices and the flattened array, out
type Fl is Type:
  Fl{vs: Array<U32>, out: Array<U32>}

def fl.split(fv: Array<U32> & Array<U32>, fo: Array<U32> & Array<U32>) -> Fl & Fl:
  (v0, v1) = fv
  (o0, o1) = fo
  (Fl{v0, o0}, Fl{v1, o1})

def fl.fork(f: Fl) -> Fl & Fl:
  Fl{vs, out} = f
  fl.split(Array.fork(U32, vs), Array.fork(U32, out))

def fl.join(a: Fl, b: Fl) -> Fl:
  Fl{v0, o0} = a
  Fl{v1, o1} = b
  Fl{Array.join(U32, v0, v1), Array.join(U32, o0, o1)}

# a leaf's AS.appi: vs[t, t + k) to out[o, o + k)
@unsafe
def flat.put(+k: Nat, +t: U32, +o: U32, out: Array<U32>, r: Array<U32> & U32) -> Fl:
  (vs, +v) = r
  flat.copy(k, (t + 1 : U32), (o + 1 : U32), Fl{vs, out[o] <- v})

@unsafe
def flat.copy(+k: Nat, +t: U32, +o: U32, f: Fl) -> Fl:
  match k:
    case 0n:
      f
    case 1n+m:
      Fl{vs, out} = f
      flat.put(m, t, o, out, vs[t])

@unsafe
def flat.seq(+o: U32, +a: Tree, +b: Tree, +c: Tree, d: Tree, f: Fl) -> Fl:
  +o1 = (o + count(a) : U32)
  +o2 = (o1 + count(b) : U32)
  +o3 = (o2 + count(c) : U32)
  flat(o3, d, flat(o2, c, flat(o1, b, flat(o, a, f))))

@unsafe
def flat.par(+o: U32, +a: Tree, +b: Tree, +c: Tree, d: Tree, f: Fl & Fl) -> Fl:
  (x, y) = f
  flat.par2(o, a, b, c, d, fl.fork(x), fl.fork(y))

@unsafe
def flat.par2(+o: U32, +a: Tree, +b: Tree, +c: Tree, d: Tree, f: Fl & Fl, g: Fl & Fl) -> Fl:
  (x0, x1) = f
  (y0, y1) = g
  +o1 = (o + count(a) : U32)
  +o2 = (o1 + count(b) : U32)
  +o3 = (o2 + count(c) : U32)
  r0 r1 r2 r3 = flat(o, a, x0) flat(o1, b, x1) flat(o2, c, y0) flat(o3, d, y1)
  fl.join(fl.join(r0, r1), fl.join(r2, r3))

@unsafe
def flat.at(big: Bool, +o: U32, +a: Tree, +b: Tree, +c: Tree, d: Tree, f: Fl) -> Fl:
  match big:
    case True{}:
      flat.par(o, a, b, c, d, fl.fork(f))
    case False{}:
      flat.seq(o, a, b, c, d, f)

@unsafe
def flat(+o: U32, t: Tree, f: Fl) -> Fl:
  match t:
    case Leaf{ax, ay, w, +n, +at}:
      flat.copy(U32.to_nat(n), at, o, f)
    case Node{ax, ay, w, +n, +a, +b, +c, d}:
      flat.at((n > 10000 : U32), o, a, b, c, d, f)

# The search
# ----------

type Best is Data:
  Best{i: U32, d: F32}

# Geometry2D.distance
def distance(+x1: F32, +y1: F32, +x2: F32, +y2: F32) -> F32:
  +dx = (x2 - x1 : F32)
  +dy = (y2 - y1 : F32)
  F32.sqrt((dx * dx + dy * dy : F32))

def constrain(+x: F32, +lo: F32, +hi: F32) -> F32:
  fpick((x < lo : F32), lo, fpick((x > hi : F32), hi, x))

def to_box(+x: F32, +y: F32, +ax: F32, +ay: F32, +w: F32) -> F32:
  distance(x, y, constrain(x, ax, (ax + w : F32)), constrain(y, ay, (ay + w : F32)))

def refine.at(closer: Bool, +qi: U32, +qd: F32, b: Best) -> Best:
  match closer:
    case True{}:
      Best{qi, qd}
    case False{}:
      b

def refine.pt(+pi: U32, +x: F32, +y: F32, +qi: U32, b: Best, r: At) -> Pts & Best:
  match b:
    case Best{+bi, +bd}:
      At{p, +qx, +qy} = r
      +qd = distance(x, y, qx, qy)
      (p, refine.at((qd < bd : F32), qi, qd, Best{bi, bd}))

def refine.go(same: Bool, +pi: U32, +x: F32, +y: F32, +qi: U32, b: Best, p: Pts) -> Pts & Best:
  match same:
    case True{}:
      (p, b)
    case False{}:
      refine.pt(pi, x, y, qi, b, at(qi, p))

@unsafe
def refine.next(+pi: U32, +x: F32, +y: F32, +k: Nat, +t: U32, vs: Array<U32>, r: Pts & Best) -> Qt & Best:
  (p, b) = r
  refine(pi, x, y, k, t, b, Qt{p, vs})

@unsafe
def refine.v(+pi: U32, +x: F32, +y: F32, +k: Nat, +t: U32, b: Best, p: Pts, r: Array<U32> & U32) -> Qt & Best:
  (vs, +qi) = r
  refine.next(pi, x, y, k, (t + 1 : U32), vs, refine.go(U32.is_eq(qi, pi), pi, x, y, qi, b, p))

# AS.foldl refineNearest best vertices, the k vertices from vs[t]
@unsafe
def refine(+pi: U32, +x: F32, +y: F32, +k: Nat, +t: U32, b: Best, q: Qt) -> Qt & Best:
  match k:
    case 0n:
      (q, b)
    case 1n+m:
      Qt{p, vs} = q
      refine.v(pi, x, y, m, t, b, p, vs[t])

@unsafe
def search.next(+pi: U32, +x: F32, +y: F32, t: Tree, r: Qt & Best) -> Qt & Best:
  (p, b) = r
  search(pi, x, y, b, t, p)

# children in the order of the heuristic, from the quadrant of the point
@unsafe
def search.kids(lo: Bool, left: Bool, +pi: U32, +x: F32, +y: F32, b: Best, a: Tree, kb: Tree, c: Tree, d: Tree, p: Qt) -> Qt & Best:
  match lo left:
    case False{} False{}:
      search.next(pi, x, y, d, search.next(pi, x, y, c, search.next(pi, x, y, kb, search(pi, x, y, b, a, p))))
    case False{} True{}:
      search.next(pi, x, y, d, search.next(pi, x, y, c, search.next(pi, x, y, a, search(pi, x, y, b, kb, p))))
    case True{} True{}:
      search.next(pi, x, y, a, search.next(pi, x, y, d, search.next(pi, x, y, kb, search(pi, x, y, b, c, p))))
    case True{} False{}:
      search.next(pi, x, y, kb, search.next(pi, x, y, c, search.next(pi, x, y, a, search(pi, x, y, b, d, p))))

def search.in(+pi: U32, +x: F32, +y: F32, b: Best, t: Tree, p: Qt) -> Qt & Best:
  match t:
    case Leaf{ax, ay, w, +n, +at}:
      refine(pi, x, y, U32.to_nat(n), at, b, p)
    case Node{+ax, +ay, +w, n, a, kb, c, d}:
      +qw = (w / 2.0 : F32)
      search.kids((y < (ay + qw : F32) : F32), (x < (ax + qw : F32) : F32), pi, x, y, b, a, kb, c, d, p)

def search.go(far: Bool, +pi: U32, +x: F32, +y: F32, b: Best, t: Tree, p: Qt) -> Qt & Best:
  match far:
    case True{}:
      (p, b)
    case False{}:
      search.in(pi, x, y, b, t, p)

def box.ax(t: Tree) -> F32:
  match t:
    case Leaf{ax, ay, w, n, at}:
      ax
    case Node{ax, ay, w, n, a, b, c, d}:
      ax

def box.ay(t: Tree) -> F32:
  match t:
    case Leaf{ax, ay, w, n, at}:
      ay
    case Node{ax, ay, w, n, a, b, c, d}:
      ay

def box.w(t: Tree) -> F32:
  match t:
    case Leaf{ax, ay, w, n, at}:
      w
    case Node{ax, ay, w, n, a, b, c, d}:
      w

# nearestNeighbor_'s search best t
@unsafe
def search(+pi: U32, +x: F32, +y: F32, b: Best, +t: Tree, p: Qt) -> Qt & Best:
  match b:
    case Best{+bi, +bd}:
      search.go((to_box(x, y, box.ax(t), box.ay(t), box.w(t)) > bd : F32), pi, x, y, Best{bi, bd}, t, p)

# All nearest neighbours: parfor 1000 over the flattened points
# -----------------------------------------------------------

type Nn is Type:
  Nn{q: Qt, idxs: Array<U32>, nn: Array<U32>}

def nn.join(a: Nn, b: Nn) -> Nn:
  Nn{p0, i0, n0} = a
  Nn{p1, i1, n1} = b
  Nn{qt.join(p0, p1), Array.join(U32, i0, i1), Array.join(U32, n0, n1)}

def nn.split(fp: Qt & Qt, fi: Array<U32> & Array<U32>, fn: Array<U32> & Array<U32>) -> Nn & Nn:
  (p0, p1) = fp
  (i0, i1) = fi
  (n0, n1) = fn
  (Nn{p0, i0, n0}, Nn{p1, i1, n1})

def nn.handles(s: Nn) -> Nn & Nn:
  Nn{q, idxs, nn} = s
  nn.split(qt.fork(q), Array.fork(U32, idxs), Array.fork(U32, nn))

@unsafe
def nn.put(+k: Nat, +t: U32, +j: U32, +tree: Tree, idxs: Array<U32>, nn: Array<U32>, r: Qt & Best) -> Nn:
  (q, b) = r
  match b:
    case Best{+bi, bd}:
      nn.leaf(k, (t + 1 : U32), tree, Nn{q, idxs, nn[j] <- bi})

def nn.pt(+k: Nat, +t: U32, +j: U32, +tree: Tree, idxs: Array<U32>, nn: Array<U32>, vs: Array<U32>, r: At) -> Nn:
  At{p, +x, +y} = r
  nn.put(k, t, j, tree, idxs, nn, search(j, x, y, Best{4294967295, (1.0 / 0.0 : F32)}, tree, Qt{p, vs}))

def nn.idx(+k: Nat, +t: U32, +tree: Tree, q: Qt, nn: Array<U32>, r: Array<U32> & U32) -> Nn:
  Qt{p, vs} = q
  (idxs, +j) = r
  nn.pt(k, t, j, tree, idxs, nn, vs, at(j, p))

@unsafe
def nn.leaf(+k: Nat, +t: U32, +tree: Tree, s: Nn) -> Nn:
  match k:
    case 0n:
      s
    case 1n+q:
      Nn{h, idxs, nn} = s
      nn.idx(q, t, tree, h, nn, idxs[t])

@unsafe
def nn(+lo: U32, +hi: U32, +tree: Tree, s: Nn) -> Nn:
  nn.at(((hi - lo : U32) <= 1000 : U32), lo, hi, tree, s)

@unsafe
def nn.at(small: Bool, +lo: U32, +hi: U32, +tree: Tree, s: Nn) -> Nn:
  match small:
    case True{}:
      nn.leaf(U32.to_nat((hi - lo : U32)), lo, tree, s)
    case False{}:
      nn.fork(lo, (lo + U32.shr((hi - lo : U32)) : U32), hi, tree, nn.handles(s))

@unsafe
def nn.fork(+lo: U32, +mid: U32, +hi: U32, +tree: Tree, f: Nn & Nn) -> Nn:
  (s0, s1) = f
  a b = nn(lo, mid, tree, s0) nn(mid, hi, tree, s1)
  nn.join(a, b)

# Driver
# ------

def show.go(+k: Nat, +i: U32, acc: String, r: Array<U32> & U32) -> Array<U32> & String:
  match k:
    case 0n:
      (a, +x) = r
      (a, acc ++ U32.show(x) ++ ", ")
    case 1n+p:
      (a, +x) = r
      show.go(p, (i + 1 : U32), acc ++ U32.show(x) ++ ", ", a[(i + 1 : U32)])

def summary.fin(head: String, r: Array<U32> & U32) -> Array<U32> & String:
  (a, +x) = r
  (a, "[" ++ head ++ "..., " ++ U32.show(x) ++ "]")

def summary.last(+n: U32, r: Array<U32> & String) -> Array<U32> & String:
  (a, head) = r
  summary.fin(head, a[(n - 1 : U32)])

# Util.summarizeArraySlice 12 Int.toString, for n > 12
def summary(+n: U32, a: Array<U32>) -> Array<U32> & String:
  summary.last(n, show.go(10n, 0, "", a[0]))

def check.go(+k: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> U32:
  match k:
    case 0n:
      (a, +x) = r
      (h * 31 + x : U32)
    case 1n+p:
      (a, +x) = r
      check.go(p, (i + 1 : U32), (h * 31 + x : U32), a[(i + 1 : U32)])

def report(+n: U32, r: Array<U32> & String) -> String:
  (a, s) = r
  "result " ++ s ++ "\ncheck " ++ U32.show(check.go(U32.to_nat((n - 1 : U32)), 0, 0, a[0]))

def done(+n: U32, s: Nn) -> String:
  Nn{q, idxs, nn} = s
  report(n, summary(n, nn))

@unsafe
def all.fl(+n: U32, +tree: Tree, p: Pts, f: Fl) -> String:
  Fl{vs, idxs} = f
  done(n, nn(0, n, tree, Nn{Qt{p, vs}, idxs, Array.new(U32, depth(n), 0)}))

@unsafe
def all.nn(+n: U32, r: Tree & Qt) -> String:
  (+tree, q) = r
  Qt{p, vs} = q
  all.fl(n, tree, p, flat(0, tree, Fl{vs, Array.new(U32, depth(n), 0)}))

@unsafe
def make.tree(+n: U32, lo: Pt, hi: Pt, idx: Array<U32>, p: Pts) -> String:
  match lo hi:
    case Pt{+xl, +yb} Pt{+xr, +yt}:
      all.nn(n, build(0, 0, n, xl, yb, fmax((xr - xl : F32), (yt - yb : F32)), Qt{p, Array.new(U32, depth(n), 0)}, idx))

def iota.leaf(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+q:
      iota.leaf(q, (i + 1 : U32), a[i] <- i)

# idx = Seq.tabulate (fn i => i) n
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
def boxes(+n: U32, p0: Pts, g: Pts & Pts) -> String:
  (q0, q1) = g
  make.tree(n, box(0, n, False{}, p0), box(0, n, True{}, q0), iota(0, n, Array.new(U32, depth(n), 0)), q1)

@unsafe
def boxes.go(+n: U32, f: Pts & Pts) -> String:
  (p0, p1) = f
  boxes(n, p0, pts.fork(p1))

@unsafe
def run(+n: U32) -> String:
  boxes.go(n, pts.fork(gen(0, n, Pts{Array.new(F32, depth(n), 0.0), Array.new(F32, depth(n), 0.0)})))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(2000000n, List.length(&1, String, args)))))
