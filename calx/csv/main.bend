# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/csv/csv.c, its
# input generated in the program by bench/inputs.calx's sales generator;
# deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# csv: a CSV report. Make calx's sales file (a header, then rows of a date,
# a region, a product, a quantity and a price; some products quoted, with
# commas and doubled quotes inside) in an Array<U32>, one byte a slot, as
# the C reads the file into a byte buffer; read each row's five fields by
# hand into field buffers (another Array<U32>) as the C's field() does,
# and sum the rows, the quantity and the revenue (quantity times price) by
# region|product in arrays searched in order (the C's array of 64
# structs), and the revenue by month in an array. Prints each group,
# sorted by key, as key|rows|quantity|revenue, then month 1 .. 12 and its
# revenue. Prices are read as whole cents, so the revenue is exact (the C
# sums doubles).
# 1,000,000 rows (calx's size) times the length of IO.args.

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

# The sales file, written into a byte array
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

def region(k: Nat) -> String:
  match k:
    case 0n:
      "north"
    case 1n+a:
      match a:
        case 0n:
          "south"
        case 1n+b:
          match b:
            case 0n:
              "east"
            case 1n+c:
              match c:
                case 0n:
                  "west"
                case 1n+d:
                  "central"

def product.hi(k: Nat) -> String:
  match k:
    case 0n:
      "\"gizmo \"\"pro\"\"\""
    case 1n+a:
      match a:
        case 0n:
          "sprocket"
        case 1n+b:
          match b:
            case 0n:
              "flange"
            case 1n+c:
              "\"pipe, 2 m\""

def product(k: Nat) -> String:
  match k:
    case 0n:
      "widget"
    case 1n+a:
      match a:
        case 0n:
          "gadget"
        case 1n+b:
          match b:
            case 0n:
              "\"bolt, large\""
            case 1n+c:
              match c:
                case 0n:
                  "\"nut, small\""
                case 1n+d:
                  product.hi(d)

# one row: 2026-MM-DD,region,product,quantity,euros.cents
def w.row(bw: Bf, +month: U32, +day: U32, +r: U32, +p: U32, +q: U32,
          +c: U32) -> Bf:
  +cents = (99 + c : U32)
  bw = w.put(w.put(w.put(w.put(w.put(bw, 50), 48), 50), 54), 45)
  bw = w.pad2(bw, (month + 1 : U32))
  bw = w.put(bw, 45)
  bw = w.pad2(bw, (day + 1 : U32))
  bw = w.put(bw, 44)
  bw = w.str(region(U32.to_nat(r)), bw)
  bw = w.put(bw, 44)
  bw = w.str(product(U32.to_nat(p)), bw)
  bw = w.put(bw, 44)
  bw = w.u32(bw, (q + 1 : U32))
  bw = w.put(bw, 44)
  bw = w.u32(bw, (cents / 100 : U32))
  bw = w.put(bw, 46)
  bw = w.pad2(bw, (cents % 100 : U32))
  w.put(bw, 10)

# n rows, each drawing its six numbers in turn
def gen(n: Nat, +s: W, bw: Bf) -> Bf:
  match n:
    case 0n:
      bw
    case 1n+p:
      +s1 = step(s)
      +s2 = step(s1)
      +s3 = step(s2)
      +s4 = step(s3)
      +s5 = step(s4)
      +s6 = step(s5)
      gen(p, s6, w.row(bw, below(12n, s1), below(28n, s2), below(5n, s3),
        below(8n, s4), below(50n, s5), below(99900n, s6)))

# The groups
# ----------

# The C's Group groups[64]: key bytes (128 a group), key lengths, rows,
# quantity and revenue in cents, and the count
type Grp is Type:
  Grp{gk: Array<U32>, gl: Array<U32>, gr: Array<U32>, gq: Array<U32>,
      gv: Array<Nat>, cnt: U32}

# the field buffers and the group keys, the bytes read at i and j
type T2 is Type:
  T2{fb: Array<U32>, gk: Array<U32>, a: U32, b: U32}

def rd2.b(fb: Array<U32>, +a: U32, r: Array<U32> & U32) -> T2:
  (gk, +b) = r
  T2{fb, gk, a, b}

def rd2.a(gk: Array<U32>, +j: U32, r: Array<U32> & U32) -> T2:
  (fb, +a) = r
  rd2.b(fb, a, Array.get(U32, gk, j))

def rd2(fb: Array<U32>, gk: Array<U32>, +i: U32, +j: U32) -> T2:
  rd2.a(gk, j, Array.get(U32, fb, i))

type FG is Type:
  FG{fb: Array<U32>, gk: Array<U32>, eq: Bool}

# whether k bytes of fb from i and of gk from j are equal (the pair read
# in r)
def keq(k: Nat, eq: Bool, +i: U32, +j: U32, r: T2) -> FG:
  match k eq:
    case 1n+q True{}:
      T2{fb, gk, +a, +b} = r
      keq(q, U32.is_eq(a, b), (i + 1 : U32), (j + 1 : U32),
        rd2(fb, gk, (i + 1 : U32), (j + 1 : U32)))
    case _ _:
      T2{fb, gk, a, b} = r
      FG{fb, gk, eq}

# a search step: the field buffers, the keys and their lengths, whether
# the group looked at has the key, and that group
type SR is Type:
  SR{fb: Array<U32>, gk: Array<U32>, gl: Array<U32>, hit: Bool, at: U32}

def test.r(gl: Array<U32>, +g: U32, r: FG) -> SR:
  FG{fb, gk, eq} = r
  SR{fb, gk, gl, eq, g}

def test.c(same: Bool, fb: Array<U32>, gk: Array<U32>, gl: Array<U32>, +g: U32,
           +kl: U32) -> SR:
  match same:
    case True{}:
      test.r(gl, g, keq(U32.to_nat(kl), True{}, 320, (g * 128 : U32),
        rd2(fb, gk, 320, (g * 128 : U32))))
    case False{}:
      SR{fb, gk, gl, False{}, g}

def test.l(fb: Array<U32>, gk: Array<U32>, +g: U32, +kl: U32,
           r: Array<U32> & U32) -> SR:
  (gl, +l) = r
  test.c(U32.is_eq(l, kl), fb, gk, gl, g, kl)

# whether group g's key is the key (kl bytes at fb's slot 320): the
# lengths, then the bytes (the C: strcmp)
def test(fb: Array<U32>, gk: Array<U32>, gl: Array<U32>, +g: U32, +kl: U32) ->
  SR:
  test.l(fb, gk, g, kl, Array.get(U32, gl, g))

# the groups searched in order from g, the fuel's count of them left
def search(fl: Nat, s: SR, +g: U32, +kl: U32) -> SR:
  match fl s:
    case 1n+k SR{fb, gk, gl, False{}, at}:
      search(k, test(fb, gk, gl, g, kl), (g + 1 : U32), kl)
    case _ _:
      s

# k bytes copied from fb's slot i to gk's slot j (the byte at i read in r)
def copy2(k: Nat, +i: U32, +j: U32, gk: Array<U32>, r: Array<U32> & U32) -> FG:
  match k:
    case 0n:
      (fb, c) = r
      FG{fb, gk, True{}}
    case 1n+q:
      (fb, +c) = r
      copy2(q, (i + 1 : U32), (j + 1 : U32), Array.set(U32, gk, j, c),
        Array.get(U32, fb, (i + 1 : U32)))

type FR2 is Type:
  FR2{fb: Array<U32>, grp: Grp}

def addu(+i: U32, +v: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  Array.set(U32, a, i, (x + v : U32))

def addn(+i: U32, +v: Nat, r: Array<Nat> & Nat) -> Array<Nat>:
  (a, +x) = r
  Array.set(Nat, a, i, (x + v : Nat))

def bump.new(gl: Array<U32>, gr: Array<U32>, gq: Array<U32>, gv: Array<Nat>,
             +c: U32, +kl: U32, +q: U32, +v: Nat, r: FG) -> FR2:
  FG{fb, gk, x} = r
  FR2{fb, Grp{gk, Array.set(U32, gl, c, kl), Array.set(U32, gr, c, 1),
    Array.set(U32, gq, c, q), Array.set(Nat, gv, c, v), (c + 1 : U32)}}

# the row goes to the group found at g, or to a new one at the end
def bump.at(gr: Array<U32>, gq: Array<U32>, gv: Array<Nat>, +c: U32,
            +kl: U32, +q: U32, +v: Nat, s: SR) -> FR2:
  match s:
    case SR{fb, gk, gl, True{}, +h}:
      FR2{fb, Grp{gk, gl, addu(h, 1, Array.get(U32, gr, h)),
        addu(h, q, Array.get(U32, gq, h)), addn(h, v, Array.get(Nat, gv, h)),
        c}}
    case SR{fb, gk, gl, False{}, h}:
      bump.new(gl, gr, gq, gv, c, kl, q, v, copy2(U32.to_nat(kl), 320,
        (c * 128 : U32), gk, Array.get(U32, fb, 320)))

# the group of the key (kl bytes at fb's slot 320) gets the row: the first
# whose key is equal, else a new one at the end
def bump(fb: Array<U32>, g: Grp, +kl: U32, +q: U32, +v: Nat) -> FR2:
  Grp{gk, gl, gr, gq, gv, +c} = g
  bump.at(gr, gq, gv, c, kl, q, v,
    search(U32.to_nat(c), SR{fb, gk, gl, False{}, 0}, 0, kl))

# The scan
# --------

# Where field() is: at the field's start, inside quotes, just past a '"'
# inside them, in the plain part, or done
type Mode is Data:
  Start{}
  Quoted{}
  QEnd{}
  Plain{}
  FDone{}

# the text and the field buffers, the position and the field's length
type FR is Type:
  FR{tx: Array<U32>, fb: Array<U32>, p: U32, n: U32}

# The C's field(): reads the field at p (the byte at p read in r) into the
# buffer at fb's slot o, n bytes so far, unquoting it; ends after the ','
# or at the line's end. A '"' at its start opens quotes, in which "" is a
# '"' and a lone '"' closes them; the plain part runs to a ',', '\n' or
# '\r'. (Each byte is written at o + n; a quote that is not kept is
# overwritten by the next.)
def field(fl: Nat, md: Mode, +p: U32, +e: U32, +o: U32, +n: U32,
          fb: Array<U32>, r: Array<U32> & U32) -> FR:
  match fl md:
    case 1n+k Start{}:
      (tx, +c) = r
      +q = U32.is_eq(c, 34) && (p < e : U32)
      +p2 = Bool.pick(U32, q, (p + 1 : U32), p)
      field(k, Bool.pick(Mode, q, Quoted{}, Plain{}), p2, e, o, n, fb,
        Array.get(U32, tx, p2))
    case 1n+k Quoted{}:
      (tx, +c) = r
      +ins = (p < e : U32)
      +q = U32.is_eq(c, 34)
      field(k, Bool.pick(Mode, ins, Bool.pick(Mode, q, QEnd{}, Quoted{}), FDone{}),
        (p + 1 : U32), e, o, Bool.pick(U32, ins && Bool.not(q), (n + 1 : U32), n),
        Array.set(U32, fb, (o + n : U32), c), Array.get(U32, tx, (p + 1 : U32)))
    case 1n+k QEnd{}:
      (tx, +c) = r
      +two = U32.is_eq(c, 34) && (p < e : U32)
      +p2 = Bool.pick(U32, two, (p + 1 : U32), p)
      field(k, Bool.pick(Mode, two, Quoted{}, Plain{}), p2, e, o,
        Bool.pick(U32, two, (n + 1 : U32), n),
        Array.set(U32, fb, (o + n : U32), c), Array.get(U32, tx, p2))
    case 1n+k Plain{}:
      (tx, +c) = r
      +comma = U32.is_eq(c, 44)
      +end = Bool.not((p < e : U32)) || comma || U32.is_eq(c, 10)
        || U32.is_eq(c, 13)
      +p2 = Bool.pick(U32, end, Bool.pick(U32, comma && (p < e : U32),
        (p + 1 : U32), p), (p + 1 : U32))
      field(k, Bool.pick(Mode, end, FDone{}, Plain{}), p2, e, o,
        Bool.pick(U32, end, n, (n + 1 : U32)),
        Array.set(U32, fb, (o + n : U32), c), Array.get(U32, tx, p2))
    case _ _:
      (tx, c) = r
      FR{tx, fb, p, n}

def field.at(+p: U32, +e: U32, +o: U32, tx: Array<U32>, fb: Array<U32>) -> FR:
  field(64n, Start{}, p, e, o, 0, fb, Array.get(U32, tx, p))

# the text and a position
type TP is Type:
  TP{tx: Array<U32>, p: U32}

# past the line ends at p (the byte at p read in r)
def skip(fl: Nat, nl: Bool, +p: U32, +e: U32, r: Array<U32> & U32) -> TP:
  match fl nl:
    case 1n+k True{}:
      (tx, +c) = r
      +go = (U32.is_eq(c, 10) || U32.is_eq(c, 13)) && (p < e : U32)
      +p2 = Bool.pick(U32, go, (p + 1 : U32), p)
      skip(k, go, p2, e, Array.get(U32, tx, p2))
    case _ _:
      (tx, c) = r
      TP{tx, p}

# k bytes copied from fb's slot i to slot j (the byte at i read in r)
def copy(k: Nat, +i: U32, +j: U32, r: Array<U32> & U32) -> Array<U32>:
  match k:
    case 0n:
      (fb, c) = r
      fb
    case 1n+q:
      (fb, +c) = r
      copy(q, (i + 1 : U32), (j + 1 : U32),
        Array.get(U32, Array.set(U32, fb, j, c), (i + 1 : U32)))

# the digits of k bytes from slot i as a number, a '.' skipped: atoll for
# the quantity, and the price in cents (every price has two decimals)
type FN is Type:
  FN{fb: Array<U32>, v: U32}

def num(k: Nat, +i: U32, +acc: U32, r: Array<U32> & U32) -> FN:
  match k:
    case 0n:
      (fb, c) = r
      FN{fb, acc}
    case 1n+q:
      (fb, +c) = r
      num(q, (i + 1 : U32), Bool.pick(U32, U32.is_eq(c, 46), acc,
        (acc * 10 + c - 48 : U32)), Array.get(U32, fb, (i + 1 : U32)))

# The rows so far: the text, the field buffers (the C's date, region,
# product, quantity_text, price_text and key, at slots 0, 64, 128, 192,
# 256 and 320 of one array), the revenue by month (the C's months[13]),
# the groups and the position; Stop once the text is read
type RS is Type:
  RGo{tx: Array<U32>, fb: Array<U32>, ms: Array<Nat>, gs: Grp, p: U32}
  RStop{ms: Array<Nat>, gs: Grp}

def month.add(+m: U32, +v: Nat, r: Array<Nat> & Nat) -> Array<Nat>:
  (ms, +x) = r
  Array.set(Nat, ms, m, (x + v : Nat))

def rs.of(more: Bool, tx: Array<U32>, fb: Array<U32>, ms: Array<Nat>,
          gs: Grp, +p: U32) -> RS:
  match more:
    case True{}:
      RGo{tx, fb, ms, gs, p}
    case False{}:
      RStop{ms, gs}

def row.g(tx: Array<U32>, ms: Array<Nat>, +p: U32, +e: U32, r: FR2) -> RS:
  FR2{fb, gs} = r
  rs.of((p < e : U32), tx, fb, ms, gs, p)

# the row counted: the key snprintf'd as region|product, its group gets the
# row, and its month the revenue
def row.c(tx: Array<U32>, ms: Array<Nat>, gs: Grp, +p: U32, +e: U32,
          +mo: U32, +n1: U32, +n2: U32, +q: U32, r: FN) -> RS:
  FN{fb, +ct} = r
  +v = U32.to_nat((q * ct : U32))
  +b = (320 + n1 : U32)
  fb = copy(U32.to_nat(n1), 64, 320, Array.get(U32, fb, 64))
  fb = Array.set(U32, fb, b, 124)
  fb = copy(U32.to_nat(n2), 128, (b + 1 : U32), Array.get(U32, fb, 128))
  row.g(tx, month.add(mo, v, Array.get(Nat, ms, mo)), p, e,
    bump(fb, gs, (n1 + 1 + n2 : U32), q, v))

def row.q(tx: Array<U32>, ms: Array<Nat>, gs: Grp, +p: U32, +e: U32,
          +mo: U32, +n1: U32, +n2: U32, +n4: U32, r: FN) -> RS:
  FN{fb, +q} = r
  row.c(tx, ms, gs, p, e, mo, n1, n2, q,
    num(U32.to_nat(n4), 256, 0, Array.get(U32, fb, 256)))

def row.m(tx: Array<U32>, ms: Array<Nat>, gs: Grp, +p: U32, +e: U32,
          +n1: U32, +n2: U32, +n3: U32, +n4: U32, +a: U32,
          r: Array<U32> & U32) -> RS:
  (fb, +b) = r
  row.q(tx, ms, gs, p, e, ((a - 48) * 10 + b - 48 : U32), n1, n2, n4,
    num(U32.to_nat(n3), 192, 0, Array.get(U32, fb, 192)))

def row.d(tx: Array<U32>, ms: Array<Nat>, gs: Grp, +p: U32, +e: U32,
          +n1: U32, +n2: U32, +n3: U32, +n4: U32, r: Array<U32> & U32) -> RS:
  (fb, +a) = r
  row.m(tx, ms, gs, p, e, n1, n2, n3, n4, a, Array.get(U32, fb, 6))

def row.s(fb: Array<U32>, ms: Array<Nat>, gs: Grp, +e: U32, +n1: U32,
          +n2: U32, +n3: U32, +n4: U32, t: TP) -> RS:
  TP{tx, +p} = t
  row.d(tx, ms, gs, p, e, n1, n2, n3, n4, Array.get(U32, fb, 5))

def row.f5(ms: Array<Nat>, gs: Grp, +e: U32, +n1: U32, +n2: U32,
          +n3: U32, r: FR) -> RS:
  FR{tx, fb, +p, +n4} = r
  row.s(fb, ms, gs, e, n1, n2, n3, n4,
    skip(64n, True{}, p, e, Array.get(U32, tx, p)))

def row.f4(ms: Array<Nat>, gs: Grp, +e: U32, +n1: U32, +n2: U32,
          r: FR) -> RS:
  FR{tx, fb, +p, +n3} = r
  row.f5(ms, gs, e, n1, n2, n3, field.at(p, e, 256, tx, fb))

def row.f3(ms: Array<Nat>, gs: Grp, +e: U32, +n1: U32, r: FR) -> RS:
  FR{tx, fb, +p, +n2} = r
  row.f4(ms, gs, e, n1, n2, field.at(p, e, 192, tx, fb))

def row.f2(ms: Array<Nat>, gs: Grp, +e: U32, r: FR) -> RS:
  FR{tx, fb, +p, +n1} = r
  row.f3(ms, gs, e, n1, field.at(p, e, 128, tx, fb))

def row.f1(ms: Array<Nat>, gs: Grp, +e: U32, r: FR) -> RS:
  FR{tx, fb, +p, n0} = r
  row.f2(ms, gs, e, field.at(p, e, 64, tx, fb))

# one row: its five fields read into the buffers, then counted
def row(tx: Array<U32>, fb: Array<U32>, ms: Array<Nat>, gs: Grp,
        +p: U32, +e: U32) -> RS:
  row.f1(ms, gs, e, field.at(p, e, 0, tx, fb))

def rows(fl: Nat, +e: U32, s: RS) -> RS:
  match fl s:
    case 1n+k RGo{tx, fb, ms, gs, +p}:
      rows(k, e, row(tx, fb, ms, gs, p, e))
    case _ RGo{tx, fb, ms, gs, p}:
      RStop{ms, gs}
    case _ RStop{ms, gs}:
      RStop{ms, gs}

# where the header's '\n' is, from p (the byte at p read in r)
def header(fl: Nat, nl: Bool, +p: U32, r: Array<U32> & U32) -> TP:
  match fl nl:
    case 1n+k False{}:
      (tx, +c) = r
      header(k, U32.is_eq(c, 10), (p + 1 : U32), Array.get(U32, tx, (p + 1 : U32)))
    case _ _:
      (tx, c) = r
      TP{tx, p}

# Printing
# --------

# A group read out for the report: its key, rows, quantity and revenue
type G is Data:
  G{key: String, rows: Nat, qty: Nat, rev: Nat}

def pad2(+x: U32) -> String:
  SCon{Chr{(48 + x / 10 : U32)}, SCon{Chr{(48 + x % 10 : U32)}, SNil{}}}

# cents as euros.cents
def money(+c: Nat) -> String:
  Nat.show(Nat.div(c, 100n)) ++ "." ++ pad2(U32.from_nat(Nat.mod(c, 100n)))

def g.le(a: G, b: G) -> Bool:
  match a b:
    case G{k1, r1, q1, v1} G{k2, r2, q2, v2}:
      String.is_le(k1, k2)

def groups.show(gs: List<&2, G>) -> String:
  match gs:
    case Nil{}:
      ""
    case Con{G{k, r, q, v}, t}:
      k ++ "|" ++ Nat.show(r) ++ "|" ++ Nat.show(q) ++ "|" ++ money(v) ++ "\n"
        ++ groups.show(t)

# months i .. 12 of the list of the 16 months' slots, from slot i
def months.show(xs: List<Nat>, +i: Nat) -> String:
  match xs:
    case Nil{}:
      ""
    case Con{+v, t}:
      Bool.pick(String, Nat.is_le(i, 12n),
        "month " ++ Nat.show(i) ++ " " ++ money(v) ++ "\n", "")
        ++ months.show(t, 1n+i)

def drop1(xs: List<Nat>) -> List<Nat>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{h, t}:
      t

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

type GL is Type:
  GL{grp: Grp, xs: List<&2, G>}

def rdo.v(gk: Array<U32>, gl: Array<U32>, gr: Array<U32>, gq: Array<U32>,
          +c: U32, xs: List<&2, G>, k: String, +r: U32, +q: U32,
          t: Array<Nat> & Nat) -> GL:
  (gv, +v) = t
  GL{Grp{gk, gl, gr, gq, gv, c}, G{k, U32.to_nat(r), U32.to_nat(q), v} <> xs}

def rdo.q(gk: Array<U32>, gl: Array<U32>, gr: Array<U32>, gv: Array<Nat>,
          +c: U32, +g: U32, xs: List<&2, G>, k: String, +r: U32,
          t: Array<U32> & U32) -> GL:
  (gq, +q) = t
  rdo.v(gk, gl, gr, gq, c, xs, k, r, q, Array.get(Nat, gv, g))

def rdo.r(gk: Array<U32>, gl: Array<U32>, gq: Array<U32>, gv: Array<Nat>,
          +c: U32, +g: U32, xs: List<&2, G>, k: String,
          t: Array<U32> & U32) -> GL:
  (gr, +r) = t
  rdo.q(gk, gl, gr, gv, c, g, xs, k, r, Array.get(U32, gq, g))

def rdo.k(gl: Array<U32>, gr: Array<U32>, gq: Array<U32>, gv: Array<Nat>,
          +c: U32, +g: U32, xs: List<&2, G>, t: Array<U32> & String) -> GL:
  (gk, k) = t
  rdo.r(gk, gl, gq, gv, c, g, xs, k, Array.get(U32, gr, g))

def rdo.l(gk: Array<U32>, gr: Array<U32>, gq: Array<U32>, gv: Array<Nat>,
          +c: U32, +g: U32, xs: List<&2, G>, t: Array<U32> & U32) -> GL:
  (gl, +l) = t
  +e = (g * 128 + l - 1 : U32)
  rdo.k(gl, gr, gq, gv, c, g, xs, mk(U32.to_nat(l), e, SNil{},
    Array.get(U32, gk, e)))

# the groups from g down to 0 read out onto xs
def rdo(k: Nat, +g: U32, s: GL) -> List<&2, G>:
  match k:
    case 0n:
      GL{grp, xs} = s
      xs
    case 1n+j:
      GL{grp, xs} = s
      Grp{gk, gl, gr, gq, gv, +c} = grp
      rdo(j, (g - 1 : U32), rdo.l(gk, gr, gq, gv, c, g, xs,
        Array.get(U32, gl, g)))

def report.g(ms: Array<Nat>, g: Grp) -> String:
  Grp{gk, gl, gr, gq, gv, +c} = g
  groups.show(List.sort(~G, ~g.le, rdo(U32.to_nat(c), (c - 1 : U32),
    GL{Grp{gk, gl, gr, gq, gv, c}, Nil{}})))
    ++ months.show(drop1(Array.to_list(~Nat, ms)), 1n)

def report(s: RS) -> String:
  match s:
    case RGo{tx, fb, ms, gs, p}:
      ""
    case RStop{ms, gs}:
      report.g(ms, gs)

def run.h(+e: U32, t: TP) -> String:
  TP{tx, +p} = t
  report(rows(U32.to_nat(e), e, rs.of((p < e : U32), tx,
    Array.new(U32, 9n, 0), Array.new(Nat, 4n, 0n),
    Grp{Array.new(U32, 13n, 0), Array.new(U32, 6n, 0), Array.new(U32, 6n, 0),
      Array.new(U32, 6n, 0), Array.new(Nat, 6n, 0n), 0}, p)))

# the rows after the header's '\n'
def run(bw: Bf) -> String:
  Bf{tx, +e} = bw
  run.h(e, header(U32.to_nat(e), False{}, 0, Array.get(U32, tx, 0)))

# the text's slots: a row is at most 44 bytes, so 48 a row, and the header
def depth(+n: Nat) -> Nat:
  (U32.log2(U32.from_nat((n * 48n + 64n : Nat))) + 1n : Nat)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(1000000n, List.length(&1, String, args))
    IO.write(run(gen(n, W{0, 20261112},
      w.str("date,region,product,quantity,price\n",
        Bf{Array.new(U32, depth(n), 0), 0}))))
