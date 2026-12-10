# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/sort/sort.c, its
# input generated in the program by bench/inputs.calx's numbers generator;
# deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# sort: N 63-bit integers, N doubles in [0, 1e6) and S strings of 8 to 16
# lowercase letters, drawn as inputs.calx's `numbers` draws them (an
# integer and a double per index, then the strings), each array sorted by
# a bottom-up merge sort written here, and the elements at k * len / 10
# (k = 0 .. 10, the last clamped to len - 1) printed as `%lld %.6f %s`, as
# sort.c prints them. As in the C, the numbers are arrays (Array<U32>, a
# number's high and low halves at 2i and 2i + 1), the strings are bytes in
# one buffer, each ended by a 0, and the array sorted for them holds where
# each starts, compared as strcmp compares. N = 5,000,000 and S =
# 1,000,000 (calx's sizes) times the length of IO.args. A double is kept
# as m = next >> 11, the 53-bit integer the double is m / 2^53 * 1e6 of:
# the doubles' order is the order of m, and `%.6f` is computed exactly
# from m with 16-bit-limb arithmetic.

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

# x >> 1 and x >> 11
def shr1(x: W) -> W:
  W{+h, +l} = x
  W{(h >> 1n : U32), ((l >> 1n) .|. (h << 31n) : U32)}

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

def put2(a: Array<U32>, +k: U32, +h: U32, +l: U32) -> Array<U32>:
  Array.set(U32, Array.set(U32, a, (2 * k : U32), h), (2 * k + 1 : U32), l)

def putw(a: Array<U32>, +k: U32, x: W) -> Array<U32>:
  W{+h, +l} = x
  put2(a, k, h, l)

type GA is Type:
  GA{s: W, ints: Array<U32>, fl: Array<U32>}

# n indices: an integer (next >> 1), then a double (its m, next >> 11)
def gena(n: Nat, +i: U32, s: W, ints: Array<U32>, fl: Array<U32>) -> GA:
  match n:
    case 0n:
      GA{s, ints, fl}
    case 1n+p:
      +t1 = step(s)
      +t2 = step(t1)
      gena(p, (i + 1 : U32), t2, putw(ints, i, shr1(out(t1))),
        putw(fl, i, shr11(out(t2))))

# The strings: their letters in one byte buffer tx, one byte a slot, each
# string ended by a 0 (as sort.c's strings.txt once its '\n's are 0s), and
# offs[i] where string i starts (sort.c's char **strs)

type LW is Type:
  LW{s: W, tx: Array<U32>}

# k letters, each 'a' + below(26), into tx from p, then the 0
def letters(k: Nat, s: W, tx: Array<U32>, +p: U32) -> LW:
  match k:
    case 0n:
      LW{s, Array.set(U32, tx, p, 0)}
    case 1n+q:
      +t = step(s)
      letters(q, t, Array.set(U32, tx, p, (97 + below(out(t), 26) : U32)),
        (p + 1 : U32))

type SG is Type:
  SG{s: W, tx: Array<U32>, offs: Array<U32>, p: U32}

def strs.put(offs: Array<U32>, +i: U32, +p: U32, +len: U32, r: LW) -> SG:
  LW{s, tx} = r
  SG{s, tx, Array.set(U32, offs, i, p), (p + len + 1 : U32)}

# n strings from i: each its length, 8 + below(9), then its letters
def strs(n: Nat, +i: U32, g: SG) -> SG:
  match n:
    case 0n:
      g
    case 1n+q:
      SG{s, tx, offs, +p} = g
      +t = step(s)
      +len = (8 + below(out(t), 9) : U32)
      strs(q, (i + 1 : U32),
        strs.put(offs, i, p, len, letters(U32.to_nat(len), t, tx, p)))

# The printed elements
# --------------------

# the index printed k-th: k * n / 10, at most n - 1
def target(+k: Nat, +n: Nat) -> Nat:
  +i = (k * n / 10n : Nat)
  Bool.pick(Nat, (i < n : Nat), i, (n - 1n : Nat))

# Printing
# --------

def pad(k: Nat, +x: Nat) -> String:
  match k:
    case 0n:
      ""
    case 1n+p:
      pad(p, (x / 10n : Nat)) ++ Nat.show((x % 10n : Nat))

# a 63-bit integer: the 16-bit digits, high to low, divided by 10^6
def div6(ds: List<&2, Nat>, +q: Nat, +r: Nat) -> String:
  match ds:
    case Nil{}:
      Bool.pick(String, Nat.is_eq(q, 0n), Nat.show(r),
        Nat.show(q) ++ pad(6n, r))
    case +d <> t:
      +c = (r * 65536n + d : Nat)
      div6(t, (q * 65536n + c / 1000000n : Nat), (c % 1000000n : Nat))

def limb(+x: U32) -> Nat:
  U32.to_nat((x .&. 65535 : U32))

def show.int(x: W) -> String:
  W{+h, +l} = x
  div6([limb((h >> 16n : U32)), limb(h), limb((l >> 16n : U32)), limb(l)], 0n, 0n)

# Numbers as lists of 16-bit limbs (Nat), least significant first

def big.mul(xs: List<&2, Nat>, +c: Nat, +carry: Nat) -> List<&2, Nat>:
  match xs:
    case Nil{}:
      [(carry % 65536n : Nat), (carry / 65536n : Nat)]
    case +x <> t:
      +v = (x * c + carry : Nat)
      (v % 65536n : Nat) <> big.mul(t, c, (v / 65536n : Nat))

# the bit length: j is the bit position of xs's first limb
def big.bits(xs: List<&2, Nat>, +j: Nat, +acc: Nat) -> Nat:
  match xs:
    case Nil{}:
      acc
    case +x <> t:
      +l = (j + 1n + U32.log2(U32.from_nat(x)) : Nat)
      big.bits(t, (j + 16n : Nat), Bool.pick(Nat, Nat.is_eq(x, 0n), acc, l))

def big.drop(xs: List<&2, Nat>, k: Nat) -> List<&2, Nat>:
  match xs k:
    case Nil{} _:
      Nil{}
    case x <> t 0n:
      x <> t
    case x <> t 1n+p:
      big.drop(t, p)

# xs (most significant limb first) shifted right by b < 16 bits, the bits
# carried from above in c, onto acc (least significant first)
def big.shb(xs: List<&2, Nat>, +p: Nat, +c: Nat, acc: List<&2, Nat>) ->
  List<&2, Nat>:
  match xs:
    case Nil{}:
      acc
    case +x <> t:
      big.shb(t, p, (x % p : Nat),
        (x / p + c * (65536n / p) : Nat) <> acc)

def big.shr(xs: List<&2, Nat>, +k: Nat) -> List<&2, Nat>:
  big.shb(List.reverse(&2, Nat, big.drop(xs, (k / 16n : Nat))),
    Nat.pow(2n, (k % 16n : Nat)), 0n, Nil{})

# whether the bits of xs below bit k are all 0; w: k >= 16
def big.low0(xs: List<&2, Nat>, +k: Nat, w: Bool) -> Bool:
  match xs w:
    case Nil{} _:
      True{}
    case +x <> t True{}:
      Bool.and(Nat.is_eq(x, 0n),
        big.low0(t, (k - 16n : Nat), (k >= 32n : Nat)))
    case +x <> t False{}:
      Nat.is_eq((x % Nat.pow(2n, k) : Nat), 0n)

def big.inc(xs: List<&2, Nat>, +c: Nat) -> List<&2, Nat>:
  match xs:
    case Nil{}:
      [c]
    case +x <> t:
      +v = (x + c : Nat)
      (v % 65536n : Nat) <> big.inc(t, (v / 65536n : Nat))

def big.odd(xs: List<&2, Nat>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case +x <> t:
      Nat.is_eq((x % 2n : Nat), 1n)

def big.round.fin(q: List<&2, Nat>, up: Bool) -> List<&2, Nat>:
  match up:
    case True{}:
      big.inc(q, 1n)
    case False{}:
      q

# xs / 2^(k + 1) rounded to nearest, ties to even, from q2 = xs >> k and
# whether the bits below k are 0
def big.round.go(+q2: List<&2, Nat>, z: Bool) -> List<&2, Nat>:
  +q = big.shr(q2, 1n)
  big.round.fin(q, Bool.and(big.odd(q2), Bool.or(Bool.not(z), big.odd(q))))

# xs / 2^k rounded to nearest, ties to even
def big.round(+xs: List<&2, Nat>, +k: Nat) -> List<&2, Nat>:
  match k:
    case 0n:
      xs
    case 1n+p:
      big.round.go(big.shr(xs, p), big.low0(xs, p, (p >= 16n : Nat)))

def big.nat(xs: List<&2, Nat>) -> Nat:
  match xs:
    case Nil{}:
      0n
    case +x <> t:
      (x + 65536n * big.nat(t) : Nat)

# `%.6f` of the double m / 2^53 * 1e6: P = m * 10^6 rounded to 53
# significant bits is Q * 2^s, the double is Q / 2^(53 - s), and printf
# rounds Q * 10^6 / 2^(53 - s) to an integer, ties to even
def show.dbl.q(+q: List<&2, Nat>, +s: Nat) -> String:
  +r = big.nat(big.round(big.mul(q, 1000000n, 0n), (53n - s : Nat)))
  Nat.show((r / 1000000n : Nat)) ++ "." ++ pad(6n, (r % 1000000n : Nat))

def show.dbl.p(+p: List<&2, Nat>, +l: Nat) -> String:
  +s = Bool.pick(Nat, (l > 53n : Nat), (l - 53n : Nat), 0n)
  show.dbl.q(big.round(p, s), s)

def show.dbl(x: W) -> String:
  W{+h, +l} = x
  +p = big.mul([limb(l), limb((l >> 16n : U32)), limb(h), limb((h >> 16n : U32))],
    1000000n, 0n)
  show.dbl.p(p, big.bits(p, 0n, 0n))

def lines(ws: List<&2, W>, fs: List<&2, W>, ss: List<&2, String>) -> String:
  match ws fs ss:
    case w <> wt f <> ft s <> st:
      show.int(w) ++ " " ++ show.dbl(f) ++ " " ++ s ++ "\n" ++ lines(wt, ft, st)
    case _ _ _:
      ""

# The numbers' sort: a bottom-up merge sort, elements as (hi, lo) at 2i, 2i + 1
# ----------------------------------------------------------------------------

type R is Type:
  R{src: Array<U32>, ah: U32, al: U32, bh: U32, bl: U32}

def rd.d(+ah: U32, +al: U32, +bh: U32, r: Array<U32> & U32) -> R:
  (s, +bl) = r
  R{s, ah, al, bh, bl}

def rd.c(+j: U32, +ah: U32, +al: U32, r: Array<U32> & U32) -> R:
  (s, +bh) = r
  rd.d(ah, al, bh, Array.get(U32, s, (2 * j + 1 : U32)))

def rd.b(+j: U32, +ah: U32, r: Array<U32> & U32) -> R:
  (s, +al) = r
  rd.c(j, ah, al, Array.get(U32, s, (2 * j : U32)))

def rd.a(+i: U32, +j: U32, r: Array<U32> & U32) -> R:
  (s, +ah) = r
  rd.b(j, ah, Array.get(U32, s, (2 * i + 1 : U32)))

def rd(src: Array<U32>, +i: U32, +j: U32) -> R:
  rd.a(i, j, Array.get(U32, src, (2 * i : U32)))

def w2.le(+ah: U32, +al: U32, +bh: U32, +bl: U32) -> Bool:
  (ah < bh : U32) || (U32.is_eq(ah, bh) && (al <= bl : U32))

type P is Type:
  P{src: Array<U32>, dst: Array<U32>}

# f elements of the merge of src's [i, m) and [j, e) into dst from k
def mg(f: Nat, r: R, dst: Array<U32>, +i: U32, +m: U32, +j: U32, +e: U32,
       +k: U32) -> P:
  match f:
    case 0n:
      R{src, ah, al, bh, bl} = r
      P{src, dst}
    case 1n+p:
      R{src, +ah, +al, +bh, +bl} = r
      +le = Bool.or(Bool.not((j < e : U32)),
        Bool.and((i < m : U32), w2.le(ah, al, bh, bl)))
      +i2 = Bool.pick(U32, le, (i + 1 : U32), i)
      +j2 = Bool.pick(U32, le, j, (j + 1 : U32))
      mg(p, rd(src, i2, j2),
        put2(dst, k, Bool.pick(U32, le, ah, bh), Bool.pick(U32, le, al, bl)),
        i2, m, j2, e, (k + 1 : U32))

def merge1(pr: P, +n: U32, +w: U32, +s: U32) -> P:
  P{src, dst} = pr
  +m = U32.min((s + w : U32), n)
  +e = U32.min((s + 2 * w : U32), n)
  mg(U32.to_nat((e - s : U32)), rd(src, s, m), dst, s, m, m, e, s)

# c merges of width w from s, src into dst
def pass(c: Nat, pr: P, +n: U32, +w: U32, +s: U32) -> P:
  match c:
    case 0n:
      pr
    case 1n+p:
      pass(p, merge1(pr, n, w, s), n, w, (s + 2 * w : U32))

def flip(pr: P) -> P:
  P{a, b} = pr
  P{b, a}

def msort(f: Nat, pr: P, +n: U32, +w: U32) -> P:
  match f:
    case 0n:
      pr
    case 1n+p:
      +c = U32.to_nat(((n + 2 * w - 1) / (2 * w) : U32))
      msort(p, flip(pass(c, pr, n, w, 0)), n, (2 * w : U32))

type AW is Type:
  AW{a: Array<U32>, w: W}

def at.l(+h: U32, r: Array<U32> & U32) -> AW:
  (a, +l) = r
  AW{a, W{h, l}}

def at.h(+i: U32, r: Array<U32> & U32) -> AW:
  (a, +h) = r
  at.l(h, Array.get(U32, a, (2 * i + 1 : U32)))

def at(a: Array<U32>, +t: Nat) -> AW:
  +i = U32.from_nat(t)
  at.h(i, Array.get(U32, a, (2 * i : U32)))

def picka(c: Nat, +k: Nat, +n: Nat, r: AW, acc: List<&2, W>) -> List<&2, W>:
  match c:
    case 0n:
      AW{a, w} = r
      acc
    case 1n+p:
      AW{a, w} = r
      picka(p, (k + 1n : Nat), n, at(a, target((k + 1n : Nat), n)), w <> acc)

def sorted.fin(+n: Nat, pr: P) -> List<&2, W>:
  P{s, t} = pr
  List.reverse(&2, W, picka(11n, 0n, n, at(s, target(0n, n)), Nil{}))

def sorted(+n: Nat, +d: Nat, a: Array<U32>) -> List<&2, W>:
  +n32 = U32.from_nat(n)
  +passes = (U32.log2((n32 - 1 : U32)) + 1n : Nat)
  sorted.fin(n, msort(passes, P{a, Array.new(U32, d, 0)}, n32, 1))

# The strings' sort: the same merge sort on the offsets, by strcmp
# -----------------------------------------------------------------

type T2 is Type:
  T2{tx: Array<U32>, x: U32, y: U32}

def rd2.b(+x: U32, r: Array<U32> & U32) -> T2:
  (tx, +y) = r
  T2{tx, x, y}

def rd2.a(+j: U32, r: Array<U32> & U32) -> T2:
  (tx, +x) = r
  rd2.b(x, Array.get(U32, tx, j))

def rd2(tx: Array<U32>, +i: U32, +j: U32) -> T2:
  rd2.a(j, Array.get(U32, tx, i))

# strcmp(tx + a, tx + b) <= 0, f bytes at most: x and y the bytes at a and
# b; at the first that differ, or at a 0 in both, it is x <= y
type TB is Type:
  TB{tx: Array<U32>, le: Bool}

# done: a pair of bytes that differ, or a 0 in both, was met, and le is
# what it said
def scmp(f: Nat, done: Bool, le: Bool, +a: U32, +b: U32, r: T2) -> TB:
  match f done:
    case 1n+q False{}:
      T2{tx, +x, +y} = r
      scmp(q, U32.is_ne(x, y) || U32.is_zero(x), (x <= y : U32), (a + 1 : U32),
        (b + 1 : U32), rd2(tx, (a + 1 : U32), (b + 1 : U32)))
    case _ _:
      T2{tx, x, y} = r
      TB{tx, le}

type R1 is Type:
  R1{src: Array<U32>, a: U32, b: U32}

def rd1.b(+a: U32, r: Array<U32> & U32) -> R1:
  (s, +b) = r
  R1{s, a, b}

def rd1.a(+j: U32, r: Array<U32> & U32) -> R1:
  (s, +a) = r
  rd1.b(a, Array.get(U32, s, j))

def rd1(src: Array<U32>, +i: U32, +j: U32) -> R1:
  rd1.a(j, Array.get(U32, src, i))

type SP is Type:
  SP{tx: Array<U32>, src: Array<U32>, dst: Array<U32>}

# A merge step's view: the heads a (at i) and b (at j) of the two runs and
# whether a goes first (le)
type SR is Type:
  SR{src: Array<U32>, tx: Array<U32>, a: U32, b: U32, le: Bool}

def look.t(src: Array<U32>, +a: U32, +b: U32, tb: TB) -> SR:
  TB{tx, le} = tb
  SR{src, tx, a, b, le}

# l: the left run has elements left; r: the right one has
def look.c(src: Array<U32>, +a: U32, +b: U32, l: Bool, r: Bool, tx: Array<U32>) -> SR:
  match l r:
    case True{} True{}:
      look.t(src, a, b, scmp(18n, False{}, True{}, a, b, rd2(tx, a, b)))
    case l2 _:
      SR{src, tx, a, b, l2}

def look.r(+i: U32, +m: U32, +j: U32, +e: U32, tx: Array<U32>, r: R1) -> SR:
  R1{src, +a, +b} = r
  look.c(src, a, b, (i < m : U32), (j < e : U32), tx)

def look(src: Array<U32>, tx: Array<U32>, +i: U32, +m: U32, +j: U32, +e: U32) -> SR:
  look.r(i, m, j, e, tx, rd1(src, i, j))

# f elements of the merge of src's [i, m) and [j, e) into dst from k
def smg(f: Nat, s: SR, dst: Array<U32>, +i: U32, +m: U32, +j: U32, +e: U32,
        +k: U32) -> SP:
  match f:
    case 0n:
      SR{src, tx, a, b, le} = s
      SP{tx, src, dst}
    case 1n+p:
      SR{src, tx, +a, +b, +le} = s
      +i2 = Bool.pick(U32, le, (i + 1 : U32), i)
      +j2 = Bool.pick(U32, le, j, (j + 1 : U32))
      smg(p, look(src, tx, i2, m, j2, e),
        Array.set(U32, dst, k, Bool.pick(U32, le, a, b)), i2, m, j2, e, (k + 1 : U32))

def smerge1(pr: SP, +n: U32, +w: U32, +s: U32) -> SP:
  SP{tx, src, dst} = pr
  +m = U32.min((s + w : U32), n)
  +e = U32.min((s + 2 * w : U32), n)
  smg(U32.to_nat((e - s : U32)), look(src, tx, s, m, m, e), dst, s, m, m, e, s)

def spass(c: Nat, pr: SP, +n: U32, +w: U32, +s: U32) -> SP:
  match c:
    case 0n:
      pr
    case 1n+p:
      spass(p, smerge1(pr, n, w, s), n, w, (s + 2 * w : U32))

def sflip(pr: SP) -> SP:
  SP{t, a, b} = pr
  SP{t, b, a}

def smsort(f: Nat, pr: SP, +n: U32, +w: U32) -> SP:
  match f:
    case 0n:
      pr
    case 1n+p:
      +c = U32.to_nat(((n + 2 * w - 1) / (2 * w) : U32))
      smsort(p, sflip(spass(c, pr, n, w, 0)), n, (2 * w : U32))

# The picked strings, read back from the buffer up to their 0
type TS is Type:
  TS{tx: Array<U32>, s: String}

# done: the 0 was read
def cstr(f: Nat, done: Bool, +p: U32, +acc: String, r: Array<U32> & U32) -> TS:
  match f done:
    case 1n+q False{}:
      (tx, +c) = r
      +z = U32.is_zero(c)
      cstr(q, z, (p + 1 : U32), Bool.pick(String, z, acc, SCon{Chr{c}, acc}),
        Array.get(U32, tx, (p + 1 : U32)))
    case _ _:
      (tx, c) = r
      TS{tx, String.reverse(acc)}

type AS is Type:
  AS{tx: Array<U32>, offs: Array<U32>, acc: List<&2, String>}

def spick.s(offs: Array<U32>, acc: List<&2, String>, r: TS) -> AS:
  TS{tx, w} = r
  AS{tx, offs, w <> acc}

def spick.o(tx: Array<U32>, acc: List<&2, String>, r: Array<U32> & U32) -> AS:
  (offs, +o) = r
  spick.s(offs, acc, cstr(18n, False{}, o, SNil{}, Array.get(U32, tx, o)))

def spick(c: Nat, +k: Nat, +n: Nat, s: AS) -> List<&2, String>:
  match c:
    case 0n:
      AS{tx, offs, acc} = s
      List.reverse(&2, String, acc)
    case 1n+p:
      AS{tx, offs, acc} = s
      spick(p, (k + 1n : Nat), n, spick.o(tx, acc,
        Array.get(U32, offs, U32.from_nat(target(k, n)))))

def ssorted.fin(+n: Nat, pr: SP) -> List<&2, String>:
  SP{tx, s, t} = pr
  spick(11n, 0n, n, AS{tx, s, Nil{}})

def ssorted(+n: Nat, +d: Nat, g: SG) -> List<&2, String>:
  SG{s, tx, offs, p} = g
  +n32 = U32.from_nat(n)
  +passes = (U32.log2((n32 - 1 : U32)) + 1n : Nat)
  ssorted.fin(n, smsort(passes, SP{tx, offs, Array.new(U32, d, 0)}, n32, 1))

# The program
# -----------

def depth(+x: Nat) -> Nat:
  (U32.log2(U32.from_nat((x - 1n : Nat))) + 1n : Nat)

def run(+n: Nat, +ns: Nat, g: GA) -> String:
  GA{s, ints, fl} = g
  +ds = depth(ns)
  lines(sorted(n, depth((2n * n : Nat)), ints), sorted(n, depth((2n * n : Nat)), fl),
    ssorted(ns, ds, strs(ns, 0, SG{s, Array.new(U32, depth((17n * ns : Nat)), 0),
      Array.new(U32, ds, 0), 0})))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +k : Nat = List.length(&1, String, args)
    +n : Nat = Nat.mul(5000000n, k)
    +ns : Nat = Nat.mul(1000000n, k)
    +d : Nat = depth((2n * n : Nat))
    IO.write(run(n, ns, gena(n, 0, W{0, 5150}, Array.new(U32, d, 0),
      Array.new(U32, d, 0))))
