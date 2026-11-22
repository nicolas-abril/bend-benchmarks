# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/graphio/
# main.sml, with MPLLang/mpllib @ 06b8a55d60's AdjacencyGraph.sml (parse,
# computeDegrees, randSymmGraph), Parse.sml (parseInt) and SeqBasis.sml
# (filter, tabulate, scan); deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# graphio: parses a graph in AdjacencyGraph's text format. The text is made
# in the program (MaPLe reads a file): AdjacencyGraph.randSymmGraph n d, n =
# 1,000,000 times the number of command-line words and d = 10, built in
# parallel, written as the format's lines ("AdjacencyGraph", n, m, the n
# offsets, the m neighbours, one number per line; 76,777,685 characters at
# this size) by a SeqBasis.scan 10000 of the lines' lengths and a parfor
# 10000 writing them. AdjacencyGraph.parse: the newline positions
# (SeqBasis.filter 10000), the header, the vertex and edge counts from lines
# 1 and 2, the offsets and the neighbours tabulated in parallel (grain 1000),
# each parsing its line with Parse.parseInt, and computeDegrees (tabulate
# 10000). Prints the vertex and edge counts, as main.sml does, and an added
# check over the parsed graph: the sum of hash(v) * (degree(v) + 1) over the
# vertices plus the sum of hash(i) * (neighbour i + 1) over the edges.
#
# The arrays are shared between the sides of every fork with Base's @unsafe
# Array.fork and Array.join; each side writes only its own slots (the graph
# build's counts are updated with Array.atomic.add). Text is an Array<U32> of
# character codes.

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

# The file's text: AdjacencyGraph's text format of the graph, rendered in
# parallel (its numbers' lengths scanned, then written)
# -----------------------------------------------------------------------

@unsafe
def nd.go(+k: Nat, +x: U32, +c: U32) -> U32:
  match k:
    case 0n:
      c
    case 1n+q:
      nd.at(q, x, c)

@unsafe
def nd.at(+q: Nat, +x: U32, +c: U32) -> U32:
  nd.more((x < 10 : U32), q, x, c)

def nd.more(done: Bool, +q: Nat, +x: U32, +c: U32) -> U32:
  match done:
    case True{}:
      c
    case False{}:
      nd.go(q, (x / 10 : U32), (c + 1 : U32))

# the decimal digits of x
def ndig(+x: U32) -> U32:
  nd.go(10n, x, 1)

# item k of the file after the header line: n, m, the offsets, the neighbours
type NM is Data:
  NM{n: U32, m: U32}

@unsafe
def item.pick(a: Bool, b: Bool, +k: U32, +n: U32, +m: U32, g: G) -> G & U32:
  match a b:
    case True{} _:
      (g, wpick(U32.is_eq(k, 0), n, m))
    case False{} True{}:
      G{off, nbrs} = g
      item.off(nbrs, off[(k - 2 : U32)])
    case False{} False{}:
      G{off, nbrs} = g
      item.nb(off, nbrs[(k - 2 - n : U32)])

def item.off(nbrs: Array<U32>, r: Array<U32> & U32) -> G & U32:
  (off, +x) = r
  (G{off, nbrs}, x)

def item.nb(off: Array<U32>, r: Array<U32> & U32) -> G & U32:
  (nbrs, +x) = r
  (G{off, nbrs}, x)

def item(+e: NM, +k: U32, g: G) -> G & U32:
  match e:
    case NM{+n, +m}:
      item.pick((k < 2 : U32), (k < (n + 2 : U32) : U32), k, n, m, g)

def ilen.at(r: G & U32) -> G & U32:
  (g, +x) = r
  (g, (ndig(x) + 1 : U32))

# the length of item k's line, its newline included
def ilen(+e: NM, +k: U32, g: G) -> G & U32:
  ilen.at(item(e, k, g))

def g.join(l: G, r: G) -> G:
  G{a0, b0} = l
  G{a1, b1} = r
  G{Array.join(U32, a0, a1), Array.join(U32, b0, b1)}

def g.split2(g: G) -> G & G:
  g.fork(g)

# The rendering: the graph, the line starts (both read) and the text
type Rd is Type:
  Rd{off: Array<U32>, nbrs: Array<U32>, pos: Array<U32>, txt: Array<U32>}

def rd.mk(a: Array<U32> & Array<U32>, b: Array<U32> & Array<U32>, c: Array<U32> & Array<U32>, d: Array<U32> & Array<U32>) -> Rd & Rd:
  (a0, a1) = a
  (b0, b1) = b
  (c0, c1) = c
  (d0, d1) = d
  (Rd{a0, b0, c0, d0}, Rd{a1, b1, c1, d1})

def rd.split(s: Rd) -> Rd & Rd:
  Rd{off, nbrs, pos, txt} = s
  rd.mk(Array.fork(U32, off), Array.fork(U32, nbrs), Array.fork(U32, pos), Array.fork(U32, txt))

def rd.join(l: Rd, r: Rd) -> Rd:
  Rd{a0, b0, c0, d0} = l
  Rd{a1, b1, c1, d1} = r
  Rd{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1), Array.join(U32, d0, d1)}

# x's digits into t, its last one at t[e - 1], back to front
def wdig(+k: Nat, +x: U32, +e: U32, t: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      t
    case 1n+q:
      wdig(q, (x / 10 : U32), (e - 1 : U32), t[(e - 1 : U32)] <- (48 + x % 10 : U32))

@unsafe
def wl.x(+q: Nat, +k: U32, +e: NM, +p: U32, pos: Array<U32>, txt: Array<U32>, r: G & U32) -> Rd:
  (g, +x) = r
  G{off, nbrs} = g
  +d = ndig(x)
  txt = wdig(U32.to_nat(d), x, (15 + p + d : U32), txt)
  wl(q, (k + 1 : U32), e, Rd{off, nbrs, pos, txt[(15 + p + d : U32)] <- 10})

@unsafe
def wl.p(+q: Nat, +k: U32, +e: NM, off: Array<U32>, nbrs: Array<U32>, txt: Array<U32>, r: Array<U32> & U32) -> Rd:
  (pos, +p) = r
  wl.x(q, k, e, p, pos, txt, item(e, k, G{off, nbrs}))

# items [k, k + j): their digits and newline from 15 + pos[k]
@unsafe
def wl(+j: Nat, +k: U32, +e: NM, s: Rd) -> Rd:
  match j:
    case 0n:
      s
    case 1n+q:
      Rd{off, nbrs, pos, txt} = s
      wl.p(q, k, e, off, nbrs, txt, pos[k])

@unsafe
def wl.body(+e: NM, +lo: U32, +hi: U32, s: Rd) -> Rd:
  wl(U32.to_nat((hi - lo : U32)), lo, e, s)

@unsafe
def hdr.go(+k: Nat, +i: U32, t: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      t
    case 1n+q:
      hdr.go(q, (i + 1 : U32), t[i] <- hdr.c(i))

# "AdjacencyGraph\n"
@unsafe
def hdr.c(+i: U32) -> U32:
  hdr.c2(U32.to_nat(i))

def hdr.c2(i: Nat) -> U32:
  match i:
    case 0n:
      65
    case 1n:
      100
    case 2n:
      106
    case 3n:
      97
    case 4n:
      99
    case 5n:
      101
    case 6n:
      110
    case 7n:
      99
    case 8n:
      121
    case 9n:
      71
    case 10n:
      114
    case 11n:
      97
    case 12n:
      112
    case 13n:
      104
    case _:
      10

def text.done(+len: U32, s: Rd) -> Array<U32> & U32:
  Rd{off, nbrs, pos, txt} = s
  (txt, len)

@unsafe
def text.tot(+n: U32, +m: U32, +k: U32, g: G, r: Array<U32> & U32) -> Array<U32> & U32:
  G{off, nbrs} = g
  (pos, +tot) = r
  text.done((15 + tot : U32), pfor(~Rd, ~NM, ~rd.split, ~rd.join, ~wl.body, NM{n, m}, 10000, 0, k, Rd{off, nbrs, pos, hdr.go(15n, 0, Array.new(U32, depth((15 + tot : U32)), 0))}))

@unsafe
def text.pos(+n: U32, +m: U32, +k: U32, r: G & Array<U32>) -> Array<U32> & U32:
  (g, pos) = r
  text.tot(n, m, k, g, pos[k])

# the text of AdjacencyGraph's format: the header line, n, m, the n offsets
# and the m neighbours, one per line: SeqBasis.scan 10000 of the lines'
# lengths, then the lines written in parallel (parfor 10000); (text, length)
@unsafe
def text(+n: U32, +m: U32, g: G) -> Array<U32> & U32:
  text.pos(n, m, (n + m + 2 : U32), scan(~G, ~NM, ~g.split2, ~g.join, ~add32, ~ilen, NM{n, m}, 10000, 0, (n + m + 2 : U32), g))

# AdjacencyGraph.parse
# --------------------

def isnl.at(+i: U32, r: Array<U32> & U32) -> Array<U32> & U32 & Bool:
  (a, +c) = r
  (a, (i, U32.is_eq(c, 10)))

# nlPos's test: chars[i] = #"\n"
def isnl(+e: U32, +i: U32, a: Array<U32>) -> Array<U32> & U32 & Bool:
  isnl.at(i, a[i])

# The lines: the text's length and the number of newlines
type LN is Data:
  LN{len: U32, nnl: U32, base: U32}

def ls.at(r: Array<U32> & U32) -> Array<U32> & U32:
  (nl, +p) = r
  (nl, (p + 1 : U32))

def ls.go(zero: Bool, +i: U32, nl: Array<U32>) -> Array<U32> & U32:
  match zero:
    case True{}:
      (nl, 0)
    case False{}:
      ls.at(nl[(i - 1 : U32)])

# lineStart i
def lstart(+i: U32, nl: Array<U32>) -> Array<U32> & U32:
  ls.go(U32.is_eq(i, 0), i, nl)

def le.go(last: Bool, +i: U32, +len: U32, nl: Array<U32>) -> Array<U32> & U32:
  match last:
    case True{}:
      (nl, len)
    case False{}:
      nl[i]

# lineEnd i
def lend(+i: U32, +nnl: U32, +len: U32, nl: Array<U32>) -> Array<U32> & U32:
  le.go(U32.is_eq(i, nnl), i, len, nl)

@unsafe
def pi.c(+q: Nat, +j: U32, +x: U32, +c: U32, t: Array<U32>) -> Array<U32> & U32:
  pi.skip(U32.is_eq(c, 44) || U32.is_eq(c, 95), q, j, x, c, t)

@unsafe
def pi.skip(skip: Bool, +q: Nat, +j: U32, +x: U32, +c: U32, t: Array<U32>) -> Array<U32> & U32:
  match skip:
    case True{}:
      pi(q, (j + 1 : U32), x, t)
    case False{}:
      pi(q, (j + 1 : U32), (x * 10 + (c - 48) : U32), t)

def pi.at(+q: Nat, +j: U32, +x: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (t, +c) = r
  pi.c(q, j, x, c, t)

# Parse.parseInt over t[j, j + k) (digits, with ',' and '_' skipped)
def pi(+k: Nat, +j: U32, +x: U32, t: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (t, x)
    case 1n+q:
      pi.at(q, j, x, t[j])

# tryParse of line base + i, over Two{the text, the newline positions}
@unsafe
def pl.e(+s: U32, txt: Array<U32>, r: Array<U32> & U32) -> Two & U32:
  (nl, +e) = r
  pl.v(nl, pi(U32.to_nat((e - s : U32)), s, 0, txt))

def pl.v(nl: Array<U32>, r: Array<U32> & U32) -> Two & U32:
  (txt, +x) = r
  (Two{txt, nl}, x)

@unsafe
def pl.s(+i: U32, +ln: LN, txt: Array<U32>, r: Array<U32> & U32) -> Two & U32:
  match ln:
    case LN{+len, +nnl, +base}:
      (nl, +s) = r
      pl.e(s, txt, lend((base + i : U32), nnl, len, nl))

@unsafe
def pline(+i: U32, +ln: LN, t: Two) -> Two & U32:
  match ln:
    case LN{+len, +nnl, +base}:
      Two{txt, nl} = t
      pl.s(i, ln, txt, lstart((base + i : U32), nl))

@unsafe
def ptab.put(+q: Nat, +i: U32, +ln: LN, out: Array<U32>, r: Two & U32) -> T3:
  (t, +x) = r
  Two{txt, nl} = t
  ptab(q, (i + 1 : U32), ln, T3{txt, nl, out[i] <- x})

# the parsed lines base + [i, i + k) into out
@unsafe
def ptab(+k: Nat, +i: U32, +ln: LN, t: T3) -> T3:
  match k:
    case 0n:
      t
    case 1n+q:
      T3{txt, nl, out} = t
      ptab.put(q, i, ln, out, pline(i, ln, Two{txt, nl}))

# SeqBasis.tabulate 1000 (0, count) (fn i => tryParse (base + i))
@unsafe
def ptab.body(+ln: LN, +lo: U32, +hi: U32, t: T3) -> T3:
  ptab(U32.to_nat((hi - lo : U32)), lo, ln, t)

# computeDegrees, over Two{offsets (read), degrees}
@unsafe
def cd.nx(+q: Nat, +i: U32, +e: NM, +o: U32, d: Array<U32>, r: Array<U32> & U32) -> Two:
  (offs, +nx) = r
  cd(q, (i + 1 : U32), e, Two{offs, d[i] <- (nx - o : U32)})

@unsafe
def cd.o(+q: Nat, +i: U32, +e: NM, d: Array<U32>, r: Array<U32> & U32) -> Two:
  match e:
    case NM{+n, +m}:
      (offs, +o) = r
      cd.last(((i + 1 : U32) < n : U32), q, i, e, o, d, offs)

@unsafe
def cd.last(inner: Bool, +q: Nat, +i: U32, +e: NM, +o: U32, d: Array<U32>, offs: Array<U32>) -> Two:
  match inner:
    case True{}:
      cd.nx(q, i, e, o, d, offs[(i + 1 : U32)])
    case False{}:
      match e:
        case NM{+n, +m}:
          cd.nx(q, i, e, o, d, (offs, m))

@unsafe
def cd(+k: Nat, +i: U32, +e: NM, t: Two) -> Two:
  match k:
    case 0n:
      t
    case 1n+q:
      Two{offs, d} = t
      cd.o(q, i, e, d, offs[i])

# SeqBasis.tabulate 10000 (0, N) of the degrees
@unsafe
def cd.body(+e: NM, +lo: U32, +hi: U32, t: Two) -> Two:
  cd(U32.to_nat((hi - lo : U32)), lo, e, t)

@unsafe
def ck.fold(+k: Nat, +i: U32, +c: U32, a: Array<U32>) -> U32:
  match k:
    case 0n:
      c
    case 1n+q:
      ck.at(q, i, c, a[i])

@unsafe
def ck.at(+q: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> U32:
  (a, +x) = r
  ck.fold(q, (i + 1 : U32), (c + hash(i) * (x + 1) : U32), a)

# the check's sum of hash(i) * (a[i] + 1), block b of 10000
@unsafe
def ck.leaf(+n: U32, +b: U32, a: Array<U32>) -> U32:
  +lo = (b * 10000 : U32)
  ck.fold(U32.to_nat((U32.min((lo + 10000 : U32), n) - lo : U32)), lo, 0, a)

def add2(a: U32, b: U32) -> U32:
  (a + b : U32)

def blocks(+n: U32, +k: U32) -> U32:
  (1 + (n - 1) / k : U32)

def t3.out(t: T3) -> Array<U32>:
  T3{a, b, out} = t
  out

def two.snd(t: Two) -> Array<U32>:
  Two{a, b} = t
  b

@unsafe
def pg.show(+nv: U32, +ne: U32, degs: Array<U32>, nbrs: Array<U32>) -> String:
  "num vertices: " ++ U32.show(nv) ++ "\nnum edges: " ++ U32.show(ne) ++ "\ncheck " ++ U32.show((pred(~Array<U32>, ~U32, ~U32, ~a.split, ~ck.leaf, ~add2, nv, 0, blocks(nv, 10000), degs) + pred(~Array<U32>, ~U32, ~U32, ~a.split, ~ck.leaf, ~add2, ne, 0, blocks(ne, 10000), nbrs) : U32))

@unsafe
def pg.nb(+nv: U32, +ne: U32, +len: U32, +nnl: U32, txt: Array<U32>, nl: Array<U32>, offs: Array<U32>) -> String:
  pg.show(nv, ne, two.snd(pfor(~Two, ~NM, ~two.split, ~two.join, ~cd.body, NM{nv, ne}, 10000, 0, nv, Two{offs, Array.new(U32, depth(nv), 0)})), t3.out(pfor(~T3, ~LN, ~t3.split, ~t3.join, ~ptab.body, LN{len, nnl, (3 + nv : U32)}, 1000, 0, ne, T3{txt, nl, Array.new(U32, depth(ne), 0)})))

@unsafe
def pg.off(+nv: U32, +ne: U32, +len: U32, +nnl: U32, t: T3) -> String:
  T3{txt, nl, offs} = t
  pg.nb(nv, ne, len, nnl, txt, nl, offs)

@unsafe
def pg.ne(+nv: U32, +len: U32, +nnl: U32, r: Two & U32) -> String:
  (t, +ne) = r
  Two{txt, nl} = t
  pg.ok(((nnl + 1) >= (nv + ne + 3) : U32), nv, ne, len, nnl, txt, nl)

@unsafe
def pg.ok(ok: Bool, +nv: U32, +ne: U32, +len: U32, +nnl: U32, txt: Array<U32>, nl: Array<U32>) -> String:
  match ok:
    case True{}:
      pg.off(nv, ne, len, nnl, pfor(~T3, ~LN, ~t3.split, ~t3.join, ~ptab.body, LN{len, nnl, 3}, 1000, 0, nv, T3{txt, nl, Array.new(U32, depth(nv), 0)}))
    case False{}:
      "AdjacencyGraph: not enough offsets and/or edges to parse"

@unsafe
def pg.nv(+len: U32, +nnl: U32, r: Two & U32) -> String:
  (t, +nv) = r
  pg.ne(nv, len, nnl, pline(2, LN{len, nnl, 0}, t))

@unsafe
def hd.at(+q: Nat, +i: U32, ok: Bool, r: Array<U32> & U32) -> Array<U32> & Bool:
  (t, +c) = r
  hd(q, (i + 1 : U32), ok && U32.is_eq(c, hdr.c(i)), t)

# line 0 is "AdjacencyGraph"
@unsafe
def hd(+k: Nat, +i: U32, ok: Bool, t: Array<U32>) -> Array<U32> & Bool:
  match k:
    case 0n:
      (t, ok)
    case 1n+q:
      hd.at(q, i, ok, t[i])

@unsafe
def pg.hdr(+len: U32, +nnl: U32, nl: Array<U32>, r: Array<U32> & Bool) -> String:
  (txt, ok) = r
  pg.hdr2(ok, len, nnl, txt, nl)

@unsafe
def pg.hdr2(ok: Bool, +len: U32, +nnl: U32, txt: Array<U32>, nl: Array<U32>) -> String:
  match ok:
    case True{}:
      pg.nv(len, nnl, pline(1, LN{len, nnl, 0}, Two{txt, nl}))
    case False{}:
      "expected AdjacencyGraph header"

@unsafe
def pg.nl(+len: U32, r: FR<Array<U32>>) -> String:
  FR{txt, nl, +nnl} = r
  pg.hdr(len, nnl, nl, hd(14n, 0, (nnl >= 2 : U32), txt))

# AdjacencyGraph.parse chars: nlPos = SeqBasis.filter 10000 of the newlines;
# the header, n and m from lines 0 to 2; the offsets and neighbours
# tabulated (grain 1000) by parsing their lines; computeDegrees
@unsafe
def parse(r: Array<U32> & U32) -> String:
  (txt, +len) = r
  pg.nl(len, filter(~Array<U32>, ~U32, ~a.split, ~a.join, ~isnl, 0, 10000, len, txt))

# Driver
# ------

@unsafe
def report(+n: U32, r: G & U32) -> String:
  (g, +m) = r
  parse(text(n, m, g))

@unsafe
def run(+n: U32) -> String:
  report(n, graph(n, 10))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(1000000n, List.length(&1, String, args)))))
