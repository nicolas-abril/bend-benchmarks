# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/bfs-det-dedup/
# main.sml, DedupBFS.sml, Dedup.sml and OffsetSearch.sml, with MPLLang/mpllib @
# 06b8a55d60's CountingSort.sml, SampleSort.sml (transpose, transposeBlocks),
# SeqBasis.sml (scan, filter, reduce) and AdjacencyGraph.randSymmGraph for the
# graph; deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# bfs-det-dedup: a deterministic breadth-first search from vertex 0 of a
# symmetric graph of n vertices, n = 4,000,000 times the number of
# command-line words, average degree d = 10: AdjacencyGraph.randSymmGraph n d
# (MaPLe's main.sml reads a graph file), built in parallel before the search.
#
# DedupBFS.bfs with diropt off (DedupBFS has no bottomUp): topDown rounds
# until the frontier is empty. A round: SeqBasis.scan 10000 of the frontier's
# degrees; parVisitMany (OffsetSearch splits, grain 10000) writes every
# out-edge (v, u) of the frontier; Seq.filter (SeqBasis.filter 5000) keeps the
# pairs whose u is unvisited; Dedup.dedup keeps one pair per u: a
# CountingSort of the pairs by a hash of u into buckets (blocks sorted in
# parallel, the counts scanned and transposed, transposeBlocks in parallel;
# sequential when small), then per bucket, in parallel (bucketTree), a
# linear-probing hash table keeps the first pair of each u and its full slots
# are compacted (serialHistogram), and indexApp copies the buckets' pairs out
# in parallel; Seq.map sets parent[u] = v for each kept pair and makes the
# next frontier of the u's. There is no race: the parents are deterministic.
# Pairs are pair indices into two arrays (v's and u's). Prints the vertex and
# edge counts, visited and max dist, as main.sml does, and an added check, the
# sum over vertices v of hash(v) * (hops(v) + 1).
#
# The arrays are shared between the sides of every fork with Base's @unsafe
# Array.fork and Array.join: each side writes only its own slots, except the
# counts of the graph build, which every side updates with Array.atomic.add.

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
# and the out-neighbour pairs (v, u) as two arrays
type S is Type:
  S{off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, os: Array<U32>, ov: Array<U32>, ou: Array<U32>}

def s.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>, e: Array<U32> & Array<U32>, f: Array<U32> & Array<U32>) -> S & S:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (e0, e1) = e
  (f0, f1) = f
  (S{a0, b0, c0, d0, e0, f0}, S{a1, b1, c1, d1, e1, f1})

def s.split(s: S) -> S & S:
  S{off, nbrs, fr, os, ov, ou} = s
  s.mk(Array.fork(U32, off), Array.fork(U32, nbrs), Array.fork(U32, fr), Array.fork(U32, os), Array.fork(U32, ov), Array.fork(U32, ou))

def s.join(l: S, r: S) -> S:
  S{a0, b0, c0, d0, e0, f0} = l
  S{a1, b1, c1, d1, e1, f1} = r
  S{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1), Array.join(U32, e0, e1), Array.join(U32, f0, f1)}

# visitNeighbors: the k neighbours u = nbrs[st + i] of v, as the pairs
# (ov, ou)[o + i] = (v, u)
@unsafe
def vn.u(+q: Nat, +o: U32, +st: U32, +v: U32, off: Array<U32>, fr: Array<U32>, os: Array<U32>, ov: Array<U32>, ou: Array<U32>, r: Array<U32> & U32) -> S:
  (nbrs, +u) = r
  vn(q, (o + 1 : U32), (st + 1 : U32), v, S{off, nbrs, fr, os, ov[o] <- v, ou[o] <- u})

@unsafe
def vn(+k: Nat, +o: U32, +st: U32, +v: U32, s: S) -> S:
  match k:
    case 0n:
      s
    case 1n+q:
      S{off, nbrs, fr, os, ov, ou} = s
      vn.u(q, o, st, v, off, fr, os, ov, ou, nbrs[st])

# visitMany offlo lo hi: the out-edges [lo, hi) of the frontier, from
# frontier vertex offlo on
@unsafe
def vm.k(zero: Bool, +ol: U32, +lo: U32, +hi: U32, +v: U32, +vo: U32, +k: U32, nbrs: Array<U32>, fr: Array<U32>, os: Array<U32>, ov: Array<U32>, ou: Array<U32>, r: Array<U32> & U32) -> S:
  match zero:
    case True{}:
      (off, +vs) = r
      vm((ol + 1 : U32), lo, hi, S{off, nbrs, fr, os, ov, ou})
    case False{}:
      (off, +vs) = r
      vm((ol + 1 : U32), (lo + k : U32), hi, vn(U32.to_nat(k), lo, (vs + lo - vo : U32), v, S{off, nbrs, fr, os, ov, ou}))

@unsafe
def vm.ve(+ol: U32, +lo: U32, +hi: U32, +v: U32, +vo: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, ov: Array<U32>, ou: Array<U32>, r: Array<U32> & U32) -> S:
  (os, +ve) = r
  +k = U32.min((hi - lo : U32), (ve - lo : U32))
  vm.k(U32.is_eq(k, 0), ol, lo, hi, v, vo, k, nbrs, fr, os, ov, ou, off[v])

@unsafe
def vm.vo(+ol: U32, +lo: U32, +hi: U32, +v: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, ov: Array<U32>, ou: Array<U32>, r: Array<U32> & U32) -> S:
  (os, +vo) = r
  vm.ve(ol, lo, hi, v, vo, off, nbrs, fr, ov, ou, os[(ol + 1 : U32)])

@unsafe
def vm.v(+ol: U32, +lo: U32, +hi: U32, off: Array<U32>, nbrs: Array<U32>, os: Array<U32>, ov: Array<U32>, ou: Array<U32>, r: Array<U32> & U32) -> S:
  (fr, +v) = r
  vm.vo(ol, lo, hi, v, off, nbrs, fr, ov, ou, os[ol])

@unsafe
def vm.go(done: Bool, +ol: U32, +lo: U32, +hi: U32, s: S) -> S:
  match done:
    case True{}:
      s
    case False{}:
      S{off, nbrs, fr, os, ov, ou} = s
      vm.v(ol, lo, hi, off, nbrs, os, ov, ou, fr[ol])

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
def pvm.cut(+ol: U32, +oh: U32, +lo: U32, +mid: U32, +hi: U32, +len: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, ov: Array<U32>, ou: Array<U32>, f: IJ) -> S:
  IJ{os, +i, +j} = f
  pvm.fork(ol, oh, lo, mid, hi, len, i, j, s.split(S{off, nbrs, fr, os, ov, ou}))

@unsafe
def pvm.go(small: Bool, +ol: U32, +oh: U32, +lo: U32, +hi: U32, +len: U32, s: S) -> S:
  match small:
    case True{}:
      vm(ol, lo, hi, s)
    case False{}:
      S{off, nbrs, fr, os, ov, ou} = s
      pvm.cut(ol, oh, lo, (lo + (hi - lo) / 2 : U32), hi, len, off, nbrs, fr, ov, ou, osearch((lo + (hi - lo) / 2 : U32), ol, oh, len, os))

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

# unvisited: Seq.filter (fn (_, u) => parent[u] = -1) outNbrs
# ---------------------------------------------------------------

# The pairs' u array and the parents, both read
type Tu is Type:
  Tu{ou: Array<U32>, par: Array<U32>}

def tu.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>) -> Tu & Tu:
  (a0, a1) = a
  (b0, b1) = b
  (Tu{a0, b0}, Tu{a1, b1})

def tu.split(t: Tu) -> Tu & Tu:
  Tu{ou, par} = t
  tu.mk(Array.fork(U32, ou), Array.fork(U32, par))

def tu.join(l: Tu, r: Tu) -> Tu:
  Tu{a0, b0} = l
  Tu{a1, b1} = r
  Tu{Array.join(U32, a0, a1), Array.join(U32, b0, b1)}

def unv.p(+i: U32, ou: Array<U32>, r: Array<U32> & U32) -> Tu & U32 & Bool:
  (par, +pu) = r
  (Tu{ou, par}, (i, U32.is_eq(pu, 4294967295)))

def unv.u(+i: U32, par: Array<U32>, r: Array<U32> & U32) -> Tu & U32 & Bool:
  (ou, +u) = r
  unv.p(i, ou, par[u])

# pair i is kept when its u is unvisited; the kept value is i
def unv(+e: U32, +i: U32, t: Tu) -> Tu & U32 & Bool:
  Tu{ou, par} = t
  unv.u(i, par, ou[i])

# Dedup.dedup
# -----------

# the hashes: Util.hash64_2 w >> 32 and hash64_2 w in MaPLe
def h1(+u: U32) -> U32:
  U32.shrn(hash(u), 16n)

def h2(+u: U32) -> U32:
  hash(u)

# Util.log2 n: the bits of n
def bits(+n: U32) -> U32:
  (U32.from_nat(U32.log2(n)) + 1 : U32)

def nbk.small(few: Bool, +l: U32) -> U32:
  match few:
    case True{}:
      1
    case False{}:
      U32.shln(1, U32.to_nat(((l - 7) / 2 + 1 : U32)))

# pow2 (bucketBits + 1)
def nbk.of(small: Bool, +l: U32) -> U32:
  match small:
    case True{}:
      nbk.small((l < 7 : U32), l)
    case False{}:
      U32.shln(1, U32.to_nat((l - 16 : U32)))

def nbuckets(+n: U32) -> U32:
  nbk.of((n < 134217728 : U32), bits(n))

# CountingSort over Cs{the pairs' u (read), In (read), Out, Counts}; In and Out
# hold pair indices, an element's key its u's bucket
type Cs is Type:
  Cs{ou: Array<U32>, inp: Array<U32>, out: Array<U32>, cnt: Array<U32>}

def cs.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>) -> Cs & Cs:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (Cs{a0, b0, c0, d0}, Cs{a1, b1, c1, d1})

def cs.split(s: Cs) -> Cs & Cs:
  Cs{ou, inp, out, cnt} = s
  cs.mk(Array.fork(U32, ou), Array.fork(U32, inp), Array.fork(U32, out), Array.fork(U32, cnt))

def cs.join(l: Cs, r: Cs) -> Cs:
  Cs{a0, b0, c0, d0} = l
  Cs{a1, b1, c1, d1} = r
  Cs{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1)}

# an element and its key
type Kx is Type:
  Kx{s: Cs, x: U32, j: U32}

def key.u(+x: U32, +mask: U32, inp: Array<U32>, out: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Kx:
  (ou, +u) = r
  Kx{Cs{ou, inp, out, cnt}, x, (h1(u) .&. mask : U32)}

def key.x(+mask: U32, ou: Array<U32>, out: Array<U32>, cnt: Array<U32>, r: Array<U32> & U32) -> Kx:
  (inp, +x) = r
  key.u(x, mask, inp, out, cnt, ou[x])

# In[i] and its key
def key(+i: U32, +mask: U32, s: Cs) -> Kx:
  Cs{ou, inp, out, cnt} = s
  key.x(mask, ou, out, cnt, inp[i])

def cs.bump.at(+j: U32, ou: Array<U32>, inp: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Cs:
  (cnt, +c) = r
  Cs{ou, inp, out, cnt[j] <- (c + 1 : U32)}

def cs.bump(+j: U32, s: Cs) -> Cs:
  Cs{ou, inp, out, cnt} = s
  cs.bump.at(j, ou, inp, out, cnt[j])

def cs.zero(+k: Nat, +i: U32, s: Cs) -> Cs:
  match k:
    case 0n:
      s
    case 1n+q:
      Cs{ou, inp, out, cnt} = s
      cs.zero(q, (i + 1 : U32), Cs{ou, inp, out, cnt[i] <- 0})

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
def cs.pre.at(+q: Nat, +i: U32, +acc: U32, ou: Array<U32>, inp: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Cs:
  (cnt, +t) = r
  cs.pre(q, (i + 1 : U32), (acc + t : U32), Cs{ou, inp, out, cnt[i] <- acc})

# Counts[i] = the sum before it, in place
@unsafe
def cs.pre(+k: Nat, +i: U32, +acc: U32, s: Cs) -> Cs:
  match k:
    case 0n:
      s
    case 1n+q:
      Cs{ou, inp, out, cnt} = s
      cs.pre.at(q, i, acc, ou, inp, out, cnt[i])

@unsafe
def cs.place.at(+q: Nat, +i: U32, +st: U32, +cb: U32, +mask: U32, +x: U32, +j: U32, ou: Array<U32>, inp: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Cs:
  (cnt, +k) = r
  cs.place(q, (i + 1 : U32), st, cb, mask, Cs{ou, inp, out[(st + k : U32)] <- x, cnt[(cb + j : U32)] <- (k + 1 : U32)})

@unsafe
def cs.place.k(+q: Nat, +i: U32, +st: U32, +cb: U32, +mask: U32, r: Kx) -> Cs:
  Kx{s, +x, +j} = r
  Cs{ou, inp, out, cnt} = s
  cs.place.at(q, i, st, cb, mask, x, j, ou, inp, out, cnt[(cb + j : U32)])

# Out[st + Counts[j]] = In[i], Counts[j] + 1, j the key
@unsafe
def cs.place(+k: Nat, +i: U32, +st: U32, +cb: U32, +mask: U32, s: Cs) -> Cs:
  match k:
    case 0n:
      s
    case 1n+q:
      cs.place.k(q, i, st, cb, mask, key(i, mask, s))

@unsafe
def cs.back.at(+q: Nat, +i: U32, +acc: U32, ou: Array<U32>, inp: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Cs:
  (cnt, +t) = r
  cs.back(q, (i + 1 : U32), t, Cs{ou, inp, out, cnt[i] <- (t - acc : U32)})

# Counts back to counts (genOffsets false)
@unsafe
def cs.back(+k: Nat, +i: U32, +acc: U32, s: Cs) -> Cs:
  match k:
    case 0n:
      s
    case 1n+q:
      Cs{ou, inp, out, cnt} = s
      cs.back.at(q, i, acc, ou, inp, out, cnt[i])

@unsafe
def cs.shift.at(+q: Nat, +i: U32, ou: Array<U32>, inp: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Cs:
  (cnt, +t) = r
  cs.shift(q, (i - 1 : U32), Cs{ou, inp, out, cnt[(i + 1 : U32)] <- t})

# forBackwards: Counts[i + 1] = Counts[i] (genOffsets true)
@unsafe
def cs.shift(+k: Nat, +i: U32, s: Cs) -> Cs:
  match k:
    case 0n:
      s
    case 1n+q:
      Cs{ou, inp, out, cnt} = s
      cs.shift.at(q, i, ou, inp, out, cnt[i])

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
  Cs{ou, inp, out, cnt} = s
  Cs{ou, inp, out, cnt[0] <- 0}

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
def csort.blocks(+e: CN, s: Cs) -> Tu & Two:
  match e:
    case CN{+n, +nb, +bs, +nk, +pad}:
      Cs{ou, inp, b, cnt} = s
      (Tu{ou, inp}, csort.so(e, b, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~gb.get, 0, 5000, 0, (nb * pad : U32), cnt)))

@unsafe
def csort.seq(+n: U32, +nk: U32, s: Cs) -> Tu & Two:
  csort.seq.fin(n, nk, ssi(True{}, 0, n, 0, nk, (nk - 1 : U32), s))

def csort.seq.fin(+n: U32, +nk: U32, s: Cs) -> Tu & Two:
  Cs{ou, inp, out, cnt} = s
  (Tu{ou, inp}, Two{out, cnt[nk] <- n})

@unsafe
def csort.go(sq: Bool, +n: U32, +nk: U32, +nb: U32, ou: Array<U32>, inp: Array<U32>) -> Tu & Two:
  match sq:
    case True{}:
      csort.seq(n, nk, Cs{ou, inp, Array.new(U32, depth(n), 0), Array.new(U32, depth((nk + 1 : U32)), 0)})
    case False{}:
      +pad = U32.max(nk, 16)
      +e = {CN{n, nb, ((n - 1) / nb + 1 : U32), nk, pad} : CN}
      csort.blocks(e, pfor(~Cs, ~CN, ~cs.split, ~cs.join, ~ssi.body, e, 1, 0, nb, Cs{ou, inp, Array.new(U32, depth(n), 0), Array.new(U32, depth((nb * pad : U32)), 0)}))

# CountingSort.sort In key numBuckets: (the pairs' u and In back, (C, the
# bucket offsets)); sequential when there are at most one block of
# numBuckets * 32 or under 8192 elements
@unsafe
def csort(+n: U32, +nk: U32, ou: Array<U32>, inp: Array<U32>) -> Tu & Two:
  +nb = (n / (nk * 32) : U32)
  csort.go(U32.is_le(nb, 1) || (n < 8192 : U32), n, nk, nb, ou, inp)

# The buckets over Hs{the pairs' u, C, the bucket offsets (all read), the
# histograms, the bucket counts}
type Hs is Type:
  Hs{ou: Array<U32>, c: Array<U32>, bo: Array<U32>, hist: Array<U32>, cb: Array<U32>}

def hs.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>, e: Array<U32> & Array<U32>) -> Hs & Hs:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (e0, e1) = e
  (Hs{a0, b0, c0, d0, e0}, Hs{a1, b1, c1, d1, e1})

def hs.split(s: Hs) -> Hs & Hs:
  Hs{ou, c, bo, hist, cb} = s
  hs.mk(Array.fork(U32, ou), Array.fork(U32, c), Array.fork(U32, bo), Array.fork(U32, hist), Array.fork(U32, cb))

def hs.join(l: Hs, r: Hs) -> Hs:
  Hs{a0, b0, c0, d0, e0} = l
  Hs{a1, b1, c1, d1, e1} = r
  Hs{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1), Array.join(U32, e0, e1)}

# A bucket's table and the pairs' u
type Tb is Type:
  Tb{t: Array<U32>, ou: Array<U32>}

@unsafe
def probe.eq(eq: Bool, +x: U32, +u: U32, +i: U32, +tm: U32, t: Array<U32>, ou: Array<U32>) -> Tb & Bool:
  match eq:
    case True{}:
      (Tb{t, ou}, False{})
    case False{}:
      probe(x, u, ((i + 1 : U32) .&. tm : U32), tm, Tb{t, ou})

@unsafe
def probe.y(+x: U32, +u: U32, +i: U32, +tm: U32, t: Array<U32>, r: Array<U32> & U32) -> Tb & Bool:
  (ou, +uy) = r
  probe.eq(U32.is_eq(uy, u), x, u, i, tm, t, ou)

@unsafe
def probe.at(+x: U32, +u: U32, +i: U32, +tm: U32, ou: Array<U32>, r: Array<U32> & U32) -> Tb & Bool:
  (t, +y) = r
  probe.go(U32.is_eq(y, 4294967295), x, u, i, tm, y, t, ou)

@unsafe
def probe.go(free: Bool, +x: U32, +u: U32, +i: U32, +tm: U32, +y: U32, t: Array<U32>, ou: Array<U32>) -> Tb & Bool:
  match free:
    case True{}:
      (Tb{t[i] <- x, ou}, True{})
    case False{}:
      probe.y(x, u, i, tm, t, ou[y])

# serialHistogram's insert: probe from slot i for pair x of vertex u; True
# when inserted (the wrap-around of i + 1 = tn is the mask)
@unsafe
def probe(+x: U32, +u: U32, +i: U32, +tm: U32, s: Tb) -> Tb & Bool:
  Tb{t, ou} = s
  probe.at(x, u, i, tm, ou, t[i])

# hins's result: the table, C and the count
type Hr is Type:
  Hr{s: Tb, c: Array<U32>, cnt: U32}

@unsafe
def ins.next(+k: Nat, +j: U32, +tm: U32, +cnt: U32, c: Array<U32>, r: Tb & Bool) -> Hr:
  (s, b) = r
  hins(k, (j + 1 : U32), tm, (cnt + Bool.to_u32(b) : U32), c, s)

@unsafe
def ins.u(+k: Nat, +j: U32, +x: U32, +tm: U32, +cnt: U32, c: Array<U32>, t: Array<U32>, r: Array<U32> & U32) -> Hr:
  (ou, +u) = r
  ins.next(k, j, tm, cnt, c, probe(x, u, (h2(u) .&. tm : U32), tm, Tb{t, ou}))

@unsafe
def ins.x(+k: Nat, +j: U32, +tm: U32, +cnt: U32, t: Array<U32>, ou: Array<U32>, r: Array<U32> & U32) -> Hr:
  (c, +x) = r
  ins.u(k, j, x, tm, cnt, c, t, ou[x])

# inserts C[j, j + k) in order; the count of inserted ones
@unsafe
def hins(+k: Nat, +j: U32, +tm: U32, +cnt: U32, c: Array<U32>, s: Tb) -> Hr:
  match k:
    case 0n:
      Hr{s, c, cnt}
    case 1n+q:
      Tb{t, ou} = s
      ins.x(q, j, tm, cnt, t, ou, c[j])

@unsafe
def cf.at(+q: Nat, +i: U32, +w: U32, h: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (t, +y) = r
  cf.put(U32.is_ne(y, 4294967295), q, i, w, y, t, h)

@unsafe
def cf.put(full: Bool, +q: Nat, +i: U32, +w: U32, +y: U32, t: Array<U32>, h: Array<U32>) -> Array<U32> & Array<U32>:
  match full:
    case True{}:
      cf(q, (i + 1 : U32), (w + 1 : U32), t, h[w] <- y)
    case False{}:
      cf(q, (i + 1 : U32), w, t, h)

# compactFilter: the table's full slots, in order, to hist[w]
@unsafe
def cf(+k: Nat, +i: U32, +w: U32, t: Array<U32>, h: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (t, h)
    case 1n+q:
      cf.at(q, i, w, h, t[i])

@unsafe
def pow2ge.go(+k: Nat, +n: U32, +m: U32) -> U32:
  match k:
    case 0n:
      m
    case 1n+q:
      pow2ge.at((m >= n : U32), q, n, m)

@unsafe
def pow2ge.at(done: Bool, +k: Nat, +n: U32, +m: U32) -> U32:
  match done:
    case True{}:
      m
    case False{}:
      pow2ge.go(k, n, (2 * m : U32))

# Util.boundPow2 n
@unsafe
def pow2ge(+n: U32) -> U32:
  pow2ge.go(32n, n, 1)

@unsafe
def hb.fin(+i: U32, +lo: U32, +cnt: U32, ou: Array<U32>, c: Array<U32>, bo: Array<U32>, cb: Array<U32>, r: Array<U32> & Array<U32>) -> Hs:
  (t, hist) = r
  Hs{ou, c, bo, hist, cb[i] <- cnt}

@unsafe
def hb.ins(+i: U32, +lo: U32, +tn: U32, bo: Array<U32>, hist: Array<U32>, cb: Array<U32>, r: Hr) -> Hs:
  Hr{s, c, +cnt} = r
  Tb{t, ou} = s
  hb.fin(i, lo, cnt, ou, c, bo, cb, cf(U32.to_nat(tn), 0, lo, t, hist))

@unsafe
def hb.hi(+i: U32, +lo: U32, ou: Array<U32>, c: Array<U32>, hist: Array<U32>, cb: Array<U32>, r: Array<U32> & U32) -> Hs:
  (bo, +hi) = r
  +tn = pow2ge((hi - lo : U32))
  hb.ins(i, lo, tn, bo, hist, cb, hins(U32.to_nat((hi - lo : U32)), lo, (tn - 1 : U32), 0, c, Tb{Array.new(U32, depth(tn), 4294967295), ou}))

@unsafe
def hb.lo(+i: U32, ou: Array<U32>, c: Array<U32>, hist: Array<U32>, cb: Array<U32>, r: Array<U32> & U32) -> Hs:
  (bo, +lo) = r
  hb.hi(i, lo, ou, c, hist, cb, bo[(i + 1 : U32)])

# bucket i: serialHistogram eq hash' of C[bo[i], bo[i + 1]), its distinct
# pairs written from hist[bo[i]], their count to cb[i]
@unsafe
def hb(+k: Nat, +i: U32, s: Hs) -> Hs:
  match k:
    case 0n:
      s
    case 1n+q:
      Hs{ou, c, bo, hist, cb} = s
      hb(q, (i + 1 : U32), hb.lo(i, ou, c, hist, cb, bo[i]))

# bucketTree numBuckets: the buckets halved down to one, in parallel
@unsafe
def hb.body(+e: U32, +lo: U32, +hi: U32, s: Hs) -> Hs:
  hb(U32.to_nat((hi - lo : U32)), lo, s)

# indexApp over Ia{the bucket offsets, the result offsets, the bucket counts,
# the histograms (all read), the result}
type Ia is Type:
  Ia{bo: Array<U32>, ro: Array<U32>, cb: Array<U32>, h: Array<U32>, out: Array<U32>}

def ia.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>, e: Array<U32> & Array<U32>) -> Ia & Ia:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (e0, e1) = e
  (Ia{a0, b0, c0, d0, e0}, Ia{a1, b1, c1, d1, e1})

def ia.split(s: Ia) -> Ia & Ia:
  Ia{bo, ro, cb, h, out} = s
  ia.mk(Array.fork(U32, bo), Array.fork(U32, ro), Array.fork(U32, cb), Array.fork(U32, h), Array.fork(U32, out))

def ia.join(l: Ia, r: Ia) -> Ia:
  Ia{a0, b0, c0, d0, e0} = l
  Ia{a1, b1, c1, d1, e1} = r
  Ia{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1), Array.join(U32, e0, e1)}

@unsafe
def ia.put(+q: Nat, +s: U32, +d: U32, bo: Array<U32>, ro: Array<U32>, cb: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Ia:
  (h, +x) = r
  ia.cp(q, (s + 1 : U32), (d + 1 : U32), Ia{bo, ro, cb, h, out[d] <- x})

# out[d + j] = h[s + j], j < k
@unsafe
def ia.cp(+k: Nat, +s: U32, +d: U32, t: Ia) -> Ia:
  match k:
    case 0n:
      t
    case 1n+q:
      Ia{bo, ro, cb, h, out} = t
      ia.put(q, s, d, bo, ro, cb, out, h[s])

@unsafe
def ia.n(+s: U32, +d: U32, bo: Array<U32>, ro: Array<U32>, h: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Ia:
  (cb, +k) = r
  ia.cp(U32.to_nat(k), s, d, Ia{bo, ro, cb, h, out})

@unsafe
def ia.d(+i: U32, +s: U32, bo: Array<U32>, cb: Array<U32>, h: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Ia:
  (ro, +d) = r
  ia.n(s, d, bo, ro, h, out, cb[i])

@unsafe
def ia.s(+i: U32, ro: Array<U32>, cb: Array<U32>, h: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Ia:
  (bo, +s) = r
  ia.d(i, s, bo, cb, h, out, ro[i])

@unsafe
def ia(+k: Nat, +i: U32, t: Ia) -> Ia:
  match k:
    case 0n:
      t
    case 1n+q:
      Ia{bo, ro, cb, h, out} = t
      ia(q, (i + 1 : U32), ia.s(i, ro, cb, h, out, bo[i]))

# indexApp: bucket i's distinct pairs copied to the result from its offset
@unsafe
def ia.body(+e: U32, +lo: U32, +hi: U32, t: Ia) -> Ia:
  ia(U32.to_nat((hi - lo : U32)), lo, t)

# DedupBFS's round
# ----------------

# nextFrontier = Seq.map (fn (v, u) => (parent[u] := v; u)) deduped, over
# Mp{deduped (pair indices), the pairs (read), the parents, the frontier}
type Mp is Type:
  Mp{dd: Array<U32>, ov: Array<U32>, ou: Array<U32>, par: Array<U32>, fr: Array<U32>}

def mp.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>, e: Array<U32> & Array<U32>) -> Mp & Mp:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (e0, e1) = e
  (Mp{a0, b0, c0, d0, e0}, Mp{a1, b1, c1, d1, e1})

def mp.split(s: Mp) -> Mp & Mp:
  Mp{dd, ov, ou, par, fr} = s
  mp.mk(Array.fork(U32, dd), Array.fork(U32, ov), Array.fork(U32, ou), Array.fork(U32, par), Array.fork(U32, fr))

def mp.join(l: Mp, r: Mp) -> Mp:
  Mp{a0, b0, c0, d0, e0} = l
  Mp{a1, b1, c1, d1, e1} = r
  Mp{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1), Array.join(U32, e0, e1)}

@unsafe
def mp.v(+q: Nat, +i: U32, +u: U32, dd: Array<U32>, ou: Array<U32>, par: Array<U32>, fr: Array<U32>, r: Array<U32> & U32) -> Mp:
  (ov, +v) = r
  mp.loop(q, (i + 1 : U32), Mp{dd, ov, ou, par[u] <- v, fr[i] <- u})

@unsafe
def mp.u(+q: Nat, +i: U32, +x: U32, dd: Array<U32>, ov: Array<U32>, par: Array<U32>, fr: Array<U32>, r: Array<U32> & U32) -> Mp:
  (ou, +u) = r
  mp.v(q, i, u, dd, ou, par, fr, ov[x])

@unsafe
def mp.x(+q: Nat, +i: U32, ov: Array<U32>, ou: Array<U32>, par: Array<U32>, fr: Array<U32>, r: Array<U32> & U32) -> Mp:
  (dd, +x) = r
  mp.u(q, i, x, dd, ov, par, fr, ou[x])

@unsafe
def mp.loop(+k: Nat, +i: U32, s: Mp) -> Mp:
  match k:
    case 0n:
      s
    case 1n+q:
      Mp{dd, ov, ou, par, fr} = s
      mp.x(q, i, ov, ou, par, fr, dd[i])

@unsafe
def mp.body(+e: U32, +lo: U32, +hi: U32, s: Mp) -> Mp:
  mp.loop(U32.to_nat((hi - lo : U32)), lo, s)

@unsafe
def rd.next(+n: U32, off: Array<U32>, nbrs: Array<U32>, +nd: U32, s: Mp) -> Array<U32>:
  Mp{dd, ov, ou, par, fr} = s
  search(n, nd, off, nbrs, par, fr)

@unsafe
def rd.dd(+n: U32, +nd: U32, off: Array<U32>, nbrs: Array<U32>, ov: Array<U32>, ou: Array<U32>, par: Array<U32>, t: Ia) -> Array<U32>:
  Ia{bo, ro, cb, h, dd} = t
  rd.next(n, off, nbrs, nd, pfor(~Mp, ~U32, ~mp.split, ~mp.join, ~mp.body, 0, 5000, 0, nd, Mp{dd, ov, ou, par, Array.new(U32, depth(nd), 0)}))

@unsafe
def rd.nd(+n: U32, +nk: U32, off: Array<U32>, nbrs: Array<U32>, ov: Array<U32>, ou: Array<U32>, par: Array<U32>, bo: Array<U32>, cb: Array<U32>, h: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  (ro, +nd) = r
  rd.dd(n, nd, off, nbrs, ov, ou, par, pfor(~Ia, ~U32, ~ia.split, ~ia.join, ~ia.body, 0, 1, 0, nk, Ia{bo, ro, cb, h, Array.new(U32, depth(nd), 0)}))

@unsafe
def rd.ro(+n: U32, +nk: U32, off: Array<U32>, nbrs: Array<U32>, ov: Array<U32>, ou: Array<U32>, par: Array<U32>, bo: Array<U32>, h: Array<U32>, r: Array<U32> & Array<U32>) -> Array<U32>:
  (cb, ro) = r
  rd.nd(n, nk, off, nbrs, ov, ou, par, bo, cb, h, ro[nk])

@unsafe
def rd.hist(+n: U32, +nk: U32, off: Array<U32>, nbrs: Array<U32>, ov: Array<U32>, par: Array<U32>, s: Hs) -> Array<U32>:
  Hs{ou, c, bo, h, cb} = s
  rd.ro(n, nk, off, nbrs, ov, ou, par, bo, h, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~gb.get, 0, 10000, 0, nk, cb))

@unsafe
def rd.sorted(+n: U32, +nu: U32, +nk: U32, off: Array<U32>, nbrs: Array<U32>, ov: Array<U32>, par: Array<U32>, r: Tu & Two) -> Array<U32>:
  (t, cb) = r
  Tu{ou, un} = t
  Two{c, bo} = cb
  rd.hist(n, nk, off, nbrs, ov, par, pfor(~Hs, ~U32, ~hs.split, ~hs.join, ~hb.body, 0, 1, 0, nk, Hs{ou, c, bo, Array.new(U32, depth(nu), 0), Array.new(U32, depth(nk), 0)}))

@unsafe
def rd.un(empty: Bool, +n: U32, +nu: U32, off: Array<U32>, nbrs: Array<U32>, ov: Array<U32>, ou: Array<U32>, par: Array<U32>, un: Array<U32>) -> Array<U32>:
  match empty:
    case True{}:
      par
    case False{}:
      rd.sorted(n, nu, nbuckets(nu), off, nbrs, ov, par, csort(nu, nbuckets(nu), ou, un))

@unsafe
def rd.filt(+n: U32, off: Array<U32>, nbrs: Array<U32>, ov: Array<U32>, r: FR<Tu>) -> Array<U32>:
  FR{t, un, +nu} = r
  Tu{ou, par} = t
  rd.un(U32.is_eq(nu, 0), n, nu, off, nbrs, ov, ou, par, un)

@unsafe
def rd.vis(+n: U32, +mf: U32, par: Array<U32>, s: S) -> Array<U32>:
  S{off, nbrs, fr, os, ov, ou} = s
  rd.filt(n, off, nbrs, ov, filter(~Tu, ~U32, ~tu.split, ~tu.join, ~unv, 0, 5000, mf, Tu{ou, par}))

@unsafe
def search.mf(empty: Bool, +n: U32, +nf: U32, +mf: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, par: Array<U32>, os: Array<U32>) -> Array<U32>:
  match empty:
    case True{}:
      par
    case False{}:
      rd.vis(n, mf, par, pvm(0, (nf + 1 : U32), 0, mf, (nf + 1 : U32), S{off, nbrs, fr, os, Array.new(U32, depth(mf), 0), Array.new(U32, depth(mf), 0)}))

@unsafe
def search.at(+n: U32, +nf: U32, off: Array<U32>, nbrs: Array<U32>, fr: Array<U32>, par: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  (os, +mf) = r
  search.mf(U32.is_eq(mf, 0), n, nf, mf, off, nbrs, fr, par, os)

@unsafe
def search.os(+n: U32, +nf: U32, nbrs: Array<U32>, par: Array<U32>, r: Fr & Array<U32>) -> Array<U32>:
  (t, os) = r
  Fr{off, fr} = t
  search.at(n, nf, off, nbrs, fr, par, os[nf])

@unsafe
def search.go(done: Bool, +n: U32, +nf: U32, off: Array<U32>, nbrs: Array<U32>, par: Array<U32>, fr: Array<U32>) -> Array<U32>:
  match done:
    case True{}:
      par
    case False{}:
      search.os(n, nf, nbrs, par, scan(~Fr, ~U32, ~fr.split, ~fr.join, ~add32, ~deg, 0, 10000, 0, nf, Fr{off, fr}))

# search frontier: topDown rounds (diropt off: DedupBFS has no bottomUp)
# until the frontier is empty. A round: SeqBasis.scan 10000 of the
# frontier's degrees; parVisitMany writes every out-edge (v, u); the pairs
# with an unvisited u are filtered (SeqBasis.filter 5000), deduplicated by u
# (Dedup.dedup), and the map sets their parents and makes the next frontier
@unsafe
def search(+n: U32, +nf: U32, off: Array<U32>, nbrs: Array<U32>, par: Array<U32>, fr: Array<U32>) -> Array<U32>:
  search.go(U32.is_eq(nf, 0), n, nf, off, nbrs, par, fr)

# Driver
# ------

@unsafe
def report(+n: U32, +src: U32, r: G & U32) -> String:
  (g, +m) = r
  G{off, nbrs} = g
  "num vertices: " ++ U32.show(n) ++ "\nnum edges: " ++ U32.show(m) ++ post(n, Array.fork(U32, search(n, 1, off, nbrs, Array.set(U32, Array.new(U32, depth(n), 4294967295), src, src), Array.new(U32, 1n, src))))

@unsafe
def run(+n: U32) -> String:
  report(n, 0, graph(n, 10))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(4000000n, List.length(&1, String, args)))))
