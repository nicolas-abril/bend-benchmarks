# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/wordcount/wordcount.c,
# its input generated in the program by bench/inputs.calx's words
# generator (its Zipf draw in fixed point); deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# wordcount: make calx's English-like text (50,000 made-up words drawn by
# Zipf's law, some capitalized, with punctuation, twelve words to a line)
# as bytes in an Array<U32>, one byte a slot, lowercase it in place, split
# it into runs of ASCII letters, count them in an open-addressing table on
# arrays as wordcount.c does (FNV-1a, keys pointing into the text, doubled
# at half full), and print the number of words, the number of distinct
# ones, and the 20 most common with their counts, ties by the word.
# 5,000,000 words (calx's size) times the length of IO.args.

import Base

# xorshift64*, as bench/inputs.calx's Rng
# -----------------------------------------

# a 64-bit word as two U32 halves
type W is Data:
  W{hi: U32, lo: U32}

# the high half of a 32 x 32 product, from 16-bit halves
def mulhi(+a: U32, +b: U32) -> U32:
  +a0 = (a .&. 65535 : U32)
  +a1 = (a >> 16n : U32)
  +b0 = (b .&. 65535 : U32)
  +b1 = (b >> 16n : U32)
  +p01 = (a0 * b1 : U32)
  +p10 = (a1 * b0 : U32)
  +mid = (((a0 * b0 : U32) >> 16n) + (p01 .&. 65535) + (p10 .&. 65535) : U32)
  (a1 * b1 + (p01 >> 16n) + (p10 >> 16n) + (mid >> 16n) : U32)

# the state's three xorshifts: s ^= s >> 12; s ^= s << 25; s ^= s >> 27
def step(s: W) -> W:
  W{+h0, +l0} = s
  +l1 = (l0 .^. ((l0 >> 12n) .|. (h0 << 20n)) : U32)
  +h1 = (h0 .^. (h0 >> 12n) : U32)
  +h2 = (h1 .^. ((h1 << 25n) .|. (l1 >> 7n)) : U32)
  +l2 = (l1 .^. (l1 << 25n) : U32)
  +l3 = (l2 .^. ((l2 >> 27n) .|. (h2 << 5n)) : U32)
  +h3 = (h2 .^. (h2 >> 27n) : U32)
  W{h3, l3}

# the output of state s: s * 0x2545F4914F6CDD1D, the low 64 bits
def out(s: W) -> W:
  W{+h, +l} = s
  W{(mulhi(l, 1332534557) + l * 625341585 + h * 1332534557 : U32),
    (l * 1332534557 : U32)}

# (o >> 11) % n, for n below 2^17: the 53-bit value's high 21 bits, then
# its low 32 in two 16-bit steps, through Nat
def below.of(+n: Nat, o: W) -> U32:
  W{+h, +l} = o
  +lo = ((l >> 11n) .|. (h << 21n) : U32)
  +r1 = Nat.mod(U32.to_nat((h >> 11n : U32)), n)
  +r2 = Nat.mod(Nat.add(Nat.mul(r1, 65536n), U32.to_nat((lo >> 16n : U32))), n)
  U32.from_nat(Nat.mod(Nat.add(Nat.mul(r2, 65536n),
    U32.to_nat((lo .&. 65535 : U32))), n))

# rng.below(n) for the state s that rng.next() stepped to
def below(+n: Nat, s: W) -> U32:
  below.of(n, out(s))

def letter(s: String, n: Nat) -> Char:
  match s n:
    case SNil{} _:
      Chr{32}
    case SCon{c, t} 0n:
      c
    case SCon{c, t} 1n+p:
      letter(t, p)

# The vocabulary as bytes: word v's letters at 16v + j, its length at v
# ---------------------------------------------------------------------

def NONE() -> U32:
  4294967295

type VS is Type:
  VS{s: W, vb: Array<U32>}

def lcode(+s1: W, +s2: W) -> U32:
  Char.to_u32(letter("etaoinshrdlucmfwypvbgkqjxz",
    U32.to_nat(U32.min(below(26n, s1), below(26n, s2)))))

def vlet(k: Nat, +at: U32, s: W, vb: Array<U32>) -> VS:
  match k:
    case 0n:
      VS{s, vb}
    case 1n+q:
      +s1 = step(s)
      +s2 = step(s1)
      vlet(q, (at + 1 : U32), s2, Array.set(U32, vb, at, lcode(s1, s2)))

type VG2 is Type:
  VG2{s: W, vb: Array<U32>, vl: Array<U32>}

def vword2.put(+v: U32, +len: U32, vl: Array<U32>, r: VS) -> VG2:
  VS{s, vb} = r
  VG2{s, vb, Array.set(U32, vl, v, len)}

def vocab2(n: Nat, +v: U32, g: VG2) -> VG2:
  match n:
    case 0n:
      g
    case 1n+q:
      VG2{+s, vb, vl} = g
      +s1 = step(s)
      +s2 = step(s1)
      +len = (2 + below(9n, s1) + below(4n, s2) : U32)
      vocab2(q, (v + 1 : U32),
        vword2.put(v, len, vl, vlet(U32.to_nat(len), (16 * v : U32), s2, vb)))

# Zipf's law in 43-bit fixed point: term r of the harmonic sum is 2^43 /
# (r + 1), rounded to nearest; cum[r] sums terms 0 .. r (calx: f64)

def two44() -> Nat:
  Nat.mul(Nat.mul(65536n, 65536n), 4096n)

def term(+r: Nat) -> Nat:
  Nat.div(Nat.add(Nat.div(two44(), 1n+r), 1n), 2n)

def total(n: Nat, +r: Nat, +tot: Nat) -> Nat:
  match n:
    case 0n:
      tot
    case 1n+p:
      total(p, 1n+r, Nat.add(tot, term(r)))

def cums(n: Nat, +r: Nat, +tot: Nat, a: Array<Nat>) -> Array<Nat>:
  match n:
    case 0n:
      a
    case 1n+p:
      +t = Nat.add(tot, term(r))
      cums(p, 1n+r, t, Array.set(Nat, a, U32.from_nat(r), t))

# The draw: x = floor(u * total / 2^53) for u = o >> 11, total's 16-bit
# digits t0, t1, t2; the product's digits are summed with their carries
def draw(+t0: Nat, +t1: Nat, +t2: Nat, o: W) -> Nat:
  W{+h, +l} = o
  +ul = ((l >> 11n) .|. (h << 21n) : U32)
  +uh = (h >> 11n : U32)
  +u0 = U32.to_nat((ul .&. 65535 : U32))
  +u1 = U32.to_nat((ul >> 16n : U32))
  +u2 = U32.to_nat((uh .&. 65535 : U32))
  +u3 = U32.to_nat((uh >> 16n : U32))
  +c0 = Nat.mul(u0, t0)
  +c1 = Nat.add(Nat.div(c0, 65536n), Nat.add(Nat.mul(u0, t1), Nat.mul(u1, t0)))
  +c2 = Nat.add(Nat.div(c1, 65536n),
    Nat.add(Nat.mul(u0, t2), Nat.add(Nat.mul(u1, t1), Nat.mul(u2, t0))))
  +c3 = Nat.add(Nat.div(c2, 65536n),
    Nat.add(Nat.mul(u1, t2), Nat.add(Nat.mul(u2, t1), Nat.mul(u3, t0))))
  +c4 = Nat.add(Nat.div(c3, 65536n), Nat.add(Nat.mul(u2, t2), Nat.mul(u3, t1)))
  +c5 = Nat.add(Nat.div(c4, 65536n), Nat.mul(u3, t2))
  Nat.add(Nat.mul(c5, 134217728n),
    Nat.add(Nat.mul(Nat.mod(c4, 65536n), 2048n), Nat.div(Nat.mod(c3, 65536n), 32n)))

# The binary search for the first rank whose cum is not below x: lo .. hi
type S is Type:
  S{cum: Array<Nat>, lo: U32, hi: U32, x: Nat}

def probe.fin(+lo: U32, +hi: U32, +mid: U32, +x: Nat, r: Array<Nat> & Nat) -> S:
  (a, +v) = r
  +go = (lo < hi : U32)
  +less = Nat.is_lt(v, x)
  S{a, Bool.pick(U32, go && less, (mid + 1 : U32), lo),
    Bool.pick(U32, go && Bool.not(less), mid, hi), x}

def probe(st: S) -> S:
  S{a, +lo, +hi, +x} = st
  +mid = ((lo + hi) / 2 : U32)
  probe.fin(lo, hi, mid, x, Array.get(Nat, a, mid))

# 17 halvings cover the 50,000 ranks; once lo = hi a probe changes nothing
def search(n: Nat, st: S) -> S:
  match n:
    case 0n:
      st
    case 1n+p:
      search(p, probe(st))

# The text as bytes, one per U32 slot
# ------------------------------------

type T is Type:
  T{vb: Array<U32>, tx: Array<U32>}

# k letters from vb (the next one read in r) into tx at p, the first minus up
def cp(k: Nat, +b: U32, +p: U32, +up: U32, tx: Array<U32>,
       r: Array<U32> & U32) -> T:
  match k:
    case 0n:
      (vb, c) = r
      T{vb, tx}
    case 1n+q:
      (vb, +c) = r
      cp(q, (b + 1 : U32), (p + 1 : U32), 0, Array.set(U32, tx, p, (c - up : U32)),
        Array.get(U32, vb, (b + 1 : U32)))

type Gen2 is Type:
  Gen2{s: W, i: U32, t0: Nat, t1: Nat, t2: Nat, vb: Array<U32>,
       vl: Array<U32>, cum: Array<Nat>, tx: Array<U32>, p: U32}

# after the letters: '.', ',' or "'s" (pu 0, 1, 2), then ' ' or '\n'
def wput.fin(+s3: W, +i: U32, +t0: Nat, +t1: Nat, +t2: Nat, vl: Array<U32>,
             cum: Array<Nat>, +p: U32, +len: U32, +pu: U32, r: T) -> Gen2:
  T{vb, tx} = r
  +np = Bool.pick(U32, (pu < 2 : U32), 1, Bool.pick(U32, U32.is_eq(pu, 2), 2, 0))
  +b1 = Bool.pick(U32, U32.is_eq(pu, 0), 46, Bool.pick(U32, U32.is_eq(pu, 1), 44, 39))
  +q = (p + len : U32)
  +sep = Bool.pick(U32, U32.is_eq((i % 12 : U32), 11), 10, 32)
  Gen2{s3, (i + 1 : U32), t0, t1, t2, vb, vl, cum,
    Array.set(U32, Array.set(U32, Array.set(U32, tx, q, b1), (q + 1 : U32), 115),
      (q + np : U32), sep),
    (q + np + 1 : U32)}

def wput.len(+s1: W, +i: U32, +t0: Nat, +t1: Nat, +t2: Nat, vb: Array<U32>,
             cum: Array<Nat>, tx: Array<U32>, +p: U32, +lo: U32,
             r: Array<U32> & U32) -> Gen2:
  (vl, +len) = r
  +s2 = step(s1)
  +s3 = step(s2)
  +up = Bool.pick(U32, U32.is_zero(below(10n, s2)), 32, 0)
  wput.fin(s3, i, t0, t1, t2, vl, cum, p, len, below(20n, s3),
    cp(U32.to_nat(len), (16 * lo : U32), p, up, tx,
      Array.get(U32, vb, (16 * lo : U32))))

def wfound(+s1: W, +i: U32, +t0: Nat, +t1: Nat, +t2: Nat, vb: Array<U32>,
           vl: Array<U32>, tx: Array<U32>, +p: U32, st: S) -> Gen2:
  S{cum, +lo, hi, x} = st
  wput.len(s1, i, t0, t1, t2, vb, cum, tx, p, lo, Array.get(U32, vl, lo))

def word2(g: Gen2) -> Gen2:
  Gen2{+s, +i, +t0, +t1, +t2, vb, vl, cum, tx, +p} = g
  +s1 = step(s)
  wfound(s1, i, t0, t1, t2, vb, vl, tx, p,
    search(17n, S{cum, 0, 49999, draw(t0, t1, t2, out(s1))}))

# the text grows by doubling, copied into an array twice as deep, when a
# word (at most 16 bytes) might not fit
def copy(c: Nat, +i: U32, dst: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  match c:
    case 0n:
      (src, x) = r
      dst
    case 1n+q:
      (src, +x) = r
      copy(q, (i + 1 : U32), Array.set(U32, dst, i, x), Array.get(U32, src, (i + 1 : U32)))

def room(full: Bool, +cap: U32, g: Gen2) -> Gen2:
  match full:
    case True{}:
      Gen2{s, i, t0, t1, t2, vb, vl, cum, tx, +p} = g
      Gen2{s, i, t0, t1, t2, vb, vl, cum,
        copy(U32.to_nat(p), 0, Array.new(U32, (U32.log2(cap) + 1n : Nat), 0),
          Array.get(U32, tx, 0)), p}
    case False{}:
      g

def gen2(n: Nat, +cap: U32, g: Gen2) -> Gen2:
  match n:
    case 0n:
      g
    case 1n+q:
      Gen2{s, i, t0, t1, t2, vb, vl, cum, tx, +p} = g
      +full = (p + 16 >= cap : U32)
      gen2(q, Bool.pick(U32, full, (2 * cap : U32), cap),
        word2(room(full, cap, Gen2{s, i, t0, t1, t2, vb, vl, cum, tx, p})))

# The count: lowercase in place, then runs of a-z hashed (FNV-1a's low 32
# bits) into an open-addressing table of (start + 1, length, count),
# doubled at half full, keys compared byte by byte in the text
# ---------------------------------------------------------------------

def lower(+c: U32) -> U32:
  Bool.pick(U32, (c >= 65 : U32) && (c <= 90 : U32), (c + 32 : U32), c)

def lw(f: Nat, +i: U32, r: Array<U32> & U32) -> Array<U32>:
  match f:
    case 0n:
      (tx, c) = r
      tx
    case 1n+q:
      (tx, +c) = r
      lw(q, (i + 1 : U32), Array.get(U32, Array.set(U32, tx, i, lower(c)), (i + 1 : U32)))

type TH is Type:
  TH{tx: Array<U32>, h: U32}

def fnvr(k: Nat, +h: U32, +i: U32, r: Array<U32> & U32) -> TH:
  match k:
    case 0n:
      (tx, c) = r
      TH{tx, h}
    case 1n+q:
      (tx, +c) = r
      fnvr(q, ((h .^. c) * 435 : U32), (i + 1 : U32), Array.get(U32, tx, (i + 1 : U32)))

def hash(tx: Array<U32>, +st: U32, +wl: U32) -> TH:
  fnvr(U32.to_nat(wl), 2216829733, st, Array.get(U32, tx, st))

type T2 is Type:
  T2{tx: Array<U32>, a: U32, b: U32}

def rd2.b(+a: U32, r: Array<U32> & U32) -> T2:
  (tx, +b) = r
  T2{tx, a, b}

def rd2.a(+j: U32, r: Array<U32> & U32) -> T2:
  (tx, +a) = r
  rd2.b(a, Array.get(U32, tx, j))

def rd2(tx: Array<U32>, +i: U32, +j: U32) -> T2:
  rd2.a(j, Array.get(U32, tx, i))

type TB is Type:
  TB{tx: Array<U32>, eq: Bool}

# whether the k bytes at i and j are equal (the pair at i, j read in r)
def req(k: Nat, eq: Bool, +i: U32, +j: U32, r: T2) -> TB:
  match k eq:
    case _ False{}:
      T2{tx, a, b} = r
      TB{tx, False{}}
    case 0n True{}:
      T2{tx, a, b} = r
      TB{tx, True{}}
    case 1n+q True{}:
      T2{tx, +a, +b} = r
      req(q, U32.is_eq(a, b), (i + 1 : U32), (j + 1 : U32),
        rd2(tx, (i + 1 : U32), (j + 1 : U32)))

type HM is Type:
  HM{ks: Array<U32>, ls: Array<U32>, cs: Array<U32>, cap: U32, len: U32}

type Pb is Type:
  PEmpty{tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, cs: Array<U32>, at: U32}
  PHit{tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, cs: Array<U32>, at: U32}
  PNext{tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, cs: Array<U32>, at: U32}

def look.h(eq: Bool, tx: Array<U32>, ks: Array<U32>, ls: Array<U32>,
           cs: Array<U32>, +at: U32) -> Pb:
  match eq:
    case True{}:
      PHit{tx, ks, ls, cs, at}
    case False{}:
      PNext{tx, ks, ls, cs, at}

def look.r(ks: Array<U32>, ls: Array<U32>, cs: Array<U32>, +at: U32, tb: TB) -> Pb:
  TB{tx, eq} = tb
  look.h(eq, tx, ks, ls, cs, at)

def look.q(same: Bool, tx: Array<U32>, ks: Array<U32>, ls: Array<U32>,
           cs: Array<U32>, +at: U32, +st: U32, +wl: U32, +k: U32) -> Pb:
  match same:
    case True{}:
      look.r(ks, ls, cs, at, req(U32.to_nat(wl), True{}, (k - 1 : U32), st,
        rd2(tx, (k - 1 : U32), st)))
    case False{}:
      PNext{tx, ks, ls, cs, at}

def look.l(tx: Array<U32>, ks: Array<U32>, cs: Array<U32>, +at: U32, +st: U32,
           +wl: U32, +k: U32, r: Array<U32> & U32) -> Pb:
  (ls, +l) = r
  look.q(U32.is_eq(l, wl), tx, ks, ls, cs, at, st, wl, k)

def look.e(e: Bool, tx: Array<U32>, ks: Array<U32>, ls: Array<U32>,
           cs: Array<U32>, +at: U32, +st: U32, +wl: U32, +k: U32) -> Pb:
  match e:
    case True{}:
      PEmpty{tx, ks, ls, cs, at}
    case False{}:
      look.l(tx, ks, cs, at, st, wl, k, Array.get(U32, ls, at))

def look.k(tx: Array<U32>, ls: Array<U32>, cs: Array<U32>, +at: U32, +st: U32,
           +wl: U32, r: Array<U32> & U32) -> Pb:
  (ks, +k) = r
  look.e(U32.is_zero(k), tx, ks, ls, cs, at, st, wl, k)

def look(tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, cs: Array<U32>,
         +at: U32, +st: U32, +wl: U32) -> Pb:
  look.k(tx, ls, cs, at, st, wl, Array.get(U32, ks, at))

def fuel(+cap: U32) -> Nat:
  (U32.to_nat(cap) + 1n : Nat)

def hprobe(f: Nat, p: Pb, +mask: U32, +st: U32, +wl: U32) -> Pb:
  match f p:
    case _ PEmpty{tx, ks, ls, cs, at}:
      PEmpty{tx, ks, ls, cs, at}
    case _ PHit{tx, ks, ls, cs, at}:
      PHit{tx, ks, ls, cs, at}
    case 0n PNext{tx, ks, ls, cs, at}:
      PNext{tx, ks, ls, cs, at}
    case 1n+g PNext{tx, ks, ls, cs, +at}:
      hprobe(g, look(tx, ks, ls, cs, ((at + 1) .&. mask : U32), st, wl), mask, st, wl)

# growing: every key moved to the first empty slot from its home
type EF is Type:
  EF{ks: Array<U32>, at: U32, e: Bool}

def ef.k(+at: U32, r: Array<U32> & U32) -> EF:
  (ks, +k) = r
  EF{ks, at, U32.is_zero(k)}

def ef(ks: Array<U32>, +at: U32) -> EF:
  ef.k(at, Array.get(U32, ks, at))

def efind(f: Nat, r: EF, +mask: U32) -> EF:
  match f r:
    case _ EF{ks, at, True{}}:
      EF{ks, at, True{}}
    case 0n EF{ks, at, e}:
      EF{ks, at, e}
    case 1n+g EF{ks, +at, False{}}:
      efind(g, ef(ks, ((at + 1) .&. mask : U32)), mask)

type XH is Type:
  XH{tx: Array<U32>, hm: HM}

type MV is Type:
  MV{tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, cs: Array<U32>, hm: HM}

def mv.put(+k: U32, +l: U32, +v: U32, tx: Array<U32>, ks: Array<U32>,
           ls: Array<U32>, cs: Array<U32>, +ncap: U32, +nlen: U32,
           nls: Array<U32>, ncs: Array<U32>, r: EF) -> MV:
  EF{nks, +at, e} = r
  MV{tx, ks, ls, cs, HM{Array.set(U32, nks, at, k), Array.set(U32, nls, at, l),
    Array.set(U32, ncs, at, v), ncap, nlen}}

def mv.h(+k: U32, +l: U32, +v: U32, ks: Array<U32>, ls: Array<U32>,
         cs: Array<U32>, hm: HM, th: TH) -> MV:
  HM{nks, nls, ncs, +ncap, +nlen} = hm
  TH{tx, +h} = th
  mv.put(k, l, v, tx, ks, ls, cs, ncap, nlen, nls, ncs,
    efind(fuel(ncap), ef(nks, (h .&. (ncap - 1) : U32)), (ncap - 1 : U32)))

def mv.c(+k: U32, +l: U32, tx: Array<U32>, ks: Array<U32>, ls: Array<U32>,
         hm: HM, r: Array<U32> & U32) -> MV:
  (cs, +v) = r
  mv.h(k, l, v, ks, ls, cs, hm, hash(tx, (k - 1 : U32), l))

def mv.l(+j: U32, +k: U32, tx: Array<U32>, ks: Array<U32>, cs: Array<U32>,
         hm: HM, r: Array<U32> & U32) -> MV:
  (ls, +l) = r
  mv.c(k, l, tx, ks, ls, hm, Array.get(U32, cs, j))

def mv.e(e: Bool, +j: U32, +k: U32, tx: Array<U32>, ks: Array<U32>,
         ls: Array<U32>, cs: Array<U32>, hm: HM) -> MV:
  match e:
    case True{}:
      MV{tx, ks, ls, cs, hm}
    case False{}:
      mv.l(j, k, tx, ks, cs, hm, Array.get(U32, ls, j))

def mv.k(+j: U32, tx: Array<U32>, ls: Array<U32>, cs: Array<U32>, hm: HM,
         r: Array<U32> & U32) -> MV:
  (ks, +k) = r
  mv.e(U32.is_zero(k), j, k, tx, ks, ls, cs, hm)

def mv.one(+j: U32, s: MV) -> MV:
  MV{tx, ks, ls, cs, hm} = s
  mv.k(j, tx, ls, cs, hm, Array.get(U32, ks, j))

def mv(c: Nat, +j: U32, s: MV) -> XH:
  match c:
    case 0n:
      MV{tx, ks, ls, cs, hm} = s
      XH{tx, hm}
    case 1n+q:
      mv(q, (j + 1 : U32), mv.one(j, s))

def grow(tx: Array<U32>, hm: HM) -> XH:
  HM{ks, ls, cs, +cap, +len} = hm
  +nc = (cap * 2 : U32)
  +d = U32.log2(nc)
  mv(U32.to_nat(cap), 0, MV{tx, ks, ls, cs,
    HM{Array.new(U32, d, 0), Array.new(U32, d, 0), Array.new(U32, d, 0), nc, len}})

def grow.if(big: Bool, tx: Array<U32>, hm: HM) -> XH:
  match big:
    case True{}:
      grow(tx, hm)
    case False{}:
      XH{tx, hm}

type CS is Type:
  CS{tx: Array<U32>, hm: HM, n: Nat, st: U32}

def cs.of(+n: Nat, xh: XH) -> CS:
  XH{tx, hm} = xh
  CS{tx, hm, n, NONE()}

def inc.v(+at: U32, r: Array<U32> & U32) -> Array<U32>:
  (cs, +v) = r
  Array.set(U32, cs, at, (v + 1 : U32))

def addw.r(+n: Nat, +st: U32, +wl: U32, +cap: U32, +len: U32, p: Pb) -> CS:
  match p:
    case PHit{tx, ks, ls, cs, +at}:
      CS{tx, HM{ks, ls, inc.v(at, Array.get(U32, cs, at)), cap, len}, (n + 1n : Nat), NONE()}
    case PEmpty{tx, ks, ls, cs, +at}:
      +l = (len + 1 : U32)
      cs.of((n + 1n : Nat), grow.if((l * 2 > cap : U32), tx,
        HM{Array.set(U32, ks, at, (st + 1 : U32)), Array.set(U32, ls, at, wl),
          Array.set(U32, cs, at, 1), cap, l}))
    case PNext{tx, ks, ls, cs, at}:
      CS{tx, HM{ks, ls, cs, cap, len}, n, NONE()}

def addw.h(hm: HM, +n: Nat, +st: U32, +wl: U32, th: TH) -> CS:
  HM{ks, ls, cs, +cap, +len} = hm
  TH{tx, +h} = th
  addw.r(n, st, wl, cap, len, hprobe(fuel(cap),
    look(tx, ks, ls, cs, (h .&. (cap - 1) : U32), st, wl), (cap - 1 : U32), st, wl))

def sstep.m(isl: Bool, inw: Bool, +i: U32, +n: Nat, +st: U32, tx: Array<U32>,
            hm: HM) -> CS:
  match isl inw:
    case True{} False{}:
      CS{tx, hm, n, i}
    case True{} True{}:
      CS{tx, hm, n, st}
    case False{} True{}:
      addw.h(hm, n, st, (i - st : U32), hash(tx, st, (i - st : U32)))
    case False{} False{}:
      CS{tx, hm, n, st}

def sstep.c(+i: U32, +L: U32, hm: HM, +n: Nat, +st: U32, r: Array<U32> & U32) -> CS:
  (tx, +c) = r
  sstep.m((i < L : U32) && (c >= 97 : U32) && (c <= 122 : U32),
    U32.is_ne(st, NONE()), i, n, st, tx, hm)

def sstep(+i: U32, +L: U32, s: CS) -> CS:
  CS{tx, hm, +n, +st} = s
  sstep.c(i, L, hm, n, st, Array.get(U32, tx, i))

def scan2(f: Nat, +i: U32, +L: U32, s: CS) -> CS:
  match f:
    case 0n:
      s
    case 1n+q:
      scan2(q, (i + 1 : U32), L, sstep(i, L, s))

# The report
# ----------

type WC is Data:
  WC{w: String, n: U32}

type TS is Type:
  TS{tx: Array<U32>, s: String}

def mk(k: Nat, +i: U32, acc: String, r: Array<U32> & U32) -> TS:
  match k:
    case 0n:
      (tx, c) = r
      TS{tx, String.reverse(acc)}
    case 1n+q:
      (tx, +c) = r
      mk(q, (i + 1 : U32), SCon{Chr{c}, acc}, Array.get(U32, tx, (i + 1 : U32)))

type RP is Type:
  RP{tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, cs: Array<U32>,
     xs: List<&2, WC>}

def rp.s(ks: Array<U32>, ls: Array<U32>, cs: Array<U32>, xs: List<&2, WC>,
         +v: U32, r: TS) -> RP:
  TS{tx, w} = r
  RP{tx, ks, ls, cs, WC{w, v} <> xs}

def rp.c(tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, xs: List<&2, WC>,
         +k: U32, +l: U32, r: Array<U32> & U32) -> RP:
  (cs, +v) = r
  rp.s(ks, ls, cs, xs, v, mk(U32.to_nat(l), (k - 1 : U32), SNil{},
    Array.get(U32, tx, (k - 1 : U32))))

def rp.l(+j: U32, tx: Array<U32>, ks: Array<U32>, cs: Array<U32>,
         xs: List<&2, WC>, +k: U32, r: Array<U32> & U32) -> RP:
  (ls, +l) = r
  rp.c(tx, ks, ls, xs, k, l, Array.get(U32, cs, j))

def rp.e(e: Bool, +j: U32, +k: U32, tx: Array<U32>, ks: Array<U32>,
         ls: Array<U32>, cs: Array<U32>, xs: List<&2, WC>) -> RP:
  match e:
    case True{}:
      RP{tx, ks, ls, cs, xs}
    case False{}:
      rp.l(j, tx, ks, cs, xs, k, Array.get(U32, ls, j))

def rp.k(+j: U32, tx: Array<U32>, ls: Array<U32>, cs: Array<U32>,
         xs: List<&2, WC>, r: Array<U32> & U32) -> RP:
  (ks, +k) = r
  rp.e(U32.is_zero(k), j, k, tx, ks, ls, cs, xs)

def rp.one(+j: U32, s: RP) -> RP:
  RP{tx, ks, ls, cs, xs} = s
  rp.k(j, tx, ls, cs, xs, Array.get(U32, ks, j))

def rp(c: Nat, +j: U32, s: RP) -> List<&2, WC>:
  match c:
    case 0n:
      RP{tx, ks, ls, cs, xs} = s
      xs
    case 1n+q:
      rp(q, (j + 1 : U32), rp.one(j, s))

# by count, more first, then by the word
def wc.before(a: WC, b: WC) -> Bool:
  match a b:
    case WC{w1, +n1} WC{w2, +n2}:
      (n1 > n2 : U32) || (U32.is_eq(n1, n2) && String.is_le(w1, w2))

def top(f: Nat, xs: List<&2, WC>) -> String:
  match f xs:
    case 1n+p Con{WC{w, n}, t}:
      U32.show(n) ++ " " ++ w ++ "\n" ++ top(p, t)
    case _ _:
      ""

def report(s: CS) -> String:
  CS{tx, hm, +n, st} = s
  HM{ks, ls, cs, +cap, +len} = hm
  "words " ++ Nat.show(n) ++ "\ndistinct " ++ U32.show(len)
    ++ "\n" ++ top(20n, List.sort(~WC, ~wc.before,
      rp(U32.to_nat(cap), 0, RP{tx, ks, ls, cs, Nil{}})))

def hm.new() -> HM:
  HM{Array.new(U32, 10n, 0), Array.new(U32, 10n, 0), Array.new(U32, 10n, 0), 1024, 0}

def count(g: Gen2) -> String:
  Gen2{s, i, t0, t1, t2, vb, vl, cum, tx, +L} = g
  report(scan2(U32.to_nat((L + 1 : U32)), 0, L,
    CS{lw(U32.to_nat(L), 0, Array.get(U32, tx, 0)), hm.new(), 0n, NONE()}))

def words.go(+n: Nat, g: VG2) -> String:
  VG2{s, vb, vl} = g
  +tot = total(50000n, 0n, 0n)
  count(gen2(n, 1048576, Gen2{s, 0, Nat.mod(tot, 65536n), Nat.mod(Nat.div(tot, 65536n), 65536n),
    Nat.div(tot, Nat.mul(65536n, 65536n)), vb, vl,
    cums(50000n, 0n, 0n, Array.new(Nat, 16n, 0n)), Array.new(U32, 20n, 0), 0}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(5000000n, List.length(&1, String, args))
    IO.write(words.go(n, vocab2(50000n, 0, VG2{W{0, 777}, Array.new(U32, 20n, 0),
      Array.new(U32, 16n, 0)})))
