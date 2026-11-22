# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/centrality/
# main.sml, BC.sml and OffsetSearch.sml, with MPLLang/mpllib @ 06b8a55d60's
# SeqBasis.sml (scan, filter, tabFilter, reduce) and
# AdjacencyGraph.randSymmGraph for the graph; deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# centrality: single-source betweenness centrality (BC.bc from vertex 0) of a
# symmetric graph of n vertices, n = 4,000,000 times the number of
# command-line words, average degree d = 10: AdjacencyGraph.randSymmGraph n d
# (MaPLe's harness reads an R-MAT graph file), built in parallel first.
#
# Forwards, the shortest-path counts: rounds of edgeMap from the source until
# the frontier is empty, dense when the frontier and its out-degree pass
# M div 20 (shouldProcessDense, a SeqBasis.reduce 10000). edgeMapSparse:
# SeqBasis.scan 10000 of the degrees, parVisitMany (OffsetSearch splits,
# grain 10000) over the out-edges: an unvisited vertex is claimed by a
# compare-and-swap of its round number and goes to the next frontier, and
# every edge into a vertex not seen before this round adds the path count
# (an Array.atomic.add); filterFrontier (SeqBasis.filter 5000).
# edgeMapDense: the frontier's flags, then SeqBasis.tabFilter 1000 over the
# vertices, each unvisited one summing its frontier neighbours' counts.
# Backwards, the dependencies (F32): over the frontiers, last first, each is
# marked with the round number, then every unmarked vertex adds deps[u] +
# invNumPaths[u] over its neighbours u in the frontier: a dense edge map
# (parfor 1000 over the vertices) in every round, so that the float sums run
# in a fixed order. Prints the vertex and edge counts, max-num-paths, maxdep,
# avgdep and visited (one SeqBasis.reduce 10000 pass over deps / inv), and
# the -outfile hint, as main.sml does.
#
# The arrays are shared between the sides of every fork with Base's @unsafe
# Array.fork and Array.join: each side writes only its own slots, except the
# round numbers and path counts of the sparse rounds and, in the graph build,
# the counts, which every side updates with Base's atomics
# (Array.atomic.cas, Array.atomic.add).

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

# OffsetSearch
# ------------

type IJ is Type:
  IJ{a: Array<U32>, i: U32, j: U32}

@unsafe
def low.cmp(c: Cmp, +x: U32, +lo: U32, +mid: U32, +hi: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case LT{}:
      low(x, lo, mid, a)
    case GT{}:
      low(x, (mid + 1 : U32), hi, a)
    case EQ{}:
      loweq(x, lo, mid, a)

@unsafe
def low.at(+x: U32, +lo: U32, +mid: U32, +hi: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +y) = r
  low.cmp(U32.cmp(x, y), x, lo, mid, hi, a)

@unsafe
def low.go(empty: Bool, +x: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32> & U32:
  match empty:
    case True{}:
      (a, lo)
    case False{}:
      low.at(x, lo, (lo + (hi - lo) / 2 : U32), hi, a[(lo + (hi - lo) / 2 : U32)])

# lowSearch x xs (lo, hi)
@unsafe
def low(+x: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32> & U32:
  low.go(U32.is_eq(lo, hi), x, lo, hi, a)

@unsafe
def loweq.pick(gt: Bool, +x: U32, +lo: U32, +mid: U32, a: Array<U32>) -> Array<U32> & U32:
  match gt:
    case True{}:
      (a, mid)
    case False{}:
      low(x, lo, mid, a)

@unsafe
def loweq.at(+x: U32, +lo: U32, +mid: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +y) = r
  loweq.pick((x > y : U32), x, lo, mid, a)

@unsafe
def loweq.go(z: Bool, +x: U32, +lo: U32, +mid: U32, a: Array<U32>) -> Array<U32> & U32:
  match z:
    case True{}:
      (a, mid)
    case False{}:
      loweq.at(x, lo, mid, a[(mid - 1 : U32)])

# lowSearchEq x xs (lo, mid)
@unsafe
def loweq(+x: U32, +lo: U32, +mid: U32, a: Array<U32>) -> Array<U32> & U32:
  loweq.go(U32.is_eq(mid, 0), x, lo, mid, a)

@unsafe
def high.cmp(c: Cmp, +x: U32, +lo: U32, +mid: U32, +hi: U32, +len: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case LT{}:
      high(x, lo, mid, len, a)
    case GT{}:
      high(x, (mid + 1 : U32), hi, len, a)
    case EQ{}:
      higheq(x, mid, hi, len, a)

@unsafe
def high.at(+x: U32, +lo: U32, +mid: U32, +hi: U32, +len: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +y) = r
  high.cmp(U32.cmp(x, y), x, lo, mid, hi, len, a)

@unsafe
def high.go(empty: Bool, +x: U32, +lo: U32, +hi: U32, +len: U32, a: Array<U32>) -> Array<U32> & U32:
  match empty:
    case True{}:
      (a, lo)
    case False{}:
      high.at(x, lo, (lo + (hi - lo) / 2 : U32), hi, len, a[(lo + (hi - lo) / 2 : U32)])

# highSearch x xs (lo, hi); len is Array.length xs
@unsafe
def high(+x: U32, +lo: U32, +hi: U32, +len: U32, a: Array<U32>) -> Array<U32> & U32:
  high.go(U32.is_eq(lo, hi), x, lo, hi, len, a)

@unsafe
def higheq.pick(lt: Bool, +x: U32, +mid: U32, +hi: U32, +len: U32, a: Array<U32>) -> Array<U32> & U32:
  match lt:
    case True{}:
      (a, (mid + 1 : U32))
    case False{}:
      high(x, (mid + 1 : U32), hi, len, a)

@unsafe
def higheq.at(+x: U32, +mid: U32, +hi: U32, +len: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +y) = r
  higheq.pick((x < y : U32), x, mid, hi, len, a)

@unsafe
def higheq.go(last: Bool, +x: U32, +mid: U32, +hi: U32, +len: U32, a: Array<U32>) -> Array<U32> & U32:
  match last:
    case True{}:
      (a, (mid + 1 : U32))
    case False{}:
      higheq.at(x, mid, hi, len, a[(mid + 1 : U32)])

# highSearchEq x xs (mid, hi)
@unsafe
def higheq(+x: U32, +mid: U32, +hi: U32, +len: U32, a: Array<U32>) -> Array<U32> & U32:
  higheq.go(U32.is_eq(mid, (len - 1 : U32)), x, mid, hi, len, a)

@unsafe
def osearch.hi(+x: U32, +mid: U32, +hi: U32, +len: U32, r: Array<U32> & U32) -> IJ:
  (a, +i) = r
  osearch.fin(i, higheq(x, mid, hi, len, a))

def osearch.fin(+i: U32, r: Array<U32> & U32) -> IJ:
  (a, +j) = r
  IJ{a, i, j}

@unsafe
def osearch.cmp(c: Cmp, +x: U32, +lo: U32, +mid: U32, +hi: U32, +len: U32, a: Array<U32>) -> IJ:
  match c:
    case LT{}:
      osearch(x, lo, mid, len, a)
    case GT{}:
      osearch(x, (mid + 1 : U32), hi, len, a)
    case EQ{}:
      osearch.hi(x, mid, hi, len, loweq(x, lo, mid, a))

@unsafe
def osearch.at(+x: U32, +lo: U32, +mid: U32, +hi: U32, +len: U32, r: Array<U32> & U32) -> IJ:
  (a, +y) = r
  osearch.cmp(U32.cmp(x, y), x, lo, mid, hi, len, a)

@unsafe
def osearch.go(empty: Bool, +x: U32, +lo: U32, +hi: U32, +len: U32, a: Array<U32>) -> IJ:
  match empty:
    case True{}:
      IJ{a, lo, lo}
    case False{}:
      osearch.at(x, lo, (lo + (hi - lo) / 2 : U32), hi, len, a[(lo + (hi - lo) / 2 : U32)])

# OffsetSearch.search x xs (lo, hi): (i, j), i - lo the elements of xs[lo, hi)
# below x and j - i those equal to it; len is Array.length xs
@unsafe
def osearch(+x: U32, +lo: U32, +hi: U32, +len: U32, a: Array<U32>) -> IJ:
  osearch.go(U32.is_eq(lo, hi), x, lo, hi, len, a)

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

def keep.at(r: Array<U32> & U32) -> Array<U32> & U32 & Bool:
  (a, +x) = r
  (a, (x, U32.is_ne(x, 4294967295)))

# filterFrontier's test: x <> -1
def keep(+e: U32, +i: U32, a: Array<U32>) -> Array<U32> & U32 & Bool:
  keep.at(a[i])

# The search state of a round: the graph, the frontier, its degree offsets,
# visitedRoundNums (par), the out-neighbours and numPaths (vis)
type S is Type:
  S{off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, os: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>}

def s.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>, e: Array<U32> & Array<U32>, f: Array<U32> & Array<U32>, g: Array<U32> & Array<U32>) -> S & S:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (e0, e1) = e
  (f0, f1) = f
  (g0, g1) = g
  (S{a0, b0, c0, d0, e0, f0, g0}, S{a1, b1, c1, d1, e1, f1, g1})

def s.split(s: S) -> S & S:
  S{off, nbrs, fr, os, par, out, vis} = s
  s.mk(Array.fork(U32, off), Array.fork(U32, nbrs), Array.fork(U32, fr), Array.fork(U32, os), Array.fork(U32, par), Array.fork(U32, out), Array.fork(U32, vis))

def s.join(l: S, r: S) -> S:
  S{a0, b0, c0, d0, e0, f0, g0} = l
  S{a1, b1, c1, d1, e1, f1, g1} = r
  S{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1), Array.join(U32, e0, e1), Array.join(U32, f0, f1), Array.join(U32, g0, g1)}

# visitNeighbors (forwards, shouldOutput), S's par being visitedRoundNums
# and vis numPaths: for each neighbour v = nbrs[st + i] of u, with r =
# visitedRoundNums[v]: -1 in out[o + i] when 0 <= r < rn; else v when r = -1
# and a compare-and-swap of it from -1 to rn succeeds, else -1, and
# numPaths[v] += numPaths[u] (tryPushUpdateState's CAS loop; an
# Array.atomic.add here)
@unsafe
def vn.add(+rn: U32, +q: Nat, +o: U32, +st: U32, +u: U32, +v: U32, +x: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, os: Array<U32>, par: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> S:
  (vis, +su) = r
  vn(rn, q, (o + 1 : U32), (st + 1 : U32), u, S{off, nbrs, fr, os, par, out[o] <- x, Array.set.fin(U32, Array.atomic.add(vis, v, su))})

@unsafe
def vn.push(+rn: U32, +q: Nat, +o: U32, +st: U32, +u: U32, +v: U32, +x: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, os: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>) -> S:
  vn.add(rn, q, o, st, u, v, x, off, nbrs, fr, os, par, out, vis[u])

@unsafe
def vn.cas(+rn: U32, +q: Nat, +o: U32, +st: U32, +u: U32, +v: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, os: Array<U32>, out: Array<U32>, vis: Array<U32>, r: Array<U32> & U32) -> S:
  (par, +old) = r
  vn.push(rn, q, o, st, u, v, wpick(U32.is_eq(old, 4294967295), v, 4294967295), off, nbrs, fr, os, par, out, vis)

@unsafe
def vn.r(+rn: U32, old: Bool, free: Bool, +q: Nat, +o: U32, +st: U32, +u: U32, +v: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, os: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>) -> S:
  match old free:
    case True{} _:
      vn(rn, q, (o + 1 : U32), (st + 1 : U32), u, S{off, nbrs, fr, os, par, out[o] <- 4294967295, vis})
    case False{} True{}:
      vn.cas(rn, q, o, st, u, v, off, nbrs, fr, os, out, vis, Array.atomic.cas(par, v, 4294967295, rn))
    case False{} False{}:
      vn.push(rn, q, o, st, u, v, 4294967295, off, nbrs, fr, os, par, out, vis)

@unsafe
def vn.v(+rn: U32, +q: Nat, +o: U32, +st: U32, +u: U32, +v: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, os: Array<U32>, out: Array<U32>, vis: Array<U32>, r: Array<U32> & U32) -> S:
  (par, +x) = r
  vn.r(rn, U32.is_ne(x, 4294967295) && (x < rn : U32), U32.is_eq(x, 4294967295), q, o, st, u, v, off, nbrs, fr, os, par, out, vis)

@unsafe
def vn.u(+rn: U32, +q: Nat, +o: U32, +st: U32, +u: U32, off: Array<U32>, fr: Array<U32>, os: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>, r: Array<U32> & U32) -> S:
  (nbrs, +v) = r
  vn.v(rn, q, o, st, u, v, off, nbrs, fr, os, out, vis, par[v])

@unsafe
def vn(+rn: U32, +k: Nat, +o: U32, +st: U32, +u: U32, s: S) -> S:
  match k:
    case 0n:
      s
    case 1n+q:
      S{off, nbrs, fr, os, par, out, vis} = s
      vn.u(rn, q, o, st, u, off, fr, os, par, out, vis, nbrs[st])

# visitMany offlo lo hi: the out-edges [lo, hi) of the frontier, from
# frontier vertex offlo on
@unsafe
def vm.k(+rn: U32, zero: Bool, +ol: U32, +lo: U32, +hi: U32, +v: U32, +vo: U32, +k: U32, nbrs: Array<U32>, fr: Array<U32>, os: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>, r: Array<U32> & U32) -> S:
  match zero:
    case True{}:
      (off, +ov) = r
      vm(rn, (ol + 1 : U32), lo, hi, S{off, nbrs, fr, os, par, out, vis})
    case False{}:
      (off, +ov) = r
      vm(rn, (ol + 1 : U32), (lo + k : U32), hi, vn(rn, U32.to_nat(k), lo, (ov + lo - vo : U32), v, S{off, nbrs, fr, os, par, out, vis}))

@unsafe
def vm.ve(+rn: U32, +ol: U32, +lo: U32, +hi: U32, +v: U32, +vo: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>, r: Array<U32> & U32) -> S:
  (os, +ve) = r
  +k = U32.min((hi - lo : U32), (ve - lo : U32))
  vm.k(rn, U32.is_eq(k, 0), ol, lo, hi, v, vo, k, nbrs, fr, os, par, out, vis, off[v])

@unsafe
def vm.vo(+rn: U32, +ol: U32, +lo: U32, +hi: U32, +v: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>, r: Array<U32> & U32) -> S:
  (os, +vo) = r
  vm.ve(rn, ol, lo, hi, v, vo, off, nbrs, fr, par, out, vis, os[(ol + 1 : U32)])

@unsafe
def vm.v(+rn: U32, +ol: U32, +lo: U32, +hi: U32, off: Array<U32>, nbrs: Array<U32>, os: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>, r: Array<U32> & U32) -> S:
  (fr, +v) = r
  vm.vo(rn, ol, lo, hi, v, off, nbrs, fr, par, out, vis, os[ol])

@unsafe
def vm.go(+rn: U32, done: Bool, +ol: U32, +lo: U32, +hi: U32, s: S) -> S:
  match done:
    case True{}:
      s
    case False{}:
      S{off, nbrs, fr, os, par, out, vis} = s
      vm.v(rn, ol, lo, hi, off, nbrs, os, par, out, vis, fr[ol])

@unsafe
def vm(+rn: U32, +ol: U32, +lo: U32, +hi: U32, s: S) -> S:
  vm.go(rn, U32.is_eq(lo, hi), ol, lo, hi, s)

# parVisitMany (offlo, offhi) (lo, hi): halves the edge range, finding the
# frontier vertex of its middle with OffsetSearch, down to GRAIN = 10000
@unsafe
def pvm.fork(+rn: U32, +ol: U32, +oh: U32, +lo: U32, +mid: U32, +hi: U32, +len: U32, +i: U32, +j: U32, p: S & S) -> S:
  (s0, s1) = p
  l r = pvm(rn, ol, i, lo, mid, len, s0) pvm(rn, (j - 1 : U32), oh, mid, hi, len, s1)
  s.join(l, r)

@unsafe
def pvm.cut(+rn: U32, +ol: U32, +oh: U32, +lo: U32, +mid: U32, +hi: U32, +len: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>, f: IJ) -> S:
  IJ{os, +i, +j} = f
  pvm.fork(rn, ol, oh, lo, mid, hi, len, i, j, s.split(S{off, nbrs, fr, os, par, out, vis}))

@unsafe
def pvm.go(+rn: U32, small: Bool, +ol: U32, +oh: U32, +lo: U32, +hi: U32, +len: U32, s: S) -> S:
  match small:
    case True{}:
      vm(rn, ol, lo, hi, s)
    case False{}:
      S{off, nbrs, fr, os, par, out, vis} = s
      pvm.cut(rn, ol, oh, lo, (lo + (hi - lo) / 2 : U32), hi, len, off, nbrs, fr, par, out, vis, osearch((lo + (hi - lo) / 2 : U32), ol, oh, len, os))

@unsafe
def pvm(+rn: U32, +ol: U32, +oh: U32, +lo: U32, +hi: U32, +len: U32, s: S) -> S:
  pvm.go(rn, U32.is_le((hi - lo : U32), 10000), ol, oh, lo, hi, len, s)

# Flags
# -----

@unsafe
def fset.at(+q: Nat, +i: U32, +x: U32, d: Array<U32>, r: Array<U32> & U32) -> Two:
  (s, +v) = r
  fset(q, (i + 1 : U32), x, Two{s, d[v] <- x})

# d[s[i]] = x over [i, i + k), over Two{s, d}
@unsafe
def fset(+k: Nat, +i: U32, +x: U32, t: Two) -> Two:
  match k:
    case 0n:
      t
    case 1n+q:
      Two{s, d} = t
      fset.at(q, i, x, d, s[i])

# Seq.foreach s (fn v => d[v] := x), parfor 5000
@unsafe
def fset.body(+x: U32, +lo: U32, +hi: U32, t: Two) -> Two:
  fset(U32.to_nat((hi - lo : U32)), lo, x, t)

def add2(a: U32, b: U32) -> U32:
  (a + b : U32)

def blocks(+n: U32, +k: U32) -> U32:
  (1 + (n - 1) / k : U32)

@unsafe
def sdeg.fold(+k: Nat, +i: U32, +c: U32, t: Fr) -> U32:
  match k:
    case 0n:
      c
    case 1n+q:
      sdeg.at(q, i, c, deg(0, i, t))

@unsafe
def sdeg.at(+q: Nat, +i: U32, +c: U32, r: Fr & U32) -> U32:
  (t, +d) = r
  sdeg.fold(q, (i + 1 : U32), (c + d : U32), t)

# sumOfOutDegrees: SeqBasis.reduce 10000 op+ 0 over the frontier, block b
@unsafe
def sdeg.leaf(+nf: U32, +b: U32, t: Fr) -> U32:
  +lo = (b * 10000 : U32)
  sdeg.fold(U32.to_nat((U32.min((lo + 10000 : U32), nf) - lo : U32)), lo, 0, t)

# A frontier and its length
type FA is Type:
  FA{a: Array<U32>, n: U32}

# Forwards, dense: processVertex over Fd{the graph, the frontier flags (read),
# visitedRoundNums, numPaths, tabFilter's tmp and counts}
# ---------------------------------------------------------------------------

type Fd is Type:
  Fd{off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, vr: Array<U32>, np: Array<U32>, tmp: Array<U32>, cnt: Array<U32>}

def fd.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>, e: Array<U32> & Array<U32>, f: Array<U32> & Array<U32>, g: Array<U32> & Array<U32>) -> Fd & Fd:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (e0, e1) = e
  (f0, f1) = f
  (g0, g1) = g
  (Fd{a0, b0, c0, d0, e0, f0, g0}, Fd{a1, b1, c1, d1, e1, f1, g1})

def fd.split(s: Fd) -> Fd & Fd:
  Fd{off, nbrs, fl, vr, np, tmp, cnt} = s
  fd.mk(Array.fork(U32, off), Array.fork(U32, nbrs), Array.fork(U32, fl), Array.fork(U32, vr), Array.fork(U32, np), Array.fork(U32, tmp), Array.fork(U32, cnt))

def fd.join(l: Fd, r: Fd) -> Fd:
  Fd{a0, b0, c0, d0, e0, f0, g0} = l
  Fd{a1, b1, c1, d1, e1, f1, g1} = r
  Fd{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1), Array.join(U32, e0, e1), Array.join(U32, f0, f1), Array.join(U32, g0, g1)}

# The loop over v's neighbours: (state, whether one is in the frontier, sv)
type Lv is Type:
  Lv{s: Fd, vis: Bool, sv: U32}

@unsafe
def fl.np(+q: Nat, +j: U32, +sv: U32, off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, vr: Array<U32>, tmp: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Lv:
  (np, +su) = r
  flp(q, (j + 1 : U32), True{}, (sv + su : U32), Fd{off, nbrs, fl, vr, np, tmp, cnt})

@unsafe
def fl.in(one: Bool, vis: Bool, +q: Nat, +j: U32, +u: U32, +sv: U32, off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, vr: Array<U32>, np: Array<U32>, tmp: Array<U32>, cnt: Array<U32>) -> Lv:
  match one:
    case True{}:
      fl.np(q, j, sv, off, nbrs, fl, vr, tmp, cnt, np[u])
    case False{}:
      flp(q, (j + 1 : U32), vis, sv, Fd{off, nbrs, fl, vr, np, tmp, cnt})

@unsafe
def fl.u(vis: Bool, +q: Nat, +j: U32, +sv: U32, off: Array<U32>, fl: Array<U32>, vr: Array<U32>, np: Array<U32>, tmp: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Lv:
  (nbrs, +u) = r
  fl.f(vis, q, j, u, sv, off, nbrs, vr, np, tmp, cnt, fl[u])

@unsafe
def fl.f(vis: Bool, +q: Nat, +j: U32, +u: U32, +sv: U32, off: Array<U32>, nbrs: Array<U32>, vr: Array<U32>, np: Array<U32>, tmp: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Lv:
  (fl, +b) = r
  fl.in(U32.is_eq(b, 1), vis, q, j, u, sv, off, nbrs, fl, vr, np, tmp, cnt)

# loop visited sv over nbrs[j, j + k): a frontier neighbour u adds its paths
@unsafe
def flp(+k: Nat, +j: U32, vis: Bool, +sv: U32, s: Fd) -> Lv:
  match k:
    case 0n:
      Lv{s, vis, sv}
    case 1n+q:
      Fd{off, nbrs, fl, vr, np, tmp, cnt} = s
      fl.u(vis, q, j, sv, off, fl, vr, np, tmp, cnt, nbrs[j])

@unsafe
def fpv.end(+rn: U32, +v: U32, +t: U32, r: Lv) -> Fd & U32:
  Lv{s, vis, +sv} = r
  fpv.set(vis, rn, v, t, sv, s)

@unsafe
def fpv.set(vis: Bool, +rn: U32, +v: U32, +t: U32, +sv: U32, s: Fd) -> Fd & U32:
  match vis:
    case True{}:
      Fd{off, nbrs, fl, vr, np, tmp, cnt} = s
      (Fd{off, nbrs, fl, vr[v] <- rn, np[v] <- sv, tmp[t] <- v, cnt}, (t + 1 : U32))
    case False{}:
      (s, t)

@unsafe
def fpv.sv(+rn: U32, +v: U32, +t: U32, +lo: U32, +hi: U32, off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, vr: Array<U32>, tmp: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Fd & U32:
  (np, +sv) = r
  fpv.end(rn, v, t, flp(U32.to_nat((hi - lo : U32)), lo, False{}, sv, Fd{off, nbrs, fl, vr, np, tmp, cnt}))

@unsafe
def fpv.hi(+rn: U32, +v: U32, +t: U32, +lo: U32, nbrs: Array<U32>, fl: Array<U32>, vr: Array<U32>, np: Array<U32>, tmp: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Fd & U32:
  (off, +hi) = r
  fpv.sv(rn, v, t, lo, hi, off, nbrs, fl, vr, tmp, cnt, np[v])

@unsafe
def fpv.lo(+rn: U32, +v: U32, +t: U32, nbrs: Array<U32>, fl: Array<U32>, vr: Array<U32>, np: Array<U32>, tmp: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Fd & U32:
  (off, +lo) = r
  fpv.hi(rn, v, t, lo, nbrs, fl, vr, np, tmp, cnt, off[(v + 1 : U32)])

@unsafe
def fpv.go(seen: Bool, +rn: U32, +v: U32, +t: U32, off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, vr: Array<U32>, np: Array<U32>, tmp: Array<U32>, cnt: Array<U32>) -> Fd & U32:
  match seen:
    case True{}:
      (Fd{off, nbrs, fl, vr, np, tmp, cnt}, t)
    case False{}:
      fpv.lo(rn, v, t, nbrs, fl, vr, np, tmp, cnt, off[v])

@unsafe
def fpv.r(+rn: U32, +v: U32, +t: U32, off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, np: Array<U32>, tmp: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Fd & U32:
  (vr, +x) = r
  fpv.go(U32.is_ne(x, 4294967295), rn, v, t, off, nbrs, fl, vr, np, tmp, cnt)

# processVertex v (forwards): SOME v, packed at tmp[t], when a frontier
# neighbour adds to its paths
@unsafe
def fpv(+rn: U32, +v: U32, +t: U32, s: Fd) -> Fd & U32:
  Fd{off, nbrs, fl, vr, np, tmp, cnt} = s
  fpv.r(rn, v, t, off, nbrs, fl, np, tmp, cnt, vr[v])

@unsafe
def fpb.next(+q: Nat, +v: U32, +rn: U32, r: Fd & U32) -> Fd & U32:
  (s, +t) = r
  fpb(q, (v + 1 : U32), rn, t, s)

@unsafe
def fpb(+k: Nat, +v: U32, +rn: U32, +t: U32, s: Fd) -> Fd & U32:
  match k:
    case 0n:
      (s, t)
    case 1n+q:
      fpb.next(q, v, rn, fpv(rn, v, t, s))

# The constants of a dense round: n and the round number
type NR2 is Data:
  NR2{n: U32, rn: U32}

@unsafe
def fpbl.fin(+q: Nat, +b: U32, +e: NR2, r: Fd & U32) -> Fd:
  (s, +t) = r
  Fd{off, nbrs, fl, vr, np, tmp, cnt} = s
  fpbl(q, (b + 1 : U32), e, Fd{off, nbrs, fl, vr, np, tmp, cnt[b] <- (t - b * 1000 : U32)})

@unsafe
def fpbl(+k: Nat, +b: U32, +e: NR2, s: Fd) -> Fd:
  match k:
    case 0n:
      s
    case 1n+q:
      match e:
        case NR2{+n, +rn}:
          +lo = (b * 1000 : U32)
          fpbl.fin(q, b, e, fpb(U32.to_nat((U32.min((lo + 1000 : U32), n) - lo : U32)), lo, rn, lo, s))

# SeqBasis.tabFilter 1000 (0, N) processVertex: its tabulate 1 over blocks
@unsafe
def fpbl.body(+e: NR2, +lo: U32, +hi: U32, s: Fd) -> Fd:
  fpbl(U32.to_nat((hi - lo : U32)), lo, e, s)

# The forwards state between rounds: the graph, visitedRoundNums, numPaths
type F3 is Type:
  F3{off: Array<U32>, nbrs: Array<U32>, vr: Array<U32>, np: Array<U32>}

@unsafe
def fd.out(+k: U32, off: Array<U32>, nbrs: Array<U32>, vr: Array<U32>, np: Array<U32>, t: T3) -> F3 & FA:
  T3{tmp, oo, out} = t
  (F3{off, nbrs, vr, np}, FA{out, k})

@unsafe
def fd.k(+n: U32, +m: U32, off: Array<U32>, nbrs: Array<U32>, vr: Array<U32>, np: Array<U32>, tmp: Array<U32>, r: Array<U32> & U32) -> F3 & FA:
  (oo, +k) = r
  fd.out(k, off, nbrs, vr, np, pfor(~T3, ~U32, ~t3.split, ~t3.join, ~cpb.body, 1000, (n / U32.max(k, 1) : U32), 0, m, T3{tmp, oo, Array.new(U32, depth(k), 0)}))

@unsafe
def fd.oo(+n: U32, +m: U32, off: Array<U32>, nbrs: Array<U32>, vr: Array<U32>, np: Array<U32>, tmp: Array<U32>, r: Array<U32> & Array<U32>) -> F3 & FA:
  (cnt, oo) = r
  fd.k(n, m, off, nbrs, vr, np, tmp, oo[m])

@unsafe
def fd.fin(+n: U32, +m: U32, s: Fd) -> F3 & FA:
  Fd{off, nbrs, fl, vr, np, tmp, cnt} = s
  fd.oo(n, m, off, nbrs, vr, np, tmp, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~gb.get, 0, 1000, 0, m, cnt))

def flags.of(t: Two) -> Array<U32>:
  Two{s, d} = t
  d

# edgeMapDense (forwards, shouldOutput): the frontier's flags (tabulate,
# then Seq.foreach), then tabFilter 1000 over the vertices
@unsafe
def fwd.dense(+n: U32, +rn: U32, f: FA, x: F3) -> F3 & FA:
  FA{a, +nf} = f
  F3{off, nbrs, vr, np} = x
  fd.fin(n, blocks(n, 1000), pfor(~Fd, ~NR2, ~fd.split, ~fd.join, ~fpbl.body, NR2{n, rn}, 1, 0, blocks(n, 1000), Fd{off, nbrs, flags.of(pfor(~Two, ~U32, ~two.split, ~two.join, ~fset.body, 1, 5000, 0, nf, Two{a, Array.new(U32, depth(n), 0)})), vr, np, Array.new(U32, depth(n), 0), Array.new(U32, depth(blocks(n, 1000)), 0)}))

# Forwards, sparse
# ---------------

@unsafe
def fs.next(r: FR<Array<U32>>, x: F3) -> F3 & FA:
  FR{t, fr, +nf} = r
  (x, FA{fr, nf})

@unsafe
def fs.vis(+mf: U32, s: S) -> F3 & FA:
  S{off, nbrs, fr, os, par, out, vis} = s
  fs.next(filter(~Array<U32>, ~U32, ~a.split, ~a.join, ~keep, 0, 5000, mf, out), F3{off, nbrs, par, vis})

@unsafe
def fs.mf(empty: Bool, +rn: U32, +nf: U32, +mf: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, vr: Array<U32>, np: Array<U32>, os: Array<U32>) -> F3 & FA:
  match empty:
    case True{}:
      (F3{off, nbrs, vr, np}, FA{Array.new(U32, 1n, 0), 0})
    case False{}:
      fs.vis(mf, pvm(rn, 0, (nf + 1 : U32), 0, mf, (nf + 1 : U32), S{off, nbrs, fr, os, vr, Array.new(U32, depth(mf), 0), np}))

@unsafe
def fs.os(+rn: U32, +nf: U32, nbrs: Array<U32>, vr: Array<U32>, np: Array<U32>, r: Fr & Array<U32>) -> F3 & FA:
  (t, os) = r
  Fr{off, fr} = t
  fs.at(rn, nf, off, nbrs, fr, vr, np, os[nf])

@unsafe
def fs.at(+rn: U32, +nf: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, vr: Array<U32>, np: Array<U32>, r: Array<U32> & U32) -> F3 & FA:
  (os, +mf) = r
  fs.mf(U32.is_eq(mf, 0), rn, nf, mf, off, nbrs, fr, vr, np, os)

# edgeMapSparse (forwards, shouldOutput): SeqBasis.scan 10000 of the
# degrees, parVisitMany, filterFrontier (SeqBasis.filter 5000)
@unsafe
def fwd.sparse(+rn: U32, f: FA, x: F3) -> F3 & FA:
  FA{fr, +nf} = f
  F3{off, nbrs, vr, np} = x
  fs.os(rn, nf, nbrs, vr, np, scan(~Fr, ~U32, ~fr.split, ~fr.join, ~add32, ~deg, 0, 10000, 0, nf, Fr{off, fr}))

# Forwards loop
# -------------

@unsafe
def fwd.pick(dense: Bool, +n: U32, +rn: U32, f: FA, x: F3) -> F3 & FA:
  match dense:
    case True{}:
      fwd.dense(n, rn, f, x)
    case False{}:
      fwd.sparse(rn, f, x)

@unsafe
def fwd.dd(+n: U32, +m: U32, +rn: U32, +nf: U32, nbrs: Array<U32>, vr: Array<U32>, np: Array<U32>, t: Two) -> F3 & FA:
  Two{off, fr} = t
  fwd.dd2(n, m, rn, nf, off, nbrs, vr, np, fr)

@unsafe
def fwd.dd2(+n: U32, +m: U32, +rn: U32, +nf: U32, off: Array<U32>, nbrs: Array<U32>, vr: Array<U32>, np: Array<U32>, fr: Array<U32>) -> F3 & FA:
  fwd.dd3(n, m, rn, nf, Array.fork(U32, off), Array.fork(U32, fr), nbrs, vr, np)

@unsafe
def fwd.dd3(+n: U32, +m: U32, +rn: U32, +nf: U32, fo: Array<U32> & Array<U32>, ff: Array<U32> & Array<U32>, nbrs: Array<U32>, vr: Array<U32>, np: Array<U32>) -> F3 & FA:
  (o0, o1) = fo
  (f0, f1) = ff
  fwd.pick(((nf + pred(~Fr, ~U32, ~U32, ~fr.split, ~sdeg.leaf, ~add2, nf, 0, blocks(nf, 10000), Fr{o1, f1}) : U32) > m / 20 : U32), n, rn, FA{f0, nf}, F3{o0, nbrs, vr, np})

# edgeMap: dense when shouldProcessDense (nf + the frontier's out-degree >
# M div 20), else sparse
@unsafe
def fwd.round(+n: U32, +m: U32, +rn: U32, f: FA, x: F3) -> F3 & FA:
  FA{fr, +nf} = f
  F3{off, nbrs, vr, np} = x
  fwd.dd2(n, m, rn, nf, off, nbrs, vr, np, fr)

@unsafe
def fwd.next(+n: U32, +m: U32, +rn: U32, past: List<FA>, f: FA, r: F3 & FA) -> F3 & List<FA>:
  (x, nx) = r
  fwd(n, m, (rn + 1 : U32), Con{f, past}, nx, x)

@unsafe
def fwd.go(empty: Bool, +n: U32, +m: U32, +rn: U32, past: List<FA>, f: FA, x: F3) -> F3 & List<FA>:
  match empty:
    case True{}:
      (x, past)
    case False{}:
      fwd.next2(n, m, rn, past, f, x)

@unsafe
def fwd.next2(+n: U32, +m: U32, +rn: U32, past: List<FA>, f: FA, x: F3) -> F3 & List<FA>:
  FA{fr, +nf} = f
  fwd.next3(n, m, rn, past, nf, Array.fork(U32, fr), x)

@unsafe
def fwd.next3(+n: U32, +m: U32, +rn: U32, past: List<FA>, +nf: U32, ff: Array<U32> & Array<U32>, x: F3) -> F3 & List<FA>:
  (f0, f1) = ff
  fwd.next(n, m, rn, past, FA{f0, nf}, fwd.round(n, m, rn, FA{f1, nf}, x))

# forwardsLoop pastFrontiers roundNum frontier
@unsafe
def fwd(+n: U32, +m: U32, +rn: U32, past: List<FA>, f: FA, x: F3) -> F3 & List<FA>:
  FA{fr, +nf} = f
  fwd.go(U32.is_eq(nf, 0), n, m, rn, past, FA{fr, nf}, x)
# Backwards, dense: processVertex over Bd{the graph, the frontier flags
# (read), visitedRoundNums, deps, invNumPaths (read)}
# ---------------------------------------------------------------------

type Bd is Type:
  Bd{off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, vr: Array<U32>, dp: Array<F32>, inv: Array<F32>}

def bd.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>, e: Array<F32> & Array<F32>, f: Array<F32> & Array<F32>) -> Bd & Bd:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (e0, e1) = e
  (f0, f1) = f
  (Bd{a0, b0, c0, d0, e0, f0}, Bd{a1, b1, c1, d1, e1, f1})

def bd.split(s: Bd) -> Bd & Bd:
  Bd{off, nbrs, fl, vr, dp, inv} = s
  bd.mk(Array.fork(U32, off), Array.fork(U32, nbrs), Array.fork(U32, fl), Array.fork(U32, vr), Array.fork(F32, dp), Array.fork(F32, inv))

def bd.join(l: Bd, r: Bd) -> Bd:
  Bd{a0, b0, c0, d0, e0, f0} = l
  Bd{a1, b1, c1, d1, e1, f1} = r
  Bd{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1), Array.join(F32, e0, e1), Array.join(F32, f0, f1)}

type Lb is Type:
  Lb{s: Bd, vis: Bool, sv: F32}

@unsafe
def bl.inv(+q: Nat, +j: U32, sv: F32, du: F32, off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, vr: Array<U32>, dp: Array<F32>, r: Array<F32> & F32) -> Lb:
  (inv, iu) = r
  blp(q, (j + 1 : U32), True{}, ((sv + du : F32) + iu : F32), Bd{off, nbrs, fl, vr, dp, inv})

@unsafe
def bl.dp(+q: Nat, +j: U32, +u: U32, sv: F32, off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, vr: Array<U32>, inv: Array<F32>, r: Array<F32> & F32) -> Lb:
  (dp, du) = r
  bl.inv(q, j, sv, du, off, nbrs, fl, vr, dp, Array.get(F32, inv, u))

@unsafe
def bl.in(one: Bool, vis: Bool, +q: Nat, +j: U32, +u: U32, sv: F32, off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, vr: Array<U32>, dp: Array<F32>, inv: Array<F32>) -> Lb:
  match one:
    case True{}:
      bl.dp(q, j, u, sv, off, nbrs, fl, vr, inv, Array.get(F32, dp, u))
    case False{}:
      blp(q, (j + 1 : U32), vis, sv, Bd{off, nbrs, fl, vr, dp, inv})

@unsafe
def bl.f(vis: Bool, +q: Nat, +j: U32, +u: U32, sv: F32, off: Array<U32>, nbrs: Array<U32>, vr: Array<U32>, dp: Array<F32>, inv: Array<F32>, r: Array<U32> & U32) -> Lb:
  (fl, +b) = r
  bl.in(U32.is_eq(b, 1), vis, q, j, u, sv, off, nbrs, fl, vr, dp, inv)

@unsafe
def bl.u(vis: Bool, +q: Nat, +j: U32, sv: F32, off: Array<U32>, fl: Array<U32>, vr: Array<U32>, dp: Array<F32>, inv: Array<F32>, r: Array<U32> & U32) -> Lb:
  (nbrs, +u) = r
  bl.f(vis, q, j, u, sv, off, nbrs, vr, dp, inv, fl[u])

# loop visited sv over nbrs[j, j + k): a frontier neighbour u adds
# deps[u] + invNumPaths[u] (vDep + uDep + inv u, in that order)
@unsafe
def blp(+k: Nat, +j: U32, vis: Bool, sv: F32, s: Bd) -> Lb:
  match k:
    case 0n:
      Lb{s, vis, sv}
    case 1n+q:
      Bd{off, nbrs, fl, vr, dp, inv} = s
      bl.u(vis, q, j, sv, off, fl, vr, dp, inv, nbrs[j])

@unsafe
def bpv.set(vis: Bool, +rn: U32, +v: U32, sv: F32, s: Bd) -> Bd:
  match vis:
    case True{}:
      Bd{off, nbrs, fl, vr, dp, inv} = s
      Bd{off, nbrs, fl, vr[v] <- rn, Array.set(F32, dp, v, sv), inv}
    case False{}:
      s

@unsafe
def bpv.end(+rn: U32, +v: U32, r: Lb) -> Bd:
  Lb{s, vis, sv} = r
  bpv.set(vis, rn, v, sv, s)

@unsafe
def bpv.sv(+rn: U32, +v: U32, +lo: U32, +hi: U32, off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, vr: Array<U32>, inv: Array<F32>, r: Array<F32> & F32) -> Bd:
  (dp, sv) = r
  bpv.end(rn, v, blp(U32.to_nat((hi - lo : U32)), lo, False{}, sv, Bd{off, nbrs, fl, vr, dp, inv}))

@unsafe
def bpv.hi(+rn: U32, +v: U32, +lo: U32, nbrs: Array<U32>, fl: Array<U32>, vr: Array<U32>, dp: Array<F32>, inv: Array<F32>, r: Array<U32> & U32) -> Bd:
  (off, +hi) = r
  bpv.sv(rn, v, lo, hi, off, nbrs, fl, vr, inv, Array.get(F32, dp, v))

@unsafe
def bpv.lo(+rn: U32, +v: U32, nbrs: Array<U32>, fl: Array<U32>, vr: Array<U32>, dp: Array<F32>, inv: Array<F32>, r: Array<U32> & U32) -> Bd:
  (off, +lo) = r
  bpv.hi(rn, v, lo, nbrs, fl, vr, dp, inv, off[(v + 1 : U32)])

@unsafe
def bpv.go(seen: Bool, +rn: U32, +v: U32, off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, vr: Array<U32>, dp: Array<F32>, inv: Array<F32>) -> Bd:
  match seen:
    case True{}:
      Bd{off, nbrs, fl, vr, dp, inv}
    case False{}:
      bpv.lo(rn, v, nbrs, fl, vr, dp, inv, off[v])

@unsafe
def bpv.r(+rn: U32, +v: U32, off: Array<U32>, nbrs: Array<U32>, fl: Array<U32>, dp: Array<F32>, inv: Array<F32>, r: Array<U32> & U32) -> Bd:
  (vr, +x) = r
  bpv.go(U32.is_ne(x, 4294967295), rn, v, off, nbrs, fl, vr, dp, inv)

@unsafe
def bpb(+k: Nat, +v: U32, +rn: U32, s: Bd) -> Bd:
  match k:
    case 0n:
      s
    case 1n+q:
      Bd{off, nbrs, fl, vr, dp, inv} = s
      bpb(q, (v + 1 : U32), rn, bpv.r(rn, v, off, nbrs, fl, dp, inv, vr[v]))

# parfor 1000 (0, N) (ignore o processVertex)
@unsafe
def bpb.body(+rn: U32, +lo: U32, +hi: U32, s: Bd) -> Bd:
  bpb(U32.to_nat((hi - lo : U32)), lo, rn, s)

# The backwards state between rounds: the graph, visitedRoundNums, deps, inv
type B4 is Type:
  B4{off: Array<U32>, nbrs: Array<U32>, vr: Array<U32>, dp: Array<F32>, inv: Array<F32>}

def bk.back(s: Bd) -> B4:
  Bd{off, nbrs, fl, vr, dp, inv} = s
  B4{off, nbrs, vr, dp, inv}

def two.b(t: Two) -> Array<U32>:
  Two{a, b} = t
  b

def two.ab(t: Two) -> Array<U32> & Array<U32>:
  Two{a, b} = t
  (a, b)

@unsafe
def bk.flags(+n: U32, +rn: U32, +nf: U32, off: Array<U32>, nbrs: Array<U32>, dp: Array<F32>, inv: Array<F32>, r: Array<U32> & Array<U32>) -> B4:
  (a, vr) = r
  bk.back(pfor(~Bd, ~U32, ~bd.split, ~bd.join, ~bpb.body, (rn + 1 : U32), 1000, 0, n, Bd{off, nbrs, two.b(pfor(~Two, ~U32, ~two.split, ~two.join, ~fset.body, 1, 5000, 0, nf, Two{a, Array.new(U32, depth(n), 0)})), vr, dp, inv}))

@unsafe
def bk.f(+n: U32, +rn: U32, f: FA, x: B4) -> B4:
  FA{a, +nf} = f
  B4{off, nbrs, vr, dp, inv} = x
  bk.flags(n, rn, nf, off, nbrs, dp, inv, two.ab(pfor(~Two, ~U32, ~two.split, ~two.join, ~fset.body, rn, 5000, 0, nf, Two{a, vr})))

# backwardsLoop: each frontier, last first, is marked with roundNum
# (Seq.foreach), then the dense edge map of roundNum + 1 runs from it
@unsafe
def bk(+n: U32, +rn: U32, fs: List<FA>, x: B4) -> B4:
  match fs:
    case Nil{}:
      x
    case Con{f, rest}:
      bk(n, (rn + 1 : U32), rest, bk.f(n, rn, f, x))

# The report
# ----------

# numPaths (read) and invNumPaths
type NI is Type:
  NI{np: Array<U32>, inv: Array<F32>}

def ni.mk(a: Array<U32> & Array<U32>, b: Array<F32> & Array<F32>) -> NI & NI:
  (a0, a1) = a
  (b0, b1) = b
  (NI{a0, b0}, NI{a1, b1})

def ni.split(s: NI) -> NI & NI:
  NI{np, inv} = s
  ni.mk(Array.fork(U32, np), Array.fork(F32, inv))

def ni.join(l: NI, r: NI) -> NI:
  NI{a0, b0} = l
  NI{a1, b1} = r
  NI{Array.join(U32, a0, a1), Array.join(F32, b0, b1)}

@unsafe
def ni.at(+q: Nat, +i: U32, inv: Array<F32>, r: Array<U32> & U32) -> NI:
  (np, +x) = r
  ni(q, (i + 1 : U32), NI{np, Array.set(F32, inv, i, (1.0 / U32.to_f32(x) : F32))})

@unsafe
def ni(+k: Nat, +i: U32, s: NI) -> NI:
  match k:
    case 0n:
      s
    case 1n+q:
      NI{np, inv} = s
      ni.at(q, i, inv, np[i])

# invNumPaths[i] = 1.0 / Real.fromInt numPaths[i], parfor 10000
@unsafe
def ni.body(+e: U32, +lo: U32, +hi: U32, s: NI) -> NI:
  ni(U32.to_nat((hi - lo : U32)), lo, s)

@unsafe
def mx.fold(+k: Nat, +i: U32, +c: U32, a: Array<U32>) -> U32:
  match k:
    case 0n:
      c
    case 1n+q:
      mx.at(q, i, c, a[i])

@unsafe
def mx.at(+q: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> U32:
  (a, +x) = r
  mx.fold(q, (i + 1 : U32), U32.max(c, x), a)

# mnp: SeqBasis.reduce 10000 Int.max 0 over numPaths, block b
@unsafe
def mx.leaf(+n: U32, +b: U32, a: Array<U32>) -> U32:
  +lo = (b * 10000 : U32)
  mx.fold(U32.to_nat((U32.min((lo + 10000 : U32), n) - lo : U32)), lo, 0, a)

def max2(a: U32, b: U32) -> U32:
  U32.max(a, b)

# deps, invNumPaths (both read) and the result
type DR is Type:
  DR{dp: Array<F32>, inv: Array<F32>, res: Array<F32>}

def dr.mk(a: Array<F32> & Array<F32>, b: Array<F32> & Array<F32>, c: Array<F32> & Array<F32>) -> DR & DR:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (DR{a0, b0, c0}, DR{a1, b1, c1})

def dr.split(s: DR) -> DR & DR:
  DR{dp, inv, res} = s
  dr.mk(Array.fork(F32, dp), Array.fork(F32, inv), Array.fork(F32, res))

def dr.join(l: DR, r: DR) -> DR:
  DR{a0, b0, c0} = l
  DR{a1, b1, c1} = r
  DR{Array.join(F32, a0, a1), Array.join(F32, b0, b1), Array.join(F32, c0, c1)}

@unsafe
def dr.inv(+q: Nat, +i: U32, d: F32, res: Array<F32>, dp: Array<F32>, r: Array<F32> & F32) -> DR:
  (inv, x) = r
  dr(q, (i + 1 : U32), DR{dp, inv, Array.set(F32, res, i, (d / x : F32))})

@unsafe
def dr.dp(+q: Nat, +i: U32, inv: Array<F32>, res: Array<F32>, r: Array<F32> & F32) -> DR:
  (dp, d) = r
  dr.inv(q, i, d, res, dp, Array.get(F32, inv, i))

@unsafe
def dr(+k: Nat, +i: U32, s: DR) -> DR:
  match k:
    case 0n:
      s
    case 1n+q:
      DR{dp, inv, res} = s
      dr.dp(q, i, inv, res, Array.get(F32, dp, i))

# the result: Seq.tabulate (fn i => deps[i] / invNumPaths[i]) N (parfor 5000)
@unsafe
def dr.body(+e: U32, +lo: U32, +hi: U32, s: DR) -> DR:
  dr(U32.to_nat((hi - lo : U32)), lo, s)

# (maxdep, totDep, numVisited) of a block
type MS is Type:
  MS{mx: F32, tot: F32, vis: U32}

def fmax.at(lt: Bool, +a: F32, +b: F32) -> F32:
  match lt:
    case True{}:
      b
    case False{}:
      a

def fmax(+a: F32, +b: F32) -> F32:
  fmax.at(F32.is_lt(a, b), a, b)

@unsafe
def ms.at(+q: Nat, +i: U32, mx: F32, tot: F32, +c: U32, r: Array<F32> & F32) -> MS:
  (a, x) = r
  ms.fold2(q, i, mx, tot, c, x, a)

@unsafe
def ms.fold2(+q: Nat, +i: U32, mx: F32, tot: F32, +c: U32, +x: F32, a: Array<F32>) -> MS:
  ms.fold(q, (i + 1 : U32), fmax(mx, x), (tot + x : F32), (c + Bool.to_u32(F32.is_ge(x, 0.0)) : U32), a)

@unsafe
def ms.fold(+k: Nat, +i: U32, mx: F32, tot: F32, +c: U32, a: Array<F32>) -> MS:
  match k:
    case 0n:
      MS{mx, tot, c}
    case 1n+q:
      ms.at(q, i, mx, tot, c, Array.get(F32, a, i))

# SeqBasis.reduce 10000 of Real.max 0.0, op+ 0.0 and the visited count
# (result >= 0.0), block b, in one pass
@unsafe
def ms.leaf(+n: U32, +b: U32, a: Array<F32>) -> MS:
  +lo = (b * 10000 : U32)
  ms.fold(U32.to_nat((U32.min((lo + 10000 : U32), n) - lo : U32)), lo, 0.0, 0.0, 0, a)

def ms.comb(l: MS, r: MS) -> MS:
  MS{a, b, c} = l
  MS{d, e, f} = r
  MS{fmax(a, d), (b + e : F32), (c + f : U32)}

def fa.split(a: Array<F32>) -> Array<F32> & Array<F32>:
  Array.fork(F32, a)

def ms.show(+n: U32, r: MS) -> String:
  MS{mx, tot, +c} = r
  "\nmaxdep " ++ F32.show(mx) ++ "\navgdep " ++ F32.show((tot / U32.to_f32(n) : F32)) ++ "\nvisited " ++ U32.show(c) ++ "\nuse -outfile XXX to see result"

def dr.res(s: DR) -> Array<F32>:
  DR{dp, inv, res} = s
  res

@unsafe
def bc.done(+n: U32, x: B4) -> String:
  B4{off, nbrs, vr, dp, inv} = x
  ms.show(n, pred(~Array<F32>, ~U32, ~MS, ~fa.split, ~ms.leaf, ~ms.comb, n, 0, blocks(n, 10000), dr.res(pfor(~DR, ~U32, ~dr.split, ~dr.join, ~dr.body, 0, 5000, 0, n, DR{dp, inv, Array.new(F32, depth(n), 0.0)}))))

def ni.inv(s: NI) -> Array<F32>:
  NI{np, inv} = s
  inv

@unsafe
def bc.inv(+n: U32, +mnp: U32, off: Array<U32>, nbrs: Array<U32>, fs: List<FA>, np: Array<U32>) -> String:
  "\nmax-num-paths " ++ U32.show(mnp) ++ bc.done(n, bk(n, 0, fs, B4{off, nbrs, Array.new(U32, depth(n), 4294967295), Array.new(F32, depth(n), 0.0), ni.inv(pfor(~NI, ~U32, ~ni.split, ~ni.join, ~ni.body, 0, 10000, 0, n, NI{np, Array.new(F32, depth(n), 0.0)}))}))

@unsafe
def bc.np(+n: U32, off: Array<U32>, nbrs: Array<U32>, fs: List<FA>, f: Array<U32> & Array<U32>) -> String:
  (n0, n1) = f
  bc.inv(n, pred(~Array<U32>, ~U32, ~U32, ~a.split, ~mx.leaf, ~max2, n, 0, blocks(n, 10000), n0), off, nbrs, fs, n1)

@unsafe
def bc.paths(+n: U32, r: F3 & List<FA>) -> String:
  (x, fs) = r
  F3{off, nbrs, vr, np} = x
  bc.np(n, off, nbrs, fs, Array.fork(U32, np))

# BC.bc graph 0: forwardsLoop from the source (round 1 on, numPaths), then
# backwardsLoop over the frontiers (deps); the result deps / invNumPaths
@unsafe
def bc(+n: U32, +m: U32, g: G) -> String:
  G{off, nbrs} = g
  bc.paths(n, fwd(n, m, 1, Nil{}, FA{Array.new(U32, 1n, 0), 1}, F3{off, nbrs, Array.set(U32, Array.new(U32, depth(n), 4294967295), 0, 0), Array.set(U32, Array.new(U32, depth(n), 0), 0, 1)}))

# Driver
# ------

@unsafe
def report(+n: U32, r: G & U32) -> String:
  (g, +m) = r
  "num vertices: " ++ U32.show(n) ++ "\nnum edges: " ++ U32.show(m) ++ bc(n, m, g)

@unsafe
def run(+n: U32) -> String:
  report(n, graph(n, 10))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(4000000n, List.length(&1, String, args)))))
