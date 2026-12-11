# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/logs/logs.c;
# deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# logs: log analysis. Read the file named by the first argument (calx's
# access log: lines of a web server's combined log format) into an
# Array<U32> with byte-words (four bytes a word, little-endian), as the C
# reads it into a byte buffer, and take each line apart as the C does, by
# searching its bytes (memchr, here a word at a time as a C library's),
# no regular expressions: count requests by status and by hour, by
# method, and requests and bytes by path (the query string dropped and a
# numeric last segment folded to {id}), in arrays (the method and path
# names searched in order, as the C's arrays of structs), and the
# distinct client addresses (an open-addressing FNV-1a set on arrays,
# doubled at half full, its keys copied one after another into an arena
# as the C mallocs them). Prints lines, ips, then status, method (sorted
# by name), path (by count, then name) and hour lines as the C program
# does.
# Usage, as logs.c: logs FILE (calx: inputs log 1000000).

import Base
import ../../tools/lib/byte-words/words.bend as W
import ../../tools/lib/byte-words/io.bend as WIO

# The addresses: an open-addressing set on FNV-1a
# ----------------------------------------------

# FNV-1a's low 32 bits: the low bits of the 64-bit hash depend only on the
# low bits of its offset basis (0xcbf29ce484222325) and prime
# (0x100000001b3), and the table's mask is below 2^32
type TH is Type:
  TH{tx: Array<U32>, h: U32}

def fnvr(k: Nat, +h: U32, +i: U32, r: Array<U32> & U32) -> TH:
  match k:
    case 0n:
      (tx, c) = r
      TH{tx, h}
    case 1n+q:
      (tx, +c) = r
      fnvr(q, ((h .^. c) * 435 : U32), (i + 1 : U32),
        W.byte_at(tx, (i + 1 : U32)))

# the wl bytes of tx (packed) from byte st
def hash(tx: Array<U32>, +st: U32, +wl: U32) -> TH:
  fnvr(U32.to_nat(wl), 2216829733, st, W.byte_at(tx, st))

# The set (the C's keys[]): slot i holds 0 (empty) or 1 + where its key
# starts in ka, the keys' arena (the C's malloc'd copies, one after
# another): a key is its length (the C's strlen), then its bytes packed
# four a word, the last word's spare bytes 0; cap slots, len keys, kn words
# of the arena used of kc
type HS is Type:
  HS{ks: Array<U32>, ka: Array<U32>, kc: U32, kn: U32, cap: U32, len: U32}

# the low rem bytes of a word (all four from 4 on)
def kmask(+rem: U32) -> U32:
  Bool.pick(U32, (rem < 4 : U32),
    (U32.shln(1, U32.to_nat((rem << 3n : U32))) - 1 : U32), 4294967295)

# a key's word and the text's four bytes it is compared with
type KW is Type:
  KW{tx: Array<U32>, ka: Array<U32>, a: U32, b: U32}

def kw.b(ka: Array<U32>, +a: U32, r: Array<U32> & U32) -> KW:
  (tx, +b) = r
  KW{tx, ka, a, b}

def kw.a(tx: Array<U32>, +i: U32, r: Array<U32> & U32) -> KW:
  (ka, +a) = r
  kw.b(ka, a, W.le32_at(tx, i))

# the arena's word j and the text's four bytes from i
def kw(tx: Array<U32>, ka: Array<U32>, +i: U32, +j: U32) -> KW:
  kw.a(tx, i, Array.get(U32, ka, j))

type KE is Type:
  KE{tx: Array<U32>, ka: Array<U32>, eq: Bool}

# whether n more words of the key from j equal the text's bytes from i
# (rem of them left), a word at a time (the C's memcmp; the pair read in r)
def weq(n: Nat, eq: Bool, +i: U32, +j: U32, +rem: U32, r: KW) -> KE:
  match n eq:
    case 1n+q True{}:
      KW{tx, ka, +a, +b} = r
      weq(q, U32.is_eq(a, (b .&. kmask(rem) : U32)), (i + 4 : U32),
        (j + 1 : U32), (rem - 4 : U32), kw(tx, ka, (i + 4 : U32), (j + 1 : U32)))
    case _ _:
      KW{tx, ka, a, b} = r
      KE{tx, ka, eq}

type Pb is Type:
  PEmpty{tx: Array<U32>, ks: Array<U32>, ka: Array<U32>, at: U32}
  PHit{tx: Array<U32>, ks: Array<U32>, ka: Array<U32>, at: U32}
  PNext{tx: Array<U32>, ks: Array<U32>, ka: Array<U32>, at: U32}

def look.r(ks: Array<U32>, +at: U32, r: KE) -> Pb:
  KE{tx, ka, eq} = r
  match eq:
    case True{}:
      PHit{tx, ks, ka, at}
    case False{}:
      PNext{tx, ks, ka, at}

def look.q(same: Bool, tx: Array<U32>, ks: Array<U32>, ka: Array<U32>,
           +at: U32, +st: U32, +wl: U32, +k: U32) -> Pb:
  match same:
    case True{}:
      look.r(ks, at, weq(U32.to_nat(((wl + 3) >> 2n : U32)), True{}, st, k,
        wl, kw(tx, ka, st, k)))
    case False{}:
      PNext{tx, ks, ka, at}

def look.l(tx: Array<U32>, ks: Array<U32>, +at: U32, +st: U32, +wl: U32,
           +k: U32, r: Array<U32> & U32) -> Pb:
  (ka, +l) = r
  look.q(U32.is_eq(l, wl), tx, ks, ka, at, st, wl, k)

def look.e(e: Bool, tx: Array<U32>, ks: Array<U32>, ka: Array<U32>,
           +at: U32, +st: U32, +wl: U32, +k: U32) -> Pb:
  match e:
    case True{}:
      PEmpty{tx, ks, ka, at}
    case False{}:
      look.l(tx, ks, at, st, wl, k, Array.get(U32, ka, (k - 1 : U32)))

def look.k(tx: Array<U32>, ka: Array<U32>, +at: U32, +st: U32, +wl: U32,
           r: Array<U32> & U32) -> Pb:
  (ks, +k) = r
  look.e(U32.is_zero(k), tx, ks, ka, at, st, wl, k)

# slot at: empty, the key (the wl bytes at st), or another key
def look(tx: Array<U32>, ks: Array<U32>, ka: Array<U32>, +at: U32, +st: U32,
         +wl: U32) -> Pb:
  look.k(tx, ka, at, st, wl, Array.get(U32, ks, at))

def fuel(+cap: U32) -> Nat:
  (U32.to_nat(cap) + 1n : Nat)

# linear probing from the key's home
def hprobe(f: Nat, p: Pb, +mask: U32, +st: U32, +wl: U32) -> Pb:
  match f p:
    case _ PEmpty{tx, ks, ka, at}:
      PEmpty{tx, ks, ka, at}
    case _ PHit{tx, ks, ka, at}:
      PHit{tx, ks, ka, at}
    case 0n PNext{tx, ks, ka, at}:
      PNext{tx, ks, ka, at}
    case 1n+g PNext{tx, ks, ka, +at}:
      hprobe(g, look(tx, ks, ka, ((at + 1) .&. mask : U32), st, wl), mask, st,
        wl)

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

# the arena, the old table and the new one
type MV is Type:
  MV{ka: Array<U32>, ks: Array<U32>, nks: Array<U32>, ncap: U32}

def mv.put(+k: U32, ka: Array<U32>, ks: Array<U32>, +ncap: U32, r: EF) -> MV:
  EF{nks, +at, e} = r
  MV{ka, ks, Array.set(U32, nks, at, k), ncap}

def mv.h(+k: U32, ks: Array<U32>, nks: Array<U32>, +ncap: U32, th: TH) -> MV:
  TH{ka, +h} = th
  mv.put(k, ka, ks, ncap,
    efind(fuel(ncap), ef(nks, (h .&. (ncap - 1) : U32)), (ncap - 1 : U32)))

def mv.l(+k: U32, ks: Array<U32>, nks: Array<U32>, +ncap: U32,
         r: Array<U32> & U32) -> MV:
  (ka, +l) = r
  mv.h(k, ks, nks, ncap, hash(ka, (k << 2n : U32), l))

def mv.e(e: Bool, +k: U32, ka: Array<U32>, ks: Array<U32>, nks: Array<U32>,
         +ncap: U32) -> MV:
  match e:
    case True{}:
      MV{ka, ks, nks, ncap}
    case False{}:
      mv.l(k, ks, nks, ncap, Array.get(U32, ka, (k - 1 : U32)))

def mv.k(ka: Array<U32>, nks: Array<U32>, +ncap: U32, r: Array<U32> & U32) ->
  MV:
  (ks, +k) = r
  mv.e(U32.is_zero(k), k, ka, ks, nks, ncap)

def mv.one(+j: U32, s: MV) -> MV:
  MV{ka, ks, nks, +ncap} = s
  mv.k(ka, nks, ncap, Array.get(U32, ks, j))

def mv(c: Nat, +j: U32, s: MV) -> MV:
  match c:
    case 0n:
      s
    case 1n+q:
      mv(q, (j + 1 : U32), mv.one(j, s))

def grow.fin(+kc: U32, +kn: U32, +len: U32, s: MV) -> HS:
  MV{ka, ks, nks, +ncap} = s
  HS{nks, ka, kc, kn, ncap, len}

def grow(hs: HS) -> HS:
  HS{ks, ka, +kc, +kn, +cap, +len} = hs
  +nc = (cap * 2 : U32)
  +d = U32.log2(nc)
  grow.fin(kc, kn, len, mv(U32.to_nat(cap), 0,
    MV{ka, ks, Array.new(U32, d, 0), nc}))

def grow.if(big: Bool, hs: HS) -> HS:
  match big:
    case True{}:
      grow(hs)
    case False{}:
      hs

type TS is Type:
  TS{tx: Array<U32>, hs: HS}

# the key's words copied into the arena from j (the text's four bytes at i
# read in r; rem bytes left)
type CK is Type:
  CK{tx: Array<U32>, ka: Array<U32>}

def kput(n: Nat, +i: U32, +j: U32, +rem: U32, ka: Array<U32>,
         r: Array<U32> & U32) -> CK:
  match n:
    case 0n:
      (tx, w) = r
      CK{tx, ka}
    case 1n+q:
      (tx, +w) = r
      kput(q, (i + 4 : U32), (j + 1 : U32), (rem - 4 : U32),
        Array.set(U32, ka, j, (w .&. kmask(rem) : U32)),
        W.le32_at(tx, (i + 4 : U32)))

def add.in(ks: Array<U32>, +at: U32, +kc: U32, +kn: U32, +nw: U32,
           +cap: U32, +len: U32, r: CK) -> TS:
  CK{tx, ka} = r
  +l = (len + 1 : U32)
  TS{tx, grow.if((l * 2 > cap : U32), HS{Array.set(U32, ks, at,
    (kn + 1 : U32)), ka, kc, (kn + 1 + nw : U32), cap, l})}

# the key (wl bytes at st) put at the arena's end, its length first
def add.put(tx: Array<U32>, ks: Array<U32>, +at: U32, +st: U32, +wl: U32,
            +kn: U32, +cap: U32, +len: U32, r: Array<U32> & U32) -> TS:
  (ka, +kc) = r
  +nw = ((wl + 3) >> 2n : U32)
  add.in(ks, at, kc, kn, nw, cap, len, kput(U32.to_nat(nw), st, (kn + 1 : U32),
    wl, Array.set(U32, ka, kn, wl), W.le32_at(tx, st)))

def add.r(+st: U32, +wl: U32, +kc: U32, +kn: U32, +cap: U32, +len: U32,
          p: Pb) -> TS:
  match p:
    case PHit{tx, ks, ka, at}:
      TS{tx, HS{ks, ka, kc, kn, cap, len}}
    case PEmpty{tx, ks, ka, +at}:
      add.put(tx, ks, at, st, wl, kn, cap, len,
        W.room(ka, kc, (kn + 1 + ((wl + 3) >> 2n) : U32)))
    case PNext{tx, ks, ka, at}:
      TS{tx, HS{ks, ka, kc, kn, cap, len}}

def add.h(hs: HS, +st: U32, +wl: U32, th: TH) -> TS:
  HS{ks, ka, +kc, +kn, +cap, +len} = hs
  TH{tx, +h} = th
  add.r(st, wl, kc, kn, cap, len, hprobe(fuel(cap),
    look(tx, ks, ka, (h .&. (cap - 1) : U32), st, wl), (cap - 1 : U32), st,
    wl))

# the address, the wl bytes at st, added
def set.add(tx: Array<U32>, hs: HS, +st: U32, +wl: U32) -> TS:
  add.h(hs, st, wl, hash(tx, st, wl))

# Methods and paths
# -----------------

# The C's Count methods[16] and paths[64]: name bytes (64 a name), name
# lengths, requests, bytes, and how many
type Ct is Type:
  Ct{nk: Array<U32>, nl: Array<U32>, nn: Array<U32>, nb: Array<Nat>, len: U32}

# a key's array and the names, the bytes read at i and j
type S2 is Type:
  S2{src: Array<U32>, nk: Array<U32>, a: U32, b: U32}

def rs2.b(src: Array<U32>, +a: U32, r: Array<U32> & U32) -> S2:
  (nk, +b) = r
  S2{src, nk, a, b}

def rs2.a(nk: Array<U32>, +j: U32, r: Array<U32> & U32) -> S2:
  (src, +a) = r
  rs2.b(src, a, Array.get(U32, nk, j))

# src's byte at i: src is the text, packed four bytes a word (pk), or a
# buffer of a byte a slot (the folded path)
def rdb(pk: Bool, src: Array<U32>, +i: U32) -> Array<U32> & U32:
  match pk:
    case True{}:
      W.byte_at(src, i)
    case False{}:
      Array.get(U32, src, i)

def rs2(+pk: Bool, src: Array<U32>, nk: Array<U32>, +i: U32, +j: U32) -> S2:
  rs2.a(nk, j, rdb(pk, src, i))

type SN is Type:
  SN{src: Array<U32>, nk: Array<U32>, eq: Bool}

# whether k bytes of src from i and of nk from j are equal (the pair read
# in r)
def neq(+pk: Bool, k: Nat, eq: Bool, +i: U32, +j: U32, r: S2) -> SN:
  match k eq:
    case 1n+q True{}:
      S2{src, nk, +a, +b} = r
      neq(pk, q, U32.is_eq(a, b), (i + 1 : U32), (j + 1 : U32),
        rs2(pk, src, nk, (i + 1 : U32), (j + 1 : U32)))
    case _ _:
      S2{src, nk, a, b} = r
      SN{src, nk, eq}

# a search step: the key's array, the names and their lengths, whether the
# name looked at is the key, and which it is
type SR is Type:
  SR{src: Array<U32>, nk: Array<U32>, nl: Array<U32>, hit: Bool, at: U32}

def test.r(nl: Array<U32>, +g: U32, r: SN) -> SR:
  SN{src, nk, eq} = r
  SR{src, nk, nl, eq, g}

def test.c(+pk: Bool, same: Bool, src: Array<U32>, nk: Array<U32>, nl: Array<U32>,
           +g: U32, +o: U32, +kl: U32) -> SR:
  match same:
    case True{}:
      test.r(nl, g, neq(pk, U32.to_nat(kl), True{}, o, (g * 64 : U32),
        rs2(pk, src, nk, o, (g * 64 : U32))))
    case False{}:
      SR{src, nk, nl, False{}, g}

def test.l(+pk: Bool, src: Array<U32>, nk: Array<U32>, +g: U32, +o: U32, +kl: U32,
           r: Array<U32> & U32) -> SR:
  (nl, +l) = r
  test.c(pk, U32.is_eq(l, kl), src, nk, nl, g, o, kl)

# whether name g is the key (kl bytes of src from o): the lengths, then the
# bytes (the C: strlen and memcmp)
def test(+pk: Bool, src: Array<U32>, nk: Array<U32>, nl: Array<U32>, +g: U32, +o: U32,
         +kl: U32) -> SR:
  test.l(pk, src, nk, g, o, kl, Array.get(U32, nl, g))

# the names searched in order from g, the fuel's count of them left
def search(+pk: Bool, fl: Nat, s: SR, +g: U32, +o: U32, +kl: U32) -> SR:
  match fl s:
    case 1n+k SR{src, nk, nl, False{}, at}:
      search(pk, k, test(pk, src, nk, nl, g, o, kl), (g + 1 : U32), o, kl)
    case _ _:
      s

# k bytes copied from src's slot i to dst's slot j (the byte at i read in r)
def copy(+pk: Bool, k: Nat, +i: U32, +j: U32, dst: Array<U32>, r: Array<U32> & U32) -> SN:
  match k:
    case 0n:
      (src, c) = r
      SN{src, dst, True{}}
    case 1n+q:
      (src, +c) = r
      copy(pk, q, (i + 1 : U32), (j + 1 : U32), Array.set(U32, dst, j, c),
        rdb(pk, src, (i + 1 : U32)))

# the key's array and the counts
type SC is Type:
  SC{src: Array<U32>, ct: Ct}

def addu(+i: U32, +v: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  Array.set(U32, a, i, (x + v : U32))

def addn(+i: U32, +v: Nat, r: Array<Nat> & Nat) -> Array<Nat>:
  (a, +x) = r
  Array.set(Nat, a, i, (x + v : Nat))

def ct.new(nl: Array<U32>, nn: Array<U32>, nb: Array<Nat>, +c: U32, +kl: U32,
           +v: Nat, r: SN) -> SC:
  SN{src, nk, x} = r
  SC{src, Ct{nk, Array.set(U32, nl, c, kl), Array.set(U32, nn, c, 1),
    Array.set(Nat, nb, c, v), (c + 1 : U32)}}

# the request goes to the name found, or to a new one at the end
def ct.at(+pk: Bool, nn: Array<U32>, nb: Array<Nat>, +c: U32, +o: U32, +kl: U32, +v: Nat,
          s: SR) -> SC:
  match s:
    case SR{src, nk, nl, True{}, +h}:
      SC{src, Ct{nk, nl, addu(h, 1, Array.get(U32, nn, h)),
        addn(h, v, Array.get(Nat, nb, h)), c}}
    case SR{src, nk, nl, False{}, h}:
      ct.new(nl, nn, nb, c, kl, v, copy(pk, U32.to_nat(kl), o, (c * 64 : U32), nk,
        rdb(pk, src, o)))

# the C's find(): the count of the name (kl bytes of src from o) gets a
# request of v bytes: the first whose name is equal, else a new one at the
# end
def ct.add(+pk: Bool, src: Array<U32>, t: Ct, +o: U32, +kl: U32, +v: Nat) -> SC:
  Ct{nk, nl, nn, nb, +c} = t
  ct.at(pk, nn, nb, c, o, kl, v,
    search(pk, U32.to_nat(c), SR{src, nk, nl, False{}, 0}, 0, o, kl))

# A method's or a path's requests and bytes, read out for the report
type Count is Data:
  Count{name: String, n: Nat, bytes: Nat}

# k more bytes of a, down from the one read in r (at i), onto acc
def mk(k: Nat, +i: U32, acc: String, r: Array<U32> & U32) ->
  Array<U32> & String:
  match k:
    case 0n:
      (a, c) = r
      (a, acc)
    case 1n+j:
      (a, +c) = r
      mk(j, (i - 1 : U32), SCon{Chr{c}, acc}, Array.get(U32, a, (i - 1 : U32)))

type CL is Type:
  CL{ct: Ct, xs: List<&2, Count>}

def rdo.b(nk: Array<U32>, nl: Array<U32>, nn: Array<U32>, +c: U32,
          xs: List<&2, Count>, k: String, +n: U32, t: Array<Nat> & Nat) -> CL:
  (nb, +b) = t
  CL{Ct{nk, nl, nn, nb, c}, Count{k, U32.to_nat(n), b} <> xs}

def rdo.n(nk: Array<U32>, nl: Array<U32>, nb: Array<Nat>, +c: U32, +g: U32,
          xs: List<&2, Count>, k: String, t: Array<U32> & U32) -> CL:
  (nn, +n) = t
  rdo.b(nk, nl, nn, c, xs, k, n, Array.get(Nat, nb, g))

def rdo.k(nl: Array<U32>, nn: Array<U32>, nb: Array<Nat>, +c: U32, +g: U32,
          xs: List<&2, Count>, t: Array<U32> & String) -> CL:
  (nk, k) = t
  rdo.n(nk, nl, nb, c, g, xs, k, Array.get(U32, nn, g))

def rdo.l(nk: Array<U32>, nn: Array<U32>, nb: Array<Nat>, +c: U32, +g: U32,
          xs: List<&2, Count>, t: Array<U32> & U32) -> CL:
  (nl, +l) = t
  +e = (g * 64 + l - 1 : U32)
  rdo.k(nl, nn, nb, c, g, xs, mk(U32.to_nat(l), e, SNil{},
    Array.get(U32, nk, e)))

# the counts from g down to 0 read out onto xs
def rdo(k: Nat, +g: U32, s: CL) -> List<&2, Count>:
  match k:
    case 0n:
      CL{ct, xs} = s
      xs
    case 1n+j:
      CL{ct, xs} = s
      Ct{nk, nl, nn, nb, +c} = ct
      rdo(j, (g - 1 : U32), rdo.l(nk, nn, nb, c, g, xs, Array.get(U32, nl, g)))

def ct.list(t: Ct) -> List<&2, Count>:
  Ct{nk, nl, nn, nb, +c} = t
  rdo(U32.to_nat(c), (c - 1 : U32), CL{Ct{nk, nl, nn, nb, c}, Nil{}})

# The scan
# --------

# What the lines add up to: lines, the addresses, the folded path (the C's
# folded[128]), requests by status (the C's statuses[600]), by hour (the
# C's hours[24][2]), by method and by path
type Lw is Type:
  Lw{lines: U32, hs: HS, kb: Array<U32>, sts: Array<U32>, hn: Array<U32>,
     hb: Array<Nat>, mt: Ct, pt: Ct}

# the text and the rest
type TL is Type:
  TL{tx: Array<U32>, w: Lw}

def commit.p(+lines: U32, hs: HS, +hr: U32, +st: U32, +sz: U32, sts: Array<U32>,
             hn: Array<U32>, hb: Array<Nat>, mt: Ct, tx: Array<U32>, r: SC) ->
  TL:
  SC{kb, pt} = r
  TL{tx, Lw{(lines + 1 : U32), hs, kb, addu(st, 1, Array.get(U32, sts, st)),
    addu(hr, 1, Array.get(U32, hn, hr)),
    addn(hr, U32.to_nat(sz), Array.get(Nat, hb, hr)), mt, pt}}

# "{id}" after the n bytes of the folded path, if fold
def fold.id(fold: Bool, kb: Array<U32>, +n: U32) -> Array<U32>:
  match fold:
    case True{}:
      kb = Array.set(U32, kb, n, 123)
      kb = Array.set(U32, kb, (n + 1 : U32), 105)
      kb = Array.set(U32, kb, (n + 2 : U32), 100)
      Array.set(U32, kb, (n + 3 : U32), 125)
    case False{}:
      kb

def commit.f(+lines: U32, hs: HS, +hr: U32, +n: U32, +fold: Bool, +st: U32,
             +sz: U32, sts: Array<U32>, hn: Array<U32>, hb: Array<Nat>, mt: Ct,
             pt: Ct, r: SN) -> TL:
  SN{tx, kb, x} = r
  commit.p(lines, hs, hr, st, sz, sts, hn, hb, mt, tx,
    ct.add(False{}, fold.id(fold, kb, n), pt, 0,
      (n + Bool.pick(U32, fold, 4, 0) : U32), U32.to_nat(sz)))

def commit.m(+lines: U32, hs: HS, kb: Array<U32>, +hr: U32, +ps: U32, +pe: U32,
             +fold: Bool, +st: U32, +sz: U32, sts: Array<U32>, hn: Array<U32>,
             hb: Array<Nat>, pt: Ct, r: SC) -> TL:
  SC{tx, mt} = r
  commit.f(lines, hs, hr, (pe - ps : U32), fold, st, sz, sts, hn, hb, mt, pt,
    copy(True{}, U32.to_nat((pe - ps : U32)), ps, 0, kb, W.byte_at(tx, ps)))

def commit.ip(+lines: U32, kb: Array<U32>, +hr: U32, +ms: U32, +ml: U32,
              +ps: U32, +pe: U32, +fold: Bool, +st: U32, +sz: U32,
              sts: Array<U32>, hn: Array<U32>, hb: Array<Nat>, mt: Ct, pt: Ct,
              r: TS) -> TL:
  TS{tx, hs} = r
  commit.m(lines, hs, kb, hr, ps, pe, fold, st, sz, sts, hn, hb, pt,
    ct.add(True{}, tx, mt, ms, ml, 0n))

# a line counted: its address (il bytes at ls), hour, method (ml bytes at
# ms), path (ps .. pe, then "{id}" if fold, copied into the folded-path
# buffer), status and size
def commit(+ls: U32, +il: U32, +hr: U32, +ms: U32, +ml: U32, +ps: U32,
           +pe: U32, +fold: Bool, +st: U32, +sz: U32, tx: Array<U32>, w: Lw) ->
  TL:
  Lw{+lines, hs, kb, sts, hn, hb, mt, pt} = w
  commit.ip(lines, kb, hr, ms, ml, ps, pe, fold, st, sz, sts, hn, hb, mt, pt,
    set.add(tx, hs, ls, il))

# two bytes, at i and j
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

# the text and a position
type TP is Type:
  TP{tx: Array<U32>, p: U32}

# The C's memchr, a word at a time (as a C library's): in x = w ^ (ch *
# 0x01010101) a byte of w equal to ch is 0, and (x - 0x01010101) & ~x &
# 0x80808080 flags the first such byte exactly (a later flag may be a
# borrow); in the first word the bytes before p are made 0xff, so none is
# flagged or borrows. z0, last and b: whether word q - 1 had no flag,
# whether it was the last word to look at, and where its first flag is; r:
# word q, read (at most one word past the bytes, which the three spare
# words cover)
def wf(fl: Nat, z0: Bool, last: Bool, +q: U32, +e: U32, +pat: U32, +b: U32,
       r: Array<U32> & U32) -> TP:
  match fl z0 last:
    case _ False{} _:
      (tx, w) = r
      TP{tx, Bool.pick(U32, (b < e : U32), b, e)}
    case 1n+k True{} False{}:
      (tx, +w) = r
      +x = (w .^. pat : U32)
      +z = (((x - 16843009) .&. U32.not(x)) .&. 2155905152 : U32)
      wf(k, U32.is_zero(z), U32.is_ge(((q + 1) << 2n : U32), e), (q + 1 : U32),
        e, pat, ((q << 2n) + (U32.from_nat(U32.ctz(z)) >> 3n) : U32),
        Array.get(U32, tx, (q + 1 : U32)))
    case _ _ _:
      (tx, w) = r
      TP{tx, e}

def find.w(+p: U32, +n: U32, +pat: U32, r: Array<U32> & U32) -> TP:
  (tx, +w) = r
  +q = (p >> 2n : U32)
  +e = (p + n : U32)
  +x = ((w .^. pat) .|. (U32.shln(1, U32.to_nat(((p .&. 3) << 3n : U32))) - 1) : U32)
  +z = (((x - 16843009) .&. U32.not(x)) .&. 2155905152 : U32)
  wf(U32.to_nat(((n >> 2n) + 2 : U32)), U32.is_zero(z),
    U32.is_ge(((q + 1) << 2n : U32), e), (q + 1 : U32), e, pat,
    ((q << 2n) + (U32.from_nat(U32.ctz(z)) >> 3n) : U32),
    Array.get(U32, tx, (q + 1 : U32)))

# where ch is among the n bytes at p, else p + n
def find(tx: Array<U32>, +p: U32, +n: U32, +ch: U32) -> TP:
  find.w(p, n, (ch * 16843009 : U32), Array.get(U32, tx, (p >> 2n : U32)))

# the last '/' among the bytes up to p, the first at the fuel's count (the
# byte at p read in r; hit: the one at p + 1 is a '/')
def rslash(fl: Nat, hit: Bool, +p: U32, r: Array<U32> & U32) -> TP:
  match fl hit:
    case 1n+k False{}:
      (tx, +c) = r
      rslash(k, U32.is_eq(c, 47), (p - 1 : U32), W.byte_at(tx, (p - 1 : U32)))
    case _ _:
      (tx, c) = r
      TP{tx, (p + 1 : U32)}

# whether the fuel's count of bytes from p are digits (ok: so far)
def digits(fl: Nat, ok: Bool, +p: U32, r: Array<U32> & U32) -> TB:
  match fl ok:
    case 1n+k True{}:
      (tx, +c) = r
      digits(k, ((c - 48 : U32) < 10 : U32), (p + 1 : U32),
        W.byte_at(tx, (p + 1 : U32)))
    case _ _:
      (tx, c) = r
      TB{tx, ok}

# past the spaces from p
def spaces(fl: Nat, sp: Bool, +p: U32, r: Array<U32> & U32) -> TP:
  match fl sp:
    case 1n+k True{}:
      (tx, +c) = r
      +s = U32.is_eq(c, 32)
      +p2 = Bool.pick(U32, s, (p + 1 : U32), p)
      spaces(k, s, p2, W.byte_at(tx, p2))
    case _ _:
      (tx, c) = r
      TP{tx, p}

# atoi: the digits from p as a number, and where they end
type TN is Type:
  TN{tx: Array<U32>, v: U32, p: U32}

def atoi(fl: Nat, dig: Bool, +p: U32, +acc: U32, r: Array<U32> & U32) -> TN:
  match fl dig:
    case 1n+k True{}:
      (tx, +c) = r
      +d = (c - 48 : U32)
      +isd = (d < 10 : U32)
      +p2 = Bool.pick(U32, isd, (p + 1 : U32), p)
      atoi(k, isd, p2, Bool.pick(U32, isd, (acc * 10 + d : U32), acc),
        W.byte_at(tx, p2))
    case _ _:
      (tx, c) = r
      TN{tx, acc, p}

# The lines so far: the text, what they add up to, and the next line's
# start; LStop once the text is read
type LS is Type:
  LGo{tx: Array<U32>, w: Lw, p: U32}
  LStop{w: Lw}

def ls.of(more: Bool, +p: U32, t: TL) -> LS:
  match more:
    case True{}:
      TL{tx, w} = t
      LGo{tx, w, p}
    case False{}:
      TL{tx, w} = t
      LStop{w}

# One line, its bytes p .. le, taken apart as the C takes it: the address
# up to the first space, the hour from the two digits after the next ':',
# the request after the next '"' up to the one after it (the method up to
# its space, the path up to the next one or a '?', and, if the part after
# its last '/' is all digits, that part folded to {id}), then past the
# spaces the status, and after the next space the size
def ln.size(+ls: U32, +il: U32, +hr: U32, +ms: U32, +ml: U32, +ps: U32,
            +pe: U32, +fold: Bool, +st: U32, +le: U32, +e: U32, w: Lw,
            r: TN) -> LS:
  TN{tx, +sz, q} = r
  ls.of(((le + 1 : U32) < e : U32), (le + 1 : U32),
    commit(ls, il, hr, ms, ml, ps, pe, fold, st, sz, tx, w))

def ln.sp2(+ls: U32, +il: U32, +hr: U32, +ms: U32, +ml: U32, +ps: U32,
           +pe: U32, +fold: Bool, +st: U32, +le: U32, +e: U32, w: Lw,
           t: TP) -> LS:
  TP{tx, +s} = t
  ln.size(ls, il, hr, ms, ml, ps, pe, fold, st, le, e, w,
    atoi(10n, True{}, (s + 1 : U32), 0, W.byte_at(tx, (s + 1 : U32))))

def ln.status(+ls: U32, +il: U32, +hr: U32, +ms: U32, +ml: U32, +ps: U32,
              +pe: U32, +fold: Bool, +le: U32, +e: U32, w: Lw, r: TN) -> LS:
  TN{tx, +st, +a} = r
  ln.sp2(ls, il, hr, ms, ml, ps, pe, fold, st, le, e, w,
    find(tx, a, (le - a : U32), 32))

def ln.after(+ls: U32, +il: U32, +hr: U32, +ms: U32, +ml: U32, +ps: U32,
             +pe: U32, +fold: Bool, +le: U32, +e: U32, w: Lw, t: TP) -> LS:
  TP{tx, +a} = t
  ln.status(ls, il, hr, ms, ml, ps, pe, fold, le, e, w,
    atoi(10n, True{}, a, 0, W.byte_at(tx, a)))

def ln.num(+ls: U32, +il: U32, +hr: U32, +ms: U32, +ml: U32, +ps: U32,
           +pe: U32, +sl: U32, +cl: U32, +le: U32, +e: U32, w: Lw, r: TB) ->
  LS:
  TB{tx, ok} = r
  +fold = ok && ((sl + 1 : U32) < pe : U32)
  ln.after(ls, il, hr, ms, ml, ps, Bool.pick(U32, fold, (sl + 1 : U32), pe),
    fold, le, e, w, spaces(64n, True{}, (cl + 1 : U32),
      W.byte_at(tx, (cl + 1 : U32))))

def ln.slash(+ls: U32, +il: U32, +hr: U32, +ms: U32, +ml: U32, +ps: U32,
             +pe: U32, +cl: U32, +le: U32, +e: U32, w: Lw, t: TP) -> LS:
  TP{tx, +sl} = t
  ln.num(ls, il, hr, ms, ml, ps, pe, sl, cl, le, e, w,
    digits(U32.to_nat((pe - sl - 1 : U32)), True{}, (sl + 1 : U32),
      W.byte_at(tx, (sl + 1 : U32))))

def ln.query(+ls: U32, +il: U32, +hr: U32, +ms: U32, +ml: U32, +ps: U32,
             +cl: U32, +le: U32, +e: U32, w: Lw, t: TP) -> LS:
  TP{tx, +pe} = t
  ln.slash(ls, il, hr, ms, ml, ps, pe, cl, le, e, w,
    rslash(U32.to_nat((pe - ps : U32)), False{}, (pe - 1 : U32),
      W.byte_at(tx, (pe - 1 : U32))))

def ln.pathend(+ls: U32, +il: U32, +hr: U32, +ms: U32, +ml: U32, +cl: U32,
               +le: U32, +e: U32, w: Lw, t: TP) -> LS:
  TP{tx, +pe} = t
  +ps = (ms + ml + 1 : U32)
  ln.query(ls, il, hr, ms, ml, ps, cl, le, e, w,
    find(tx, ps, (pe - ps : U32), 63))

def ln.meth(+ls: U32, +il: U32, +hr: U32, +ms: U32, +cl: U32, +le: U32,
            +e: U32, w: Lw, t: TP) -> LS:
  TP{tx, +me} = t
  ln.pathend(ls, il, hr, ms, (me - ms : U32), cl, le, e, w,
    find(tx, (me + 1 : U32), (cl - me - 1 : U32), 32))

def ln.close(+ls: U32, +il: U32, +hr: U32, +ms: U32, +le: U32, +e: U32, w: Lw,
             t: TP) -> LS:
  TP{tx, +cl} = t
  ln.meth(ls, il, hr, ms, cl, le, e, w, find(tx, ms, (cl - ms : U32), 32))

def ln.req(+ls: U32, +il: U32, +hr: U32, +le: U32, +e: U32, w: Lw, t: TP) ->
  LS:
  TP{tx, +q} = t
  +ms = (q + 1 : U32)
  ln.close(ls, il, hr, ms, le, e, w, find(tx, ms, (le - ms : U32), 34))

def ln.hour(+ls: U32, +sp: U32, +le: U32, +e: U32, w: Lw, r: T2) -> LS:
  T2{tx, +a, +b} = r
  ln.req(ls, (sp - ls : U32), ((a - 48) * 10 + b - 48 : U32), le, e, w,
    find(tx, sp, (le - sp : U32), 34))

def ln.colon(+ls: U32, +sp: U32, +le: U32, +e: U32, w: Lw, t: TP) -> LS:
  TP{tx, +co} = t
  ln.hour(ls, sp, le, e, w, rd2(tx, (co + 1 : U32), (co + 2 : U32)))

def ln.space(+ls: U32, +le: U32, +e: U32, w: Lw, t: TP) -> LS:
  TP{tx, +sp} = t
  ln.colon(ls, sp, le, e, w, find(tx, sp, (le - sp : U32), 58))

def ln.nl(+p: U32, +e: U32, w: Lw, t: TP) -> LS:
  TP{tx, +le} = t
  ln.space(p, le, e, w, find(tx, p, (le - p : U32), 32))

def ln(tx: Array<U32>, w: Lw, +p: U32, +e: U32) -> LS:
  ln.nl(p, e, w, find(tx, p, (e - p : U32), 10))

def lines(fl: Nat, +e: U32, s: LS) -> LS:
  match fl s:
    case 1n+k LGo{tx, w, +p}:
      lines(k, e, ln(tx, w, p, e))
    case _ LGo{tx, w, p}:
      LStop{w}
    case _ LStop{w}:
      LStop{w}

# The report
# ----------

def pad2(+x: U32) -> String:
  SCon{Chr{(48 + x / 10 : U32)}, SCon{Chr{(48 + x % 10 : U32)}, SNil{}}}

def count.le(a: Count, b: Count) -> Bool:
  match a b:
    case Count{k1, n1, b1} Count{k2, n2, b2}:
      String.is_le(k1, k2)

# by count, more first, then by name
def count.before(a: Count, b: Count) -> Bool:
  match a b:
    case Count{k1, +n1, b1} Count{k2, +n2, b2}:
      Nat.is_gt(n1, n2) || (Nat.is_eq(n1, n2) && String.is_le(k1, k2))

def methods.show(cs: List<&2, Count>) -> String:
  match cs:
    case Nil{}:
      ""
    case Con{Count{k, n, b}, t}:
      "method " ++ k ++ " " ++ Nat.show(n) ++ "\n" ++ methods.show(t)

def paths.show(cs: List<&2, Count>) -> String:
  match cs:
    case Nil{}:
      ""
    case Con{Count{k, n, b}, t}:
      "path " ++ k ++ " " ++ Nat.show(n) ++ " " ++ Nat.show(b) ++ "\n"
        ++ paths.show(t)

# the statuses counted, from status i
def statuses.show(xs: List<U32>, +i: U32) -> String:
  match xs:
    case Nil{}:
      ""
    case Con{+n, t}:
      Bool.pick(String, U32.is_zero(n), "",
        "status " ++ U32.show(i) ++ " " ++ U32.show(n) ++ "\n")
        ++ statuses.show(t, (i + 1 : U32))

# hours i .. 23
def hours.show(ns: List<U32>, bs: List<Nat>, +i: U32) -> String:
  match ns bs:
    case Con{+n, t} Con{+b, u}:
      Bool.pick(String, (i < 24 : U32),
        "hour " ++ pad2(i) ++ " " ++ U32.show(n) ++ " " ++ Nat.show(b) ++ "\n",
        "") ++ hours.show(t, u, (i + 1 : U32))
    case _ _:
      ""

def report(w: Lw) -> String:
  Lw{+lines, hs, kb, sts, hn, hb, mt, pt} = w
  HS{ks, ka, kc, kn, cap, +len} = hs
  "lines " ++ U32.show(lines) ++ "\nips " ++ U32.show(len) ++ "\n"
    ++ statuses.show(Array.to_list(~U32, sts), 0)
    ++ methods.show(List.sort(~Count, ~count.le, ct.list(mt)))
    ++ paths.show(List.sort(~Count, ~count.before, ct.list(pt)))
    ++ hours.show(Array.to_list(~U32, hn), Array.to_list(~Nat, hb), 0)

def report.ls(s: LS) -> String:
  match s:
    case LGo{tx, w, p}:
      report(w)
    case LStop{w}:
      report(w)

def run(r: Array<U32> & U32) -> String:
  (tx, +e) = r
  report.ls(lines(U32.to_nat(e), e, ls.of((0 < e : U32), 0,
    TL{tx, Lw{0, HS{Array.new(U32, 10n, 0), Array.new(U32, 16n, 0), 65536, 0, 1024, 0},
      Array.new(U32, 7n, 0), Array.new(U32, 10n, 0), Array.new(U32, 5n, 0),
      Array.new(Nat, 5n, 0n),
      Ct{Array.new(U32, 10n, 0), Array.new(U32, 4n, 0), Array.new(U32, 4n, 0),
        Array.new(Nat, 4n, 0n), 0},
      Ct{Array.new(U32, 12n, 0), Array.new(U32, 6n, 0), Array.new(U32, 6n, 0),
        Array.new(Nat, 6n, 0n), 0}}})))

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
    IO.write(run(text))
