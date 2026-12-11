# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/wordcount/wordcount.c;
# deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# wordcount: read the text file named by the first argument (calx's
# English-like text, bench/inputs.calx's words; calx/inputs.c makes it)
# into an Array<U32> with byte-words (four bytes a word, little-endian),
# lowercase it in place (a word at a time), split it into runs of ASCII
# letters, count them in an open-addressing table as wordcount.c does (an
# array of its Slot records: FNV-1a, keys pointing into the text and
# compared there with memcmp, here a word at a time as a C library's,
# doubled at half full), and print the number of words, the number of
# distinct ones, and the 20 most common with their counts, ties by the
# word (the used slots copied out and sorted as the C's qsort sorts them,
# here by a bottom-up merge sort).
# Usage, as wordcount.c: wordcount FILE (calx: inputs words 5000000).

import Base
import ../../tools/lib/byte-words/words.bend as W
import ../../tools/lib/byte-words/io.bend as WIO

def NONE() -> U32:
  4294967295

# The count: lowercase in place, then runs of a-z hashed (FNV-1a's low 32
# bits) into an open-addressing table of Slots (start + 1, length, count),
# doubled at half full, keys compared in the text
# ---------------------------------------------------------------------

# the four bytes of word x lowercased (bytes from 128 kept): a byte's low
# seven bits plus 63 reach bit 7 from 'A' up, plus 37 from '[' up
def lower4(+x: U32) -> U32:
  +h = (x .&. 2139062143 : U32)
  +a = (h + 1061109567 : U32)
  +z = (h + 623191333 : U32)
  +m = (a .&. (z .^. 4294967295) .&. (x .^. 4294967295) .&. 2155905152 : U32)
  (x .|. (m >> 2n) : U32)

# the words from i lowercased in place (the C: a byte at a time)
def lw(f: Nat, +i: U32, r: Array<U32> & U32) -> Array<U32>:
  match f:
    case 0n:
      (tx, c) = r
      tx
    case 1n+q:
      (tx, +c) = r
      lw(q, (i + 1 : U32), Array.get(U32, Array.set(U32, tx, i, lower4(c)), (i + 1 : U32)))

type TH is Type:
  TH{tx: Array<U32>, h: U32}

def fnvr(k: Nat, +h: U32, +i: U32, r: Array<U32> & U32) -> TH:
  match k:
    case 0n:
      (tx, c) = r
      TH{tx, h}
    case 1n+q:
      (tx, +c) = r
      fnvr(q, ((h .^. c) * 435 : U32), (i + 1 : U32), W.byte_at(tx, (i + 1 : U32)))

def hash(tx: Array<U32>, +st: U32, +wl: U32) -> TH:
  fnvr(U32.to_nat(wl), 2216829733, st, W.byte_at(tx, st))

type T2 is Type:
  T2{tx: Array<U32>, a: U32, b: U32}

def rd2.b(+a: U32, r: Array<U32> & U32) -> T2:
  (tx, +b) = r
  T2{tx, a, b}

def rd2.a(+j: U32, r: Array<U32> & U32) -> T2:
  (tx, +a) = r
  rd2.b(a, W.byte_at(tx, j))

# the bytes at i and j
def rd2(tx: Array<U32>, +i: U32, +j: U32) -> T2:
  rd2.a(j, W.byte_at(tx, i))

type TB is Type:
  TB{tx: Array<U32>, eq: Bool}

# the low rem bytes of a word (all four from 4 on)
def kmask(+rem: U32) -> U32:
  Bool.pick(U32, (rem < 4 : U32),
    (U32.shln(1, U32.to_nat((rem << 3n : U32))) - 1 : U32), 4294967295)

def ww.a(+j: U32, r: Array<U32> & U32) -> T2:
  (tx, +a) = r
  rd2.b(a, Array.get(U32, tx, j))

# words i and j of the text
def ww(tx: Array<U32>, +i: U32, +j: U32) -> T2:
  ww.a(j, Array.get(U32, tx, i))

# the four bytes from bit s of words lo, hi
def win(+lo: U32, +hi: U32, +s: U32) -> U32:
  (U32.shrn(lo, U32.to_nat(s)) .|. (U32.shln(hi, U32.to_nat((24 - s : U32))) << 8n) : U32)

# the C's memcmp, a word at a time as a C library's (aligned reads, each
# side's next four bytes from its last word and the one after): whether
# the k four-byte windows before the last are equal and the last's rem
# bytes (1 to 4) too; the windows of side a start at bit sa of words qa,
# qa + 1 (la: word qa; the pair qa + 1, qb + 1 read in r), likewise b
def weq(k: Nat, eq: Bool, +qa: U32, +qb: U32, +sa: U32, +sb: U32, +la: U32,
        +lb: U32, +rem: U32, r: T2) -> TB:
  match k eq:
    case 1n+q True{}:
      T2{tx, +ha, +hb} = r
      weq(q, U32.is_eq(win(la, ha, sa), win(lb, hb, sb)), (qa + 1 : U32),
        (qb + 1 : U32), sa, sb, ha, hb, rem, ww(tx, (qa + 2 : U32), (qb + 2 : U32)))
    case 0n True{}:
      T2{tx, +ha, +hb} = r
      TB{tx, U32.is_zero(((win(la, ha, sa) .^. win(lb, hb, sb)) .&. kmask(rem) : U32))}
    case _ False{}:
      T2{tx, a, b} = r
      TB{tx, False{}}

# whether the wl bytes at i and j are equal (words i / 4 and j / 4 read in r)
def weq.s(+i: U32, +j: U32, +wl: U32, r: T2) -> TB:
  T2{tx, +la, +lb} = r
  weq(U32.to_nat(((wl - 1) >> 2n : U32)), True{}, (i >> 2n : U32), (j >> 2n : U32),
    ((i .&. 3) << 3n : U32), ((j .&. 3) << 3n : U32), la, lb,
    (((wl - 1) .&. 3) + 1 : U32), ww(tx, ((i >> 2n) + 1 : U32), ((j >> 2n) + 1 : U32)))

def meq(tx: Array<U32>, +i: U32, +j: U32, +wl: U32) -> TB:
  weq.s(i, j, wl, ww(tx, (i >> 2n : U32), (j >> 2n : U32)))

# the C's Slot: where its word starts in the text, plus 1 (0: empty), its
# length and its count
type Slot is Data:
  Slot{k: U32, l: U32, n: U32}

# the C's slots (an array of Slot), cap of them, len used
type HM is Type:
  HM{ss: Array<Slot>, cap: U32, len: U32}

type Pb is Type:
  PEmpty{tx: Array<U32>, ss: Array<Slot>, at: U32}
  PHit{tx: Array<U32>, ss: Array<Slot>, at: U32, k: U32, n: U32}
  PNext{tx: Array<U32>, ss: Array<Slot>, at: U32}

def look.r(ss: Array<Slot>, +at: U32, +k: U32, +n: U32, tb: TB) -> Pb:
  TB{tx, eq} = tb
  match eq:
    case True{}:
      PHit{tx, ss, at, k, n}
    case False{}:
      PNext{tx, ss, at}

def look.q(same: Bool, tx: Array<U32>, ss: Array<Slot>, +at: U32, +st: U32,
           +wl: U32, +k: U32, +n: U32) -> Pb:
  match same:
    case True{}:
      look.r(ss, at, k, n, meq(tx, (k - 1 : U32), st, wl))
    case False{}:
      PNext{tx, ss, at}

# slots[at]: empty, or the word of wl bytes at st (its length, then its
# bytes; the C's slots[at].len != n || memcmp(...))
def look.e(e: Bool, tx: Array<U32>, ss: Array<Slot>, +at: U32, +st: U32,
           +wl: U32, +k: U32, +l: U32, +n: U32) -> Pb:
  match e:
    case True{}:
      PEmpty{tx, ss, at}
    case False{}:
      look.q(U32.is_eq(l, wl), tx, ss, at, st, wl, k, n)

def look.s(tx: Array<U32>, +at: U32, +st: U32, +wl: U32, r: Array<Slot> & Slot) -> Pb:
  match r:
    case (ss, Slot{+k, +l, +n}):
      look.e(U32.is_zero(k), tx, ss, at, st, wl, k, l, n)

def look(tx: Array<U32>, ss: Array<Slot>, +at: U32, +st: U32, +wl: U32) -> Pb:
  look.s(tx, at, st, wl, Array.get(Slot, ss, at))

def fuel(+cap: U32) -> Nat:
  (U32.to_nat(cap) + 1n : Nat)

def hprobe(f: Nat, p: Pb, +mask: U32, +st: U32, +wl: U32) -> Pb:
  match f p:
    case _ PEmpty{tx, ss, at}:
      PEmpty{tx, ss, at}
    case _ PHit{tx, ss, at, k, n}:
      PHit{tx, ss, at, k, n}
    case 0n PNext{tx, ss, at}:
      PNext{tx, ss, at}
    case 1n+g PNext{tx, ss, +at}:
      hprobe(g, look(tx, ss, ((at + 1) .&. mask : U32), st, wl), mask, st, wl)

# growing: every slot moved to the first empty slot from its key's home
type EF is Type:
  EF{ss: Array<Slot>, at: U32, e: Bool}

def ef.k(+at: U32, r: Array<Slot> & Slot) -> EF:
  match r:
    case (ss, Slot{+k, l, n}):
      EF{ss, at, U32.is_zero(k)}

def ef(ss: Array<Slot>, +at: U32) -> EF:
  ef.k(at, Array.get(Slot, ss, at))

def efind(f: Nat, r: EF, +mask: U32) -> EF:
  match f r:
    case _ EF{ss, at, True{}}:
      EF{ss, at, True{}}
    case 0n EF{ss, at, e}:
      EF{ss, at, e}
    case 1n+g EF{ss, +at, False{}}:
      efind(g, ef(ss, ((at + 1) .&. mask : U32)), mask)

type XH is Type:
  XH{tx: Array<U32>, hm: HM}

type MV is Type:
  MV{tx: Array<U32>, ss: Array<Slot>, hm: HM}

def mv.put(+k: U32, +l: U32, +v: U32, tx: Array<U32>, ss: Array<Slot>,
           +ncap: U32, +nlen: U32, r: EF) -> MV:
  EF{nss, +at, e} = r
  MV{tx, ss, HM{Array.set(Slot, nss, at, Slot{k, l, v}), ncap, nlen}}

def mv.h(+k: U32, +l: U32, +v: U32, ss: Array<Slot>, hm: HM, th: TH) -> MV:
  HM{nss, +ncap, +nlen} = hm
  TH{tx, +h} = th
  mv.put(k, l, v, tx, ss, ncap, nlen,
    efind(fuel(ncap), ef(nss, (h .&. (ncap - 1) : U32)), (ncap - 1 : U32)))

def mv.e(e: Bool, tx: Array<U32>, ss: Array<Slot>, hm: HM, +k: U32, +l: U32,
         +v: U32) -> MV:
  match e:
    case True{}:
      MV{tx, ss, hm}
    case False{}:
      mv.h(k, l, v, ss, hm, hash(tx, (k - 1 : U32), l))

def mv.s(tx: Array<U32>, hm: HM, r: Array<Slot> & Slot) -> MV:
  match r:
    case (ss, Slot{+k, +l, +v}):
      mv.e(U32.is_zero(k), tx, ss, hm, k, l, v)

def mv.one(+j: U32, s: MV) -> MV:
  MV{tx, ss, hm} = s
  mv.s(tx, hm, Array.get(Slot, ss, j))

def mv(c: Nat, +j: U32, s: MV) -> XH:
  match c:
    case 0n:
      MV{tx, ss, hm} = s
      XH{tx, hm}
    case 1n+q:
      mv(q, (j + 1 : U32), mv.one(j, s))

def grow(tx: Array<U32>, hm: HM) -> XH:
  HM{ss, +cap, +len} = hm
  +nc = (cap * 2 : U32)
  mv(U32.to_nat(cap), 0, MV{tx, ss,
    HM{Array.new(Slot, U32.log2(nc), Slot{0, 0, 0}), nc, len}})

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

def addw.r(+n: Nat, +st: U32, +wl: U32, +cap: U32, +len: U32, p: Pb) -> CS:
  match p:
    case PHit{tx, ss, +at, +k, +v}:
      CS{tx, HM{Array.set(Slot, ss, at, Slot{k, wl, (v + 1 : U32)}), cap, len},
        (n + 1n : Nat), NONE()}
    case PEmpty{tx, ss, +at}:
      +l = (len + 1 : U32)
      cs.of((n + 1n : Nat), grow.if((l * 2 > cap : U32), tx,
        HM{Array.set(Slot, ss, at, Slot{(st + 1 : U32), wl, 1}), cap, l}))
    case PNext{tx, ss, at}:
      CS{tx, HM{ss, cap, len}, n, NONE()}

# the word of wl bytes at st counted: its slot's count + 1, or a new slot
def addw.h(hm: HM, +n: Nat, +st: U32, +wl: U32, th: TH) -> CS:
  HM{ss, +cap, +len} = hm
  TH{tx, +h} = th
  addw.r(n, st, wl, cap, len, hprobe(fuel(cap),
    look(tx, ss, (h .&. (cap - 1) : U32), st, wl), (cap - 1 : U32), st, wl))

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
  sstep.c(i, L, hm, n, st, W.byte_at(tx, i))

def scan2(f: Nat, +i: U32, +L: U32, s: CS) -> CS:
  match f:
    case 0n:
      s
    case 1n+q:
      scan2(q, (i + 1 : U32), L, sstep(i, L, s))

# The report: the used slots copied into top (the C's top[]), sorted by
# count, more first, then by the word (the C's qsort with by_count; here a
# bottom-up merge sort), the first 20 printed
# ---------------------------------------------------------------------

type RT is Type:
  RT{ss: Array<Slot>, top: Array<Slot>, m: U32}

def rt.e(e: Bool, ss: Array<Slot>, top: Array<Slot>, +m: U32, +k: U32, +l: U32,
         +v: U32) -> RT:
  match e:
    case True{}:
      RT{ss, top, m}
    case False{}:
      RT{ss, Array.set(Slot, top, m, Slot{k, l, v}), (m + 1 : U32)}

def rt.s(top: Array<Slot>, +m: U32, r: Array<Slot> & Slot) -> RT:
  match r:
    case (ss, Slot{+k, +l, +v}):
      rt.e(U32.is_zero(k), ss, top, m, k, l, v)

def collect(c: Nat, +j: U32, s: RT) -> RT:
  match c:
    case 0n:
      s
    case 1n+q:
      RT{ss, top, +m} = s
      collect(q, (j + 1 : U32), rt.s(top, m, Array.get(Slot, ss, j)))

# the C's memcmp of the shorter length, then the lengths: whether the l1
# bytes at i sort before the l2 at j (the bytes at i and j read in r; lt:
# whether the last pair compared sorts first, eq: whether it was equal)
def lex(k: Nat, eq: Bool, lt: Bool, +i: U32, +j: U32, +l1: U32, +l2: U32,
        r: T2) -> TB:
  match k eq:
    case 1n+q True{}:
      T2{tx, +a, +b} = r
      lex(q, U32.is_eq(a, b), (a < b : U32), (i + 1 : U32), (j + 1 : U32), l1,
        l2, rd2(tx, (i + 1 : U32), (j + 1 : U32)))
    case 0n True{}:
      T2{tx, a, b} = r
      TB{tx, (l1 < l2 : U32)}
    case _ False{}:
      T2{tx, a, b} = r
      TB{tx, lt}

# by_count: whether slot (k1, l1, n1) sorts before (k2, l2, n2)
def before.n(same: Bool, tx: Array<U32>, +k1: U32, +l1: U32, +n1: U32, +k2: U32,
             +l2: U32, +n2: U32) -> TB:
  match same:
    case False{}:
      TB{tx, (n1 > n2 : U32)}
    case True{}:
      lex(U32.to_nat(U32.min(l1, l2)), True{}, False{}, (k1 - 1 : U32),
        (k2 - 1 : U32), l1, l2, rd2(tx, (k1 - 1 : U32), (k2 - 1 : U32)))

# merging src's runs [i, ie) and [j, je) into dst from o
type MS is Type:
  MS{tx: Array<U32>, src: Array<Slot>, dst: Array<Slot>, i: U32, j: U32, o: U32}

def ms.l(src: Array<Slot>, dst: Array<Slot>, +i: U32, +j: U32, +o: U32, +k1: U32,
         +l1: U32, +n1: U32, +k2: U32, +l2: U32, +n2: U32, tb: TB) -> MS:
  TB{tx, lt} = tb
  match lt:
    case True{}:
      MS{tx, src, Array.set(Slot, dst, o, Slot{k1, l1, n1}), (i + 1 : U32), j,
        (o + 1 : U32)}
    case False{}:
      MS{tx, src, Array.set(Slot, dst, o, Slot{k2, l2, n2}), i, (j + 1 : U32),
        (o + 1 : U32)}

def ms.y(tx: Array<U32>, dst: Array<Slot>, +i: U32, +j: U32, +o: U32, +k1: U32,
         +l1: U32, +n1: U32, r: Array<Slot> & Slot) -> MS:
  match r:
    case (src, Slot{+k2, +l2, +n2}):
      ms.l(src, dst, i, j, o, k1, l1, n1, k2, l2, n2,
        before.n(U32.is_eq(n1, n2), tx, k1, l1, n1, k2, l2, n2))

def ms.x(tx: Array<U32>, dst: Array<Slot>, +i: U32, +j: U32, +o: U32,
         r: Array<Slot> & Slot) -> MS:
  match r:
    case (src, Slot{+k1, +l1, +n1}):
      ms.y(tx, dst, i, j, o, k1, l1, n1, Array.get(Slot, src, j))

# src[i] (to the left) or src[j] (to the right) to dst[o]
def ms.one(left: Bool, tx: Array<U32>, dst: Array<Slot>, +i: U32, +j: U32,
           +o: U32, r: Array<Slot> & Slot) -> MS:
  match left, r:
    case True{}, (src, x):
      MS{tx, src, Array.set(Slot, dst, o, x), (i + 1 : U32), j, (o + 1 : U32)}
    case False{}, (src, x):
      MS{tx, src, Array.set(Slot, dst, o, x), i, (j + 1 : U32), (o + 1 : U32)}

def ms.c(li: Bool, rj: Bool, tx: Array<U32>, src: Array<Slot>, dst: Array<Slot>,
         +i: U32, +j: U32, +o: U32) -> MS:
  match li rj:
    case True{} True{}:
      ms.x(tx, dst, i, j, o, Array.get(Slot, src, i))
    case True{} False{}:
      ms.one(True{}, tx, dst, i, j, o, Array.get(Slot, src, i))
    case False{} _:
      ms.one(False{}, tx, dst, i, j, o, Array.get(Slot, src, j))

def mstep(+ie: U32, +je: U32, s: MS) -> MS:
  MS{tx, src, dst, +i, +j, +o} = s
  ms.c((i < ie : U32), (j < je : U32), tx, src, dst, i, j, o)

def merge(f: Nat, +ie: U32, +je: U32, s: MS) -> MS:
  match f:
    case 0n:
      s
    case 1n+q:
      merge(q, ie, je, mstep(ie, je, s))

# a: the runs of w, b: where they are merged into runs of 2w
type SR is Type:
  SR{tx: Array<U32>, a: Array<Slot>, b: Array<Slot>}

def sr.of(ms: MS) -> SR:
  MS{tx, src, dst, i, j, o} = ms
  SR{tx, src, dst}

# one pass: the pairs of runs of w from lo merged, m slots in all
def pass(f: Nat, +lo: U32, +w: U32, +m: U32, s: SR) -> SR:
  match f:
    case 0n:
      s
    case 1n+q:
      SR{tx, a, b} = s
      +mid = U32.min((lo + w : U32), m)
      +hi = U32.min((lo + w + w : U32), m)
      pass(q, (lo + w + w : U32), w, m,
        sr.of(merge(U32.to_nat((hi - lo : U32)), mid, hi, MS{tx, a, b, lo, mid, lo})))

def swap(s: SR) -> SR:
  SR{tx, a, b} = s
  SR{tx, b, a}

# passes while runs of w are shorter than m (go)
def passes(f: Nat, go: Bool, +w: U32, +m: U32, s: SR) -> SR:
  match f go:
    case 1n+q True{}:
      passes(q, (w + w < m : U32), (w + w : U32), m,
        swap(pass(U32.to_nat(((m + w + w - 1) / (w + w) : U32)), 0, w, m, s)))
    case _ _:
      s

type TS is Type:
  TS{tx: Array<U32>, s: String}

def mk(k: Nat, +i: U32, acc: String, r: Array<U32> & U32) -> TS:
  match k:
    case 0n:
      (tx, c) = r
      TS{tx, String.reverse(acc)}
    case 1n+q:
      (tx, +c) = r
      mk(q, (i + 1 : U32), SCon{Chr{c}, acc}, W.byte_at(tx, (i + 1 : U32)))

# the report so far
type LN is Type:
  LN{tx: Array<U32>, a: Array<Slot>, s: String}

def line.w(a: Array<Slot>, acc: String, +v: U32, r: TS) -> LN:
  TS{tx, w} = r
  LN{tx, a, acc ++ U32.show(v) ++ " " ++ w ++ "\n"}

def line.s(tx: Array<U32>, acc: String, r: Array<Slot> & Slot) -> LN:
  match r:
    case (a, Slot{+k, +l, +v}):
      line.w(a, acc, v, mk(U32.to_nat(l), (k - 1 : U32), SNil{},
        W.byte_at(tx, (k - 1 : U32))))

# printf("%d %.*s\n") of slot j
def line(+j: U32, r: LN) -> LN:
  LN{tx, a, acc} = r
  line.s(tx, acc, Array.get(Slot, a, j))

# the lines of the first f of the m sorted slots, from j
def top(f: Nat, go: Bool, +j: U32, +m: U32, r: LN) -> String:
  match f go:
    case 1n+p True{}:
      top(p, ((j + 1) < m : U32), (j + 1 : U32), m, line(j, r))
    case _ _:
      LN{tx, a, acc} = r
      acc

def report.s(+n: Nat, +len: U32, s: SR) -> String:
  SR{tx, a, b} = s
  "words " ++ Nat.show(n) ++ "\ndistinct " ++ U32.show(len) ++ "\n"
    ++ top(20n, (0 < len : U32), 0, len, LN{tx, a, ""})

def report.t(+n: Nat, +cap: U32, +len: U32, tx: Array<U32>, r: RT) -> String:
  RT{ss, top, +m} = r
  report.s(n, len, passes(32n, (1 < m : U32), 1, m,
    SR{tx, top, Array.new(Slot, U32.log2(cap), Slot{0, 0, 0})}))

def report(s: CS) -> String:
  CS{tx, hm, +n, st} = s
  HM{ss, +cap, +len} = hm
  report.t(n, cap, len, tx, collect(U32.to_nat(cap), 0,
    RT{ss, Array.new(Slot, U32.log2(cap), Slot{0, 0, 0}), 0}))

def hm.new() -> HM:
  HM{Array.new(Slot, 10n, Slot{0, 0, 0}), 1024, 0}

def count(r: Array<U32> & U32) -> String:
  (tx, +L) = r
  report(scan2(U32.to_nat((L + 1 : U32)), 0, L,
    CS{lw(U32.to_nat(((L + 3) / 4 : U32)), 0, Array.get(U32, tx, 0)), hm.new(), 0n, NONE()}))

# argv[i]: IO.args() starts with the program's own path
def arg(i: Nat, args: List<String>) -> String:
  match i args:
    case 0n x <> t:
      x
    case 1n+k x <> t:
      arg(k, t)
    case _ Nil{}:
      ""

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    text : Array<U32> & U32 <- WIO.read(arg(1n, args))
    IO.write(count(text))
