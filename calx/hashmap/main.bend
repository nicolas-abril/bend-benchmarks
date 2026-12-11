# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/hashmap/hashmap.c;
# deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# hashmap: hashmap.c's two open-addressing hash maps, linear probing,
# doubled at half full. An integer map: n keys (the first n 64-bit
# integers of DIR/ints.bin) inserted with their index as value, the first
# 2n looked up (half of them missing), every other key of the first n
# removed (a tombstone), the first n looked up again and the values left
# summed. A string map (FNV-1a): the first half of DIR/strings.txt's lines
# inserted with their index, all of them looked up. Prints `inserted`,
# `found`, `left` and `strings` lines as hashmap.c does. The files are read
# with byte-words (four bytes a word, little-endian), so a 64-bit key is
# the low and high U32 halves at words 2i and 2i + 1 of ints.bin's array,
# and the strings are strings.txt's bytes, each '\n' made a 0 as
# hashmap.c does, words[i] their offsets; the string map's slots are three
# arrays (key offset, length, value), keys pointing into the text.
# Usage, as hashmap.c: hashmap DIR N (calx: N = 2000000 on
# inputs numbers 5000000 1000000 DIR).

import Base
import ../../tools/lib/byte-words/words.bend as W
import ../../tools/lib/byte-words/io.bend as WIO

# A 64-bit word: its high and low halves
type W is Data:
  W{hi: U32, lo: U32}

# The lines of strings.txt, as the C splits them (strchr for each '\n',
# made a 0; a 0 byte ends the text): offs[i] where line i starts (the C's
# char *[], grown by doubling from 1,024) and how many there are. st: 1 at
# a line's start, 0 inside one, 2 once a 0 byte was met
type LS is Type:
  LS{tx: Array<U32>, offs: Array<U32>, cap: U32, n: U32, st: U32}

def ocopy(c: Nat, +i: U32, dst: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  match c:
    case 0n:
      (src, x) = r
      dst
    case 1n+q:
      (src, +x) = r
      ocopy(q, (i + 1 : U32), Array.set(U32, dst, i, x), Array.get(U32, src, (i + 1 : U32)))

# offs[n] = i, offs doubled first when full
def opush(full: Bool, +i: U32, s: LS) -> LS:
  match full:
    case True{}:
      LS{tx, offs, +cap, +n, +st} = s
      LS{tx, Array.set(U32, ocopy(U32.to_nat(n), 0,
        Array.new(U32, (U32.log2(cap) + 1n : Nat), 0), Array.get(U32, offs, 0)), n, i),
        (2 * cap : U32), (n + 1 : U32), st}
    case False{}:
      LS{tx, offs, +cap, +n, +st} = s
      LS{tx, Array.set(U32, offs, n, i), cap, (n + 1 : U32), st}

def lpush(go: Bool, +i: U32, s: LS) -> LS:
  match go:
    case True{}:
      LS{tx, offs, +cap, +n, +st} = s
      opush(U32.is_eq(n, cap), i, LS{tx, offs, cap, n, st})
    case False{}:
      s

# byte i made a 0: its word read, the byte cleared, written back
def put0.w(+q: U32, +sh: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +w) = r
  Array.set(U32, a, q, (w .&. (U32.shln(255, U32.to_nat(sh)) .^. 4294967295) : U32))

def put0(nl: Bool, tx: Array<U32>, +i: U32) -> Array<U32>:
  match nl:
    case True{}:
      put0.w((i >> 2n : U32), ((i .&. 3) << 3n : U32), Array.get(U32, tx, (i >> 2n : U32)))
    case False{}:
      tx

# byte i, c: a line starts at it if the last was a '\n'; a '\n' becomes 0
def lstep.c(+i: U32, offs: Array<U32>, +cap: U32, +n: U32, +st: U32,
            r: Array<U32> & U32) -> LS:
  (tx, +c) = r
  +stop = U32.is_eq(st, 2) || U32.is_zero(c)
  +nl = U32.is_eq(c, 10)
  lpush(Bool.not(stop) && U32.is_eq(st, 1), i,
    LS{put0(nl, tx, i), offs, cap, n,
      Bool.pick(U32, stop, 2, Bool.pick(U32, nl, 1, 0))})

def lstep(+i: U32, s: LS) -> LS:
  LS{tx, offs, +cap, +n, +st} = s
  lstep.c(i, offs, cap, n, st, W.byte_at(tx, i))

def lines.go(f: Nat, +i: U32, s: LS) -> LS:
  match f:
    case 0n:
      s
    case 1n+q:
      lines.go(q, (i + 1 : U32), lstep(i, s))

# the text's size bytes split
def lines.of(r: Array<U32> & U32) -> LS:
  (tx, +size) = r
  lines.go(U32.to_nat(size), 0, LS{tx, Array.new(U32, 10n, 0), 1024, 0, 1})

# the high half of a 32 x 32-bit product, from 16-bit halves
def mulhi(+a: U32, +b: U32) -> U32:
  +a0 = (a .&. 65535 : U32)
  +a1 = (a >> 16n : U32)
  +b0 = (b .&. 65535 : U32)
  +b1 = (b >> 16n : U32)
  +p01 = (a0 * b1 : U32)
  +p10 = (a1 * b0 : U32)
  +mid = (((a0 * b0 : U32) >> 16n) + (p01 .&. 65535) + (p10 .&. 65535) : U32)
  (a1 * b1 + (p01 >> 16n) + (p10 >> 16n) + (mid >> 16n) : U32)

# The integer map
# ---------------

# Slots of four U32 cells: state (0 empty, 1 full, 2 gone), the key's high
# and low halves, the value
type IM is Type:
  IM{a: Array<U32>, cap: U32, len: U32, used: U32}

def NONE() -> U32:
  4294967295

# home: bits 32 and up of the low 64 bits of key * 0x9E3779B97F4A7C15
def home(+kh: U32, +kl: U32, +cap: U32) -> U32:
  ((mulhi(kl, 2135587861) + kl * 2654435769 + kh * 2135587861) .&. (cap - 1) : U32)

# What a probe finds at slot i: empty, the key, a tombstone, another key
type Pr is Type:
  PEmpty{a: Array<U32>, i: U32}
  PHit{a: Array<U32>, i: U32}
  PGone{a: Array<U32>, i: U32}
  PNext{a: Array<U32>, i: U32}

def look.c(a: Array<U32>, +i: U32, hit: Bool, gone: Bool) -> Pr:
  match hit gone:
    case True{} _:
      PHit{a, i}
    case False{} True{}:
      PGone{a, i}
    case False{} False{}:
      PNext{a, i}

def look.l(+i: U32, +kh: U32, +kl: U32, +st: U32, +sh: U32,
           r: Array<U32> & U32) -> Pr:
  (a, +sl) = r
  look.c(a, i, Bool.and(U32.is_eq(st, 1), Bool.and(U32.is_eq(sh, kh), U32.is_eq(sl, kl))),
    U32.is_eq(st, 2))

def look.h(+i: U32, +kh: U32, +kl: U32, +st: U32, r: Array<U32> & U32) -> Pr:
  (a, +sh) = r
  look.l(i, kh, kl, st, sh, Array.get(U32, a, (4 * i + 2 : U32)))

def look.e(a: Array<U32>, +i: U32, +kh: U32, +kl: U32, +st: U32, e: Bool) -> Pr:
  match e:
    case True{}:
      PEmpty{a, i}
    case False{}:
      look.h(i, kh, kl, st, Array.get(U32, a, (4 * i + 1 : U32)))

def look.s(+i: U32, +kh: U32, +kl: U32, r: Array<U32> & U32) -> Pr:
  (a, +st) = r
  look.e(a, i, kh, kl, st, U32.is_zero(st))

# slot i: its state, then its key unless it is empty
def look(a: Array<U32>, +i: U32, +kh: U32, +kl: U32) -> Pr:
  look.s(i, kh, kl, Array.get(U32, a, (4 * i : U32)))

# Where a probe stops: the key's slot (found) or the first empty one, and
# the first tombstone passed (NONE if none)
type Res is Type:
  Res{a: Array<U32>, i: U32, found: Bool, gone: U32}

# fuel: one more than the slots, a bound on the probe's length
def probe(fuel: Nat, p: Pr, +mask: U32, +kh: U32, +kl: U32, +gone: U32) -> Res:
  match fuel p:
    case _ PEmpty{a, i}:
      Res{a, i, False{}, gone}
    case _ PHit{a, i}:
      Res{a, i, True{}, gone}
    case 0n PGone{a, i}:
      Res{a, i, False{}, gone}
    case 0n PNext{a, i}:
      Res{a, i, False{}, gone}
    case 1n+f PGone{a, +i}:
      probe(f, look(a, ((i + 1) .&. mask : U32), kh, kl), mask, kh, kl,
        Bool.pick(U32, U32.is_eq(gone, NONE()), i, gone))
    case 1n+f PNext{a, +i}:
      probe(f, look(a, ((i + 1) .&. mask : U32), kh, kl), mask, kh, kl, gone)

def fuel(+cap: U32) -> Nat:
  (U32.to_nat(cap) + 1n : Nat)

def search(a: Array<U32>, +cap: U32, +kh: U32, +kl: U32) -> Res:
  probe(fuel(cap), look(a, home(kh, kl, cap), kh, kl), (cap - 1 : U32), kh, kl, NONE())

def put(a: Array<U32>, +j: U32, +st: U32, +kh: U32, +kl: U32, +v: U32) ->
  Array<U32>:
  +b = (4 * j : U32)
  a = Array.set(U32, a, b, st)
  a = Array.set(U32, a, (b + 1 : U32), kh)
  a = Array.set(U32, a, (b + 2 : U32), kl)
  Array.set(U32, a, (b + 3 : U32), v)

# int_grow: twice the slots unless most are tombstones, every full slot
# moved to the first empty slot from its home, used = len
type Sl is Type:
  Sl{a: Array<U32>, st: U32, kh: U32, kl: U32, v: U32}

def slot.v(+st: U32, +kh: U32, +kl: U32, r: Array<U32> & U32) -> Sl:
  (a, +v) = r
  Sl{a, st, kh, kl, v}

def slot.l(+i: U32, +st: U32, +kh: U32, r: Array<U32> & U32) -> Sl:
  (a, +kl) = r
  slot.v(st, kh, kl, Array.get(U32, a, (4 * i + 3 : U32)))

def slot.h(+i: U32, +st: U32, r: Array<U32> & U32) -> Sl:
  (a, +kh) = r
  slot.l(i, st, kh, Array.get(U32, a, (4 * i + 2 : U32)))

def slot.s(+i: U32, r: Array<U32> & U32) -> Sl:
  (a, +st) = r
  slot.h(i, st, Array.get(U32, a, (4 * i + 1 : U32)))

def slot(a: Array<U32>, +i: U32) -> Sl:
  slot.s(i, Array.get(U32, a, (4 * i : U32)))

def place.at(+cap: U32, +len: U32, +used: U32, +kh: U32, +kl: U32, +v: U32,
             r: Res) -> IM:
  Res{a, +i, f, g} = r
  IM{put(a, i, 1, kh, kl, v), cap, len, used}

def place(m: IM, +kh: U32, +kl: U32, +v: U32) -> IM:
  IM{a, +cap, +len, +used} = m
  place.at(cap, len, used, kh, kl, v, search(a, cap, kh, kl))

def move.if(full: Bool, m: IM, +kh: U32, +kl: U32, +v: U32) -> IM:
  match full:
    case True{}:
      place(m, kh, kl, v)
    case False{}:
      m

type Mv is Type:
  Mv{old: Array<U32>, m: IM}

def move.slot(m: IM, s: Sl) -> Mv:
  Sl{old, +st, +kh, +kl, +v} = s
  Mv{old, move.if(U32.is_eq(st, 1), m, kh, kl, v)}

def move(c: Nat, +i: U32, s: Mv) -> IM:
  match c:
    case 0n:
      Mv{old, m} = s
      m
    case 1n+p:
      Mv{old, m} = s
      move(p, (i + 1 : U32), move.slot(m, slot(old, i)))

def grow(m: IM) -> IM:
  IM{a, +cap, +len, +used} = m
  +nc = Bool.pick(U32, (len * 4 > cap : U32), (cap * 2 : U32), cap)
  move(U32.to_nat(cap), 0,
    Mv{a, IM{Array.new(U32, (U32.log2(nc) + 2n : Nat), 0), nc, len, len}})

def grow.if(big: Bool, m: IM) -> IM:
  match big:
    case True{}:
      grow(m)
    case False{}:
      m

def insert.new(a: Array<U32>, +cap: U32, +len: U32, +used: U32, +i: U32,
               +gone: U32, +kh: U32, +kl: U32, +v: U32) -> IM:
  +fresh = U32.is_eq(gone, NONE())
  +u = (used + Bool.to_u32(fresh) : U32)
  grow.if((u * 2 > cap : U32),
    IM{put(a, Bool.pick(U32, fresh, i, gone), 1, kh, kl, v), cap, (len + 1 : U32), u})

def insert.at(+cap: U32, +len: U32, +used: U32, +kh: U32, +kl: U32, +v: U32,
              r: Res) -> IM:
  Res{a, +i, found, +gone} = r
  match found:
    case True{}:
      IM{Array.set(U32, a, (4 * i + 3 : U32), v), cap, len, used}
    case False{}:
      insert.new(a, cap, len, used, i, gone, kh, kl, v)

# int_insert: a key already there gets the new value; a new one goes in the
# first tombstone passed, else in the empty slot that ended the probe
def insert(m: IM, +kh: U32, +kl: U32, +v: U32) -> IM:
  IM{a, +cap, +len, +used} = m
  insert.at(cap, len, used, kh, kl, v, search(a, cap, kh, kl))

# int_find: the map, the slot and whether the key is there
type Fd is Type:
  Fd{m: IM, i: U32, found: Bool}

def find.at(+cap: U32, +len: U32, +used: U32, r: Res) -> Fd:
  Res{a, +i, found, g} = r
  Fd{IM{a, cap, len, used}, i, found}

def find(m: IM, +kh: U32, +kl: U32) -> Fd:
  IM{a, +cap, +len, +used} = m
  find.at(cap, len, used, search(a, cap, kh, kl))

# The passes over the keys: ints[2i + 1], ints[2i] is key i (high, low)
type Ps is Type:
  Ps{ints: Array<U32>, m: IM, hits: Nat, sum: Nat}

type K is Type:
  K{ints: Array<U32>, kh: U32, kl: U32}

def key.l(+kh: U32, r: Array<U32> & U32) -> K:
  (ints, +kl) = r
  K{ints, kh, kl}

def key.h(+i: U32, r: Array<U32> & U32) -> K:
  (ints, +kh) = r
  key.l(kh, Array.get(U32, ints, (2 * i : U32)))

def key(ints: Array<U32>, +i: U32) -> K:
  key.h(i, Array.get(U32, ints, (2 * i + 1 : U32)))

def ins.key(m: IM, +i: U32, k: K) -> Ps:
  K{ints, +kh, +kl} = k
  Ps{ints, insert(m, kh, kl, i), 0n, 0n}

def ins(c: Nat, +i: U32, s: Ps) -> Ps:
  match c:
    case 0n:
      s
    case 1n+p:
      Ps{ints, m, h, x} = s
      ins(p, (i + 1 : U32), ins.key(m, i, key(ints, i)))

def val.at(ints: Array<U32>, +hits: Nat, +sum: Nat, +cap: U32, +len: U32,
           +used: U32, r: Array<U32> & U32) -> Ps:
  (a, +v) = r
  Ps{ints, IM{a, cap, len, used}, (hits + 1n : Nat), (sum + U32.to_nat(v) : Nat)}

def get.hit(ints: Array<U32>, +hits: Nat, +sum: Nat, m: IM, +i: U32) -> Ps:
  IM{a, +cap, +len, +used} = m
  val.at(ints, hits, sum, cap, len, used, Array.get(U32, a, (4 * i + 3 : U32)))

def get.fd(ints: Array<U32>, +hits: Nat, +sum: Nat, f: Fd) -> Ps:
  Fd{m, +i, found} = f
  match found:
    case True{}:
      get.hit(ints, hits, sum, m, i)
    case False{}:
      Ps{ints, m, hits, sum}

def get.key(m: IM, +hits: Nat, +sum: Nat, k: K) -> Ps:
  K{ints, +kh, +kl} = k
  get.fd(ints, hits, sum, find(m, kh, kl))

# keys i .. i + c - 1 looked up: hits and the sum of their values
def get(c: Nat, +i: U32, s: Ps) -> Ps:
  match c:
    case 0n:
      s
    case 1n+p:
      Ps{ints, m, +h, +x} = s
      get(p, (i + 1 : U32), get.key(m, h, x, key(ints, i)))

# int_remove: the key's slot becomes a tombstone
def del.hit(ints: Array<U32>, m: IM, +i: U32) -> Ps:
  IM{a, +cap, +len, +used} = m
  Ps{ints, IM{Array.set(U32, a, (4 * i : U32), 2), cap, (len - 1 : U32), used}, 0n, 0n}

def del.fd(ints: Array<U32>, f: Fd) -> Ps:
  Fd{m, +i, found} = f
  match found:
    case True{}:
      del.hit(ints, m, i)
    case False{}:
      Ps{ints, m, 0n, 0n}

def del.key(m: IM, k: K) -> Ps:
  K{ints, +kh, +kl} = k
  del.fd(ints, find(m, kh, kl))

# keys 0, 2, 4, .. (c of them) removed
def del(c: Nat, +i: U32, s: Ps) -> Ps:
  match c:
    case 0n:
      s
    case 1n+p:
      Ps{ints, m, h, x} = s
      del(p, (i + 2 : U32), del.key(m, key(ints, i)))

# the values of the full slots
type Tot is Type:
  Tot{a: Array<U32>, sum: Nat}

def tot.slot(+sum: Nat, s: Sl) -> Tot:
  Sl{a, +st, kh, kl, +v} = s
  Tot{a, (sum + Bool.pick(Nat, U32.is_eq(st, 1), U32.to_nat(v), 0n) : Nat)}

def tot(c: Nat, +i: U32, t: Tot) -> Tot:
  match c:
    case 0n:
      t
    case 1n+p:
      Tot{a, +sum} = t
      tot(p, (i + 1 : U32), tot.slot(sum, slot(a, i)))

def tot.sum(t: Tot) -> Nat:
  Tot{a, sum} = t
  sum

# The string map
# --------------

# StrSlot's fields as three arrays: the key (its offset in tx plus 1, 0 for
# an empty slot), its length and its value; cap slots, len keys. A key
# points into tx (the C copies it into a malloc'd string).
type HM is Type:
  HM{ks: Array<U32>, ls: Array<U32>, vs: Array<U32>, cap: U32, len: U32}

# strlen: the bytes from p up to the 0 (at most f)
type TL is Type:
  TL{tx: Array<U32>, n: U32}

type TZ is Type:
  TZ{tx: Array<U32>, z: Bool}

def rdz(r: Array<U32> & U32) -> TZ:
  (tx, +c) = r
  TZ{tx, U32.is_zero(c)}

def slen(f: Nat, t: TZ, +p: U32, +n: U32) -> TL:
  match f t:
    case _ TZ{tx, True{}}:
      TL{tx, n}
    case 0n TZ{tx, False{}}:
      TL{tx, n}
    case 1n+g TZ{tx, False{}}:
      slen(g, rdz(W.byte_at(tx, (p + 1 : U32))), (p + 1 : U32), (n + 1 : U32))

def strlen(tx: Array<U32>, +p: U32) -> TL:
  slen(4294967295n, rdz(W.byte_at(tx, p)), p, 0)

# FNV-1a's low 32 bits over the k bytes at i: the low bits of the 64-bit
# hash depend only on the low bits of its offset basis (0xcbf29ce484222325)
# and prime (0x100000001b3)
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

def hash(tx: Array<U32>, +st: U32, +wl: U32) -> TH:
  fnvr(U32.to_nat(wl), 2216829733, st, W.byte_at(tx, st))

# memcmp: whether the k bytes at i and j are equal (the pair at i, j read
# in r)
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

# What a probe finds at slot at: empty, the key (same length, same bytes),
# or another key
type Pb is Type:
  QEmpty{tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, vs: Array<U32>, at: U32}
  QHit{tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, vs: Array<U32>, at: U32}
  QNext{tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, vs: Array<U32>, at: U32}

def slook.h(eq: Bool, tx: Array<U32>, ks: Array<U32>, ls: Array<U32>,
           vs: Array<U32>, +at: U32) -> Pb:
  match eq:
    case True{}:
      QHit{tx, ks, ls, vs, at}
    case False{}:
      QNext{tx, ks, ls, vs, at}

def slook.r(ks: Array<U32>, ls: Array<U32>, vs: Array<U32>, +at: U32, tb: TB) -> Pb:
  TB{tx, eq} = tb
  slook.h(eq, tx, ks, ls, vs, at)

def slook.q(same: Bool, tx: Array<U32>, ks: Array<U32>, ls: Array<U32>,
           vs: Array<U32>, +at: U32, +st: U32, +wl: U32, +k: U32) -> Pb:
  match same:
    case True{}:
      slook.r(ks, ls, vs, at, req(U32.to_nat(wl), True{}, (k - 1 : U32), st,
        rd2(tx, (k - 1 : U32), st)))
    case False{}:
      QNext{tx, ks, ls, vs, at}

def slook.l(tx: Array<U32>, ks: Array<U32>, vs: Array<U32>, +at: U32, +st: U32,
           +wl: U32, +k: U32, r: Array<U32> & U32) -> Pb:
  (ls, +l) = r
  slook.q(U32.is_eq(l, wl), tx, ks, ls, vs, at, st, wl, k)

def slook.e(e: Bool, tx: Array<U32>, ks: Array<U32>, ls: Array<U32>,
           vs: Array<U32>, +at: U32, +st: U32, +wl: U32, +k: U32) -> Pb:
  match e:
    case True{}:
      QEmpty{tx, ks, ls, vs, at}
    case False{}:
      slook.l(tx, ks, vs, at, st, wl, k, Array.get(U32, ls, at))

def slook.k(tx: Array<U32>, ls: Array<U32>, vs: Array<U32>, +at: U32, +st: U32,
           +wl: U32, r: Array<U32> & U32) -> Pb:
  (ks, +k) = r
  slook.e(U32.is_zero(k), tx, ks, ls, vs, at, st, wl, k)

# slot at, for the wl bytes at st
def slook(tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, vs: Array<U32>,
         +at: U32, +st: U32, +wl: U32) -> Pb:
  slook.k(tx, ls, vs, at, st, wl, Array.get(U32, ks, at))

# the probe: on from the home slot until the key or an empty slot (fuel:
# one more than the slots)
def hprobe(f: Nat, p: Pb, +mask: U32, +st: U32, +wl: U32) -> Pb:
  match f p:
    case _ QEmpty{tx, ks, ls, vs, at}:
      QEmpty{tx, ks, ls, vs, at}
    case _ QHit{tx, ks, ls, vs, at}:
      QHit{tx, ks, ls, vs, at}
    case 0n QNext{tx, ks, ls, vs, at}:
      QNext{tx, ks, ls, vs, at}
    case 1n+g QNext{tx, ks, ls, vs, +at}:
      hprobe(g, slook(tx, ks, ls, vs, ((at + 1) .&. mask : U32), st, wl), mask, st, wl)

# The doubling: every key moved to the first empty slot from its home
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
  MV{tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, vs: Array<U32>, hm: HM}

def mv.put(+k: U32, +l: U32, +v: U32, tx: Array<U32>, ks: Array<U32>,
           ls: Array<U32>, vs: Array<U32>, +ncap: U32, +nlen: U32,
           nls: Array<U32>, nvs: Array<U32>, r: EF) -> MV:
  EF{nks, +at, e} = r
  MV{tx, ks, ls, vs, HM{Array.set(U32, nks, at, k), Array.set(U32, nls, at, l),
    Array.set(U32, nvs, at, v), ncap, nlen}}

def mv.h(+k: U32, +l: U32, +v: U32, ks: Array<U32>, ls: Array<U32>,
         vs: Array<U32>, hm: HM, th: TH) -> MV:
  HM{nks, nls, nvs, +ncap, +nlen} = hm
  TH{tx, +h} = th
  mv.put(k, l, v, tx, ks, ls, vs, ncap, nlen, nls, nvs,
    efind(fuel(ncap), ef(nks, (h .&. (ncap - 1) : U32)), (ncap - 1 : U32)))

def mv.c(+k: U32, +l: U32, tx: Array<U32>, ks: Array<U32>, ls: Array<U32>,
         hm: HM, r: Array<U32> & U32) -> MV:
  (vs, +v) = r
  mv.h(k, l, v, ks, ls, vs, hm, hash(tx, (k - 1 : U32), l))

def mv.l(+j: U32, +k: U32, tx: Array<U32>, ks: Array<U32>, vs: Array<U32>,
         hm: HM, r: Array<U32> & U32) -> MV:
  (ls, +l) = r
  mv.c(k, l, tx, ks, ls, hm, Array.get(U32, vs, j))

def mv.e(e: Bool, +j: U32, +k: U32, tx: Array<U32>, ks: Array<U32>,
         ls: Array<U32>, vs: Array<U32>, hm: HM) -> MV:
  match e:
    case True{}:
      MV{tx, ks, ls, vs, hm}
    case False{}:
      mv.l(j, k, tx, ks, vs, hm, Array.get(U32, ls, j))

def mv.k(+j: U32, tx: Array<U32>, ls: Array<U32>, vs: Array<U32>, hm: HM,
         r: Array<U32> & U32) -> MV:
  (ks, +k) = r
  mv.e(U32.is_zero(k), j, k, tx, ks, ls, vs, hm)

def mv.one(+j: U32, s: MV) -> MV:
  MV{tx, ks, ls, vs, hm} = s
  mv.k(j, tx, ls, vs, hm, Array.get(U32, ks, j))

def mv(c: Nat, +j: U32, s: MV) -> XH:
  match c:
    case 0n:
      MV{tx, ks, ls, vs, hm} = s
      XH{tx, hm}
    case 1n+q:
      mv(q, (j + 1 : U32), mv.one(j, s))

def sgrow(tx: Array<U32>, hm: HM) -> XH:
  HM{ks, ls, vs, +cap, +len} = hm
  +nc = (cap * 2 : U32)
  +d = U32.log2(nc)
  mv(U32.to_nat(cap), 0, MV{tx, ks, ls, vs,
    HM{Array.new(U32, d, 0), Array.new(U32, d, 0), Array.new(U32, d, 0), nc, len}})

def sgrow.if(big: Bool, tx: Array<U32>, hm: HM) -> XH:
  match big:
    case True{}:
      sgrow(tx, hm)
    case False{}:
      XH{tx, hm}

# The passes over the strings: the text, words, the map, hits and the sum
type ST is Type:
  ST{tx: Array<U32>, ws: Array<U32>, hm: HM, hits: Nat, sum: Nat}

def st.of(ws: Array<U32>, +h: Nat, +x: Nat, r: XH) -> ST:
  XH{tx, hm} = r
  ST{tx, ws, hm, h, x}

# words[i] inserted with value i: a key already there gets the new value; a
# new one goes in the empty slot that ended the probe, the map doubled once
# more than half full
def sins.r(+i: U32, ws: Array<U32>, +w: U32, +wl: U32, +cap: U32, +n: U32,
           p: Pb) -> ST:
  match p:
    case QHit{tx, ks, ls, vs, +at}:
      ST{tx, ws, HM{ks, ls, Array.set(U32, vs, at, i), cap, n}, 0n, 0n}
    case QEmpty{tx, ks, ls, vs, +at}:
      +l = (n + 1 : U32)
      st.of(ws, 0n, 0n, sgrow.if((l * 2 > cap : U32), tx,
        HM{Array.set(U32, ks, at, (w + 1 : U32)), Array.set(U32, ls, at, wl),
          Array.set(U32, vs, at, i), cap, l}))
    case QNext{tx, ks, ls, vs, at}:
      ST{tx, ws, HM{ks, ls, vs, cap, n}, 0n, 0n}

def sins.h(+i: U32, ws: Array<U32>, hm: HM, +w: U32, +wl: U32, th: TH) -> ST:
  HM{ks, ls, vs, +cap, +n} = hm
  TH{tx, +h} = th
  sins.r(i, ws, w, wl, cap, n, hprobe(fuel(cap),
    slook(tx, ks, ls, vs, (h .&. (cap - 1) : U32), w, wl), (cap - 1 : U32), w, wl))

def sins.l(+i: U32, ws: Array<U32>, hm: HM, +w: U32, r: TL) -> ST:
  TL{tx, +wl} = r
  sins.h(i, ws, hm, w, wl, hash(tx, w, wl))

def sins.w(+i: U32, tx: Array<U32>, hm: HM, r: Array<U32> & U32) -> ST:
  (ws, +w) = r
  sins.l(i, ws, hm, w, strlen(tx, w))

# words i .. i + c - 1 inserted
def sins(c: Nat, +i: U32, s: ST) -> ST:
  match c:
    case 0n:
      s
    case 1n+q:
      ST{tx, ws, hm, h, x} = s
      sins(q, (i + 1 : U32), sins.w(i, tx, hm, Array.get(U32, ws, i)))

# words[i] looked up: on a hit, its value summed
def sget.v(tx: Array<U32>, ws: Array<U32>, ks: Array<U32>, ls: Array<U32>,
           +cap: U32, +n: U32, +h: Nat, +x: Nat, r: Array<U32> & U32) -> ST:
  (vs, +v) = r
  ST{tx, ws, HM{ks, ls, vs, cap, n}, (h + 1n : Nat), (x + U32.to_nat(v) : Nat)}

def sget.r(ws: Array<U32>, +cap: U32, +n: U32, +h: Nat, +x: Nat, p: Pb) -> ST:
  match p:
    case QHit{tx, ks, ls, vs, +at}:
      sget.v(tx, ws, ks, ls, cap, n, h, x, Array.get(U32, vs, at))
    case QEmpty{tx, ks, ls, vs, at}:
      ST{tx, ws, HM{ks, ls, vs, cap, n}, h, x}
    case QNext{tx, ks, ls, vs, at}:
      ST{tx, ws, HM{ks, ls, vs, cap, n}, h, x}

def sget.h(ws: Array<U32>, hm: HM, +h: Nat, +x: Nat, +w: U32, +wl: U32,
           th: TH) -> ST:
  HM{ks, ls, vs, +cap, +n} = hm
  TH{tx, +hv} = th
  sget.r(ws, cap, n, h, x, hprobe(fuel(cap),
    slook(tx, ks, ls, vs, (hv .&. (cap - 1) : U32), w, wl), (cap - 1 : U32), w, wl))

def sget.l(ws: Array<U32>, hm: HM, +h: Nat, +x: Nat, +w: U32, r: TL) -> ST:
  TL{tx, +wl} = r
  sget.h(ws, hm, h, x, w, wl, hash(tx, w, wl))

def sget.w(tx: Array<U32>, hm: HM, +h: Nat, +x: Nat, r: Array<U32> & U32) -> ST:
  (ws, +w) = r
  sget.l(ws, hm, h, x, w, strlen(tx, w))

# words i .. i + c - 1 looked up
def sget(c: Nat, +i: U32, s: ST) -> ST:
  match c:
    case 0n:
      s
    case 1n+q:
      ST{tx, ws, hm, +h, +x} = s
      sget(q, (i + 1 : U32), sget.w(tx, hm, h, x, Array.get(U32, ws, i)))

# The program
# -----------

def show.st(s: ST) -> String:
  ST{tx, ws, hm, +hits, +sum} = s
  HM{ks, ls, vs, cap, +len} = hm
  "strings " ++ U32.show(len) ++ " " ++ Nat.show(hits) ++ " " ++ Nat.show(sum) ++ "\n"

def run.st(+ns: Nat, s: ST) -> String:
  ST{tx, ws, hm, h, x} = s
  show.st(sget(ns, 0, sins((ns / 2n : Nat), 0, ST{tx, ws, hm, 0n, 0n})))

def run.strs(g: LS) -> String:
  LS{tx, ws, cap, +n, st} = g
  run.st(U32.to_nat(n), ST{tx, ws, HM{Array.new(U32, 4n, 0), Array.new(U32, 4n, 0),
    Array.new(U32, 4n, 0), 16, 0}, 0n, 0n})

def show.left(+len: U32, +hits: Nat, t: Tot) -> String:
  "left " ++ U32.show(len) ++ " " ++ Nat.show(hits) ++ " " ++ Nat.show(tot.sum(t)) ++ "\n"

# the second lookup's hits, the values left
def run.left(s: Ps) -> String:
  Ps{ints, m, +hits, x} = s
  IM{a, +cap, +len, +used} = m
  show.left(len, hits, tot(U32.to_nat(cap), 0, Tot{a, 0n}))

# after the first lookup: every other key removed, the first n looked up
def run.found(+n: Nat, s: Ps) -> String:
  Ps{ints, m, +hits, +sum} = s
  IM{a, +cap, +len, +used} = m
  "inserted " ++ U32.show(len) ++ "\nfound " ++ Nat.show(hits) ++ " " ++ Nat.show(sum)
    ++ "\n" ++ run.left(get(n, 0,
      del((n / 2n : Nat), 0, Ps{ints, IM{a, cap, len, used}, 0n, 0n})))

# atol: the leading decimal digits
def atol(s: String, +acc: Nat) -> Nat:
  match s:
    case SNil{}:
      acc
    case SCon{Chr{+c}, t}:
      Bool.pick(Nat, (c >= 48 : U32) && (c <= 57 : U32),
        atol(t, (acc * 10n + U32.to_nat((c - 48 : U32)) : Nat)), acc)

# the integer passes on the first 2n numbers of ints.bin
def run.ints(+n: Nat, r: Array<U32> & U32) -> String:
  (ints, size) = r
  run.found(n, get((2n * n : Nat), 0,
      ins(n, 0, Ps{ints, IM{[0 : U32^6n], 16, 0, 0}, 0n, 0n})))

def run.io(+dir: String, +n: Nat) -> IO(Unit):
  do IO<Unit>:
    ib : Array<U32> & U32 <- WIO.read(dir ++ "/ints.bin")
    +ints : String = run.ints(n, ib)
    tb : Array<U32> & U32 <- WIO.read(dir ++ "/strings.txt")
    IO.write(ints ++ run.strs(lines.of(tb)))

# argv[1] and argv[2]
def main.args(args: List<String>) -> IO(Unit):
  match args:
    case _ <> dir <> n <> _:
      run.io(dir, atol(n, 0n))
    case _:
      IO.die(Unit, 1, "usage: hashmap DIR N")

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    main.args(args)
