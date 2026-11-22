# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/bfs-det-priority/
# main.sml, PriorityBFS.sml and OffsetSearch.sml, with MPLLang/mpllib @
# 06b8a55d60's SeqBasis.sml (scan, filter, reduce) and
# AdjacencyGraph.randSymmGraph for the graph; deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# bfs-det-priority: a deterministic breadth-first search from vertex 0 of a
# symmetric graph of n vertices, n = 4,000,000 times the number of
# command-line words, average degree d = 10: AdjacencyGraph.randSymmGraph n d
# (MaPLe's main.sml reads a graph file), built in parallel before the search.
#
# PriorityBFS.bfs with diropt off (PriorityBFS has no bottomUp): topDown
# rounds until the frontier is empty. A round: SeqBasis.scan 10000 of the
# frontier's degrees; parVisitMany (OffsetSearch splits, grain 10000) runs
# tryVisit (u, v) for every out-edge, a priority update: an unvisited u's
# parent becomes the largest frontier neighbour (a compare-and-swap loop),
# and the edge's slot gets u when its update was the first (from -1), else
# -1; Seq.filter (SeqBasis.filter 5000) of the slots is the next frontier,
# and a parfor 5000 marks it visited. The parents do not depend on the
# schedule. Prints the vertex and edge counts, visited and max dist, as
# main.sml does, and an added check, the sum over vertices v of hash(v) *
# (hops(v) + 1).
#
# The arrays are shared between the sides of every fork with Base's @unsafe
# Array.fork and Array.join: each side writes only its own slots, except the
# parents and, in the graph build, the counts, which every side updates with
# Base's atomics (Array.atomic.cas and Array.atomic.add).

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

# main.sml's report
# ----------------

@unsafe
def vis.fold(+k: Nat, +v: U32, +c: U32, p: Array<U32>) -> U32:
  match k:
    case 0n:
      c
    case 1n+q:
      vis.at(q, v, c, p[v])

@unsafe
def vis.at(+q: Nat, +v: U32, +c: U32, r: Array<U32> & U32) -> U32:
  (p, +x) = r
  vis.fold(q, (v + 1 : U32), (c + Bool.to_u32(U32.is_ne(x, 4294967295)) : U32), p)

def add2(a: U32, b: U32) -> U32:
  (a + b : U32)

# numVisited: SeqBasis.reduce 10000 op+ 0, block b
@unsafe
def vis.leaf(+n: U32, +b: U32, p: Array<U32>) -> U32:
  +lo = (b * 10000 : U32)
  vis.fold(U32.to_nat((U32.min((lo + 10000 : U32), n) - lo : U32)), lo, 0, p)

@unsafe
def hops.pick(none: Bool, root: Bool, +h: U32, +x: U32, +n: U32, p: Array<U32>) -> Array<U32> & U32:
  match none root:
    case True{} _:
      (p, 4294967295)
    case False{} True{}:
      (p, h)
    case False{} False{}:
      hops((h + 1 : U32), x, n, p)

@unsafe
def hops.at(+h: U32, +v: U32, +n: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (p, +x) = r
  hops.pick(U32.is_eq(x, 4294967295), U32.is_eq(x, v), h, x, n, p)

@unsafe
def hops.go(over: Bool, +h: U32, +v: U32, +n: U32, p: Array<U32>) -> Array<U32> & U32:
  match over:
    case True{}:
      (p, 4294967294)
    case False{}:
      hops.at(h, v, n, p[v])

# numHops P hops v (-1 is 4294967295, -2 is 4294967294)
@unsafe
def hops(+h: U32, +v: U32, +n: U32, p: Array<U32>) -> Array<U32> & U32:
  hops.go((h > n : U32), h, v, n, p)

# (max dist, check) of a block: a hop count h is kept as h + 3, so that
# MaPLe's identity ~3 is 0 and the max is unsigned; the check adds
# hash(v) * (h + 1), 0 for an unreached vertex
@unsafe
def mh.add(+q: Nat, +v: U32, +n: U32, +mx: U32, +ck: U32, r: Array<U32> & U32) -> U32 & U32:
  (p, +h) = r
  mh.fold(q, (v + 1 : U32), n, U32.max(mx, (h + 3 : U32)), (ck + hash(v) * (h + 1) : U32), p)

@unsafe
def mh.fold(+k: Nat, +v: U32, +n: U32, +mx: U32, +ck: U32, p: Array<U32>) -> U32 & U32:
  match k:
    case 0n:
      (mx, ck)
    case 1n+q:
      mh.add(q, v, n, mx, ck, hops(0, v, n, p))

# maxHops: SeqBasis.reduce 100 Int.max ~3, block b
@unsafe
def mh.leaf(+n: U32, +b: U32, p: Array<U32>) -> U32 & U32:
  +lo = (b * 100 : U32)
  mh.fold(U32.to_nat((U32.min((lo + 100 : U32), n) - lo : U32)), lo, n, 0, 0, p)

def mh.comb(l: U32 & U32, r: U32 & U32) -> U32 & U32:
  (+a, +b) = l
  (+c, +d) = r
  (U32.max(a, c), (b + d : U32))

def mh.show(r: U32 & U32) -> String:
  (+mx, +ck) = r
  "\nmax dist " ++ U32.show((mx - 3 : U32)) ++ "\ncheck " ++ U32.show(ck)

def blocks(+n: U32, +k: U32) -> U32:
  (1 + (n - 1) / k : U32)

@unsafe
def post(+n: U32, p: Array<U32> & Array<U32>) -> String:
  (p0, p1) = p
  "\nvisited " ++ U32.show(pred(~Array<U32>, ~U32, ~U32, ~a.split, ~vis.leaf, ~add2, n, 0, blocks(n, 10000), p0)) ++ mh.show(pred(~Array<U32>, ~U32, ~(U32 & U32), ~a.split, ~mh.leaf, ~mh.comb, n, 0, blocks(n, 100), p1))

# The search state of a round: the graph, the frontier, its degree offsets,
# the parents (a priority update by compare-and-swap), the out-neighbours
# and the visited flags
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

# tryVisit (u, v): false when u is visited; else, with old = parent[u],
# false when v <= old (-1 below every vertex), else a compare-and-swap of
# parent[u] from old to v, retried on failure; true when it succeeds on -1
@unsafe
def tv.cas(+u: U32, +v: U32, +old: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, os: Array<U32>, out: Array<U32>, vis: Array<U32>, r: Array<U32> & U32) -> S & Bool:
  (par, +got) = r
  tv.won(U32.is_eq(got, old), u, v, old, S{off, nbrs, fr, os, par, out, vis})

@unsafe
def tv.won(ok: Bool, +u: U32, +v: U32, +old: U32, s: S) -> S & Bool:
  match ok:
    case True{}:
      (s, U32.is_eq(old, 4294967295))
    case False{}:
      tv(u, v, s)

@unsafe
def tv.le(le: Bool, +u: U32, +v: U32, +old: U32, s: S) -> S & Bool:
  match le:
    case True{}:
      (s, False{})
    case False{}:
      S{off, nbrs, fr, os, par, out, vis} = s
      tv.cas(u, v, old, off, nbrs, fr, os, out, vis, Array.atomic.cas(par, u, old, v))

@unsafe
def tv.old(+u: U32, +v: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, os: Array<U32>, out: Array<U32>, vis: Array<U32>, r: Array<U32> & U32) -> S & Bool:
  (par, +old) = r
  tv.le(U32.is_ne(old, 4294967295) && (v <= old : U32), u, v, old, S{off, nbrs, fr, os, par, out, vis})

@unsafe
def tv.vis(seen: Bool, +u: U32, +v: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, os: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>) -> S & Bool:
  match seen:
    case True{}:
      (S{off, nbrs, fr, os, par, out, vis}, False{})
    case False{}:
      tv.old(u, v, off, nbrs, fr, os, out, vis, par[u])

@unsafe
def tv.at(+u: U32, +v: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, os: Array<U32>, par: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> S & Bool:
  (vis, +f) = r
  tv.vis(U32.is_ne(f, 0), u, v, off, nbrs, fr, os, par, out, vis)

@unsafe
def tv(+u: U32, +v: U32, s: S) -> S & Bool:
  S{off, nbrs, fr, os, par, out, vis} = s
  tv.at(u, v, off, nbrs, fr, os, par, out, vis[u])

# visitNeighbors: out[o + i] = u when tryVisit (u, v), else -1, for the k
# neighbours u = nbrs[st + i] of v
@unsafe
def vn.put(+q: Nat, +o: U32, +st: U32, +v: U32, +u: U32, r: S & Bool) -> S:
  (s, b) = r
  S{off, nbrs, fr, os, par, out, vis} = s
  vn(q, (o + 1 : U32), (st + 1 : U32), v, S{off, nbrs, fr, os, par, out[o] <- wpick(b, u, 4294967295), vis})

@unsafe
def vn.u(+q: Nat, +o: U32, +st: U32, +v: U32, off: Array<U32>, fr: Array<U32>, os: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>, r: Array<U32> & U32) -> S:
  (nbrs, +u) = r
  vn.put(q, o, st, v, u, tv(u, v, S{off, nbrs, fr, os, par, out, vis}))

@unsafe
def vn(+k: Nat, +o: U32, +st: U32, +v: U32, s: S) -> S:
  match k:
    case 0n:
      s
    case 1n+q:
      S{off, nbrs, fr, os, par, out, vis} = s
      vn.u(q, o, st, v, off, fr, os, par, out, vis, nbrs[st])

# visitMany offlo lo hi: the out-edges [lo, hi) of the frontier, from
# frontier vertex offlo on
@unsafe
def vm.k(zero: Bool, +ol: U32, +lo: U32, +hi: U32, +v: U32, +vo: U32, +k: U32, nbrs: Array<U32>, fr: Array<U32>, os: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>, r: Array<U32> & U32) -> S:
  match zero:
    case True{}:
      (off, +ov) = r
      vm((ol + 1 : U32), lo, hi, S{off, nbrs, fr, os, par, out, vis})
    case False{}:
      (off, +ov) = r
      vm((ol + 1 : U32), (lo + k : U32), hi, vn(U32.to_nat(k), lo, (ov + lo - vo : U32), v, S{off, nbrs, fr, os, par, out, vis}))

@unsafe
def vm.ve(+ol: U32, +lo: U32, +hi: U32, +v: U32, +vo: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>, r: Array<U32> & U32) -> S:
  (os, +ve) = r
  +k = U32.min((hi - lo : U32), (ve - lo : U32))
  vm.k(U32.is_eq(k, 0), ol, lo, hi, v, vo, k, nbrs, fr, os, par, out, vis, off[v])

@unsafe
def vm.vo(+ol: U32, +lo: U32, +hi: U32, +v: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>, r: Array<U32> & U32) -> S:
  (os, +vo) = r
  vm.ve(ol, lo, hi, v, vo, off, nbrs, fr, par, out, vis, os[(ol + 1 : U32)])

@unsafe
def vm.v(+ol: U32, +lo: U32, +hi: U32, off: Array<U32>, nbrs: Array<U32>, os: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>, r: Array<U32> & U32) -> S:
  (fr, +v) = r
  vm.vo(ol, lo, hi, v, off, nbrs, fr, par, out, vis, os[ol])

@unsafe
def vm.go(done: Bool, +ol: U32, +lo: U32, +hi: U32, s: S) -> S:
  match done:
    case True{}:
      s
    case False{}:
      S{off, nbrs, fr, os, par, out, vis} = s
      vm.v(ol, lo, hi, off, nbrs, os, par, out, vis, fr[ol])

@unsafe
def vm(+ol: U32, +lo: U32, +hi: U32, s: S) -> S:
  vm.go(U32.is_eq(lo, hi), ol, lo, hi, s)

# parVisitMany (offlo, offhi) (lo, hi): halves the edge range, finding the
# frontier vertex of its middle with OffsetSearch, down to GRAIN = 10000
@unsafe
def pvm.fork(+ol: U32, +oh: U32, +lo: U32, +mid: U32, +hi: U32, +len: U32, +i: U32, +j: U32, p: S & S) -> S:
  (s0, s1) = p
  l r = pvm(ol, i, lo, mid, len, s0) pvm((j - 1 : U32), oh, mid, hi, len, s1)
  s.join(l, r)

@unsafe
def pvm.cut(+ol: U32, +oh: U32, +lo: U32, +mid: U32, +hi: U32, +len: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, par: Array<U32>, out: Array<U32>, vis: Array<U32>, f: IJ) -> S:
  IJ{os, +i, +j} = f
  pvm.fork(ol, oh, lo, mid, hi, len, i, j, s.split(S{off, nbrs, fr, os, par, out, vis}))

@unsafe
def pvm.go(small: Bool, +ol: U32, +oh: U32, +lo: U32, +hi: U32, +len: U32, s: S) -> S:
  match small:
    case True{}:
      vm(ol, lo, hi, s)
    case False{}:
      S{off, nbrs, fr, os, par, out, vis} = s
      pvm.cut(ol, oh, lo, (lo + (hi - lo) / 2 : U32), hi, len, off, nbrs, fr, par, out, vis, osearch((lo + (hi - lo) / 2 : U32), ol, oh, len, os))

@unsafe
def pvm(+ol: U32, +oh: U32, +lo: U32, +hi: U32, +len: U32, s: S) -> S:
  pvm.go(U32.is_le((hi - lo : U32), 10000), ol, oh, lo, hi, len, s)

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

def keep.at(r: Array<U32> & U32) -> Array<U32> & U32 & Bool:
  (a, +x) = r
  (a, (x, U32.is_ne(x, 4294967295)))

# filterFrontier's test: x <> -1
def keep(+e: U32, +i: U32, a: Array<U32>) -> Array<U32> & U32 & Bool:
  keep.at(a[i])

# The next frontier (read) and the visited flags
type Fv is Type:
  Fv{fr: Array<U32>, vis: Array<U32>}

def fv.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>) -> Fv & Fv:
  (a0, a1) = a
  (b0, b1) = b
  (Fv{a0, b0}, Fv{a1, b1})

def fv.split(t: Fv) -> Fv & Fv:
  Fv{fr, vis} = t
  fv.mk(Array.fork(U32, fr), Array.fork(U32, vis))

def fv.join(l: Fv, r: Fv) -> Fv:
  Fv{a0, b0} = l
  Fv{a1, b1} = r
  Fv{Array.join(U32, a0, a1), Array.join(U32, b0, b1)}

@unsafe
def mark.at(+q: Nat, +i: U32, vis: Array<U32>, r: Array<U32> & U32) -> Fv:
  (fr, +v) = r
  mark(q, (i + 1 : U32), Fv{fr, vis[v] <- 1})

@unsafe
def mark(+k: Nat, +i: U32, t: Fv) -> Fv:
  match k:
    case 0n:
      t
    case 1n+q:
      Fv{fr, vis} = t
      mark.at(q, i, vis, fr[i])

# parfor 5000 over the next frontier: visited[v] = true
@unsafe
def mark.body(+e: U32, +lo: U32, +hi: U32, t: Fv) -> Fv:
  mark(U32.to_nat((hi - lo : U32)), lo, t)

@unsafe
def search.marked(+n: U32, +nf: U32, g: G, par: Array<U32>, t: Fv) -> Array<U32>:
  Fv{fr, vis} = t
  search(n, nf, g, par, vis, fr)

@unsafe
def search.next(+n: U32, g: G, par: Array<U32>, vis: Array<U32>, r: FR<Array<U32>>) -> Array<U32>:
  FR{t, fr, +nf} = r
  search.marked(n, nf, g, par, pfor(~Fv, ~U32, ~fv.split, ~fv.join, ~mark.body, 0, 5000, 0, nf, Fv{fr, vis}))

@unsafe
def search.vis(empty: Bool, +n: U32, +mf: U32, s: S) -> Array<U32>:
  match empty:
    case True{}:
      S{off, nbrs, fr, os, par, out, vis} = s
      par
    case False{}:
      S{off, nbrs, fr, os, par, out, vis} = s
      search.next(n, G{off, nbrs}, par, vis, filter(~Array<U32>, ~U32, ~a.split, ~a.join, ~keep, 0, 5000, mf, out))

@unsafe
def search.mf(+n: U32, +nf: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, par: Array<U32>, vis: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  (os, +mf) = r
  search.vis(U32.is_eq(mf, 0), n, mf, pvm(0, (nf + 1 : U32), 0, mf, (nf + 1 : U32), S{off, nbrs, fr, os, par, Array.new(U32, depth(mf), 0), vis}))

@unsafe
def search.os(+n: U32, +nf: U32, nbrs: Array<U32>, par: Array<U32>, vis: Array<U32>, r: Fr & Array<U32>) -> Array<U32>:
  (t, os) = r
  Fr{off, fr} = t
  search.mf(n, nf, off, nbrs, fr, par, vis, os[nf])

@unsafe
def search.go(done: Bool, +n: U32, +nf: U32, g: G, par: Array<U32>, vis: Array<U32>, fr: Array<U32>) -> Array<U32>:
  match done:
    case True{}:
      par
    case False{}:
      G{off, nbrs} = g
      search.os(n, nf, nbrs, par, vis, scan(~Fr, ~U32, ~fr.split, ~fr.join, ~add32, ~deg, 0, 10000, 0, nf, Fr{off, fr}))

# search frontier: topDown rounds (diropt off: PriorityBFS has no bottomUp)
# until the frontier is empty. A round: SeqBasis.scan 10000 of the
# frontier's degrees, parVisitMany over the out-edges (tryVisit), Seq.filter
# (SeqBasis.filter 5000) of the first visits as the next frontier, and a
# parfor 5000 marking it visited
@unsafe
def search(+n: U32, +nf: U32, g: G, par: Array<U32>, vis: Array<U32>, fr: Array<U32>) -> Array<U32>:
  search.go(U32.is_eq(nf, 0), n, nf, g, par, vis, fr)

# Driver
# ------

@unsafe
def report(+n: U32, +src: U32, r: G & U32) -> String:
  (g, +m) = r
  "num vertices: " ++ U32.show(n) ++ "\nnum edges: " ++ U32.show(m) ++ post(n, Array.fork(U32, search(n, 1, g, Array.set(U32, Array.new(U32, depth(n), 4294967295), src, src), Array.set(U32, Array.new(U32, depth(n), 0), src, 1), Array.new(U32, 1n, src))))

@unsafe
def run(+n: U32) -> String:
  report(n, 0, graph(n, 10))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(4000000n, List.length(&1, String, args)))))
