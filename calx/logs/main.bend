# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/logs/logs.c, its
# input generated in the program by bench/inputs.calx's access_log
# generator; deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# logs: log analysis. Make calx's access log (lines of a web server's
# combined log format) in an Array<U32>, one byte a slot, as the C reads
# the file into a byte buffer, and take each line apart as the C does, by
# searching its bytes (memchr), no regular expressions: count requests by
# status and by hour, by method, and requests and bytes by path (the
# query string dropped and a numeric last segment folded to {id}), in
# arrays (the method and path names searched in order, as the C's arrays
# of structs), and the distinct client addresses (an open-addressing
# FNV-1a set on arrays, doubled at half full, as the C writes). Prints lines, ips, then status, method (sorted by name), path
# (by count, then name) and hour lines as the C program does.
# 1,000,000 lines (calx's size) times the length of IO.args.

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

# The access log, written into a byte array
# -----------------------------------------

# a byte array and the length written so far
type Bf is Type:
  Bf{a: Array<U32>, n: U32}

def w.put(bw: Bf, +c: U32) -> Bf:
  Bf{a, +n} = bw
  Bf{Array.set(U32, a, n, c), (n + 1 : U32)}

def w.str(s: String, bw: Bf) -> Bf:
  match s:
    case SNil{}:
      bw
    case SCon{Chr{+c}, t}:
      w.str(t, w.put(bw, c))

def ge(+x: U32, +y: U32) -> U32:
  Bool.pick(U32, (x >= y : U32), 1, 0)

# the number of decimal digits of x
def ndig(+x: U32) -> U32:
  (1 + ge(x, 10) + ge(x, 100) + ge(x, 1000) + ge(x, 10000) + ge(x, 100000)
    + ge(x, 1000000) + ge(x, 10000000) + ge(x, 100000000)
    + ge(x, 1000000000) : U32)

# k digits of x, the last at i
def w.dig(k: Nat, a: Array<U32>, +i: U32, +x: U32) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+j:
      w.dig(j, Array.set(U32, a, i, (48 + x % 10 : U32)), (i - 1 : U32),
        (x / 10 : U32))

# x in decimal
def w.u32(bw: Bf, +x: U32) -> Bf:
  Bf{a, +n} = bw
  +d = ndig(x)
  Bf{w.dig(U32.to_nat(d), a, (n + d - 1 : U32), x), (n + d : U32)}

# x in two digits
def w.pad2(bw: Bf, +x: U32) -> Bf:
  w.put(w.put(bw, (48 + x / 10 : U32)), (48 + x % 10 : U32))

def path.kj(k: Nat) -> String:
  "/api/orders/"

def path.ki(k: Nat) -> String:
  match k:
    case 0n:
      "/search?q="
    case 1n+j:
      path.kj(j)

def path.kh(k: Nat) -> String:
  match k:
    case 0n:
      "/login"
    case 1n+j:
      path.ki(j)

def path.kg(k: Nat) -> String:
  match k:
    case 0n:
      "/static/style.css"
    case 1n+j:
      path.kh(j)

def path.kf(k: Nat) -> String:
  match k:
    case 0n:
      "/static/app.js"
    case 1n+j:
      path.kg(j)

def path.ke(k: Nat) -> String:
  match k:
    case 0n:
      "/api/users/"
    case 1n+j:
      path.kf(j)

def path.kd(k: Nat) -> String:
  match k:
    case 0n:
      "/api/items/"
    case 1n+j:
      path.ke(j)

def path.kc(k: Nat) -> String:
  match k:
    case 0n:
      "/api/items"
    case 1n+j:
      path.kd(j)

def path.kb(k: Nat) -> String:
  match k:
    case 0n:
      "/index.html"
    case 1n+j:
      path.kc(j)

def path(k: Nat) -> String:
  match k:
    case 0n:
      "/"
    case 1n+j:
      path.kb(j)

def agent.ke(k: Nat) -> String:
  "python-requests/2.32"

def agent.kd(k: Nat) -> String:
  match k:
    case 0n:
      "Go-http-client/1.1"
    case 1n+j:
      agent.ke(j)

def agent.kc(k: Nat) -> String:
  match k:
    case 0n:
      "curl/8.4.0"
    case 1n+j:
      agent.kd(j)

def agent.kb(k: Nat) -> String:
  match k:
    case 0n:
      "Mozilla/5.0 (X11; Linux x86_64)"
    case 1n+j:
      agent.kc(j)

def agent(k: Nat) -> String:
  match k:
    case 0n:
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64)"
    case 1n+j:
      agent.kb(j)

def method.kg(k: Nat) -> String:
  "DELETE"

def method.kf(k: Nat) -> String:
  match k:
    case 0n:
      "PUT"
    case 1n+j:
      method.kg(j)

def method.ke(k: Nat) -> String:
  match k:
    case 0n:
      "POST"
    case 1n+j:
      method.kf(j)

def method.kd(k: Nat) -> String:
  match k:
    case 0n:
      "GET"
    case 1n+j:
      method.ke(j)

def method.kc(k: Nat) -> String:
  match k:
    case 0n:
      "GET"
    case 1n+j:
      method.kd(j)

def method.kb(k: Nat) -> String:
  match k:
    case 0n:
      "GET"
    case 1n+j:
      method.kc(j)

def method(k: Nat) -> String:
  match k:
    case 0n:
      "GET"
    case 1n+j:
      method.kb(j)

# the paths that end in '/' (but "/") or '=' get a number drawn
def path.id(+k: U32) -> Bool:
  U32.is_eq(k, 3) || U32.is_eq(k, 4) || U32.is_eq(k, 8) || U32.is_eq(k, 9)

def status(+k: U32) -> U32:
  Bool.pick(U32, (k < 6 : U32), 200,
    Bool.pick(U32, U32.is_eq(k, 6), 304,
    Bool.pick(U32, U32.is_eq(k, 7), 301,
    Bool.pick(U32, U32.is_eq(k, 8), 404,
    Bool.pick(U32, U32.is_eq(k, 9), 500,
    Bool.pick(U32, U32.is_eq(k, 10), 201, 204))))))

def w.id(id: Bool, bw: Bf, +x: U32) -> Bf:
  match id:
    case True{}:
      w.u32(bw, x)
    case False{}:
      bw

def w.line(bw: Bf, +secs: U32, +a: U32, +b: U32, +c: U32, +pk: U32, +id: Bool,
           +pid: U32, +st: U32, +size: U32, +ag: U32, +m: U32) -> Bf:
  bw = w.str("10.", bw)
  bw = w.u32(bw, a)
  bw = w.put(bw, 46)
  bw = w.u32(bw, b)
  bw = w.put(bw, 46)
  bw = w.u32(bw, c)
  bw = w.str(" - - [12/Nov/2026:", bw)
  bw = w.pad2(bw, (secs / 3600 % 24 : U32))
  bw = w.put(bw, 58)
  bw = w.pad2(bw, (secs / 60 % 60 : U32))
  bw = w.put(bw, 58)
  bw = w.pad2(bw, (secs % 60 : U32))
  bw = w.str(" +0000] \"", bw)
  bw = w.str(method(U32.to_nat(m)), bw)
  bw = w.put(bw, 32)
  bw = w.str(path(U32.to_nat(pk)), bw)
  bw = w.id(id, bw, pid)
  bw = w.str(" HTTP/1.1\" ", bw)
  bw = w.u32(bw, st)
  bw = w.put(bw, 32)
  bw = w.u32(bw, size)
  bw = w.str(" \"-\" \"", bw)
  bw = w.str(agent(U32.to_nat(ag)), bw)
  w.put(w.put(bw, 34), 10)

# n lines. A line draws, in turn, the seconds it adds, the address's three
# numbers, the path and, for some paths, its number, the status and,
# unless it is 304 or 204, the size, the agent and the method.
def gen(n: Nat, +s: W, +secs: U32, bw: Bf) -> Bf:
  match n:
    case 0n:
      bw
    case 1n+p:
      +s1 = step(s)
      +t = (secs + below(3n, s1) : U32)
      +s2 = step(s1)
      +s3 = step(s2)
      +s4 = step(s3)
      +s5 = step(s4)
      +pk = below(10n, s5)
      +id = path.id(pk)
      +s5b = step(s5)
      +s6 = Bool.pick(W, id, s5b, s5)
      +s7 = step(s6)
      +st = status(below(12n, s7))
      +none = U32.is_eq(st, 304) || U32.is_eq(st, 204)
      +s7b = step(s7)
      +s8 = Bool.pick(W, none, s7, s7b)
      +size = Bool.pick(U32, none, 0, (200 + below(50000n, s7b) : U32))
      +s9 = step(s8)
      +s10 = step(s9)
      gen(p, s10, t, w.line(bw, t, below(4n, s2), below(256n, s3),
        below(256n, s4), pk, id, below(5000n, s5b), st, size, below(5n, s9),
        below(7n, s10)))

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
        Array.get(U32, tx, (i + 1 : U32)))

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

# The set: a key is a run of the text, its start + 1 in ks (0: an empty
# slot) and its length in ls; cap slots, len keys
type HS is Type:
  HS{ks: Array<U32>, ls: Array<U32>, cap: U32, len: U32}

type Pb is Type:
  PEmpty{tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, at: U32}
  PHit{tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, at: U32}
  PNext{tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, at: U32}

def look.h(eq: Bool, tx: Array<U32>, ks: Array<U32>, ls: Array<U32>,
           +at: U32) -> Pb:
  match eq:
    case True{}:
      PHit{tx, ks, ls, at}
    case False{}:
      PNext{tx, ks, ls, at}

def look.r(ks: Array<U32>, ls: Array<U32>, +at: U32, tb: TB) -> Pb:
  TB{tx, eq} = tb
  look.h(eq, tx, ks, ls, at)

def look.q(same: Bool, tx: Array<U32>, ks: Array<U32>, ls: Array<U32>,
           +at: U32, +st: U32, +wl: U32, +k: U32) -> Pb:
  match same:
    case True{}:
      look.r(ks, ls, at, req(U32.to_nat(wl), True{}, (k - 1 : U32), st,
        rd2(tx, (k - 1 : U32), st)))
    case False{}:
      PNext{tx, ks, ls, at}

def look.l(tx: Array<U32>, ks: Array<U32>, +at: U32, +st: U32, +wl: U32,
           +k: U32, r: Array<U32> & U32) -> Pb:
  (ls, +l) = r
  look.q(U32.is_eq(l, wl), tx, ks, ls, at, st, wl, k)

def look.e(e: Bool, tx: Array<U32>, ks: Array<U32>, ls: Array<U32>,
           +at: U32, +st: U32, +wl: U32, +k: U32) -> Pb:
  match e:
    case True{}:
      PEmpty{tx, ks, ls, at}
    case False{}:
      look.l(tx, ks, at, st, wl, k, Array.get(U32, ls, at))

def look.k(tx: Array<U32>, ls: Array<U32>, +at: U32, +st: U32, +wl: U32,
           r: Array<U32> & U32) -> Pb:
  (ks, +k) = r
  look.e(U32.is_zero(k), tx, ks, ls, at, st, wl, k)

# slot at: empty, the key (the wl bytes at st), or another key
def look(tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, +at: U32, +st: U32,
         +wl: U32) -> Pb:
  look.k(tx, ls, at, st, wl, Array.get(U32, ks, at))

def fuel(+cap: U32) -> Nat:
  (U32.to_nat(cap) + 1n : Nat)

# linear probing from the key's home
def hprobe(f: Nat, p: Pb, +mask: U32, +st: U32, +wl: U32) -> Pb:
  match f p:
    case _ PEmpty{tx, ks, ls, at}:
      PEmpty{tx, ks, ls, at}
    case _ PHit{tx, ks, ls, at}:
      PHit{tx, ks, ls, at}
    case 0n PNext{tx, ks, ls, at}:
      PNext{tx, ks, ls, at}
    case 1n+g PNext{tx, ks, ls, +at}:
      hprobe(g, look(tx, ks, ls, ((at + 1) .&. mask : U32), st, wl), mask, st,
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

# the text, the old table's arrays and the new one's
type MV is Type:
  MV{tx: Array<U32>, ks: Array<U32>, ls: Array<U32>, nks: Array<U32>,
     nls: Array<U32>, ncap: U32}

def mv.put(+k: U32, +l: U32, tx: Array<U32>, ks: Array<U32>, ls: Array<U32>,
           nls: Array<U32>, +ncap: U32, r: EF) -> MV:
  EF{nks, +at, e} = r
  MV{tx, ks, ls, Array.set(U32, nks, at, k), Array.set(U32, nls, at, l), ncap}

def mv.h(+k: U32, +l: U32, ks: Array<U32>, ls: Array<U32>, nks: Array<U32>,
         nls: Array<U32>, +ncap: U32, th: TH) -> MV:
  TH{tx, +h} = th
  mv.put(k, l, tx, ks, ls, nls, ncap,
    efind(fuel(ncap), ef(nks, (h .&. (ncap - 1) : U32)), (ncap - 1 : U32)))

def mv.l(+k: U32, tx: Array<U32>, ks: Array<U32>, nks: Array<U32>,
         nls: Array<U32>, +ncap: U32, r: Array<U32> & U32) -> MV:
  (ls, +l) = r
  mv.h(k, l, ks, ls, nks, nls, ncap, hash(tx, (k - 1 : U32), l))

def mv.e(e: Bool, +j: U32, +k: U32, tx: Array<U32>, ks: Array<U32>,
         ls: Array<U32>, nks: Array<U32>, nls: Array<U32>, +ncap: U32) -> MV:
  match e:
    case True{}:
      MV{tx, ks, ls, nks, nls, ncap}
    case False{}:
      mv.l(k, tx, ks, nks, nls, ncap, Array.get(U32, ls, j))

def mv.k(+j: U32, tx: Array<U32>, ls: Array<U32>, nks: Array<U32>,
         nls: Array<U32>, +ncap: U32, r: Array<U32> & U32) -> MV:
  (ks, +k) = r
  mv.e(U32.is_zero(k), j, k, tx, ks, ls, nks, nls, ncap)

def mv.one(+j: U32, s: MV) -> MV:
  MV{tx, ks, ls, nks, nls, +ncap} = s
  mv.k(j, tx, ls, nks, nls, ncap, Array.get(U32, ks, j))

def mv(c: Nat, +j: U32, s: MV) -> MV:
  match c:
    case 0n:
      s
    case 1n+q:
      mv(q, (j + 1 : U32), mv.one(j, s))

type TS is Type:
  TS{tx: Array<U32>, hs: HS}

def grow.fin(+len: U32, s: MV) -> TS:
  MV{tx, ks, ls, nks, nls, +ncap} = s
  TS{tx, HS{nks, nls, ncap, len}}

def grow(tx: Array<U32>, hs: HS) -> TS:
  HS{ks, ls, +cap, +len} = hs
  +nc = (cap * 2 : U32)
  +d = U32.log2(nc)
  grow.fin(len, mv(U32.to_nat(cap), 0,
    MV{tx, ks, ls, Array.new(U32, d, 0), Array.new(U32, d, 0), nc}))

def grow.if(big: Bool, tx: Array<U32>, hs: HS) -> TS:
  match big:
    case True{}:
      grow(tx, hs)
    case False{}:
      TS{tx, hs}

def add.r(+st: U32, +wl: U32, +cap: U32, +len: U32, p: Pb) -> TS:
  match p:
    case PHit{tx, ks, ls, at}:
      TS{tx, HS{ks, ls, cap, len}}
    case PEmpty{tx, ks, ls, +at}:
      +l = (len + 1 : U32)
      grow.if((l * 2 > cap : U32), tx, HS{Array.set(U32, ks, at, (st + 1 : U32)),
        Array.set(U32, ls, at, wl), cap, l})
    case PNext{tx, ks, ls, at}:
      TS{tx, HS{ks, ls, cap, len}}

def add.h(hs: HS, +st: U32, +wl: U32, th: TH) -> TS:
  HS{ks, ls, +cap, +len} = hs
  TH{tx, +h} = th
  add.r(st, wl, cap, len, hprobe(fuel(cap),
    look(tx, ks, ls, (h .&. (cap - 1) : U32), st, wl), (cap - 1 : U32), st, wl))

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

def rs2(src: Array<U32>, nk: Array<U32>, +i: U32, +j: U32) -> S2:
  rs2.a(nk, j, Array.get(U32, src, i))

type SN is Type:
  SN{src: Array<U32>, nk: Array<U32>, eq: Bool}

# whether k bytes of src from i and of nk from j are equal (the pair read
# in r)
def neq(k: Nat, eq: Bool, +i: U32, +j: U32, r: S2) -> SN:
  match k eq:
    case 1n+q True{}:
      S2{src, nk, +a, +b} = r
      neq(q, U32.is_eq(a, b), (i + 1 : U32), (j + 1 : U32),
        rs2(src, nk, (i + 1 : U32), (j + 1 : U32)))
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

def test.c(same: Bool, src: Array<U32>, nk: Array<U32>, nl: Array<U32>,
           +g: U32, +o: U32, +kl: U32) -> SR:
  match same:
    case True{}:
      test.r(nl, g, neq(U32.to_nat(kl), True{}, o, (g * 64 : U32),
        rs2(src, nk, o, (g * 64 : U32))))
    case False{}:
      SR{src, nk, nl, False{}, g}

def test.l(src: Array<U32>, nk: Array<U32>, +g: U32, +o: U32, +kl: U32,
           r: Array<U32> & U32) -> SR:
  (nl, +l) = r
  test.c(U32.is_eq(l, kl), src, nk, nl, g, o, kl)

# whether name g is the key (kl bytes of src from o): the lengths, then the
# bytes (the C: strlen and memcmp)
def test(src: Array<U32>, nk: Array<U32>, nl: Array<U32>, +g: U32, +o: U32,
         +kl: U32) -> SR:
  test.l(src, nk, g, o, kl, Array.get(U32, nl, g))

# the names searched in order from g, the fuel's count of them left
def search(fl: Nat, s: SR, +g: U32, +o: U32, +kl: U32) -> SR:
  match fl s:
    case 1n+k SR{src, nk, nl, False{}, at}:
      search(k, test(src, nk, nl, g, o, kl), (g + 1 : U32), o, kl)
    case _ _:
      s

# k bytes copied from src's slot i to dst's slot j (the byte at i read in r)
def copy(k: Nat, +i: U32, +j: U32, dst: Array<U32>, r: Array<U32> & U32) -> SN:
  match k:
    case 0n:
      (src, c) = r
      SN{src, dst, True{}}
    case 1n+q:
      (src, +c) = r
      copy(q, (i + 1 : U32), (j + 1 : U32), Array.set(U32, dst, j, c),
        Array.get(U32, src, (i + 1 : U32)))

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
def ct.at(nn: Array<U32>, nb: Array<Nat>, +c: U32, +o: U32, +kl: U32, +v: Nat,
          s: SR) -> SC:
  match s:
    case SR{src, nk, nl, True{}, +h}:
      SC{src, Ct{nk, nl, addu(h, 1, Array.get(U32, nn, h)),
        addn(h, v, Array.get(Nat, nb, h)), c}}
    case SR{src, nk, nl, False{}, h}:
      ct.new(nl, nn, nb, c, kl, v, copy(U32.to_nat(kl), o, (c * 64 : U32), nk,
        Array.get(U32, src, o)))

# the C's find(): the count of the name (kl bytes of src from o) gets a
# request of v bytes: the first whose name is equal, else a new one at the
# end
def ct.add(src: Array<U32>, t: Ct, +o: U32, +kl: U32, +v: Nat) -> SC:
  Ct{nk, nl, nn, nb, +c} = t
  ct.at(nn, nb, c, o, kl, v,
    search(U32.to_nat(c), SR{src, nk, nl, False{}, 0}, 0, o, kl))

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
    ct.add(fold.id(fold, kb, n), pt, 0,
      (n + Bool.pick(U32, fold, 4, 0) : U32), U32.to_nat(sz)))

def commit.m(+lines: U32, hs: HS, kb: Array<U32>, +hr: U32, +ps: U32, +pe: U32,
             +fold: Bool, +st: U32, +sz: U32, sts: Array<U32>, hn: Array<U32>,
             hb: Array<Nat>, pt: Ct, r: SC) -> TL:
  SC{tx, mt} = r
  commit.f(lines, hs, hr, (pe - ps : U32), fold, st, sz, sts, hn, hb, mt, pt,
    copy(U32.to_nat((pe - ps : U32)), ps, 0, kb, Array.get(U32, tx, ps)))

def commit.ip(+lines: U32, kb: Array<U32>, +hr: U32, +ms: U32, +ml: U32,
              +ps: U32, +pe: U32, +fold: Bool, +st: U32, +sz: U32,
              sts: Array<U32>, hn: Array<U32>, hb: Array<Nat>, mt: Ct, pt: Ct,
              r: TS) -> TL:
  TS{tx, hs} = r
  commit.m(lines, hs, kb, hr, ps, pe, fold, st, sz, sts, hn, hb, pt,
    ct.add(tx, mt, ms, ml, 0n))

# a line counted: its address (il bytes at ls), hour, method (ml bytes at
# ms), path (ps .. pe, then "{id}" if fold, copied into the folded-path
# buffer), status and size
def commit(+ls: U32, +il: U32, +hr: U32, +ms: U32, +ml: U32, +ps: U32,
           +pe: U32, +fold: Bool, +st: U32, +sz: U32, tx: Array<U32>, w: Lw) ->
  TL:
  Lw{+lines, hs, kb, sts, hn, hb, mt, pt} = w
  commit.ip(lines, kb, hr, ms, ml, ps, pe, fold, st, sz, sts, hn, hb, mt, pt,
    set.add(tx, hs, ls, il))

# the text and a position
type TP is Type:
  TP{tx: Array<U32>, p: U32}

# The C's memchr: where ch is among the bytes from p on, the first at the
# fuel's count (the byte at p read in r; hit: the byte before was ch)
def memchr(fl: Nat, hit: Bool, +p: U32, +ch: U32, r: Array<U32> & U32) -> TP:
  match fl hit:
    case _ True{}:
      (tx, c) = r
      TP{tx, (p - 1 : U32)}
    case 0n False{}:
      (tx, c) = r
      TP{tx, p}
    case 1n+k False{}:
      (tx, +c) = r
      memchr(k, U32.is_eq(c, ch), (p + 1 : U32), ch,
        Array.get(U32, tx, (p + 1 : U32)))

# where ch is among the n bytes at p, else p + n
def find(tx: Array<U32>, +p: U32, +n: U32, +ch: U32) -> TP:
  memchr(U32.to_nat(n), False{}, p, ch, Array.get(U32, tx, p))

# the last '/' among the bytes up to p, the first at the fuel's count (the
# byte at p read in r; hit: the one at p + 1 is a '/')
def rslash(fl: Nat, hit: Bool, +p: U32, r: Array<U32> & U32) -> TP:
  match fl hit:
    case 1n+k False{}:
      (tx, +c) = r
      rslash(k, U32.is_eq(c, 47), (p - 1 : U32), Array.get(U32, tx, (p - 1 : U32)))
    case _ _:
      (tx, c) = r
      TP{tx, (p + 1 : U32)}

# whether the fuel's count of bytes from p are digits (ok: so far)
def digits(fl: Nat, ok: Bool, +p: U32, r: Array<U32> & U32) -> TB:
  match fl ok:
    case 1n+k True{}:
      (tx, +c) = r
      digits(k, ((c - 48 : U32) < 10 : U32), (p + 1 : U32),
        Array.get(U32, tx, (p + 1 : U32)))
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
      spaces(k, s, p2, Array.get(U32, tx, p2))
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
        Array.get(U32, tx, p2))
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
    atoi(10n, True{}, (s + 1 : U32), 0, Array.get(U32, tx, (s + 1 : U32))))

def ln.status(+ls: U32, +il: U32, +hr: U32, +ms: U32, +ml: U32, +ps: U32,
              +pe: U32, +fold: Bool, +le: U32, +e: U32, w: Lw, r: TN) -> LS:
  TN{tx, +st, +a} = r
  ln.sp2(ls, il, hr, ms, ml, ps, pe, fold, st, le, e, w,
    find(tx, a, (le - a : U32), 32))

def ln.after(+ls: U32, +il: U32, +hr: U32, +ms: U32, +ml: U32, +ps: U32,
             +pe: U32, +fold: Bool, +le: U32, +e: U32, w: Lw, t: TP) -> LS:
  TP{tx, +a} = t
  ln.status(ls, il, hr, ms, ml, ps, pe, fold, le, e, w,
    atoi(10n, True{}, a, 0, Array.get(U32, tx, a)))

def ln.num(+ls: U32, +il: U32, +hr: U32, +ms: U32, +ml: U32, +ps: U32,
           +pe: U32, +sl: U32, +cl: U32, +le: U32, +e: U32, w: Lw, r: TB) ->
  LS:
  TB{tx, ok} = r
  +fold = ok && ((sl + 1 : U32) < pe : U32)
  ln.after(ls, il, hr, ms, ml, ps, Bool.pick(U32, fold, (sl + 1 : U32), pe),
    fold, le, e, w, spaces(64n, True{}, (cl + 1 : U32),
      Array.get(U32, tx, (cl + 1 : U32))))

def ln.slash(+ls: U32, +il: U32, +hr: U32, +ms: U32, +ml: U32, +ps: U32,
             +pe: U32, +cl: U32, +le: U32, +e: U32, w: Lw, t: TP) -> LS:
  TP{tx, +sl} = t
  ln.num(ls, il, hr, ms, ml, ps, pe, sl, cl, le, e, w,
    digits(U32.to_nat((pe - sl - 1 : U32)), True{}, (sl + 1 : U32),
      Array.get(U32, tx, (sl + 1 : U32))))

def ln.query(+ls: U32, +il: U32, +hr: U32, +ms: U32, +ml: U32, +ps: U32,
             +cl: U32, +le: U32, +e: U32, w: Lw, t: TP) -> LS:
  TP{tx, +pe} = t
  ln.slash(ls, il, hr, ms, ml, ps, pe, cl, le, e, w,
    rslash(U32.to_nat((pe - ps : U32)), False{}, (pe - 1 : U32),
      Array.get(U32, tx, (pe - 1 : U32))))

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
  HS{ks, ls, cap, +len} = hs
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

def run(bw: Bf) -> String:
  Bf{tx, +e} = bw
  report.ls(lines(U32.to_nat(e), e, ls.of((0 < e : U32), 0,
    TL{tx, Lw{0, HS{Array.new(U32, 10n, 0), Array.new(U32, 10n, 0), 1024, 0},
      Array.new(U32, 7n, 0), Array.new(U32, 10n, 0), Array.new(U32, 5n, 0),
      Array.new(Nat, 5n, 0n),
      Ct{Array.new(U32, 10n, 0), Array.new(U32, 4n, 0), Array.new(U32, 4n, 0),
        Array.new(Nat, 4n, 0n), 0},
      Ct{Array.new(U32, 12n, 0), Array.new(U32, 6n, 0), Array.new(U32, 6n, 0),
        Array.new(Nat, 6n, 0n), 0}}})))

# the text's slots: 128 a line (a line is at most 139 bytes, 114 on
# average)
def depth(+n: Nat) -> Nat:
  (U32.log2(U32.from_nat((n * 128n - 1n : Nat))) + 1n : Nat)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(1000000n, List.length(&1, String, args))
    IO.write(run(gen(n, W{0, 1112}, 0, Bf{Array.new(U32, depth(n), 0), 0})))
