# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/wordcount/wordcount.c;
# deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# wordcount: read the text file named by the first argument (calx's
# English-like text, bench/inputs.calx's words; calx/inputs.c makes it)
# into an Array<U32> with byte-words (four bytes a word, little-endian),
# lowercase it in place (a word at a time), split it
# into runs of ASCII letters, count them in an open-addressing table on
# arrays as wordcount.c does (FNV-1a, keys pointing into the text, doubled
# at half full), and print the number of words, the number of distinct
# ones, and the 20 most common with their counts, ties by the word.
# Usage, as wordcount.c: wordcount FILE (calx: inputs words 5000000).

import Base
import ../../tools/lib/byte-words/words.bend as W
import ../../tools/lib/byte-words/io.bend as WIO

def NONE() -> U32:
  4294967295

# The count: lowercase in place, then runs of a-z hashed (FNV-1a's low 32
# bits) into an open-addressing table of (start + 1, length, count),
# doubled at half full, keys compared byte by byte in the text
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

def rd2(tx: Array<U32>, +i: U32, +j: U32) -> T2:
  rd2.a(j, W.byte_at(tx, i))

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
  sstep.c(i, L, hm, n, st, W.byte_at(tx, i))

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
      mk(q, (i + 1 : U32), SCon{Chr{c}, acc}, W.byte_at(tx, (i + 1 : U32)))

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
    W.byte_at(tx, (k - 1 : U32))))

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
