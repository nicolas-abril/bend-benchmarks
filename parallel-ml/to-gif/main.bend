# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/to-gif/
# main.sml, with mpllib's GIF.write (Palette.summarize, LZW.codeStream,
# LZW.packCodeStream, writeMany) and SeqBasis (tabulate, scan, filter,
# reduce); deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# to-gif: encodes a w x h image as a GIF, w = 2658 and h = 2372 times the
# number of command-line words (pano.ppm's width, four times its height); the
# image is ../seam-carve's generator, pixel k the low 24 bits of hash(k) as
# red, green and blue bytes.
# Palette.summarize picks 128 colours by sampling (sequential: each round
# keeps, of 20 sampled pixels, the farthest from the colours so far, looked up
# in a table of 8 x 8 x 8 buckets of lists); the buckets are compacted by a
# parallel scan (SeqBasis.scan 100), and every pixel is remapped to its
# nearest palette colour in the neighbouring buckets in parallel
# (SeqBasis.tabulate 100). LZW.codeStream compresses the indices sequentially
# (a code table of 4096 lists, cleared when full); packCodeStream finds the
# clear codes (SeqBasis.filter 2000), the code widths of each segment between
# clears in parallel (parfor 1), their total (a parallel reduce, grain 5000),
# packs the bits sequentially and cuts the bytes into 255-byte blocks in
# parallel (parfor 10). Prints the size and a hash of the bytes GIF.write
# writes.
#
# Arrays read or written by both sides of a fork are shared with Base's
# @unsafe Array.fork and Array.join; each side writes only its own slots.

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

def join2(l: Array<U32> & Array<U32>, r: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (la, lb) = l
  (ra, rb) = r
  (Array.join(U32, la, ra), Array.join(U32, lb, rb))

def snd(r: Array<U32> & Array<U32>) -> Array<U32>:
  (a, b) = r
  b

# Util.ceilDiv n k
def ceil_div(+n: U32, +k: U32) -> U32:
  (1 + (n - 1 : U32) / k : U32)

# The image
# ---------

def img.leaf(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      img.leaf(p, (i + 1 : U32), a[i] <- (hash(i) .&. 16777215 : U32))

@unsafe
def img(+lo: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  img.at(U32.is_le(k, 4000), lo, k, a)

@unsafe
def img.at(small: Bool, +lo: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      img.leaf(U32.to_nat(k), lo, a)
    case False{}:
      img.fork(lo, U32.shr(k), k, Array.fork(U32, a))

@unsafe
def img.fork(+lo: U32, +h: U32, +k: U32, f: Array<U32> & Array<U32>) -> Array<U32>:
  (a0, a1) = f
  x y = img(lo, h, a0) img((lo + h : U32), (k - h : U32), a1)
  Array.join(U32, x, y)

# Colours
# -------

def chan(+p: U32, +s: Nat) -> U32:
  (U32.shrn(p, s) .&. 255 : U32)

def sq1(+a: U32, +b: U32) -> U32:
  +d = wpick((a > b : U32), (a - b : U32), (b - a : U32))
  (d * d : U32)

# Color.sqDistance
def sqd(+p: U32, +q: U32) -> U32:
  ((sq1(chan(p, 0n), chan(q, 0n)) + sq1(chan(p, 8n), chan(q, 8n)) : U32) + sq1(chan(p, 16n), chan(q, 16n)) : U32)

# chanIdx: the top 3 bits of a channel
def cidx(+p: U32, +s: Nat) -> U32:
  (chan(p, s) >> 5n : U32)

# the bucket of colour c
def bucket(+c: U32) -> U32:
  ((64 * cidx(c, 0n) + 8 * cidx(c, 8n) : U32) + cidx(c, 16n) : U32)

# neighbour q (0 to 26) of channel index x: x + q - 1, or 8 (out) off [0, 8)
def nb1(+x: U32, +q: U32) -> U32:
  wpick(((x + q : U32) >= 1 : U32) && ((x + q : U32) <= 8 : U32), (x + q - 1 : U32), 8)

# the q-th bucket of colour c's neighbourhood (bounds r, then g, then b), or
# 512 when it is off the cube
def nbucket(+c: U32, +q: U32) -> U32:
  +r = nb1(cidx(c, 0n), (q / 9 : U32))
  +g = nb1(cidx(c, 8n), ((q / 3 : U32) % 3 : U32))
  +b = nb1(cidx(c, 16n), (q % 3 : U32))
  wpick(((r < 8 : U32) && (g < 8 : U32)) && (b < 8 : U32), ((64 * r + 8 * g : U32) + b : U32), 512)

# Palette.summarizeBySampling [] 128 sample
# -----------------------------------------

def lmin(xs: List<&2, U32>, +c: U32, +md: U32) -> U32:
  match xs:
    case Nil{}:
      md
    case +x <> t:
      lmin(t, c, U32.min(md, sqd(x, c)))

@unsafe
def md.put(+k: Nat, +q: U32, +c: U32, +md: U32, r: Array<List<&2, U32>> & List<&2, U32>) -> Array<List<&2, U32>> & U32:
  (t, xs) = r
  md.go(k, (q + 1 : U32), c, lmin(xs, c, md), t)

@unsafe
def md.at(out: Bool, +k: Nat, +q: U32, +b: U32, +c: U32, +md: U32, t: Array<List<&2, U32>>) -> Array<List<&2, U32>> & U32:
  match out:
    case True{}:
      md.go(k, (q + 1 : U32), c, md, t)
    case False{}:
      md.put(k, q, c, md, Array.get(List<&2, U32>, t, b))

# minDist color: the least squared distance to a colour of the 27 buckets
# around it (maxInt when none)
@unsafe
def md.go(+k: Nat, +q: U32, +c: U32, +md: U32, t: Array<List<&2, U32>>) -> Array<List<&2, U32>> & U32:
  match k:
    case 0n:
      (t, md)
    case 1n+p:
      +b = nbucket(c, q)
      md.at(U32.is_eq(b, 512), p, q, b, c, md, t)

type Best is Data:
  Best{c: U32, d: U32}

# chooseMax: the second unless the first is strictly farther
def cm.at(gt: Bool, a: Best, b: Best) -> Best:
  match gt:
    case True{}:
      a
    case False{}:
      b

def cm(a: Best, b: Best) -> Best:
  match a b:
    case Best{+c1, +d1} Best{+c2, +d2}:
      cm.at((d1 > d2 : U32), Best{c1, d1}, Best{c2, d2})

type Cnd is Type:
  Cnd{t: Array<List<&2, U32>>, img: Array<U32>, best: Best}

# Util.loop over the candidates i, i + 1, .. (k of them), with sample i =
# data[hash i mod n]; the first candidate starts the fold (chooseMax keeps it
# over the initial (black, ~1), whose distance is less than any)
@unsafe
def cand(+k: Nat, +i: U32, +n: U32, best: Best, t: Array<List<&2, U32>>, img: Array<U32>) -> Cnd:
  match k:
    case 0n:
      Cnd{t, img, best}
    case 1n+p:
      cand.s(p, i, n, best, t, img[(hash(i) % n : U32)])

@unsafe
def cand.s(+k: Nat, +i: U32, +n: U32, best: Best, t: Array<List<&2, U32>>, r: Array<U32> & U32) -> Cnd:
  (img, +c) = r
  cand.d2(k, i, n, c, best, img, md.go(27n, 0, c, 4294967295, t))

@unsafe
def cand.d2(+k: Nat, +i: U32, +n: U32, +c: U32, best: Best, img: Array<U32>, r: Array<List<&2, U32>> & U32) -> Cnd:
  (t, +d) = r
  cand(k, (i + 1 : U32), n, cm(best, Best{c, d}), t, img)

def ins.put(+c: U32, +b: U32, r: Array<List<&2, U32>> & List<&2, U32>) -> Array<List<&2, U32>>:
  (t, xs) = r
  Array.set(List<&2, U32>, t, b, c <> xs)

# insert color: on the front of its bucket's list
def insert(+c: U32, t: Array<List<&2, U32>>) -> Array<List<&2, U32>>:
  ins.put(c, bucket(c), Array.get(List<&2, U32>, t, bucket(c)))

type Pal is Type:
  Pal{t: Array<List<&2, U32>>, img: Array<U32>}

def best.c(b: Best) -> U32:
  match b:
    case Best{c, d}:
      c

@unsafe
def choose.best(+k: Nat, +i: U32, +n: U32, r: Cnd) -> Pal:
  Cnd{t, img, best} = r
  choose(k, (i + 20 : U32), n, insert(best.c(best), t), img)

@unsafe
def choose.first(+k: Nat, +i: U32, +n: U32, +c: U32, img: Array<U32>, r: Array<List<&2, U32>> & U32) -> Pal:
  (t, +d) = r
  choose.best(k, i, n, cand(19n, (i + 1 : U32), n, Best{c, d}, t, img))

@unsafe
def choose.s(+k: Nat, +i: U32, +n: U32, t: Array<List<&2, U32>>, r: Array<U32> & U32) -> Pal:
  (img, +c) = r
  choose.first(k, i, n, c, img, md.go(27n, 0, c, 4294967295, t))

# chooseColorsLoop i, k colours left to choose
@unsafe
def choose(+k: Nat, +i: U32, +n: U32, t: Array<List<&2, U32>>, img: Array<U32>) -> Pal:
  match k:
    case 0n:
      Pal{t, img}
    case 1n+p:
      choose.s(p, i, n, t, img[(hash(i) % n : U32)])

# Compaction: bucket sizes, their scan, the palette
# -------------------------------------------------

def llen(xs: List<&2, U32>, +k: U32) -> U32:
  match xs:
    case Nil{}:
      k
    case x <> t:
      llen(t, (k + 1 : U32))

@unsafe
def sizes.put(+k: Nat, +i: U32, s: Array<U32>, r: Array<List<&2, U32>> & List<&2, U32>) -> Array<List<&2, U32>> & Array<U32>:
  (t, xs) = r
  sizes(k, (i + 1 : U32), t, s[i] <- llen(xs, 0))

# Seq.map List.length buckets (sequential: 512 is below its grain)
@unsafe
def sizes(+k: Nat, +i: U32, t: Array<List<&2, U32>>, s: Array<U32>) -> Array<List<&2, U32>> & Array<U32>:
  match k:
    case 0n:
      (t, s)
    case 1n+p:
      sizes.put(p, i, s, Array.get(List<&2, U32>, t, i))

# foldl op+ c over a[lo, lo + k)
@unsafe
def sum.put(+k: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  sum(k, (i + 1 : U32), (c + x : U32), a)

def sum(+k: Nat, +i: U32, +c: U32, a: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (a, c)
    case 1n+p:
      sum.put(p, i, c, a[i])

# the block sums of a[0, n) in blocks of g: SeqBasis.tabulate 1 over blocks
@unsafe
def bsum.one(+b: U32, +n: U32, +g: U32, a: Array<U32>, s: Array<U32>) -> Array<U32> & Array<U32>:
  +lo = (b * g : U32)
  bsum.put(b, s, sum(U32.to_nat((U32.min((lo + g : U32), n) - lo : U32)), lo, 0, a))

def bsum.put(+b: U32, s: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (a, +x) = r
  (a, s[b] <- x)

@unsafe
def bsums(+lo: U32, +k: U32, +n: U32, +g: U32, a: Array<U32>, s: Array<U32>) -> Array<U32> & Array<U32>:
  bsums.at(U32.is_le(k, 1), lo, k, n, g, a, s)

@unsafe
def bsums.at(small: Bool, +lo: U32, +k: U32, +n: U32, +g: U32, a: Array<U32>, s: Array<U32>) -> Array<U32> & Array<U32>:
  match small:
    case True{}:
      bsums.one(U32.is_zero(k), lo, n, g, a, s)
    case False{}:
      bsums.fork(lo, U32.shr(k), k, n, g, Array.fork(U32, a), Array.fork(U32, s))

def bsums.one(none: Bool, +lo: U32, +n: U32, +g: U32, a: Array<U32>, s: Array<U32>) -> Array<U32> & Array<U32>:
  match none:
    case True{}:
      (a, s)
    case False{}:
      bsum.one(lo, n, g, a, s)

@unsafe
def bsums.fork(+lo: U32, +hf: U32, +k: U32, +n: U32, +g: U32, fa: Array<U32> & Array<U32>, fs: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (a0, a1) = fa
  (s0, s1) = fs
  x y = bsums(lo, hf, n, g, a0, s0) bsums((lo + hf : U32), (k - hf : U32), n, g, a1, s1)
  join2(x, y)

@unsafe
def ex.put(+k: Nat, +i: U32, +o: U32, +c: U32, out: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (a, +x) = r
  ex(k, (i + 1 : U32), o, (c + x : U32), a, out[(i + o : U32)] <- c)

# the exclusive running sums of a[i, i + k) from c, written at out[i + o]
def ex(+k: Nat, +i: U32, +o: U32, +c: U32, a: Array<U32>, out: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (a, out)
    case 1n+p:
      ex.put(p, i, o, c, out, a[i])

@unsafe
def ex.tot.put(+k: Nat, +i: U32, +c: U32, out: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (a, +x) = r
  ex.tot(k, (i + 1 : U32), (c + x : U32), a, out[i] <- c)

# the same from 0 at out[0], the total at out[k]: a sequential scan
def ex.tot(+k: Nat, +i: U32, +c: U32, a: Array<U32>, out: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (a, out[i] <- c)
    case 1n+p:
      ex.tot.put(p, i, c, out, a[i])

def scan.blk(+b: U32, +n: U32, +g: U32, a: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Array<U32> & (Array<U32> & Array<U32>):
  (pa, +c) = r
  +lo = (b * g : U32)
  (pa, ex(U32.to_nat((U32.min((lo + g : U32), n) - lo : U32)), lo, 0, c, a, out))

def three.join(l: Array<U32> & (Array<U32> & Array<U32>), r: Array<U32> & (Array<U32> & Array<U32>)) -> Array<U32> & (Array<U32> & Array<U32>):
  (a0, p0) = l
  (a1, p1) = r
  (Array.join(U32, a0, a1), join2(p0, p1))

# parfor 1 over the blocks: each writes its running sums from its partial
@unsafe
def scans(+lo: U32, +k: U32, +n: U32, +g: U32, p: Array<U32>, a: Array<U32>, out: Array<U32>) -> Array<U32> & (Array<U32> & Array<U32>):
  scans.at(U32.is_le(k, 1), lo, k, n, g, p, a, out)

@unsafe
def scans.at(small: Bool, +lo: U32, +k: U32, +n: U32, +g: U32, p: Array<U32>, a: Array<U32>, out: Array<U32>) -> Array<U32> & (Array<U32> & Array<U32>):
  match small:
    case True{}:
      scans.one(U32.is_zero(k), lo, n, g, p, a, out)
    case False{}:
      scans.fork(lo, U32.shr(k), k, n, g, Array.fork(U32, p), Array.fork(U32, a), Array.fork(U32, out))

def scans.one(none: Bool, +lo: U32, +n: U32, +g: U32, p: Array<U32>, a: Array<U32>, out: Array<U32>) -> Array<U32> & (Array<U32> & Array<U32>):
  match none:
    case True{}:
      (p, (a, out))
    case False{}:
      scan.blk(lo, n, g, a, out, p[lo])

@unsafe
def scans.fork(+lo: U32, +hf: U32, +k: U32, +n: U32, +g: U32, fp: Array<U32> & Array<U32>, fa: Array<U32> & Array<U32>, fo: Array<U32> & Array<U32>) -> Array<U32> & (Array<U32> & Array<U32>):
  (p0, p1) = fp
  (a0, a1) = fa
  (o0, o1) = fo
  x y = scans(lo, hf, n, g, p0, a0, o0) scans((lo + hf : U32), (k - hf : U32), n, g, p1, a1, o1)
  three.join(x, y)

def scan.tot(+n: U32, ao: Array<U32> & Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (a, out) = ao
  (p, +t) = r
  (a, out[n] <- t)

def scan.out(+n: U32, +m: U32, r: Array<U32> & (Array<U32> & Array<U32>)) -> Array<U32> & Array<U32>:
  (p, ao) = r
  scan.tot(n, ao, p[m])

@unsafe
def scan.p(+n: U32, +g: U32, +m: U32, a: Array<U32>, r: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (s, p) = r
  scan.out(n, m, scans(0, m, n, g, p, a, Array.new(U32, depth((n + 1 : U32)), 0)))

@unsafe
def scan.s(+n: U32, +g: U32, +m: U32, r: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (a, s) = r
  scan.p(n, g, m, a, ex.tot(U32.to_nat(m), 0, 0, s, Array.new(U32, depth((m + 1 : U32)), 0)))

# SeqBasis.scan g op+ 0 (0, n) (nth a), for n > g and at most g blocks (the
# scan of the block sums is then sequential): n + 1 sums, the total last
@unsafe
def scan(+n: U32, +g: U32, a: Array<U32>) -> Array<U32> & Array<U32>:
  +m = ceil_div(n, g)
  scan.s(n, g, m, bsums(0, m, n, g, a, Array.new(U32, depth(m), 0)))

def copy.list(xs: List<&2, U32>, +i: U32, pal: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      pal
    case +x <> t:
      copy.list(t, (i + 1 : U32), pal[i] <- x)

@unsafe
def pal.put(+k: Nat, +i: U32, o: Array<U32>, pal: Array<U32>, r: Array<List<&2, U32>> & List<&2, U32>) -> Pc:
  (t, xs) = r
  pal.off(k, i, t, xs, pal, o[i])

@unsafe
def pal.off(+k: Nat, +i: U32, t: Array<List<&2, U32>>, xs: List<&2, U32>, pal: Array<U32>, r: Array<U32> & U32) -> Pc:
  (o, +s) = r
  pals(k, (i + 1 : U32), t, o, copy.list(xs, s, pal))

type Pc is Type:
  Pc{t: Array<List<&2, U32>>, o: Array<U32>, pal: Array<U32>}

# Util.for (0, numBuckets): copyListIntoArray bucket i at its offset
@unsafe
def pals(+k: Nat, +i: U32, t: Array<List<&2, U32>>, o: Array<U32>, pal: Array<U32>) -> Pc:
  match k:
    case 0n:
      Pc{t, o, pal}
    case 1n+p:
      pal.put(p, i, o, pal, Array.get(List<&2, U32>, t, i))

# Remapping
# ---------

type Near is Data:
  Near{i: U32, d: U32}

# chooseMin: the first unless the second is strictly nearer
def cmin.at(le: Bool, a: Near, b: Near) -> Near:
  match le:
    case True{}:
      a
    case False{}:
      b

def cmin(a: Near, b: Near) -> Near:
  match a b:
    case Near{+i1, +d1} Near{+i2, +d2}:
      cmin.at((d1 <= d2 : U32), Near{i1, d1}, Near{i2, d2})

type Rm is Type:
  Rm{o: Array<U32>, pal: Array<U32>}

@unsafe
def rm.c(+k: Nat, +i: U32, +c: U32, best: Near, o: Array<U32>, r: Array<U32> & U32) -> Rm & Near:
  (pal, +x) = r
  rm.in(k, (i + 1 : U32), c, cmin(best, Near{i, sqd(c, x)}), o, pal)

# Util.loop (bStart, bEnd) over the palette colours of one bucket
def rm.in(+k: Nat, +i: U32, +c: U32, best: Near, o: Array<U32>, pal: Array<U32>) -> Rm & Near:
  match k:
    case 0n:
      (Rm{o, pal}, best)
    case 1n+p:
      rm.c(p, i, c, best, o, pal[i])

def rm.e(+s: U32, +q: U32, +c: U32, best: Near, pal: Array<U32>, r: Array<U32> & U32) -> Rm & Near:
  (o, +e) = r
  rm.in(U32.to_nat((e - s : U32)), s, c, best, o, pal)

def rm.s(+b: U32, +q: U32, +c: U32, best: Near, pal: Array<U32>, r: Array<U32> & U32) -> Rm & Near:
  (o, +s) = r
  rm.e(s, q, c, best, pal, o[(b + 1 : U32)])

@unsafe
def rm.next(+k: Nat, +q: U32, +c: U32, r: Rm & Near) -> Rm & Near:
  (s, best) = r
  rm.go(k, (q + 1 : U32), c, best, s)

@unsafe
def rm.at(out: Bool, +k: Nat, +q: U32, +b: U32, +c: U32, best: Near, s: Rm) -> Rm & Near:
  match out:
    case True{}:
      rm.go(k, (q + 1 : U32), c, best, s)
    case False{}:
      Rm{o, pal} = s
      rm.next(k, q, c, rm.s(b, q, c, best, pal, o[b]))

# remapOne color, over the 27 buckets around it
def rm.go(+k: Nat, +q: U32, +c: U32, best: Near, s: Rm) -> Rm & Near:
  match k:
    case 0n:
      (s, best)
    case 1n+p:
      +b = nbucket(c, q)
      rm.at(U32.is_eq(b, 512), p, q, b, c, best, s)

def rm.idx(r: Rm & Near) -> Rm & U32:
  (s, best) = r
  match best:
    case Near{+i, d}:
      (s, wpick(U32.is_eq(i, 4294967295), 0, i))

type Rmx is Type:
  Rmx{s: Rm, img: Array<U32>, idx: Array<U32>}

@unsafe
def rx.put(+k: Nat, +i: U32, img: Array<U32>, idx: Array<U32>, r: Rm & U32) -> Rmx:
  (s, +x) = r
  rx.leaf(k, (i + 1 : U32), Rmx{s, img, idx[i] <- x})

def rx.px(+k: Nat, +i: U32, s: Rm, idx: Array<U32>, r: Array<U32> & U32) -> Rmx:
  (img, +c) = r
  rx.put(k, i, img, idx, rm.idx(rm.go(27n, 0, c, Near{4294967295, 4294967295}, s)))

def rx.leaf(+k: Nat, +i: U32, x: Rmx) -> Rmx:
  match k:
    case 0n:
      x
    case 1n+p:
      Rmx{s, img, idx} = x
      rx.px(p, i, s, idx, img[i])

def rmx.split(fo: Array<U32> & Array<U32>, fp: Array<U32> & Array<U32>, fi: Array<U32> & Array<U32>, fx: Array<U32> & Array<U32>) -> Rmx & Rmx:
  (o0, o1) = fo
  (p0, p1) = fp
  (i0, i1) = fi
  (x0, x1) = fx
  (Rmx{Rm{o0, p0}, i0, x0}, Rmx{Rm{o1, p1}, i1, x1})

def rmx.fork(x: Rmx) -> Rmx & Rmx:
  Rmx{s, img, idx} = x
  Rm{o, pal} = s
  rmx.split(Array.fork(U32, o), Array.fork(U32, pal), Array.fork(U32, img), Array.fork(U32, idx))

def rmx.join(a: Rmx, b: Rmx) -> Rmx:
  Rmx{Rm{o0, p0}, i0, x0} = a
  Rmx{Rm{o1, p1}, i1, x1} = b
  Rmx{Rm{Array.join(U32, o0, o1), Array.join(U32, p0, p1)}, Array.join(U32, i0, i1), Array.join(U32, x0, x1)}

# remap: SeqBasis.tabulate 100 (lo, lo + k) (remapOne o Seq.nth data)
@unsafe
def remap(+lo: U32, +k: U32, x: Rmx) -> Rmx:
  remap.at(U32.is_le(k, 100), lo, k, x)

@unsafe
def remap.at(small: Bool, +lo: U32, +k: U32, x: Rmx) -> Rmx:
  match small:
    case True{}:
      rx.leaf(U32.to_nat(k), lo, x)
    case False{}:
      remap.fork(lo, U32.shr(k), k, rmx.fork(x))

@unsafe
def remap.fork(+lo: U32, +hf: U32, +k: U32, f: Rmx & Rmx) -> Rmx:
  (x0, x1) = f
  a b = remap(lo, hf, x0) remap((lo + hf : U32), (k - hf : U32), x1)
  rmx.join(a, b)

# LZW.codeStream
# --------------

type Ent is Data:
  Ent{idx: U32, code: U32}

type Tbl is Type:
  Tbl{t: Array<List<&2, Ent>>, next: U32}

# CodeTable.clear: every list emptied
def clear.go(+k: Nat, +i: U32, t: Array<List<&2, Ent>>) -> Array<List<&2, Ent>>:
  match k:
    case 0n:
      t
    case 1n+p:
      clear.go(p, (i + 1 : U32), Array.set(List<&2, Ent>, t, i, Nil{}))

@unsafe
def find(xs: List<&2, Ent>, +x: U32) -> U32:
  match xs:
    case Nil{}:
      4294967295
    case Ent{+i, +c} <> t:
      find.at(U32.is_eq(i, x), c, t, x)

def find.at(hit: Bool, +c: U32, t: List<&2, Ent>, +x: U32) -> U32:
  match hit:
    case True{}:
      c
    case False{}:
      find(t, x)

type Cs is Type:
  Cs{tbl: Tbl, idx: Array<U32>, codes: Array<U32>}

def push(+x: U32, +k: U32, codes: Array<U32>) -> Array<U32>:
  codes[k] <- x

@unsafe
def cs.full(full: Bool, +k: Nat, +i: U32, +nc: U32, +cur: U32, +x: U32, idx: Array<U32>, codes: Array<U32>, t: Array<List<&2, Ent>>, xs: List<&2, Ent>, +next: U32) -> Out:
  match full:
    case False{}:
      cs.loop(k, (i + 1 : U32), (nc + 1 : U32), x, Cs{Tbl{Array.set(List<&2, Ent>, t, cur, Ent{x, next} <> xs), (next + 1 : U32)}, idx, push(cur, nc, codes)})
    case True{}:
      cs.loop(k, (i + 1 : U32), (nc + 2 : U32), x, Cs{Tbl{clear.go(4096n, 0, Array.set(List<&2, Ent>, t, cur, xs)), 130}, idx, push(128, (nc + 1 : U32), push(cur, nc, codes))})

@unsafe
def cs.look(+found: U32, +k: Nat, +i: U32, +nc: U32, +cur: U32, +x: U32, idx: Array<U32>, codes: Array<U32>, t: Array<List<&2, Ent>>, xs: List<&2, Ent>, +next: U32) -> Out:
  cs.look.at(U32.is_eq(found, 4294967295), found, k, i, nc, cur, x, idx, codes, t, xs, next)

@unsafe
def cs.look.at(none: Bool, +found: U32, +k: Nat, +i: U32, +nc: U32, +cur: U32, +x: U32, idx: Array<U32>, codes: Array<U32>, t: Array<List<&2, Ent>>, xs: List<&2, Ent>, +next: U32) -> Out:
  match none:
    case False{}:
      cs.loop(k, (i + 1 : U32), nc, found, Cs{Tbl{Array.set(List<&2, Ent>, t, cur, xs), next}, idx, codes})
    case True{}:
      cs.full(U32.is_eq(next, 4095), k, i, nc, cur, x, idx, codes, t, xs, next)

@unsafe
def cs.x(+k: Nat, +i: U32, +nc: U32, +cur: U32, tbl: Tbl, codes: Array<U32>, r: Array<U32> & U32) -> Out:
  Tbl{t, +next} = tbl
  (idx, +x) = r
  cs.lst(k, i, nc, cur, x, idx, codes, next, Array.get(List<&2, Ent>, t, cur))

@unsafe
def cs.lst(+k: Nat, +i: U32, +nc: U32, +cur: U32, +x: U32, idx: Array<U32>, codes: Array<U32>, +next: U32, r: Array<List<&2, Ent>> & List<&2, Ent>) -> Out:
  (t, +xs) = r
  cs.look(find(xs, x), k, i, nc, cur, x, idx, codes, t, xs, next)

type Out is Type:
  Out{idx: Array<U32>, codes: Array<U32>, n: U32}

# loop stream currentCode i (k pixels left); nc codes so far
@unsafe
def cs.loop(+k: Nat, +i: U32, +nc: U32, +cur: U32, s: Cs) -> Out:
  match k:
    case 0n:
      Cs{tbl, idx, codes} = s
      Out{idx, push(129, (nc + 1 : U32), push(cur, nc, codes)), (nc + 2 : U32)}
    case 1n+p:
      Cs{tbl, idx, codes} = s
      cs.x(p, i, nc, cur, tbl, codes, idx[i])

@unsafe
def code_stream.first(+n: U32, codes: Array<U32>, r: Array<U32> & U32) -> Out:
  (idx, +c0) = r
  cs.loop(U32.to_nat((n - 1 : U32)), 1, 1, c0, Cs{Tbl{Array.new(List<&2, Ent>, 12n, Nil{}), 130}, idx, push(128, 0, codes)})

@unsafe
def code_stream(+n: U32, idx: Array<U32>) -> Out:
  code_stream.first(n, Array.new(U32, depth((2 * n + 8 : U32)), 0), idx[0])

# LZW.packCodeStream
# ------------------

# count (lo, lo + k): the clear codes of a block
@unsafe
def cnt.put(+k: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  cnt(k, (i + 1 : U32), (c + Bool.to_u32(U32.is_eq(x, 128)) : U32), a)

def cnt(+k: Nat, +i: U32, +c: U32, a: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (a, c)
    case 1n+p:
      cnt.put(p, i, c, a[i])

def cnt.one(+b: U32, +n: U32, a: Array<U32>, s: Array<U32>) -> Array<U32> & Array<U32>:
  +lo = (b * 2000 : U32)
  bsum.put(b, s, cnt(U32.to_nat((U32.min((lo + 2000 : U32), n) - lo : U32)), lo, 0, a))

@unsafe
def cnts(+lo: U32, +k: U32, +n: U32, a: Array<U32>, s: Array<U32>) -> Array<U32> & Array<U32>:
  cnts.at(U32.is_le(k, 1), lo, k, n, a, s)

@unsafe
def cnts.at(small: Bool, +lo: U32, +k: U32, +n: U32, a: Array<U32>, s: Array<U32>) -> Array<U32> & Array<U32>:
  match small:
    case True{}:
      cnts.one(U32.is_zero(k), lo, n, a, s)
    case False{}:
      cnts.fork(lo, U32.shr(k), k, n, Array.fork(U32, a), Array.fork(U32, s))

def cnts.one(none: Bool, +lo: U32, +n: U32, a: Array<U32>, s: Array<U32>) -> Array<U32> & Array<U32>:
  match none:
    case True{}:
      (a, s)
    case False{}:
      cnt.one(lo, n, a, s)

@unsafe
def cnts.fork(+lo: U32, +hf: U32, +k: U32, +n: U32, fa: Array<U32> & Array<U32>, fs: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (a0, a1) = fa
  (s0, s1) = fs
  x y = cnts(lo, hf, n, a0, s0) cnts((lo + hf : U32), (k - hf : U32), n, a1, s1)
  join2(x, y)

def fs.w(hit: Bool, +i: U32, +c: U32, out: Array<U32>) -> Array<U32>:
  match hit:
    case True{}:
      out[c] <- i
    case False{}:
      out

@unsafe
def fs.blk(+b: U32, +n: U32, a: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Array<U32> & (Array<U32> & Array<U32>):
  (o, +c) = r
  +lo = (b * 2000 : U32)
  (o, fs.go2(U32.to_nat((U32.min((lo + 2000 : U32), n) - lo : U32)), lo, c, a, out))

# filterSeq (i, i + k) c: the indices of the clear codes, from slot c
@unsafe
def fs.put2(+k: Nat, +i: U32, +c: U32, out: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (a, +x) = r
  fs.go2(k, (i + 1 : U32), (c + Bool.to_u32(U32.is_eq(x, 128)) : U32), a, fs.w(U32.is_eq(x, 128), i, c, out))

def fs.go2(+k: Nat, +i: U32, +c: U32, a: Array<U32>, out: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (a, out)
    case 1n+p:
      fs.put2(p, i, c, out, a[i])

# parfor 1 over the blocks: filterSeq from each block's offset
@unsafe
def fss(+lo: U32, +k: U32, +n: U32, o: Array<U32>, a: Array<U32>, out: Array<U32>) -> Array<U32> & (Array<U32> & Array<U32>):
  fss.at(U32.is_le(k, 1), lo, k, n, o, a, out)

@unsafe
def fss.at(small: Bool, +lo: U32, +k: U32, +n: U32, o: Array<U32>, a: Array<U32>, out: Array<U32>) -> Array<U32> & (Array<U32> & Array<U32>):
  match small:
    case True{}:
      fss.one(U32.is_zero(k), lo, n, o, a, out)
    case False{}:
      fss.fork(lo, U32.shr(k), k, n, Array.fork(U32, o), Array.fork(U32, a), Array.fork(U32, out))

def fss.one(none: Bool, +lo: U32, +n: U32, o: Array<U32>, a: Array<U32>, out: Array<U32>) -> Array<U32> & (Array<U32> & Array<U32>):
  match none:
    case True{}:
      (o, (a, out))
    case False{}:
      fs.blk(lo, n, a, out, o[lo])

@unsafe
def fss.fork(+lo: U32, +hf: U32, +k: U32, +n: U32, fo: Array<U32> & Array<U32>, fa: Array<U32> & Array<U32>, fx: Array<U32> & Array<U32>) -> Array<U32> & (Array<U32> & Array<U32>):
  (o0, o1) = fo
  (a0, a1) = fa
  (x0, x1) = fx
  x y = fss(lo, hf, n, o0, a0, x0) fss((lo + hf : U32), (k - hf : U32), n, o1, a1, x1)
  three.join(x, y)

type Fl is Type:
  Fl{codes: Array<U32>, clears: Array<U32>, n: U32}

@unsafe
def filter.tot(+n: U32, +m: U32, a: Array<U32>, r: Array<U32> & U32) -> Fl:
  (o, +tot) = r
  filter.done(n, tot, fss(0, m, n, o, a, Array.new(U32, depth(tot), 0)))

def filter.done(+n: U32, +tot: U32, r: Array<U32> & (Array<U32> & Array<U32>)) -> Fl:
  (o, ac) = r
  (a, c) = ac
  Fl{a, c, tot}

@unsafe
def filter.s(+n: U32, +m: U32, r: Array<U32> & Array<U32>) -> Fl:
  (a, s) = r
  filter.o(n, m, a, ex.tot(U32.to_nat(m), 0, 0, s, Array.new(U32, depth((m + 1 : U32)), 0)))

def filter.o(+n: U32, +m: U32, a: Array<U32>, r: Array<U32> & Array<U32>) -> Fl:
  (s, o) = r
  filter.tot(n, m, a, o[m])

# clears = SeqBasis.filter 2000 (0, n) id (code i = clear); the scan of the
# block counts is sequential (at most 2000 blocks)
@unsafe
def filter(+n: U32, a: Array<U32>) -> Fl:
  +m = ceil_div(n, 2000)
  filter.s(n, m, cnts(0, m, n, a, Array.new(U32, depth(m), 0)))

# the widths of codes [k, j), the table cleared at i
def wd(+m: Nat, +k: U32, +i: U32, +cw: U32, +cp: U32, w: Array<U32>) -> Array<U32>:
  match m:
    case 0n:
      w
    case 1n+p:
      +grow = U32.is_eq((k + 1 - i + 129 : U32), cp)
      wd(p, (k + 1 : U32), i, (cw + Bool.to_u32(grow) : U32), wpick(grow, (cp * 2 : U32), cp), w[k] <- cw)

def wd.j(+i: U32, w: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (cl, +j) = r
  (cl, wd(U32.to_nat((j - i : U32)), i, i, 8, 256, w))

@unsafe
def wd.i(+c: U32, +nclr: U32, +n: U32, w: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (cl, +ci) = r
  wd.last(U32.is_eq(c, (nclr - 1 : U32)), (ci + 1 : U32), c, n, w, cl)

@unsafe
def wd.last(last: Bool, +i: U32, +c: U32, +n: U32, w: Array<U32>, cl: Array<U32>) -> Array<U32> & Array<U32>:
  match last:
    case True{}:
      (cl, wd(U32.to_nat((n - i : U32)), i, i, 8, 256, w))
    case False{}:
      wd.next(i, w, cl[(c + 1 : U32)])

def wd.next(+i: U32, w: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (cl, +j) = r
  (cl, wd(U32.to_nat((j + 1 - i : U32)), i, i, 8, 256, w))

# ForkJoin.parfor 1 (0, numClears): the widths of each segment
@unsafe
def wds(+lo: U32, +k: U32, +nclr: U32, +n: U32, cl: Array<U32>, w: Array<U32>) -> Array<U32> & Array<U32>:
  wds.at(U32.is_le(k, 1), lo, k, nclr, n, cl, w)

@unsafe
def wds.at(small: Bool, +lo: U32, +k: U32, +nclr: U32, +n: U32, cl: Array<U32>, w: Array<U32>) -> Array<U32> & Array<U32>:
  match small:
    case True{}:
      wds.one(U32.is_zero(k), lo, nclr, n, cl, w)
    case False{}:
      wds.fork(lo, U32.shr(k), k, nclr, n, Array.fork(U32, cl), Array.fork(U32, w))

def wds.one(none: Bool, +lo: U32, +nclr: U32, +n: U32, cl: Array<U32>, w: Array<U32>) -> Array<U32> & Array<U32>:
  match none:
    case True{}:
      (cl, w)
    case False{}:
      wd.i(lo, nclr, n, w, cl[lo])

@unsafe
def wds.fork(+lo: U32, +hf: U32, +k: U32, +nclr: U32, +n: U32, fc: Array<U32> & Array<U32>, fw: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (c0, c1) = fc
  (w0, w1) = fw
  x y = wds(lo, hf, nclr, n, c0, w0) wds((lo + hf : U32), (k - hf : U32), nclr, n, c1, w1)
  join2(x, y)

def red.add(a: Array<U32> & U32, b: Array<U32> & U32) -> Array<U32> & U32:
  (a0, +x) = a
  (a1, +y) = b
  (Array.join(U32, a0, a1), (x + y : U32))

def red.one(+b: U32, +n: U32, a: Array<U32>) -> Array<U32> & U32:
  +lo = (b * 5000 : U32)
  sum(U32.to_nat((U32.min((lo + 5000 : U32), n) - lo : U32)), lo, 0, a)

# Seq.reduce op+ 0: SeqBasis.reduce 5000, blocks b0 .. b1 - 1
@unsafe
def red(+b0: U32, +b1: U32, +n: U32, a: Array<U32>) -> Array<U32> & U32:
  red.at(U32.is_eq((b1 - b0 : U32), 1), b0, b1, n, a)

@unsafe
def red.at(one: Bool, +b0: U32, +b1: U32, +n: U32, a: Array<U32>) -> Array<U32> & U32:
  match one:
    case True{}:
      red.one(b0, n, a)
    case False{}:
      red.fork(b0, (b0 + U32.shr((b1 - b0 : U32)) : U32), b1, n, Array.fork(U32, a))

@unsafe
def red.fork(+b0: U32, +mid: U32, +b1: U32, +n: U32, f: Array<U32> & Array<U32>) -> Array<U32> & U32:
  (a0, a1) = f
  x y = red(b0, mid, n, a0) red(mid, b1, n, a1)
  red.add(x, y)

# the bit packing: pack (oi, oj) (ci, cj) buffer used, sequential
type Pk is Type:
  Pk{codes: Array<U32>, w: Array<U32>, out: Array<U32>}

type Fls is Type:
  Fls{out: Array<U32>, oi: U32, buf: U32, used: U32}

@unsafe
def flush(+oi: U32, +buf: U32, +used: U32, out: Array<U32>) -> Fls:
  flush.at((used < 8 : U32), oi, buf, used, out)

@unsafe
def flush.at(done: Bool, +oi: U32, +buf: U32, +used: U32, out: Array<U32>) -> Fls:
  match done:
    case True{}:
      Fls{out, oi, buf, used}
    case False{}:
      flush.go(oi, buf, used, out[oi] <- (buf .&. 255 : U32))

@unsafe
def flush.go(+oi: U32, +buf: U32, +used: U32, out: Array<U32>) -> Fls:
  flush((oi + 1 : U32), (buf >> 8n : U32), (used - 8 : U32), out)

@unsafe
def pk.f(+k: Nat, +ci: U32, +psize: U32, codes: Array<U32>, w: Array<U32>, r: Fls) -> Pk:
  Fls{out, +oi, +buf, +used} = r
  pack(k, (ci + 1 : U32), oi, buf, used, psize, Pk{codes, w, out})

def pk.w(+k: Nat, +ci: U32, +oi: U32, +buf: U32, +used: U32, +psize: U32, +code: U32, codes: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Pk:
  (w, +wd) = r
  pk.f(k, ci, psize, codes, w, flush(oi, (buf .|. (code << U32.to_nat(used) : U32) : U32), (used + wd : U32), out))

def pk.c(+k: Nat, +ci: U32, +oi: U32, +buf: U32, +used: U32, +psize: U32, w: Array<U32>, out: Array<U32>, r: Array<U32> & U32) -> Pk:
  (codes, +code) = r
  pk.w(k, ci, oi, buf, used, psize, code, codes, out, w[ci])

@unsafe
def pack.end(+oi: U32, +buf: U32, +psize: U32, p: Pk) -> Pk:
  pack.end.at(U32.is_eq(oi, (psize - 1 : U32)), oi, buf, p)

def pack.end.at(last: Bool, +oi: U32, +buf: U32, p: Pk) -> Pk:
  match last:
    case True{}:
      Pk{codes, w, out} = p
      Pk{codes, w, out[oi] <- (buf .&. 255 : U32)}
    case False{}:
      p

# pack (oi, psize) (ci, n) buffer used: at the end, the partial byte, if a
# slot is left for it
@unsafe
def pack(+k: Nat, +ci: U32, +oi: U32, +buf: U32, +used: U32, +psize: U32, p: Pk) -> Pk:
  match k:
    case 0n:
      pack.end(oi, buf, psize, p)
    case 1n+q:
      Pk{codes, w, out} = p
      pk.c(q, ci, oi, buf, used, psize, w, out, codes[ci])

# the 255-byte blocks: output[256 i] = size, then the block's bytes
@unsafe
def blk.put(+k: Nat, +s: U32, +d: U32, out: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (pk, +x) = r
  blk.go(k, (s + 1 : U32), (d + 1 : U32), pk, out[d] <- x)

def blk.go(+k: Nat, +s: U32, +d: U32, pk: Array<U32>, out: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (pk, out)
    case 1n+p:
      blk.put(p, s, d, out, pk[s])

def blk(+i: U32, +nb: U32, +psize: U32, pk: Array<U32>, out: Array<U32>) -> Array<U32> & Array<U32>:
  +size = wpick((i < (nb - 1 : U32) : U32), 255, (psize - 255 * i : U32))
  blk.go(U32.to_nat(size), (255 * i : U32), (256 * i + 1 : U32), pk, out[(256 * i : U32)] <- size)

# ForkJoin.parfor 10 (lo, lo + k) over the blocks
@unsafe
def blks(+lo: U32, +k: U32, +nb: U32, +psize: U32, pk: Array<U32>, out: Array<U32>) -> Array<U32> & Array<U32>:
  blks.at(U32.is_le(k, 10), lo, k, nb, psize, pk, out)

@unsafe
def blks.at(small: Bool, +lo: U32, +k: U32, +nb: U32, +psize: U32, pk: Array<U32>, out: Array<U32>) -> Array<U32> & Array<U32>:
  match small:
    case True{}:
      blks.leaf(U32.to_nat(k), lo, nb, psize, pk, out)
    case False{}:
      blks.fork(lo, U32.shr(k), k, nb, psize, Array.fork(U32, pk), Array.fork(U32, out))

@unsafe
def blks.next(+k: Nat, +i: U32, +nb: U32, +psize: U32, r: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (pk, out) = r
  blks.leaf(k, (i + 1 : U32), nb, psize, pk, out)

@unsafe
def blks.leaf(+k: Nat, +i: U32, +nb: U32, +psize: U32, pk: Array<U32>, out: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (pk, out)
    case 1n+p:
      blks.next(p, i, nb, psize, blk(i, nb, psize, pk, out))

@unsafe
def blks.fork(+lo: U32, +hf: U32, +k: U32, +nb: U32, +psize: U32, fp: Array<U32> & Array<U32>, fo: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (p0, p1) = fp
  (o0, o1) = fo
  x y = blks(lo, hf, nb, psize, p0, o0) blks((lo + hf : U32), (k - hf : U32), nb, psize, p1, o1)
  join2(x, y)

type Gif is Type:
  Gif{bytes: Array<U32>, n: U32}

@unsafe
def pcs.out(+psize: U32, p: Pk) -> Gif:
  Pk{codes, w, pk} = p
  +nb = ceil_div(psize, 255)
  pcs.done((psize + nb : U32), blks(0, nb, nb, psize, pk, Array.new(U32, depth((psize + nb + 1 : U32)), 0)))

def pcs.done(+last: U32, r: Array<U32> & Array<U32>) -> Gif:
  (pk, out) = r
  Gif{out[last] <- 0, (last + 1 : U32)}

@unsafe
def pcs.tot(+n: U32, codes: Array<U32>, r: Array<U32> & U32) -> Gif:
  (w, +tot) = r
  +psize = ceil_div(tot, 8)
  pcs.out(psize, pcs.packed(psize, pack(U32.to_nat(n), 0, 0, 0, 0, psize, Pk{codes, w, Array.new(U32, depth(psize), 0)})))

def pcs.packed(+psize: U32, p: Pk) -> Pk:
  p

@unsafe
def pcs.w(+n: U32, codes: Array<U32>, r: Array<U32> & Array<U32>) -> Gif:
  (cl, w) = r
  pcs.tot(n, codes, red(0, ceil_div(n, 5000), n, w))

def widths0(+n: U32) -> Array<U32>:
  a = Array.new(U32, depth(n), 0)
  a[0] <- 8

@unsafe
def pcs.cl(+n: U32, f: Fl) -> Gif:
  Fl{codes, cl, +nclr} = f
  pcs.w(n, codes, wds(0, nclr, nclr, n, cl, widths0(n)))

# packCodeStream 128 codes
@unsafe
def pack_code_stream(o: Out) -> Gif:
  Out{idx, codes, +n} = o
  pcs.cl(n, filter(n, codes))

# The file
# --------

def str.hash(s: String, +c: U32) -> U32:
  match s:
    case SNil{}:
      c
    case SCon{Chr{x}, t}:
      str.hash(t, (c * 31 + x : U32))

def b8(+c: U32, +x: U32) -> U32:
  (c * 31 + (x .&. 255 : U32) : U32)

def w16l(+c: U32, +x: U32) -> U32:
  b8(b8(c, x), (x >> 8n : U32))

@unsafe
def rgb.put(+k: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> U32:
  (pal, +p) = r
  rgb(k, (i + 1 : U32), b8(b8(b8(c, chan(p, 0n)), chan(p, 8n)), chan(p, 16n)), pal)

@unsafe
def rgb(+k: Nat, +i: U32, +c: U32, pal: Array<U32>) -> U32:
  match k:
    case 0n:
      c
    case 1n+p:
      rgb.put(p, i, c, pal[i])

@unsafe
def bytes(+k: Nat, +i: U32, +c: U32, a: Array<U32>) -> U32:
  match k:
    case 0n:
      c
    case 1n+p:
      bytes.put(p, i, c, a[i])

def bytes.put(+k: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> U32:
  (a, +x) = r
  bytes(k, (i + 1 : U32), b8(c, x), a)

# the bytes writeMany writes for one image: header, screen descriptor, the
# global colour table, the image descriptor, the data, the trailer
@unsafe
def file(+w: U32, +h: U32, pal: Array<U32>, g: Gif) -> String:
  Gif{out, +n} = g
  +c0 = w16l(w16l(str.hash("GIF89a", 0), w), h)
  +c1 = rgb(128n, 0, b8(b8(b8(c0, 150), 0), 0), pal)
  +c2 = b8(w16l(w16l(w16l(w16l(b8(c1, 44), 0), 0), w), h), 0)
  +c3 = b8(bytes(U32.to_nat(n), 0, b8(c2, 7), out), 59)
  "gif " ++ U32.show((6 + 7 + 384 + 10 + 1 + n + 1 : U32)) ++ " bytes\ncheck " ++ U32.show(c3)

# GIF.write
# ---------

@unsafe
def write.rm(+w: U32, +h: U32, x: Rmx) -> String:
  Rmx{s, img, idx} = x
  Rm{o, pal} = s
  file(w, h, pal, pack_code_stream(code_stream((w * h : U32), idx)))

@unsafe
def write.pal(+w: U32, +h: U32, img: Array<U32>, p: Pc) -> String:
  Pc{t, o, pal} = p
  write.rm(w, h, remap(0, (w * h : U32), Rmx{Rm{o, pal}, img, Array.new(U32, depth((w * h : U32)), 0)}))

@unsafe
def write.off(+w: U32, +h: U32, t: Array<List<&2, U32>>, img: Array<U32>, r: Array<U32> & Array<U32>) -> String:
  (s, o) = r
  write.pal(w, h, img, pals(512n, 0, t, o, Array.new(U32, 7n, 0)))

@unsafe
def write.sizes(+w: U32, +h: U32, img: Array<U32>, r: Array<List<&2, U32>> & Array<U32>) -> String:
  (t, s) = r
  write.off(w, h, t, img, scan(512, 100, s))

@unsafe
def write.t(+w: U32, +h: U32, p: Pal) -> String:
  Pal{t, img} = p
  write.sizes(w, h, img, sizes(512n, 0, t, Array.new(U32, 9n, 0)))

# Palette.summarize [] 128 img, its remap, then writeMany
@unsafe
def write(+w: U32, +h: U32, img: Array<U32>) -> String:
  write.t(w, h, choose(128n, 0, (w * h : U32), Array.new(List<&2, U32>, 9n, Nil{}), img))

@unsafe
def run(+s: U32) -> String:
  +w = {2658 : U32}
  +h = (2372 * s : U32)
  write(w, h, img(0, (w * h : U32), Array.new(U32, depth((w * h : U32)), 0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(List.length(&1, String, args))))
