# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/triangle-count/
# main.sml and TriangleCount.sml, on a graph from MPLLang/mpllib @ 06b8a55d60's
# AdjacencyGraph.randSymmGraph; deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# triangle-count: the triangles of a symmetric graph of n vertices, n =
# 1,000,000 times the number of command-line words, average degree d = 10.
# The graph is AdjacencyGraph.randSymmGraph n d: edge i (of ceil(n d / 2)) joins
# u = 2i div d to v = hash(i) mod (n - 1) (skipping u), in both directions,
# deduplicated; each vertex's neighbours are sorted. It is built sequentially
# here, before the count (MaPLe reads its graph from a file, outside the timed
# run).
#
# TriangleCount.triangle_count: a parallel reduce (grain 100) over the
# vertices u; each takes its neighbours from u on (a binary search) and, in a
# parallel reduce (grain 100) over them, counts for each neighbour v > u the
# common neighbours of u and v above v (intersection_count_thresh). An
# intersection of two sorted lists is a merge below 10000 elements, a binary
# search of each element of the short one in the long one when the short one
# is under 10000 / 64, and otherwise splits at the middle of the short one and
# counts both halves in parallel. Prints the vertex and edge counts and the
# triangle count, as main.sml does.
#
# The graph's arrays are shared, read only, by every lane through Base's
# @unsafe Array.fork; each lane drops its handles when done.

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

def wpick(c: Bool, +a: U32, +b: U32) -> U32:
  match c:
    case True{}:
      a
    case False{}:
      b

# The graph: offsets (n + 1 of them) and the neighbours, sorted per vertex
type G is Type:
  G{off: Array<U32>, nbrs: Array<U32>}

def g.split(fo: Array<U32> & Array<U32>, fn: Array<U32> & Array<U32>) -> G & G:
  (o0, o1) = fo
  (n0, n1) = fn
  (G{o0, n0}, G{o1, n1})

def g.fork(g: G) -> G & G:
  G{off, nbrs} = g
  g.split(Array.fork(U32, off), Array.fork(U32, nbrs))

# Building the graph (sequential)
# -------------------------------

# randSymmGraph's makeEdge i: (u, v)
def edge.u(+d: U32, +i: U32) -> U32:
  (2 * i / d : U32)

def edge.v(+n: U32, +d: U32, +i: U32) -> U32:
  +u = edge.u(d, i)
  +v = (hash(i) % (n - 1) : U32)
  wpick((v < u : U32), v, (v + 1 : U32))

def bump.at(+i: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  a[i] <- (x + 1 : U32)

def bump(+i: U32, a: Array<U32>) -> Array<U32>:
  bump.at(i, a[i])

# the degree of each vertex, counting both directions of every edge
def degs(+k: Nat, +i: U32, +n: U32, +d: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      degs(p, (i + 1 : U32), n, d, bump(edge.v(n, d, i), bump(edge.u(d, i), a)))

@unsafe
def scan.put(+k: Nat, +j: U32, +s: U32, r: Array<U32> & U32) -> Array<U32>:
  (c, +x) = r
  scan(k, (j + 1 : U32), (s + x : U32), c[j] <- s)

# the exclusive scan of a[j, j + k), in place, the total at a[j + k]
@unsafe
def scan(+k: Nat, +j: U32, +s: U32, c: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      c[j] <- s
    case 1n+q:
      scan.put(q, j, s, c[j])

def place.at(+i: U32, +x: U32, adj: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (pos, +p) = r
  (pos[i] <- (p + 1 : U32), adj[p] <- x)

# adj[pos[i]] = x, pos[i] + 1
def place(+i: U32, +x: U32, p: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (pos, adj) = p
  place.at(i, x, adj, pos[i])

def fill(+k: Nat, +i: U32, +n: U32, +d: U32, p: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      p
    case 1n+q:
      +u = edge.u(d, i)
      +v = edge.v(n, d, i)
      fill(q, (i + 1 : U32), n, d, place(v, u, place(u, v, p)))

# insertion sort of a[s, s + n)
@unsafe
def ins.cmp(gt: Bool, +s: U32, +j: U32, +x: U32, +y: U32, a: Array<U32>) -> Array<U32>:
  match gt:
    case True{}:
      a = a[(j - 1 : U32)] <- y
      ins.inner(s, (j - 1 : U32), a[j] <- x)
    case False{}:
      a

@unsafe
def ins.pair(+s: U32, +j: U32, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +y) = r
  ins.cmp((x > y : U32), s, j, x, y, a)

@unsafe
def ins.read(+s: U32, +j: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  ins.pair(s, j, x, a[j])

@unsafe
def ins.step(at_start: Bool, +s: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  match at_start:
    case True{}:
      a
    case False{}:
      ins.read(s, j, a[(j - 1 : U32)])

@unsafe
def ins.inner(+s: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  ins.step(U32.is_eq(j, s), s, j, a)

def ins.outer(+k: Nat, +s: U32, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      ins.outer(p, s, (i + 1 : U32), ins.inner(s, i, a))

def insert_sort(+s: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  ins.outer(U32.to_nat((U32.max(n, 1) - 1 : U32)), s, (s + 1 : U32), a)

type Dd is Type:
  Dd{off: Array<U32>, adj: Array<U32>, noff: Array<U32>, nbrs: Array<U32>}

type Cp is Type:
  Cp{adj: Array<U32>, nbrs: Array<U32>}

@unsafe
def cp.put(new: Bool, +k: Nat, +j: U32, +w: U32, +x: U32, adj: Array<U32>, nbrs: Array<U32>) -> Cp & U32:
  match new:
    case True{}:
      cp(k, (j + 1 : U32), (w + 1 : U32), x, adj, nbrs[w] <- x)
    case False{}:
      cp(k, (j + 1 : U32), w, x, adj, nbrs)

@unsafe
def cp.read(+k: Nat, +j: U32, +w: U32, +last: U32, nbrs: Array<U32>, r: Array<U32> & U32) -> Cp & U32:
  (adj, +x) = r
  cp.put(U32.is_ne(x, last), k, j, w, x, adj, nbrs)

# copies adj[j, j + k) into nbrs from w, skipping repeats of the last value
@unsafe
def cp(+k: Nat, +j: U32, +w: U32, +last: U32, adj: Array<U32>, nbrs: Array<U32>) -> Cp & U32:
  match k:
    case 0n:
      (Cp{adj, nbrs}, w)
    case 1n+q:
      cp.read(q, j, w, last, nbrs, adj[j])

@unsafe
def dd.next(+k: Nat, +u: U32, off: Array<U32>, noff: Array<U32>, r: Cp & U32) -> Dd & U32:
  (c, +w) = r
  Cp{adj, nbrs} = c
  dedup(k, (u + 1 : U32), w, Dd{off, adj, noff, nbrs})

def dd.hi(+k: Nat, +u: U32, +w: U32, +lo: U32, adj: Array<U32>, noff: Array<U32>, nbrs: Array<U32>, r: Array<U32> & U32) -> Dd & U32:
  (off, +hi) = r
  dd.next(k, u, off, noff[u] <- w, cp(U32.to_nat((hi - lo : U32)), lo, w, 4294967295, insert_sort(lo, (hi - lo : U32), adj), nbrs))

def dd.lo(+k: Nat, +u: U32, +w: U32, adj: Array<U32>, noff: Array<U32>, nbrs: Array<U32>, r: Array<U32> & U32) -> Dd & U32:
  (off, +lo) = r
  dd.hi(k, u, w, lo, adj, noff, nbrs, off[(u + 1 : U32)])

# for each vertex u: sorts adj[off[u], off[u + 1]) and copies it, without
# repeats, into nbrs from w = noff[u]
@unsafe
def dedup(+k: Nat, +u: U32, +w: U32, s: Dd) -> Dd & U32:
  match k:
    case 0n:
      (s, w)
    case 1n+q:
      Dd{off, adj, noff, nbrs} = s
      dd.lo(q, u, w, adj, noff, nbrs, off[u])

def graph.fin(+n: U32, r: Dd & U32) -> G & U32:
  (s, +m) = r
  Dd{off, adj, noff, nbrs} = s
  (G{noff[n] <- m, nbrs}, m)

def graph.fill(+n: U32, +m: U32, +d: U32, off: Array<U32>, p: Array<U32> & Array<U32>) -> G & U32:
  (pos, adj) = p
  graph.fin(n, dedup(U32.to_nat(n), 0, 0, Dd{off, adj, Array.new(U32, depth((n + 1 : U32)), 0), Array.new(U32, depth((2 * m : U32)), 0)}))

def graph.pos.go(+n: U32, +m: U32, +d: U32, c: Array<U32> & Array<U32>) -> G & U32:
  (off, pos) = c
  graph.fill(n, m, d, off, fill(U32.to_nat(m), 0, n, d, (pos, Array.new(U32, depth((2 * m : U32)), 0))))

def graph.pos(+n: U32, +m: U32, +d: U32, off: Array<U32>) -> G & U32:
  graph.pos.go(n, m, d, Array.clone(U32, off))

# AdjacencyGraph.randSymmGraph n d, built by counting: the graph and its
# number of (directed) edges
def graph(+n: U32, +d: U32) -> G & U32:
  +m = ((n * d + 1) / 2 : U32)
  graph.pos(n, m, d, scan(U32.to_nat(n), 0, 0, degs(U32.to_nat(m), 0, n, d, Array.new(U32, depth((n + 1 : U32)), 0))))

# Counting
# --------

type Found is Type:
  Found{a: Array<U32>, i: U32, f: Bool}

@unsafe
def bs.at(c: Cmp, +k: U32, +l: U32, +mid: U32, +r: U32, a: Array<U32>) -> Found:
  match c:
    case EQ{}:
      Found{a, mid, True{}}
    case LT{}:
      bs(k, l, mid, a)
    case GT{}:
      bs(k, (mid + 1 : U32), r, a)

@unsafe
def bs.mid(+k: U32, +l: U32, +mid: U32, +r: U32, q: Array<U32> & U32) -> Found:
  (a, +x) = q
  bs.at(U32.cmp(k, x), k, l, mid, r, a)

@unsafe
def bs.one(+k: U32, +l: U32, q: Array<U32> & U32) -> Found:
  (a, +x) = q
  Found{a, l, U32.is_eq(x, k)}

@unsafe
def bs.go(empty: Bool, one: Bool, +k: U32, +l: U32, +r: U32, a: Array<U32>) -> Found:
  match empty one:
    case True{} _:
      Found{a, l, False{}}
    case False{} True{}:
      bs.one(k, l, a[l])
    case False{} False{}:
      +mid = (l + (r - l - 1) / 2 : U32)
      bs.mid(k, l, mid, r, a[mid])

# TriangleCount.bin_search k s (l, r), over a[l, r)
@unsafe
def bs(+k: U32, +l: U32, +r: U32, a: Array<U32>) -> Found:
  bs.go(U32.is_eq(l, r), U32.is_eq((r - l : U32), 1), k, l, r, a)

# countseq1: a merge count of a[i1, e1) and a[i2, e2)
@unsafe
def seq1.at(c: Cmp, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +acc: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case EQ{}:
      seq1((i1 + 1 : U32), e1, (i2 + 1 : U32), e2, (acc + 1 : U32), a)
    case LT{}:
      seq1((i1 + 1 : U32), e1, i2, e2, acc, a)
    case GT{}:
      seq1(i1, e1, (i2 + 1 : U32), e2, acc, a)

@unsafe
def seq1.y(+x: U32, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +acc: U32, q: Array<U32> & U32) -> Array<U32> & U32:
  (a, +y) = q
  seq1.at(U32.cmp(x, y), i1, e1, i2, e2, acc, a)

@unsafe
def seq1.x(+i1: U32, +e1: U32, +i2: U32, +e2: U32, +acc: U32, q: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = q
  seq1.y(x, i1, e1, i2, e2, acc, a[i2])

@unsafe
def seq1.go(done: Bool, +i1: U32, +e1: U32, +i2: U32, +e2: U32, +acc: U32, a: Array<U32>) -> Array<U32> & U32:
  match done:
    case True{}:
      (a, acc)
    case False{}:
      seq1.x(i1, e1, i2, e2, acc, a[i1])

@unsafe
def seq1(+i1: U32, +e1: U32, +i2: U32, +e2: U32, +acc: U32, a: Array<U32>) -> Array<U32> & U32:
  seq1.go((i1 >= e1 : U32) || (i2 >= e2 : U32), i1, e1, i2, e2, acc, a)

# countseq2: each element of a[i1, e1) searched in a[i2, e2)
@unsafe
def seq2.found(+k: Nat, +l: U32, +i2: U32, +e2: U32, +acc: U32, f: Found) -> Array<U32> & U32:
  Found{a, i, b} = f
  seq2.go(k, (l + 1 : U32), i2, e2, (acc + Bool.to_u32(b) : U32), a)

def seq2.x(+k: Nat, +l: U32, +i2: U32, +e2: U32, +acc: U32, q: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = q
  seq2.found(k, l, i2, e2, acc, bs(x, i2, e2, a))

@unsafe
def seq2.go(+k: Nat, +l: U32, +i2: U32, +e2: U32, +acc: U32, a: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (a, acc)
    case 1n+q:
      seq2.x(q, l, i2, e2, acc, a[l])

def seq2(+i1: U32, +e1: U32, +i2: U32, +e2: U32, a: Array<U32>) -> Array<U32> & U32:
  seq2.go(U32.to_nat((e1 - i1 : U32)), i1, i2, e2, 0, a)

def cpar.join(+bump: U32, l: Array<U32> & U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (x, +cl) = l
  (y, +cr) = r
  (Array.join(U32, x, y), (cl + bump + cr : U32))

@unsafe
def cpar.split(+i1: U32, +mid1: U32, +e1: U32, +i2: U32, +e2: U32, +mid2: U32, +bump: U32, g: Array<U32> & Array<U32>) -> Array<U32> & U32:
  (a0, a1) = g
  l r = cpar(i1, (i1 + mid1 : U32), i2, (mid2 + 1 - bump : U32), a0) cpar((i1 + mid1 + 1 : U32), e1, (mid2 + bump : U32), e2, a1)
  cpar.join(bump, l, r)

@unsafe
def cpar.fork(+i1: U32, +mid1: U32, +e1: U32, +i2: U32, +e2: U32, f: Found) -> Array<U32> & U32:
  Found{a, +mid2, found} = f
  cpar.split(i1, mid1, e1, i2, e2, mid2, Bool.to_u32(found), Array.fork(U32, a))

@unsafe
def cpar.mid(+i1: U32, +mid1: U32, +e1: U32, +i2: U32, +e2: U32, q: Array<U32> & U32) -> Array<U32> & U32:
  (a, +k1) = q
  cpar.fork(i1, mid1, e1, i2, e2, bs(k1, i2, e2, a))

@unsafe
def cpar.at(small: Bool, swap: Bool, few: Bool, +i1: U32, +e1: U32, +i2: U32, +e2: U32, a: Array<U32>) -> Array<U32> & U32:
  match small swap few:
    case True{} _ _:
      seq1(i1, e1, i2, e2, 0, a)
    case False{} True{} _:
      cpar(i2, e2, i1, e1, a)
    case False{} False{} True{}:
      seq2(i1, e1, i2, e2, a)
    case False{} False{} False{}:
      +mid1 = U32.shr((e1 - i1 : U32))
      cpar.mid(i1, mid1, e1, i2, e2, a[(i1 + mid1 : U32)])

# intersection_count's countpar of a[i1, e1) and a[i2, e2), gran 10000
@unsafe
def cpar(+i1: U32, +e1: U32, +i2: U32, +e2: U32, a: Array<U32>) -> Array<U32> & U32:
  +n1 = (e1 - i1 : U32)
  +n2 = (e2 - i2 : U32)
  cpar.at((n1 + n2 < 10000 : U32), (n2 < n1 : U32), (n1 < 156 : U32), i1, e1, i2, e2, a)

def thresh.go(none: Bool, +k1: U32, +e1: U32, +k2: U32, +e2: U32, a: Array<U32>) -> Array<U32> & U32:
  match none:
    case True{}:
      (a, 0)
    case False{}:
      cpar(k1, e1, k2, e2, a)

def thresh.k2(+e1: U32, +e2: U32, +k1: U32, f: Found) -> Array<U32> & U32:
  Found{a, +k2, b} = f
  thresh.go((U32.is_eq(k1, e1) || U32.is_eq(k2, e2)), k1, e1, k2, e2, a)

def thresh.k1(+i2: U32, +e1: U32, +e2: U32, +v: U32, f: Found) -> Array<U32> & U32:
  Found{a, +k1, b} = f
  thresh.k2(e1, e2, k1, bs(v, i2, e2, a))

# intersection_count_thresh a[i1, e1) a[i2, e2) 10000 v
def thresh(+i1: U32, +e1: U32, +i2: U32, +e2: U32, +v: U32, a: Array<U32>) -> Array<U32> & U32:
  thresh.k1(i2, e1, e2, v, bs(v, i1, e1, a))

def help.fin(off: Array<U32>, r: Array<U32> & U32) -> G & U32:
  (nbrs, +c) = r
  (G{off, nbrs}, c)

def help.hi(+i1: U32, +e1: U32, +v: U32, +lo: U32, nbrs: Array<U32>, r: Array<U32> & U32) -> G & U32:
  (off, +hi) = r
  help.fin(off, thresh(i1, e1, lo, hi, v, nbrs))

def help.lo(+i1: U32, +e1: U32, +v: U32, nbrs: Array<U32>, r: Array<U32> & U32) -> G & U32:
  (off, +lo) = r
  help.hi(i1, e1, v, lo, nbrs, off[(v + 1 : U32)])

def help.v(gt: Bool, +i1: U32, +e1: U32, +v: U32, off: Array<U32>, nbrs: Array<U32>) -> G & U32:
  match gt:
    case True{}:
      help.lo(i1, e1, v, nbrs, off[v])
    case False{}:
      (G{off, nbrs}, 0)

def help.read(+u: U32, +i1: U32, +e1: U32, off: Array<U32>, r: Array<U32> & U32) -> G & U32:
  (nbrs, +v) = r
  help.v((u < v : U32), i1, e1, v, off, nbrs)

# helpi: neighbour t of u's list [i1, e1)
def help(+u: U32, +t: U32, +i1: U32, +e1: U32, g: G) -> G & U32:
  G{off, nbrs} = g
  help.read(u, i1, e1, off, nbrs[t])

def g.join2(a: G, b: G, +c: U32) -> G & U32:
  G{ao, an} = a
  G{bo, bn} = b
  (G{Array.join(U32, ao, bo), Array.join(U32, an, bn)}, c)

def g.join(l: G & U32, r: G & U32) -> G & U32:
  (a, +x) = l
  (b, +y) = r
  g.join2(a, b, (x + y : U32))

@unsafe
def inner.next(+k: Nat, +t: U32, +u: U32, +i1: U32, +e1: U32, +acc: U32, r: G & U32) -> G & U32:
  (g, +c) = r
  inner.leaf(k, (t + 1 : U32), u, i1, e1, (acc + c : U32), g)

# SeqBasis.reduce 100 op+ 0 over u's neighbours: one block, folded
@unsafe
def inner.leaf(+k: Nat, +t: U32, +u: U32, +i1: U32, +e1: U32, +acc: U32, g: G) -> G & U32:
  match k:
    case 0n:
      (g, acc)
    case 1n+q:
      inner.next(q, t, u, i1, e1, acc, help(u, t, i1, e1, g))

@unsafe
def inner(+b0: U32, +b1: U32, +u: U32, +i1: U32, +e1: U32, g: G) -> G & U32:
  inner.at(U32.is_eq((b1 - b0 : U32), 1), b0, b1, u, i1, e1, g)

@unsafe
def inner.at(one: Bool, +b0: U32, +b1: U32, +u: U32, +i1: U32, +e1: U32, g: G) -> G & U32:
  match one:
    case True{}:
      +lo = (i1 + b0 * 100 : U32)
      inner.leaf(U32.to_nat((U32.min((lo + 100 : U32), e1) - lo : U32)), lo, u, i1, e1, 0, g)
    case False{}:
      inner.fork(b0, (b0 + U32.shr((b1 - b0 : U32)) : U32), b1, u, i1, e1, g.fork(g))

@unsafe
def inner.fork(+b0: U32, +mid: U32, +b1: U32, +u: U32, +i1: U32, +e1: U32, f: G & G) -> G & U32:
  (g0, g1) = f
  x y = inner(b0, mid, u, i1, e1, g0) inner(mid, b1, u, i1, e1, g1)
  g.join(x, y)

def count.go(empty: Bool, +u: U32, +i1: U32, +e1: U32, g: G) -> G & U32:
  match empty:
    case True{}:
      (g, 0)
    case False{}:
      inner(0, (1 + (e1 - i1 - 1) / 100 : U32), u, i1, e1, g)

def count.tail(+u: U32, +e1: U32, off: Array<U32>, f: Found) -> G & U32:
  Found{nbrs, +i1, b} = f
  count.go(U32.is_eq(i1, e1), u, i1, e1, G{off, nbrs})

def count.hi(+u: U32, +lo: U32, nbrs: Array<U32>, r: Array<U32> & U32) -> G & U32:
  (off, +hi) = r
  count.tail(u, hi, off, bs(u, lo, hi, nbrs))

def count.lo(+u: U32, nbrs: Array<U32>, r: Array<U32> & U32) -> G & U32:
  (off, +lo) = r
  count.hi(u, lo, nbrs, off[(u + 1 : U32)])

# count u: the triangles u < v < w through u
def count(+u: U32, g: G) -> G & U32:
  G{off, nbrs} = g
  count.lo(u, nbrs, off[u])

@unsafe
def outer.next(+k: Nat, +u: U32, +acc: U32, r: G & U32) -> U32:
  (g, +c) = r
  outer.leaf(k, (u + 1 : U32), (acc + c : U32), g)

@unsafe
def outer.leaf(+k: Nat, +u: U32, +acc: U32, g: G) -> U32:
  match k:
    case 0n:
      acc
    case 1n+q:
      outer.next(q, u, acc, count(u, g))

# SeqBasis.reduce 100 op+ 0 (0, n) count
@unsafe
def outer(+b0: U32, +b1: U32, +n: U32, g: G) -> U32:
  outer.at(U32.is_eq((b1 - b0 : U32), 1), b0, b1, n, g)

@unsafe
def outer.at(one: Bool, +b0: U32, +b1: U32, +n: U32, g: G) -> U32:
  match one:
    case True{}:
      +lo = (b0 * 100 : U32)
      outer.leaf(U32.to_nat((U32.min((lo + 100 : U32), n) - lo : U32)), lo, 0, g)
    case False{}:
      outer.fork(b0, (b0 + U32.shr((b1 - b0 : U32)) : U32), b1, n, g.fork(g))

@unsafe
def outer.fork(+b0: U32, +mid: U32, +b1: U32, +n: U32, f: G & G) -> U32:
  (g0, g1) = f
  x y = outer(b0, mid, n, g0) outer(mid, b1, n, g1)
  (x + y : U32)

# Driver
# ------

def report(+n: U32, r: G & U32) -> String:
  (g, +m) = r
  "num vertices: " ++ U32.show(n) ++ "\nnum edges: " ++ U32.show(m) ++ "\nnum-triangles = " ++ U32.show(outer(0, (1 + (n - 1) / 100 : U32), n, g))

def run(+n: U32) -> String:
  report(n, graph(n, 10))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(1000000n, List.length(&1, String, args)))))
