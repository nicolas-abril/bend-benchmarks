# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/sort/sort.c;
# deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# sort: read DIR/ints.bin (64-bit integers), DIR/floats.bin (doubles),
# both little-endian, and DIR/strings.txt (a string a line), DIR the first
# argument (calx's numbers input), with byte-words (four bytes a word,
# little-endian), sort each by a bottom-up merge sort written here, and
# print the elements at k * len / 10 (k = 0 .. 10, the last clamped to
# len - 1) as `%lld %.6f %s`, as sort.c prints them. As in the C, the
# numbers are the files' arrays as read (a number's low and high halves
# at words 2i and 2i + 1), compared as int64_t and double compare (see
# key), the strings are the file's bytes, each '\n' made a 0, and the array
# sorted for them holds where each starts, compared as strcmp compares.
# `%.6f` is computed exactly from the double's bits with 16-bit-limb
# arithmetic.
# Usage, as sort.c: sort DIR (calx: inputs numbers 5000000 1000000 DIR).

import Base
import ../../tools/lib/byte-words/words.bend as W
import ../../tools/lib/byte-words/io.bend as WIO

# A 64-bit word: its high and low halves
type W is Data:
  W{hi: U32, lo: U32}

# The input
# ---------

# A number's sort key (high, low): its sign bit flipped and, for a double
# (dbl = 1) whose sign bit is set, every other bit too, so that the keys'
# unsigned order is int64_t's order or the doubles' (-0 before 0; no NaN)
def key.m(+h: U32, +dbl: U32) -> U32:
  (0 - ((h >> 31n) * dbl) : U32)

# whether number a (ah, al) sorts before or with b
def w2.le(+dbl: U32, +ah: U32, +al: U32, +bh: U32, +bl: U32) -> Bool:
  +ma = key.m(ah, dbl)
  +mb = key.m(bh, dbl)
  +kah = (ah .^. (ma .|. 2147483648) : U32)
  +kbh = (bh .^. (mb .|. 2147483648) : U32)
  (kah < kbh : U32) || (U32.is_eq(kah, kbh) && ((al .^. ma) <= (bl .^. mb) : U32))

# number k (high h, low l) stored: low half at 2k, high at 2k + 1, as the
# file has them
def put2(a: Array<U32>, +k: U32, +h: U32, +l: U32) -> Array<U32>:
  Array.set(U32, Array.set(U32, a, (2 * k : U32), l), (2 * k + 1 : U32), h)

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

def show.u64(+h: U32, +l: U32) -> String:
  div6([limb((h >> 16n : U32)), limb(h), limb((l >> 16n : U32)), limb(l)], 0n, 0n)

# %lld: a negative one is - and its two's complement
def show.int(x: W) -> String:
  W{+h, +l} = x
  +neg = U32.is_eq((h >> 31n : U32), 1)
  +nl = (0 - l : U32)
  +nh = (0 - h - Bool.pick(U32, U32.is_zero(l), 0, 1) : U32)
  Bool.pick(String, neg, "-", "")
    ++ show.u64(Bool.pick(U32, neg, nh, h), Bool.pick(U32, neg, nl, l))

# Numbers as lists of 16-bit limbs (Nat), least significant first

def big.mul(xs: List<&2, Nat>, +c: Nat, +carry: Nat) -> List<&2, Nat>:
  match xs:
    case Nil{}:
      [(carry % 65536n : Nat), (carry / 65536n : Nat)]
    case +x <> t:
      +v = (x * c + carry : Nat)
      (v % 65536n : Nat) <> big.mul(t, c, (v / 65536n : Nat))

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

# `%.6f` of the double with bits (h, l): its significand M (53 bits, the
# implicit 1 unless subnormal) and exponent are M / 2^k, and printf rounds
# M * 10^6 / 2^k to an integer, ties to even. Exact while the result is
# below 2^48 (Nat's compiled range: |x| < 2.8e8; calx's doubles are below
# 10^6); no inf or NaN.
def show.dbl.r(+r: Nat) -> String:
  Nat.show((r / 1000000n : Nat)) ++ "." ++ pad(6n, (r % 1000000n : Nat))

def show.dbl(x: W) -> String:
  W{+h, +l} = x
  +e = ((h >> 20n) .&. 2047 : U32)
  +mh = Bool.pick(U32, U32.is_zero(e), (h .&. 1048575 : U32),
    ((h .&. 1048575) .|. 1048576 : U32))
  +k = Bool.pick(U32, U32.is_zero(e), 1074, (1075 - e : U32))
  Bool.pick(String, U32.is_eq((h >> 31n : U32), 1), "-", "")
    ++ show.dbl.r(big.nat(big.round(big.mul([limb(l), limb((l >> 16n : U32)), limb(mh),
      limb((mh >> 16n : U32))], 1000000n, 0n), U32.to_nat(k))))

def lines(ws: List<&2, W>, fs: List<&2, W>, ss: List<&2, String>) -> String:
  match ws fs ss:
    case w <> wt f <> ft s <> st:
      show.int(w) ++ " " ++ show.dbl(f) ++ " " ++ s ++ "\n"
        ++ lines(wt, ft, st)
    case _ _ _:
      ""

# The numbers' sort: a bottom-up merge sort, elements as (lo, hi) at 2i, 2i + 1
# ----------------------------------------------------------------------------

type R is Type:
  R{src: Array<U32>, ah: U32, al: U32, bh: U32, bl: U32}

def rd.d(+ah: U32, +al: U32, +bh: U32, r: Array<U32> & U32) -> R:
  (s, +bl) = r
  R{s, ah, al, bh, bl}

def rd.c(+j: U32, +ah: U32, +al: U32, r: Array<U32> & U32) -> R:
  (s, +bh) = r
  rd.d(ah, al, bh, Array.get(U32, s, (2 * j : U32)))

def rd.b(+j: U32, +ah: U32, r: Array<U32> & U32) -> R:
  (s, +al) = r
  rd.c(j, ah, al, Array.get(U32, s, (2 * j + 1 : U32)))

def rd.a(+i: U32, +j: U32, r: Array<U32> & U32) -> R:
  (s, +ah) = r
  rd.b(j, ah, Array.get(U32, s, (2 * i : U32)))

def rd(src: Array<U32>, +i: U32, +j: U32) -> R:
  rd.a(i, j, Array.get(U32, src, (2 * i + 1 : U32)))

type P is Type:
  P{src: Array<U32>, dst: Array<U32>}

# f elements of the merge of src's [i, m) and [j, e) into dst from k
def mg(+dbl: U32, f: Nat, r: R, dst: Array<U32>, +i: U32, +m: U32, +j: U32, +e: U32,
       +k: U32) -> P:
  match f:
    case 0n:
      R{src, ah, al, bh, bl} = r
      P{src, dst}
    case 1n+p:
      R{src, +ah, +al, +bh, +bl} = r
      +le = Bool.or(Bool.not((j < e : U32)),
        Bool.and((i < m : U32), w2.le(dbl, ah, al, bh, bl)))
      +i2 = Bool.pick(U32, le, (i + 1 : U32), i)
      +j2 = Bool.pick(U32, le, j, (j + 1 : U32))
      mg(dbl, p, rd(src, i2, j2),
        put2(dst, k, Bool.pick(U32, le, ah, bh), Bool.pick(U32, le, al, bl)),
        i2, m, j2, e, (k + 1 : U32))

def merge1(+dbl: U32, pr: P, +n: U32, +w: U32, +s: U32) -> P:
  P{src, dst} = pr
  +m = U32.min((s + w : U32), n)
  +e = U32.min((s + 2 * w : U32), n)
  mg(dbl, U32.to_nat((e - s : U32)), rd(src, s, m), dst, s, m, m, e, s)

# c merges of width w from s, src into dst
def pass(+dbl: U32, c: Nat, pr: P, +n: U32, +w: U32, +s: U32) -> P:
  match c:
    case 0n:
      pr
    case 1n+p:
      pass(dbl, p, merge1(dbl, pr, n, w, s), n, w, (s + 2 * w : U32))

def flip(pr: P) -> P:
  P{a, b} = pr
  P{b, a}

def msort(+dbl: U32, f: Nat, pr: P, +n: U32, +w: U32) -> P:
  match f:
    case 0n:
      pr
    case 1n+p:
      +c = U32.to_nat(((n + 2 * w - 1) / (2 * w) : U32))
      msort(dbl, p, flip(pass(dbl, c, pr, n, w, 0)), n, (2 * w : U32))

type AW is Type:
  AW{a: Array<U32>, w: W}

def at.l(+h: U32, r: Array<U32> & U32) -> AW:
  (a, +l) = r
  AW{a, W{h, l}}

def at.h(+i: U32, r: Array<U32> & U32) -> AW:
  (a, +h) = r
  at.l(h, Array.get(U32, a, (2 * i : U32)))

def at(a: Array<U32>, +t: Nat) -> AW:
  +i = U32.from_nat(t)
  at.h(i, Array.get(U32, a, (2 * i + 1 : U32)))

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

def sorted(+dbl: U32, +n: Nat, +d: Nat, a: Array<U32>) -> List<&2, W>:
  +n32 = U32.from_nat(n)
  +passes = (U32.log2((n32 - 1 : U32)) + 1n : Nat)
  sorted.fin(n, msort(dbl, passes, P{a, Array.new(U32, d, 0)}, n32, 1))

# The strings' sort: the same merge sort on the offsets, by strcmp
# -----------------------------------------------------------------

type T2 is Type:
  T2{tx: Array<U32>, x: U32, y: U32}

def rd2.b(+x: U32, r: Array<U32> & U32) -> T2:
  (tx, +y) = r
  T2{tx, x, y}

def rd2.a(+j: U32, r: Array<U32> & U32) -> T2:
  (tx, +x) = r
  rd2.b(x, W.byte_at(tx, j))

def rd2(tx: Array<U32>, +i: U32, +j: U32) -> T2:
  rd2.a(j, W.byte_at(tx, i))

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
      look.t(src, a, b, scmp(4294967295n, False{}, True{}, a, b, rd2(tx, a, b)))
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
        W.byte_at(tx, (p + 1 : U32)))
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
  spick.s(offs, acc, cstr(4294967295n, False{}, o, SNil{}, W.byte_at(tx, o)))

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

def ssorted(g: LS) -> List<&2, String>:
  LS{tx, offs, +cap, +n32, st} = g
  +n = U32.to_nat(n32)
  +d = U32.log2(cap)
  +passes = (U32.log2((n32 - 1 : U32)) + 1n : Nat)
  ssorted.fin(n, smsort(passes, SP{tx, offs, Array.new(U32, d, 0)}, n32, 1))

# The program
# -----------

def depth(+x: Nat) -> Nat:
  (U32.log2(U32.from_nat((x - 1n : Nat))) + 1n : Nat)

# a .bin file's numbers (8 bytes each) and how many
type NK is Type:
  NK{w: Array<U32>, n: Nat}

def nums(r: Array<U32> & U32) -> NK:
  (a, +size) = r
  NK{a, U32.to_nat((size / 8 : U32))}

def run(ni: NK, nf: NK, ls: LS) -> String:
  NK{ints, +n} = ni
  NK{fl, +m} = nf
  lines(sorted(0, n, depth((2n * n : Nat)), ints), sorted(1, m, depth((2n * m : Nat)), fl),
    ssorted(ls))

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
    +dir : String = arg(1n, args)
    ib : Array<U32> & U32 <- WIO.read(dir ++ "/ints.bin")
    fb : Array<U32> & U32 <- WIO.read(dir ++ "/floats.bin")
    tb : Array<U32> & U32 <- WIO.read(dir ++ "/strings.txt")
    IO.write(run(nums(ib), nums(fb), lines.of(tb)))
