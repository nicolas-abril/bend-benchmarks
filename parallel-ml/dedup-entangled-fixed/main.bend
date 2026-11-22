# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/dedup-entangled-fixed/NondetDedup.sml,
# with MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/SeqBasis.sml
# (tabulate, tabFilter, scan) and Util.sml (hash32); deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# dedup-entangled-fixed: dedup-entangled with the options made up front:
# deduplicates n keys, n = 20,000,000 times the number of command-line words,
# key i being hash(i) (Seq.tabulate Util.hash n, grain 5000), with a
# phase-concurrent hash table (Shun and Blelloch's ordered linear probing): a
# table of 4n slots, cleared in parallel (grain 10000); the keys are mapped to
# options (Seq.map SOME, grain 5000), and a parallel loop (grain 100) inserts
# them, each probing from hash(key) mod 4n: an equal key ends it, a greater
# one moves it to the next slot, a smaller one or an empty slot is replaced by
# compare-and-swap and the key it held is carried on (the swap retried at the
# same slot if it fails). The keys are then read out in table order with
# SeqBasis.tabFilter 10000. Prints the number of distinct keys and a checksum
# of them in order.
#
# In MaPLe the options are allocated by the parent before the inserts, so no
# task loads another's allocation (no entanglement); Bend has no such
# distinction: the table is an Array<U32> (0 for NONE, key + 1 for SOME key)
# shared by every lane through Base's @unsafe Array.fork, written only through
# Array.atomic.cas.

import Base

# Fork-join kit
# -------------

def depth(+n: U32) -> Nat:
  1n+U32.log2((n - 1 : U32))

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
def add32(+a: U32, +b: U32) -> U32:
  (a + b : U32)

# Shared arrays
# -------------

# two arrays: a read, b written (or swapped by CAS)
type P2 is Type:
  P2{a: Array<U32>, b: Array<U32>}

def p2.mk(x: Array<U32> & Array<U32>, y: Array<U32> & Array<U32>) -> P2 & P2:
  (x0, x1) = x
  (y0, y1) = y
  (P2{x0, y0}, P2{x1, y1})

def p2.split(s: P2) -> P2 & P2:
  P2{a, b} = s
  p2.mk(Array.fork(U32, a), Array.fork(U32, b))

def p2.join(l: P2, r: P2) -> P2:
  P2{a0, b0} = l
  P2{a1, b1} = r
  P2{Array.join(U32, a0, a1), Array.join(U32, b0, b1)}

# three arrays
type P3 is Type:
  P3{a: Array<U32>, b: Array<U32>, c: Array<U32>}

def p3.mk(x: Array<U32> & Array<U32>, y: Array<U32> & Array<U32>, z: Array<U32> & Array<U32>) -> P3 & P3:
  (x0, x1) = x
  (y0, y1) = y
  (z0, z1) = z
  (P3{x0, y0, z0}, P3{x1, y1, z1})

def p3.split(s: P3) -> P3 & P3:
  P3{a, b, c} = s
  p3.mk(Array.fork(U32, a), Array.fork(U32, b), Array.fork(U32, c))

def p3.join(l: P3, r: P3) -> P3:
  P3{a0, b0, c0} = l
  P3{a1, b1, c1} = r
  P3{Array.join(U32, a0, a1), Array.join(U32, b0, b1), Array.join(U32, c0, c1)}

# The input: Seq.tabulate Util.hash n
# -----------------------------------

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

# key i: hash(i), below 2^32 - 1 so that key + 1 fits a slot
def key(+i: U32) -> U32:
  (hash(i) % 4294967295 : U32)

def gen.loop(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      gen.loop(p, (i + 1 : U32), a[i] <- key(i))

def gen.body(+e: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  gen.loop(U32.to_nat((hi - lo : U32)), lo, a)

# Hashtbl.create: parfor 10000 (0, m) (fn i => t[i] := NONE)
# ----------------------------------------------------------

def clear.loop(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      clear.loop(p, (i + 1 : U32), a[i] <- 0)

def clear.body(+e: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  clear.loop(U32.to_nat((hi - lo : U32)), lo, a)

# Hashtbl.insert
# --------------

# nextIndex i in a table of m slots
def next(+i: U32, +m: U32) -> U32:
  Bool.pick(U32, U32.is_eq(i, (m - 1 : U32)), 0, (i + 1 : U32))

@unsafe
def probe.won(won: Bool, +m: U32, +i: U32, +x: U32, +y: U32, t: Array<U32>) -> Array<U32>:
  match won:
    case True{}:
      probe(m, next(i, m), y, t)
    case False{}:
      probe(m, i, x, t)

@unsafe
def probe.cas(+m: U32, +i: U32, +x: U32, +y: U32, r: Array<U32> & U32) -> Array<U32>:
  (t, +z) = r
  probe.won(U32.is_eq(z, y), m, i, x, y, t)

# cmp' (x, y): NONE (0) below every SOME, SOME keys in order (as key + 1)
@unsafe
def probe.cmp(c: Cmp, +m: U32, +i: U32, +x: U32, +y: U32, t: Array<U32>) -> Array<U32>:
  match c:
    case EQ{}:
      t
    case LT{}:
      probe(m, next(i, m), x, t)
    case GT{}:
      probe.cas(m, i, x, y, Array.atomic.cas(t, i, y, x))

@unsafe
def probe.y(+m: U32, +i: U32, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (t, +y) = r
  probe.cmp(U32.cmp(x, y), m, i, x, y, t)

@unsafe
def probe.at(none: Bool, +m: U32, +i: U32, +x: U32, t: Array<U32>) -> Array<U32>:
  match none:
    case True{}:
      t
    case False{}:
      probe.y(m, i, x, t[i])

# probe (i, x): x is an option, 0 for NONE
@unsafe
def probe(+m: U32, +i: U32, +x: U32, t: Array<U32>) -> Array<U32>:
  probe.at(U32.is_zero(x), m, i, x, t)

# insert xx: x = valOf xx, probe (hash' x, xx)
@unsafe
def insert(+m: U32, +xx: U32, t: Array<U32>) -> Array<U32>:
  probe(m, (hash((xx - 1 : U32)) % m : U32), xx, t)

# keys' = Seq.map SOME keys (SeqBasis.tabulate 5000)
@unsafe
def some.put(+k: Nat, +i: U32, b: Array<U32>, r: Array<U32> & U32) -> P2:
  (a, +x) = r
  some.loop(k, (i + 1 : U32), a, b[i] <- (x + 1 : U32))

@unsafe
def some.loop(+k: Nat, +i: U32, a: Array<U32>, b: Array<U32>) -> P2:
  match k:
    case 0n:
      P2{a, b}
    case 1n+p:
      some.put(p, i, b, a[i])

def some.body(+e: U32, +lo: U32, +hi: U32, s: P2) -> P2:
  P2{a, b} = s
  some.loop(U32.to_nat((hi - lo : U32)), lo, a, b)

def some.out(s: P2) -> Array<U32>:
  P2{a, b} = s
  b

@unsafe
def ins.key(+k: Nat, +i: U32, +m: U32, t: Array<U32>, r: Array<U32> & U32) -> P2:
  (keys, +x) = r
  ins.loop(k, (i + 1 : U32), m, keys, insert(m, x, t))

@unsafe
def ins.loop(+k: Nat, +i: U32, +m: U32, keys: Array<U32>, t: Array<U32>) -> P2:
  match k:
    case 0n:
      P2{keys, t}
    case 1n+p:
      ins.key(p, i, m, t, keys[i])

# keys' [lo, hi) into the table of m slots
def ins.body(+m: U32, +lo: U32, +hi: U32, s: P2) -> P2:
  P2{keys, t} = s
  ins.loop(U32.to_nat((hi - lo : U32)), lo, m, keys, t)

# Hashtbl.keys: SeqBasis.tabFilter 10000 (0, m) (fn i => t[i])
# ------------------------------------------------------------

# the table, tmp, and where block's next kept key goes
type TF is Type:
  TF{t: Array<U32>, tmp: Array<U32>, o: U32}

@unsafe
def tf.at(none: Bool, +c: Nat, +i: U32, +o: U32, +y: U32, t: Array<U32>, tmp: Array<U32>) -> TF:
  match none:
    case True{}:
      tf.loop(c, (i + 1 : U32), o, t, tmp)
    case False{}:
      tf.loop(c, (i + 1 : U32), (o + 1 : U32), t, tmp[o] <- (y - 1 : U32))

@unsafe
def tf.put(+c: Nat, +i: U32, +o: U32, tmp: Array<U32>, r: Array<U32> & U32) -> TF:
  (t, +y) = r
  tf.at(U32.is_zero(y), c, i, o, y, t, tmp)

# filterSeq: slots [i, i + c), SOME y written to tmp from o
@unsafe
def tf.loop(+c: Nat, +i: U32, +o: U32, t: Array<U32>, tmp: Array<U32>) -> TF:
  match c:
    case 0n:
      TF{t, tmp, o}
    case 1n+p:
      tf.put(p, i, o, tmp, t[i])

def tf.fin(+b: U32, +lo: U32, cnt: Array<U32>, f: TF) -> P3:
  TF{t, tmp, +o} = f
  P3{t, tmp, cnt[b] <- (o - lo : U32)}

# tabulate 1 over the blocks of 10000 of the m slots: block b filters its
# slots into tmp from b k and counts them (the state: t, tmp, counts)
@unsafe
def tf.body1(+m: U32, +b: U32, +hi: U32, s: P3) -> P3:
  P3{t, tmp, cnt} = s
  +lo = (b * 10000 : U32)
  tf.fin(b, lo, cnt, tf.loop(U32.to_nat((U32.min((lo + 10000 : U32), m) - lo : U32)), lo, lo, t, tmp))

def cnt.get(+e: U32, +i: U32, a: Array<U32>) -> Array<U32> & U32:
  a[i]

@unsafe
def cp.put(+k: Nat, +i: U32, +j: U32, res: Array<U32>, r: Array<U32> & U32) -> P2:
  (tmp, +x) = r
  cp.loop(k, (i + 1 : U32), (j + 1 : U32), tmp, res[j] <- x)

# tmp[i, i + k) to res from j
@unsafe
def cp.loop(+k: Nat, +i: U32, +j: U32, tmp: Array<U32>, res: Array<U32>) -> P2:
  match k:
    case 0n:
      P2{tmp, res}
    case 1n+p:
      cp.put(p, i, j, res, tmp[i])

def cp.fin(off: Array<U32>, s: P2) -> P3:
  P2{tmp, res} = s
  P3{tmp, off, res}

@unsafe
def cp.size(+k: Nat, +b: U32, +d: U32, tmp: Array<U32>, res: Array<U32>, r: Array<U32> & U32) -> P3:
  (off, +e) = r
  cp.blocks(k, (b + 1 : U32), cp.fin(off, cp.loop(U32.to_nat((e - d : U32)), (b * 10000 : U32), d, tmp, res)))

@unsafe
def cp.off(+k: Nat, +b: U32, tmp: Array<U32>, res: Array<U32>, r: Array<U32> & U32) -> P3:
  (off, +d) = r
  cp.size(k, b, d, tmp, res, off[(b + 1 : U32)])

# blocks [b, b + k): soff = b k, doff = off[b], size = off[b + 1] - doff
@unsafe
def cp.blocks(+k: Nat, +b: U32, s: P3) -> P3:
  match k:
    case 0n:
      s
    case 1n+p:
      P3{tmp, off, res} = s
      cp.off(p, b, tmp, res, off[b])

# parfor (n div outSize) over the blocks, each copying its kept keys out
@unsafe
def tf.body2(+e: U32, +lo: U32, +hi: U32, s: P3) -> P3:
  cp.blocks(U32.to_nat((hi - lo : U32)), lo, s)

def blocks(+m: U32) -> U32:
  (1 + (m - 1) / 10000 : U32)

type Keys is Type:
  Keys{t: Array<U32>, r: Array<U32>, n: U32}

def keys.out(t: Array<U32>, +tot: U32, s: P3) -> Keys:
  P3{tmp, off, res} = s
  Keys{t, res, tot}

@unsafe
def keys.tot(+m: U32, t: Array<U32>, tmp: Array<U32>, r: Array<U32> & U32) -> Keys:
  (off, +tot) = r
  keys.out(t, tot, pfor(~P3, ~U32, ~p3.split, ~p3.join, ~tf.body2, 0, U32.max((m / U32.max(tot, 1) : U32), 1), 0, blocks(m), P3{tmp, off, Array.new(U32, depth(U32.max(tot, 2)), 0)}))

@unsafe
def keys.scan(+m: U32, t: Array<U32>, tmp: Array<U32>, r: Array<U32> & Array<U32>) -> Keys:
  (cnt, off) = r
  keys.tot(m, t, tmp, off[blocks(m)])

@unsafe
def keys.cnt(+m: U32, s: P3) -> Keys:
  P3{t, tmp, cnt} = s
  keys.scan(m, t, tmp, scan(~Array<U32>, ~U32, ~a.split, ~a.join, ~add32, ~cnt.get, 0, 10000, 0, blocks(m), cnt))

# Hashtbl.keys of the table t of m slots
@unsafe
def keys(+m: U32, t: Array<U32>) -> Keys:
  keys.cnt(m, pfor(~P3, ~U32, ~p3.split, ~p3.join, ~tf.body1, m, 1, 0, blocks(m), P3{t, Array.new(U32, depth(m), 0), Array.new(U32, depth(blocks(m)), 0)}))

# dedup and the output
# --------------------

@unsafe
def check.go(+k: Nat, +i: U32, +h: U32, a: Array<U32>) -> U32:
  match k:
    case 0n:
      h
    case 1n+p:
      check.x(p, i, h, a[i])

@unsafe
def check.x(+k: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> U32:
  (a, +x) = r
  check.go(k, (i + 1 : U32), (h * 31 + x : U32), a)

@unsafe
def report(k: Keys) -> String:
  Keys{t, r, +n} = k
  "distinct " ++ U32.show(n) ++ "\ncheck " ++ U32.show(check.go(U32.to_nat(n), 0, 0, r))

def dedup.t(s: P2) -> Array<U32>:
  P2{keys, t} = s
  t

@unsafe
def dedup.ins(+n: U32, +m: U32, t: Array<U32>, ks: Array<U32>) -> Keys:
  keys(m, dedup.t(pfor(~P2, ~U32, ~p2.split, ~p2.join, ~ins.body, m, 100, 0, n, P2{some.out(pfor(~P2, ~U32, ~p2.split, ~p2.join, ~some.body, 0, 5000, 0, n, P2{ks, Array.new(U32, depth(n), 0)})), t})))

# dedup: the table of 4n slots, keys' = Seq.map SOME keys, the parallel
# inserts of keys', the table's keys
@unsafe
def dedup(+n: U32, ks: Array<U32>) -> Keys:
  +m = (4 * n : U32)
  dedup.ins(n, m, pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~clear.body, 0, 10000, 0, m, Array.new(U32, depth(m), 0)), ks)

@unsafe
def run(+n: U32) -> String:
  report(dedup(n, pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~gen.body, 0, 5000, 0, n, Array.new(U32, depth(n), 0))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(20000000n, List.length(&1, String, args)))))
