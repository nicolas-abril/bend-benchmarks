# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/hashmap/hashmap.c,
# its input generated in the program by bench/inputs.calx's numbers
# generator; deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# hashmap: hashmap.c's two open-addressing hash maps, linear probing, doubled
# at half full. An integer map: n keys (the first n of the numbers input's
# 63-bit integers) inserted with their index as value, the first 2n looked
# up (half of them missing), every other key of the first n removed (a
# tombstone), the first n looked up again and the values left summed. A
# string map (FNV-1a): the first half of the input's strings inserted with
# their index, all of them looked up. Prints `inserted`, `found`, `left` and
# `strings` lines as hashmap.c does. n = 2,000,000 times the length of IO.args,
# the input 5n / 2 integers and n / 2 strings (calx's size: n = 2,000,000 on 5,000,000
# and 1,000,000). A 64-bit key is its high and low U32 halves.

import Base

# A 64-bit word: its high and low halves
type W is Data:
  W{hi: U32, lo: U32}

# The generator: xorshift64*
# ---------------------------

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

# the state's three xor-shifts: s ^= s >> 12; s ^= s << 25; s ^= s >> 27
def step(s: W) -> W:
  W{+h0, +l0} = s
  +l1 = (l0 .^. ((l0 >> 12n) .|. (h0 << 20n)) : U32)
  +h1 = (h0 .^. (h0 >> 12n) : U32)
  +h2 = (h1 .^. ((h1 << 25n) .|. (l1 >> 7n)) : U32)
  +l2 = (l1 .^. (l1 << 25n) : U32)
  +l3 = (l2 .^. ((l2 >> 27n) .|. (h2 << 5n)) : U32)
  +h3 = (h2 .^. (h2 >> 27n) : U32)
  W{h3, l3}

# the output for a stepped state: the state times 0x2545F4914F6CDD1D
def out(s: W) -> W:
  W{+h, +l} = s
  W{(mulhi(l, 1332534557) + l * 625341585 + h * 1332534557 : U32),
    (l * 1332534557 : U32)}

def shr11(x: W) -> W:
  W{+h, +l} = x
  W{(h >> 11n : U32), ((l >> 11n) .|. (h << 21n) : U32)}

# below(n) = (next >> 11) % n, for n < 2^16: the 53-bit value's high part
# times 2^32 mod n, plus its low part, mod n
def below.go(x: W, +n: U32) -> U32:
  W{+h, +l} = x
  (((h % n) * ((0 - n) % n) + l % n) % n : U32)

def below(o: W, +n: U32) -> U32:
  below.go(shr11(o), n)

# The input
# ---------

type GI is Type:
  GI{s: W, ints: Array<U32>}

# x >> 1, stored at 2i (high half) and 2i + 1 (low half)
def store(ints: Array<U32>, +i: U32, x: W) -> Array<U32>:
  W{+h, +l} = x
  Array.set(U32, Array.set(U32, ints, (2 * i : U32), (h >> 1n : U32)),
    (2 * i + 1 : U32), ((l >> 1n) .|. (h << 31n) : U32))

# the integers at 0 .. c - 1 (next >> 1), each followed by a double's
# draw, unused
def gen(c: Nat, +i: U32, s: W, ints: Array<U32>) -> GI:
  match c:
    case 0n:
      GI{s, ints}
    case 1n+p:
      +t1 = step(s)
      gen(p, (i + 1 : U32), step(t1), store(ints, i, out(t1)))

# c draws, unused
def skip(c: Nat, s: W) -> W:
  match c:
    case 0n:
      s
    case 1n+p:
      skip(p, step(s))

# k letters, each 'a' + below(26), last drawn first in acc
def word(k: Nat, s: W, acc: String) -> W & String:
  match k:
    case 0n:
      (s, acc)
    case 1n+p:
      +t = step(s)
      word(p, t, SCon{Chr{(97 + below(out(t), 26) : U32)}, acc})

type SG is Type:
  SG{s: W, xs: List<&2, String>}

def strs.put(xs: List<&2, String>, r: W & String) -> SG:
  (s, w) = r
  SG{s, String.reverse(w) <> xs}

# a string: its length, 8 + below(9), then its letters
def strs.one(xs: List<&2, String>, +t: W) -> SG:
  strs.put(xs, word(U32.to_nat((8 + below(out(t), 9) : U32)), t, SNil{}))

# n strings, the last first
def strs(n: Nat, g: SG) -> SG:
  match n:
    case 0n:
      g
    case 1n+p:
      SG{s, xs} = g
      strs(p, strs.one(xs, step(s)))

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

# The passes over the keys: ints[2i], ints[2i + 1] is key i
type Ps is Type:
  Ps{ints: Array<U32>, m: IM, hits: Nat, sum: Nat}

type K is Type:
  K{ints: Array<U32>, kh: U32, kl: U32}

def key.l(+kh: U32, r: Array<U32> & U32) -> K:
  (ints, +kl) = r
  K{ints, kh, kl}

def key.h(+i: U32, r: Array<U32> & U32) -> K:
  (ints, +kh) = r
  key.l(kh, Array.get(U32, ints, (2 * i + 1 : U32)))

def key(ints: Array<U32>, +i: U32) -> K:
  key.h(i, Array.get(U32, ints, (2 * i : U32)))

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

# keys (SNil for an empty slot) and values, cap slots, len keys
type SM is Type:
  SM{keys: Array<String>, vals: Array<U32>, cap: U32, len: U32}

# FNV-1a's low 32 bits: the low bits of the 64-bit hash depend only on the
# low bits of its offset basis (0xcbf29ce484222325) and prime (0x100000001b3)
def fnv(s: String, +h: U32) -> U32:
  match s:
    case SNil{}:
      h
    case SCon{Chr{+c}, t}:
      fnv(t, ((h .^. c) * 435 : U32))

type SPr is Type:
  SEmpty{keys: Array<String>, at: U32}
  SHit{keys: Array<String>, at: U32}
  SNext{keys: Array<String>, at: U32}

def slook.c(keys: Array<String>, +at: U32, empty: Bool, eq: Bool) -> SPr:
  match empty eq:
    case True{} _:
      SEmpty{keys, at}
    case False{} True{}:
      SHit{keys, at}
    case False{} False{}:
      SNext{keys, at}

def slook.k(+at: U32, +w: String, r: Array<String> & String) -> SPr:
  (keys, +k) = r
  slook.c(keys, at, String.is_empty(k), String.eq(k, w))

def slook(keys: Array<String>, +at: U32, +w: String) -> SPr:
  slook.k(at, w, Array.get(String, keys, at))

type SRes is Type:
  SRes{keys: Array<String>, at: U32, found: Bool}

def sprobe(fuel: Nat, p: SPr, +mask: U32, +w: String) -> SRes:
  match fuel p:
    case _ SEmpty{keys, at}:
      SRes{keys, at, False{}}
    case _ SHit{keys, at}:
      SRes{keys, at, True{}}
    case 0n SNext{keys, at}:
      SRes{keys, at, False{}}
    case 1n+f SNext{keys, +at}:
      sprobe(f, slook(keys, ((at + 1) .&. mask : U32), w), mask, w)

def ssearch(keys: Array<String>, +cap: U32, +w: String) -> SRes:
  sprobe(fuel(cap), slook(keys, (fnv(w, 2216829733) .&. (cap - 1) : U32), w),
    (cap - 1 : U32), w)

# the doubling: every key moved to the first empty slot from its home
def smove.at(vals: Array<U32>, +w: String, +v: U32, r: SRes) -> SM:
  SRes{keys, +at, f} = r
  SM{Array.set(String, keys, at, w), Array.set(U32, vals, at, v), 0, 0}

def smove.put(m: SM, +w: String, +v: U32) -> SM:
  SM{keys, vals, +cap, len} = m
  smove.at(vals, w, v, ssearch(keys, cap, w))

def smove.cap(+cap: U32, +len: U32, m: SM) -> SM:
  SM{keys, vals, c, l} = m
  SM{keys, vals, cap, len}

def smove.if(empty: Bool, m: SM, +w: String, +v: U32) -> SM:
  match empty:
    case True{}:
      m
    case False{}:
      SM{keys, vals, +cap, +len} = m
      smove.cap(cap, len, smove.put(SM{keys, vals, cap, len}, w, v))

type SMv is Type:
  SMv{keys: Array<String>, vals: Array<U32>, m: SM}

def smove.v(keys: Array<String>, m: SM, +w: String, r: Array<U32> & U32) ->
  SMv:
  (vals, +v) = r
  SMv{keys, vals, smove.if(String.is_empty(w), m, w, v)}

def smove.k(vals: Array<U32>, m: SM, +i: U32, r: Array<String> & String) ->
  SMv:
  (keys, +w) = r
  smove.v(keys, m, w, Array.get(U32, vals, i))

def smove(c: Nat, +i: U32, s: SMv) -> SM:
  match c:
    case 0n:
      SMv{keys, vals, m} = s
      m
    case 1n+p:
      SMv{keys, vals, m} = s
      smove(p, (i + 1 : U32), smove.k(vals, m, i, Array.swap(String, keys, i, SNil{})))

def sgrow(m: SM) -> SM:
  SM{keys, vals, +cap, +len} = m
  +nc = (cap * 2 : U32)
  +d = U32.log2(nc)
  smove(U32.to_nat(cap), 0, SMv{keys, vals,
    SM{Array.new(String, d, SNil{}), Array.new(U32, d, 0), nc, len}})

def sgrow.if(big: Bool, m: SM) -> SM:
  match big:
    case True{}:
      sgrow(m)
    case False{}:
      m

def sins.at(vals: Array<U32>, +cap: U32, +len: U32, +w: String, +v: U32,
            r: SRes) -> SM:
  SRes{keys, +at, found} = r
  match found:
    case True{}:
      SM{keys, Array.set(U32, vals, at, v), cap, len}
    case False{}:
      +l = (len + 1 : U32)
      sgrow.if((l * 2 > cap : U32),
        SM{Array.set(String, keys, at, w), Array.set(U32, vals, at, v), cap, l})

def sins.one(m: SM, +w: String, +v: U32) -> SM:
  SM{keys, vals, +cap, +len} = m
  sins.at(vals, cap, len, w, v, ssearch(keys, cap, w))

# the first c strings inserted, string i with value i
def sins(c: Nat, ws: List<&2, String>, +i: U32, m: SM) -> SM:
  match c ws:
    case 0n _:
      m
    case 1n+p Nil{}:
      m
    case 1n+p w <> t:
      sins(p, t, (i + 1 : U32), sins.one(m, w, i))

type SL is Type:
  SL{m: SM, hits: Nat, sum: Nat}

def sget.v(keys: Array<String>, +cap: U32, +len: U32, +hits: Nat, +sum: Nat,
           r: Array<U32> & U32) -> SL:
  (vals, +v) = r
  SL{SM{keys, vals, cap, len}, (hits + 1n : Nat), (sum + U32.to_nat(v) : Nat)}

def sget.at(vals: Array<U32>, +cap: U32, +len: U32, +hits: Nat, +sum: Nat,
            r: SRes) -> SL:
  SRes{keys, +at, found} = r
  match found:
    case True{}:
      sget.v(keys, cap, len, hits, sum, Array.get(U32, vals, at))
    case False{}:
      SL{SM{keys, vals, cap, len}, hits, sum}

def sget.one(+hits: Nat, +sum: Nat, m: SM, +w: String) -> SL:
  SM{keys, vals, +cap, +len} = m
  sget.at(vals, cap, len, hits, sum, ssearch(keys, cap, w))

# every string looked up: hits and the sum of their values
def sget(ws: List<&2, String>, s: SL) -> SL:
  match ws:
    case Nil{}:
      s
    case w <> t:
      SL{m, +hits, +sum} = s
      sget(t, sget.one(hits, sum, m, w))

# The program
# -----------

def show.sl(s: SL) -> String:
  SL{m, +hits, +sum} = s
  SM{k, v, c, +len} = m
  "strings " ++ U32.show(len) ++ " " ++ Nat.show(hits) ++ " " ++ Nat.show(sum) ++ "\n"

def run.strs(+ns: Nat, g: SG) -> String:
  SG{s, xs} = g
  +ws = List.reverse(&2, String, xs)
  show.sl(sget(ws, SL{sins((ns / 2n : Nat), ws, 0, SM{Array.new(String, 4n, SNil{}), Array.new(U32, 4n, 0), 16, 0}), 0n, 0n}))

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

def run(+n: Nat, g: GI) -> String:
  GI{s, ints} = g
  +ns = (n / 2n : Nat)
  run.found(n, get((2n * n : Nat), 0,
      ins(n, 0, Ps{ints, IM{[0 : U32^6n], 16, 0, 0}, 0n, 0n})))
    ++ run.strs(ns, strs(ns, SG{skip(n, s), Nil{}}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(2000000n, List.length(&1, String, args))
    +d : Nat = Nat.add(U32.log2(U32.from_nat(Nat.sub(Nat.mul(4n, n), 1n))), 1n)
    IO.write(run(n, gen((2n * n : Nat), 0, W{0, 5150}, Array.new(U32, d, 0))))
