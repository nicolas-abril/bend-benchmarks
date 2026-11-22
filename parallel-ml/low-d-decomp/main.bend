# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/low-d-decomp/
# main.sml and ldd-alt.sml, with MPLLang/mpllib @ 06b8a55d60's
# AdjacencyInt.sml (edge_map), AdjacencyGraph.sml (VertexSubset,
# randSymmGraph), Shuffle.sml, CountingSort.sml, SampleSort.sml (transpose,
# transposeBlocks), BinarySearch.sml and SeqBasis.sml; deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# low-d-decomp: a low-diameter decomposition of a symmetric graph of n
# vertices, n = 4,000,000 times the number of command-line words, average
# degree d = 10: AdjacencyGraph.randSymmGraph n d (MaPLe's harness reads an
# R-MAT graph file), built in parallel before the decomposition.
#
# LDD.ldd g 0.3: the vertices are shuffled (Shuffle.shuffle) and cut into
# pieces of floor(e ^ (0.3 i)) vertices (partition); in round i, the
# unclaimed vertices of piece i start their own clusters (SeqBasis.tabFilter
# 1000), join the frontier (VertexSubset.append: sparse below the threshold
# m div (20 (1 + m div n)), else dense), and edge_map grows every cluster by
# one hop: a sparse frontier claims each unvisited neighbour by a
# compare-and-swap of its visited flag (updatepar), a dense one lets each
# unvisited vertex take its first frontier neighbour's cluster (updateseq).
# Which cluster claims a vertex in a sparse round depends on the schedule;
# the centres do not. Prints the vertex and edge counts, as main.sml does,
# and, added, the number of clusters (main.sml's commented-out num clusters
# line) and a check, the sum of hash(c) over the centres c.
#
# The arrays are shared between the sides of every fork with Base's @unsafe
# Array.fork and Array.join: each side writes only its own slots, except the
# visited flags and the clusters and parents of claimed vertices (written by
# the claim's winner) and, in the graph build, the counts (Base's atomics,
# Array.atomic.cas and Array.atomic.add).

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

# Fork-join kit
# -------------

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
# Building the graph (in parallel)
# --------------------------------

# randSymmGraph's makeEdge i: (u, v)
def edge.u(+d: U32, +i: U32) -> U32:
  (2 * i / d : U32)

def edge.v(+n: U32, +d: U32, +i: U32) -> U32:
  +u = edge.u(d, i)
  +v = (hash(i) % (n - 1) : U32)
  wpick((v < u : U32), v, (v + 1 : U32))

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

# The graph's n and d
type ND is Data:
  ND{n: U32, d: U32}

def gb.e(+d: U32, +n: U32, +i: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  Array.set.fin(U32, Array.atomic.add(a, edge.v(n, d, i), 1))

# the degrees: edges [i, i + k) add one to both ends
@unsafe
def gb.degs(+k: Nat, +n: U32, +d: U32, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+q:
      gb.degs(q, n, d, (i + 1 : U32), gb.e(d, n, i, Array.atomic.add(a, edge.u(d, i), 1)))

@unsafe
def gb.deg.body(+e: ND, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  match e:
    case ND{+n, +d}:
      gb.degs(U32.to_nat((hi - lo : U32)), n, d, lo, a)

def gb.get(+e: U32, +i: U32, a: Array<U32>) -> Array<U32> & U32:
  a[i]

# The arrays of a build phase: the offsets (read), a count per vertex
# (cnt) and the edge slots (adj)
type B is Type:
  B{off: Array<U32>, cnt: Array<U32>, adj: Array<U32>}

def b.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>) -> B & B:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (B{a0, b0, c0}, B{a1, b1, c1})

def b.split(s: B) -> B & B:
  B{off, cnt, adj} = s
  b.mk(Array.fork(U32, off), Array.fork(U32, cnt), Array.fork(U32, adj))

def b.join(l: B, r: B) -> B:
  B{a0, b0, c0} = l
  B{a1, b1, c1} = r
  B{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1)}

def gb.put3(+x: U32, +k: U32, cnt: Array<U32>, adj: Array<U32>, r: Array<U32> & U32) -> B:
  (off, +o) = r
  B{off, cnt, adj[(o + k : U32)] <- x}

def gb.put1(+u: U32, +x: U32, off: Array<U32>, adj: Array<U32>, c: Array<U32> & U32) -> B:
  (cnt, +k) = c
  gb.put3(x, k, cnt, adj, off[u])

# x into the next free slot of u's list: a fetch-and-add on cnt[u]
def gb.put(+u: U32, +x: U32, s: B) -> B:
  B{off, cnt, adj} = s
  gb.put1(u, x, off, adj, Array.atomic.add(cnt, u, 1))

# the edge slots: edges [i, i + k) place both directions
@unsafe
def gb.fill(+k: Nat, +n: U32, +d: U32, +i: U32, s: B) -> B:
  match k:
    case 0n:
      s
    case 1n+q:
      gb.fill(q, n, d, (i + 1 : U32), gb.put(edge.v(n, d, i), edge.u(d, i), gb.put(edge.u(d, i), edge.v(n, d, i), s)))

@unsafe
def gb.fill.body(+e: ND, +lo: U32, +hi: U32, s: B) -> B:
  match e:
    case ND{+n, +d}:
      gb.fill(U32.to_nat((hi - lo : U32)), n, d, lo, s)

# the number of distinct values in the sorted a[j, j + k), after last
@unsafe
def gb.uniq(+k: Nat, +j: U32, +c: U32, +last: U32, a: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (a, c)
    case 1n+q:
      gb.uniq.at(q, j, c, last, a[j])

@unsafe
def gb.uniq.at(+q: Nat, +j: U32, +c: U32, +last: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  gb.uniq(q, (j + 1 : U32), (c + Bool.to_u32(U32.is_ne(x, last)) : U32), x, a)

@unsafe
def gb.sort.fin(+u: U32, off: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> B:
  (adj, +c) = r
  B{off, cnt[u] <- c, adj}

@unsafe
def gb.sort.hi(+u: U32, +lo: U32, cnt: Array<U32>, adj: Array<U32>, r: Array<U32> & U32) -> B:
  (off, +hi) = r
  gb.sort.fin(u, off, cnt, gb.uniq(U32.to_nat((hi - lo : U32)), lo, 0, 4294967295, insert_sort(lo, (hi - lo : U32), adj)))

@unsafe
def gb.sort.lo(+u: U32, cnt: Array<U32>, adj: Array<U32>, r: Array<U32> & U32) -> B:
  (off, +lo) = r
  gb.sort.hi(u, lo, cnt, adj, off[(u + 1 : U32)])

# vertices [u, u + k): sort the list, its distinct count into cnt[u]
@unsafe
def gb.sort(+k: Nat, +u: U32, s: B) -> B:
  match k:
    case 0n:
      s
    case 1n+q:
      B{off, cnt, adj} = s
      gb.sort(q, (u + 1 : U32), gb.sort.lo(u, cnt, adj, off[u]))

@unsafe
def gb.sort.body(+e: U32, +lo: U32, +hi: U32, s: B) -> B:
  gb.sort(U32.to_nat((hi - lo : U32)), lo, s)

# The copy phase: the old offsets and slots (read), the new offsets (read)
# and the neighbours
type C is Type:
  C{off: Array<U32>, adj: Array<U32>, noff: Array<U32>, nbrs: Array<U32>}

def c.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>) -> C & C:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (C{a0, b0, c0, d0}, C{a1, b1, c1, d1})

def c.split(s: C) -> C & C:
  C{off, adj, noff, nbrs} = s
  c.mk(Array.fork(U32, off), Array.fork(U32, adj), Array.fork(U32, noff), Array.fork(U32, nbrs))

def c.join(l: C, r: C) -> C:
  C{a0, b0, c0, d0} = l
  C{a1, b1, c1, d1} = r
  C{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1)}

@unsafe
def gb.cp.fin(off: Array<U32>, noff: Array<U32>, r: Cp & U32) -> C:
  (c, +w) = r
  Cp{adj, nbrs} = c
  C{off, adj, noff, nbrs}

@unsafe
def gb.cp.w(+lo: U32, +hi: U32, off: Array<U32>, adj: Array<U32>, nbrs: Array<U32>, r: Array<U32> & U32) -> C:
  (noff, +w) = r
  gb.cp.fin(off, noff, cp(U32.to_nat((hi - lo : U32)), lo, w, 4294967295, adj, nbrs))

@unsafe
def gb.cp.hi(+u: U32, +lo: U32, adj: Array<U32>, noff: Array<U32>, nbrs: Array<U32>, r: Array<U32> & U32) -> C:
  (off, +hi) = r
  gb.cp.w(lo, hi, off, adj, nbrs, noff[u])

@unsafe
def gb.cp.lo(+u: U32, adj: Array<U32>, noff: Array<U32>, nbrs: Array<U32>, r: Array<U32> & U32) -> C:
  (off, +lo) = r
  gb.cp.hi(u, lo, adj, noff, nbrs, off[(u + 1 : U32)])

# vertices [u, u + k): copy the sorted list without repeats to nbrs[noff[u]]
@unsafe
def gb.copy(+k: Nat, +u: U32, s: C) -> C:
  match k:
    case 0n:
      s
    case 1n+q:
      C{off, adj, noff, nbrs} = s
      gb.copy(q, (u + 1 : U32), gb.cp.lo(u, adj, noff, nbrs, off[u]))

@unsafe
def gb.copy.body(+e: U32, +lo: U32, +hi: U32, s: C) -> C:
  gb.copy(U32.to_nat((hi - lo : U32)), lo, s)

def gb.fin.m(nbrs: Array<U32>, r: Array<U32> & U32) -> G & U32:
  (noff, +m) = r
  (G{noff, nbrs}, m)

def gb.fin(+n: U32, s: C) -> G & U32:
  C{off, adj, noff, nbrs} = s
  gb.fin.m(nbrs, noff[n])

@unsafe
def gb.noff(+n: U32, +m: U32, off: Array<U32>, adj: Array<U32>, r: Array<U32> & Array<U32>) -> G & U32:
  (cnt, noff) = r
  gb.fin(n, pfor(~C, ~U32, ~c.split, ~c.join, ~gb.copy.body, 0, 1000, 0, n, C{off, adj, noff, Array.new(U32, depth((2 * m : U32)), 0)}))

@unsafe
def gb.sorted(+n: U32, +m: U32, s: B) -> G & U32:
  B{off, cnt, adj} = s
  gb.noff(n, m, off, adj, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~gb.get, 0, 10000, 0, n, cnt))

@unsafe
def gb.off(+n: U32, +m: U32, +d: U32, r: Array<U32> & Array<U32>) -> G & U32:
  (degs, off) = r
  gb.sorted(n, m, pfor(~B, ~U32, ~b.split, ~b.join, ~gb.sort.body, 0, 1000, 0, n, pfor(~B, ~ND, ~b.split, ~b.join, ~gb.fill.body, ND{n, d}, 10000, 0, m, B{off, Array.new(U32, depth(n), 0), Array.new(U32, depth((2 * m : U32)), 0)})))

# AdjacencyGraph.randSymmGraph n d: the graph and its number of (directed)
# edges. Edge i of m = ceil(n d / 2) joins u = 2i div d to v = hash(i) mod
# (n - 1), moved up by one when not below u. Built in parallel by counting:
# the degrees (parfor 10000 over the edges, fetch-and-add), their scan
# (SeqBasis.scan 10000), both directions of every edge placed (parfor 10000,
# a fetch-and-add per slot), each list sorted and its distinct values counted
# (parfor 1000 over the vertices), the counts scanned, and each list copied
# without repeats (parfor 1000). The placing order within a list varies, the
# sorted graph does not.
@unsafe
def graph(+n: U32, +d: U32) -> G & U32:
  +m = ((n * d + 1) / 2 : U32)
  gb.off(n, m, d, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~gb.get, 0, 10000, 0, n, pfor(~Array<U32>, ~ND, ~a.split, ~a.join, ~gb.deg.body, ND{n, d}, 10000, 0, m, Array.new(U32, depth(n), 0))))

# The frontier and the graph's offsets, for the degree scan
type Fr is Type:
  Fr{off: Array<U32>, fr: Array<U32>}

def fr.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>) -> Fr & Fr:
  (a0, a1) = a
  (b0, b1) = b
  (Fr{a0, b0}, Fr{a1, b1})

def fr.split(t: Fr) -> Fr & Fr:
  Fr{off, fr} = t
  fr.mk(Array.fork(U32, off), Array.fork(U32, fr))

def fr.join(l: Fr, r: Fr) -> Fr:
  Fr{a0, b0} = l
  Fr{a1, b1} = r
  Fr{Array.join(U32, a0, a1), Array.join(U32, b0, b1)}

def deg.hi(fr: Array<U32>, +lo: U32, r: Array<U32> & U32) -> Fr & U32:
  (off, +hi) = r
  (Fr{off, fr}, (hi - lo : U32))

def deg.lo(fr: Array<U32>, +v: U32, r: Array<U32> & U32) -> Fr & U32:
  (off, +lo) = r
  deg.hi(fr, lo, off[(v + 1 : U32)])

def deg.v(off: Array<U32>, r: Array<U32> & U32) -> Fr & U32:
  (fr, +v) = r
  deg.lo(fr, v, off[v])

# the degree of frontier vertex i
def deg(+e: U32, +i: U32, t: Fr) -> Fr & U32:
  Fr{off, fr} = t
  deg.v(off, fr[i])

# Fork-join helpers of samplesort's port (matrixDandC, transpose, transposeBlocks)
# ----------------------------------------------------------------------------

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

# CountingSort over Cs{In (read), Out, Counts}
type Cs is Type:
  Cs{inp: Array<U32>, out: Array<U32>, cnt: Array<U32>}

def cs.mk(b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>) -> Cs & Cs:
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (Cs{b0, c0, d0}, Cs{b1, c1, d1})

def cs.split(s: Cs) -> Cs & Cs:
  Cs{inp, out, cnt} = s
  cs.mk(Array.fork(U32, inp), Array.fork(U32, out), Array.fork(U32, cnt))

def cs.join(l: Cs, r: Cs) -> Cs:
  Cs{b0, c0, d0} = l
  Cs{b1, c1, d1} = r
  Cs{Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1)}

# an element and its key
type Kx is Type:
  Kx{s: Cs, x: U32, j: U32}

def key.x(+i: U32, +mask: U32, out: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Kx:
  (inp, +x) = r
  Kx{Cs{inp, out, cnt}, x, (hash(i) .&. mask : U32)}

# In[i] and its key, rand_pos i = hash(seed + i) & mask, seed 0
def key(+i: U32, +mask: U32, s: Cs) -> Kx:
  Cs{inp, out, cnt} = s
  key.x(i, mask, out, cnt, inp[i])

def cs.bump.at(+j: U32, inp: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Cs:
  (cnt, +c) = r
  Cs{inp, out, cnt[j] <- (c + 1 : U32)}

def cs.bump(+j: U32, s: Cs) -> Cs:
  Cs{inp, out, cnt} = s
  cs.bump.at(j, inp, out, cnt[j])

def cs.zero(+k: Nat, +i: U32, s: Cs) -> Cs:
  match k:
    case 0n:
      s
    case 1n+q:
      Cs{inp, out, cnt} = s
      cs.zero(q, (i + 1 : U32), Cs{inp, out, cnt[i] <- 0})

@unsafe
def cs.count.k(+q: Nat, +i: U32, +cb: U32, +mask: U32, r: Kx) -> Cs:
  Kx{s, +x, +j} = r
  cs.count(q, (i + 1 : U32), cb, mask, cs.bump((cb + j : U32), s))

@unsafe
def cs.count(+k: Nat, +i: U32, +cb: U32, +mask: U32, s: Cs) -> Cs:
  match k:
    case 0n:
      s
    case 1n+q:
      cs.count.k(q, i, cb, mask, key(i, mask, s))

@unsafe
def cs.pre.at(+q: Nat, +i: U32, +acc: U32, inp: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Cs:
  (cnt, +t) = r
  cs.pre(q, (i + 1 : U32), (acc + t : U32), Cs{inp, out, cnt[i] <- acc})

# Counts[i] = the sum before it, in place
@unsafe
def cs.pre(+k: Nat, +i: U32, +acc: U32, s: Cs) -> Cs:
  match k:
    case 0n:
      s
    case 1n+q:
      Cs{inp, out, cnt} = s
      cs.pre.at(q, i, acc, inp, out, cnt[i])

@unsafe
def cs.place.at(+q: Nat, +i: U32, +st: U32, +cb: U32, +mask: U32, +x: U32, +j: U32, inp: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Cs:
  (cnt, +k) = r
  cs.place(q, (i + 1 : U32), st, cb, mask, Cs{inp, out[(st + k : U32)] <- x, cnt[(cb + j : U32)] <- (k + 1 : U32)})

@unsafe
def cs.place.k(+q: Nat, +i: U32, +st: U32, +cb: U32, +mask: U32, r: Kx) -> Cs:
  Kx{s, +x, +j} = r
  Cs{inp, out, cnt} = s
  cs.place.at(q, i, st, cb, mask, x, j, inp, out, cnt[(cb + j : U32)])

# Out[st + Counts[j]] = In[i], Counts[j] + 1, j the key
@unsafe
def cs.place(+k: Nat, +i: U32, +st: U32, +cb: U32, +mask: U32, s: Cs) -> Cs:
  match k:
    case 0n:
      s
    case 1n+q:
      cs.place.k(q, i, st, cb, mask, key(i, mask, s))

@unsafe
def cs.back.at(+q: Nat, +i: U32, +acc: U32, inp: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Cs:
  (cnt, +t) = r
  cs.back(q, (i + 1 : U32), t, Cs{inp, out, cnt[i] <- (t - acc : U32)})

# Counts back to counts (genOffsets false)
@unsafe
def cs.back(+k: Nat, +i: U32, +acc: U32, s: Cs) -> Cs:
  match k:
    case 0n:
      s
    case 1n+q:
      Cs{inp, out, cnt} = s
      cs.back.at(q, i, acc, inp, out, cnt[i])

@unsafe
def cs.shift.at(+q: Nat, +i: U32, inp: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Cs:
  (cnt, +t) = r
  cs.shift(q, (i - 1 : U32), Cs{inp, out, cnt[(i + 1 : U32)] <- t})

# forBackwards: Counts[i + 1] = Counts[i] (genOffsets true)
@unsafe
def cs.shift(+k: Nat, +i: U32, s: Cs) -> Cs:
  match k:
    case 0n:
      s
    case 1n+q:
      Cs{inp, out, cnt} = s
      cs.shift.at(q, i, inp, out, cnt[i])

# seqSortInternal over In[st, st + len), Counts[cb, cb + m)
@unsafe
def ssi(gen: Bool, +st: U32, +len: U32, +cb: U32, +m: U32, +mask: U32, s: Cs) -> Cs:
  match gen:
    case True{}:
      ssi.gen(m, cs.place(U32.to_nat(len), st, st, cb, mask, cs.pre(U32.to_nat(m), cb, 0, cs.count(U32.to_nat(len), st, cb, mask, cs.zero(U32.to_nat(m), cb, s)))))
    case False{}:
      cs.back(U32.to_nat(m), cb, 0, cs.place(U32.to_nat(len), st, st, cb, mask, cs.pre(U32.to_nat(m), cb, 0, cs.count(U32.to_nat(len), st, cb, mask, cs.zero(U32.to_nat(m), cb, s)))))

@unsafe
def ssi.gen(+m: U32, s: Cs) -> Cs:
  ssi.zero(cs.shift(U32.to_nat((m - 1 : U32)), (m - 2 : U32), s))

def ssi.zero(s: Cs) -> Cs:
  Cs{inp, out, cnt} = s
  Cs{inp, out, cnt[0] <- 0}

# n, blocks, block size, buckets, padded buckets
type CN is Data:
  CN{n: U32, nb: U32, bs: U32, nk: U32, pad: U32}

@unsafe
def ssi.loop(+k: Nat, +i: U32, +e: CN, s: Cs) -> Cs:
  match k:
    case 0n:
      s
    case 1n+q:
      match e:
        case CN{+n, +nb, +bs, +nk, +pad}:
          +st = U32.min((i * bs : U32), n)
          ssi.loop(q, (i + 1 : U32), e, ssi(False{}, st, (U32.min(((i + 1) * bs : U32), n) - st : U32), (i * pad : U32), pad, (nk - 1 : U32), s))

# CountingSort's parfor 1 over its blocks
@unsafe
def ssi.body(+e: CN, +lo: U32, +hi: U32, s: Cs) -> Cs:
  ssi.loop(U32.to_nat((hi - lo : U32)), lo, e, s)

def bo.at(+i: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (d, +x) = r
  (d, x)

# The bucket offsets: (dest offsets, bucketOffsets)
@unsafe
def bo.loop(+k: Nat, +i: U32, +e: CN, t: Two) -> Two:
  match k:
    case 0n:
      t
    case 1n+q:
      match e:
        case CN{+n, +nb, +bs, +nk, +pad}:
          Two{d, b} = t
          bo.loop(q, (i + 1 : U32), e, bo.put(i, nk, n, b, d[(i * nb : U32)]))

def bo.put(+i: U32, +nk: U32, +n: U32, b: Array<U32>, r: Array<U32> & U32) -> Two:
  (d, +x) = r
  Two{d, b[i] <- wpick(U32.is_eq(i, nk), n, x)}

# Seq.tabulate (fn i => if i = numBuckets then n else destOffsets[i * numBlocks])
@unsafe
def bo.body(+e: CN, +lo: U32, +hi: U32, t: Two) -> Two:
  bo.loop(U32.to_nat((hi - lo : U32)), lo, e, t)

# (C, bucketOffsets)
@unsafe
def csort.bo(+e: CN, c: Array<U32>, t: Two) -> Two:
  match e:
    case CN{+n, +nb, +bs, +nk, +pad}:
      Two{d, bo} = t
      Two{c, bo}

@unsafe
def csort.c(+e: CN, d: Array<U32>, q: Q5) -> Two:
  match e:
    case CN{+n, +nb, +bs, +nk, +pad}:
      Q5{b, so, d2, cnt, c} = q
      csort.bo(e, c, pfor(~Two, ~CN, ~two.split, ~two.join, ~bo.body, e, 5000, 0, (nk + 1 : U32), Two{d, Array.new(U32, depth((nk + 1 : U32)), 0)}))

@unsafe
def csort.d(+e: CN, b: Array<U32>, so: Array<U32>, cnt: Array<U32>, r: Array<U32> & Array<U32>) -> Two:
  match e:
    case CN{+n, +nb, +bs, +nk, +pad}:
      (tc, d) = r
      pair.go(Array<U32>, Array<U32>, Two, Array.fork(U32, d), d0 => d1 => csort.c(e, d1, mdc(~Q5, ~q5.split, ~q5.join, ~tb.base, U32.is_lt((nb * pad : U32), 500), U32.is_gt(pad, nb), RC{nb, pad}, 500, 0, nb, 0, pad, Q5{b, so, d0, cnt, Array.new(U32, depth(n), 0)})))

@unsafe
def csort.t(+e: CN, b: Array<U32>, so: Array<U32>, t: Two) -> Two:
  match e:
    case CN{+n, +nb, +bs, +nk, +pad}:
      Two{cnt, tc} = t
      csort.d(e, b, so, cnt, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~gb.get, 0, 5000, 0, (nb * pad : U32), tc))

@unsafe
def csort.so(+e: CN, b: Array<U32>, r: Array<U32> & Array<U32>) -> Two:
  match e:
    case CN{+n, +nb, +bs, +nk, +pad}:
      (cnt, so) = r
      csort.t(e, b, so, mdc(~Two, ~two.split, ~two.join, ~tr.base, U32.is_lt((nb * pad : U32), 8000), U32.is_gt(pad, nb), RC{nb, pad}, 8000, 0, nb, 0, pad, Two{cnt, Array.new(U32, depth((nb * pad : U32)), 0)}))

@unsafe
def csort.blocks(+e: CN, s: Cs) -> Two:
  match e:
    case CN{+n, +nb, +bs, +nk, +pad}:
      Cs{inp, b, cnt} = s
      csort.so(e, b, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~gb.get, 0, 5000, 0, (nb * pad : U32), cnt))

@unsafe
def csort.seq(+n: U32, +nk: U32, s: Cs) -> Two:
  csort.seq.fin(n, nk, ssi(True{}, 0, n, 0, nk, (nk - 1 : U32), s))

def csort.seq.fin(+n: U32, +nk: U32, s: Cs) -> Two:
  Cs{inp, out, cnt} = s
  Two{out, cnt[nk] <- n}

@unsafe
def csort.go(sq: Bool, +n: U32, +nk: U32, +nb: U32, inp: Array<U32>) -> Two:
  match sq:
    case True{}:
      csort.seq(n, nk, Cs{inp, Array.new(U32, depth(n), 0), Array.new(U32, depth((nk + 1 : U32)), 0)})
    case False{}:
      +pad = U32.max(nk, 16)
      +e = {CN{n, nb, ((n - 1) / nb + 1 : U32), nk, pad} : CN}
      csort.blocks(e, pfor(~Cs, ~CN, ~cs.split, ~cs.join, ~ssi.body, e, 1, 0, nb, Cs{inp, Array.new(U32, depth(n), 0), Array.new(U32, depth((nb * pad : U32)), 0)}))

# CountingSort.sort In key numBuckets: (C, the bucket offsets); sequential when there are at most one block of
# numBuckets * 32 or under 8192 elements
@unsafe
def csort(+n: U32, +nk: U32, inp: Array<U32>) -> Two:
  +nb = (n / (nk * 32) : U32)
  csort.go(U32.is_le(nb, 1) || (n < 8192 : U32), n, nk, nb, inp)

# Shuffle.shuffle
# ---------------

def swap.put(+i: U32, +j: U32, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +y) = r
  a = a[i] <- y
  a[j] <- x

def swap.get(+i: U32, +j: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  swap.put(i, j, x, a[j])

def swap(+i: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  swap.get(i, j, a[i])

# inplace_seq_shuffle s l r seed (seed 0): for li from l while r - li >= 2,
# swap li with rand_idx li = hash(seed + li) mod (li - l + 1) + l
def ksh(+k: Nat, +li: U32, +l: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+q:
      ksh(q, (li + 1 : U32), l, swap(li, (hash(li) % (li - l + 1) + l : U32), a))

def kb.hi(+i: U32, +l: U32, c: Array<U32>, r: Array<U32> & U32) -> Two:
  (bo, +h) = r
  Two{ksh(U32.to_nat((U32.max((h - l : U32), 1) - 1 : U32)), l, l, c), bo}

def kb.lo(+i: U32, c: Array<U32>, r: Array<U32> & U32) -> Two:
  (bo, +l) = r
  kb.hi(i, l, c, bo[(i + 1 : U32)])

@unsafe
def kb(+k: Nat, +i: U32, t: Two) -> Two:
  match k:
    case 0n:
      t
    case 1n+q:
      Two{c, bo} = t
      kb(q, (i + 1 : U32), kb.lo(i, c, bo[i]))

# ForkJoin.parfor 1 (0, num_buckets) bucket_shuffle, over Two{C, the bucket offsets}
@unsafe
def kb.body(+e: U32, +lo: U32, +hi: U32, t: Two) -> Two:
  kb(U32.to_nat((hi - lo : U32)), lo, t)

def shuffled(t: Two) -> Array<U32>:
  Two{c, bo} = t
  c

def id.loop(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+q:
      id.loop(q, (i + 1 : U32), a[i] <- i)

# Seq.tabulate (fn i => i), block [lo, hi)
def id.body(+e: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  id.loop(U32.to_nat((hi - lo : U32)), lo, a)

# Shuffle.shuffle (Seq.tabulate (fn i => i) n) 0, for n >= 1000 (bucket_shuffle):
# a CountingSort by rand_pos into 2 ^ ((log2_up n - 7) div 2) buckets, then a
# Knuth shuffle of each bucket in parallel
@unsafe
def shuffle(+n: U32) -> Array<U32>:
  +nk = U32.shln(1, U32.to_nat(((U32.from_nat(U32.log2((n - 1 : U32))) + 1 - 7) / 2 : U32)))
  shuffled(pfor(~Two, ~U32, ~two.split, ~two.join, ~kb.body, 0, 1, 0, nk, csort(n, nk, pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~id.body, 0, 5000, 0, n, Array.new(U32, depth(n), 0)))))

# LDD's updates: f mode (s, d) on Ph{the visited flags, the (cluster,
# parent) pairs}, d or -1; mode 0 is updatepar, 1 updateseq
# -----------------------------------------------------------------------

type Ph is Type:
  Ph{p: Array<U32>, pr: Array<U32>}

def ef.cl(+s: U32, +d: U32, vis: Array<U32>, r: Array<U32> & U32) -> Ph & U32:
  (cp, +cl) = r
  cp = cp[(2 * d : U32)] <- cl
  (Ph{vis, cp[(2 * d + 1 : U32)] <- s}, d)

# cluster[d] = cluster[s], parent[d] = s, SOME d
def ef.claim(+s: U32, +d: U32, vis: Array<U32>, cp: Array<U32>) -> Ph & U32:
  ef.cl(s, d, vis, cp[(2 * s : U32)])

def ef.won(ok: Bool, +s: U32, +d: U32, vis: Array<U32>, cp: Array<U32>) -> Ph & U32:
  match ok:
    case True{}:
      ef.claim(s, d, vis, cp)
    case False{}:
      (Ph{vis, cp}, 4294967295)

def ef.par(+s: U32, +d: U32, cp: Array<U32>, r: Array<U32> & U32) -> Ph & U32:
  (vis, +old) = r
  ef.won(U32.is_eq(old, 0), s, d, vis, cp)

def ef.seq2(seen: Bool, +s: U32, +d: U32, vis: Array<U32>, cp: Array<U32>) -> Ph & U32:
  match seen:
    case True{}:
      (Ph{vis, cp}, 4294967295)
    case False{}:
      ef.claim(s, d, vis[d] <- 1, cp)

def ef.seq(+s: U32, +d: U32, cp: Array<U32>, r: Array<U32> & U32) -> Ph & U32:
  (vis, +x) = r
  ef.seq2(U32.is_ne(x, 0), s, d, vis, cp)

def ef.go(par: Bool, +s: U32, +d: U32, vis: Array<U32>, cp: Array<U32>) -> Ph & U32:
  match par:
    case True{}:
      ef.par(s, d, cp, Array.atomic.cas(vis, d, 0, 1))
    case False{}:
      ef.seq(s, d, cp, vis[d])

def ef(+mode: U32, +s: U32, +d: U32, t: Ph) -> Ph & U32:
  Ph{p, pr} = t
  ef.go(U32.is_eq(mode, 0), s, d, p, pr)

def eh.at(pr: Array<U32>, r: Array<U32> & U32) -> Ph & Bool:
  (p, +x) = r
  (Ph{p, pr}, U32.is_eq(x, 0))

# cond u = not visited[u]
def eh(+d: U32, t: Ph) -> Ph & Bool:
  Ph{p, pr} = t
  eh.at(pr, p[d])

# The graph, the visited flags, the (cluster, parent) pairs
type W is Type:
  W{off: Array<U32>, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>}

# AdjacencyGraph.VertexSubset and AdjInt.edge_map
# ------------------------------------------------

# A vertex subset: SPARSE (the vertices, their count) or DENSE (n flags)
type VS is Type:
  Sp{a: Array<U32>, len: U32}
  De{a: Array<U32>}

# The edge_map's constants: the update mode, n, the threshold
type EC is Data:
  EC{mode: U32, n: U32, thr: U32}

# Two{s, d}: d[s[i]] = 1, i in [lo, hi)
@unsafe
def s2d.at(+q: Nat, +i: U32, d: Array<U32>, r: Array<U32> & U32) -> Two:
  (s, +v) = r
  s2d(q, (i + 1 : U32), Two{s, d[v] <- 1})

@unsafe
def s2d(+k: Nat, +i: U32, t: Two) -> Two:
  match k:
    case 0n:
      t
    case 1n+q:
      Two{s, d} = t
      s2d.at(q, i, d, s[i])

@unsafe
def s2d.body(+e: U32, +lo: U32, +hi: U32, t: Two) -> Two:
  s2d(U32.to_nat((hi - lo : U32)), lo, t)

def s2d.fin(t: Two) -> VS:
  Two{s, d} = t
  De{d}

# sparse_to_dense: the flags tabulated 0, then Seq.foreach s (parfor 5000)
@unsafe
def sparse_to_dense(+n: U32, +len: U32, s: Array<U32>) -> VS:
  s2d.fin(pfor(~Two, ~U32, ~two.split, ~two.join, ~s2d.body, 0, 5000, 0, len, Two{s, Array.new(U32, depth(n), 0)}))

# The dense-to-sparse phase: the flags, their offsets (both read), the vertices
type D3 is Type:
  D3{d: Array<U32>, os: Array<U32>, sp: Array<U32>}

def d3.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>) -> D3 & D3:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (D3{a0, b0, c0}, D3{a1, b1, c1})

def d3.split(s: D3) -> D3 & D3:
  D3{d, os, sp} = s
  d3.mk(Array.fork(U32, d), Array.fork(U32, os), Array.fork(U32, sp))

def d3.join(l: D3, r: D3) -> D3:
  D3{a0, b0, c0} = l
  D3{a1, b1, c1} = r
  D3{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1)}

@unsafe
def d2s.o(+q: Nat, +i: U32, d: Array<U32>, sp: Array<U32>, r: Array<U32> & U32) -> D3:
  (os, +o) = r
  d2s(q, (i + 1 : U32), D3{d, os, sp[o] <- i})

@unsafe
def d2s.f(one: Bool, +q: Nat, +i: U32, d: Array<U32>, os: Array<U32>, sp: Array<U32>) -> D3:
  match one:
    case True{}:
      d2s.o(q, i, d, sp, os[i])
    case False{}:
      d2s(q, (i + 1 : U32), D3{d, os, sp})

@unsafe
def d2s.at(+q: Nat, +i: U32, os: Array<U32>, sp: Array<U32>, r: Array<U32> & U32) -> D3:
  (d, +x) = r
  d2s.f(U32.is_eq(x, 1), q, i, d, os, sp)

@unsafe
def d2s(+k: Nat, +i: U32, t: D3) -> D3:
  match k:
    case 0n:
      t
    case 1n+q:
      D3{d, os, sp} = t
      d2s.at(q, i, os, sp, d[i])

@unsafe
def d2s.body(+e: U32, +lo: U32, +hi: U32, t: D3) -> D3:
  d2s(U32.to_nat((hi - lo : U32)), lo, t)

def d2s.fin(+tot: U32, t: D3) -> VS:
  D3{d, os, sp} = t
  Sp{sp, tot}

@unsafe
def d2s.tot(+n: U32, d: Array<U32>, r: Array<U32> & U32) -> VS:
  (os, +tot) = r
  d2s.fin(tot, pfor(~D3, ~U32, ~d3.split, ~d3.join, ~d2s.body, 0, 5000, 0, n, D3{d, os, Array.new(U32, depth(tot), 0)}))

@unsafe
def d2s.os(+n: U32, r: Array<U32> & Array<U32>) -> VS:
  (d, os) = r
  d2s.tot(n, d, os[n])

# dense_to_sparse: Seq.scan op+ 0 of the flags, then Seq.foreach (parfor
# 5000) writing each set vertex at its offset
@unsafe
def dense_to_sparse(+n: U32, d: Array<U32>) -> VS:
  d2s.os(n, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~gb.get, 0, 5000, 0, n, d))

# from_sparse_rep s threshold n
@unsafe
def from_sparse(+thr: U32, +n: U32, +len: U32, s: Array<U32>) -> VS:
  fsr.go((len < thr : U32), n, len, s)

@unsafe
def fsr.go(small: Bool, +n: U32, +len: U32, s: Array<U32>) -> VS:
  match small:
    case True{}:
      Sp{s, len}
    case False{}:
      sparse_to_dense(n, len, s)

# from_dense_rep s (SOME count) threshold
@unsafe
def from_dense(+thr: U32, +n: U32, +count: U32, d: Array<U32>) -> VS:
  fdr.go((count < thr : U32), n, d)

@unsafe
def fdr.go(small: Bool, +n: U32, d: Array<U32>) -> VS:
  match small:
    case True{}:
      dense_to_sparse(n, d)
    case False{}:
      De{d}

@unsafe
def sum.fold(+k: Nat, +i: U32, +c: U32, a: Array<U32>) -> U32:
  match k:
    case 0n:
      c
    case 1n+q:
      sum.at(q, i, c, a[i])

@unsafe
def sum.at(+q: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> U32:
  (a, +x) = r
  sum.fold(q, (i + 1 : U32), (c + x : U32), a)

def add2(a: U32, b: U32) -> U32:
  (a + b : U32)

# Seq.reduce op+ 0 (SeqBasis.reduce 5000), block b
@unsafe
def sum.leaf(+n: U32, +b: U32, a: Array<U32>) -> U32:
  +lo = (b * 5000 : U32)
  sum.fold(U32.to_nat((U32.min((lo + 5000 : U32), n) - lo : U32)), lo, 0, a)

def blocks(+n: U32, +k: U32) -> U32:
  (1 + (n - 1) / k : U32)

@unsafe
def vs.sum(+n: U32, f: Array<U32> & Array<U32>) -> VS & U32:
  (a0, a1) = f
  (De{a0}, pred(~Array<U32>, ~U32, ~U32, ~a.split, ~sum.leaf, ~add2, n, 0, blocks(n, 5000), a1))

# VertexSubset.size
@unsafe
def vs.size(+n: U32, v: VS) -> VS & U32:
  match v:
    case Sp{a, +len}:
      (Sp{a, len}, len)
    case De{a}:
      vs.sum(n, Array.fork(U32, a))
# edge_map_sparse over Ms{the graph, p, pr, the vertices, their degree
# offsets (read), the store, the block counts}
# ----------------------------------------------------------------------

type Ms is Type:
  Ms{off: Array<U32>, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, a: Array<U32>, os: Array<U32>, st: Array<U32>, cnt: Array<U32>}

def ms.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>, e: Array<U32> & Array<U32>, f: Array<U32> & Array<U32>, g: Array<U32> & Array<U32>, h: Array<U32> & Array<U32>) -> Ms & Ms:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (e0, e1) = e
  (f0, f1) = f
  (g0, g1) = g
  (h0, h1) = h
  (Ms{a0, b0, c0, d0, e0, f0, g0, h0}, Ms{a1, b1, c1, d1, e1, f1, g1, h1})

def ms.split(s: Ms) -> Ms & Ms:
  Ms{off, nbrs, p, pr, a, os, st, cnt} = s
  ms.mk(Array.fork(U32, off), Array.fork(U32, nbrs), Array.fork(U32, p), Array.fork(U32, pr), Array.fork(U32, a), Array.fork(U32, os), Array.fork(U32, st), Array.fork(U32, cnt))

def ms.join(l: Ms, r: Ms) -> Ms:
  Ms{a0, b0, c0, d0, e0, f0, g0, h0} = l
  Ms{a1, b1, c1, d1, e1, f1, g1, h1} = r
  Ms{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1), Array.join(U32, e0, e1), Array.join(U32, f0, f1), Array.join(U32, g0, g1), Array.join(U32, h0, h1)}

# The positions of a map_seq: idx, hi, the block start lo, the vertex u, its
# index ui, the count
type MP is Data:
  MP{idx: U32, hi: U32, lo: U32, u: U32, ui: U32, c: U32}

@unsafe
def mq.x(+mode: U32, +m: MP, off: Array<U32>, nbrs: Array<U32>, a: Array<U32>, os: Array<U32>, st: Array<U32>, cnt: Array<U32>, r: Ph & U32) -> Ms & U32:
  match m:
    case MP{+idx, +hi, +lo, +u, +ui, +c}:
      (t, +x) = r
      Ph{p, pr} = t
      mq.put(U32.is_eq(x, 4294967295), mode, x, m, Ms{off, nbrs, p, pr, a, os, st, cnt})

@unsafe
def mq.put(none: Bool, +mode: U32, +x: U32, +m: MP, s: Ms) -> Ms & U32:
  match none:
    case True{}:
      match m:
        case MP{+idx, +hi, +lo, +u, +ui, +c}:
          mq(mode, MP{(idx + 1 : U32), hi, lo, u, ui, c}, s)
    case False{}:
      match m:
        case MP{+idx, +hi, +lo, +u, +ui, +c}:
          Ms{off, nbrs, p, pr, a, os, st, cnt} = s
          mq(mode, MP{(idx + 1 : U32), hi, lo, u, ui, (c + 1 : U32)}, Ms{off, nbrs, p, pr, a, os, st[(lo + c : U32)] <- x, cnt})

@unsafe
def mq.h(+mode: U32, +v: U32, +m: MP, off: Array<U32>, nbrs: Array<U32>, a: Array<U32>, os: Array<U32>, st: Array<U32>, cnt: Array<U32>, r: Ph & Bool) -> Ms & U32:
  (t, ok) = r
  mq.h2(ok, mode, v, m, off, nbrs, a, os, st, cnt, t)

@unsafe
def mq.h2(ok: Bool, +mode: U32, +v: U32, +m: MP, off: Array<U32>, nbrs: Array<U32>, a: Array<U32>, os: Array<U32>, st: Array<U32>, cnt: Array<U32>, t: Ph) -> Ms & U32:
  match ok:
    case True{}:
      match m:
        case MP{+idx, +hi, +lo, +u, +ui, +c}:
          mq.x(mode, m, off, nbrs, a, os, st, cnt, ef(mode, u, v, t))
    case False{}:
      match m:
        case MP{+idx, +hi, +lo, +u, +ui, +c}:
          Ph{p, pr} = t
          mq(mode, MP{(idx + 1 : U32), hi, lo, u, ui, c}, Ms{off, nbrs, p, pr, a, os, st, cnt})

@unsafe
def mq.v(+mode: U32, +m: MP, off: Array<U32>, p: Array<U32>, pr: Array<U32>, a: Array<U32>, os: Array<U32>, st: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Ms & U32:
  (nbrs, +v) = r
  mq.h(mode, v, m, off, nbrs, a, os, st, cnt, eh(v, Ph{p, pr}))

@unsafe
def mq.ou(+mode: U32, +m: MP, +ou: U32, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, a: Array<U32>, os: Array<U32>, st: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Ms & U32:
  match m:
    case MP{+idx, +hi, +lo, +u, +ui, +c}:
      (off, +o) = r
      mq.v(mode, m, off, p, pr, a, os, st, cnt, nbrs[(o + idx - ou : U32)])

@unsafe
def mq.adv(+mode: U32, +m: MP, off: Array<U32>, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, os: Array<U32>, st: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Ms & U32:
  match m:
    case MP{+idx, +hi, +lo, +u, +ui, +c}:
      (a, +u2) = r
      mq(mode, MP{idx, hi, lo, u2, (ui + 1 : U32), c}, Ms{off, nbrs, p, pr, a, os, st, cnt})

@unsafe
def mq.ouv(+mode: U32, +m: MP, off: Array<U32>, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, a: Array<U32>, st: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Ms & U32:
  match m:
    case MP{+idx, +hi, +lo, +u, +ui, +c}:
      (os, +ou) = r
      mq.ou(mode, m, ou, nbrs, p, pr, a, os, st, cnt, off[u])

@unsafe
def mq.e(+mode: U32, +m: MP, off: Array<U32>, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, a: Array<U32>, st: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Ms & U32:
  match m:
    case MP{+idx, +hi, +lo, +u, +ui, +c}:
      (os, +e) = r
      mq.step((idx >= e : U32), mode, m, off, nbrs, p, pr, a, os, st, cnt)

@unsafe
def mq.step(next: Bool, +mode: U32, +m: MP, off: Array<U32>, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, a: Array<U32>, os: Array<U32>, st: Array<U32>, cnt: Array<U32>) -> Ms & U32:
  match next:
    case True{}:
      match m:
        case MP{+idx, +hi, +lo, +u, +ui, +c}:
          mq.adv(mode, m, off, nbrs, p, pr, os, st, cnt, a[(ui + 1 : U32)])
    case False{}:
      match m:
        case MP{+idx, +hi, +lo, +u, +ui, +c}:
          mq.ouv(mode, m, off, nbrs, p, pr, a, st, cnt, os[ui])

@unsafe
def mq.go(done: Bool, +mode: U32, +m: MP, s: Ms) -> Ms & U32:
  match done:
    case True{}:
      match m:
        case MP{+idx, +hi, +lo, +u, +ui, +c}:
          (s, c)
    case False{}:
      match m:
        case MP{+idx, +hi, +lo, +u, +ui, +c}:
          Ms{off, nbrs, p, pr, a, os, st, cnt} = s
          mq.e(mode, m, off, nbrs, p, pr, a, st, cnt, os[(ui + 1 : U32)])

# map_seq idx (u, uidx) count: the block's edges [idx, hi), each (u, v) with
# h v given to f, the results packed from store[lo]
@unsafe
def mq(+mode: U32, +m: MP, s: Ms) -> Ms & U32:
  match m:
    case MP{+idx, +hi, +lo, +u, +ui, +c}:
      mq.go((idx >= hi : U32), mode, m, s)

@unsafe
def bsr.cmp(c: Cmp, +x: U32, +lo: U32, +mid: U32, +hi: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case LT{}:
      bsr(x, lo, mid, a)
    case EQ{}:
      (a, mid)
    case GT{}:
      bsr(x, (mid + 1 : U32), hi, a)

@unsafe
def bsr.at(+x: U32, +lo: U32, +mid: U32, +hi: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +y) = r
  bsr.cmp(U32.cmp(x, y), x, lo, mid, hi, a)

@unsafe
def bsr.go(empty: Bool, +x: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32> & U32:
  match empty:
    case True{}:
      (a, lo)
    case False{}:
      bsr.at(x, lo, (lo + (hi - lo) / 2 : U32), hi, a[(lo + (hi - lo) / 2 : U32)])

# BinarySearch.search Int.compare a x over [lo, hi)
@unsafe
def bsr(+x: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32> & U32:
  bsr.go(U32.is_eq(lo, hi), x, lo, hi, a)

# The constants of an edge_map_sparse: the mode, the vertices' count, the
# total out-degree
type ES is Data:
  ES{mode: U32, len: U32, tod: U32}

@unsafe
def mb.fin(+q: Nat, +b: U32, +e: ES, r: Ms & U32) -> Ms:
  (s, +c) = r
  Ms{off, nbrs, p, pr, a, os, st, cnt} = s
  mb(q, (b + 1 : U32), e, Ms{off, nbrs, p, pr, a, os, st, cnt[b] <- c})

@unsafe
def mb.u(+q: Nat, +b: U32, +e: ES, +ui: U32, off: Array<U32>, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, os: Array<U32>, st: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Ms:
  match e:
    case ES{+mode, +len, +tod}:
      (a, +u) = r
      mb.fin(q, b, e, mq(mode, MP{(b * 100 : U32), U32.min(((b + 1) * 100 : U32), tod), (b * 100 : U32), u, ui, 0}, Ms{off, nbrs, p, pr, a, os, st, cnt}))

@unsafe
def mb.ui(+q: Nat, +b: U32, +e: ES, +ai: U32, off: Array<U32>, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, a: Array<U32>, st: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Ms:
  (os, +y) = r
  +ui = (ai - Bool.to_u32((y > (b * 100 : U32) : U32)) : U32)
  mb.u(q, b, e, ui, off, nbrs, p, pr, os, st, cnt, a[ui])

@unsafe
def mb.a(+q: Nat, +b: U32, +e: ES, off: Array<U32>, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, a: Array<U32>, st: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Ms:
  (os, +ai) = r
  mb.ui(q, b, e, ai, off, nbrs, p, pr, a, st, cnt, os[ai])

# map_block b: ulo from a binary search of the block start in the offsets
@unsafe
def mb(+k: Nat, +b: U32, +e: ES, s: Ms) -> Ms:
  match k:
    case 0n:
      s
    case 1n+q:
      match e:
        case ES{+mode, +len, +tod}:
          Ms{off, nbrs, p, pr, a, os, st, cnt} = s
          mb.a(q, b, e, off, nbrs, p, pr, a, st, cnt, bsr((b * 100 : U32), 0, (len + 1 : U32), os))

# SeqBasis.tabulate 1 (0, numBlocks) map_block
@unsafe
def mb.body(+e: ES, +lo: U32, +hi: U32, s: Ms) -> Ms:
  mb(U32.to_nat((hi - lo : U32)), lo, e, s)

# The copy phase: the store, the output offsets (read), the result
type T3 is Type:
  T3{res: Array<U32>, oo: Array<U32>, out: Array<U32>}

def t3.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>) -> T3 & T3:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (T3{a0, b0, c0}, T3{a1, b1, c1})

def t3.split(s: T3) -> T3 & T3:
  T3{res, oo, out} = s
  t3.mk(Array.fork(U32, res), Array.fork(U32, oo), Array.fork(U32, out))

def t3.join(l: T3, r: T3) -> T3:
  T3{a0, b0, c0} = l
  T3{a1, b1, c1} = r
  T3{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1)}

@unsafe
def cpy.x(+k: Nat, +s: U32, +d: U32, oo: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> T3:
  (res, +x) = r
  cpy(k, (s + 1 : U32), (d + 1 : U32), T3{res, oo, out[d] <- x})

# out[d + j] = res[s + j], j < k
@unsafe
def cpy(+k: Nat, +s: U32, +d: U32, t: T3) -> T3:
  match k:
    case 0n:
      t
    case 1n+q:
      T3{res, oo, out} = t
      cpy.x(q, s, d, oo, out, res[s])

@unsafe
def cpb.hi(+b: U32, +bs: U32, +lo: U32, res: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> T3:
  (oo, +hi) = r
  cpy(U32.to_nat((hi - lo : U32)), (b * bs : U32), lo, T3{res, oo, out})

@unsafe
def cpb.lo(+b: U32, +bs: U32, res: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> T3:
  (oo, +lo) = r
  cpb.hi(b, bs, lo, res, out, oo[(b + 1 : U32)])

@unsafe
def cpb(+k: Nat, +b: U32, +bs: U32, t: T3) -> T3:
  match k:
    case 0n:
      t
    case 1n+q:
      T3{res, oo, out} = t
      cpb(q, (b + 1 : U32), bs, cpb.lo(b, bs, res, out, oo[b]))

# blocks [lo, hi) of bs results copied out from their offsets
@unsafe
def cpb.body(+bs: U32, +lo: U32, +hi: U32, t: T3) -> T3:
  cpb(U32.to_nat((hi - lo : U32)), lo, bs, t)

def em.out(t: T3) -> Array<U32>:
  T3{res, oo, out} = t
  out

@unsafe
def em.osz(+ec: EC, +tod: U32, +nb: U32, off: Array<U32>, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, st: Array<U32>, r: Array<U32> & U32) -> VS & W:
  match ec:
    case EC{+mode, +n, +thr}:
      (oo, +sz) = r
      (from_sparse(thr, n, sz, em.out(pfor(~T3, ~U32, ~t3.split, ~t3.join, ~cpb.body, 100, (tod / U32.max(sz, 1) : U32), 0, nb, T3{st, oo, Array.new(U32, depth(sz), 0)}))), W{off, nbrs, p, pr})

@unsafe
def em.cnt(+ec: EC, +tod: U32, +nb: U32, s: Ms) -> VS & W:
  Ms{off, nbrs, p, pr, a, os, st, cnt} = s
  em.oo(ec, tod, nb, off, nbrs, p, pr, a, os, st, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~gb.get, 0, 10000, 0, nb, cnt))

@unsafe
def em.oo(+ec: EC, +tod: U32, +nb: U32, off: Array<U32>, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, a: Array<U32>, os: Array<U32>, st: Array<U32>, r: Array<U32> & Array<U32>) -> VS & W:
  (cnt, oo) = r
  em.osz(ec, tod, nb, off, nbrs, p, pr, st, oo[nb])

@unsafe
def em.tod(empty: Bool, +ec: EC, +len: U32, +tod: U32, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, a: Array<U32>, off: Array<U32>, os: Array<U32>) -> VS & W:
  match empty:
    case True{}:
      (Sp{Array.new(U32, 1n, 0), 0}, W{off, nbrs, p, pr})
    case False{}:
      match ec:
        case EC{+mode, +n, +thr}:
          +nb = (1 + (tod - 1) / 100 : U32)
          em.cnt(ec, tod, nb, pfor(~Ms, ~ES, ~ms.split, ~ms.join, ~mb.body, ES{mode, len, tod}, 1, 0, nb, Ms{off, nbrs, p, pr, a, os, Array.new(U32, depth(tod), 0), Array.new(U32, depth(nb), 0)}))

@unsafe
def em.os(+ec: EC, +len: U32, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, r: Fr & Array<U32>) -> VS & W:
  (t, os) = r
  Fr{off, a} = t
  em.os2(ec, len, nbrs, p, pr, a, off, os[len])

@unsafe
def em.os2(+ec: EC, +len: U32, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, a: Array<U32>, off: Array<U32>, r: Array<U32> & U32) -> VS & W:
  (os, +tod) = r
  em.tod(U32.is_eq(tod, 0), ec, len, tod, nbrs, p, pr, a, off, os)

# edge_map_sparse g s f h: SeqBasis.scan 1000 of the vertices' degrees;
# blocks of k = 100 out-edges, in parallel (tabulate 1), map their edges and
# pack the results from the block's start; SeqBasis.scan 10000 of the block
# counts; the blocks copy out in parallel (parfor, grain edges / results);
# then from_sparse_rep
@unsafe
def em.sparse(+ec: EC, +len: U32, a: Array<U32>, w: W) -> VS & W:
  W{off, nbrs, p, pr} = w
  em.os(ec, len, nbrs, p, pr, scan(~Fr, ~U32, ~fr.split, ~fr.join, ~add32, ~deg, 0, 1000, 0, len, Fr{off, a}))
# edge_map_dense over Md{the graph, p, pr, the frontier flags (read), res}
# ------------------------------------------------------------------------

type Md is Type:
  Md{off: Array<U32>, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, fl: Array<U32>, res: Array<U32>}

def md.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>, e: Array<U32> & Array<U32>, f: Array<U32> & Array<U32>) -> Md & Md:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (e0, e1) = e
  (f0, f1) = f
  (Md{a0, b0, c0, d0, e0, f0}, Md{a1, b1, c1, d1, e1, f1})

def md.split(s: Md) -> Md & Md:
  Md{off, nbrs, p, pr, fl, res} = s
  md.mk(Array.fork(U32, off), Array.fork(U32, nbrs), Array.fork(U32, p), Array.fork(U32, pr), Array.fork(U32, fl), Array.fork(U32, res))

# the vertex v's loop over its neighbours nbrs[j, j + k): the first frontier
# neighbour u whose f (u, v) is SOME x sets res[x] and answers 1
@unsafe
def pv.x(+q: Nat, +j: U32, +v: U32, +mode: U32, off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, res: Array<U32>, r: Ph & U32) -> Md & U32:
  (t, +x) = r
  Ph{p, pr} = t
  pv.hit(U32.is_eq(x, 4294967295), q, j, v, x, mode, Md{off, nbrs, p, pr, fl, res})

@unsafe
def pv.hit(none: Bool, +q: Nat, +j: U32, +v: U32, +x: U32, +mode: U32, s: Md) -> Md & U32:
  match none:
    case True{}:
      pv(q, (j + 1 : U32), v, mode, s)
    case False{}:
      Md{off, nbrs, p, pr, fl, res} = s
      (Md{off, nbrs, p, pr, fl, res[x] <- 1}, 1)

@unsafe
def pv.in(one: Bool, +q: Nat, +j: U32, +v: U32, +u: U32, +mode: U32, off: Array<U32>, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, fl: Array<U32>, res: Array<U32>) -> Md & U32:
  match one:
    case True{}:
      pv.x(q, j, v, mode, off, nbrs, fl, res, ef(mode, u, v, Ph{p, pr}))
    case False{}:
      pv(q, (j + 1 : U32), v, mode, Md{off, nbrs, p, pr, fl, res})

@unsafe
def pv.f(+q: Nat, +j: U32, +v: U32, +u: U32, +mode: U32, off: Array<U32>, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, res: Array<U32>, r: Array<U32> & U32) -> Md & U32:
  (fl, +b) = r
  pv.in(U32.is_eq(b, 1), q, j, v, u, mode, off, nbrs, p, pr, fl, res)

@unsafe
def pv.u(+q: Nat, +j: U32, +v: U32, +mode: U32, off: Array<U32>, p: Array<U32>, pr: Array<U32>, fl: Array<U32>, res: Array<U32>, r: Array<U32> & U32) -> Md & U32:
  (nbrs, +u) = r
  pv.f(q, j, v, u, mode, off, nbrs, p, pr, res, fl[u])

@unsafe
def pv(+k: Nat, +j: U32, +v: U32, +mode: U32, s: Md) -> Md & U32:
  match k:
    case 0n:
      (s, 0)
    case 1n+q:
      Md{off, nbrs, p, pr, fl, res} = s
      pv.u(q, j, v, mode, off, p, pr, fl, res, nbrs[j])

@unsafe
def pv.hi(+v: U32, +mode: U32, +lo: U32, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, fl: Array<U32>, res: Array<U32>, r: Array<U32> & U32) -> Md & U32:
  (off, +hi) = r
  pv(U32.to_nat((hi - lo : U32)), lo, v, mode, Md{off, nbrs, p, pr, fl, res})

@unsafe
def pv.lo(+v: U32, +mode: U32, nbrs: Array<U32>, p: Array<U32>, pr: Array<U32>, fl: Array<U32>, res: Array<U32>, r: Array<U32> & U32) -> Md & U32:
  (off, +lo) = r
  pv.hi(v, mode, lo, nbrs, p, pr, fl, res, off[(v + 1 : U32)])

@unsafe
def pv.h(+v: U32, +mode: U32, off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, res: Array<U32>, r: Ph & Bool) -> Md & U32:
  (t, ok) = r
  pv.h2(ok, v, mode, off, nbrs, fl, res, t)

@unsafe
def pv.h2(ok: Bool, +v: U32, +mode: U32, off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, res: Array<U32>, t: Ph) -> Md & U32:
  match ok:
    case True{}:
      Ph{p, pr} = t
      pv.lo(v, mode, nbrs, p, pr, fl, res, off[v])
    case False{}:
      Ph{p, pr} = t
      (Md{off, nbrs, p, pr, fl, res}, 0)

# processVertex v: 0 unless h v
@unsafe
def pvx(+v: U32, +mode: U32, s: Md) -> Md & U32:
  Md{off, nbrs, p, pr, fl, res} = s
  pv.h(v, mode, off, nbrs, fl, res, eh(v, Ph{p, pr}))

@unsafe
def pvf.next(+q: Nat, +v: U32, +mode: U32, +c: U32, r: Md & U32) -> U32:
  (s, +x) = r
  pvf(q, (v + 1 : U32), mode, (c + x : U32), s)

@unsafe
def pvf(+k: Nat, +v: U32, +mode: U32, +c: U32, s: Md) -> U32:
  match k:
    case 0n:
      c
    case 1n+q:
      pvf.next(q, v, mode, c, pvx(v, mode, s))

# SeqBasis.reduce 1000 op+ 0 (0, n) processVertex, block b
@unsafe
def pvf.leaf(+e: EC, +b: U32, s: Md) -> U32:
  match e:
    case EC{+mode, +n, +thr}:
      +lo = (b * 1000 : U32)
      pvf(U32.to_nat((U32.min((lo + 1000 : U32), n) - lo : U32)), lo, mode, 0, s)

@unsafe
def emd.fin(+ec: EC, +count: U32, s: Md) -> VS & W:
  match ec:
    case EC{+mode, +n, +thr}:
      Md{off, nbrs, p, pr, fl, res} = s
      (from_dense(thr, n, count, res), W{off, nbrs, p, pr})

@unsafe
def emd.go(+ec: EC, f: Md & Md) -> VS & W:
  match ec:
    case EC{+mode, +n, +thr}:
      (s0, s1) = f
      emd.fin(ec, pred(~Md, ~EC, ~U32, ~md.split, ~pvf.leaf, ~add2, ec, 0, blocks(n, 1000), s0), s1)

# edge_map_dense g s f h: res tabulated 0, the count a reduce over the vertices
@unsafe
def em.dense(+ec: EC, fl: Array<U32>, w: W) -> VS & W:
  match ec:
    case EC{+mode, +n, +thr}:
      W{off, nbrs, p, pr} = w
      emd.go(ec, md.split(Md{off, nbrs, p, pr, fl, Array.new(U32, depth(n), 0)}))

# AdjInt.edge_map g vs (fpar, f) h: edge_map_sparse with fpar on a SPARSE
# subset, edge_map_dense with f on a DENSE one
@unsafe
def edge_map(+ep: EC, +es: EC, v: VS, w: W) -> VS & W:
  match v:
    case Sp{a, +len}:
      em.sparse(ep, len, a, w)
    case De{a}:
      em.dense(es, a, w)
# LDD.ldd
# -------

def w.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>) -> W & W:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (W{a0, b0, c0, d0}, W{a1, b1, c1, d1})

def w.split(s: W) -> W & W:
  W{off, nbrs, p, pr} = s
  w.mk(Array.fork(U32, off), Array.fork(U32, nbrs), Array.fork(U32, p), Array.fork(U32, pr))

def w.join(l: W, r: W) -> W:
  W{a0, b0, c0, d0} = l
  W{a1, b1, c1, d1} = r
  W{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1)}

# new_clusters' tabFilter over Nc{the shuffled vertices (read), the visited
# flags, the (cluster, parent) pairs, tmp, the block counts}
type Nc is Type:
  Nc{s: Array<U32>, p: Array<U32>, pr: Array<U32>, tmp: Array<U32>, cnt: Array<U32>}

def nc.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>, e: Array<U32> & Array<U32>) -> Nc & Nc:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (e0, e1) = e
  (Nc{a0, b0, c0, d0, e0}, Nc{a1, b1, c1, d1, e1})

def nc.split(t: Nc) -> Nc & Nc:
  Nc{s, p, pr, tmp, cnt} = t
  nc.mk(Array.fork(U32, s), Array.fork(U32, p), Array.fork(U32, pr), Array.fork(U32, tmp), Array.fork(U32, cnt))

def nc.join(l: Nc, r: Nc) -> Nc:
  Nc{a0, b0, c0, d0, e0} = l
  Nc{a1, b1, c1, d1, e1} = r
  Nc{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1), Array.join(U32, e0, e1)}

# The piece: its start w, its length, n
type PC is Data:
  PC{w: U32, len: U32, n: U32}

@unsafe
def ic.new(new: Bool, +q: Nat, +i: U32, +t: U32, +u: U32, +n: U32, s: Array<U32>, p: Array<U32>, pr: Array<U32>, tmp: Array<U32>, cnt: Array<U32>) -> Nc & U32:
  match new:
    case True{}:
      pr = pr[(2 * u : U32)] <- u
      ic(q, (i + 1 : U32), (t + 1 : U32), n, Nc{s, p[u] <- 1, pr, tmp[t] <- u, cnt})
    case False{}:
      ic(q, (i + 1 : U32), t, n, Nc{s, p, pr, tmp, cnt})

@unsafe
def ic.c(+q: Nat, +i: U32, +t: U32, +u: U32, +n: U32, s: Array<U32>, p: Array<U32>, tmp: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Nc & U32:
  (pr, +c) = r
  ic.new((c > n : U32), q, i, t, u, n, s, p, pr, tmp, cnt)

@unsafe
def ic.u(+q: Nat, +i: U32, +t: U32, +n: U32, p: Array<U32>, pr: Array<U32>, tmp: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Nc & U32:
  (s, +u) = r
  ic.c(q, i, t, u, n, s, p, tmp, cnt, pr[(2 * u : U32)])

# initialize_cluster over s[i, i + k), the new clusters packed from tmp[t]
@unsafe
def ic(+k: Nat, +i: U32, +t: U32, +n: U32, x: Nc) -> Nc & U32:
  match k:
    case 0n:
      (x, t)
    case 1n+q:
      Nc{s, p, pr, tmp, cnt} = x
      ic.u(q, i, t, n, p, pr, tmp, cnt, s[i])

@unsafe
def icb.fin(+q: Nat, +b: U32, +e: PC, r: Nc & U32) -> Nc:
  (x, +t) = r
  Nc{s, p, pr, tmp, cnt} = x
  icb(q, (b + 1 : U32), e, Nc{s, p, pr, tmp, cnt[b] <- (t - b * 1000 : U32)})

@unsafe
def icb(+k: Nat, +b: U32, +e: PC, x: Nc) -> Nc:
  match k:
    case 0n:
      x
    case 1n+q:
      match e:
        case PC{+w, +len, +n}:
          +lo = (b * 1000 : U32)
          icb.fin(q, b, e, ic(U32.to_nat((U32.min((lo + 1000 : U32), len) - lo : U32)), (w + lo : U32), lo, n, x))

# SeqBasis.tabFilter 1000's tabulate 1 over the blocks
@unsafe
def icb.body(+e: PC, +lo: U32, +hi: U32, x: Nc) -> Nc:
  icb(U32.to_nat((hi - lo : U32)), lo, e, x)

def blocksof(+n: U32, +k: U32) -> U32:
  (1 + (n - 1) / k : U32)

# The new clusters: (the shuffled vertices, the visited flags, the pairs, the
# new vertices and their count)
type NR is Type:
  NR{s: Array<U32>, p: Array<U32>, pr: Array<U32>, nc: Array<U32>, k: U32}

@unsafe
def nc.out(+k: U32, s: Array<U32>, p: Array<U32>, pr: Array<U32>, t: T3) -> NR:
  T3{tmp, oo, out} = t
  NR{s, p, pr, out, k}

@unsafe
def nc.sz(+len: U32, +m: U32, s: Array<U32>, p: Array<U32>, pr: Array<U32>, tmp: Array<U32>, r: Array<U32> & U32) -> NR:
  (oo, +k) = r
  nc.out(k, s, p, pr, pfor(~T3, ~U32, ~t3.split, ~t3.join, ~cpb.body, 1000, (len / U32.max(k, 1) : U32), 0, m, T3{tmp, oo, Array.new(U32, depth(k), 0)}))

@unsafe
def nc.scan(+len: U32, +m: U32, x: Nc) -> NR:
  Nc{s, p, pr, tmp, cnt} = x
  nc.oo(len, m, s, p, pr, tmp, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~gb.get, 0, 1000, 0, m, cnt))

@unsafe
def nc.oo(+len: U32, +m: U32, s: Array<U32>, p: Array<U32>, pr: Array<U32>, tmp: Array<U32>, r: Array<U32> & Array<U32>) -> NR:
  (cnt, oo) = r
  nc.sz(len, m, s, p, pr, tmp, oo[m])

# new_clusters = SeqBasis.tabFilter 1000 (0, length pri) (initialize_cluster
# o nth pri), pri = s[w, w + len)
@unsafe
def new_clusters(+w: U32, +len: U32, +n: U32, s: Array<U32>, p: Array<U32>, pr: Array<U32>) -> NR:
  +m = blocksof(len, 1000)
  nc.scan(len, m, pfor(~Nc, ~PC, ~nc.split, ~nc.join, ~icb.body, PC{w, len, n}, 1, 0, m, Nc{s, p, pr, Array.new(U32, depth(len), 0), Array.new(U32, depth(m), 0)}))

@unsafe
def app.x(+q: Nat, +i: U32, +len: U32, nc: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> T3:
  (ss, +x) = r
  app(q, (i + 1 : U32), len, T3{ss, nc, out[i] <- x})

@unsafe
def app.y(+q: Nat, +i: U32, +len: U32, ss: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> T3:
  (nc, +x) = r
  app(q, (i + 1 : U32), len, T3{ss, nc, out[i] <- x})

@unsafe
def app.at(first: Bool, +q: Nat, +i: U32, +len: U32, ss: Array<U32>, nc: Array<U32>, out: Array<U32>) -> T3:
  match first:
    case True{}:
      app.x(q, i, len, nc, out, ss[i])
    case False{}:
      app.y(q, i, len, ss, out, nc[(i - len : U32)])

@unsafe
def app(+k: Nat, +i: U32, +len: U32, t: T3) -> T3:
  match k:
    case 0n:
      t
    case 1n+q:
      T3{ss, nc, out} = t
      app.at((i < len : U32), q, i, len, ss, nc, out)

# Seq.append (ss, s): a tabulate (parfor 5000) over Two{ss, s} and the result
@unsafe
def app.body(+len: U32, +lo: U32, +hi: U32, t: T3) -> T3:
  app(U32.to_nat((hi - lo : U32)), lo, len, t)

def app.fin(+tot: U32, t: T3) -> VS:
  T3{ss, nc, out} = t
  Sp{out, tot}

def plug.fin(t: Two) -> Array<U32>:
  Two{s, d} = t
  d

@unsafe
def plug(+k: U32, s: Array<U32>, d: Array<U32>) -> Array<U32>:
  plug.fin(pfor(~Two, ~U32, ~two.split, ~two.join, ~s2d.body, 0, 5000, 0, k, Two{s, d}))

@unsafe
def append.sp(big: Bool, +len: U32, +k: U32, +n: U32, ss: Array<U32>, nc: Array<U32>) -> VS:
  match big:
    case True{}:
      De{plug(k, nc, plug(len, ss, Array.new(U32, depth(n), 0)))}
    case False{}:
      app.fin((len + k : U32), pfor(~T3, ~U32, ~t3.split, ~t3.join, ~app.body, len, 5000, 0, (len + k : U32), T3{ss, nc, Array.new(U32, depth((len + k : U32)), 0)}))

# VertexSubset.append (vs, threshold) s n: a sparse subset grows by Seq.append
# or, past the threshold, becomes dense (plugOnes of both); a dense one gets
# plugOnes s
@unsafe
def append(+thr: U32, +n: U32, +k: U32, nc: Array<U32>, v: VS) -> VS:
  match v:
    case Sp{ss, +len}:
      append.sp(((len + k : U32) > thr : U32), len, k, n, ss, nc)
    case De{d}:
      De{plug(k, nc, d)}

# The rounds' constants: n, the threshold, the number of pieces
type LC is Data:
  LC{n: U32, thr: U32}

@unsafe
def rd.map(+i: U32, +w: U32, +e: LC, bt: Array<U32>, off: Array<U32>, nbrs: Array<U32>, r: NR, fr: VS) -> W:
  match e:
    case LC{+n, +thr}:
      NR{s, p, pr, nc, +k} = r
      rd.next(i, w, e, s, bt, edge_map(EC{0, n, thr}, EC{1, n, thr}, append(thr, n, k, nc, fr), W{off, nbrs, p, pr}))

@unsafe
def rd.next(+i: U32, +w: U32, +e: LC, s: Array<U32>, bt: Array<U32>, r: VS & W) -> W:
  (fr, w2) = r
  rd(i, w, e, s, bt, fr, w2)

@unsafe
def rd.go(last: Bool, +i: U32, +w: U32, +r: U32, +e: LC, s: Array<U32>, bt: Array<U32>, fr: VS, x: W) -> W:
  match e:
    case LC{+n, +thr}:
      W{off, nbrs, p, pr} = x
      rd.last(last, i, U32.min(r, n), e, bt, off, nbrs, fr, new_clusters(w, (U32.min(r, n) - w : U32), n, s, p, pr))

@unsafe
def rd.last(last: Bool, +i: U32, +r: U32, +e: LC, bt: Array<U32>, off: Array<U32>, nbrs: Array<U32>, fr: VS, nr: NR) -> W:
  match last:
    case True{}:
      rd.done(bt, rd.map0(e, off, nbrs, nr, fr))
    case False{}:
      rd.map(i, r, e, bt, off, nbrs, nr, fr)

@unsafe
def rd.map0(+e: LC, off: Array<U32>, nbrs: Array<U32>, r: NR, fr: VS) -> VS & W:
  match e:
    case LC{+n, +thr}:
      NR{s, p, pr, nc, +k} = r
      edge_map(EC{0, n, thr}, EC{1, n, thr}, append(thr, n, k, nc, fr), W{off, nbrs, p, pr})

@unsafe
def rd.done(bt: Array<U32>, r: VS & W) -> W:
  (fr, w) = r
  w

@unsafe
def rd.b(+i: U32, +w: U32, +e: LC, s: Array<U32>, fr: VS, x: W, r: Array<U32> & U32) -> W:
  match e:
    case LC{+n, +thr}:
      (bt, +bi) = r
      rd.go(((w + bi : U32) >= n : U32), (i + 1 : U32), w, (w + bi : U32), e, s, bt, fr, x)

# ldd_helper fr i over the pieces of partition n b: piece i is s[w, w + bi)
# with bi = floor (e ^ (b i)), the last one ending at n; its new clusters
# join the frontier (append), then edge_map (updatepar, updateseq)
# (not visited)
@unsafe
def rd(+i: U32, +w: U32, +e: LC, s: Array<U32>, bt: Array<U32>, fr: VS, x: W) -> W:
  rd.b(i, w, e, s, fr, x, bt[i])

# The report: the number of clusters (cluster[v] = v) and the check, the sum
# of hash(v) over them
@unsafe
def ncl.fold(+k: Nat, +v: U32, +c: U32, +ck: U32, a: Array<U32>) -> U32 & U32:
  match k:
    case 0n:
      (c, ck)
    case 1n+q:
      ncl.at(q, v, c, ck, a[(2 * v : U32)])

@unsafe
def ncl.at(+q: Nat, +v: U32, +c: U32, +ck: U32, r: Array<U32> & U32) -> U32 & U32:
  (a, +x) = r
  +y = Bool.to_u32(U32.is_eq(x, v))
  ncl.fold(q, (v + 1 : U32), (c + y : U32), (ck + y * hash(v) : U32), a)

# numClusters: SeqBasis.reduce 10000, block b
@unsafe
def ncl.leaf(+n: U32, +b: U32, a: Array<U32>) -> U32 & U32:
  +lo = (b * 10000 : U32)
  ncl.fold(U32.to_nat((U32.min((lo + 10000 : U32), n) - lo : U32)), lo, 0, 0, a)

def ncl.comb(l: U32 & U32, r: U32 & U32) -> U32 & U32:
  (+a, +b) = l
  (+c, +d) = r
  ((a + c : U32), (b + d : U32))

def ncl.show(r: U32 & U32) -> String:
  (+c, +ck) = r
  "\nnum clusters " ++ U32.show(c) ++ "\ncheck " ++ U32.show(ck)

@unsafe
def ldd.fin(+n: U32, x: W) -> String:
  W{off, nbrs, p, pr} = x
  ncl.show(pred(~Array<U32>, ~U32, ~(U32 & U32), ~a.split, ~ncl.leaf, ~ncl.comb, n, 0, blocksof(n, 10000), pr))

# LDD.ldd g b, b = 0.3: the pieces of a shuffle of the vertices, the
# visited flags, the clusters and the parents (n + 1 at first)
@unsafe
def ldd(+n: U32, +m: U32, g: G) -> String:
  G{off, nbrs} = g
  ldd.fin(n, rd(0, 0, LC{n, (m / (20 * (1 + m / n)) : U32)}, shuffle(n), Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.new(U32, 6n, 0), 0, 1), 1, 1), 2, 1), 3, 2), 4, 3), 5, 4), 6, 6), 7, 8), 8, 11), 9, 14), 10, 20), 11, 27), 12, 36), 13, 49), 14, 66), 15, 90), 16, 121), 17, 164), 18, 221), 19, 298), 20, 403), 21, 544), 22, 735), 23, 992), 24, 1339), 25, 1808), 26, 2440), 27, 3294), 28, 4447), 29, 6002), 30, 8103), 31, 10938), 32, 14764), 33, 19930), 34, 26903), 35, 36315), 36, 49020), 37, 66171), 38, 89321), 39, 120571), 40, 162754), 41, 219695), 42, 296558), 43, 400312), 44, 540364), 45, 729416), 46, 984609), 47, 1329083), 48, 1794074), 49, 2421747), 50, 3269017), 51, 4412711), 52, 5956538), 53, 8040485), 54, 10853519), 55, 14650719), 56, 19776402), 57, 26695351), 58, 36034955), 59, 48642101), 60, 65659969), 61, 88631687), 62, 119640264), 63, 161497464), Sp{Array.new(U32, 1n, 0), 0}, W{off, nbrs, Array.new(U32, depth(n), 0), Array.new(U32, depth((2 * n : U32)), (n + 1 : U32))}))

# Driver
# ------

@unsafe
def report(+n: U32, r: G & U32) -> String:
  (g, +m) = r
  "num vertices: " ++ U32.show(n) ++ "\nnum edges: " ++ U32.show(m) ++ ldd(n, m, g)

@unsafe
def run(+n: U32) -> String:
  report(n, graph(n, 10))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(4000000n, List.length(&1, String, args)))))
