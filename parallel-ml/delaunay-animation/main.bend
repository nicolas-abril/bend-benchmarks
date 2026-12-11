# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/
# delaunay-animation/ main.sml, DelaunayTriangulation.sml and Split.sml, with
# MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/ Topology2D.sml,
# Geometry2D.sml, Geometry3D.sml, NearestNeighbors.sml, CountingSort.sml,
# MeshToImage.sml, Color.sml and GIF.sml; deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# delaunay-animation: delaunay's triangulation (parallel-ml/delaunay, whose code
# this copies) of n points, n = 20,000 times the number of command-line words,
# drawn as an animated GIF: one frame per round of batches and one of the final
# mesh, at 500 x 500 pixels. Point i is (rand(2i), rand(2i + 1)),
# rand(s) = (hash(15210 + s) mod 10^6) / 10^6.
#
# The triangulation is delaunay's: 10 boundary points on a circle, single
# inserts up to 10000 points (smallLoop), then rounds of batches (reserve,
# check, rip and tent, split). Each round also copies the mesh first (T.copy,
# parfor 10000 over the triangles and triangleOfVertex) and finds each winner's
# cavity before the rip-and-tents (findCavity, a parallel loop of grain 20).
# Then the frames, in parallel (SeqBasis.tabulate 1): MeshToImage.toImage of
# each round's copy with its winners' cavities, and of the final mesh: a
# background (tabulate, grain 5000), the triangles' edges as antialiased gray
# lines, the cavities' triangles filled blue with red lines from the point to
# their perimeter, the inserted points as black crosses (parfor 10000), and
# the colors made pixels (map, grain 5000); colors are F32. Then the GIF:
# GIF.Palette.summarizeBySampling's 256 colors, sampled from the frames, and
# GIF.writeMany's frames, in parallel (tabulate 1): each remapped to the
# palette (tabulate 100), LZW-coded (LZW.codeStream) and packed
# (LZW.packCodeStream: a filter, a parfor 1, a reduce, a parfor 10). Prints the
# number of rounds and the size and a hash (h = h * 31 + byte) of the file
# GIF.writeMany would write.
#
# Every array is shared between the sides of every fork with Base's @unsafe
# Array.fork and Array.join: the mesh is read by every lane, and each lane
# writes only the triangles of its own cavities (and its reservations, by
# atomics), its own frame, or its own pixels (two points' crosses can share a
# pixel, which both set to black). The quadtree is Data, shared by every lane.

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

# makeTreeBounded 16 verts idx[lo, lo + n) (ax, ay) w, its vertices
# (in tree order) written to vs from g; the handles come back with the tree
@unsafe
def build(+g: U32, +lo: U32, +n: U32, +ax: F32, +ay: F32, +w: F32, q: Qt, idx: Array<U32>) -> Tree & Qt:
  build.at((n <= 16 : U32), g, lo, n, ax, ay, w, q, idx)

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


# Fork-join kit
# -------------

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
def pred(~T: Type, ~E: Data, ~R: Type, ~split: T -> T & T, ~leaf: @+e:E -> @+b:U32 -> T -> R, ~comb: R -> R -> R, +e: E, +i: U32, +j: U32, s: T) -> R:
  pred.go(~T, ~E, ~R, ~split, ~leaf, ~comb, U32.is_eq((j - i : U32), 1), e, i, j, s)

# the same loop run sequentially, one range at a time: body(e, b, b + 1) for b
# in [i, j)
@unsafe
def sfor.go(~T: Type, ~E: Data, ~body: @+e:E -> @+lo:U32 -> @+hi:U32 -> T -> T, k: Nat, +e: E, +i: U32, s: T) -> T:
  match k:
    case 0n:
      s
    case 1n+q:
      sfor.go(T, E, body, q, e, (i + 1 : U32), body(e, i, (i + 1 : U32), s))

@unsafe
def sfor(~T: Type, ~E: Data, ~body: @+e:E -> @+lo:U32 -> @+hi:U32 -> T -> T, +e: E, +i: U32, +j: U32, s: T) -> T:
  sfor.go(~T, ~E, ~body, U32.to_nat((j - i : U32)), e, i, s)

def a.split(a: Array<U32>) -> Array<U32> & Array<U32>:
  Array.fork(U32, a)

def a.join(a: Array<U32>, b: Array<U32>) -> Array<U32>:
  Array.join(U32, a, b)

# The mesh (Topology2D)
# ---------------------

def none() -> U32:
  4294967295

def mod3(+i: U32) -> U32:
  wpick((i > 2 : U32), (i - 3 : U32), i)

def bpick(c: Bool, a: Bool, b: Bool) -> Bool:
  match c:
    case True{}:
      a
    case False{}:
      b

# The vertex points (vdata), the triangles (triangle t: vertices at tri[8t],
# tri[8t + 1], tri[8t + 2], neighbours at tri[8t + 4], ..., none() for
# INVALID_ID), triangleOfVertex, and the reservations (id + 1, 0 for ~1).
type M is Type:
  M{p: Pts, tri: Array<U32>, tov: Array<U32>, res: Array<U32>}

def m.mk(fp: Pts & Pts, ft: Array<U32> & Array<U32>, fv: Array<U32> & Array<U32>, fr: Array<U32> & Array<U32>) -> M & M:
  (p0, p1) = fp
  (t0, t1) = ft
  (v0, v1) = fv
  (r0, r1) = fr
  (M{p0, t0, v0, r0}, M{p1, t1, v1, r1})

def m.fork(m: M) -> M & M:
  M{p, tri, tov, res} = m
  m.mk(pts.fork(p), Array.fork(U32, tri), Array.fork(U32, tov), Array.fork(U32, res))

def m.join(a: M, b: M) -> M:
  M{p0, t0, v0, r0} = a
  M{p1, t1, v1, r1} = b
  M{pts.join(p0, p1), Array.join(U32, t0, t1), Array.join(U32, v0, v1), Array.join(U32, r0, r1)}

def m.tri.r(p: Pts, tov: Array<U32>, res: Array<U32>, r: Array<U32> & U32) -> M & U32:
  (tri, +v) = r
  (M{p, tri, tov, res}, v)

def m.tri(+k: U32, m: M) -> M & U32:
  M{p, tri, tov, res} = m
  m.tri.r(p, tov, res, tri[k])

def m.tov.r(p: Pts, tri: Array<U32>, res: Array<U32>, r: Array<U32> & U32) -> M & U32:
  (tov, +v) = r
  (M{p, tri, tov, res}, v)

def m.tov(+k: U32, m: M) -> M & U32:
  M{p, tri, tov, res} = m
  m.tov.r(p, tri, res, tov[k])

def m.res.r(p: Pts, tri: Array<U32>, tov: Array<U32>, r: Array<U32> & U32) -> M & U32:
  (res, +v) = r
  (M{p, tri, tov, res}, v)

def m.res(+k: U32, m: M) -> M & U32:
  M{p, tri, tov, res} = m
  m.res.r(p, tri, tov, res[k])

def m.set(+k: U32, +v: U32, m: M) -> M:
  M{p, tri, tov, res} = m
  M{p, tri[k] <- v, tov, res}

def m.stov(+k: U32, +v: U32, m: M) -> M:
  M{p, tri, tov, res} = m
  M{p, tri, tov[k] <- v, res}

def m.sres(+k: U32, +v: U32, m: M) -> M:
  M{p, tri, tov, res} = m
  M{p, tri, tov, res[k] <- v}

def m.rmax.r(p: Pts, tri: Array<U32>, tov: Array<U32>, r: Array<U32> & U32) -> M:
  (res, old) = r
  M{p, tri, tov, res}

# writeMax reserved k v: an atomic max (MaPLe's compare-and-swap loop)
def m.rmax(+k: U32, +v: U32, m: M) -> M:
  M{p, tri, tov, res} = m
  m.rmax.r(p, tri, tov, Array.atomic.max(res, k, v))

def m.pt.r(tri: Array<U32>, tov: Array<U32>, res: Array<U32>, r: At) -> M & Pt:
  At{p, +x, +y} = r
  (M{p, tri, tov, res}, Pt{x, y})

# vdata v
def m.pt(+v: U32, m: M) -> M & Pt:
  M{p, tri, tov, res} = m
  m.pt.r(tri, tov, res, at(v, p))

type V3 is Data:
  V3{a: U32, b: U32, c: U32}

def v3.c(+a: U32, +b: U32, r: M & U32) -> M & V3:
  (m, +c) = r
  (m, V3{a, b, c})

def v3.b(+k: U32, +a: U32, r: M & U32) -> M & V3:
  (m, +b) = r
  v3.c(a, b, m.tri((k + 2 : U32), m))

def v3.a(+k: U32, r: M & U32) -> M & V3:
  (m, +a) = r
  v3.b(k, a, m.tri((k + 1 : U32), m))

# tri[k], tri[k + 1], tri[k + 2]: a triangle's vertices (k = 8t) or neighbours (k = 8t + 4)
def m.v3(+k: U32, m: M) -> M & V3:
  v3.a(k, m.tri(k, m))

def v3.at(+i: U32, v: V3) -> U32:
  match v:
    case V3{+a, +b, +c}:
      wpick(U32.is_eq(i, 0), a, wpick(U32.is_eq(i, 1), b, c))

# locate: the position of t, or none()
def v3.find(+t: U32, v: V3) -> U32:
  match v:
    case V3{+a, +b, +c}:
      wpick(U32.is_eq(a, t), 0, wpick(U32.is_eq(b, t), 1, wpick(U32.is_eq(c, t), 2, none())))

# fastLocate
def v3.fast(+t: U32, v: V3) -> U32:
  match v:
    case V3{+a, +b, +c}:
      wpick(U32.is_eq(a, t), 0, wpick(U32.is_eq(b, t), 1, 2))

# Geometry2D.Point.counterClockwise (a, b, c): triArea > 0
def ccw(+ax: F32, +ay: F32, +bx: F32, +by: F32, +cx: F32, +cy: F32) -> Bool:
  ((bx - ax) * (cy - ay) - (by - ay) * (cx - ax) > 0.0 : F32)

# Geometry2D.Point.inCircle (a, b, c) d, through Geometry3D's cross and dot
def incircle(+ax: F32, +ay: F32, +bx: F32, +by: F32, +cx: F32, +cy: F32, +dx: F32, +dy: F32) -> Bool:
  +a1 = (ax - dx : F32)
  +a2 = (ay - dy : F32)
  +a3 = (a1 * a1 + a2 * a2 : F32)
  +b1 = (bx - dx : F32)
  +b2 = (by - dy : F32)
  +b3 = (b1 * b1 + b2 * b2 : F32)
  +c1 = (cx - dx : F32)
  +c2 = (cy - dy : F32)
  +c3 = (c1 * c1 + c2 * c2 : F32)
  ((a2 * b3 - a3 * b2) * c1 + (a3 * b1 - a1 * b3) * c2 + (a1 * b2 - a2 * b1) * c3 > 0.0 : F32)

def ic.c(+x: F32, +y: F32, +ax: F32, +ay: F32, +bx: F32, +by: F32, r: M & Pt) -> M & Bool:
  (m, q) = r
  match q:
    case Pt{+cx, +cy}:
      (m, incircle(ax, ay, bx, by, cx, cy, x, y))

def ic.b(+x: F32, +y: F32, +ax: F32, +ay: F32, +c: U32, r: M & Pt) -> M & Bool:
  (m, q) = r
  match q:
    case Pt{+bx, +by}:
      ic.c(x, y, ax, ay, bx, by, m.pt(c, m))

def ic.a(+x: F32, +y: F32, +b: U32, +c: U32, r: M & Pt) -> M & Bool:
  (m, q) = r
  match q:
    case Pt{+ax, +ay}:
      ic.b(x, y, ax, ay, c, m.pt(b, m))

def ic.v(+x: F32, +y: F32, r: M & V3) -> M & Bool:
  (m, vs) = r
  match vs:
    case V3{+a, +b, +c}:
      ic.a(x, y, b, c, m.pt(a, m))

# pointInCircle mesh (t, _) (x, y)
def in_circle(+t: U32, +x: F32, +y: F32, m: M) -> M & Bool:
  ic.v(x, y, m.v3((8 * t : U32), m))

def po.c(+x: F32, +y: F32, +ax: F32, +ay: F32, r: M & Pt) -> M & Bool:
  (m, q) = r
  match q:
    case Pt{+cx, +cy}:
      (m, ccw(ax, ay, x, y, cx, cy))

def po.a(+x: F32, +y: F32, +w3: U32, r: M & Pt) -> M & Bool:
  (m, q) = r
  match q:
    case Pt{+ax, +ay}:
      po.c(x, y, ax, ay, m.pt(w3, m))

def po.v(+i: U32, +x: F32, +y: F32, r: M & V3) -> M & Bool:
  (m, +vs) = r
  po.a(x, y, v3.at(i, vs), m.pt(v3.at(mod3((i + 2 : U32)), vs), m))

# pointOutside mesh (t, i) (x, y)
def point_outside(+t: U32, +i: U32, +x: F32, +y: F32, m: M) -> M & Bool:
  po.v(i, x, y, m.v3((8 * t : U32), m))

# A simplex (t, i); t = none() for NONE
type S is Data:
  S{t: U32, i: U32}

def ac.l(+t: U32, +tp: U32, r: M & V3) -> M & S:
  (m, +vs) = r
  +j = v3.find(t, vs)
  (m, S{wpick(U32.is_eq(j, none()), none(), tp), j})

def ac.go(isnone: Bool, +t: U32, +tp: U32, m: M) -> M & S:
  match isnone:
    case True{}:
      (m, S{none(), 0})
    case False{}:
      ac.l(t, tp, m.v3((8 * tp + 4 : U32), m))

def ac.r(+t: U32, r: M & U32) -> M & S:
  (m, +tp) = r
  ac.go(U32.is_eq(tp, none()), t, tp, m)

# across mesh (t, i)
def across(+t: U32, +i: U32, m: M) -> M & S:
  ac.r(t, m.tri((8 * t + 4 + i : U32), m))

# findPoint mesh (x, y) (t, i), k rotations tried at t; the triangle found
@unsafe
def fp(+t: U32, +i: U32, +k: U32, +x: F32, +y: F32, m: M) -> M & U32:
  fp.o(t, i, k, x, y, point_outside(t, i, x, y, m))

@unsafe
def fp.b(+t: U32, +tp: U32, +x: F32, +y: F32, r: M & V3) -> M & U32:
  (m, +vs) = r
  fp(tp, v3.fast(t, vs), 0, x, y, m)

@unsafe
def fp.a(+t: U32, +x: F32, +y: F32, r: M & U32) -> M & U32:
  (m, +tp) = r
  fp.b(t, tp, x, y, m.v3((8 * tp + 4 : U32), m))

@unsafe
def fp.next(last: Bool, +t: U32, +i: U32, +k: U32, +x: F32, +y: F32, m: M) -> M & U32:
  match last:
    case True{}:
      (m, t)
    case False{}:
      fp(t, mod3((i + 1 : U32)), (k + 1 : U32), x, y, m)

@unsafe
def fp.o(+t: U32, +i: U32, +k: U32, +x: F32, +y: F32, r: M & Bool) -> M & U32:
  (m, out) = r
  match out:
    case True{}:
      fp.a(t, x, y, m.tri((8 * t + 4 + i : U32), m))
    case False{}:
      fp.next(U32.is_eq(k, 2), t, i, k, x, y, m)

# loopPerimeter, f being writeMax reserved v (id + 1) (chk False) or the check
# of the rip-and-tent loop (chk True): a reservation of id is cleared, any
# other one makes the result False.
def lp.chk.go(mine: Bool, +v: U32, b: Bool, m: M) -> M & Bool:
  match mine:
    case True{}:
      (m.sres(v, 0, m), b)
    case False{}:
      (m, False{})

def lp.chk(+id: U32, +v: U32, b: Bool, r: M & U32) -> M & Bool:
  (m, +rv) = r
  lp.chk.go(U32.is_eq(rv, (id + 1 : U32)), v, b, m)

def lp.f(chk: Bool, +id: U32, +v: U32, b: Bool, m: M) -> M & Bool:
  match chk:
    case True{}:
      lp.chk(id, v, b, m.res(v, m))
    case False{}:
      (m.rmax(v, (id + 1 : U32), m), b)

@unsafe
def lp.loop(+chk: Bool, +id: U32, +x: F32, +y: F32, +t: U32, +i: U32, b: Bool, m: M) -> M & Bool:
  lp.in(chk, id, x, y, t, i, b, in_circle(t, x, y, m))

@unsafe
def lp.ac.go(isnone: Bool, +chk: Bool, +id: U32, +x: F32, +y: F32, +t: U32, +i: U32, b: Bool, m: M) -> M & Bool:
  match isnone:
    case True{}:
      (m, b)
    case False{}:
      lp.loop(chk, id, x, y, t, i, b, m)

@unsafe
def lp.ac(+chk: Bool, +id: U32, +x: F32, +y: F32, b: Bool, r: M & S) -> M & Bool:
  (m, s) = r
  match s:
    case S{+tp, +ip}:
      lp.ac.go(U32.is_eq(tp, none()), chk, id, x, y, tp, ip, b, m)

# loopAcross b (t, i)
@unsafe
def lp.across(+chk: Bool, +id: U32, +x: F32, +y: F32, +t: U32, +i: U32, b: Bool, m: M) -> M & Bool:
  lp.ac(chk, id, x, y, b, across(t, i, m))

@unsafe
def lp.last(+chk: Bool, +id: U32, +x: F32, +y: F32, +t: U32, +i1: U32, r: M & Bool) -> M & Bool:
  (m, b) = r
  lp.across(chk, id, x, y, t, mod3((i1 + 1 : U32)), b, m)

@unsafe
def lp.mid2(+chk: Bool, +id: U32, +x: F32, +y: F32, +t: U32, +i1: U32, b: Bool, r: M & U32) -> M & Bool:
  (m, +v) = r
  lp.last(chk, id, x, y, t, i1, lp.f(chk, id, v, b, m))

@unsafe
def lp.mid(+chk: Bool, +id: U32, +x: F32, +y: F32, +t: U32, +i1: U32, r: M & Bool) -> M & Bool:
  (m, b) = r
  lp.mid2(chk, id, x, y, t, i1, b, m.tri((8 * t + i1 : U32), m))

@unsafe
def lp.in(+chk: Bool, +id: U32, +x: F32, +y: F32, +t: U32, +i: U32, b: Bool, r: M & Bool) -> M & Bool:
  (m, inside) = r
  match inside:
    case True{}:
      +i1 = mod3((i + 1 : U32))
      lp.mid(chk, id, x, y, t, i1, lp.across(chk, id, x, y, t, i1, b, m))
    case False{}:
      (m, b)

@unsafe
def lp.t2(+chk: Bool, +id: U32, +x: F32, +y: F32, +c: U32, +i: U32, r: M & Bool) -> M & Bool:
  (m, b) = r
  lp.across(chk, id, x, y, c, i, b, m)

@unsafe
def lp.t1(+chk: Bool, +id: U32, +x: F32, +y: F32, +c: U32, +i: U32, b: Bool, r: M & U32) -> M & Bool:
  (m, +v) = r
  lp.t2(chk, id, x, y, c, i, lp.f(chk, id, v, b, m))

# f (b, firstVertex (c, i)), then loopAcross (c, i)
@unsafe
def lp.side(+chk: Bool, +id: U32, +x: F32, +y: F32, +c: U32, +i: U32, b: Bool, m: M) -> M & Bool:
  lp.t1(chk, id, x, y, c, i, b, m.tri((8 * c + i : U32), m))

@unsafe
def lp.s(+chk: Bool, +id: U32, +x: F32, +y: F32, +c: U32, +i: U32, r: M & Bool) -> M & Bool:
  (m, b) = r
  lp.side(chk, id, x, y, c, i, b, m)

# loopPerimeter mesh c (x, y) True f
@unsafe
def loop_perimeter(+chk: Bool, +id: U32, +x: F32, +y: F32, +c: U32, m: M) -> M & Bool:
  lp.s(chk, id, x, y, c, 2, lp.s(chk, id, x, y, c, 1, lp.side(chk, id, x, y, c, 0, True{}, m)))

# updateTriangle t (a, b, c) (d, e, f)
def set_tri(+t: U32, +a: U32, +b: U32, +c: U32, +d: U32, +e: U32, +f: U32, m: M) -> M:
  M{p, tri, tov, res} = m
  +k = (8 * t : U32)
  M{p, (((((tri[k] <- a)[(k + 1 : U32)] <- b)[(k + 2 : U32)] <- c)[(k + 4 : U32)] <- d)[(k + 5 : U32)] <- e)[(k + 6 : U32)] <- f, tov, res}

def rn.put(miss: Bool, +k: U32, +nw: U32, m: M) -> M:
  match miss:
    case True{}:
      m
    case False{}:
      m.set(k, nw, m)

def rn.v(+t: U32, +old: U32, +nw: U32, r: M & V3) -> M:
  (m, +vs) = r
  +j = v3.find(old, vs)
  rn.put(U32.is_eq(j, none()), (8 * t + 4 + j : U32), nw, m)

def rn.go(isnone: Bool, +t: U32, +old: U32, +nw: U32, m: M) -> M:
  match isnone:
    case True{}:
      m
    case False{}:
      rn.v(t, old, nw, m.v3((8 * t + 4 : U32), m))

# replaceNeighbor mesh t (old, new) (a missing old, FailedReplaceNeighbor in
# MaPLe, leaves t as it is)
def rn(+t: U32, +old: U32, +nw: U32, m: M) -> M:
  rn.go(U32.is_eq(t, none()), t, old, nw, m)

# if triangleOfVertex v = old then set it to nw
def tov.fix(c: Bool, +v: U32, +nw: U32, m: M) -> M:
  match c:
    case True{}:
      m.stov(v, nw, m)
    case False{}:
      m

def ds.tov(+t: U32, +v: U32, +ta0: U32, +ta1: U32, +w1: U32, +w2: U32, +w3: U32, +t1: U32, +t2: U32, +t3: U32, r: M & U32) -> M:
  (m, +x) = r
  rn(t3, t, ta1, rn(t2, t, ta0, set_tri(ta1, w3, v, w2, t3, t, ta0, set_tri(ta0, w2, v, w1, t2, ta1, t, set_tri(t, w1, v, w3, t1, ta0, ta1, tov.fix(U32.is_eq(x, t), w2, ta0, m))))))

def ds.n(+t: U32, +v: U32, +ta0: U32, +ta1: U32, +w1: U32, +w2: U32, +w3: U32, r: M & V3) -> M:
  (m, ns) = r
  match ns:
    case V3{+t1, +t2, +t3}:
      ds.tov(t, v, ta0, ta1, w1, w2, w3, t1, t2, t3, m.tov(w2, m.stov(v, t, m)))

def ds.v(+t: U32, +v: U32, +ta0: U32, +ta1: U32, r: M & V3) -> M:
  (m, vs) = r
  match vs:
    case V3{+w1, +w2, +w3}:
      ds.n(t, v, ta0, ta1, w1, w2, w3, m.v3((8 * t + 4 : U32), m))

# doSplit mesh t (v, p) (ta0, ta1); vdata v already holds p
def do_split(+t: U32, +v: U32, +ta0: U32, +ta1: U32, m: M) -> M:
  ds.v(t, v, ta0, ta1, m.v3((8 * t : U32), m))

def df.t3(+t: U32, +t1: U32, +w3: U32, +t2: U32, +t4: U32, r: M & U32) -> M:
  (m, +x) = r
  rn(t4, t1, t, rn(t2, t, t1, tov.fix(U32.is_eq(x, t1), w3, t, m)))

def df.t1(+t: U32, +t1: U32, +w1: U32, +w3: U32, +t2: U32, +t4: U32, r: M & U32) -> M:
  (m, +x) = r
  df.t3(t, t1, w3, t2, t4, m.tov(w3, tov.fix(U32.is_eq(x, t), w1, t1, m)))

def df.pv(+i: U32, +va: V3, +na: V3, +ip: U32, +nb: V3, r: M & V3) -> M:
  (m, +vb) = r
  +w1 = v3.at(i, va)
  +w2 = v3.at(mod3((i + 1 : U32)), va)
  +w3 = v3.at(mod3((i + 2 : U32)), va)
  +t1 = v3.at(i, na)
  +t2 = v3.at(mod3((i + 1 : U32)), na)
  +t3 = v3.at(mod3((i + 2 : U32)), na)
  +w4 = v3.at(mod3((ip + 1 : U32)), vb)
  +t = v3.at(ip, nb)
  +t4 = v3.at(mod3((ip + 1 : U32)), nb)
  +t5 = v3.at(mod3((ip + 2 : U32)), nb)
  df.t1(t, t1, w1, w3, t2, t4, m.tov(w1, set_tri(t1, w1, w2, w4, t5, t2, t, set_tri(t, w2, w3, w4, t1, t3, t4, m))))

def df.pn(+t: U32, +i: U32, +va: V3, +na: V3, +tp: U32, r: M & V3) -> M:
  (m, +nb) = r
  +ip = v3.fast(t, nb)
  df.pv(i, va, na, ip, nb, m.v3((8 * tp : U32), m))

def df.n(+t: U32, +i: U32, +va: V3, r: M & V3) -> M:
  (m, +na) = r
  +tp = v3.at(i, na)
  df.pn(t, i, va, na, tp, m.v3((8 * tp + 4 : U32), m))

def df.v(+t: U32, +i: U32, r: M & V3) -> M:
  (m, +va) = r
  df.n(t, i, va, m.v3((8 * t + 4 : U32), m))

# doFlip mesh (t, i)
def do_flip(+t: U32, +i: U32, m: M) -> M:
  df.v(t, i, m.v3((8 * t : U32), m))

@unsafe
def rt.maybe.go(isnone: Bool, +t: U32, +i: U32, +x: F32, +y: F32, m: M) -> M:
  match isnone:
    case True{}:
      m
    case False{}:
      rt.loop(t, i, x, y, m)

@unsafe
def rt.maybe(+x: F32, +y: F32, s: S, m: M) -> M:
  match s:
    case S{+t, +i}:
      rt.maybe.go(U32.is_eq(t, none()), t, i, x, y, m)

@unsafe
def rt.b(+t: U32, +i: U32, +x: F32, +y: F32, +sa: S, r: M & S) -> M:
  (m, +sb) = r
  rt.maybe(x, y, sb, rt.maybe(x, y, sa, do_flip(t, i, m)))

@unsafe
def rt.a(+t: U32, +i: U32, +x: F32, +y: F32, r: M & S) -> M:
  (m, +sa) = r
  rt.b(t, i, x, y, sa, across(t, mod3((i + 2 : U32)), m))

@unsafe
def rt.in(+t: U32, +i: U32, +x: F32, +y: F32, r: M & Bool) -> M:
  (m, inside) = r
  match inside:
    case True{}:
      rt.a(t, i, x, y, across(t, mod3((i + 1 : U32)), m))
    case False{}:
      m

# ripAndTentCavity's loop
@unsafe
def rt.loop(+t: U32, +i: U32, +x: F32, +y: F32, m: M) -> M:
  rt.in(t, i, x, y, in_circle(t, x, y, m))

@unsafe
def rat.c(+c: U32, +v: U32, +x: F32, +y: F32, +s1: S, +s2: S, r: M & S) -> M:
  (m, +s3) = r
  rt.maybe(x, y, s3, rt.maybe(x, y, s2, rt.maybe(x, y, s1, do_split(c, v, (2 * v : U32), (2 * v + 1 : U32), m))))

@unsafe
def rat.b(+c: U32, +v: U32, +x: F32, +y: F32, +s1: S, r: M & S) -> M:
  (m, +s2) = r
  rat.c(c, v, x, y, s1, s2, across(c, 2, m))

@unsafe
def rat.a(+c: U32, +v: U32, +x: F32, +y: F32, r: M & S) -> M:
  (m, +s1) = r
  rat.b(c, v, x, y, s1, across(c, 1, m))

# ripAndTentCavity mesh c (v, (x, y)) (2v, 2v + 1)
@unsafe
def rip_and_tent(+c: U32, +v: U32, +x: F32, +y: F32, m: M) -> M:
  rat.a(c, v, x, y, across(c, 0, m))


# The triangulation's state (DelaunayTriangulation)
# -------------------------------------------------

# A run of the done list: Run{al, s, l} is allVertices[s, s + l) if al, else
# d[s, s + l), d holding the winners of every round
type Run is Data:
  Run{al: Bool, s: U32, l: U32}

# allVertices, the nearest-neighbour points and their vertices (done), the
# losers, centers and winnerFlags of the round, d, the new losers, and the
# split's block counts
type X is Type:
  X{al: Array<U32>, np: Qt, nd: Array<U32>, los: Array<U32>, cen: Array<U32>, flg: Array<U32>, d: Array<U32>, nlo: Array<U32>, cl: Array<U32>, cr: Array<U32>}

type B is Type:
  B{m: M, x: X}

def x.mk2(al: Array<U32> & Array<U32>, np: Qt & Qt, nd: Array<U32> & Array<U32>, los: Array<U32> & Array<U32>, cen: Array<U32> & Array<U32>, flg: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>, nlo: Array<U32> & Array<U32>, cl: Array<U32> & Array<U32>, cr: Array<U32> & Array<U32>) -> X & X:
  (a0, a1) = al
  (p0, p1) = np
  (n0, n1) = nd
  (l0, l1) = los
  (c0, c1) = cen
  (f0, f1) = flg
  (d0, d1) = d
  (o0, o1) = nlo
  (x0, x1) = cl
  (y0, y1) = cr
  (X{a0, p0, n0, l0, c0, f0, d0, o0, x0, y0}, X{a1, p1, n1, l1, c1, f1, d1, o1, x1, y1})

def x.fork(x: X) -> X & X:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  x.mk2(Array.fork(U32, al), qt.fork(np), Array.fork(U32, nd), Array.fork(U32, los), Array.fork(U32, cen), Array.fork(U32, flg), Array.fork(U32, d), Array.fork(U32, nlo), Array.fork(U32, cl), Array.fork(U32, cr))

def x.join(a: X, b: X) -> X:
  X{a0, p0, n0, l0, c0, f0, d0, o0, x0, y0} = a
  X{a1, p1, n1, l1, c1, f1, d1, o1, x1, y1} = b
  X{Array.join(U32, a0, a1), qt.join(p0, p1), Array.join(U32, n0, n1), Array.join(U32, l0, l1), Array.join(U32, c0, c1), Array.join(U32, f0, f1), Array.join(U32, d0, d1), Array.join(U32, o0, o1), Array.join(U32, x0, x1), Array.join(U32, y0, y1)}

def b.mk2(fm: M & M, fx: X & X) -> B & B:
  (m0, m1) = fm
  (x0, x1) = fx
  (B{m0, x0}, B{m1, x1})

def b.fork(s: B) -> B & B:
  B{m, x} = s
  b.mk2(m.fork(m), x.fork(x))

def b.join(a: B, b: B) -> B:
  B{m0, x0} = a
  B{m1, x1} = b
  B{m.join(m0, m1), x.join(x0, x1)}

# reads and writes of X's arrays
def x.al(+i: U32, x: X) -> X & U32:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  pair.go(Array<U32>, U32, X & U32, al[i], a => +v => (X{a, np, nd, los, cen, flg, d, nlo, cl, cr}, v))

def x.nd(+i: U32, x: X) -> X & U32:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  pair.go(Array<U32>, U32, X & U32, nd[i], a => +v => (X{al, np, a, los, cen, flg, d, nlo, cl, cr}, v))

def x.los(+i: U32, x: X) -> X & U32:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  pair.go(Array<U32>, U32, X & U32, los[i], a => +v => (X{al, np, nd, a, cen, flg, d, nlo, cl, cr}, v))

def x.cen(+i: U32, x: X) -> X & U32:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  pair.go(Array<U32>, U32, X & U32, cen[i], a => +v => (X{al, np, nd, los, a, flg, d, nlo, cl, cr}, v))

def x.flg(+i: U32, x: X) -> X & U32:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  pair.go(Array<U32>, U32, X & U32, flg[i], a => +v => (X{al, np, nd, los, cen, a, d, nlo, cl, cr}, v))

def x.cl(+i: U32, x: X) -> X & U32:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  pair.go(Array<U32>, U32, X & U32, cl[i], a => +v => (X{al, np, nd, los, cen, flg, d, nlo, a, cr}, v))

def x.cr(+i: U32, x: X) -> X & U32:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  pair.go(Array<U32>, U32, X & U32, cr[i], a => +v => (X{al, np, nd, los, cen, flg, d, nlo, cl, a}, v))

def x.sal(+i: U32, +v: U32, x: X) -> X:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  X{al[i] <- v, np, nd, los, cen, flg, d, nlo, cl, cr}

def x.scen(+i: U32, +v: U32, x: X) -> X:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  X{al, np, nd, los, cen[i] <- v, flg, d, nlo, cl, cr}

def x.sflg(+i: U32, +v: U32, x: X) -> X:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  X{al, np, nd, los, cen, flg[i] <- v, d, nlo, cl, cr}

def x.sd(+i: U32, +v: U32, x: X) -> X:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  X{al, np, nd, los, cen, flg, d[i] <- v, nlo, cl, cr}

def x.snlo(+i: U32, +v: U32, x: X) -> X:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  X{al, np, nd, los, cen, flg, d, nlo[i] <- v, cl, cr}

def x.scl(+i: U32, +v: U32, x: X) -> X:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  X{al, np, nd, los, cen, flg, d, nlo, cl[i] <- v, cr}

def x.scr(+i: U32, +v: U32, x: X) -> X:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr[i] <- v}

def x.id.go(lo: Bool, +nl: U32, +rem: U32, +i: U32, x: X) -> X & U32:
  match lo:
    case True{}:
      x.los(i, x)
    case False{}:
      x.al((rem + i - nl : U32), x)

# vertsToInsert i: dsAppend (losers, newcomers), newcomers = allVertices[rem, ..)
def x.id(+nl: U32, +rem: U32, +i: U32, x: X) -> X & U32:
  x.id.go((i < nl : U32), nl, rem, i, x)

def nn.q2(b: Best, x: X) -> X & U32:
  match b:
    case Best{+bi, bd}:
      x.nd(bi, x)

def nn.q1(al: Array<U32>, nd: Array<U32>, los: Array<U32>, cen: Array<U32>, flg: Array<U32>, d: Array<U32>, nlo: Array<U32>, cl: Array<U32>, cr: Array<U32>, r: Qt & Best) -> X & U32:
  (np, b) = r
  nn.q2(b, X{al, np, nd, los, cen, flg, d, nlo, cl, cr})

# nearestSimplex's nn pt: the done vertex nearest to (x, y)
@unsafe
def nn.q(+tree: Tree, +px: F32, +py: F32, x: X) -> X & U32:
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  nn.q1(al, nd, los, cen, flg, d, nlo, cl, cr, search(none(), px, py, Best{none(), (1.0 / 0.0 : F32)}, tree, np))

# The rounds' environment: the number of losers retried, where the newcomers
# start in allVertices, the nearest-neighbour tree
type E is Data:
  E{nl: U32, rem: U32, tree: Tree}

# The reservations (SeqBasis.tabulate reserveGrain: centers)
# ---------------------------------------------------------

def rsv.fin(x: X, r: M & Bool) -> B:
  (m, b) = r
  B{m, x}

@unsafe
def rsv.c(+i: U32, +id: U32, +px: F32, +py: F32, x: X, r: M & U32) -> B:
  (m, +c) = r
  rsv.fin(x.scen(i, c, x), loop_perimeter(False{}, id, px, py, c, m))

@unsafe
def rsv.c0(+i: U32, +id: U32, +px: F32, +py: F32, x: X, r: M & U32) -> B:
  (m, +c0) = r
  rsv.c(i, id, px, py, x, fp(c0, 0, 0, px, py, m))

@unsafe
def rsv.nn(+i: U32, +id: U32, +px: F32, +py: F32, m: M, r: X & U32) -> B:
  (x, +v) = r
  rsv.c0(i, id, px, py, x, m.tov(v, m))

@unsafe
def rsv.pt(+tree: Tree, +i: U32, +id: U32, x: X, r: M & Pt) -> B:
  (m, q) = r
  match q:
    case Pt{+px, +py}:
      rsv.nn(i, id, px, py, m, nn.q(tree, px, py, x))

@unsafe
def rsv.id(+tree: Tree, +i: U32, m: M, r: X & U32) -> B:
  (x, +id) = r
  rsv.pt(tree, i, id, x, m.pt(id, m))

@unsafe
def rsv.one(+e: E, +i: U32, s: B) -> B:
  match e:
    case E{+nl, +rem, +tree}:
      B{m, x} = s
      rsv.id(tree, i, m, x.id(nl, rem, i, x))

@unsafe
def rsv.loop(k: Nat, +e: E, +i: U32, s: B) -> B:
  match k:
    case 0n:
      s
    case 1n+q:
      rsv.loop(q, e, (i + 1 : U32), rsv.one(e, i, s))

@unsafe
def rsv.body(+e: E, +lo: U32, +hi: U32, s: B) -> B:
  rsv.loop(U32.to_nat((hi - lo : U32)), e, lo, s)

# The checks (the first half of SeqBasis.tabulate ripAndTentGrain: winnerFlags)
# ----------------------------------------------------------------------------

def chk.fin(+i: U32, x: X, r: M & Bool) -> B:
  (m, w) = r
  B{m, x.sflg(i, Bool.to_u32(w), x)}

@unsafe
def chk.pt(+i: U32, +id: U32, +c: U32, x: X, r: M & Pt) -> B:
  (m, q) = r
  match q:
    case Pt{+px, +py}:
      chk.fin(i, x, loop_perimeter(True{}, id, px, py, c, m))

@unsafe
def chk.c(+i: U32, +id: U32, m: M, r: X & U32) -> B:
  (x, +c) = r
  chk.pt(i, id, c, x, m.pt(id, m))

@unsafe
def chk.id(+i: U32, m: M, r: X & U32) -> B:
  (x, +id) = r
  chk.c(i, id, m, x.cen(i, x))

@unsafe
def chk.one(+e: E, +i: U32, s: B) -> B:
  match e:
    case E{+nl, +rem, +tree}:
      B{m, x} = s
      chk.id(i, m, x.id(nl, rem, i, x))

@unsafe
def chk.loop(k: Nat, +e: E, +i: U32, s: B) -> B:
  match k:
    case 0n:
      s
    case 1n+q:
      chk.loop(q, e, (i + 1 : U32), chk.one(e, i, s))

@unsafe
def chk.body(+e: E, +lo: U32, +hi: U32, s: B) -> B:
  chk.loop(U32.to_nat((hi - lo : U32)), e, lo, s)

# The rip-and-tents of the winners (its second half)
# --------------------------------------------------

@unsafe
def rip.pt(+id: U32, +c: U32, x: X, r: M & Pt) -> B:
  (m, q) = r
  match q:
    case Pt{+px, +py}:
      B{rip_and_tent(c, id, px, py, m), x}

@unsafe
def rip.c(+id: U32, m: M, r: X & U32) -> B:
  (x, +c) = r
  rip.pt(id, c, x, m.pt(id, m))

@unsafe
def rip.id(+i: U32, m: M, r: X & U32) -> B:
  (x, +id) = r
  rip.c(id, m, x.cen(i, x))

@unsafe
def rip.go(w: Bool, +nl: U32, +rem: U32, +i: U32, m: M, x: X) -> B:
  match w:
    case True{}:
      rip.id(i, m, x.id(nl, rem, i, x))
    case False{}:
      B{m, x}

@unsafe
def rip.f(+nl: U32, +rem: U32, +i: U32, m: M, r: X & U32) -> B:
  (x, +f) = r
  rip.go(U32.is_eq(f, 1), nl, rem, i, m, x)

@unsafe
def rip.one(+e: E, +i: U32, s: B) -> B:
  match e:
    case E{+nl, +rem, +tree}:
      B{m, x} = s
      rip.f(nl, rem, i, m, x.flg(i, x))

@unsafe
def rip.loop(k: Nat, +e: E, +i: U32, s: B) -> B:
  match k:
    case 0n:
      s
    case 1n+q:
      rip.loop(q, e, (i + 1 : U32), rip.one(e, i, s))

@unsafe
def rip.body(+e: E, +lo: U32, +hi: U32, s: B) -> B:
  rip.loop(U32.to_nat((hi - lo : U32)), e, lo, s)

# Split.split (blocks of 2000): winners to d from dlen, losers to nlo. Its two
# parfor 1 loops over the blocks run sequentially here (see the README).
# ------------------------------------------------------------------

type SE is Data:
  SE{m: U32, nl: U32, rem: U32, dlen: U32}

def sp.lo(+b: U32) -> U32:
  (b * 2000 : U32)

def sp.hi(+b: U32, +m: U32) -> U32:
  U32.min(((b + 1) * 2000 : U32), m)

@unsafe
def sp.cnt.f(k: Nat, +b: U32, +i: U32, +l: U32, +rr: U32, r: X & U32) -> X:
  (x, +f) = r
  sp.cnt(k, b, (i + 1 : U32), (l + f : U32), (rr + 1 - f : U32), x)

@unsafe
def sp.cnt(k: Nat, +b: U32, +i: U32, +l: U32, +rr: U32, x: X) -> X:
  match k:
    case 0n:
      x.scr(b, rr, x.scl(b, l, x))
    case 1n+q:
      sp.cnt.f(q, b, i, l, rr, x.flg(i, x))

@unsafe
def sp.cnt.body(+e: SE, +b: U32, +hi: U32, s: B) -> B:
  match e:
    case SE{+m, +nl, +rem, +dlen}:
      B{mm, x} = s
      B{mm, sp.cnt(U32.to_nat((sp.hi(b, m) - sp.lo(b) : U32)), b, sp.lo(b), 0, 0, x)}

def sp.put(w: Bool, +dlen: U32, +l: U32, +rr: U32, +v: U32, x: X) -> X:
  match w:
    case True{}:
      x.sd((dlen + l : U32), v, x)
    case False{}:
      x.snlo(rr, v, x)

@unsafe
def sp.wr.v(k: Nat, +nl: U32, +rem: U32, +dlen: U32, +i: U32, +l: U32, +rr: U32, +f: U32, r: X & U32) -> X:
  (x, +v) = r
  sp.wr(k, nl, rem, dlen, (i + 1 : U32), (l + f : U32), (rr + 1 - f : U32), sp.put(U32.is_eq(f, 1), dlen, l, rr, v, x))

@unsafe
def sp.wr.f(k: Nat, +nl: U32, +rem: U32, +dlen: U32, +i: U32, +l: U32, +rr: U32, r: X & U32) -> X:
  (x, +f) = r
  sp.wr.v(k, nl, rem, dlen, i, l, rr, f, x.id(nl, rem, i, x))

@unsafe
def sp.wr(k: Nat, +nl: U32, +rem: U32, +dlen: U32, +i: U32, +l: U32, +rr: U32, x: X) -> X:
  match k:
    case 0n:
      x
    case 1n+q:
      sp.wr.f(q, nl, rem, dlen, i, l, rr, x.flg(i, x))

@unsafe
def sp.wr.r(+e: SE, +b: U32, +l: U32, r: X & U32) -> X:
  match e:
    case SE{+m, +nl, +rem, +dlen}:
      (x, +rr) = r
      sp.wr(U32.to_nat((sp.hi(b, m) - sp.lo(b) : U32)), nl, rem, dlen, sp.lo(b), l, rr, x)

@unsafe
def sp.wr.l(+e: SE, +b: U32, r: X & U32) -> X:
  (x, +l) = r
  sp.wr.r(e, b, l, x.cr(b, x))

@unsafe
def sp.wr.body(+e: SE, +b: U32, +hi: U32, s: B) -> B:
  B{mm, x} = s
  B{mm, sp.wr.l(e, b, x.cl(b, x))}

# the exclusive scan of a[0, k) in place; the total
@unsafe
def sp.scan.r(k: Nat, +i: U32, +t: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +v) = r
  sp.scan(k, (i + 1 : U32), (t + v : U32), a[i] <- t)

@unsafe
def sp.scan(k: Nat, +i: U32, +t: U32, a: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (a, t)
    case 1n+q:
      sp.scan.r(q, i, t, a[i])

# the split's result: the state, with the new losers as los (and the old ones
# as nlo), and the number of winners
@unsafe
def sp.wrote(+totl: U32, s: B) -> B & U32:
  B{m, x} = s
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  (B{m, X{al, np, nd, nlo, cen, flg, d, los, cl, cr}}, totl)

@unsafe
def sp.scr(+e: SE, +nb: U32, +totl: U32, m: M, al: Array<U32>, np: Qt, nd: Array<U32>, los: Array<U32>, cen: Array<U32>, flg: Array<U32>, d: Array<U32>, cl: Array<U32>, r: Array<U32> & U32) -> B & U32:
  (cr, +totr) = r
  sp.wrote(totl, sfor(~B, ~SE, ~sp.wr.body, e, 0, nb, B{m, X{al, np, nd, los, cen, flg, d, Array.new(U32, depth(totr), 0), cl, cr}}))

@unsafe
def sp.scl(+e: SE, +nb: U32, m: M, al: Array<U32>, np: Qt, nd: Array<U32>, los: Array<U32>, cen: Array<U32>, flg: Array<U32>, d: Array<U32>, cr: Array<U32>, r: Array<U32> & U32) -> B & U32:
  (cl, +totl) = r
  sp.scr(e, nb, totl, m, al, np, nd, los, cen, flg, d, cl, sp.scan(U32.to_nat(nb), 0, 0, cr))

@unsafe
def sp.counted(+e: SE, +nb: U32, s: B) -> B & U32:
  B{m, x} = s
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  sp.scl(e, nb, m, al, np, nd, los, cen, flg, d, cr, sp.scan(U32.to_nat(nb), 0, 0, cl))

# Split.split vertsToInsert winnerFlags, m elements
@unsafe
def split(+m: U32, +nl: U32, +rem: U32, +dlen: U32, s: B) -> B & U32:
  B{mm, x} = s
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  +nb = (1 + (m - 1) / 2000 : U32)
  +e = {SE{m, nl, rem, dlen} : SE}
  sp.counted(e, nb, sfor(~B, ~SE, ~sp.cnt.body, e, 0, nb, B{mm, X{al, np, nd, los, cen, flg, d, nlo, Array.new(U32, depth(nb), 0), Array.new(U32, depth(nb), 0)}}))


# buildNN done: the done points (Seq.map, grain 5000), then NN.makeTree 16
# -------------------------------------------------------------------------

type G is Type:
  G{p: Pts, nd: Array<U32>, np: Pts}

def g.mk2(fp: Pts & Pts, fd: Array<U32> & Array<U32>, fq: Pts & Pts) -> G & G:
  (p0, p1) = fp
  (d0, d1) = fd
  (q0, q1) = fq
  (G{p0, d0, q0}, G{p1, d1, q1})

def g.fork(g: G) -> G & G:
  G{p, nd, np} = g
  g.mk2(pts.fork(p), Array.fork(U32, nd), pts.fork(np))

def g.join(a: G, b: G) -> G:
  G{p0, d0, q0} = a
  G{p1, d1, q1} = b
  G{pts.join(p0, p1), Array.join(U32, d0, d1), pts.join(q0, q1)}

@unsafe
def ga.pt(k: Nat, +i: U32, nd: Array<U32>, np: Pts, r: At) -> G:
  Pts{xs, ys} = np
  At{p, +x, +y} = r
  ga.leaf(k, (i + 1 : U32), G{p, nd, Pts{Array.set(F32, xs, i, x), Array.set(F32, ys, i, y)}})

@unsafe
def ga.v(k: Nat, +i: U32, p: Pts, np: Pts, r: Array<U32> & U32) -> G:
  (nd, +v) = r
  ga.pt(k, i, nd, np, at(v, p))

@unsafe
def ga.leaf(k: Nat, +i: U32, g: G) -> G:
  match k:
    case 0n:
      g
    case 1n+q:
      G{p, nd, np} = g
      ga.v(q, i, p, np, nd[i])

@unsafe
def ga.body(+e: U32, +lo: U32, +hi: U32, g: G) -> G:
  ga.leaf(U32.to_nat((hi - lo : U32)), lo, g)

@unsafe
def mk.t5(+k: U32, +xl: F32, +yb: F32, +w: F32, idx: Array<U32>, a: Pts) -> Tree & Qt:
  build(0, 0, k, xl, yb, w, Qt{a, Array.new(U32, depth(k), 0)}, idx)

@unsafe
def mk.t4(+k: U32, lo: Pt, hi: Pt, d: Pts) -> Tree & Qt:
  match lo hi:
    case Pt{+xl, +yb} Pt{+xr, +yt}:
      mk.t5(k, xl, yb, fmax((xr - xl : F32), (yt - yb : F32)), iota(0, k, Array.new(U32, depth(k), 0)), d)

@unsafe
def mk.t3(+k: U32, lo: Pt, f: Pts & Pts) -> Tree & Qt:
  (c, d) = f
  mk.t4(k, lo, box(0, k, True{}, c), d)

@unsafe
def mk.t2(+k: U32, a: Pts, f: Pts & Pts) -> Tree & Qt:
  (b, c) = f
  mk.t3(k, box(0, k, False{}, a), pts.fork(c))

@unsafe
def mk.t1(+k: U32, f: Pts & Pts) -> Tree & Qt:
  (a, b) = f
  mk.t2(k, a, pts.fork(b))

# NN.makeTree 16 np (k points): the tree, and its points and leaf vertices
@unsafe
def mk.tree(+k: U32, np: Pts) -> Tree & Qt:
  mk.t1(k, pts.fork(np))

def b.nn.t(p: Pts, tri: Array<U32>, tov: Array<U32>, res: Array<U32>, al: Array<U32>, nd: Array<U32>, los: Array<U32>, cen: Array<U32>, flg: Array<U32>, d: Array<U32>, nlo: Array<U32>, cl: Array<U32>, cr: Array<U32>, r: Tree & Qt) -> B & Tree:
  (tree, np) = r
  (B{M{p, tri, tov, res}, X{al, np, nd, los, cen, flg, d, nlo, cl, cr}}, tree)

@unsafe
def b.nn.g(+k: U32, tri: Array<U32>, tov: Array<U32>, res: Array<U32>, al: Array<U32>, los: Array<U32>, cen: Array<U32>, flg: Array<U32>, d: Array<U32>, nlo: Array<U32>, cl: Array<U32>, cr: Array<U32>, g: G) -> B & Tree:
  G{p, nd, np} = g
  b.nn.t(p, tri, tov, res, al, nd, los, cen, flg, d, nlo, cl, cr, mk.tree(k, np))

# buildNN over nd[0, k): the new state (with the new points np) and the tree
@unsafe
def b.nn(+k: U32, s: B) -> B & Tree:
  B{m, x} = s
  M{p, tri, tov, res} = m
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  b.nn.g(k, tri, tov, res, al, los, cen, flg, d, nlo, cl, cr, pfor(~G, ~U32, ~g.fork, ~g.join, ~ga.body, 0, 5000, 0, k, G{p, nd, Pts{Array.new(F32, depth(k), 0.0), Array.new(F32, depth(k), 0.0)}}))

def b.take2(m: M, np: Qt, los: Array<U32>, cen: Array<U32>, flg: Array<U32>, d: Array<U32>, nlo: Array<U32>, cl: Array<U32>, cr: Array<U32>, r: Array<U32> & Array<U32>) -> B:
  (a1, a2) = r
  B{m, X{a1, np, a2, los, cen, flg, d, nlo, cl, cr}}

# done = Seq.take allVertices numDone: nd becomes a handle to allVertices
def b.take(s: B) -> B:
  B{m, x} = s
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  b.take2(m, np, los, cen, flg, d, nlo, cl, cr, Array.fork(U32, al))

# fresh centers and winnerFlags for m points
def b.fresh(+m: U32, s: B) -> B:
  B{mm, x} = s
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  B{mm, X{al, np, nd, los, Array.new(U32, depth(m), 0), Array.new(U32, depth(m), 0), d, nlo, cl, cr}}

# shouldRebuild numNextRebuild numDone
def rebuild(+next: U32, +done: U32, +lim: U32) -> Bool:
  (done >= next : U32) && (done <= lim : U32)

# Real.ceil (Real.fromInt numNextRebuild * nnRebuildFactor)
def next10(+next: U32) -> U32:
  F32.to_u32(F32.ceil((U32.to_f32(next) * 10.0 : F32)))

# Real.round: to nearest, ties to even (x >= 0)
def rround(+x: F32) -> U32:
  +f = F32.floor(x)
  +d = (x - f : F32)
  +r = F32.to_u32(f)
  (r + Bool.to_u32((d > 0.5 : F32) || (F32.is_eq(d, 0.5) && U32.is_eq((r .&. 1 : U32), 1))) : U32)

# smallLoop: single inserts until 10000 points are in
# ----------------------------------------------------

type SR is Data:
  SR{done: U32, next: U32, tree: Tree}

@unsafe
def small.re(+n: U32, +lim: U32, +done: U32, +next: U32, r: B & Tree) -> B & SR:
  (s, tree) = r
  small(n, lim, done, next, tree, s)

@unsafe
def small.rb(rb: Bool, +n: U32, +lim: U32, +done: U32, +next: U32, +tree: Tree, s: B) -> B & SR:
  match rb:
    case True{}:
      small.re(n, lim, done, next10(next), b.nn(done, b.take(s)))
    case False{}:
      small(n, lim, done, next, tree, s)

@unsafe
def small.c(+n: U32, +lim: U32, +done: U32, +next: U32, +tree: Tree, +id: U32, +px: F32, +py: F32, x: X, r: M & U32) -> B & SR:
  (m, +c) = r
  +d1 = (done + 1 : U32)
  small.rb(rebuild(next, d1, lim), n, lim, d1, next, tree, B{rip_and_tent(c, id, px, py, m), x})

@unsafe
def small.c0(+n: U32, +lim: U32, +done: U32, +next: U32, +tree: Tree, +id: U32, +px: F32, +py: F32, x: X, r: M & U32) -> B & SR:
  (m, +c0) = r
  small.c(n, lim, done, next, tree, id, px, py, x, fp(c0, 0, 0, px, py, m))

@unsafe
def small.nn(+n: U32, +lim: U32, +done: U32, +next: U32, +tree: Tree, +id: U32, +px: F32, +py: F32, m: M, r: X & U32) -> B & SR:
  (x, +v) = r
  small.c0(n, lim, done, next, tree, id, px, py, x, m.tov(v, m))

@unsafe
def small.pt(+n: U32, +lim: U32, +done: U32, +next: U32, +tree: Tree, +id: U32, x: X, r: M & Pt) -> B & SR:
  (m, q) = r
  match q:
    case Pt{+px, +py}:
      small.nn(n, lim, done, next, tree, id, px, py, m, nn.q(tree, px, py, x))

@unsafe
def small.id(+n: U32, +lim: U32, +done: U32, +next: U32, +tree: Tree, m: M, r: X & U32) -> B & SR:
  (x, +id) = r
  small.pt(n, lim, done, next, tree, id, x, m.pt(id, m))

@unsafe
def small.go(stop: Bool, +n: U32, +lim: U32, +done: U32, +next: U32, +tree: Tree, s: B) -> B & SR:
  match stop:
    case True{}:
      (s, SR{done, next, tree})
    case False{}:
      B{m, x} = s
      small.id(n, lim, done, next, tree, m, x.al(done, x))

@unsafe
def small(+n: U32, +lim: U32, +done: U32, +next: U32, +tree: Tree, s: B) -> B & SR:
  small.go((done >= init.threshold() : U32) || U32.is_eq(done, n), n, lim, done, next, tree, s)

# initialThreshold
def init.threshold() -> U32:
  10000

# Seq.flatten (Seq.fromList done): blocks of 5000 in parallel (parfor 1)
# -------------------------------------------------------------------

type FL is Type:
  FL{al: Array<U32>, d: Array<U32>, f: Array<U32>}

def fl.mk2(fa: Array<U32> & Array<U32>, fd: Array<U32> & Array<U32>, ff: Array<U32> & Array<U32>) -> FL & FL:
  (a0, a1) = fa
  (d0, d1) = fd
  (f0, f1) = ff
  (FL{a0, d0, f0}, FL{a1, d1, f1})

def fl.fork(s: FL) -> FL & FL:
  FL{al, d, f} = s
  fl.mk2(Array.fork(U32, al), Array.fork(U32, d), Array.fork(U32, f))

def fl.join(a: FL, b: FL) -> FL:
  FL{a0, d0, f0} = a
  FL{a1, d1, f1} = b
  FL{Array.join(U32, a0, a1), Array.join(U32, d0, d1), Array.join(U32, f0, f1)}

type FE is Data:
  FE{runs: List<&2, Run>, tot: U32}

def fl.put.a(+pos: U32, d: Array<U32>, f: Array<U32>, r: Array<U32> & U32) -> FL:
  (al, +v) = r
  FL{al, d, f[pos] <- v}

def fl.put.d(+pos: U32, al: Array<U32>, f: Array<U32>, r: Array<U32> & U32) -> FL:
  (d, +v) = r
  FL{al, d, f[pos] <- v}

# f[pos] = (if fromAl then allVertices else d)[i]
def fl.put(fromal: Bool, +i: U32, +pos: U32, s: FL) -> FL:
  match fromal:
    case True{}:
      FL{al, d, f} = s
      fl.put.a(pos, d, f, al[i])
    case False{}:
      FL{al, d, f} = s
      fl.put.d(pos, al, f, d[i])

@unsafe
def fl.next(k: Nat, rest: List<&2, Run>, +pos: U32, s: FL) -> FL:
  match rest:
    case Nil{}:
      s
    case Con{r, rs}:
      match r:
        case Run{+al, +st, +l}:
          fl.copy(k, al, st, l, 0, rs, pos, s)

@unsafe
def fl.copy.c(avail: Bool, q: Nat, +al: Bool, +st: U32, +l: U32, +j: U32, rest: List<&2, Run>, +pos: U32, s: FL) -> FL:
  match avail:
    case True{}:
      fl.copy(q, al, st, l, (j + 1 : U32), rest, (pos + 1 : U32), fl.put(al, (st + j : U32), pos, s))
    case False{}:
      fl.next(1n+q, rest, pos, s)

# copy k elements to f from pos, from the run (al, st, l) at j, then the rest
@unsafe
def fl.copy(k: Nat, +al: Bool, +st: U32, +l: U32, +j: U32, rest: List<&2, Run>, +pos: U32, s: FL) -> FL:
  match k:
    case 0n:
      s
    case 1n+q:
      fl.copy.c((j < l : U32), q, al, st, l, j, rest, pos, s)

@unsafe
def fl.seek.go(here: Bool, k: Nat, +al: Bool, +st: U32, +l: U32, rest: List<&2, Run>, +o: U32, +lo: U32, s: FL) -> FL:
  match here:
    case True{}:
      fl.copy(k, al, st, l, (lo - o : U32), rest, lo, s)
    case False{}:
      fl.seek(k, rest, (o + l : U32), lo, s)

# the run holding output position lo (the runs start at o)
@unsafe
def fl.seek(k: Nat, rs: List<&2, Run>, +o: U32, +lo: U32, s: FL) -> FL:
  match rs:
    case Nil{}:
      s
    case Con{r, rest}:
      match r:
        case Run{+al, +st, +l}:
          fl.seek.go((lo < (o + l : U32) : U32), k, al, st, l, rest, o, lo, s)

@unsafe
def fl.body(+e: FE, +b: U32, +hi: U32, s: FL) -> FL:
  match e:
    case FE{+runs, +tot}:
      +lo = (b * 5000 : U32)
      fl.seek(U32.to_nat((U32.min((lo + 5000 : U32), tot) - lo : U32)), runs, 0, lo, s)

def fl.done2(m: M, al: Array<U32>, np: Qt, los: Array<U32>, cen: Array<U32>, flg: Array<U32>, nlo: Array<U32>, cl: Array<U32>, cr: Array<U32>, r: Array<U32> & Array<U32>) -> B:
  (f1, f2) = r
  B{m, X{al, np, f2, los, cen, flg, f1, nlo, cl, cr}}

def fl.done(m: M, np: Qt, los: Array<U32>, cen: Array<U32>, flg: Array<U32>, nlo: Array<U32>, cl: Array<U32>, cr: Array<U32>, s: FL) -> B:
  FL{al, d, f} = s
  fl.done2(m, al, np, los, cen, flg, nlo, cl, cr, Array.fork(U32, f))

# the done runs (tot vertices) flattened into a new d of n slots; nd is a handle to it
@unsafe
def flatten(+n: U32, +tot: U32, +runs: List<&2, Run>, s: B) -> B:
  B{m, x} = s
  X{al, np, nd, los, cen, flg, d, nlo, cl, cr} = x
  fl.done(m, np, los, cen, flg, nlo, cl, cr, pfor(~FL, ~FE, ~fl.fork, ~fl.join, ~fl.body, FE{runs, tot}, 1, 0, (1 + (tot - 1) / 5000 : U32), FL{al, d, Array.new(U32, depth(n), 0)}))


# T.copy (Topology2D.copy, copyData): parfor 10000 over the triangles'
# vertices, their neighbours, and triangleOfVertex, into fresh arrays
# -----------------------------------------------------------------------

type CP is Type:
  CP{tri: Array<U32>, tov: Array<U32>, t2: Array<U32>, v2: Array<U32>}

def cp.mk2(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>) -> CP & CP:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (CP{a0, b0, c0, d0}, CP{a1, b1, c1, d1})

def cp.fork(s: CP) -> CP & CP:
  CP{tri, tov, t2, v2} = s
  cp.mk2(Array.fork(U32, tri), Array.fork(U32, tov), Array.fork(U32, t2), Array.fork(U32, v2))

def cp.join(a: CP, b: CP) -> CP:
  CP{a0, b0, c0, d0} = a
  CP{a1, b1, c1, d1} = b
  CP{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1)}

# t2[k] = tri[k]
def cp.one.r(+k: U32, tov: Array<U32>, t2: Array<U32>, v2: Array<U32>, q: Array<U32> & U32) -> CP:
  (tri, +v) = q
  CP{tri, tov, t2[k] <- v, v2}

def cp.one(+k: U32, s: CP) -> CP:
  CP{tri, tov, t2, v2} = s
  cp.one.r(k, tov, t2, v2, tri[k])

def cp.tl(k: Nat, +off: U32, +t: U32, s: CP) -> CP:
  match k:
    case 0n:
      s
    case 1n+q:
      +b = (8 * t + off : U32)
      cp.tl(q, off, (t + 1 : U32), cp.one((b + 2 : U32), cp.one((b + 1 : U32), cp.one(b, s))))

# the vertices (off 0) or the neighbours (off 4) of the triangles [lo, hi)
def cp.tbody(+off: U32, +lo: U32, +hi: U32, s: CP) -> CP:
  cp.tl(U32.to_nat((hi - lo : U32)), off, lo, s)

def cp.vone.r(+k: U32, tri: Array<U32>, t2: Array<U32>, v2: Array<U32>, q: Array<U32> & U32) -> CP:
  (tov, +v) = q
  CP{tri, tov, t2, v2[k] <- v}

def cp.vone(+k: U32, s: CP) -> CP:
  CP{tri, tov, t2, v2} = s
  cp.vone.r(k, tri, t2, v2, tov[k])

def cp.vl(k: Nat, +v: U32, s: CP) -> CP:
  match k:
    case 0n:
      s
    case 1n+q:
      cp.vl(q, (v + 1 : U32), cp.vone(v, s))

def cp.vbody(+e: U32, +lo: U32, +hi: U32, s: CP) -> CP:
  cp.vl(U32.to_nat((hi - lo : U32)), lo, s)

def cp.fin(p: Pts, res: Array<U32>, s: CP) -> M & (Array<U32> & Array<U32>):
  CP{tri, tov, t2, v2} = s
  (M{p, tri, tov, res}, (t2, v2))

# T.copy mesh, nt triangles and nv vertices: the mesh, and the copies of tri and tov
@unsafe
def mesh.copy(+nt: U32, +nv: U32, m: M) -> M & (Array<U32> & Array<U32>):
  M{p, tri, tov, res} = m
  cp.fin(p, res, pfor(~CP, ~U32, ~cp.fork, ~cp.join, ~cp.tbody, 4, 10000, 0, nt, pfor(~CP, ~U32, ~cp.fork, ~cp.join, ~cp.tbody, 0, 10000, 0, nt, pfor(~CP, ~U32, ~cp.fork, ~cp.join, ~cp.vbody, 0, 10000, 0, nv, CP{tri, tov, Array.new(U32, depth((8 * nt : U32)), 0), Array.new(U32, depth(nv), 0)}))))

# findCavity mesh center (x, y): the simplices of the cavity, in List.rev order
# ---------------------------------------------------------------------------

@unsafe
def fc.loop(+x: F32, +y: F32, +t: U32, +i: U32, acc: List<&2, S>, m: M) -> M & List<&2, S>:
  fc.in(x, y, t, i, acc, in_circle(t, x, y, m))

@unsafe
def fc.in(+x: F32, +y: F32, +t: U32, +i: U32, acc: List<&2, S>, r: M & Bool) -> M & List<&2, S>:
  (m, inside) = r
  match inside:
    case True{}:
      fc.next(x, y, t, mod3((i + 2 : U32)), fc.across(x, y, t, mod3((i + 1 : U32)), S{t, i} <> acc, m))
    case False{}:
      (m, acc)

@unsafe
def fc.ac.go(isnone: Bool, +x: F32, +y: F32, +tp: U32, +ip: U32, acc: List<&2, S>, m: M) -> M & List<&2, S>:
  match isnone:
    case True{}:
      (m, acc)
    case False{}:
      fc.loop(x, y, tp, ip, acc, m)

@unsafe
def fc.ac(+x: F32, +y: F32, acc: List<&2, S>, r: M & S) -> M & List<&2, S>:
  (m, s) = r
  match s:
    case S{+tp, +ip}:
      fc.ac.go(U32.is_eq(tp, none()), x, y, tp, ip, acc, m)

# loopAcross simps (t, i)
@unsafe
def fc.across(+x: F32, +y: F32, +t: U32, +i: U32, acc: List<&2, S>, m: M) -> M & List<&2, S>:
  fc.ac(x, y, acc, across(t, i, m))

@unsafe
def fc.next(+x: F32, +y: F32, +t: U32, +i: U32, r: M & List<&2, S>) -> M & List<&2, S>:
  (m, acc) = r
  fc.across(x, y, t, i, acc, m)

def fc.rev(r: M & List<&2, S>) -> M & List<&2, S>:
  (m, acc) = r
  (m, List.reverse(&2, S, acc))

@unsafe
def find_cavity(+c: U32, +x: F32, +y: F32, m: M) -> M & List<&2, S>:
  fc.rev(fc.next(x, y, c, 2, fc.next(x, y, c, 1, fc.across(x, y, c, 0, [], m))))

# The winners' cavities (SeqBasis.tabFilter ripAndTentGrain): each block's
# cavities, in order, in a rope
# --------------------------------------------------------------------------

# a winner's point and cavity (center, simplices)
type Cav is Data:
  Cav{x: F32, y: F32, c: U32, ss: List<&2, S>}

type Cavs is Data:
  CNil{}
  CLst{l: List<&2, Cav>}
  CCat{a: Cavs, b: Cavs}

type BC is Type:
  BC{s: B, c: Cavs}

def bc.mk2(f: B & B, c: Cavs) -> BC & BC:
  (s0, s1) = f
  (BC{s0, c}, BC{s1, CNil{}})

def bc.fork(q: BC) -> BC & BC:
  BC{s, c} = q
  bc.mk2(b.fork(s), c)

def bc.join(l: BC, r: BC) -> BC:
  BC{s0, c0} = l
  BC{s1, c1} = r
  BC{b.join(s0, s1), CCat{c0, c1}}

@unsafe
def cav.fin(q: Nat, +nl: U32, +rem: U32, +j: U32, acc: List<&2, Cav>, +px: F32, +py: F32, +c: U32, x: X, r: M & List<&2, S>) -> B & List<&2, Cav>:
  (m, ss) = r
  cav.loop(q, nl, rem, j, Cav{px, py, c, ss} <> acc, B{m, x})

@unsafe
def cav.pt(q: Nat, +nl: U32, +rem: U32, +j: U32, acc: List<&2, Cav>, +c: U32, x: X, r: M & Pt) -> B & List<&2, Cav>:
  (m, pp) = r
  match pp:
    case Pt{+px, +py}:
      cav.fin(q, nl, rem, j, acc, px, py, c, x, find_cavity(c, px, py, m))

@unsafe
def cav.c(q: Nat, +nl: U32, +rem: U32, +j: U32, acc: List<&2, Cav>, +id: U32, m: M, r: X & U32) -> B & List<&2, Cav>:
  (x, +c) = r
  cav.pt(q, nl, rem, j, acc, c, x, m.pt(id, m))

@unsafe
def cav.id(q: Nat, +nl: U32, +rem: U32, +j: U32, acc: List<&2, Cav>, m: M, r: X & U32) -> B & List<&2, Cav>:
  (x, +id) = r
  cav.c(q, nl, rem, j, acc, id, m, x.cen(j, x))

@unsafe
def cav.go(w: Bool, q: Nat, +nl: U32, +rem: U32, +j: U32, acc: List<&2, Cav>, m: M, x: X) -> B & List<&2, Cav>:
  match w:
    case True{}:
      cav.id(q, nl, rem, j, acc, m, x.id(nl, rem, j, x))
    case False{}:
      cav.loop(q, nl, rem, j, acc, B{m, x})

@unsafe
def cav.f(q: Nat, +nl: U32, +rem: U32, +j: U32, acc: List<&2, Cav>, m: M, r: X & U32) -> B & List<&2, Cav>:
  (x, +f) = r
  cav.go(U32.is_eq(f, 1), q, nl, rem, j, acc, m, x)

# the points i - 1, i - 2, ..., down k of them, consed onto acc (so in order)
@unsafe
def cav.loop(k: Nat, +nl: U32, +rem: U32, +i: U32, acc: List<&2, Cav>, s: B) -> B & List<&2, Cav>:
  match k:
    case 0n:
      (s, acc)
    case 1n+q:
      B{m, x} = s
      cav.f(q, nl, rem, (i - 1 : U32), acc, m, x.flg((i - 1 : U32), x))

def cav.done(c: Cavs, r: B & List<&2, Cav>) -> BC:
  (s, l) = r
  BC{s, CCat{c, CLst{l}}}

@unsafe
def cav.body(+e: E, +lo: U32, +hi: U32, q: BC) -> BC:
  match e:
    case E{+nl, +rem, +tree}:
      BC{s, c} = q
      cav.done(c, cav.loop(U32.to_nat((hi - lo : U32)), nl, rem, hi, [], s))

# The rounds (DelaunayTriangulation's loop), recording the steps: each round's
# copy of the mesh and its winners' cavities, newest first
# ---------------------------------------------------------------------------

type Step is Type:
  Step{tri: Array<U32>, tov: Array<U32>, cavs: Cavs}

type RR is Type:
  RR{s: B, rnd: U32, st: List<&1, Step>}

@unsafe
def rounds.re(+n: U32, +mb: U32, +lim: U32, +done: U32, +next: U32, +rnd: U32, +nl: U32, +rem: U32, st: List<&1, Step>, r: B & Tree) -> RR:
  (s, tree) = r
  rounds(n, mb, lim, done, next, rnd, nl, rem, done, [Run{False{}, 0, done}], tree, st, s)

@unsafe
def rounds.rb(rb: Bool, +n: U32, +mb: U32, +lim: U32, +done: U32, +next: U32, +rnd: U32, +nl: U32, +rem: U32, +dlen: U32, +runs: List<&2, Run>, +tree: Tree, st: List<&1, Step>, s: B) -> RR:
  match rb:
    case True{}:
      rounds.re(n, mb, lim, done, next10(next), rnd, nl, rem, st, b.nn(done, flatten(n, done, runs, s)))
    case False{}:
      rounds(n, mb, lim, done, next, rnd, nl, rem, dlen, runs, tree, st, s)

@unsafe
def rounds.split(+n: U32, +mb: U32, +lim: U32, +done: U32, +next: U32, +rnd: U32, +mm: U32, +rem: U32, +dlen: U32, +runs: List<&2, Run>, +tree: Tree, st: List<&1, Step>, r: B & U32) -> RR:
  (s, +nw) = r
  +done2 = (done + nw : U32)
  rounds.rb(rebuild(next, done2, lim), n, mb, lim, done2, next, (rnd + 1 : U32), (mm - nw : U32), rem, (dlen + nw : U32), Run{False{}, dlen, nw} <> runs, tree, st, s)

# the cavities found: the rip-and-tents, the split, the step recorded
@unsafe
def rounds.cav(+n: U32, +mb: U32, +lim: U32, +done: U32, +next: U32, +rnd: U32, +mm: U32, +nl: U32, +rem: U32, +add: U32, +dlen: U32, +runs: List<&2, Run>, +tree: Tree, +e: E, st: List<&1, Step>, t2: Array<U32>, v2: Array<U32>, r: BC) -> RR:
  BC{s, cavs} = r
  rounds.split(n, mb, lim, done, next, rnd, mm, (rem + add : U32), dlen, runs, tree, Step{t2, v2, cavs} <> st, split(mm, nl, rem, dlen, pfor(~B, ~E, ~b.fork, ~b.join, ~rip.body, e, 20, 0, mm, s)))

# the mesh copied: the reservations, the checks, the winners' cavities
@unsafe
def rounds.copied(+n: U32, +mb: U32, +lim: U32, +done: U32, +next: U32, +rnd: U32, +mm: U32, +nl: U32, +rem: U32, +add: U32, +dlen: U32, +runs: List<&2, Run>, +tree: Tree, +e: E, st: List<&1, Step>, x: X, r: M & (Array<U32> & Array<U32>)) -> RR:
  (m, c) = r
  (t2, v2) = c
  rounds.cav(n, mb, lim, done, next, rnd, mm, nl, rem, add, dlen, runs, tree, e, st, t2, v2, pfor(~BC, ~E, ~bc.fork, ~bc.join, ~cav.body, e, 20, 0, mm, BC{pfor(~B, ~E, ~b.fork, ~b.join, ~chk.body, e, 20, 0, mm, pfor(~B, ~E, ~b.fork, ~b.join, ~rsv.body, e, 20, 0, mm, b.fresh(mm, B{m, x}))), CNil{}}))

@unsafe
def rounds.go(fin: Bool, +n: U32, +mb: U32, +lim: U32, +done: U32, +next: U32, +rnd: U32, +nl: U32, +rem: U32, +dlen: U32, +runs: List<&2, Run>, +tree: Tree, st: List<&1, Step>, s: B) -> RR:
  match fin:
    case True{}:
      RR{s, rnd, st}
    case False{}:
      B{m, x} = s
      +tot = (nl + n - rem : U32)
      +des = U32.min(mb, U32.min(tot, (1 + rround((U32.to_f32(done) * 0.035 : F32)) : U32)))
      +add = wpick((des <= nl : U32), 0, U32.min((des - nl : U32), (n - rem : U32)))
      +mm = (nl + add : U32)
      rounds.copied(n, mb, lim, done, next, rnd, mm, nl, rem, add, dlen, runs, tree, {E{nl, rem, tree} : E}, st, x, mesh.copy((2 * n + 8 : U32), (n + 10 : U32), m))

@unsafe
def rounds(+n: U32, +mb: U32, +lim: U32, +done: U32, +next: U32, +rnd: U32, +nl: U32, +rem: U32, +dlen: U32, +runs: List<&2, Run>, +tree: Tree, st: List<&1, Step>, s: B) -> RR:
  rounds.go(U32.is_eq(done, n), n, mb, lim, done, next, rnd, nl, rem, dlen, runs, tree, st, s)
# The initial mesh (generateBoundary, initialMeshWithBoundaryCircle)
# ------------------------------------------------------------------

# Seq.reduce minCoords (or maxCoords) p0 over the points: blocks of 5000
type BE is Data:
  BE{n: U32, up: Bool, x0: F32, y0: F32}

@unsafe
def bnd.leaf(+e: BE, +b: U32, p: Pts) -> Pt:
  match e:
    case BE{+n, +up, +x0, +y0}:
      +lo = (b * 5000 : U32)
      box.loop(U32.to_nat((U32.min((lo + 5000 : U32), n) - lo : U32)), lo, up, Pt{x0, y0}, p)

def bnd.pts(k: Nat, +i: U32, +n: U32, +cx: F32, +cy: F32, +r: F32, p: Pts) -> Pts:
  match k:
    case 0n:
      p
    case 1n+q:
      Pts{xs, ys} = p
      +a = (2.0 * F32.pi() * (U32.to_f32(i) / 10.0) : F32)
      bnd.pts(q, (i + 1 : U32), n, cx, cy, r, Pts{Array.set(F32, xs, (n + i : U32), (cx + r * F32.cos(a) : F32)), Array.set(F32, ys, (n + i : U32), (cy + r * F32.sin(a) : F32))})

# the 10 boundary points on the circle of radius 10 |max - min| around the box's center
def boundary(+n: U32, lo: Pt, hi: Pt, p: Pts) -> Pts:
  match lo hi:
    case Pt{+lx, +ly} Pt{+hx, +hy}:
      +dx = (hx - lx : F32)
      +dy = (hy - ly : F32)
      +size = F32.sqrt((dx * dx + dy * dy : F32))
      +radius = (10.0 * size : F32)
      bnd.pts(10n, 0, n, (lx + 0.5 * dx : F32), (ly + 0.5 * dy : F32), radius, p)

def tov.v(+n: U32, +v: U32) -> U32:
  +k = (v - n : U32)
  wpick((v < n : U32), none(), wpick((k < 2 : U32), (2 * n : U32), (2 * n + k - 2 : U32)))

def tov.leaf(k: Nat, +n: U32, +v: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+q:
      tov.leaf(q, n, (v + 1 : U32), a[v] <- tov.v(n, v))

def tov.body(+n: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  tov.leaf(U32.to_nat((hi - lo : U32)), n, lo, a)

type TE is Data:
  TE{n: U32, nb: Bool}

def put3(+k: U32, +a: U32, +b: U32, +c: U32, arr: Array<U32>) -> Array<U32>:
  ((arr[k] <- a)[(k + 1 : U32)] <- b)[(k + 2 : U32)] <- c

# verticesOfTriangle t (nb False) or neighborsOfTriangle t (nb True)
def tri.one(nb: Bool, +n: U32, +t: U32, arr: Array<U32>) -> Array<U32>:
  match nb:
    case False{}:
      +inner = (t < (2 * n : U32) : U32)
      +j = (t - n : U32)
      put3((8 * t : U32), wpick(inner, none(), (j + 1 : U32)), wpick(inner, none(), (j + 2 : U32)), wpick(inner, none(), n), arr)
    case True{}:
      +inner = (t < (2 * n : U32) : U32)
      put3((8 * t + 4 : U32), wpick(inner || U32.is_eq(t, (2 * n : U32)), none(), (t - 1 : U32)), none(), wpick(inner || U32.is_eq(t, (2 * n + 7 : U32)), none(), (t + 1 : U32)), arr)

def tri.leaf(k: Nat, +e: TE, +t: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+q:
      match e:
        case TE{+n, +nb}:
          tri.leaf(q, TE{n, nb}, (t + 1 : U32), tri.one(nb, n, t, a))

def tri.body(+e: TE, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  tri.leaf(U32.to_nat((hi - lo : U32)), e, lo, a)

def fill.leaf(k: Nat, +z: U32, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+q:
      fill.leaf(q, z, (i + 1 : U32), a[i] <- (i * (1 - z) : U32))

# a[i] = i (z = 0) or ~1 (reserved: 0, z = 1)
def fill.body(+z: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  fill.leaf(U32.to_nat((hi - lo : U32)), z, lo, a)


# MeshToImage.toImage: one frame
# ------------------------------

# A color (Color.color): red, green, blue, alpha. A frame's colors are 4 F32 a
# pixel in one array (pixel k at 4k .. 4k + 3).
type Col is Data:
  Col{r: F32, g: F32, b: F32, a: F32}

def fa.split(a: Array<F32>) -> Array<F32> & Array<F32>:
  Array.fork(F32, a)

def fa.join(a: Array<F32>, b: Array<F32>) -> Array<F32>:
  Array.join(F32, a, b)

def rd4.a(+r: F32, +g: F32, +b: F32, q: Array<F32> & F32) -> Array<F32> & Col:
  (b3, +a) = q
  (b3, Col{r, g, b, a})

def rd4.b(+k: U32, +r: F32, +g: F32, q: Array<F32> & F32) -> Array<F32> & Col:
  (b2, +b) = q
  rd4.a(r, g, b, Array.get(F32, b2, (k + 3 : U32)))

def rd4.g(+k: U32, +r: F32, q: Array<F32> & F32) -> Array<F32> & Col:
  (b1, +g) = q
  rd4.b(k, r, g, Array.get(F32, b1, (k + 2 : U32)))

def rd4.r(+k: U32, q: Array<F32> & F32) -> Array<F32> & Col:
  (b0, +r) = q
  rd4.g(k, r, Array.get(F32, b0, (k + 1 : U32)))

# the color at k
def rd4(+k: U32, buf: Array<F32>) -> Array<F32> & Col:
  rd4.r(k, Array.get(F32, buf, k))

def wr4(+k: U32, c: Col, buf: Array<F32>) -> Array<F32>:
  match c:
    case Col{+r, +g, +b, +a}:
      Array.set(F32, Array.set(F32, Array.set(F32, Array.set(F32, buf, k, r), (k + 1 : U32), g), (k + 2 : U32), b), (k + 3 : U32), a)

def ovc.go(tiny: Bool, +al: F32, +fr: F32, +fgr: F32, +fb: F32, +fa: F32, +br: F32, +bgr: F32, +bb: F32, +ba: F32) -> Col:
  match tiny:
    case True{}:
      Col{0.0, 0.0, 0.0, al}
    case False{}:
      Col{(((fr * fa) / al) + (((br * ba) * (1.0 - fa)) / al) : F32), (((fgr * fa) / al) + (((bgr * ba) * (1.0 - fa)) / al) : F32), (((fb * fa) / al) + (((bb * ba) * (1.0 - fa)) / al) : F32), al}

# Color.overlayColor {fg, bg}
def ovc(fg: Col, bg: Col) -> Col:
  match fg bg:
    case Col{+fr, +fgr, +fb, +fa} Col{+br, +bgr, +bb, +ba}:
      +al = (1.0 - (1.0 - fa) * (1.0 - ba) : F32)
      ovc.go((al < 0.000001 : F32), al, fr, fgr, fb, fa, br, bgr, bb, ba)

# Color.to256: Word8.fromInt (Real.ceil (c * 255.0))
def to256(+c: F32) -> U32:
  (F32.to_u32(F32.ceil((c * 255.0 : F32))) .&. 255 : U32)

# Color.colorToPixel, packed as Color.packInt (red * 65536 + green * 256 + blue)
def c4.px(c: Col) -> U32:
  match c:
    case Col{+r, +g, +b, +a}:
      (U32.shln(to256(r), 16n) + U32.shln(to256(g), 8n) + to256(b) : U32)

def to_pixel(c: Col) -> U32:
  c4.px(ovc(c, Col{1.0, 1.0, 1.0, 1.0}))

# (x, y) in the image: row r - y - 1, column x (coordinates are whole F32s)
def px.ok(+rf: F32, +xf: F32, +yf: F32) -> Bool:
  +i = (rf - yf - 1.0 : F32)
  (i >= 0.0 : F32) && (i < rf : F32) && (xf >= 0.0 : F32) && (xf < rf : F32)

def px.k(+r: U32, +rf: F32, +xf: F32, +yf: F32) -> U32:
  (4 * (F32.to_u32((rf - yf - 1.0 : F32)) * r + F32.to_u32(xf)) : U32)

def ov.k(+k: U32, col: Col, q: Array<F32> & Col) -> Array<F32>:
  (buf, bg) = q
  wr4(k, ovc(col, bg), buf)

def ov.go(ok: Bool, +r: U32, +rf: F32, +xf: F32, +yf: F32, col: Col, buf: Array<F32>) -> Array<F32>:
  match ok:
    case True{}:
      +k = px.k(r, rf, xf, yf)
      ov.k(k, col, rd4(k, buf))
    case False{}:
      buf

# overlay (x, y) col: modifyxy (x, y) (fn bg => overlayColor {fg = col, bg = bg})
def ov(+r: U32, +rf: F32, +xf: F32, +yf: F32, col: Col, buf: Array<F32>) -> Array<F32>:
  ov.go(px.ok(rf, xf, yf), r, rf, xf, yf, col, buf)

def setxy.go(ok: Bool, +r: U32, +rf: F32, +xf: F32, +yf: F32, buf: Array<F32>) -> Array<F32>:
  match ok:
    case True{}:
      wr4(px.k(r, rf, xf, yf), Col{0.0, 0.0, 0.0, 1.0}, buf)
    case False{}:
      buf

# setxy (x, y) black
def setxy(+r: U32, +rf: F32, +xf: F32, +yf: F32, buf: Array<F32>) -> Array<F32>:
  setxy.go(px.ok(rf, xf, yf), r, rf, xf, yf, buf)

# plot (x, y, c): overlay (x, y) (alphaRed c) or (alphaGray c)
def plot(+red: Bool, +xf: F32, +yf: F32, +c: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  match red:
    case True{}:
      ov(r, rf, xf, yf, Col{1.0, 0.0, 0.0, c}, buf)
    case False{}:
      ov(r, rf, xf, yf, Col{0.5, 0.5, 0.5, c}, buf)

# aaLine's normalLoop, steepUpLoop and steepDownLoop
@unsafe
def nl.go(stop: Bool, +red: Bool, +x: F32, +y: F32, +x1: F32, +yx: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  match stop:
    case True{}:
      buf
    case False{}:
      +fx = F32.floor(x)
      +fy = F32.floor(y)
      +fp = (y - fy : F32)
      nl((x + 1.0 : F32), (y + yx : F32), red, x1, yx, r, rf, plot(red, fx, (fy + 1.0 : F32), fp, r, rf, plot(red, fx, fy, (1.0 - fp : F32), r, rf, buf)))

@unsafe
def nl(+x: F32, +y: F32, +red: Bool, +x1: F32, +yx: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  nl.go((x > x1 : F32), red, x, y, x1, yx, r, rf, buf)

@unsafe
def ul.go(stop: Bool, +red: Bool, +x: F32, +y: F32, +y1: F32, +xy: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  match stop:
    case True{}:
      buf
    case False{}:
      +fx = F32.floor(x)
      +fy = F32.floor(y)
      +fp = (x - fx : F32)
      ul((x + xy : F32), (y + 1.0 : F32), red, y1, xy, r, rf, plot(red, (fx + 1.0 : F32), fy, fp, r, rf, plot(red, fx, fy, (1.0 - fp : F32), r, rf, buf)))

@unsafe
def ul(+x: F32, +y: F32, +red: Bool, +y1: F32, +xy: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  ul.go((y > y1 : F32), red, x, y, y1, xy, r, rf, buf)

@unsafe
def dl.go(stop: Bool, +red: Bool, +x: F32, +y: F32, +y1: F32, +xy: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  match stop:
    case True{}:
      buf
    case False{}:
      +fx = F32.floor(x)
      +fy = F32.floor(y)
      +fp = (x - fx : F32)
      dl((x - xy : F32), (y - 1.0 : F32), red, y1, xy, r, rf, plot(red, (fx + 1.0 : F32), fy, fp, r, rf, plot(red, fx, fy, (1.0 - fp : F32), r, rf, buf)))

@unsafe
def dl(+x: F32, +y: F32, +red: Bool, +y1: F32, +xy: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  dl.go((y < y1 : F32), red, x, y, y1, xy, r, rf, buf)

@unsafe
def aal.k(flat: Bool, up: Bool, +red: Bool, +x0: F32, +y0: F32, +x1: F32, +y1: F32, +yx: F32, +xy: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  match flat:
    case True{}:
      nl(x0, y0, red, x1, yx, r, rf, buf)
    case False{}:
      match up:
        case True{}:
          ul(x0, y0, red, y1, xy, r, rf, buf)
        case False{}:
          dl(x0, y0, red, y1, xy, r, rf, buf)

@unsafe
def aal.s(+red: Bool, +x0: F32, +y0: F32, +x1: F32, +y1: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  +a0 = (rf * x0 + 0.5 : F32)
  +b0 = (rf * y0 + 0.5 : F32)
  +a1 = (rf * x1 + 0.5 : F32)
  +b1 = (rf * y1 + 0.5 : F32)
  +dx = (a1 - a0 : F32)
  +dy = (b1 - b0 : F32)
  aal.k((F32.abs(dx) > F32.abs(dy) : F32), (b1 > b0 : F32), red, a0, b0, a1, b1, (dy / dx : F32), (dx / dy : F32), r, rf, buf)

@unsafe
def aal.sw(sw: Bool, +red: Bool, +x0: F32, +y0: F32, +x1: F32, +y1: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  match sw:
    case True{}:
      aal.s(red, x1, y1, x0, y0, r, rf, buf)
    case False{}:
      aal.s(red, x0, y0, x1, y1, r, rf, buf)

# aaLine (alphaRed if red, else alphaGray) (x0, y0) (x1, y1)
@unsafe
def aal(+red: Bool, +x0: F32, +y0: F32, +x1: F32, +y1: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  aal.sw((x1 < x0 : F32), red, x0, y0, x1, y1, r, rf, buf)

# xIntercept (x0, y0) (x1, y1) y, NONE as +inf (rocmp puts NONE after every
# SOME, as < puts +inf after every finite x)
def xint(+x0: F32, +y0: F32, +x1: F32, +y1: F32, +y: F32) -> F32:
  +x = (x0 + (y - y0) * ((x1 - x0) / (y1 - y0)) : F32)
  +iny = (fmin(y0, y1) <= y : F32) && (y <= fmax(y0, y1) : F32) && F32.is_ne(y0, y1)
  +inx = (fmin(x0, x1) <= x : F32) && (x <= fmax(x0, x1) : F32)
  fpick(iny && inx, x, (1.0 / 0.0 : F32))

# Color.hsva {h = 240.0, s = 0.55, v = 0.95, a = 0.55}
def nice_blue() -> Col:
  +cc = (0.95 * 0.55 : F32)
  +mm = (0.95 - cc : F32)
  Col{(0.0 + mm : F32), (0.0 + mm : F32), (cc + mm : F32), 0.55}

@unsafe
def ft.px.go(stop: Bool, +xx: F32, +xe: F32, +yy: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  match stop:
    case True{}:
      buf
    case False{}:
      ft.px((xx + 1.0 : F32), xe, yy, r, rf, ov(r, rf, xx, yy, nice_blue(), buf))

# Util.for (xx, xe) (fn xx => overlay (xx, yy) niceBlue)
@unsafe
def ft.px(+xx: F32, +xe: F32, +yy: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  ft.px.go((xx >= xe : F32), xx, xe, yy, r, rf, buf)

@unsafe
def ft.fill(ok: Bool, +xa: F32, +xb: F32, +yy: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  match ok:
    case True{}:
      ft.px(F32.floor(xa), (F32.floor(xb) + 1.0 : F32), yy, r, rf, buf)
    case False{}:
      buf

# horizontalIntersect y, sort3 rocmp, and the row's pixels
@unsafe
def ft.row(+y: F32, +ax: F32, +ay: F32, +bx: F32, +by: F32, +cx: F32, +cy: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  +a = xint(ax, ay, bx, by, y)
  +b = xint(bx, by, cx, cy, y)
  +c = xint(ax, ay, cx, cy, y)
  +p1 = fpick((a < b : F32), a, b)
  +q1 = fpick((a < b : F32), b, a)
  +p2 = fpick((p1 < c : F32), p1, c)
  +c2 = fpick((p1 < c : F32), c, p1)
  +q3 = fpick((q1 < c2 : F32), q1, c2)
  +c3 = fpick((q1 < c2 : F32), c2, q1)
  +inf = (1.0 / 0.0 : F32)
  ft.fill((p2 < inf : F32) && (q3 < inf : F32) && F32.is_eq(c3, inf), p2, q3, F32.floor(y), r, rf, buf)

@unsafe
def ft.go(stop: Bool, +y: F32, +yhi: F32, +ax: F32, +ay: F32, +bx: F32, +by: F32, +cx: F32, +cy: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  match stop:
    case True{}:
      buf
    case False{}:
      ft.loop((y + 1.0 : F32), yhi, ax, ay, bx, by, cx, cy, r, rf, ft.row(y, ax, ay, bx, by, cx, cy, r, rf, buf))

@unsafe
def ft.loop(+y: F32, +yhi: F32, +ax: F32, +ay: F32, +bx: F32, +by: F32, +cx: F32, +cy: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  ft.go((y >= yhi : F32), y, yhi, ax, ay, bx, by, cx, cy, r, rf, buf)

# fillTriangle niceBlue (p0, p1, p2)
@unsafe
def ft(+ax: F32, +ay: F32, +bx: F32, +by: F32, +cx: F32, +cy: F32, +r: U32, +rf: F32, buf: Array<F32>) -> Array<F32>:
  +ax2 = (rf * ax + 0.5 : F32)
  +ay2 = (rf * ay + 0.5 : F32)
  +bx2 = (rf * bx + 0.5 : F32)
  +by2 = (rf * by + 0.5 : F32)
  +cx2 = (rf * cx + 0.5 : F32)
  +cy2 = (rf * cy + 0.5 : F32)
  ft.loop(F32.ceil(fmin(cy2, fmin(by2, ay2))), fmax(cy2, fmax(by2, ay2)), ax2, ay2, bx2, by2, cx2, cy2, r, rf, buf)

# The frame being drawn: the points, the mesh's triangles, the colors
type D is Type:
  D{p: Pts, tri: Array<U32>, buf: Array<F32>}

# tri[k], tri[k + 1], tri[k + 2]
def arr.v3.c(+x: U32, +y: U32, q: Array<U32> & U32) -> Array<U32> & V3:
  (a, +z) = q
  (a, V3{x, y, z})

def arr.v3.b(+k: U32, +x: U32, q: Array<U32> & U32) -> Array<U32> & V3:
  (a, +y) = q
  arr.v3.c(x, y, a[(k + 2 : U32)])

def arr.v3.a(+k: U32, q: Array<U32> & U32) -> Array<U32> & V3:
  (a, +x) = q
  arr.v3.b(k, x, a[(k + 1 : U32)])

def arr.v3(+k: U32, a: Array<U32>) -> Array<U32> & V3:
  arr.v3.a(k, a[k])

# The triangles' edges (ForkJoin.parfor 1000, run in order: see the README)
@unsafe
def ln.e2(+r: U32, +rf: F32, +x0: F32, +y0: F32, buf: Array<F32>, q: At) -> Pts & Array<F32>:
  At{p, +x1, +y1} = q
  (p, aal(False{}, x0, y0, x1, y1, r, rf, buf))

@unsafe
def ln.e1(+r: U32, +rf: F32, +j: U32, buf: Array<F32>, q: At) -> Pts & Array<F32>:
  At{p, +x0, +y0} = q
  ln.e2(r, rf, x0, y0, buf, at(j, p))

# doLineIf c (i, j)
@unsafe
def ln.edge(c: Bool, +r: U32, +rf: F32, +i: U32, +j: U32, p: Pts, buf: Array<F32>) -> Pts & Array<F32>:
  match c:
    case True{}:
      ln.e1(r, rf, j, buf, at(i, p))
    case False{}:
      (p, buf)

def ln.pb(-R: Type, q: Pts & Array<F32>, k: Pts -> Array<F32> -> R) -> R:
  (p, buf) = q
  k(p, buf)

# i > a, a being INVALID_ID (~1) for none()
def ln.gt(+t: U32, +a: U32) -> Bool:
  U32.is_eq(a, none()) || (t > a : U32)

@unsafe
def ln.go(skip: Bool, +r: U32, +rf: F32, +t: U32, +u: U32, +v: U32, +w: U32, +a: U32, +b: U32, +c: U32, p: Pts, tri: Array<U32>, buf: Array<F32>) -> D:
  match skip:
    case True{}:
      D{p, tri, buf}
    case False{}:
      ln.pb(D, ln.edge(ln.gt(t, a), r, rf, w, u, p, buf), p1 => b1 => ln.pb(D, ln.edge(ln.gt(t, b), r, rf, u, v, p1, b1), p2 => b2 => ln.pb(D, ln.edge(ln.gt(t, c), r, rf, v, w, p2, b2), p3 => b3 => D{p3, tri, b3})))

@unsafe
def ln.ns(+r: U32, +rf: F32, +t: U32, +vs: V3, p: Pts, buf: Array<F32>, q: Array<U32> & V3) -> D:
  match vs:
    case V3{+u, +v, +w}:
      ln.ns2(r, rf, t, u, v, w, p, buf, q)

@unsafe
def ln.ns2(+r: U32, +rf: F32, +t: U32, +u: U32, +v: U32, +w: U32, p: Pts, buf: Array<F32>, q: Array<U32> & V3) -> D:
  (tri, ns) = q
  match ns:
    case V3{+a, +b, +c}:
      ln.go(U32.is_eq(u, none()) || U32.is_eq(v, none()) || U32.is_eq(w, none()), r, rf, t, u, v, w, a, b, c, p, tri, buf)

@unsafe
def ln.vs(+r: U32, +rf: F32, +t: U32, p: Pts, buf: Array<F32>, q: Array<U32> & V3) -> D:
  (tri, vs) = q
  ln.ns(r, rf, t, vs, p, buf, arr.v3((8 * t + 4 : U32), tri))

@unsafe
def ln.loop(k: Nat, +r: U32, +rf: F32, +t: U32, d: D) -> D:
  match k:
    case 0n:
      d
    case 1n+q:
      D{p, tri, buf} = d
      ln.loop(q, r, rf, (t + 1 : U32), ln.vs(r, rf, t, p, buf, arr.v3((8 * t : U32), tri)))

# The cavities (ForkJoin.parfor 100, run in order): their triangles filled,
# then lines from the point to the perimeter
@unsafe
def cv.fill.z(+r: U32, +rf: F32, +ax: F32, +ay: F32, +bx: F32, +by: F32, tri: Array<U32>, buf: Array<F32>, q: At) -> D:
  At{p, +cx, +cy} = q
  D{p, tri, ft(ax, ay, bx, by, cx, cy, r, rf, buf)}

@unsafe
def cv.fill.q(+r: U32, +rf: F32, +ax: F32, +ay: F32, +c: U32, tri: Array<U32>, buf: Array<F32>, q: At) -> D:
  At{p, +bx, +by} = q
  cv.fill.z(r, rf, ax, ay, bx, by, tri, buf, at(c, p))

@unsafe
def cv.fill.p(+r: U32, +rf: F32, +b: U32, +c: U32, tri: Array<U32>, buf: Array<F32>, q: At) -> D:
  At{p, +ax, +ay} = q
  cv.fill.q(r, rf, ax, ay, c, tri, buf, at(b, p))

@unsafe
def cv.fill.v(+r: U32, +rf: F32, p: Pts, buf: Array<F32>, q: Array<U32> & V3) -> D:
  (tri, vs) = q
  match vs:
    case V3{+a, +b, +c}:
      cv.fill.p(r, rf, b, c, tri, buf, at(a, p))

# fillTri t
@unsafe
def cv.fill(+r: U32, +rf: F32, +t: U32, d: D) -> D:
  D{p, tri, buf} = d
  cv.fill.v(r, rf, p, buf, arr.v3((8 * t : U32), tri))

@unsafe
def cv.fills(+r: U32, +rf: F32, ss: List<&2, S>, d: D) -> D:
  match ss:
    case Nil{}:
      d
    case Con{s, rest}:
      match s:
        case S{+t, +i}:
          cv.fills(r, rf, rest, cv.fill(r, rf, t, d))

@unsafe
def cv.to2(+r: U32, +rf: F32, +x: F32, +y: F32, tri: Array<U32>, buf: Array<F32>, q: At) -> D:
  At{p, +vx, +vy} = q
  D{p, tri, aal(True{}, x, y, vx, vy, r, rf, buf)}

# aaLine alphaRed pt (vdata v)
@unsafe
def cv.to(+r: U32, +rf: F32, +x: F32, +y: F32, +v: U32, d: D) -> D:
  D{p, tri, buf} = d
  cv.to2(r, rf, x, y, tri, buf, at(v, p))

@unsafe
def cv.ls2(+r: U32, +rf: F32, +x: F32, +y: F32, rest: List<&2, S>, p: Pts, buf: Array<F32>, q: Array<U32> & U32) -> D:
  (tri, +v) = q
  cv.ls(r, rf, x, y, rest, cv.to(r, rf, x, y, v, D{p, tri, buf}))

# the simplices' perimeter vertices: firstVertex (rotateClockwise s)
@unsafe
def cv.ls(+r: U32, +rf: F32, +x: F32, +y: F32, ss: List<&2, S>, d: D) -> D:
  match ss:
    case Nil{}:
      d
    case Con{s, rest}:
      match s:
        case S{+t, +i}:
          D{p, tri, buf} = d
          cv.ls2(r, rf, x, y, rest, p, buf, tri[(8 * t + mod3((i + 1 : U32)) : U32)])

@unsafe
def cv.lc(+r: U32, +rf: F32, +x: F32, +y: F32, +ss: List<&2, S>, p: Pts, buf: Array<F32>, q: Array<U32> & V3) -> D:
  (tri, vs) = q
  match vs:
    case V3{+u, +v, +w}:
      cv.ls(r, rf, x, y, ss, cv.to(r, rf, x, y, w, cv.to(r, rf, x, y, v, cv.to(r, rf, x, y, u, D{p, tri, buf}))))

@unsafe
def cv.lines(+r: U32, +rf: F32, +x: F32, +y: F32, +c: U32, +ss: List<&2, S>, d: D) -> D:
  D{p, tri, buf} = d
  cv.lc(r, rf, x, y, ss, p, buf, arr.v3((8 * c : U32), tri))

@unsafe
def cv.one(+r: U32, +rf: F32, cw: Cav, d: D) -> D:
  match cw:
    case Cav{+x, +y, +c, +ss}:
      cv.lines(r, rf, x, y, c, ss, cv.fills(r, rf, ss, cv.fill(r, rf, c, d)))

@unsafe
def cv.list(+r: U32, +rf: F32, l: List<&2, Cav>, d: D) -> D:
  match l:
    case Nil{}:
      d
    case Con{h, t}:
      cv.list(r, rf, t, cv.one(r, rf, h, d))

@unsafe
def cv.rope(+r: U32, +rf: F32, c: Cavs, d: D) -> D:
  match c:
    case CNil{}:
      d
    case CLst{l}:
      cv.list(r, rf, l, d)
    case CCat{a, b}:
      cv.rope(r, rf, b, cv.rope(r, rf, a, d))

# The points (ForkJoin.parfor 10000): five black pixels each, inserted ones only
type PT is Type:
  PT{p: Pts, tov: Array<U32>, buf: Array<F32>}

def dot.mk2(fp: Pts & Pts, fv: Array<U32> & Array<U32>, fb: Array<F32> & Array<F32>) -> PT & PT:
  (p0, p1) = fp
  (v0, v1) = fv
  (b0, b1) = fb
  (PT{p0, v0, b0}, PT{p1, v1, b1})

def dot.fork(s: PT) -> PT & PT:
  PT{p, tov, buf} = s
  dot.mk2(pts.fork(p), Array.fork(U32, tov), Array.fork(F32, buf))

def dot.join(l: PT, q: PT) -> PT:
  PT{p0, v0, b0} = l
  PT{p1, v1, b1} = q
  PT{pts.join(p0, p1), Array.join(U32, v0, v1), Array.join(F32, b0, b1)}

type RE is Data:
  RE{r: U32, rf: F32}

def dot.at(+r: U32, +rf: F32, tov: Array<U32>, buf: Array<F32>, q: At) -> PT:
  At{p, +x, +y} = q
  +px = F32.floor((x * rf + 0.5 : F32))
  +py = F32.floor((y * rf + 0.5 : F32))
  PT{p, tov, setxy(r, rf, (px + 1.0 : F32), py, setxy(r, rf, px, (py + 1.0 : F32), setxy(r, rf, px, py, setxy(r, rf, px, (py - 1.0 : F32), setxy(r, rf, (px - 1.0 : F32), py, buf)))))}

def dot.go(skip: Bool, +r: U32, +rf: F32, +v: U32, p: Pts, tov: Array<U32>, buf: Array<F32>) -> PT:
  match skip:
    case True{}:
      PT{p, tov, buf}
    case False{}:
      dot.at(r, rf, tov, buf, at(v, p))

def dot.t(+r: U32, +rf: F32, +v: U32, p: Pts, buf: Array<F32>, q: Array<U32> & U32) -> PT:
  (tov, +t) = q
  dot.go(U32.is_eq(t, none()), r, rf, v, p, tov, buf)

def dot.loop(k: Nat, +r: U32, +rf: F32, +v: U32, s: PT) -> PT:
  match k:
    case 0n:
      s
    case 1n+q:
      PT{p, tov, buf} = s
      dot.loop(q, r, rf, (v + 1 : U32), dot.t(r, rf, v, p, buf, tov[v]))

def dot.body(+e: RE, +lo: U32, +hi: U32, s: PT) -> PT:
  match e:
    case RE{+r, +rf}:
      dot.loop(U32.to_nat((hi - lo : U32)), r, rf, lo, s)

# The background (Seq.tabulate, grain 5000)
def bg.loop(k: Nat, +i: U32, buf: Array<F32>) -> Array<F32>:
  match k:
    case 0n:
      buf
    case 1n+q:
      +c = (253.0 / 255.0 : F32)
      bg.loop(q, (i + 1 : U32), wr4((4 * i : U32), Col{c, c, c, 1.0}, buf))

def bg.body(+e: U32, +lo: U32, +hi: U32, buf: Array<F32>) -> Array<F32>:
  bg.loop(U32.to_nat((hi - lo : U32)), lo, buf)

# Seq.map Color.colorToPixel (grain 5000): the frame's pixels to img[base ..]
type MP is Type:
  MP{buf: Array<F32>, img: Array<U32>}

def mp.mk2(fb: Array<F32> & Array<F32>, fi: Array<U32> & Array<U32>) -> MP & MP:
  (b0, b1) = fb
  (i0, i1) = fi
  (MP{b0, i0}, MP{b1, i1})

def mp.fork(s: MP) -> MP & MP:
  MP{buf, img} = s
  mp.mk2(Array.fork(F32, buf), Array.fork(U32, img))

def mp.join(l: MP, q: MP) -> MP:
  MP{b0, i0} = l
  MP{b1, i1} = q
  MP{Array.join(F32, b0, b1), Array.join(U32, i0, i1)}

def mp.r(+base: U32, +i: U32, img: Array<U32>, q: Array<F32> & Col) -> MP:
  (buf, c) = q
  MP{buf, img[(base + i : U32)] <- to_pixel(c)}

def mp.loop(k: Nat, +base: U32, +i: U32, s: MP) -> MP:
  match k:
    case 0n:
      s
    case 1n+q:
      MP{buf, img} = s
      mp.loop(q, base, (i + 1 : U32), mp.r(base, i, img, rd4((4 * i : U32), buf)))

def mp.body(+base: U32, +lo: U32, +hi: U32, s: MP) -> MP:
  mp.loop(U32.to_nat((hi - lo : U32)), base, lo, s)

# A frame's state: the points and every frame's pixels
type FS is Type:
  FS{p: Pts, img: Array<U32>}

def fs.mk2(fp: Pts & Pts, fi: Array<U32> & Array<U32>) -> FS & FS:
  (p0, p1) = fp
  (i0, i1) = fi
  (FS{p0, i0}, FS{p1, i1})

def fs.fork(s: FS) -> FS & FS:
  FS{p, img} = s
  fs.mk2(pts.fork(p), Array.fork(U32, img))

def fs.join(l: FS, q: FS) -> FS:
  FS{p0, i0} = l
  FS{p1, i1} = q
  FS{pts.join(p0, p1), Array.join(U32, i0, i1)}

def frame.fin(p: Pts, s: MP) -> FS:
  MP{buf, img} = s
  FS{p, img}

@unsafe
def frame.map(+j: U32, +r: U32, img: Array<U32>, s: PT) -> FS:
  PT{p, tov, buf} = s
  frame.fin(p, pfor(~MP, ~U32, ~mp.fork, ~mp.join, ~mp.body, (j * r * r : U32), 5000, 0, (r * r : U32), MP{buf, img}))

@unsafe
def frame.pts(+j: U32, +r: U32, +rf: F32, +nv: U32, tov: Array<U32>, img: Array<U32>, d: D) -> FS:
  D{p, tri, buf} = d
  frame.map(j, r, img, pfor(~PT, ~RE, ~dot.fork, ~dot.join, ~dot.body, RE{r, rf}, 10000, 0, nv, PT{p, tov, buf}))

# MeshToImage.toImage of step st into frame j of img
@unsafe
def frame(+j: U32, +r: U32, +rf: F32, +nt: U32, +nv: U32, st: Step, f: FS) -> FS:
  Step{tri, tov, cavs} = st
  FS{p, img} = f
  +pp = (r * r : U32)
  frame.pts(j, r, rf, nv, tov, img, cv.rope(r, rf, cavs, ln.loop(U32.to_nat(nt), r, rf, 0, D{p, tri, pfor(~Array<F32>, ~U32, ~fa.split, ~fa.join, ~bg.body, 0, 5000, 0, pp, Array.new(F32, depth((4 * pp : U32)), 0.0))})))

# The frames (SeqBasis.tabulate 1 over the steps, then the final mesh)
# --------------------------------------------------------------------

def sa.cons(h: Step, q: List<&1, Step> & List<&1, Step>) -> List<&1, Step> & List<&1, Step>:
  (a, b) = q
  (h <> a, b)

# the first k steps, and the rest
def split.at(k: Nat, xs: List<&1, Step>) -> List<&1, Step> & List<&1, Step>:
  match k:
    case 0n:
      ([], xs)
    case 1n+q:
      match xs:
        case Nil{}:
          ([], [])
        case Con{h, t}:
          sa.cons(h, split.at(q, t))

@unsafe
def frames.one(+j: U32, +r: U32, +rf: F32, +nt: U32, +nv: U32, sts: List<&1, Step>, f: FS) -> FS:
  match sts:
    case Nil{}:
      f
    case Con{h, t}:
      frame(j, r, rf, nt, nv, h, f)

@unsafe
def frames.two(+k: U32, +h: U32, +j: U32, +r: U32, +rf: F32, +nt: U32, +nv: U32, ff: FS & FS, ls: List<&1, Step> & List<&1, Step>) -> FS:
  (f0, f1) = ff
  (l0, l1) = ls
  a b = frames(h, j, r, rf, nt, nv, l0, f0) frames((k - h : U32), (j + h : U32), r, rf, nt, nv, l1, f1)
  fs.join(a, b)

@unsafe
def frames.go(one: Bool, +k: U32, +j: U32, +r: U32, +rf: F32, +nt: U32, +nv: U32, sts: List<&1, Step>, f: FS) -> FS:
  match one:
    case True{}:
      frames.one(j, r, rf, nt, nv, sts, f)
    case False{}:
      +h = U32.shr(k)
      frames.two(k, h, j, r, rf, nt, nv, fs.fork(f), split.at(U32.to_nat(h), sts))

# frames j .. j + k - 1, from the k steps sts
@unsafe
def frames(+k: U32, +j: U32, +r: U32, +rf: F32, +nt: U32, +nv: U32, sts: List<&1, Step>, f: FS) -> FS:
  frames.go(U32.is_le(k, 1), k, j, r, rf, nt, nv, sts, f)

# GIF.Palette.summarizeBySampling [niceBackgroundPx, black, red] 256
# ------------------------------------------------------------------

# Color.sqDistance of packed pixels
def sqd(+p: U32, +q: U32) -> U32:
  +dr = ((U32.shrn(q, 16n) .&. 255) - (U32.shrn(p, 16n) .&. 255) : U32)
  +dg = ((U32.shrn(q, 8n) .&. 255) - (U32.shrn(p, 8n) .&. 255) : U32)
  +db = ((q .&. 255) - (p .&. 255) : U32)
  (dr * dr + dg * dg + db * db : U32)

# chanIdx: the top 3 bits of a channel
def chi(+c: U32) -> U32:
  U32.shrn((c .&. 255 : U32), 5n)

def bucket(+px: U32) -> U32:
  (64 * chi(U32.shrn(px, 16n)) + 8 * chi(U32.shrn(px, 8n)) + chi(px) : U32)

# the o-th (0 .. 26) of the buckets around c's (the three nested loops over
# bounds r, g, b, in order); nb.ok says whether it is in range
def nb.ok(+c: U32, +o: U32) -> Bool:
  +r2 = (chi(U32.shrn(c, 16n)) + o / 9 - 1 : U32)
  +g2 = (chi(U32.shrn(c, 8n)) + (o / 3) % 3 - 1 : U32)
  +b2 = (chi(c) + o % 3 - 1 : U32)
  (r2 < 8 : U32) && (g2 < 8 : U32) && (b2 < 8 : U32)

def nb.k(+c: U32, +o: U32) -> U32:
  +r2 = (chi(U32.shrn(c, 16n)) + o / 9 - 1 : U32)
  +g2 = (chi(U32.shrn(c, 8n)) + (o / 3) % 3 - 1 : U32)
  +b2 = (chi(c) + o % 3 - 1 : U32)
  (64 * r2 + 8 * g2 + b2 : U32)

# The table: 512 buckets of lists of colors, as linked lists in arrays (entry e
# is col[e - 1], next nx[e - 1], 0 ends; hd[b] is bucket b's first entry)
type PL is Type:
  PL{img: Array<U32>, hd: Array<U32>, col: Array<U32>, nx: Array<U32>}

# insert c, the table holding sz colors: c :: bucket
def pl.insert(+c: U32, +sz: U32, s: PL) -> PL:
  PL{img, hd, col, nx} = s
  +b = bucket(c)
  pair.go(Array<U32>, U32, PL, hd[b], h => +old => PL{img, h[b] <- (sz + 1 : U32), col[sz] <- c, nx[sz] <- old})

@unsafe
def mind.walk.go(z: Bool, +e: U32, +c: U32, +dm: U32, s: PL) -> PL & U32:
  match z:
    case True{}:
      (s, dm)
    case False{}:
      PL{img, hd, col, nx} = s
      pair.go(Array<U32>, U32, PL & U32, col[(e - 1 : U32)], c2 => +v => pair.go(Array<U32>, U32, PL & U32, nx[(e - 1 : U32)], n2 => +nxt => mind.walk(nxt, c, U32.min(dm, sqd(v, c)), PL{img, hd, c2, n2})))

@unsafe
def mind.walk(+e: U32, +c: U32, +dm: U32, s: PL) -> PL & U32:
  mind.walk.go(U32.is_eq(e, 0), e, c, dm, s)

@unsafe
def mind.n(+o: U32, +c: U32, q: PL & U32) -> PL & U32:
  (s, +dm) = q
  mind((o + 1 : U32), c, dm, s)

@unsafe
def mind.b(ok: Bool, +o: U32, +c: U32, +dm: U32, s: PL) -> PL & U32:
  match ok:
    case True{}:
      PL{img, hd, col, nx} = s
      pair.go(Array<U32>, U32, PL & U32, hd[nb.k(c, o)], h => +e => mind.n(o, c, mind.walk(e, c, dm, PL{img, h, col, nx})))
    case False{}:
      mind((o + 1 : U32), c, dm, s)

@unsafe
def mind.go(stop: Bool, +o: U32, +c: U32, +dm: U32, s: PL) -> PL & U32:
  match stop:
    case True{}:
      (s, dm)
    case False{}:
      mind.b(nb.ok(c, o), o, c, dm, s)

# minDist c, from bucket o on (Int.maxInt as none())
@unsafe
def mind(+o: U32, +c: U32, +dm: U32, s: PL) -> PL & U32:
  mind.go(U32.is_eq(o, 27), o, c, dm, s)

type PE is Data:
  PE{nimg: U32, pp: U32}

@unsafe
def pl.cd(+j: U32, +i: U32, +sz: U32, +e: PE, +bc: U32, +bd: U32, +c: U32, q: PL & U32) -> PL:
  (s, +d) = q
  +keep = Bool.not(U32.is_eq(j, 0)) && (bd > d : U32)
  pl.cand((j + 1 : U32), i, sz, e, wpick(keep, bc, c), wpick(keep, bd, d), s)

@unsafe
def pl.smp(+j: U32, +i: U32, +sz: U32, +e: PE, +bc: U32, +bd: U32, s: PL) -> PL:
  match e:
    case PE{+nimg, +pp}:
      PL{img, hd, col, nx} = s
      +q = (i + j : U32)
      pair.go(Array<U32>, U32, PL, img[((hash((2 * q : U32)) % nimg) * pp + hash((2 * q + 1 : U32)) % pp : U32)], i2 => +c => pl.cd(j, i, sz, e, bc, bd, c, mind(0, c, none(), PL{i2, hd, col, nx})))

@unsafe
def pl.cand.go(stop: Bool, +j: U32, +i: U32, +sz: U32, +e: PE, +bc: U32, +bd: U32, s: PL) -> PL:
  match stop:
    case True{}:
      pl.choose((i + 20 : U32), (sz + 1 : U32), e, pl.insert(bc, sz, s))
    case False{}:
      pl.smp(j, i, sz, e, bc, bd, s)

# the 20 candidates sample (i + j): the farthest from the table (chooseMax:
# a later one wins ties; the first always beats (black, ~1))
@unsafe
def pl.cand(+j: U32, +i: U32, +sz: U32, +e: PE, +bc: U32, +bd: U32, s: PL) -> PL:
  pl.cand.go(U32.is_eq(j, 20), j, i, sz, e, bc, bd, s)

@unsafe
def pl.choose.go(stop: Bool, +i: U32, +sz: U32, +e: PE, s: PL) -> PL:
  match stop:
    case True{}:
      s
    case False{}:
      pl.cand(0, i, sz, e, 0, 0, s)

# chooseColorsLoop i, the table holding sz colors
@unsafe
def pl.choose(+i: U32, +sz: U32, +e: PE, s: PL) -> PL:
  pl.choose.go(U32.is_eq(sz, 256), i, sz, e, s)

# Compacting the table: bucketSizes (Seq.map List.length), bucketOffsets
# (SeqBasis.scan 100: blocks of 100, their sums in parallel, then the blocks'
# prefixes in parallel), the palette (Util.for over the buckets)
type PC is Type:
  PC{hd: Array<U32>, col: Array<U32>, nx: Array<U32>, sz: Array<U32>, sums: Array<U32>, off: Array<U32>}

def pc.mk2(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>, e: Array<U32> & Array<U32>, f: Array<U32> & Array<U32>) -> PC & PC:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (e0, e1) = e
  (f0, f1) = f
  (PC{a0, b0, c0, d0, e0, f0}, PC{a1, b1, c1, d1, e1, f1})

def pc.fork(s: PC) -> PC & PC:
  PC{hd, col, nx, sz, sums, off} = s
  pc.mk2(Array.fork(U32, hd), Array.fork(U32, col), Array.fork(U32, nx), Array.fork(U32, sz), Array.fork(U32, sums), Array.fork(U32, off))

def pc.join(l: PC, q: PC) -> PC:
  PC{a0, b0, c0, d0, e0, f0} = l
  PC{a1, b1, c1, d1, e1, f1} = q
  PC{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1), Array.join(U32, e0, e1), Array.join(U32, f0, f1)}

@unsafe
def pc.len(+e: U32, +k: U32, s: PC) -> PC & U32:
  pc.len.go(U32.is_eq(e, 0), e, k, s)

@unsafe
def pc.len.go(z: Bool, +e: U32, +k: U32, s: PC) -> PC & U32:
  match z:
    case True{}:
      (s, k)
    case False{}:
      PC{hd, col, nx, sz, sums, off} = s
      pair.go(Array<U32>, U32, PC & U32, nx[(e - 1 : U32)], n2 => +nxt => pc.len(nxt, (k + 1 : U32), PC{hd, col, n2, sz, sums, off}))

@unsafe
def pc.sz.put(+b: U32, q: PC & U32) -> PC:
  (s, +k) = q
  PC{hd, col, nx, sz, sums, off} = s
  PC{hd, col, nx, sz[b] <- k, sums, off}

# bucketSizes: List.length of each bucket
@unsafe
def pc.sizes(k: Nat, +b: U32, s: PC) -> PC:
  match k:
    case 0n:
      s
    case 1n+q:
      PC{hd, col, nx, sz, sums, off} = s
      pair.go(Array<U32>, U32, PC, hd[b], h => +e => pc.sizes(q, (b + 1 : U32), pc.sz.put(b, pc.len(e, 0, PC{h, col, nx, sz, sums, off}))))

def pc.sum(k: Nat, +i: U32, +t: U32, s: PC) -> PC & U32:
  match k:
    case 0n:
      (s, t)
    case 1n+q:
      PC{hd, col, nx, sz, sums, off} = s
      pair.go(Array<U32>, U32, PC & U32, sz[i], z2 => +v => pc.sum(q, (i + 1 : U32), (t + v : U32), PC{hd, col, nx, z2, sums, off}))

def pc.sum.put(+b: U32, q: PC & U32) -> PC:
  (s, +t) = q
  PC{hd, col, nx, sz, sums, off} = s
  PC{hd, col, nx, sz, sums[b] <- t, off}

# block b's sum (foldl op+ 0 over [100 b, min (100 b + 100, 512)))
def pc.sums.body(+e: U32, +lo: U32, +hi: U32, s: PC) -> PC:
  +st = (100 * lo : U32)
  pc.sum.put(lo, pc.sum(U32.to_nat((U32.min((st + 100 : U32), 512) - st : U32)), st, 0, s))

def pc.pre(k: Nat, +i: U32, +t: U32, s: PC) -> PC:
  match k:
    case 0n:
      s
    case 1n+q:
      PC{hd, col, nx, sz, sums, off} = s
      pair.go(Array<U32>, U32, PC, sz[i], z2 => +v => pc.pre(q, (i + 1 : U32), (t + v : U32), PC{hd, col, nx, z2, sums, off[i] <- t}))

# block b's prefixes, from the partial sum of the blocks before it
def pc.pre.body(+e: U32, +lo: U32, +hi: U32, s: PC) -> PC:
  PC{hd, col, nx, sz, sums, off} = s
  +st = (100 * lo : U32)
  pair.go(Array<U32>, U32, PC, sums[lo], s2 => +t => pc.pre(U32.to_nat((U32.min((st + 100 : U32), 512) - st : U32)), st, t, PC{hd, col, nx, sz, s2, off}))

def pc.pre.fin(+t: U32, s: PC) -> PC:
  PC{hd, col, nx, sz, sums, off} = s
  PC{hd, col, nx, sz, sums, off[512] <- t}

# the palette: each bucket's list copied in order from its offset
@unsafe
def pc.cp(+e: U32, +pos: U32, pal: Array<U32>, s: PC) -> PC & Array<U32>:
  pc.cp.go(U32.is_eq(e, 0), e, pos, pal, s)

@unsafe
def pc.cp.go(z: Bool, +e: U32, +pos: U32, pal: Array<U32>, s: PC) -> PC & Array<U32>:
  match z:
    case True{}:
      (s, pal)
    case False{}:
      PC{hd, col, nx, sz, sums, off} = s
      pair.go(Array<U32>, U32, PC & Array<U32>, col[(e - 1 : U32)], c2 => +v => pair.go(Array<U32>, U32, PC & Array<U32>, nx[(e - 1 : U32)], n2 => +nxt => pc.cp(nxt, (pos + 1 : U32), pal[pos] <- v, PC{hd, c2, n2, sz, sums, off})))

@unsafe
def pc.pal(k: Nat, +b: U32, pal: Array<U32>, s: PC) -> PC & Array<U32>:
  match k:
    case 0n:
      (s, pal)
    case 1n+q:
      PC{hd, col, nx, sz, sums, off} = s
      pair.go(Array<U32>, U32, PC & Array<U32>, hd[b], h => +e => pair.go(Array<U32>, U32, PC & Array<U32>, off[b], o2 => +pos => pair.go(PC, Array<U32>, PC & Array<U32>, pc.cp(e, pos, pal, PC{h, col, nx, sz, sums, o2}), s2 => p2 => pc.pal(q, (b + 1 : U32), p2, s2))))

# the palette's colors and the bucket offsets (513 of them)
type PAL is Type:
  PAL{pal: Array<U32>, off: Array<U32>}

def pal.fin(q: PC & Array<U32>) -> PAL:
  (s, pal) = q
  PC{hd, col, nx, sz, sums, off} = s
  PAL{pal, off}

# the block sums scanned (sequentially: 6 blocks), the prefixes, the palette
@unsafe
def pal.sums(img: Array<U32>, s: PC) -> Array<U32> & PAL:
  PC{hd, col, nx, sz, sums, off} = s
  pair.go(Array<U32>, U32, Array<U32> & PAL, sp.scan(6n, 0, 0, sums), s2 => +t => (img, pal.fin(pc.pal(512n, 0, Array.new(U32, 8n, 0), pc.pre.fin(t, pfor(~PC, ~U32, ~pc.fork, ~pc.join, ~pc.pre.body, 0, 1, 0, 6, PC{hd, col, nx, sz, s2, off}))))))

@unsafe
def pal.make(s: PL) -> Array<U32> & PAL:
  PL{img, hd, col, nx} = s
  pal.sums(img, pfor(~PC, ~U32, ~pc.fork, ~pc.join, ~pc.sums.body, 0, 1, 0, 6, pc.sizes(512n, 0, PC{hd, col, nx, Array.new(U32, 9n, 0), Array.new(U32, 3n, 0), Array.new(U32, 10n, 0)})))

# GIF.writeMany: each frame remapped (SeqBasis.tabulate 100), LZW-coded and
# packed, in parallel over the frames (SeqBasis.tabulate 1)
# -------------------------------------------------------------------------

type RM is Type:
  RM{img: Array<U32>, pal: Array<U32>, off: Array<U32>, idx: Array<U32>}

def rm.mk2(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>) -> RM & RM:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (RM{a0, b0, c0, d0}, RM{a1, b1, c1, d1})

def rm.fork(s: RM) -> RM & RM:
  RM{img, pal, off, idx} = s
  rm.mk2(Array.fork(U32, img), Array.fork(U32, pal), Array.fork(U32, off), Array.fork(U32, idx))

def rm.join(l: RM, q: RM) -> RM:
  RM{a0, b0, c0, d0} = l
  RM{a1, b1, c1, d1} = q
  RM{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1)}

# the palette entries [i, e) of a bucket: chooseMin (the earlier wins ties)
@unsafe
def rmo.walk.v(+i: U32, +e: U32, +c: U32, +bi: U32, +dm: U32, img: Array<U32>, off: Array<U32>, idx: Array<U32>, q: Array<U32> & U32) -> RM & (U32 & U32):
  (pal, +v) = q
  +d = sqd(c, v)
  rmo.walk((i + 1 : U32), e, c, wpick((dm <= d : U32), bi, i), U32.min(dm, d), RM{img, pal, off, idx})

@unsafe
def rmo.walk.go(stop: Bool, +i: U32, +e: U32, +c: U32, +bi: U32, +dm: U32, s: RM) -> RM & (U32 & U32):
  match stop:
    case True{}:
      (s, (bi, dm))
    case False{}:
      RM{img, pal, off, idx} = s
      rmo.walk.v(i, e, c, bi, dm, img, off, idx, pal[i])

@unsafe
def rmo.walk(+i: U32, +e: U32, +c: U32, +bi: U32, +dm: U32, s: RM) -> RM & (U32 & U32):
  rmo.walk.go((i >= e : U32), i, e, c, bi, dm, s)

@unsafe
def rmo.n(+o: U32, +c: U32, +cr: U32, +cg: U32, +cb: U32, q: RM & (U32 & U32)) -> RM & U32:
  (s, bd) = q
  (bi, dm) = bd
  rmo((o + 1 : U32), c, cr, cg, cb, bi, dm, s)

@unsafe
def rmo.hi(+o: U32, +c: U32, +cr: U32, +cg: U32, +cb: U32, +bi: U32, +dm: U32, +lo: U32, img: Array<U32>, pal: Array<U32>, idx: Array<U32>, q: Array<U32> & U32) -> RM & U32:
  (off, +hi) = q
  rmo.n(o, c, cr, cg, cb, rmo.walk(lo, hi, c, bi, dm, RM{img, pal, off, idx}))

@unsafe
def rmo.lo(+o: U32, +c: U32, +cr: U32, +cg: U32, +cb: U32, +bi: U32, +dm: U32, +k: U32, img: Array<U32>, pal: Array<U32>, idx: Array<U32>, q: Array<U32> & U32) -> RM & U32:
  (off, +lo) = q
  rmo.hi(o, c, cr, cg, cb, bi, dm, lo, img, pal, idx, off[(k + 1 : U32)])

@unsafe
def rmo.b(ok: Bool, +o: U32, +c: U32, +cr: U32, +cg: U32, +cb: U32, +bi: U32, +dm: U32, s: RM) -> RM & U32:
  match ok:
    case True{}:
      RM{img, pal, off, idx} = s
      +k = (64 * (cr + o / 9 - 1) + 8 * (cg + (o / 3) % 3 - 1) + (cb + o % 3 - 1) : U32)
      rmo.lo(o, c, cr, cg, cb, bi, dm, k, img, pal, idx, off[k])
    case False{}:
      rmo((o + 1 : U32), c, cr, cg, cb, bi, dm, s)

# whether the o-th bucket around (cr, cg, cb) is in range (o = 9 dr + 3 dg + db,
# the order of the three nested loops over bounds r, g, b)
def nbok(+cr: U32, +cg: U32, +cb: U32, +o: U32) -> Bool:
  ((cr + o / 9 - 1 : U32) < 8 : U32) && ((cg + (o / 3) % 3 - 1 : U32) < 8 : U32) && ((cb + o % 3 - 1 : U32) < 8 : U32)

@unsafe
def rmo.go(stop: Bool, +o: U32, +c: U32, +cr: U32, +cg: U32, +cb: U32, +bi: U32, +dm: U32, s: RM) -> RM & U32:
  match stop:
    case True{}:
      (s, wpick(U32.is_eq(bi, none()), 0, bi))
    case False{}:
      rmo.b(nbok(cr, cg, cb, o), o, c, cr, cg, cb, bi, dm, s)

# remapOne c, (cr, cg, cb) = chanIdxs c, from bucket o on (~1 and Int.maxInt
# as none())
@unsafe
def rmo(+o: U32, +c: U32, +cr: U32, +cg: U32, +cb: U32, +bi: U32, +dm: U32, s: RM) -> RM & U32:
  rmo.go(U32.is_eq(o, 27), o, c, cr, cg, cb, bi, dm, s)

def rm.put(+k: U32, q: RM & U32) -> RM:
  (s, +v) = q
  RM{img, pal, off, idx} = s
  RM{img, pal, off, idx[k] <- v}

@unsafe
def rm.c(k: Nat, +base: U32, +i: U32, pal: Array<U32>, off: Array<U32>, idx: Array<U32>, q: Array<U32> & U32) -> RM:
  (img, +c) = q
  rm.loop(k, base, (i + 1 : U32), rm.put(i, rmo(0, c, chi(U32.shrn(c, 16n)), chi(U32.shrn(c, 8n)), chi(c), none(), none(), RM{img, pal, off, idx})))

@unsafe
def rm.loop(k: Nat, +base: U32, +i: U32, s: RM) -> RM:
  match k:
    case 0n:
      s
    case 1n+q:
      RM{img, pal, off, idx} = s
      rm.c(q, base, i, pal, off, idx, img[(base + i : U32)])

@unsafe
def rm.body(+base: U32, +lo: U32, +hi: U32, s: RM) -> RM:
  rm.loop(U32.to_nat((hi - lo : U32)), base, lo, s)

# LZW.codeStream 256: the code table's lists of (idx, code) as linked lists in
# arrays (hd[code] the newest entry, 0 for none; entry c, made when code c was
# made, is ix[c] with next nx[c]); the codes to out
type LZ is Type:
  LZ{idx: Array<U32>, hd: Array<U32>, ix: Array<U32>, nx: Array<U32>, out: Array<U32>}

def lz.clear(k: Nat, +i: U32, hd: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      hd
    case 1n+q:
      lz.clear(q, (i + 1 : U32), hd[i] <- 0)

@unsafe
def lz.find(+e: U32, +x: U32, s: LZ) -> LZ & U32:
  lz.find.go(U32.is_eq(e, 0), e, x, s)

@unsafe
def lz.find.i(+e: U32, +x: U32, idx: Array<U32>, hd: Array<U32>, nx: Array<U32>, out: Array<U32>, q: Array<U32> & U32) -> LZ & U32:
  (ix, +v) = q
  lz.find.n(U32.is_eq(v, x), e, x, LZ{idx, hd, ix, nx, out})

@unsafe
def lz.find.go(z: Bool, +e: U32, +x: U32, s: LZ) -> LZ & U32:
  match z:
    case True{}:
      (s, 0)
    case False{}:
      LZ{idx, hd, ix, nx, out} = s
      lz.find.i(e, x, idx, hd, nx, out, ix[e])

@unsafe
def lz.find.nx(+x: U32, idx: Array<U32>, hd: Array<U32>, ix: Array<U32>, out: Array<U32>, q: Array<U32> & U32) -> LZ & U32:
  (nx, +n2) = q
  lz.find(n2, x, LZ{idx, hd, ix, nx, out})

@unsafe
def lz.find.n(hit: Bool, +e: U32, +x: U32, s: LZ) -> LZ & U32:
  match hit:
    case True{}:
      (s, e)
    case False{}:
      LZ{idx, hd, ix, nx, out} = s
      lz.find.nx(x, idx, hd, ix, out, nx[e])

# no entry (cur, x): insert it, or clear the table when it is full
@unsafe
def lz.ins(q: Nat, +i: U32, +cur: U32, +x: U32, +nc: U32, +o: U32, idx: Array<U32>, ix: Array<U32>, nx: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> LZ & U32:
  (hd, +old) = r
  lz.loop(q, (i + 1 : U32), x, (nc + 1 : U32), (o + 1 : U32), LZ{idx, hd[cur] <- nc, ix[nc] <- x, nx[nc] <- old, out[o] <- cur})

# no entry (cur, x): insert it, or clear the table when it is full
@unsafe
def lz.miss(full: Bool, q: Nat, +i: U32, +cur: U32, +x: U32, +nc: U32, +o: U32, s: LZ) -> LZ & U32:
  match full:
    case True{}:
      LZ{idx, hd, ix, nx, out} = s
      lz.loop(q, (i + 1 : U32), x, 258, (o + 2 : U32), LZ{idx, lz.clear(4096n, 0, hd), ix, nx, (out[o] <- cur)[(o + 1 : U32)] <- 256})
    case False{}:
      LZ{idx, hd, ix, nx, out} = s
      lz.ins(q, i, cur, x, nc, o, idx, ix, nx, out, hd[cur])

@unsafe
def lz.hit(q: Nat, +i: U32, +cur: U32, +x: U32, +nc: U32, +o: U32, r: LZ & U32) -> LZ & U32:
  (s, +e) = r
  lz.hit.go(U32.is_eq(e, 0), q, i, cur, x, e, nc, o, s)

@unsafe
def lz.hit.go(miss: Bool, q: Nat, +i: U32, +cur: U32, +x: U32, +e: U32, +nc: U32, +o: U32, s: LZ) -> LZ & U32:
  match miss:
    case True{}:
      lz.miss(U32.is_eq(nc, 4095), q, i, cur, x, nc, o, s)
    case False{}:
      lz.loop(q, (i + 1 : U32), e, nc, o, s)

# from index i, k left; cur the code of the buffer, nc the next code, o codes out
@unsafe
def lz.e(q: Nat, +i: U32, +cur: U32, +x: U32, +nc: U32, +o: U32, idx: Array<U32>, ix: Array<U32>, nx: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> LZ & U32:
  (hd, +e) = r
  lz.hit(q, i, cur, x, nc, o, lz.find(e, x, LZ{idx, hd, ix, nx, out}))

@unsafe
def lz.x(q: Nat, +i: U32, +cur: U32, +nc: U32, +o: U32, hd: Array<U32>, ix: Array<U32>, nx: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> LZ & U32:
  (idx, +x) = r
  lz.e(q, i, cur, x, nc, o, idx, ix, nx, out, hd[cur])

# from index i, k left; cur the code of the buffer, nc the next code, o codes out
@unsafe
def lz.loop(k: Nat, +i: U32, +cur: U32, +nc: U32, +o: U32, s: LZ) -> LZ & U32:
  match k:
    case 0n:
      LZ{idx, hd, ix, nx, out} = s
      (LZ{idx, hd, ix, nx, (out[o] <- cur)[(o + 1 : U32)] <- 257}, (o + 2 : U32))
    case 1n+q:
      LZ{idx, hd, ix, nx, out} = s
      lz.x(q, i, cur, nc, o, hd, ix, nx, out, idx[i])

# the codes of pp color indices: the codes array and their number
@unsafe
def lz.stream(+pp: U32, idx: Array<U32>) -> Array<U32> & U32:
  pair.go(Array<U32>, U32, Array<U32> & U32, idx[0], i2 => +c0 => lz.out(lz.loop(U32.to_nat((pp - 1 : U32)), 1, c0, 258, 1, LZ{i2, Array.new(U32, 12n, 0), Array.new(U32, 12n, 0), Array.new(U32, 12n, 0), Array.set(U32, Array.new(U32, depth((pp + pp / 1000 + 16 : U32)), 0), 0, 256)})))

def lz.out(r: LZ & U32) -> Array<U32> & U32:
  (s, +n) = r
  LZ{idx, hd, ix, nx, out} = s
  (out, n)

# LZW.packCodeStream 256
# ----------------------

# clears = SeqBasis.filter 2000 (0, n) id (code = clear): the blocks' counts
# (parfor 1), their offsets (SeqBasis.scan; at most 2000 blocks here, so one
# sequential fold), then the blocks' indices (parfor 1)
type FT is Type:
  FT{codes: Array<U32>, cnt: Array<U32>, clr: Array<U32>}

def ft2.mk2(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>) -> FT & FT:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (FT{a0, b0, c0}, FT{a1, b1, c1})

def ft2.fork(s: FT) -> FT & FT:
  FT{codes, cnt, clr} = s
  ft2.mk2(Array.fork(U32, codes), Array.fork(U32, cnt), Array.fork(U32, clr))

def ft2.join(l: FT, q: FT) -> FT:
  FT{a0, b0, c0} = l
  FT{a1, b1, c1} = q
  FT{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1)}

@unsafe
def ft2.count.v(q: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (codes, +v) = r
  ft2.count(q, (i + 1 : U32), (c + Bool.to_u32(U32.is_eq(v, 256)) : U32), codes)

@unsafe
def ft2.count(k: Nat, +i: U32, +c: U32, codes: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (codes, c)
    case 1n+q:
      ft2.count.v(q, i, c, codes[i])

def ft2.cnt.r(+b: U32, cnt: Array<U32>, clr: Array<U32>, q: Array<U32> & U32) -> FT:
  (codes, +c) = q
  FT{codes, cnt[b] <- c, clr}

def ft2.cnt.body(+n: U32, +lo: U32, +hi: U32, s: FT) -> FT:
  FT{codes, cnt, clr} = s
  +st = (2000 * lo : U32)
  ft2.cnt.r(lo, cnt, clr, ft2.count(U32.to_nat((U32.min((st + 2000 : U32), n) - st : U32)), st, 0, codes))

def ft2.put(hit: Bool, +i: U32, +o: U32, clr: Array<U32>) -> Array<U32>:
  match hit:
    case True{}:
      clr[o] <- i
    case False{}:
      clr

@unsafe
def ft2.wr.v(q: Nat, +i: U32, +o: U32, cnt: Array<U32>, clr: Array<U32>, r: Array<U32> & U32) -> FT:
  (codes, +v) = r
  +hit = U32.is_eq(v, 256)
  ft2.wr(q, (i + 1 : U32), (o + Bool.to_u32(hit) : U32), FT{codes, cnt, ft2.put(hit, i, o, clr)})

@unsafe
def ft2.wr(k: Nat, +i: U32, +o: U32, s: FT) -> FT:
  match k:
    case 0n:
      s
    case 1n+q:
      FT{codes, cnt, clr} = s
      ft2.wr.v(q, i, o, cnt, clr, codes[i])

def ft2.wr.body(+n: U32, +lo: U32, +hi: U32, s: FT) -> FT:
  FT{codes, cnt, clr} = s
  +st = (2000 * lo : U32)
  pair.go(Array<U32>, U32, FT, cnt[lo], c2 => +o => ft2.wr(U32.to_nat((U32.min((st + 2000 : U32), n) - st : U32)), st, o, FT{codes, c2, clr}))

# widths: parfor 1 over the clear codes' segments
type WD is Type:
  WD{clr: Array<U32>, wid: Array<U32>}

def wd.mk2(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>) -> WD & WD:
  (a0, a1) = a
  (b0, b1) = b
  (WD{a0, b0}, WD{a1, b1})

def wd.fork(s: WD) -> WD & WD:
  WD{clr, wid} = s
  wd.mk2(Array.fork(U32, clr), Array.fork(U32, wid))

def wd.join(l: WD, q: WD) -> WD:
  WD{a0, b0} = l
  WD{a1, b1} = q
  WD{Array.join(U32, a0, a1), Array.join(U32, b0, b1)}

type WE is Data:
  WE{n: U32, nc: U32}

def wd.seg(k: Nat, +i: U32, +k0: U32, +w: U32, +p: U32, wid: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      wid
    case 1n+q:
      +up = U32.is_eq((k0 + 1 - i + 257 : U32), p)
      wd.seg(q, i, (k0 + 1 : U32), wpick(up, (w + 1 : U32), w), wpick(up, (2 * p : U32), p), wid[k0] <- w)

@unsafe
def wd.i(+c: U32, +e: WE, wid: Array<U32>, q: Array<U32> & U32) -> WD:
  match e:
    case WE{+n, +nc}:
      (clr, +ci) = q
      wd.last(U32.is_eq(c, (nc - 1 : U32)), c, n, (1 + ci : U32), clr, wid)

def wd.last(last: Bool, +c: U32, +n: U32, +i: U32, clr: Array<U32>, wid: Array<U32>) -> WD:
  match last:
    case True{}:
      WD{clr, wd.seg(U32.to_nat((n - i : U32)), i, i, 9, 512, wid)}
    case False{}:
      pair.go(Array<U32>, U32, WD, clr[(c + 1 : U32)], c2 => +nx => WD{c2, wd.seg(U32.to_nat((1 + nx - i : U32)), i, i, 9, 512, wid)})

def wd.body(+e: WE, +lo: U32, +hi: U32, s: WD) -> WD:
  WD{clr, wid} = s
  wd.i(lo, e, wid, clr[lo])

# Seq.reduce op+ 0 widths (blocks of 5000)
@unsafe
def wsum.v(q: Nat, +i: U32, +t: U32, r: Array<U32> & U32) -> U32:
  (a, +v) = r
  wsum(q, (i + 1 : U32), (t + v : U32), a)

@unsafe
def wsum(k: Nat, +i: U32, +t: U32, a: Array<U32>) -> U32:
  match k:
    case 0n:
      t
    case 1n+q:
      wsum.v(q, i, t, a[i])

def wsum.leaf(+n: U32, +b: U32, a: Array<U32>) -> U32:
  +st = (5000 * b : U32)
  wsum(U32.to_nat((U32.min((st + 5000 : U32), n) - st : U32)), st, 0, a)

def add(a: U32, b: U32) -> U32:
  (a + b : U32)

# the bits: pack (oi, oj) (ci, cj) buffer used, sequential
type PK is Type:
  PK{codes: Array<U32>, wid: Array<U32>, packed: Array<U32>}

@unsafe
def pk.flush(+oi: U32, +buf: U32, +used: U32, packed: Array<U32>) -> Array<U32> & (U32 & (U32 & U32)):
  pk.flush.go((used >= 8 : U32), oi, buf, used, packed)

@unsafe
def pk.flush.go(full: Bool, +oi: U32, +buf: U32, +used: U32, packed: Array<U32>) -> Array<U32> & (U32 & (U32 & U32)):
  match full:
    case True{}:
      pk.flush2((oi + 1 : U32), U32.shrn(buf, 8n), (used - 8 : U32), packed[oi] <- (buf .&. 255 : U32))
    case False{}:
      (packed, (oi, (buf, used)))

def pk.flush2(+oi: U32, +buf: U32, +used: U32, packed: Array<U32>) -> Array<U32> & (U32 & (U32 & U32)):
  pk.flush.go((used >= 8 : U32), oi, buf, used, packed)

@unsafe
def pk.next(k: Nat, +ci: U32, codes: Array<U32>, wid: Array<U32>, q: Array<U32> & (U32 & (U32 & U32))) -> PK & U32:
  (packed, st) = q
  (oi, bu) = st
  (buf, used) = bu
  pk.loop(k, (ci + 1 : U32), oi, buf, used, PK{codes, wid, packed})

@unsafe
def pk.w(k: Nat, +ci: U32, +oi: U32, +buf: U32, +used: U32, +code: U32, codes: Array<U32>, packed: Array<U32>, r: Array<U32> & U32) -> PK & U32:
  (wid, +w) = r
  pk.next(k, ci, codes, wid, pk.flush(oi, (buf .|. U32.shln(code, U32.to_nat(used)) : U32), (used + w : U32), packed))

@unsafe
def pk.c(k: Nat, +ci: U32, +oi: U32, +buf: U32, +used: U32, wid: Array<U32>, packed: Array<U32>, r: Array<U32> & U32) -> PK & U32:
  (codes, +code) = r
  pk.w(k, ci, oi, buf, used, code, codes, packed, wid[ci])

@unsafe
def pk.loop(k: Nat, +ci: U32, +oi: U32, +buf: U32, +used: U32, s: PK) -> PK & U32:
  match k:
    case 0n:
      PK{codes, wid, packed} = s
      (PK{codes, wid, packed[oi] <- buf}, oi)
    case 1n+q:
      PK{codes, wid, packed} = s
      pk.c(q, ci, oi, buf, used, wid, packed, codes[ci])

# the output: parfor 10 over the 255-byte blocks, each after its size
type OB is Type:
  OB{packed: Array<U32>, out: Array<U32>}

def ob.mk2(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>) -> OB & OB:
  (a0, a1) = a
  (b0, b1) = b
  (OB{a0, b0}, OB{a1, b1})

def ob.fork(s: OB) -> OB & OB:
  OB{packed, out} = s
  ob.mk2(Array.fork(U32, packed), Array.fork(U32, out))

def ob.join(l: OB, q: OB) -> OB:
  OB{a0, b0} = l
  OB{a1, b1} = q
  OB{Array.join(U32, a0, a1), Array.join(U32, b0, b1)}

@unsafe
def ob.cp.v(q: Nat, +src: U32, +dst: U32, out: Array<U32>, r: Array<U32> & U32) -> OB:
  (packed, +v) = r
  ob.cp(q, (src + 1 : U32), (dst + 1 : U32), OB{packed, out[dst] <- v})

@unsafe
def ob.cp(k: Nat, +src: U32, +dst: U32, s: OB) -> OB:
  match k:
    case 0n:
      s
    case 1n+q:
      OB{packed, out} = s
      ob.cp.v(q, src, dst, out, packed[src])

type OE is Data:
  OE{ps: U32, nb: U32}

def ob.blk(+ps: U32, +nb: U32, +i: U32, s: OB) -> OB:
  OB{packed, out} = s
  +size = wpick((i < (nb - 1 : U32) : U32), 255, (ps - 255 * i : U32))
  ob.cp(U32.to_nat(size), (255 * i : U32), (256 * i + 1 : U32), OB{packed, out[(256 * i : U32)] <- size})

def ob.loop(k: Nat, +ps: U32, +nb: U32, +i: U32, s: OB) -> OB:
  match k:
    case 0n:
      s
    case 1n+q:
      ob.loop(q, ps, nb, (i + 1 : U32), ob.blk(ps, nb, i, s))

def ob.body(+e: OE, +lo: U32, +hi: U32, s: OB) -> OB:
  match e:
    case OE{+ps, +nb}:
      ob.loop(U32.to_nat((hi - lo : U32)), ps, nb, lo, s)

@unsafe
def pack.out(+ps: U32, q: PK & U32) -> Array<U32> & U32:
  (s, +oi) = q
  PK{codes, wid, packed} = s
  +nb = (1 + (ps - 1) / 255 : U32)
  pack.fin(ps, nb, pfor(~OB, ~OE, ~ob.fork, ~ob.join, ~ob.body, OE{ps, nb}, 10, 0, nb, OB{packed, Array.new(U32, depth((ps + nb + 1 : U32)), 0)}))

def pack.fin(+ps: U32, +nb: U32, s: OB) -> Array<U32> & U32:
  OB{packed, out} = s
  (out[(ps + nb : U32)] <- 0, (ps + nb + 1 : U32))

@unsafe
def pack.tot(+n: U32, codes: Array<U32>, f: Array<U32> & Array<U32>) -> Array<U32> & U32:
  (w0, w1) = f
  +tot = pred(~Array<U32>, ~U32, ~U32, ~a.split, ~wsum.leaf, ~add, n, 0, (1 + (n - 1) / 5000 : U32), w0)
  +ps = (1 + (tot - 1) / 8 : U32)
  pack.out(ps, pk.loop(U32.to_nat(n), 0, 0, 0, 0, PK{codes, w1, Array.new(U32, depth((ps + 1 : U32)), 0)}))

@unsafe
def pack.wid(+n: U32, +nc: U32, codes: Array<U32>, s: WD) -> Array<U32> & U32:
  WD{clr, wid} = s
  pack.tot(n, codes, Array.fork(U32, wid))

@unsafe
def pack.clr(+n: U32, +nb: U32, s: FT) -> Array<U32> & U32:
  FT{codes, cnt, clr} = s
  pack.clr2(n, nb, codes, cnt, clr)

@unsafe
def pack.clr2(+n: U32, +nb: U32, codes: Array<U32>, cnt: Array<U32>, clr: Array<U32>) -> Array<U32> & U32:
  pair.go(Array<U32>, U32, Array<U32> & U32, cnt[nb], c2 => +nc => pack.wid(n, nc, codes, pfor(~WD, ~WE, ~wd.fork, ~wd.join, ~wd.body, WE{n, nc}, 1, 0, nc, WD{clr, Array.set(U32, Array.new(U32, depth(n), 0), 0, 9)})))

@unsafe
def pack.cnt(+n: U32, +nb: U32, s: FT) -> Array<U32> & U32:
  FT{codes, cnt, clr} = s
  pair.go(Array<U32>, U32, Array<U32> & U32, sp.scan(U32.to_nat(nb), 0, 0, cnt), c2 => +tot => pack.clr(n, nb, pfor(~FT, ~U32, ~ft2.fork, ~ft2.join, ~ft2.wr.body, n, 1, 0, nb, FT{codes, c2[nb] <- tot, clr})))

# packCodeStream 256 codes (n of them): the bytes and their number
@unsafe
def pack(codes: Array<U32>, +n: U32) -> Array<U32> & U32:
  +nb = (1 + (n - 1) / 2000 : U32)
  pack.cnt(n, nb, pfor(~FT, ~U32, ~ft2.fork, ~ft2.join, ~ft2.cnt.body, n, 1, 0, nb, FT{codes, Array.new(U32, depth((nb + 1 : U32)), 0), Array.new(U32, depth((n / 1024 + 2 : U32)), 0)}))

# A rope of the frames' bytes (each leaf one frame: its bytes and their number)
type Bytes is Type:
  BNil{}
  BOne{a: Array<U32>, n: U32}
  BCat{l: Bytes, r: Bytes}

type WS is Type:
  WS{img: Array<U32>, pal: Array<U32>, off: Array<U32>, out: Bytes}

def ws.mk2(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, out: Bytes) -> WS & WS:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (WS{a0, b0, c0, out}, WS{a1, b1, c1, BNil{}})

def ws.fork(s: WS) -> WS & WS:
  WS{img, pal, off, out} = s
  ws.mk2(Array.fork(U32, img), Array.fork(U32, pal), Array.fork(U32, off), out)

def ws.join(l: WS, q: WS) -> WS:
  WS{a0, b0, c0, o0} = l
  WS{a1, b1, c1, o1} = q
  WS{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), BCat{o0, o1}}

def ws.put(img: Array<U32>, pal: Array<U32>, off: Array<U32>, out: Bytes, q: Array<U32> & U32) -> WS:
  (a, +n) = q
  WS{img, pal, off, BCat{out, BOne{a, n}}}

@unsafe
def ws.codes(img: Array<U32>, pal: Array<U32>, off: Array<U32>, out: Bytes, q: Array<U32> & U32) -> WS:
  (codes, +n) = q
  ws.put(img, pal, off, out, pack(codes, n))

@unsafe
def ws.remapped(+pp: U32, out: Bytes, s: RM) -> WS:
  RM{img, pal, off, idx} = s
  ws.codes(img, pal, off, out, lz.stream(pp, idx))

# frame j: getImage j (#remap palette), LZW.codeStream, LZW.packCodeStream
@unsafe
def ws.one(+pp: U32, +j: U32, s: WS) -> WS:
  WS{img, pal, off, out} = s
  ws.remapped(pp, out, pfor(~RM, ~U32, ~rm.fork, ~rm.join, ~rm.body, (j * pp : U32), 100, 0, pp, RM{img, pal, off, Array.new(U32, depth(pp), 0)}))

@unsafe
def ws.loop(k: Nat, +pp: U32, +j: U32, s: WS) -> WS:
  match k:
    case 0n:
      s
    case 1n+q:
      ws.loop(q, pp, (j + 1 : U32), ws.one(pp, j, s))

@unsafe
def ws.body(+pp: U32, +lo: U32, +hi: U32, s: WS) -> WS:
  ws.loop(U32.to_nat((hi - lo : U32)), pp, lo, s)

# The file's bytes, hashed (h = h * 31 + byte) and counted
# --------------------------------------------------------

type HS is Data:
  HS{h: U32, n: U32}

def w8(+b: U32, hs: HS) -> HS:
  match hs:
    case HS{+h, +n}:
      HS{(h * 31 + (b .&. 255) : U32), (n + 1 : U32)}

def w16l(+w: U32, hs: HS) -> HS:
  w8(U32.shrn(w, 8n), w8(w, hs))

def w8s(xs: List<&2, U32>, hs: HS) -> HS:
  match xs:
    case Nil{}:
      hs
    case Con{x, rest}:
      w8s(rest, w8(x, hs))

def wpal(k: Nat, +i: U32, pal: Array<U32>, hs: HS) -> HS:
  match k:
    case 0n:
      hs
    case 1n+q:
      pair.go(Array<U32>, U32, HS, pal[i], p2 => +c => wpal(q, (i + 1 : U32), p2, w8(c, w8(U32.shrn(c, 8n), w8(U32.shrn(c, 16n), hs)))))

@unsafe
def wbytes.v(q: Nat, +i: U32, hs: HS, r: Array<U32> & U32) -> HS:
  (a, +v) = r
  wbytes(q, (i + 1 : U32), a, w8(v, hs))

@unsafe
def wbytes(k: Nat, +i: U32, a: Array<U32>, hs: HS) -> HS:
  match k:
    case 0n:
      hs
    case 1n+q:
      wbytes.v(q, i, hs, a[i])

# each frame: the graphics control extension, the image descriptor, the bytes
@unsafe
def wframes(+multi: Bool, +r: U32, +delay: U32, b: Bytes, hs: HS) -> HS:
  match b:
    case BNil{}:
      hs
    case BOne{a, +n}:
      wbytes(U32.to_nat(n), 0, a, w8(8, w8(0, w16l(r, w16l(r, w16l(0, w16l(0, w8(44, wgce(multi, delay, hs)))))))))
    case BCat{l, q}:
      wframes(multi, r, delay, q, wframes(multi, r, delay, l, hs))

def wgce(multi: Bool, +delay: U32, hs: HS) -> HS:
  match multi:
    case True{}:
      w8(0, w8(0, w16l(delay, w8s([33, 249, 4, 4], hs))))
    case False{}:
      hs

def wapp(multi: Bool, hs: HS) -> HS:
  match multi:
    case True{}:
      w8s([33, 255, 11, 78, 69, 84, 83, 67, 65, 80, 69, 50, 46, 48, 3, 1, 0, 0, 0], hs)
    case False{}:
      hs

# GIF.writeMany's file: header, screen descriptor, color table, loop
# extension, frames, trailer
def gif.file(+nimg: U32, +r: U32, pal: Array<U32>, b: Bytes) -> HS:
  +multi = Bool.not(U32.is_eq(nimg, 1))
  +delay = rround(((1.0 / 10.0) * 100.0 : F32))
  w8(59, wframes(multi, r, delay, b, wapp(multi, wpal(256n, 0, pal, w8(0, w8(0, w8(151, w16l(r, w16l(r, w8s([71, 73, 70, 56, 57, 97], HS{0, 0}))))))))))

# Driver
# ------

# MeshToImage's resolution (main.sml's -resolution; see the README)
def resolution() -> U32:
  500

def gif.show(+rnd: U32, hs: HS) -> String:
  match hs:
    case HS{+h, +n}:
      "num rounds " ++ U32.show(rnd) ++ "\ngif " ++ U32.show(n) ++ " bytes, hash " ++ U32.show(h)

def gif.done(+rnd: U32, +nimg: U32, +r: U32, s: WS) -> String:
  WS{img, pal, off, out} = s
  gif.show(rnd, gif.file(nimg, r, pal, out))

@unsafe
def gif.write(+rnd: U32, +nimg: U32, +r: U32, q: Array<U32> & PAL) -> String:
  (img, pp) = q
  PAL{pal, off} = pp
  gif.done(rnd, nimg, r, pfor(~WS, ~U32, ~ws.fork, ~ws.join, ~ws.body, (r * r : U32), 1, 0, nimg, WS{img, pal, off, BNil{}}))

# the frames drawn: the palette, then the GIF
@unsafe
def anim.pal(+rnd: U32, +nimg: U32, +r: U32, f: FS) -> String:
  FS{p, img} = f
  +bgpx = to_pixel(Col{(253.0 / 255.0 : F32), (253.0 / 255.0 : F32), (253.0 / 255.0 : F32), 1.0})
  gif.write(rnd, nimg, r, pal.make(pl.choose(0, 3, PE{nimg, (r * r : U32)}, pl.insert(16711680, 2, pl.insert(0, 1, pl.insert(bgpx, 0, PL{img, Array.new(U32, 9n, 0), Array.new(U32, 8n, 0), Array.new(U32, 8n, 0)}))))))

@unsafe
def anim(+n: U32, q: RR) -> String:
  RR{s, +rnd, st} = q
  B{m, x} = s
  M{p, tri, tov, res} = m
  +r = resolution()
  +nimg = (rnd + 1 : U32)
  anim.pal(rnd, nimg, r, frames(nimg, 0, r, U32.to_f32(r), (2 * n + 8 : U32), (n + 10 : U32), List.reverse(&1, Step, Step{tri, tov, CNil{}} <> st), FS{p, Array.new(U32, depth((nimg * r * r : U32)), 0)}))

@unsafe
def run.small(+n: U32, q: B & SR) -> String:
  (s, sr) = q
  match sr:
    case SR{+done, +next, +tree}:
      anim(n, rounds(n, (1 + (n - 1) / 10 : U32), F32.to_u32(F32.floor((U32.to_f32(n) / 10.0 : F32))), done, next, 0, 0, done, 0, [Run{True{}, 0, done}], tree, [], s))
@unsafe
def run.nn(+n: U32, r: B & Tree) -> String:
  (s, tree) = r
  run.small(n, small(n, F32.to_u32(F32.floor((U32.to_f32(n) / 10.0 : F32))), 1, 10, tree, s))

@unsafe
def run.first(+n: U32, al: Array<U32>, r: M & Pt) -> String:
  (m, q) = r
  match q:
    case Pt{+x0, +y0}:
      run.first2(n, al, x0, y0, fp((2 * n : U32), 0, 0, x0, y0, m))

@unsafe
def run.first2(+n: U32, al: Array<U32>, +x0: F32, +y0: F32, r: M & U32) -> String:
  (m, +c) = r
  run.nn(n, b.nn(1, B{rip_and_tent(c, 0, x0, y0, m), X{al, Qt{Pts{Array.new(F32, 0n, 0.0), Array.new(F32, 0n, 0.0)}, Array.new(U32, 0n, 0)}, Array.new(U32, 0n, 0), Array.new(U32, 0n, 0), Array.new(U32, 0n, 0), Array.new(U32, 0n, 0), Array.new(U32, depth(n), 0), Array.new(U32, 0n, 0), Array.new(U32, 0n, 0), Array.new(U32, 0n, 0)}}))

@unsafe
def run.mesh(+n: U32, p: Pts) -> String:
  +nv = (n + 10 : U32)
  +nt = (2 * n + 8 : U32)
  tov = pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~tov.body, n, 5000, 0, nv, Array.new(U32, depth(nv), 0))
  tri = pfor(~Array<U32>, ~TE, ~a.split, ~a.join, ~tri.body, TE{n, True{}}, 5000, 0, nt, pfor(~Array<U32>, ~TE, ~a.split, ~a.join, ~tri.body, TE{n, False{}}, 5000, 0, nt, Array.new(U32, depth((8 * nt : U32)), 0)))
  res = pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~fill.body, 1, 10000, 0, nv, Array.new(U32, depth(nv), 0))
  al = pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~fill.body, 0, 5000, 0, n, Array.new(U32, depth(n), 0))
  run.first(n, al, m.pt(0, M{p, tri, tov, res}))

@unsafe
def run.bnd3(+n: U32, a: Pts, b: Pts, r: At) -> String:
  At{c, +x0, +y0} = r
  +nb = (1 + (n - 1) / 5000 : U32)
  run.mesh(n, boundary(n, pred(~Pts, ~BE, ~Pt, ~pts.fork, ~bnd.leaf, ~pt.min, BE{n, False{}, x0, y0}, 0, nb, a), pred(~Pts, ~BE, ~Pt, ~pts.fork, ~bnd.leaf, ~pt.max, BE{n, True{}, x0, y0}, 0, nb, b), c))

@unsafe
def run.bnd2(+n: U32, a: Pts, f: Pts & Pts) -> String:
  (b, c) = f
  run.bnd3(n, a, b, at(0, c))

@unsafe
def run.bnd(+n: U32, f: Pts & Pts) -> String:
  (a, b) = f
  run.bnd2(n, a, pts.fork(b))

@unsafe
def run(+n: U32) -> String:
  run.bnd(n, pts.fork(gen(0, n, Pts{Array.new(F32, depth((n + 10 : U32)), 0.0), Array.new(F32, depth((n + 10 : U32)), 0.0)})))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(20000n, List.length(&1, String, args)))))
