# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's ammunition (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/ammunition/: ammunition.c, the test; arithm.c and bits.c,
# Vladimir Makarov's arbitrary precision integer and bit string packages from
# the DINO language's AMMUNITION library; ammunition_libc.c, TACLeBench's
# string and memory functions); deviations in tacle/README.md.
# Licence: GPL-2.0 and LGPL-2.0, as ammunition is ("License: GPL 2 and
# LGPL 2", ammunition.c's header; LICENSES/GPL-2.0, LICENSES/LGPL-2.0). The
# parts that port arithm.c and bits.c (the "arithm.c" and "bits.c" sections)
# are LGPL-2.0 (or later), as those files are upstream (dino-lang/dino,
# AMMUNITION/: GNU Library General Public License, version 2 or later); the
# rest, which ports ammunition.c's tests and ammunition_libc.c, is GPL-2.0.
# Copyright (C) 1997-2016 Vladimir Makarov (arithm.c, bits.c).
#
# ammunition: TACLeBench's test of two packages, RUNS times. bits: bit
# strings (test, set, copy, move, compare runs of bits at any bit offset in
# byte arrays), checked by 7 tests on two 8-byte strings. arithm: integers
# of any size in bytes, big-endian, two's complement, with an overflow bit
# (add, subtract, multiply, divide by Knuth's algorithm D or by a digit,
# remainder, shifts, and/or/not, comparisons, size changes, from and to
# decimal strings), checked by 35 tests on 4-byte numbers: eleven of them
# loop 4000 times over i (sprintf i and a second operand, read both with
# integer_from_string, operate, write the result with integer_to_string,
# check it with atoi or strcmp), the others try fixed cases. The C's byte
# arrays (the tests' buffers, the packages' local arrays, the string
# literals) live at fixed offsets of one Array<U32> of 1024 slots, a byte a
# slot; a pointer is an offset; the overflow bit is returned by the
# functions that set it. Run k (0, 1, ..) starts each of the eleven loops at
# its i + k. Prints the run count and a hash (h = h * 31 + v) of the values
# the loops check (the overflow bit, then atoi's or strcmp's result) and of
# each run's result (0: every test passed). RUNS is 240 times the number of
# command-line words (1 with no arguments).
#
# Every read of the Array hands the array back in a pair, and bend2 does not
# let a def destructure a pair it computed, so each def is cut after each
# such call into continuation defs (name.k1, name.k2, ..) that take the pair
# as a parameter and the def's live variables.

import Base

# The memory
# ----------

# The C's byte arrays live at fixed offsets of one Array<U32> of 1024
# slots, a byte a slot; a C pointer is an offset into it. The arithm test's
# str[20], s[20], d[4], e[4], g[6]; the bits test's str[8], str1[8]; a
# region per local byte array of the library (functions are not
# re-entered, so one each is enough); the string literals at 256 on, 16
# slots each.
def STR() -> U32:
  0

def S() -> U32:
  32

def D() -> U32:
  64

def E() -> U32:
  72

def G() -> U32:
  80

def BSTR() -> U32:
  96

def BSTR1() -> U32:
  104

# multiply_unsigned_integer_without_overflow_reaction's long_result
def LONG() -> U32:
  128

# multiply_integer's op1_complementary and op2_complementary
def MC1() -> U32:
  144

def MC2() -> U32:
  152

# divide_integer's op1_complementary and op2_complementary
def DC1() -> U32:
  160

def DC2() -> U32:
  168

# divide_unsigned_integer_without_overflow_reaction's scaled_op1,
# normalized_op2 and extended_normalized_op2
def SCL() -> U32:
  176

def NRM() -> U32:
  184

def EXT() -> U32:
  192

# unsigned_integer_remainder's temporary
def TMP() -> U32:
  200

# unsigned_integer_to_based_string's and integer_to_based_string's
# operand_copy
def OC() -> U32:
  208

def OC2() -> U32:
  216

# the string literals, at 256 + 16 * index
def L_m2147483649() -> U32:
  256

def L_2147483648() -> U32:
  272

def L_4294967296() -> U32:
  288

def L_1() -> U32:
  304

def L_0() -> U32:
  320

def L_2() -> U32:
  336

def L_10() -> U32:
  352

def L_1348() -> U32:
  368

def L_134890() -> U32:
  384

def L_m1348() -> U32:
  400

def L_m134890() -> U32:
  416

def L_m10() -> U32:
  432

def L_m1000000() -> U32:
  448

def L_1000000() -> U32:
  464

def L_70000() -> U32:
  480

def L_30000() -> U32:
  496

def L_11230000() -> U32:
  512

def L_40000() -> U32:
  528

def L_m33000() -> U32:
  544

def L_m30000() -> U32:
  560

def L_m11230000() -> U32:
  576

def L_4294967295() -> U32:
  592

def L_96() -> U32:
  608

def L_m1() -> U32:
  624

def L_5() -> U32:
  640

def L_16() -> U32:
  656

def L_m6() -> U32:
  672

def L_m17() -> U32:
  688

def L_345088() -> U32:
  704

def L_1105018880() -> U32:
  720

def L_m345088() -> U32:
  736

def L_m1105018880() -> U32:
  752

def L_1380() -> U32:
  768

def L_64() -> U32:
  784

def L_4294965947() -> U32:
  800

def L_m1349() -> U32:
  816


# C ints (two's complement in a U32)
# ---------------------------------

def I32.flip(+a: U32) -> U32:
  U32.xor(a, 2147483648)

def I32.is_neg(+a: U32) -> Bool:
  U32.is_ne(U32.and(a, 2147483648), 0)

def I32.is_lt(+a: U32, +b: U32) -> Bool:
  U32.is_lt(I32.flip(a), I32.flip(b))

def I32.is_gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(I32.flip(a), I32.flip(b))

def I32.is_le(+a: U32, +b: U32) -> Bool:
  U32.is_le(I32.flip(a), I32.flip(b))

def I32.is_ge(+a: U32, +b: U32) -> Bool:
  U32.is_ge(I32.flip(a), I32.flip(b))

def I32.abs(+a: U32) -> U32:
  Bool.pick(U32, I32.is_neg(a), (0 - a : U32), a)

# a / b as C ints (truncates toward zero)
def I32.div(+a: U32, +b: U32) -> U32:
  +q = (I32.abs(a) / I32.abs(b) : U32)
  Bool.pick(U32, Bool.xor(I32.is_neg(a), I32.is_neg(b)), (0 - q : U32), q)

def shl(+x: U32, +n: U32) -> U32:
  U32.shln(x, U32.to_nat(n))

def shr(+x: U32, +n: U32) -> U32:
  U32.shrn(x, U32.to_nat(n))

# r, or 1 if b (C: if (b) result = 1)
def orb(+r: U32, b: Bool) -> U32:
  U32.or(r, Bool.to_u32(b))

# the run's hash: h * 31 + v
def fold(+h: U32, +v: U32) -> U32:
  (h * 31 + v : U32)

# The run's state: the memory, the test's result and the hash
type St is Type:
  St{m: Array<U32>, r: U32, h: U32}

# ammunition_libc.c
# -----------------

def isdigit(+c: U32) -> Bool:
  (c >= 48 : U32) && (c <= 57 : U32)

def isspace(+c: U32) -> Bool:
  U32.is_eq(c, 32) || U32.is_eq(c, 9) || U32.is_eq(c, 10) || U32.is_eq(c, 13)

# memcpy: n bytes from s to d, first to last
@unsafe def memcpy.go(n: Nat, +d: U32, +s: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      memcpy.go.k1(d, s, p, m[s])

@unsafe def memcpy.go.k1(+d: U32, +s: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  memcpy.go(p, (d + 1 : U32), (s + 1 : U32), m[d] <- x)

def memcpy(m: Array<U32>, +d: U32, +s: U32, +n: U32) -> Array<U32>:
  memcpy.go(U32.to_nat(n), d, s, m)

@unsafe def memset.go(n: Nat, +d: U32, +c: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      memset.go(p, (d + 1 : U32), c, m[d] <- c)

def memset(m: Array<U32>, +d: U32, +c: U32, +n: U32) -> Array<U32>:
  memset.go(U32.to_nat(n), d, U32.and(c, 255), m)

# memcmp: the first difference of n bytes, *p1 - *p2, or 0
@unsafe def memcmp.go(n: Nat, +a: U32, +b: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, 0)
    case 1n+p:
      memcmp.go.k1(a, b, p, m[a])

@unsafe def memcmp.go.k1(+a: U32, +b: U32, +p: Nat, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r1
  memcmp.go.k2(a, b, p, x, m[b])

@unsafe def memcmp.go.k2(+a: U32, +b: U32, +p: Nat, +x: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +y) = r2
  memcmp.at(U32.is_ne(x, y), p, a, b, (x - y : U32), m)

@unsafe def memcmp.at(ne: Bool, p: Nat, +a: U32, +b: U32, +df: U32, m: Array<U32>) -> Array<U32> & U32:
  match ne:
    case True{}:
      (m, df)
    case False{}:
      memcmp.go(p, (a + 1 : U32), (b + 1 : U32), m)

def memcmp(m: Array<U32>, +a: U32, +b: U32, +n: U32) -> Array<U32> & U32:
  memcmp.go(U32.to_nat(n), a, b, m)

# memmove's copy from the last byte: i from n - 1 down to 0
@unsafe def memmove.back(n: Nat, +i: U32, +d: U32, +s: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      memmove.back.k1(i, d, s, p, m[(s + i : U32)])

@unsafe def memmove.back.k1(+i: U32, +d: U32, +s: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  memmove.back(p, (i - 1 : U32), d, s, m[(d + i : U32)] <- x)

# disjoint: memcpy; s1 below s2 and overlapping: a forward copy (the same
# loop as memcpy's); else a backward copy
def memmove.at(dis: Bool, fwd: Bool, +s1: U32, +s2: U32, +n: U32, m: Array<U32>) -> Array<U32>:
  match dis fwd:
    case True{} _:
      memcpy(m, s1, s2, n)
    case False{} True{}:
      memcpy.go(U32.to_nat(n), s1, s2, m)
    case False{} False{}:
      memmove.back(U32.to_nat(n), (n - 1 : U32), s1, s2, m)

def memmove(m: Array<U32>, +s1: U32, +s2: U32, +n: U32) -> Array<U32>:
  memmove.at(((s1 < s2 : U32) && (s1 + n <= s2 : U32)) || ((s2 < s1 : U32) && (s2 + n <= s1 : U32)),
    (s1 < s2 : U32) && (s1 + n > s2 : U32), s1, s2, n, m)

@unsafe def strcmp.go(n: Nat, +a: U32, +b: U32, m: Array<U32>) -> Array<U32> & U32:
  strcmp.go.k1(n, a, b, m[a])

@unsafe def strcmp.go.k1(+n: Nat, +a: U32, +b: U32, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r1
  strcmp.go.k2(n, a, b, x, m[b])

@unsafe def strcmp.go.k2(+n: Nat, +a: U32, +b: U32, +x: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +y) = r2
  strcmp.at(n, U32.is_ne(x, 0) && U32.is_eq(x, y), a, b, (x - y : U32), m)

@unsafe def strcmp.at(n: Nat, more: Bool, +a: U32, +b: U32, +df: U32, m: Array<U32>) -> Array<U32> & U32:
  match n more:
    case 1n+p True{}:
      strcmp.go(p, (a + 1 : U32), (b + 1 : U32), m)
    case _ _:
      (m, df)

def strcmp(m: Array<U32>, +a: U32, +b: U32) -> Array<U32> & U32:
  strcmp.go(32n, a, b, m)

# atoi's do-while: result = result * 10 + digit while the next byte is not 0
@unsafe def atoi.go(n: Nat, +p: U32, +res: U32, m: Array<U32>) -> Array<U32> & U32:
  atoi.go.k1(n, p, res, m[p])

@unsafe def atoi.go.k1(+n: Nat, +p: U32, +res: U32, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = r1
  +res2 = (res * 10 + (c - 48) : U32)
  atoi.go.k2(n, p, res2, m[(p + 1 : U32)])

@unsafe def atoi.go.k2(+n: Nat, +p: U32, +res2: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c2) = r2
  atoi.at(n, U32.is_ne(c2, 0), (p + 1 : U32), res2, m)

@unsafe def atoi.at(n: Nat, more: Bool, +p: U32, +res: U32, m: Array<U32>) -> Array<U32> & U32:
  match n more:
    case 1n+q True{}:
      atoi.go(q, p, res, m)
    case _ _:
      (m, res)

@unsafe def atoi(m: Array<U32>, +s: U32) -> Array<U32> & U32:
  atoi.k1(s, m[s])

@unsafe def atoi.k1(+s: U32, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = r1
  +neg = U32.is_eq(c, 45)
  atoi.k2(neg, atoi.go(16n, Bool.pick(U32, neg || U32.is_eq(c, 43), (s + 1 : U32), s), 0, m))

@unsafe def atoi.k2(+neg: Bool, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +v) = r2
  (m, (Bool.pick(U32, neg, (0 - 1 : U32), 1) * v : U32))

# sprintf_d's digit count: do { digits++; c /= 10 } while c != 0 (C: long long)
@unsafe def ndig.d(n: Nat, go: Bool, +c: U32, +d: U32) -> U32:
  match n go:
    case 1n+p True{}:
      +c2 = I32.div(c, 10)
      ndig.d(p, U32.is_ne(c2, 0), c2, (d + 1 : U32))
    case _ _:
      d

# do { s[--wp] = 48 + |c| % 10; c /= 10 } while c != 0
@unsafe def wdig.d(n: Nat, go: Bool, +c: U32, +wp: U32, +s: U32, m: Array<U32>) -> Array<U32>:
  match n go:
    case 1n+p True{}:
      +w = (wp - 1 : U32)
      +c2 = I32.div(c, 10)
      wdig.d(p, U32.is_ne(c2, 0), c2, w, s, m[(s + w : U32)] <- (48 + (I32.abs(c) % 10) : U32))
    case _ _:
      m

def minus_if(neg: Bool, +s: U32, m: Array<U32>) -> Array<U32>:
  match neg:
    case True{}:
      m[s] <- 45
    case False{}:
      m

# sprintf_d(s, number): number in decimal, then a 0
def sprintf_d(m: Array<U32>, +s: U32, +num: U32) -> Array<U32>:
  +digits = ndig.d(16n, True{}, num, 0)
  +neg = I32.is_neg(num)
  +wp = Bool.pick(U32, neg, (digits + 1 : U32), digits)
  m = minus_if(neg, s, m)
  m[(s + wp : U32)] <- 0
  wdig.d(16n, True{}, num, wp, s, m)

@unsafe def ndig.u(n: Nat, go: Bool, +c: U32, +d: U32) -> U32:
  match n go:
    case 1n+p True{}:
      +c2 = (c / 10 : U32)
      ndig.u(p, U32.is_ne(c2, 0), c2, (d + 1 : U32))
    case _ _:
      d

@unsafe def wdig.u(n: Nat, go: Bool, +c: U32, +wp: U32, +s: U32, m: Array<U32>) -> Array<U32>:
  match n go:
    case 1n+p True{}:
      +w = (wp - 1 : U32)
      +c2 = (c / 10 : U32)
      wdig.u(p, U32.is_ne(c2, 0), c2, w, s, m[(s + w : U32)] <- (48 + (c % 10) : U32))
    case _ _:
      m

def sprintf_u(m: Array<U32>, +s: U32, +num: U32) -> Array<U32>:
  +digits = ndig.u(16n, True{}, num, 0)
  m[(s + digits : U32)] <- 0
  wdig.u(16n, True{}, num, digits, s, m)

# arithm.c
# --------

# INTEGER_SIGN: the top bit of the first (most significant) byte
@unsafe def sign(m: Array<U32>, +a: U32) -> Array<U32> & U32:
  sign.k1(m[a])

@unsafe def sign.k1(r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  (m, U32.shrn(x, 7n))

# add_unsigned_integer_without_overflow_reaction: from the last byte, with
# carry; returns the carry out
@unsafe def addu.go(n: Nat, +j: U32, +c: U32, +a: U32, +b: U32, +o: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, c)
    case 1n+p:
      addu.go.k1(j, c, a, b, o, p, m[(a + j : U32)])

@unsafe def addu.go.k1(+j: U32, +c: U32, +a: U32, +b: U32, +o: U32, +p: Nat, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r1
  addu.go.k2(j, c, a, b, o, p, x, m[(b + j : U32)])

@unsafe def addu.go.k2(+j: U32, +c: U32, +a: U32, +b: U32, +o: U32, +p: Nat, +x: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +y) = r2
  +sum = (x + y + c : U32)
  +big = (sum > 255 : U32)
  addu.go(p, (j - 1 : U32), Bool.to_u32(big), a, b, o,
    m[(o + j : U32)] <- Bool.pick(U32, big, (sum - 256 : U32), sum))

def addu(m: Array<U32>, +size: U32, +a: U32, +b: U32, +o: U32) -> Array<U32> & U32:
  addu.go(U32.to_nat(size), (size - 1 : U32), 0, a, b, o, m)

# subtract_unsigned_integer_without_overflow_reaction: returns the borrow
@unsafe def subu.go(n: Nat, +j: U32, +c: U32, +a: U32, +b: U32, +o: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, c)
    case 1n+p:
      subu.go.k1(j, c, a, b, o, p, m[(a + j : U32)])

@unsafe def subu.go.k1(+j: U32, +c: U32, +a: U32, +b: U32, +o: U32, +p: Nat, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r1
  subu.go.k2(j, c, a, b, o, p, x, m[(b + j : U32)])

@unsafe def subu.go.k2(+j: U32, +c: U32, +a: U32, +b: U32, +o: U32, +p: Nat, +x: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +y) = r2
  +sub = (x - y - c : U32)
  +neg = (x < y + c : U32)
  subu.go(p, (j - 1 : U32), Bool.to_u32(neg), a, b, o,
    m[(o + j : U32)] <- Bool.pick(U32, neg, (sub + 256 : U32), sub))

def subu(m: Array<U32>, +size: U32, +a: U32, +b: U32, +o: U32) -> Array<U32> & U32:
  subu.go(U32.to_nat(size), (size - 1 : U32), 0, a, b, o, m)

# make_complementary_code: 0 - operand
@unsafe def compl.go(n: Nat, +j: U32, +c: U32, +a: U32, +o: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      compl.go.k1(j, c, a, o, p, m[(a + j : U32)])

@unsafe def compl.go.k1(+j: U32, +c: U32, +a: U32, +o: U32, +p: Nat, r1: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r1
  +sub = (0 - x - c : U32)
  +nz = U32.is_ne(sub, 0)
  compl.go(p, (j - 1 : U32), Bool.to_u32(nz), a, o,
    m[(o + j : U32)] <- Bool.pick(U32, nz, (sub + 256 : U32), sub))

def compl(m: Array<U32>, +size: U32, +a: U32, +o: U32) -> Array<U32>:
  compl.go(U32.to_nat(size), (size - 1 : U32), 0, a, o, m)

def compl_if(c: Bool, +size: U32, +a: U32, +o: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case True{}:
      compl(m, size, a, o)
    case False{}:
      m

# multiply_unsigned_integer_by_digit_without_overflow_reaction (in place)
@unsafe def muld.go(n: Nat, +j: U32, +c: U32, +dg: U32, +a: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, Bool.to_u32(U32.is_ne(c, 0)))
    case 1n+p:
      muld.go.k1(j, c, dg, a, p, m[(a + j : U32)])

@unsafe def muld.go.k1(+j: U32, +c: U32, +dg: U32, +a: U32, +p: Nat, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r1
  +sum = (x * dg + c : U32)
  +big = (sum > 255 : U32)
  muld.go(p, (j - 1 : U32), Bool.pick(U32, big, (sum / 256 : U32), 0), dg, a,
    m[(a + j : U32)] <- Bool.pick(U32, big, (sum % 256 : U32), sum))

def muld(m: Array<U32>, +size: U32, +a: U32, +dg: U32) -> Array<U32> & U32:
  muld.go(U32.to_nat(size), (size - 1 : U32), 0, dg, a, m)

# add_digit_to_unsigned_integer_without_overflow_reaction (in place)
@unsafe def addd.go(n: Nat, +j: U32, +c: U32, +a: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, Bool.to_u32(U32.is_ne(c, 0)))
    case 1n+p:
      addd.go.k1(j, c, a, p, m[(a + j : U32)])

@unsafe def addd.go.k1(+j: U32, +c: U32, +a: U32, +p: Nat, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r1
  +sum = (x + c : U32)
  +big = (sum > 255 : U32)
  addd.go(p, (j - 1 : U32), Bool.pick(U32, big, (sum / 256 : U32), 0), a,
    m[(a + j : U32)] <- Bool.pick(U32, big, (sum % 256 : U32), sum))

def addd(m: Array<U32>, +size: U32, +a: U32, +dg: U32) -> Array<U32> & U32:
  addd.go(U32.to_nat(size), (size - 1 : U32), dg, a, m)

# a scan of n bytes from a, a step st apart: 1 at the first byte that is not
# v (C: the loops that set the overflow and break), else 0
@unsafe def scan(n: Nat, +a: U32, +st: U32, +v: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, 0)
    case 1n+p:
      scan.k1(a, st, v, p, m[a])

@unsafe def scan.k1(+a: U32, +st: U32, +v: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  scan.at(U32.is_ne(x, v), p, a, st, v, m)

@unsafe def scan.at(ne: Bool, p: Nat, +a: U32, +st: U32, +v: U32, m: Array<U32>) -> Array<U32> & U32:
  match ne:
    case True{}:
      (m, 1)
    case False{}:
      scan(p, (a + st : U32), st, v, m)

# multiply_unsigned_integer_without_overflow_reaction
# the inner loop, op1's digits from the last, into long_result
@unsafe def mulu.inner(n: Nat, +j1: U32, +c: U32, +j2: U32, +a: U32, +b: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, c)
    case 1n+p:
      mulu.inner.k1(j1, c, j2, a, b, p, m[(a + j1 : U32)])

@unsafe def mulu.inner.k1(+j1: U32, +c: U32, +j2: U32, +a: U32, +b: U32, +p: Nat, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r1
  mulu.inner.k2(j1, c, j2, a, b, p, x, m[(b + j2 : U32)])

@unsafe def mulu.inner.k2(+j1: U32, +c: U32, +j2: U32, +a: U32, +b: U32, +p: Nat, +x: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +y) = r2
  +k = (LONG() + j1 + j2 + 1 : U32)
  mulu.inner.k3(j1, c, j2, a, b, p, x, y, k, m[k])

@unsafe def mulu.inner.k3(+j1: U32, +c: U32, +j2: U32, +a: U32, +b: U32, +p: Nat, +x: U32, +y: U32, +k: U32, r3: Array<U32> & U32) -> Array<U32> & U32:
  (m, +l) = r3
  +ps = (x * y + l + c : U32)
  mulu.inner(p, (j1 - 1 : U32), (ps / 256 : U32), j2, a, b, m[k] <- (ps % 256 : U32))

@unsafe def mulu.row(nz: Bool, +j2: U32, +size: U32, +a: U32, +b: U32, m: Array<U32>) -> Array<U32>:
  match nz:
    case True{}:
      mulu.row.k1(j2, mulu.inner(U32.to_nat(size), (size - 1 : U32), 0, j2, a, b, m))
    case False{}:
      m[(LONG() + j2 : U32)] <- 0

@unsafe def mulu.row.k1(+j2: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +c) = r
  m[(LONG() + j2 : U32)] <- c

# the outer loop, op2's digits from the last
@unsafe def mulu.rows(n: Nat, +j2: U32, +size: U32, +a: U32, +b: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      mulu.rows.k1(j2, size, a, b, p, m[(b + j2 : U32)])

@unsafe def mulu.rows.k1(+j2: U32, +size: U32, +a: U32, +b: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32>:
  (m, +y) = r
  mulu.rows(p, (j2 - 1 : U32), size, a, b, mulu.row(U32.is_ne(y, 0), j2, size, a, b, m))

@unsafe def mulu(m: Array<U32>, +size: U32, +a: U32, +b: U32, +o: U32) -> Array<U32> & U32:
  m = memset(m, (LONG() + size : U32), 0, size)
  m = mulu.rows(U32.to_nat(size), (size - 1 : U32), size, a, b, m)
  mulu.k1(size, o, scan(U32.to_nat(size), (LONG() + size - 1 : U32), (0 - 1 : U32), 0, m))

@unsafe def mulu.k1(+size: U32, +o: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +ovf) = r
  (memcpy(m, o, (LONG() + size : U32), size), ovf)

# divide_unsigned_integer_without_overflow_reaction
# the first nonzero digit of the divisor (size if none)
@unsafe def first(n: Nat, +j: U32, +b: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, j)
    case 1n+p:
      first.k1(j, b, p, m[(b + j : U32)])

@unsafe def first.k1(+j: U32, +b: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  first.at(U32.is_ne(x, 0), p, j, b, m)

@unsafe def first.at(nz: Bool, p: Nat, +j: U32, +b: U32, m: Array<U32>) -> Array<U32> & U32:
  match nz:
    case True{}:
      (m, j)
    case False{}:
      first(p, (j + 1 : U32), b, m)

# division by a digit: from the first byte, with remainder
@unsafe def divu.dig(n: Nat, +j: U32, +rem: U32, +dg: U32, +o: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      divu.dig.k1(j, rem, dg, o, p, m[(o + j : U32)])

@unsafe def divu.dig.k1(+j: U32, +rem: U32, +dg: U32, +o: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  +dv = (rem * 256 + x : U32)
  divu.dig(p, (j + 1 : U32), (dv % dg : U32), dg, o, m[(o + j : U32)] <- (dv / dg : U32))

# Knuth's step: while v2 * q > ((u0 * 256 + u1 - q * v1) * 256 + u2): q--
@unsafe def divu.adj(n: Nat, +q: U32, +u0: U32, +u1: U32, +u2: U32, +v1: U32, +v2: U32) -> U32:
  divu.adj.at(n, (v2 * q > ((u0 * 256 + u1 - q * v1) * 256 + u2) : U32), q, u0, u1, u2, v1, v2)

@unsafe def divu.adj.at(n: Nat, gt: Bool, +q: U32, +u0: U32, +u1: U32, +u2: U32, +v1: U32, +v2: U32) -> U32:
  match n gt:
    case 1n+p True{}:
      divu.adj(p, (q - 1 : U32), u0, u1, u2, v1, v2)
    case _ _:
      q

# a negative difference: q - 1, the divisor added back
@unsafe def divu.comp(neg: Bool, +q: U32, +size: U32, +f: U32, +s: U32, m: Array<U32>) -> Array<U32> & U32:
  match neg:
    case True{}:
      m = memcpy(m, (EXT() + 1 : U32), (NRM() + f : U32), (size - f : U32))
      m[EXT()] <- 0
      divu.comp.k1(q, addu(m, (size - f + 1 : U32), (SCL() + s : U32), EXT(), (SCL() + s : U32)))
    case False{}:
      (m, q)

@unsafe def divu.comp.k1(+q: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, c) = r
  (m, (q - 1 : U32))

# a quotient digit for each s from 0 to f
@unsafe def divu.steps(n: Nat, +s: U32, +size: U32, +f: U32, +o: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      divu.steps.k1(s, size, f, o, p, m[(SCL() + s : U32)])

@unsafe def divu.steps.k1(+s: U32, +size: U32, +f: U32, +o: U32, +p: Nat, r1: Array<U32> & U32) -> Array<U32>:
  (m, +u0) = r1
  divu.steps.k2(s, size, f, o, p, u0, m[(SCL() + s + 1 : U32)])

@unsafe def divu.steps.k2(+s: U32, +size: U32, +f: U32, +o: U32, +p: Nat, +u0: U32, r2: Array<U32> & U32) -> Array<U32>:
  (m, +u1) = r2
  divu.steps.k3(s, size, f, o, p, u0, u1, m[(SCL() + s + 2 : U32)])

@unsafe def divu.steps.k3(+s: U32, +size: U32, +f: U32, +o: U32, +p: Nat, +u0: U32, +u1: U32, r3: Array<U32> & U32) -> Array<U32>:
  (m, +u2) = r3
  divu.steps.k4(s, size, f, o, p, u0, u1, u2, m[(NRM() + f : U32)])

@unsafe def divu.steps.k4(+s: U32, +size: U32, +f: U32, +o: U32, +p: Nat, +u0: U32, +u1: U32, +u2: U32, r4: Array<U32> & U32) -> Array<U32>:
  (m, +v1) = r4
  divu.steps.k5(s, size, f, o, p, u0, u1, u2, v1, m[(NRM() + f + 1 : U32)])

@unsafe def divu.steps.k5(+s: U32, +size: U32, +f: U32, +o: U32, +p: Nat, +u0: U32, +u1: U32, +u2: U32, +v1: U32, r5: Array<U32> & U32) -> Array<U32>:
  (m, +v2) = r5
  +q0 = Bool.pick(U32, U32.is_eq(u0, v1), 255, ((u0 * 256 + u1) / v1 : U32))
  +q1 = divu.adj(512n, q0, u0, u1, u2, v1, v2)
  m = memcpy(m, (EXT() + 1 : U32), (NRM() + f : U32), (size - f : U32))
  m[EXT()] <- 0
  divu.steps.k6(s, size, f, o, p, q1, muld(m, (size - f + 1 : U32), EXT(), q1))

@unsafe def divu.steps.k6(+s: U32, +size: U32, +f: U32, +o: U32, +p: Nat, +q1: U32, r6: Array<U32> & U32) -> Array<U32>:
  (m, c6) = r6
  divu.steps.k7(s, size, f, o, p, q1, subu(m, (size - f + 1 : U32), (SCL() + s : U32), EXT(), (SCL() + s : U32)))

@unsafe def divu.steps.k7(+s: U32, +size: U32, +f: U32, +o: U32, +p: Nat, +q1: U32, r7: Array<U32> & U32) -> Array<U32>:
  (m, +bw) = r7
  divu.steps.k8(s, size, f, o, p, divu.comp(U32.is_ne(bw, 0), q1, size, f, s, m))

@unsafe def divu.steps.k8(+s: U32, +size: U32, +f: U32, +o: U32, +p: Nat, r8: Array<U32> & U32) -> Array<U32>:
  (m, +q2) = r8
  divu.steps(p, (s + 1 : U32), size, f, o, m[(o + size - 1 - f + s : U32)] <- U32.and(q2, 255))

# the divisor normalized, then a digit at a time (Knuth's algorithm D)
@unsafe def divu.knuth(m: Array<U32>, +size: U32, +a: U32, +b: U32, +o: U32, +f: U32) -> Array<U32>:
  divu.knuth.k1(size, a, b, o, f, m[(b + f : U32)])

@unsafe def divu.knuth.k1(+size: U32, +a: U32, +b: U32, +o: U32, +f: U32, r1: Array<U32> & U32) -> Array<U32>:
  (m, +bf) = r1
  +scale = (256 / (bf + 1) : U32)
  m = memcpy(m, (SCL() + 1 : U32), a, size)
  m[SCL()] <- 0
  divu.knuth.k2(size, b, o, f, scale, muld(m, (size + 1 : U32), SCL(), scale))

@unsafe def divu.knuth.k2(+size: U32, +b: U32, +o: U32, +f: U32, +scale: U32, r2: Array<U32> & U32) -> Array<U32>:
  (m, c2) = r2
  m = memcpy(m, NRM(), b, size)
  divu.knuth.k3(size, o, f, muld(m, size, NRM(), scale))

@unsafe def divu.knuth.k3(+size: U32, +o: U32, +f: U32, r3: Array<U32> & U32) -> Array<U32>:
  (m, c3) = r3
  m = divu.steps(U32.to_nat((f + 1 : U32)), 0, size, f, o, m)
  memset(m, o, 0, (size - 1 - f : U32))

@unsafe def divu.at(zero: Bool, digit: Bool, +size: U32, +a: U32, +b: U32, +o: U32, +f: U32, m: Array<U32>) -> Array<U32> & U32:
  match zero digit:
    case True{} _:
      (memset(m, o, 0, size), 1)
    case False{} True{}:
      divu.at.k1(size, a, o, m[(b + f : U32)])
    case False{} False{}:
      (divu.knuth(m, size, a, b, o, f), 0)

@unsafe def divu.at.k1(+size: U32, +a: U32, +o: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +dg) = r
  m = memcpy(m, o, a, size)
  (divu.dig(U32.to_nat(size), 0, 0, dg, o, m), 0)

@unsafe def divu(m: Array<U32>, +size: U32, +a: U32, +b: U32, +o: U32) -> Array<U32> & U32:
  divu.k1(size, a, b, o, first(U32.to_nat(size), 0, b, m))

@unsafe def divu.k1(+size: U32, +a: U32, +b: U32, +o: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +f) = r
  divu.at(U32.is_eq(f, size), U32.is_eq(f, (size - 1 : U32)), size, a, b, o, f, m)

# The package's functions; each returns the overflow bit it sets
# (ammunition_overflow_bit). add_unsigned_integer, subtract_unsigned_integer,
# multiply_unsigned_integer and divide_unsigned_integer are the functions
# above (their overflow reactions do nothing).

@unsafe def add_integer(m: Array<U32>, +size: U32, +a: U32, +b: U32, +o: U32) -> Array<U32> & U32:
  add_integer.k1(size, a, b, o, sign(m, a))

@unsafe def add_integer.k1(+size: U32, +a: U32, +b: U32, +o: U32, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +sa) = r1
  add_integer.k2(size, a, b, o, sa, sign(m, b))

@unsafe def add_integer.k2(+size: U32, +a: U32, +b: U32, +o: U32, +sa: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +sb) = r2
  add_integer.k3(o, sa, sb, addu(m, size, a, b, o))

@unsafe def add_integer.k3(+o: U32, +sa: U32, +sb: U32, r3: Array<U32> & U32) -> Array<U32> & U32:
  (m, c) = r3
  add_integer.k4(sa, sb, sign(m, o))

@unsafe def add_integer.k4(+sa: U32, +sb: U32, r4: Array<U32> & U32) -> Array<U32> & U32:
  (m, +so) = r4
  (m, Bool.to_u32(U32.is_eq(sa, sb) && U32.is_ne(sa, so)))

@unsafe def subtract_integer(m: Array<U32>, +size: U32, +a: U32, +b: U32, +o: U32) -> Array<U32> & U32:
  subtract_integer.k1(size, a, b, o, sign(m, a))

@unsafe def subtract_integer.k1(+size: U32, +a: U32, +b: U32, +o: U32, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +sa) = r1
  subtract_integer.k2(size, a, b, o, sa, sign(m, b))

@unsafe def subtract_integer.k2(+size: U32, +a: U32, +b: U32, +o: U32, +sa: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +sb) = r2
  subtract_integer.k3(o, sa, sb, subu(m, size, a, b, o))

@unsafe def subtract_integer.k3(+o: U32, +sa: U32, +sb: U32, r3: Array<U32> & U32) -> Array<U32> & U32:
  (m, c) = r3
  subtract_integer.k4(sa, sb, sign(m, o))

@unsafe def subtract_integer.k4(+sa: U32, +sb: U32, r4: Array<U32> & U32) -> Array<U32> & U32:
  (m, +so) = r4
  (m, Bool.to_u32(U32.is_ne(sa, sb) && U32.is_ne(sa, so)))

# the overflow of a signed multiply or divide done on the absolute values
def signed_ov(+ov: U32, +us: U32, neg: Bool, +rs: U32) -> U32:
  Bool.to_u32(U32.is_ne(ov, 0) || (U32.is_ne(us, 0) && (Bool.not(neg) || U32.is_ne(rs, us))))

@unsafe def multiply_integer(m: Array<U32>, +size: U32, +a: U32, +b: U32, +o: U32) -> Array<U32> & U32:
  multiply_integer.k1(size, a, b, o, sign(m, a))

@unsafe def multiply_integer.k1(+size: U32, +a: U32, +b: U32, +o: U32, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +sa) = r1
  multiply_integer.k2(size, a, b, o, sa, sign(m, b))

@unsafe def multiply_integer.k2(+size: U32, +a: U32, +b: U32, +o: U32, +sa: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +sb) = r2
  +neg = U32.is_ne(sa, sb)
  m = compl_if(U32.is_ne(sa, 0), size, a, MC1(), m)
  m = compl_if(U32.is_ne(sb, 0), size, b, MC2(), m)
  multiply_integer.k3(size, o, neg, mulu(m, size, Bool.pick(U32, U32.is_ne(sa, 0), MC1(), a), Bool.pick(U32, U32.is_ne(sb, 0), MC2(), b), o))

@unsafe def multiply_integer.k3(+size: U32, +o: U32, +neg: Bool, r3: Array<U32> & U32) -> Array<U32> & U32:
  (m, +ov) = r3
  multiply_integer.k4(size, o, neg, ov, sign(m, o))

@unsafe def multiply_integer.k4(+size: U32, +o: U32, +neg: Bool, +ov: U32, r4: Array<U32> & U32) -> Array<U32> & U32:
  (m, +us) = r4
  m = compl_if(neg, size, o, o, m)
  multiply_integer.k5(neg, ov, us, sign(m, o))

@unsafe def multiply_integer.k5(+neg: Bool, +ov: U32, +us: U32, r5: Array<U32> & U32) -> Array<U32> & U32:
  (m, +rs) = r5
  (m, signed_ov(ov, us, neg, rs))

@unsafe def divide_integer(m: Array<U32>, +size: U32, +a: U32, +b: U32, +o: U32) -> Array<U32> & U32:
  divide_integer.k1(size, a, b, o, sign(m, a))

@unsafe def divide_integer.k1(+size: U32, +a: U32, +b: U32, +o: U32, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +sa) = r1
  divide_integer.k2(size, a, b, o, sa, sign(m, b))

@unsafe def divide_integer.k2(+size: U32, +a: U32, +b: U32, +o: U32, +sa: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +sb) = r2
  +neg = U32.is_ne(sa, sb)
  m = compl_if(U32.is_ne(sa, 0), size, a, DC1(), m)
  m = compl_if(U32.is_ne(sb, 0), size, b, DC2(), m)
  divide_integer.k3(size, o, neg, divu(m, size, Bool.pick(U32, U32.is_ne(sa, 0), DC1(), a), Bool.pick(U32, U32.is_ne(sb, 0), DC2(), b), o))

@unsafe def divide_integer.k3(+size: U32, +o: U32, +neg: Bool, r3: Array<U32> & U32) -> Array<U32> & U32:
  (m, +ov) = r3
  divide_integer.k4(size, o, neg, ov, sign(m, o))

@unsafe def divide_integer.k4(+size: U32, +o: U32, +neg: Bool, +ov: U32, r4: Array<U32> & U32) -> Array<U32> & U32:
  (m, +us) = r4
  m = compl_if(neg, size, o, o, m)
  divide_integer.k5(neg, ov, us, sign(m, o))

@unsafe def divide_integer.k5(+neg: Bool, +ov: U32, +us: U32, r5: Array<U32> & U32) -> Array<U32> & U32:
  (m, +rs) = r5
  (m, signed_ov(ov, us, neg, rs))

@unsafe def remainder.at(z: Bool, +size: U32, +a: U32, +b: U32, +o: U32, m: Array<U32>) -> Array<U32> & U32:
  match z:
    case True{}:
      (memset(m, o, 0, size), 1)
    case False{}:
      remainder.at.k1(size, a, o, mulu(m, size, TMP(), b, TMP()))

@unsafe def remainder.at.k1(+size: U32, +a: U32, +o: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, ov) = r
  subu(m, size, a, TMP(), o)

# unsigned_integer_remainder: op1 - (op1 / op2) * op2
@unsafe def remainder(m: Array<U32>, +size: U32, +a: U32, +b: U32, +o: U32) -> Array<U32> & U32:
  remainder.k1(size, a, b, o, divu(m, size, a, b, TMP()))

@unsafe def remainder.k1(+size: U32, +a: U32, +b: U32, +o: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +ov) = r
  remainder.at(U32.is_ne(ov, 0), size, a, b, o, m)

# Shifts
# the right shifts' loop, from the first byte: byte = carry | byte >> bi
@unsafe def shr.loop(n: Nat, +a: U32, +bi: U32, +c: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, c)
    case 1n+p:
      shr.loop.k1(a, bi, c, p, m[a])

@unsafe def shr.loop.k1(+a: U32, +bi: U32, +c: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  shr.loop(p, (a + 1 : U32), bi, U32.and(shl(x, (8 - bi : U32)), 255),
    m[a] <- U32.or(c, shr(x, bi)))

# the left shifts' loop, from the last byte: byte = carry | byte << bi
@unsafe def shl.loop(n: Nat, +a: U32, +bi: U32, +c: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, c)
    case 1n+p:
      shl.loop.k1(a, bi, c, p, m[a])

@unsafe def shl.loop.k1(+a: U32, +bi: U32, +c: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  shl.loop(p, (a - 1 : U32), bi, shr(x, (8 - bi : U32)),
    m[a] <- U32.and(U32.or(c, shl(x, bi)), 255))

# unsigned_integer_shift_right (bits >= 0); fill 0
@unsafe def ushr.bits(z: Bool, +size: U32, +bs: U32, +bi: U32, +o: U32, +ov: U32, m: Array<U32>) -> Array<U32> & U32:
  match z:
    case True{}:
      (m, ov)
    case False{}:
      ushr.bits.k1(ov, shr.loop(U32.to_nat((size - bs : U32)), (o + bs : U32), bi, 0, m))

@unsafe def ushr.bits.k1(+ov: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = r
  (m, orb(ov, U32.is_ne(c, 0)))

@unsafe def ushr.body(big: Bool, +size: U32, +op: U32, +bs: U32, +bi: U32, +o: U32, +ov: U32, m: Array<U32>) -> Array<U32> & U32:
  match big:
    case True{}:
      (memset(m, o, 0, size), ov)
    case False{}:
      m = memmove(m, (o + bs : U32), op, (size - bs : U32))
      m = memset(m, o, 0, bs)
      ushr.bits(U32.is_eq(bi, 0), size, bs, bi, o, ov, m)

@unsafe def ushr.at(neg: Bool, +size: U32, +op: U32, +bits: U32, +o: U32, m: Array<U32>) -> Array<U32> & U32:
  match neg:
    case True{}:
      ushl(m, size, op, (0 - bits : U32), o)
    case False{}:
      +bs = (bits / 8 : U32)
      +bi = (bits % 8 : U32)
      +big = (bs >= size : U32)
      +st = Bool.pick(U32, big, 0, (size - bs : U32))
      ushr.at.k1(size, op, o, bs, bi, big, scan(U32.to_nat((size - st : U32)), (op + st : U32), 1, 0, m))

@unsafe def ushr.at.k1(+size: U32, +op: U32, +o: U32, +bs: U32, +bi: U32, +big: Bool, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +ov) = r
  ushr.body(big, size, op, bs, bi, o, ov, m)

@unsafe def ushr(m: Array<U32>, +size: U32, +op: U32, +bits: U32, +o: U32) -> Array<U32> & U32:
  ushr.at(I32.is_neg(bits), size, op, bits, o, m)

# integer_shift_right (bits >= 0); fill with the sign
@unsafe def ishr.bits(z: Bool, +size: U32, +bs: U32, +bi: U32, +fill: U32, +o: U32, +ov: U32, m: Array<U32>) -> Array<U32> & U32:
  match z:
    case True{}:
      (m, ov)
    case False{}:
      ishr.bits.k1(ov, shr.loop(U32.to_nat((size - bs : U32)), (o + bs : U32), bi,
        U32.and(shl(fill, (8 - bi : U32)), 255), m))

@unsafe def ishr.bits.k1(+ov: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = r
  (m, orb(ov, U32.is_ne(c, 0)))

@unsafe def ishr.body(big: Bool, +size: U32, +op: U32, +bs: U32, +bi: U32, +fill: U32, +o: U32, +ov: U32, m: Array<U32>) -> Array<U32> & U32:
  match big:
    case True{}:
      (memset(m, o, fill, size), ov)
    case False{}:
      m = memmove(m, (o + bs : U32), op, (size - bs : U32))
      m = memset(m, o, fill, bs)
      ishr.bits(U32.is_eq(bi, 0), size, bs, bi, fill, o, ov, m)

@unsafe def ishr.at(neg: Bool, +size: U32, +op: U32, +bits: U32, +o: U32, m: Array<U32>) -> Array<U32> & U32:
  match neg:
    case True{}:
      ishl(m, size, op, (0 - bits : U32), o)
    case False{}:
      ishr.at.k1(size, op, bits, o, sign(m, op))

@unsafe def ishr.at.k1(+size: U32, +op: U32, +bits: U32, +o: U32, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +sg) = r1
  +bs = (bits / 8 : U32)
  +bi = (bits % 8 : U32)
  +big = (bs >= size : U32)
  +st = Bool.pick(U32, big, 0, (size - bs : U32))
  ishr.at.k2(size, op, o, sg, bs, bi, big, scan(U32.to_nat((size - st : U32)), (op + st : U32), 1, 0, m))

@unsafe def ishr.at.k2(+size: U32, +op: U32, +o: U32, +sg: U32, +bs: U32, +bi: U32, +big: Bool, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +ov) = r
  ishr.body(big, size, op, bs, bi, Bool.pick(U32, U32.is_ne(sg, 0), 255, 0), o, ov, m)

@unsafe def ishr(m: Array<U32>, +size: U32, +op: U32, +bits: U32, +o: U32) -> Array<U32> & U32:
  ishr.at(I32.is_neg(bits), size, op, bits, o, m)

# unsigned_integer_shift_left (bits >= 0)
@unsafe def ushl.bits(z: Bool, +size: U32, +bs: U32, +bi: U32, +o: U32, +ov: U32, m: Array<U32>) -> Array<U32> & U32:
  match z:
    case True{}:
      (m, ov)
    case False{}:
      ushl.bits.k1(ov, shl.loop(U32.to_nat((size - bs : U32)), (o + size - bs - 1 : U32), bi, 0, m))

@unsafe def ushl.bits.k1(+ov: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = r
  (m, orb(ov, U32.is_ne(c, 0)))

@unsafe def ushl.body(big: Bool, +size: U32, +op: U32, +bs: U32, +bi: U32, +o: U32, +ov: U32, m: Array<U32>) -> Array<U32> & U32:
  match big:
    case True{}:
      (memset(m, o, 0, size), ov)
    case False{}:
      m = memmove(m, o, (op + bs : U32), (size - bs : U32))
      m = memset(m, (o + size - bs : U32), 0, bs)
      ushl.bits(U32.is_eq(bi, 0), size, bs, bi, o, ov, m)

@unsafe def ushl.at(neg: Bool, +size: U32, +op: U32, +bits: U32, +o: U32, m: Array<U32>) -> Array<U32> & U32:
  match neg:
    case True{}:
      ushr(m, size, op, (0 - bits : U32), o)
    case False{}:
      +bs = (bits / 8 : U32)
      +bi = (bits % 8 : U32)
      ushl.at.k1(size, op, o, bs, bi, scan(U32.to_nat(U32.min(bs, size)), op, 1, 0, m))

@unsafe def ushl.at.k1(+size: U32, +op: U32, +o: U32, +bs: U32, +bi: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +ov) = r
  ushl.body((bs >= size : U32), size, op, bs, bi, o, ov, m)

@unsafe def ushl(m: Array<U32>, +size: U32, +op: U32, +bits: U32, +o: U32) -> Array<U32> & U32:
  ushl.at(I32.is_neg(bits), size, op, bits, o, m)

# integer_shift_left (bits >= 0): a result whose sign is not the operand's
# overflows too, except when bi is 0 and bs < size (the C returns early)
@unsafe def ishl.sign(+sg: U32, +o: U32, +ov: U32, m: Array<U32>) -> Array<U32> & U32:
  ishl.sign.k1(sg, ov, sign(m, o))

@unsafe def ishl.sign.k1(+sg: U32, +ov: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +rs) = r
  (m, orb(ov, U32.is_ne(sg, rs)))

@unsafe def ishl.bits(z: Bool, +size: U32, +bs: U32, +bi: U32, +sg: U32, +fill: U32, +o: U32, +ov: U32, m: Array<U32>) -> Array<U32> & U32:
  match z:
    case True{}:
      (m, ov)
    case False{}:
      ishl.bits.k1(bi, sg, fill, o, ov, shl.loop(U32.to_nat((size - bs : U32)), (o + size - bs - 1 : U32), bi, 0, m))

@unsafe def ishl.bits.k1(+bi: U32, +sg: U32, +fill: U32, +o: U32, +ov: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = r
  ishl.sign(sg, o, orb(ov, U32.is_ne(c, shr(fill, (8 - bi : U32)))), m)

@unsafe def ishl.body(big: Bool, +size: U32, +op: U32, +bs: U32, +bi: U32, +sg: U32, +fill: U32, +o: U32, +ov: U32, m: Array<U32>) -> Array<U32> & U32:
  match big:
    case True{}:
      ishl.sign(sg, o, ov, memset(m, o, 0, size))
    case False{}:
      m = memmove(m, o, (op + bs : U32), (size - bs : U32))
      m = memset(m, (o + size - bs : U32), 0, bs)
      ishl.bits(U32.is_eq(bi, 0), size, bs, bi, sg, fill, o, ov, m)

@unsafe def ishl.at(neg: Bool, +size: U32, +op: U32, +bits: U32, +o: U32, m: Array<U32>) -> Array<U32> & U32:
  match neg:
    case True{}:
      ishr(m, size, op, (0 - bits : U32), o)
    case False{}:
      ishl.at.k1(size, op, bits, o, sign(m, op))

@unsafe def ishl.at.k1(+size: U32, +op: U32, +bits: U32, +o: U32, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +sg) = r1
  +fill = Bool.pick(U32, U32.is_ne(sg, 0), 255, 0)
  +bs = (bits / 8 : U32)
  +bi = (bits % 8 : U32)
  ishl.at.k2(size, op, o, sg, fill, bs, bi, scan(U32.to_nat(U32.min(bs, size)), op, 1, fill, m))

@unsafe def ishl.at.k2(+size: U32, +op: U32, +o: U32, +sg: U32, +fill: U32, +bs: U32, +bi: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +ov) = r
  ishl.body((bs >= size : U32), size, op, bs, bi, sg, fill, o, ov, m)

@unsafe def ishl(m: Array<U32>, +size: U32, +op: U32, +bits: U32, +o: U32) -> Array<U32> & U32:
  ishl.at(I32.is_neg(bits), size, op, bits, o, m)

# Bitwise operations (integer_or, integer_and, integer_not; the unsigned
# ones call these)
@unsafe def bor.go(n: Nat, +a: U32, +b: U32, +o: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      bor.go.k1(a, b, o, p, m[a])

@unsafe def bor.go.k1(+a: U32, +b: U32, +o: U32, +p: Nat, r1: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r1
  bor.go.k2(a, b, o, p, x, m[b])

@unsafe def bor.go.k2(+a: U32, +b: U32, +o: U32, +p: Nat, +x: U32, r2: Array<U32> & U32) -> Array<U32>:
  (m, +y) = r2
  bor.go(p, (a + 1 : U32), (b + 1 : U32), (o + 1 : U32), m[o] <- U32.or(x, y))

@unsafe def band.go(n: Nat, +a: U32, +b: U32, +o: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      band.go.k1(a, b, o, p, m[a])

@unsafe def band.go.k1(+a: U32, +b: U32, +o: U32, +p: Nat, r1: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r1
  band.go.k2(a, b, o, p, x, m[b])

@unsafe def band.go.k2(+a: U32, +b: U32, +o: U32, +p: Nat, +x: U32, r2: Array<U32> & U32) -> Array<U32>:
  (m, +y) = r2
  band.go(p, (a + 1 : U32), (b + 1 : U32), (o + 1 : U32), m[o] <- U32.and(x, y))

@unsafe def bnot.go(n: Nat, +a: U32, +o: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      bnot.go.k1(a, o, p, m[a])

@unsafe def bnot.go.k1(+a: U32, +o: U32, +p: Nat, r1: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r1
  bnot.go(p, (a + 1 : U32), (o + 1 : U32), m[o] <- U32.xor(x, 255))

def integer_or(m: Array<U32>, +size: U32, +a: U32, +b: U32, +o: U32) -> Array<U32>:
  bor.go(U32.to_nat(size), a, b, o, m)

def unsigned_integer_or(m: Array<U32>, +size: U32, +a: U32, +b: U32, +o: U32) -> Array<U32>:
  integer_or(m, size, a, b, o)

def integer_and(m: Array<U32>, +size: U32, +a: U32, +b: U32, +o: U32) -> Array<U32>:
  band.go(U32.to_nat(size), a, b, o, m)

def unsigned_integer_and(m: Array<U32>, +size: U32, +a: U32, +b: U32, +o: U32) -> Array<U32>:
  integer_and(m, size, a, b, o)

def integer_not(m: Array<U32>, +size: U32, +a: U32, +o: U32) -> Array<U32>:
  bnot.go(U32.to_nat(size), a, o, m)

def unsigned_integer_not(m: Array<U32>, +size: U32, +a: U32, +o: U32) -> Array<U32>:
  integer_not(m, size, a, o)

# Comparisons
# bytes_comparison: 1, -1 or 0 at the first unequal byte
@unsafe def bytes_cmp.go(n: Nat, +a: U32, +b: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, 0)
    case 1n+p:
      bytes_cmp.go.k1(a, b, p, m[a])

@unsafe def bytes_cmp.go.k1(+a: U32, +b: U32, +p: Nat, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r1
  bytes_cmp.go.k2(a, b, p, x, m[b])

@unsafe def bytes_cmp.go.k2(+a: U32, +b: U32, +p: Nat, +x: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +y) = r2
  bytes_cmp.at(U32.is_eq(x, y), p, a, b, Bool.pick(U32, (x > y : U32), 1, (0 - 1 : U32)), m)

@unsafe def bytes_cmp.at(eq: Bool, p: Nat, +a: U32, +b: U32, +c: U32, m: Array<U32>) -> Array<U32> & U32:
  match eq:
    case True{}:
      bytes_cmp.go(p, (a + 1 : U32), (b + 1 : U32), m)
    case False{}:
      (m, c)

def bytes_cmp(m: Array<U32>, +a: U32, +b: U32, +size: U32) -> Array<U32> & U32:
  bytes_cmp.go(U32.to_nat(size), a, b, m)

# the comparisons' relations on bytes_comparison's result
type Rel is Data:
  Eq{}
  Ne{}
  Gt{}
  Lt{}
  Ge{}
  Le{}

def rel(r: Rel, +c: U32) -> Bool:
  match r:
    case Eq{}:
      U32.is_eq(c, 0)
    case Ne{}:
      U32.is_ne(c, 0)
    case Gt{}:
      I32.is_gt(c, 0)
    case Lt{}:
      I32.is_lt(c, 0)
    case Ge{}:
      I32.is_ge(c, 0)
    case Le{}:
      I32.is_le(c, 0)

# eq_ and ne_ (unsigned_)integer: memcmp
@unsafe def eq_ne(r: Rel, m: Array<U32>, +size: U32, +a: U32, +b: U32) -> Array<U32> & U32:
  eq_ne.k1(r, memcmp(m, a, b, size))

@unsafe def eq_ne.k1(+r: Rel, x: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = x
  (m, Bool.to_u32(rel(r, c)))

# gt_, lt_, ge_, le_unsigned_integer
@unsafe def ucmp(r: Rel, m: Array<U32>, +size: U32, +a: U32, +b: U32) -> Array<U32> & U32:
  ucmp.k1(r, bytes_cmp(m, a, b, size))

@unsafe def ucmp.k1(+r: Rel, x: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = x
  (m, Bool.to_u32(rel(r, c)))

# gt_, lt_, ge_, le_integer: by the signs, then bytes_comparison when they
# are equal (a nonnegative and b negative: tf; the other way: 1 - tf)
def icmp.at(pa: Bool, pb: Bool, r: Rel, +tf: U32, m: Array<U32>, +size: U32, +a: U32, +b: U32) -> Array<U32> & U32:
  match pa pb:
    case True{} True{}:
      ucmp(r, m, size, a, b)
    case True{} False{}:
      (m, tf)
    case False{} True{}:
      (m, (1 - tf : U32))
    case False{} False{}:
      ucmp(r, m, size, a, b)

@unsafe def icmp(r: Rel, +tf: U32, m: Array<U32>, +size: U32, +a: U32, +b: U32) -> Array<U32> & U32:
  icmp.k1(r, tf, size, a, b, sign(m, a))

@unsafe def icmp.k1(+r: Rel, +tf: U32, +size: U32, +a: U32, +b: U32, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +sa) = r1
  icmp.k2(r, tf, size, a, b, sa, sign(m, b))

@unsafe def icmp.k2(+r: Rel, +tf: U32, +size: U32, +a: U32, +b: U32, +sa: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +sb) = r2
  icmp.at(U32.is_eq(sa, 0), U32.is_eq(sb, 0), r, tf, m, size, a, b)

# Changing sizes
@unsafe def chg_u.at(le: Bool, +osz: U32, +op: U32, +rsz: U32, +o: U32, m: Array<U32>) -> Array<U32> & U32:
  match le:
    case True{}:
      m = memmove(m, (o + rsz - osz : U32), op, osz)
      (memset(m, o, 0, (rsz - osz : U32)), 0)
    case False{}:
      chg_u.at.k1(osz, op, rsz, o, scan(U32.to_nat((osz - rsz : U32)), op, 1, 0, m))

@unsafe def chg_u.at.k1(+osz: U32, +op: U32, +rsz: U32, +o: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +ov) = r
  (memmove(m, o, (op + osz - rsz : U32), rsz), ov)

# change_unsigned_integer_size
def change_unsigned_integer_size(m: Array<U32>, +osz: U32, +op: U32, +rsz: U32, +o: U32) -> Array<U32> & U32:
  chg_u.at((osz <= rsz : U32), osz, op, rsz, o, m)

@unsafe def chg_i.at(le: Bool, +osz: U32, +op: U32, +rsz: U32, +o: U32, +sg: U32, m: Array<U32>) -> Array<U32> & U32:
  match le:
    case True{}:
      m = memmove(m, (o + rsz - osz : U32), op, osz)
      (memset(m, o, Bool.pick(U32, U32.is_ne(sg, 0), 255, 0), (rsz - osz : U32)), 0)
    case False{}:
      chg_i.at.k1(osz, op, rsz, o, sg, scan(U32.to_nat((osz - rsz : U32)), op, 1, Bool.pick(U32, U32.is_ne(sg, 0), 255, 0), m))

@unsafe def chg_i.at.k1(+osz: U32, +op: U32, +rsz: U32, +o: U32, +sg: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +ov) = r
  m = memmove(m, o, (op + osz - rsz : U32), rsz)
  chg_i.at.k2(sg, ov, sign(m, o))

@unsafe def chg_i.at.k2(+sg: U32, +ov: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +rs) = r2
  (m, orb(ov, U32.is_ne(sg, rs)))

# change_integer_size
@unsafe def change_integer_size(m: Array<U32>, +osz: U32, +op: U32, +rsz: U32, +o: U32) -> Array<U32> & U32:
  change_integer_size.k1(osz, op, rsz, o, sign(m, op))

@unsafe def change_integer_size.k1(+osz: U32, +op: U32, +rsz: U32, +o: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +sg) = r
  chg_i.at((osz <= rsz : U32), osz, op, rsz, o, sg, m)

# Numbers to decimal strings
# (unsigned_)integer_to_based_string's division of operand_copy by base,
# from the first byte: the memory, the remainder and whether a quotient
# digit is not 0
type Dv is Type:
  Dv{m: Array<U32>, rem: U32, nz: U32}

@unsafe def utos.div(n: Nat, +j: U32, +rem: U32, +nz: U32, +base: U32, m: Array<U32>) -> Dv:
  match n:
    case 0n:
      Dv{m, rem, nz}
    case 1n+p:
      utos.div.k1(j, rem, nz, base, p, m[(OC() + j : U32)])

@unsafe def utos.div.k1(+j: U32, +rem: U32, +nz: U32, +base: U32, +p: Nat, r: Array<U32> & U32) -> Dv:
  (m, +x) = r
  +dv = (rem * 256 + x : U32)
  +q = (dv / base : U32)
  utos.div(p, (j + 1 : U32), (dv % base : U32), orb(nz, U32.is_ne(q, 0)), base,
    m[(OC() + j : U32)] <- q)

# do { divide; result[length++] = the remainder's digit } while nonzero
@unsafe def utos.digits(n: Nat, +len: U32, +size: U32, +base: U32, +o: U32, m: Array<U32>) -> Array<U32> & U32:
  utos.digits.k1(n, len, size, base, o, utos.div(U32.to_nat(size), 0, 0, 0, base, m))

@unsafe def utos.digits.k1(+n: Nat, +len: U32, +size: U32, +base: U32, +o: U32, r: Dv) -> Array<U32> & U32:
  Dv{m, +rem, +nz} = r
  +ch = Bool.pick(U32, (rem < 10 : U32), (48 + rem : U32), (97 + rem - 10 : U32))
  utos.more(n, U32.is_ne(nz, 0), (len + 1 : U32), size, base, o, m[(o + len : U32)] <- ch)

@unsafe def utos.more(n: Nat, go: Bool, +len: U32, +size: U32, +base: U32, +o: U32, m: Array<U32>) -> Array<U32> & U32:
  match n go:
    case 1n+p True{}:
      utos.digits(p, len, size, base, o, m)
    case _ _:
      (m, len)

# the digits reversed: swap result[i] and result[length - i - 1]
@unsafe def utos.rev(n: Nat, +i: U32, +len: U32, +o: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      +j = (o + len - i - 1 : U32)
      utos.rev.k1(i, len, o, p, j, m[(o + i : U32)])

@unsafe def utos.rev.k1(+i: U32, +len: U32, +o: U32, +p: Nat, +j: U32, r1: Array<U32> & U32) -> Array<U32>:
  (m, +t) = r1
  utos.rev.k2(i, len, o, p, j, t, m[j])

@unsafe def utos.rev.k2(+i: U32, +len: U32, +o: U32, +p: Nat, +j: U32, +t: U32, r2: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r2
  m[(o + i : U32)] <- x
  utos.rev(p, (i + 1 : U32), len, o, m[j] <- t)

# unsigned_integer_to_based_string
@unsafe def utos(m: Array<U32>, +size: U32, +op: U32, +base: U32, +o: U32) -> Array<U32>:
  m = memcpy(m, OC(), op, size)
  utos.k1(o, utos.digits(64n, 0, size, base, o, m))

@unsafe def utos.k1(+o: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +len) = r
  m[(o + len : U32)] <- 0
  utos.rev(U32.to_nat((len / 2 : U32)), 0, len, o, m)

@unsafe def itos.at(pos: Bool, +size: U32, +op: U32, +base: U32, +o: U32, m: Array<U32>) -> Array<U32>:
  match pos:
    case True{}:
      utos(m, size, op, base, o)
    case False{}:
      m = memcpy(m, OC2(), op, size)
      m = compl(m, size, OC2(), OC2())
      m[o] <- 45
      utos(m, size, OC2(), base, (o + 1 : U32))

# integer_to_based_string
@unsafe def itos(m: Array<U32>, +size: U32, +op: U32, +base: U32, +o: U32) -> Array<U32>:
  itos.k1(size, op, base, o, sign(m, op))

@unsafe def itos.k1(+size: U32, +op: U32, +base: U32, +o: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +sg) = r
  itos.at(U32.is_eq(sg, 0), size, op, base, o, m)

@unsafe def unsigned_integer_to_string(m: Array<U32>, +size: U32, +op: U32, +o: U32) -> Array<U32>:
  utos(m, size, op, 10, o)

@unsafe def integer_to_string(m: Array<U32>, +size: U32, +op: U32, +o: U32) -> Array<U32>:
  itos(m, size, op, 10, o)

# Decimal strings to numbers
# overflow || f(): f only when there is no overflow yet
@unsafe def s2u.mul(done: Bool, +size: U32, +o: U32, m: Array<U32>) -> Array<U32> & U32:
  match done:
    case True{}:
      (m, 1)
    case False{}:
      muld(m, size, o, 10)

@unsafe def s2u.add(done: Bool, +size: U32, +o: U32, +dg: U32, m: Array<U32>) -> Array<U32> & U32:
  match done:
    case True{}:
      (m, 1)
    case False{}:
      addd(m, size, o, dg)

# string_to_unsigned_integer_without_overflow_reaction's loop over digits
@unsafe def s2u.go(n: Nat, +ovf: U32, +size: U32, +p: U32, +o: U32, m: Array<U32>) -> Array<U32> & U32:
  s2u.go.k1(n, ovf, size, p, o, m[p])

@unsafe def s2u.go.k1(+n: Nat, +ovf: U32, +size: U32, +p: U32, +o: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = r
  s2u.at(n, isdigit(c), ovf, size, p, o, c, m)

@unsafe def s2u.at(n: Nat, dig: Bool, +ovf: U32, +size: U32, +p: U32, +o: U32, +c: U32, m: Array<U32>) -> Array<U32> & U32:
  match n dig:
    case 1n+q True{}:
      s2u.at.k1(size, p, o, c, q, s2u.mul(U32.is_ne(ovf, 0), size, o, m))
    case _ _:
      (m, ovf)

@unsafe def s2u.at.k1(+size: U32, +p: U32, +o: U32, +c: U32, +q: Nat, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +o1) = r1
  s2u.at.k2(size, p, o, q, s2u.add(U32.is_ne(o1, 0), size, o, (c - 48 : U32), m))

@unsafe def s2u.at.k2(+size: U32, +p: U32, +o: U32, +q: Nat, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +o2) = r2
  s2u.go(q, o2, size, (p + 1 : U32), o, m)

@unsafe def s2u(m: Array<U32>, +size: U32, +p: U32, +o: U32) -> Array<U32> & U32:
  m = memset(m, o, 0, size)
  s2u.go(32n, 0, size, p, o, m)

# the white space skipped: the first other byte's address
@unsafe def skip(n: Nat, +p: U32, m: Array<U32>) -> Array<U32> & U32:
  skip.k1(n, p, m[p])

@unsafe def skip.k1(+n: Nat, +p: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = r
  skip.at(n, isspace(c), p, m)

@unsafe def skip.at(n: Nat, sp: Bool, +p: U32, m: Array<U32>) -> Array<U32> & U32:
  match n sp:
    case 1n+q True{}:
      skip(q, (p + 1 : U32), m)
    case _ _:
      (m, p)

@unsafe def unsigned_integer_from_string(m: Array<U32>, +size: U32, +p: U32, +o: U32) -> Array<U32> & U32:
  unsigned_integer_from_string.k1(size, o, skip(32n, p, m))

@unsafe def unsigned_integer_from_string.k1(+size: U32, +o: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +p1) = r
  s2u(m, size, p1, o)

@unsafe def integer_from_string(m: Array<U32>, +size: U32, +p: U32, +o: U32) -> Array<U32> & U32:
  integer_from_string.k1(size, o, skip(32n, p, m))

@unsafe def integer_from_string.k1(+size: U32, +o: U32, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +p1) = r1
  integer_from_string.k2(size, o, p1, m[p1])

@unsafe def integer_from_string.k2(+size: U32, +o: U32, +p1: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = r2
  +plus = U32.is_eq(c, 43)
  +minus = U32.is_eq(c, 45)
  +neg = Bool.not(plus) && minus
  integer_from_string.k3(size, o, neg, s2u(m, size, Bool.pick(U32, plus || minus, (p1 + 1 : U32), p1), o))

@unsafe def integer_from_string.k3(+size: U32, +o: U32, +neg: Bool, r3: Array<U32> & U32) -> Array<U32> & U32:
  (m, +ov) = r3
  integer_from_string.k4(size, o, neg, ov, sign(m, o))

@unsafe def integer_from_string.k4(+size: U32, +o: U32, +neg: Bool, +ov: U32, r4: Array<U32> & U32) -> Array<U32> & U32:
  (m, +us) = r4
  m = compl_if(neg, size, o, o, m)
  integer_from_string.k5(neg, ov, us, sign(m, o))

@unsafe def integer_from_string.k5(+neg: Bool, +ov: U32, +us: U32, r5: Array<U32> & U32) -> Array<U32> & U32:
  (m, +rs) = r5
  (m, signed_ov(ov, us, neg, rs))

# bits.c and bits.h
# -----------------
# Bits are numbered from the most significant bit of the start byte. The
# bit displacements and lengths are C ints (two's complement); a length
# may go negative after a subtraction, so they are compared as signed.

def I32.is_le0(+a: U32) -> Bool:
  I32.is_le(a, 0)

# a byte read only when c holds (C: c ? p[..] : 0)
def rd_if(c: Bool, +a: U32, m: Array<U32>) -> Array<U32> & U32:
  match c:
    case True{}:
      m[a]
    case False{}:
      (m, 0)

# BIT(start_byte, i)
@unsafe def bit(m: Array<U32>, +sb: U32, +i: U32) -> Array<U32> & U32:
  bit.k1(i, m[(sb + i / 8 : U32)])

@unsafe def bit.k1(+i: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  (m, U32.and(shr(x, (7 - i % 8 : U32)), 1))

# SET_BIT(start_byte, i, b)
@unsafe def set_bit(m: Array<U32>, +sb: U32, +i: U32, +b: U32) -> Array<U32>:
  +a = (sb + i / 8 : U32)
  +sh = (7 - i % 8 : U32)
  set_bit.k1(b, a, sh, m[a])

@unsafe def set_bit.k1(+b: U32, +a: U32, +sh: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  m[a] <- U32.and(U32.or(U32.and(x, U32.not(shl(1, sh))), shl(b, sh)), 255)

# is_zero_bit_string
@unsafe def is_zero.tail(pos: Bool, +cb: U32, +len: U32, m: Array<U32>) -> Array<U32> & U32:
  match pos:
    case True{}:
      is_zero.tail.k1(len, m[cb])
    case False{}:
      (m, 1)

@unsafe def is_zero.tail.k1(+len: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  (m, Bool.to_u32(U32.is_eq(shr(x, (8 - len : U32)), 0)))

# while len >= 8: a nonzero byte is FALSE
@unsafe def is_zero.loop(n: Nat, +cb: U32, +len: U32, m: Array<U32>) -> Array<U32> & U32:
  is_zero.loop.at(n, I32.is_ge(len, 8), cb, len, m)

@unsafe def is_zero.loop.at(n: Nat, more: Bool, +cb: U32, +len: U32, m: Array<U32>) -> Array<U32> & U32:
  match n more:
    case 1n+p True{}:
      is_zero.loop.at.k1(cb, len, p, m[cb])
    case _ _:
      is_zero.tail(I32.is_gt(len, 0), cb, len, m)

@unsafe def is_zero.loop.at.k1(+cb: U32, +len: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  is_zero.step(p, U32.is_ne(x, 0), cb, len, m)

@unsafe def is_zero.step(p: Nat, nz: Bool, +cb: U32, +len: U32, m: Array<U32>) -> Array<U32> & U32:
  match nz:
    case True{}:
      (m, 0)
    case False{}:
      is_zero.loop(p, (cb + 1 : U32), (len - 8 : U32), m)

@unsafe def is_zero.d(bad: Bool, +cb: U32, +d: U32, +len: U32, m: Array<U32>) -> Array<U32> & U32:
  match bad:
    case True{}:
      (m, 0)
    case False{}:
      is_zero.loop(9n, (cb + 1 : U32), (len - (8 - d) : U32), m)

@unsafe def is_zero.c(nz: Bool, +cb: U32, +d: U32, +len: U32, +x: U32, m: Array<U32>) -> Array<U32> & U32:
  match nz:
    case True{}:
      is_zero.d(U32.is_ne(U32.and(shl(x, d), 255), 0), cb, d, len, m)
    case False{}:
      is_zero.loop(9n, cb, len, m)

@unsafe def is_zero.b(short: Bool, +cb: U32, +d: U32, +len: U32, +x: U32, m: Array<U32>) -> Array<U32> & U32:
  match short:
    case True{}:
      (m, Bool.to_u32(U32.is_eq(U32.and(U32.and(shl(x, d), shl(255, (8 - len : U32))), 255), 0)))
    case False{}:
      is_zero.c(U32.is_ne(d, 0), cb, d, len, x, m)

@unsafe def is_zero.a(nonpos: Bool, +sb: U32, +disp: U32, +len: U32, m: Array<U32>) -> Array<U32> & U32:
  match nonpos:
    case True{}:
      (m, 1)
    case False{}:
      +cb = (sb + disp / 8 : U32)
      +d = (disp % 8 : U32)
      is_zero.a.k1(len, cb, d, m[cb])

@unsafe def is_zero.a.k1(+len: U32, +cb: U32, +d: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  is_zero.b(I32.is_lt(len, (8 - d : U32)), cb, d, len, x, m)

@unsafe def is_zero(m: Array<U32>, +sb: U32, +disp: U32, +len: U32) -> Array<U32> & U32:
  is_zero.a(I32.is_le0(len), sb, disp, len, m)

# bit_string_set
@unsafe def bset.tail(pos: Bool, +cb: U32, +fill: U32, +len: U32, m: Array<U32>) -> Array<U32>:
  match pos:
    case True{}:
      +mk = shl(255, (8 - len : U32))
      bset.tail.k1(cb, fill, mk, m[cb])
    case False{}:
      m

@unsafe def bset.tail.k1(+cb: U32, +fill: U32, +mk: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  m[cb] <- U32.and(U32.or(U32.and(x, U32.not(mk)), U32.and(fill, mk)), 255)

# while len >= 8: *cb = fill
@unsafe def bset.loop(n: Nat, +cb: U32, +fill: U32, +len: U32, m: Array<U32>) -> Array<U32>:
  bset.loop.at(n, I32.is_ge(len, 8), cb, fill, len, m)

@unsafe def bset.loop.at(n: Nat, more: Bool, +cb: U32, +fill: U32, +len: U32, m: Array<U32>) -> Array<U32>:
  match n more:
    case 1n+p True{}:
      bset.loop(p, (cb + 1 : U32), fill, (len - 8 : U32), m[cb] <- fill)
    case _ _:
      bset.tail(I32.is_gt(len, 0), cb, fill, len, m)

def bset.mask(short: Bool, +m0: U32, +d: U32, +len: U32) -> U32:
  match short:
    case True{}:
      U32.or(m0, shr(255, (d + len : U32)))
    case False{}:
      m0

@unsafe def bset.b(nz: Bool, +cb: U32, +d: U32, +fill: U32, +len: U32, m: Array<U32>) -> Array<U32>:
  match nz:
    case True{}:
      +mask = bset.mask(I32.is_lt(len, (8 - d : U32)), shl(255, (8 - d : U32)), d, len)
      bset.b.k1(cb, d, fill, len, mask, m[cb])
    case False{}:
      bset.loop(9n, cb, fill, len, m)

@unsafe def bset.b.k1(+cb: U32, +d: U32, +fill: U32, +len: U32, +mask: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  m[cb] <- U32.and(U32.or(U32.and(x, mask), U32.and(fill, U32.not(mask))), 255)
  bset.loop(9n, (cb + 1 : U32), fill, (len - (8 - d) : U32), m)

@unsafe def bset.a(nonpos: Bool, +sb: U32, +disp: U32, +b: U32, +len: U32, m: Array<U32>) -> Array<U32>:
  match nonpos:
    case True{}:
      m
    case False{}:
      +cb = (sb + disp / 8 : U32)
      +d = (disp % 8 : U32)
      bset.b(U32.is_ne(d, 0), cb, d, Bool.pick(U32, U32.is_ne(b, 0), 255, 0), len, m)

@unsafe def bset(m: Array<U32>, +sb: U32, +disp: U32, +b: U32, +len: U32) -> Array<U32>:
  bset.a(I32.is_le0(len), sb, disp, b, len, m)

# bit_string_copy, from the first bits
@unsafe def bcopy.hi(nz: Bool, +a: U32, +td: U32, +byte: U32, m: Array<U32>) -> Array<U32>:
  match nz:
    case True{}:
      bcopy.hi.k1(a, td, byte, m[a])
    case False{}:
      m

@unsafe def bcopy.hi.k1(+a: U32, +td: U32, +byte: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  m[a] <- U32.and(U32.or(U32.and(x, shr(255, td)), shl(byte, (8 - td : U32))), 255)

@unsafe def bcopy.tail(pos: Bool, +a: U32, +td: U32, +len: U32, +byte: U32, m: Array<U32>) -> Array<U32>:
  match pos:
    case True{}:
      bcopy.tail.k1(a, td, len, byte, m[a])
    case False{}:
      m

@unsafe def bcopy.tail.k1(+a: U32, +td: U32, +len: U32, +byte: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  m[a] <- U32.and(U32.or(U32.and(x, shr(255, len)),
    U32.and(shl(byte, (8 - td : U32)), shl(255, (8 - len : U32)))), 255)

@unsafe def bcopy.fin(+ct: U32, +td: U32, +len: U32, +byte: U32, m: Array<U32>) -> Array<U32>:
  +mask = U32.or(shl(255, (8 - td : U32)), shr(255, (td + len : U32)))
  bcopy.fin.k1(ct, td, len, byte, mask, m[ct])

@unsafe def bcopy.fin.k1(+ct: U32, +td: U32, +len: U32, +byte: U32, +mask: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  m[ct] <- U32.and(U32.or(U32.and(x, mask), U32.and(shr(byte, td), U32.not(mask))), 255)
  +len2 = (len - (8 - td) : U32)
  bcopy.tail(I32.is_gt(len2, 0), (ct + 1 : U32), td, len2, byte, m)

# while (1) { byte = the next 8 bits of from; if len <= 8 break; ... }
@unsafe def bcopy.loop(n: Nat, +ct: U32, +td: U32, +cf: U32, +fd: U32, +len: U32, m: Array<U32>) -> Array<U32>:
  bcopy.loop.k1(n, ct, td, cf, fd, len, m[cf])

@unsafe def bcopy.loop.k1(+n: Nat, +ct: U32, +td: U32, +cf: U32, +fd: U32, +len: U32, r1: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r1
  bcopy.loop.k2(n, ct, td, cf, fd, len, x, rd_if(U32.is_ne(fd, 0) && I32.is_gt(len, (8 - fd : U32)), (cf + 1 : U32), m))

@unsafe def bcopy.loop.k2(+n: Nat, +ct: U32, +td: U32, +cf: U32, +fd: U32, +len: U32, +x: U32, r2: Array<U32> & U32) -> Array<U32>:
  (m, +y) = r2
  +byte = U32.or(U32.and(shl(x, fd), 255), shr(y, (8 - fd : U32)))
  bcopy.at(n, I32.is_le(len, 8), ct, td, cf, fd, len, byte, m)

@unsafe def bcopy.at(n: Nat, last: Bool, +ct: U32, +td: U32, +cf: U32, +fd: U32, +len: U32, +byte: U32, m: Array<U32>) -> Array<U32>:
  match n last:
    case 1n+p False{}:
      bcopy.at.k1(ct, td, cf, fd, len, byte, p, m[ct])
    case _ _:
      bcopy.fin(ct, td, len, byte, m)

@unsafe def bcopy.at.k1(+ct: U32, +td: U32, +cf: U32, +fd: U32, +len: U32, +byte: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  m[ct] <- U32.and(U32.or(U32.and(x, shl(255, (8 - td : U32))), shr(byte, td)), 255)
  m = bcopy.hi(U32.is_ne(td, 0), (ct + 1 : U32), td, byte, m)
  bcopy.loop(p, (ct + 1 : U32), td, (cf + 1 : U32), fd, (len - 8 : U32), m)

@unsafe def bcopy.a(nonpos: Bool, +to: U32, +td: U32, +from: U32, +fd: U32, +len: U32, m: Array<U32>) -> Array<U32>:
  match nonpos:
    case True{}:
      m
    case False{}:
      bcopy.loop(16n, (to + td / 8 : U32), (td % 8 : U32), (from + fd / 8 : U32), (fd % 8 : U32), len, m)

@unsafe def bcopy(m: Array<U32>, +to: U32, +td: U32, +from: U32, +fd: U32, +len: U32) -> Array<U32>:
  bcopy.a(I32.is_le0(len), to, td, from, fd, len, m)

# reverse_bit_string_copy, from the last bits
@unsafe def brcopy.lo(nz: Bool, +a: U32, +td: U32, +byte: U32, m: Array<U32>) -> Array<U32>:
  match nz:
    case True{}:
      brcopy.lo.k1(a, td, byte, m[a])
    case False{}:
      m

@unsafe def brcopy.lo.k1(+a: U32, +td: U32, +byte: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  m[a] <- U32.and(U32.or(U32.and(x, shl(255, (7 - td : U32))), shr(byte, (td + 1 : U32))), 255)

@unsafe def brcopy.tail(pos: Bool, +a: U32, +td: U32, +len: U32, +byte: U32, m: Array<U32>) -> Array<U32>:
  match pos:
    case True{}:
      brcopy.tail.k1(a, td, len, byte, m[a])
    case False{}:
      m

@unsafe def brcopy.tail.k1(+a: U32, +td: U32, +len: U32, +byte: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  m[a] <- U32.and(U32.or(U32.and(x, shl(255, len)),
    U32.and(shr(byte, (td + 1 : U32)), shr(255, (8 - len : U32)))), 255)

@unsafe def brcopy.fin(+ct: U32, +td: U32, +len: U32, +byte: U32, m: Array<U32>) -> Array<U32>:
  +mask = U32.or(shr(255, (td + 1 : U32)), shl(255, (7 - td + len : U32)))
  brcopy.fin.k1(ct, td, len, byte, mask, m[ct])

@unsafe def brcopy.fin.k1(+ct: U32, +td: U32, +len: U32, +byte: U32, +mask: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  m[ct] <- U32.and(U32.or(U32.and(x, mask), U32.and(shl(byte, (7 - td : U32)), U32.not(mask))), 255)
  +len2 = (len - (td + 1) : U32)
  brcopy.tail(I32.is_gt(len2, 0), (ct - 1 : U32), td, len2, byte, m)

@unsafe def brcopy.loop(n: Nat, +ct: U32, +td: U32, +cf: U32, +fd: U32, +len: U32, m: Array<U32>) -> Array<U32>:
  brcopy.loop.k1(n, ct, td, cf, fd, len, m[cf])

@unsafe def brcopy.loop.k1(+n: Nat, +ct: U32, +td: U32, +cf: U32, +fd: U32, +len: U32, r1: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r1
  brcopy.loop.k2(n, ct, td, cf, fd, len, x, rd_if(U32.is_ne(fd, 7) && I32.is_gt(len, (fd + 1 : U32)), (cf - 1 : U32), m))

@unsafe def brcopy.loop.k2(+n: Nat, +ct: U32, +td: U32, +cf: U32, +fd: U32, +len: U32, +x: U32, r2: Array<U32> & U32) -> Array<U32>:
  (m, +y) = r2
  +byte = U32.or(shr(x, (7 - fd : U32)), U32.and(shl(y, (fd + 1 : U32)), 255))
  brcopy.at(n, I32.is_le(len, 8), ct, td, cf, fd, len, byte, m)

@unsafe def brcopy.at(n: Nat, last: Bool, +ct: U32, +td: U32, +cf: U32, +fd: U32, +len: U32, +byte: U32, m: Array<U32>) -> Array<U32>:
  match n last:
    case 1n+p False{}:
      brcopy.at.k1(ct, td, cf, fd, len, byte, p, m[ct])
    case _ _:
      brcopy.fin(ct, td, len, byte, m)

@unsafe def brcopy.at.k1(+ct: U32, +td: U32, +cf: U32, +fd: U32, +len: U32, +byte: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  m[ct] <- U32.and(U32.or(U32.and(x, shr(255, (td + 1 : U32))), shl(byte, (7 - td : U32))), 255)
  m = brcopy.lo(U32.is_ne(td, 7), (ct - 1 : U32), td, byte, m)
  brcopy.loop(p, (ct - 1 : U32), td, (cf - 1 : U32), fd, (len - 8 : U32), m)

@unsafe def brcopy.a(nonpos: Bool, +to: U32, +td: U32, +from: U32, +fd: U32, +len: U32, m: Array<U32>) -> Array<U32>:
  match nonpos:
    case True{}:
      m
    case False{}:
      +t = (td + len - 1 : U32)
      +f = (fd + len - 1 : U32)
      brcopy.loop(16n, (to + t / 8 : U32), (t % 8 : U32), (from + f / 8 : U32), (f % 8 : U32), len, m)

@unsafe def brcopy(m: Array<U32>, +to: U32, +td: U32, +from: U32, +fd: U32, +len: U32) -> Array<U32>:
  brcopy.a(I32.is_le0(len), to, td, from, fd, len, m)

# bit_string_move: a copy from the first bits when the source starts after
# the destination, else from the last bits
@unsafe def bmove.at(fwd: Bool, +ct: U32, +td: U32, +cf: U32, +fd: U32, +len: U32, m: Array<U32>) -> Array<U32>:
  match fwd:
    case True{}:
      bcopy(m, ct, td, cf, fd, len)
    case False{}:
      brcopy(m, ct, td, cf, fd, len)

@unsafe def bmove.a(nonpos: Bool, +to: U32, +td: U32, +from: U32, +fd: U32, +len: U32, m: Array<U32>) -> Array<U32>:
  match nonpos:
    case True{}:
      m
    case False{}:
      +ct = (to + td / 8 : U32)
      +t = (td % 8 : U32)
      +cf = (from + fd / 8 : U32)
      +f = (fd % 8 : U32)
      bmove.at((cf > ct : U32) || (U32.is_eq(cf, ct) && (f > t : U32)), ct, t, cf, f, len, m)

@unsafe def bmove(m: Array<U32>, +to: U32, +td: U32, +from: U32, +fd: U32, +len: U32) -> Array<U32>:
  bmove.a(I32.is_le0(len), to, td, from, fd, len, m)

# bit_string_comparison: 1, -1 or 0
def cmp3(+a: U32, +b: U32) -> U32:
  Bool.pick(U32, (a > b : U32), 1, Bool.pick(U32, (a < b : U32), (0 - 1 : U32), 0))

@unsafe def bcmp.ord(p: Nat, gt: Bool, lt: Bool, +c1: U32, +d1: U32, +c2: U32, +d2: U32, +len: U32, m: Array<U32>) -> Array<U32> & U32:
  match gt lt:
    case True{} _:
      (m, 1)
    case False{} True{}:
      (m, (0 - 1 : U32))
    case False{} False{}:
      bcmp.loop(p, (c1 + 1 : U32), d1, (c2 + 1 : U32), d2, (len - 8 : U32), m)

@unsafe def bcmp.loop(n: Nat, +c1: U32, +d1: U32, +c2: U32, +d2: U32, +len: U32, m: Array<U32>) -> Array<U32> & U32:
  bcmp.loop.k1(n, c1, d1, c2, d2, len, m[c1])

@unsafe def bcmp.loop.k1(+n: Nat, +c1: U32, +d1: U32, +c2: U32, +d2: U32, +len: U32, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x1) = r1
  bcmp.loop.k2(n, c1, d1, c2, d2, len, x1, rd_if(U32.is_ne(d1, 0) && I32.is_gt(len, (8 - d1 : U32)), (c1 + 1 : U32), m))

@unsafe def bcmp.loop.k2(+n: Nat, +c1: U32, +d1: U32, +c2: U32, +d2: U32, +len: U32, +x1: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +y1) = r2
  +b1 = U32.or(U32.and(shl(x1, d1), 255), shr(y1, (8 - d1 : U32)))
  bcmp.loop.k3(n, c1, d1, c2, d2, len, b1, m[c2])

@unsafe def bcmp.loop.k3(+n: Nat, +c1: U32, +d1: U32, +c2: U32, +d2: U32, +len: U32, +b1: U32, r3: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x2) = r3
  bcmp.loop.k4(n, c1, d1, c2, d2, len, b1, x2, rd_if(U32.is_ne(d2, 0) && I32.is_gt(len, (8 - d2 : U32)), (c2 + 1 : U32), m))

@unsafe def bcmp.loop.k4(+n: Nat, +c1: U32, +d1: U32, +c2: U32, +d2: U32, +len: U32, +b1: U32, +x2: U32, r4: Array<U32> & U32) -> Array<U32> & U32:
  (m, +y2) = r4
  +b2 = U32.or(U32.and(shl(x2, d2), 255), shr(y2, (8 - d2 : U32)))
  bcmp.at(n, I32.is_le(len, 8), c1, d1, c2, d2, len, b1, b2, m)

@unsafe def bcmp.at(n: Nat, last: Bool, +c1: U32, +d1: U32, +c2: U32, +d2: U32, +len: U32, +b1: U32, +b2: U32, m: Array<U32>) -> Array<U32> & U32:
  match n last:
    case 1n+p False{}:
      bcmp.ord(p, (b1 > b2 : U32), (b1 < b2 : U32), c1, d1, c2, d2, len, m)
    case _ _:
      +mask = shl(255, (8 - len : U32))
      (m, cmp3(U32.and(b1, mask), U32.and(b2, mask)))

@unsafe def bcmp.a(nonpos: Bool, +s1: U32, +d1: U32, +s2: U32, +d2: U32, +len: U32, m: Array<U32>) -> Array<U32> & U32:
  match nonpos:
    case True{}:
      (m, 0)
    case False{}:
      bcmp.loop(16n, (s1 + d1 / 8 : U32), (d1 % 8 : U32), (s2 + d2 / 8 : U32), (d2 % 8 : U32), len, m)

@unsafe def bcmp(m: Array<U32>, +s1: U32, +d1: U32, +s2: U32, +d2: U32, +len: U32) -> Array<U32> & U32:
  bcmp.a(I32.is_le0(len), s1, d1, s2, d2, len, m)

# ammunition.c: the tests
# -----------------------

# ammunition_reset_str_bits(str, str1)
@unsafe def reset_bits(n: Nat, +i: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      m[(BSTR() + i : U32)] <- 0
      reset_bits(p, (i + 1 : U32), m[(BSTR1() + i : U32)] <- 0)

# Bits test 1: no bit set; then set bit i, bits 0 .. i set and the others not
@unsafe def bt1.a(n: Nat, +i: U32, +res: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, res)
    case 1n+p:
      bt1.a.k1(i, res, p, bit(m, BSTR(), i))

@unsafe def bt1.a.k1(+i: U32, +res: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +b) = r
  bt1.a(p, (i + 1 : U32), orb(res, U32.is_ne(b, 0)), m)

@unsafe def bt1.c(n: Nat, +j: U32, +i: U32, +res: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, res)
    case 1n+p:
      bt1.c.k1(j, i, res, p, bit(m, BSTR(), j))

@unsafe def bt1.c.k1(+j: U32, +i: U32, +res: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +b) = r
  bt1.c(p, (j + 1 : U32), i,
    orb(res, Bool.pick(Bool, (j <= i : U32), U32.is_eq(b, 0), U32.is_ne(b, 0))), m)

@unsafe def bt1.b(n: Nat, +i: U32, +res: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, res)
    case 1n+p:
      m = set_bit(m, BSTR(), i, 1)
      bt1.b.k1(i, p, bt1.c(64n, 0, i, res, m))

@unsafe def bt1.b.k1(+i: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +res2) = r
  bt1.b(p, (i + 1 : U32), res2, m)

@unsafe def bt1(m: Array<U32>, +res: U32) -> Array<U32> & U32:
  m = reset_bits(8n, 0, m)
  bt1.k1(bt1.a(64n, 0, res, m))

@unsafe def bt1.k1(r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +res1) = r
  bt1.b(64n, 0, res1, m)

# a loop of is_zero_bit_string(str, i, (a - i) / b + c) checks: bad
# unless it is want
@unsafe def zloop(n: Nat, +i: U32, +a: U32, +b: U32, +c: U32, +want: U32, +res: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, res)
    case 1n+p:
      zloop.k1(i, a, b, c, want, res, p, is_zero(m, BSTR(), i, ((a - i) / b + c : U32)))

@unsafe def zloop.k1(+i: U32, +a: U32, +b: U32, +c: U32, +want: U32, +res: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +z) = r
  zloop(p, (i + 1 : U32), a, b, c, want, orb(res, U32.is_ne(z, want)), m)

# Bits test 2: is_zero_bit_string on zeros, then around 35 bits set at 13
@unsafe def bt2(m: Array<U32>, +res: U32) -> Array<U32> & U32:
  m = reset_bits(8n, 0, m)
  bt2.k1(zloop(64n, 0, 64, 2, 1, 1, res, m))

@unsafe def bt2.k1(r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +res1) = r1
  m = bset(m, BSTR(), 13, 1, 35)
  bt2.k2(zloop(13n, 0, 13, 1, 0, 1, res1, m))

@unsafe def bt2.k2(r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +res2) = r2
  bt2.k3(zloop(35n, 13, 48, 1, 0, 0, res2, m))

@unsafe def bt2.k3(r3: Array<U32> & U32) -> Array<U32> & U32:
  (m, +res3) = r3
  zloop(16n, 48, 64, 1, 0, 1, res3, m)

# Bits test 3: for i while i + i / 2 + 1 < 64: set i / 2 + 1 bits at i,
# check around them, clear all
@unsafe def bt3.loop(n: Nat, +i: U32, +res: U32, m: Array<U32>) -> Array<U32> & U32:
  bt3.at(n, (i + i / 2 + 1 < 64 : U32), i, res, m)

@unsafe def bt3.at(n: Nat, go: Bool, +i: U32, +res: U32, m: Array<U32>) -> Array<U32> & U32:
  match n go:
    case 1n+p True{}:
      +h = (i / 2 + 1 : U32)
      m = bset(m, BSTR(), i, 1, h)
      bt3.at.k1(i, res, p, h, is_zero(m, BSTR(), 0, (i - 1 : U32)))
    case _ _:
      (m, res)

@unsafe def bt3.at.k1(+i: U32, +res: U32, +p: Nat, +h: U32, r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +z1) = r1
  bt3.at.k2(i, res, p, h, z1, is_zero(m, BSTR(), i, h))

@unsafe def bt3.at.k2(+i: U32, +res: U32, +p: Nat, +h: U32, +z1: U32, r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +z2) = r2
  bt3.at.k3(i, res, p, z1, z2, is_zero(m, BSTR(), (i + h : U32), (64 - (i + h) : U32)))

@unsafe def bt3.at.k3(+i: U32, +res: U32, +p: Nat, +z1: U32, +z2: U32, r3: Array<U32> & U32) -> Array<U32> & U32:
  (m, +z3) = r3
  m = bset(m, BSTR(), 0, 0, 64)
  bt3.loop(p, (i + 1 : U32),
    orb(orb(orb(res, U32.is_eq(z1, 0)), U32.is_ne(z2, 0)), U32.is_eq(z3, 0)), m)

@unsafe def bt3(m: Array<U32>, +res: U32) -> Array<U32> & U32:
  m = reset_bits(8n, 0, m)
  bt3.loop(64n, 0, res, m)

# a loop of bit_string_comparison(a, i, b, i, l - i) checks: bad if the
# result is in the relation rl to 0
@unsafe def cloop(n: Nat, +rl: Rel, +i: U32, +l: U32, +a: U32, +b: U32, +res: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, res)
    case 1n+p:
      cloop.k1(rl, i, l, a, b, res, p, bcmp(m, a, i, b, i, (l - i : U32)))

@unsafe def cloop.k1(+rl: Rel, +i: U32, +l: U32, +a: U32, +b: U32, +res: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = r
  cloop(p, rl, (i + 1 : U32), l, a, b, orb(res, rel(rl, c)), m)

# Bits test 4: 43 bits set at 2 against 40 bits set at 2
@unsafe def bt4(m: Array<U32>, +res: U32) -> Array<U32> & U32:
  m = reset_bits(8n, 0, m)
  m = bset(m, BSTR(), 2, 1, 43)
  m = bset(m, BSTR1(), 2, 1, 40)
  bt4.k1(cloop(42n, Ne{}, 0, 42, BSTR(), BSTR1(), res, m))

@unsafe def bt4.k1(r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +res1) = r1
  bt4.k2(cloop(43n, Le{}, 0, 64, BSTR(), BSTR1(), res1, m))

@unsafe def bt4.k2(r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +res2) = r2
  cloop(43n, Ge{}, 0, 64, BSTR1(), BSTR(), res2, m)

# Bits test 5: copy str from bit i to str1 from bit i + 5, compare
@unsafe def bt5.loop(n: Nat, +i: U32, +res: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, res)
    case 1n+p:
      m = bcopy(m, BSTR1(), (i + 5 : U32), BSTR(), i, (59 - i : U32))
      bt5.loop.k1(i, res, p, bcmp(m, BSTR1(), (i + 5 : U32), BSTR(), i, (59 - i : U32)))

@unsafe def bt5.loop.k1(+i: U32, +res: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = r
  bt5.loop(p, (i + 1 : U32), orb(res, U32.is_ne(c, 0)), m)

@unsafe def bt5(m: Array<U32>, +res: U32) -> Array<U32> & U32:
  m = reset_bits(8n, 0, m)
  m = bset(m, BSTR(), 2, 1, 43)
  bt5.loop(59n, 0, res, m)

# Bits test 6: move str's bits from i to i + 5 (overlapping), compare
@unsafe def bt6.loop(n: Nat, +i: U32, +res: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, res)
    case 1n+p:
      m = bset(m, BSTR(), 0, 0, 64)
      m = bset(m, BSTR(), 2, 1, 43)
      m = bmove(m, BSTR(), (i + 5 : U32), BSTR(), i, (59 - i : U32))
      bt6.loop.k1(i, res, p, bcmp(m, BSTR(), (i + 5 : U32), BSTR1(), i, (59 - i : U32)))

@unsafe def bt6.loop.k1(+i: U32, +res: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = r
  bt6.loop(p, (i + 1 : U32), orb(res, U32.is_ne(c, 0)), m)

@unsafe def bt6(m: Array<U32>, +res: U32) -> Array<U32> & U32:
  m = reset_bits(8n, 0, m)
  m = bset(m, BSTR(), 2, 1, 43)
  m = bset(m, BSTR1(), 2, 1, 43)
  bt6.loop(59n, 0, res, m)

# Bits test 7: move str's bits from i + 5 to i, compare
@unsafe def bt7.loop(n: Nat, +i: U32, +res: U32, m: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (m, res)
    case 1n+p:
      m = bset(m, BSTR(), 0, 0, 64)
      m = bset(m, BSTR(), 2, 1, 43)
      m = bmove(m, BSTR(), i, BSTR(), (i + 5 : U32), (59 - i : U32))
      bt7.loop.k1(i, res, p, bcmp(m, BSTR(), i, BSTR1(), (i + 5 : U32), (59 - i : U32)))

@unsafe def bt7.loop.k1(+i: U32, +res: U32, +p: Nat, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = r
  bt7.loop(p, (i + 1 : U32), orb(res, U32.is_ne(c, 0)), m)

@unsafe def bt7(m: Array<U32>, +res: U32) -> Array<U32> & U32:
  m = reset_bits(8n, 0, m)
  m = bset(m, BSTR(), 2, 1, 43)
  m = bset(m, BSTR1(), 2, 1, 43)
  bt7.loop(59n, 0, res, m)

# ammunition_bits_test
@unsafe def bits_test(m: Array<U32>) -> Array<U32> & U32:
  bits_test.k1(bt1(m, 0))

@unsafe def bits_test.k1(r1: Array<U32> & U32) -> Array<U32> & U32:
  (m, +a1) = r1
  bits_test.k2(bt2(m, a1))

@unsafe def bits_test.k2(r2: Array<U32> & U32) -> Array<U32> & U32:
  (m, +a2) = r2
  bits_test.k3(bt3(m, a2))

@unsafe def bits_test.k3(r3: Array<U32> & U32) -> Array<U32> & U32:
  (m, +a3) = r3
  bits_test.k4(bt4(m, a3))

@unsafe def bits_test.k4(r4: Array<U32> & U32) -> Array<U32> & U32:
  (m, +a4) = r4
  bits_test.k5(bt5(m, a4))

@unsafe def bits_test.k5(r5: Array<U32> & U32) -> Array<U32> & U32:
  (m, +a5) = r5
  bits_test.k6(bt6(m, a5))

@unsafe def bits_test.k6(r6: Array<U32> & U32) -> Array<U32> & U32:
  (m, +a6) = r6
  bt7(m, a6)

# ammunition_reset_str_arithm(str, s, d, e, g)
@unsafe def reset_a20(n: Nat, +i: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      m[(STR() + i : U32)] <- 0
      reset_a20(p, (i + 1 : U32), m[(S() + i : U32)] <- 0)

@unsafe def reset_a4(n: Nat, +i: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      m[(D() + i : U32)] <- 0
      reset_a4(p, (i + 1 : U32), m[(E() + i : U32)] <- 0)

@unsafe def reset_a6(n: Nat, +i: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      reset_a6(p, (i + 1 : U32), m[(G() + i : U32)] <- 0)

@unsafe def reset_arithm(m: Array<U32>) -> Array<U32>:
  reset_a6(6n, 0, reset_a4(4n, 0, reset_a20(20n, 0, m)))

# bad || strcmp(a, b) != 0, strcmp only when not bad (C's ||)
@unsafe def or_cmp(bad: Bool, +a: U32, +b: U32, m: Array<U32>) -> Array<U32> & U32:
  match bad:
    case True{}:
      (m, 1)
    case False{}:
      or_cmp.k1(strcmp(m, a, b))

@unsafe def or_cmp.k1(r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +c) = r
  (m, Bool.to_u32(U32.is_ne(c, 0)))

# the string to a number of size 4, signed or unsigned
@unsafe def from4(sg: Bool, m: Array<U32>, +p: U32, +o: U32) -> Array<U32> & U32:
  match sg:
    case True{}:
      integer_from_string(m, 4, p, o)
    case False{}:
      unsigned_integer_from_string(m, 4, p, o)

@unsafe def to4(sg: Bool, m: Array<U32>, +op: U32, +o: U32) -> Array<U32>:
  match sg:
    case True{}:
      integer_to_string(m, 4, op, o)
    case False{}:
      unsigned_integer_to_string(m, 4, op, o)

# the four shifts: left or right, signed or unsigned
@unsafe def shift4(left: Bool, sg: Bool, m: Array<U32>, +op: U32, +bits: U32, +o: U32) -> Array<U32> & U32:
  match left sg:
    case False{} False{}:
      ushr(m, 4, op, bits, o)
    case False{} True{}:
      ishr(m, 4, op, bits, o)
    case True{} False{}:
      ushl(m, 4, op, bits, o)
    case True{} True{}:
      ishl(m, 4, op, bits, o)

# Tests 12 to 15's checks: from_string(l1, d); shift(d, bits, d);
# to_string(d, s); bad if the overflow is not want or s is not l2
@unsafe def sh_case(left: Bool, +sg: Bool, +l1: U32, +bits: U32, +want: U32, +l2: U32, s: St) -> St:
  St{m, +res, +h} = s
  sh_case.k1(left, sg, bits, want, l2, res, h, from4(sg, m, l1, D()))

@unsafe def sh_case.k1(+left: Bool, +sg: Bool, +bits: U32, +want: U32, +l2: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, ov1) = r1
  sh_case.k2(sg, want, l2, res, h, shift4(left, sg, m, D(), bits, D()))

@unsafe def sh_case.k2(+sg: Bool, +want: U32, +l2: U32, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, +ov) = r2
  m = to4(sg, m, D(), S())
  sh_case.k3(res, h, or_cmp(U32.is_ne(ov, want), S(), l2, m))

@unsafe def sh_case.k3(+res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +bad) = r3
  St{m, U32.or(res, bad), h}

# from_string(l1, d); shift(d, bits, d); bad if no overflow
@unsafe def sh_ov_case(left: Bool, +sg: Bool, +l1: U32, +bits: U32, s: St) -> St:
  St{m, +res, +h} = s
  sh_ov_case.k1(left, sg, bits, res, h, from4(sg, m, l1, D()))

@unsafe def sh_ov_case.k1(+left: Bool, +sg: Bool, +bits: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, ov1) = r1
  sh_ov_case.k2(res, h, shift4(left, sg, m, D(), bits, D()))

@unsafe def sh_ov_case.k2(+res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, +ov) = r2
  St{m, orb(res, U32.is_eq(ov, 0)), h}

# Tests 16 to 27: from_string(l1, d); from_string(l2, e); bad if the
# comparison is not want. eq and ne by memcmp; the others by
# bytes_comparison, the signed ones after the signs
@unsafe def cmp4(r: Rel, sg: Bool, m: Array<U32>) -> Array<U32> & U32:
  match r sg:
    case Eq{} _:
      eq_ne(Eq{}, m, 4, D(), E())
    case Ne{} _:
      eq_ne(Ne{}, m, 4, D(), E())
    case Gt{} True{}:
      icmp(Gt{}, 1, m, 4, D(), E())
    case Lt{} True{}:
      icmp(Lt{}, 0, m, 4, D(), E())
    case Ge{} True{}:
      icmp(Ge{}, 1, m, 4, D(), E())
    case Le{} True{}:
      icmp(Le{}, 0, m, 4, D(), E())
    case rr False{}:
      ucmp(rr, m, 4, D(), E())

@unsafe def cmp_case(r: Rel, +sg: Bool, +l1: U32, +l2: U32, +want: U32, s: St) -> St:
  St{m, +res, +h} = s
  cmp_case.k1(r, sg, l2, want, res, h, from4(sg, m, l1, D()))

@unsafe def cmp_case.k1(+r: Rel, +sg: Bool, +l2: U32, +want: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, ov1) = r1
  cmp_case.k2(r, sg, want, res, h, from4(sg, m, l2, E()))

@unsafe def cmp_case.k2(+r: Rel, +sg: Bool, +want: U32, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, ov2) = r2
  cmp_case.k3(want, res, h, cmp4(r, sg, m))

@unsafe def cmp_case.k3(+want: U32, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +c) = r3
  St{m, orb(res, U32.is_ne(c, want)), h}

# Tests 30 to 33: from_string(l1, d); from_string(l2, e); op(d, e, e);
# to_string(e, s); bad unless s is l3
@unsafe def bop_case(isor: Bool, +sg: Bool, +l1: U32, +l2: U32, +l3: U32, s: St) -> St:
  St{m, +res, +h} = s
  bop_case.k1(isor, sg, l2, l3, res, h, from4(sg, m, l1, D()))

@unsafe def bop_case.k1(+isor: Bool, +sg: Bool, +l2: U32, +l3: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, ov1) = r1
  bop_case.k2(isor, sg, l3, res, h, from4(sg, m, l2, E()))

@unsafe def bop_case.k2(+isor: Bool, +sg: Bool, +l3: U32, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, ov2) = r2
  m = bop4(isor, sg, m)
  m = to4(sg, m, E(), S())
  bop_case.k3(res, h, strcmp(m, S(), l3))

@unsafe def bop_case.k3(+res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +c) = r3
  St{m, orb(res, U32.is_ne(c, 0)), h}

@unsafe def bop4(isor: Bool, sg: Bool, m: Array<U32>) -> Array<U32>:
  match isor sg:
    case True{} True{}:
      integer_or(m, 4, D(), E(), E())
    case True{} False{}:
      unsigned_integer_or(m, 4, D(), E(), E())
    case False{} True{}:
      integer_and(m, 4, D(), E(), E())
    case False{} False{}:
      unsigned_integer_and(m, 4, D(), E(), E())

# Tests 34 and 35: from_string(l1, d); not(d, d); to_string(d, s); bad
# unless s is l2
@unsafe def not_case(+sg: Bool, +l1: U32, +l2: U32, s: St) -> St:
  St{m, +res, +h} = s
  not_case.k1(sg, l2, res, h, from4(sg, m, l1, D()))

@unsafe def not_case.k1(+sg: Bool, +l2: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, ov1) = r1
  m = not4(sg, m)
  m = to4(sg, m, D(), S())
  not_case.k2(res, h, strcmp(m, S(), l2))

@unsafe def not_case.k2(+res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +c) = r3
  St{m, orb(res, U32.is_ne(c, 0)), h}

@unsafe def not4(sg: Bool, m: Array<U32>) -> Array<U32>:
  match sg:
    case True{}:
      integer_not(m, 4, D(), D())
    case False{}:
      unsigned_integer_not(m, 4, D(), D())

# sprintf_d(str, v); integer_from_string(4, str, o): the overflow
@unsafe def put_d(m: Array<U32>, +v: U32, +o: U32) -> Array<U32> & U32:
  m = sprintf_d(m, STR(), v)
  integer_from_string(m, 4, STR(), o)

# sprintf_u(str, v); unsigned_integer_from_string(4, str, o)
@unsafe def put_u(m: Array<U32>, +v: U32, +o: U32) -> Array<U32> & U32:
  m = sprintf_u(m, STR(), v)
  unsigned_integer_from_string(m, 4, STR(), o)

# the end of a loop iteration that checks atoi(s): the overflow and the
# value folded into the hash; bad if the overflow is set or the value is
# not want
@unsafe def fin_atoi(m: Array<U32>, +res: U32, +h: U32, +ov: U32, +want: U32) -> St:
  fin_atoi.k1(res, h, ov, want, atoi(m, S()))

@unsafe def fin_atoi.k1(+res: U32, +h: U32, +ov: U32, +want: U32, r: Array<U32> & U32) -> St:
  (m, +v) = r
  St{m, orb(orb(res, U32.is_ne(ov, 0)), U32.is_ne(v, want)), fold(fold(h, ov), v)}

# the same for a loop that checks strcmp(s, str)
@unsafe def fin_cmp(m: Array<U32>, +res: U32, +h: U32, +ov: U32) -> St:
  fin_cmp.k1(res, h, ov, strcmp(m, S(), STR()))

@unsafe def fin_cmp.k1(+res: U32, +h: U32, +ov: U32, r: Array<U32> & U32) -> St:
  (m, +c) = r
  St{m, orb(orb(res, U32.is_ne(ov, 0)), U32.is_ne(c, 0)), fold(fold(h, ov), c)}

# Test 1: integer_from_string and integer_to_string
@unsafe def t1.loop(n: Nat, +i: U32, s: St) -> St:
  match n:
    case 0n:
      s
    case 1n+p:
      St{m, +res, +h} = s
      t1.loop.k1(i, p, res, h, put_d(m, i, D()))

@unsafe def t1.loop.k1(+i: U32, +p: Nat, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, +ov) = r1
  m = integer_to_string(m, 4, D(), S())
  t1.loop(p, (i + 1 : U32), fin_cmp(m, res, h, ov))

@unsafe def t1(+k: U32, s: St) -> St:
  St{m, +res, +h} = s
  t1.k1(k, res, h, integer_from_string(m, 4, L_m2147483649(), D()))

@unsafe def t1.k1(+k: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, +ov1) = r1
  t1.k2(k, res, h, ov1, put_d(m, 2147483648, D()))

@unsafe def t1.k2(+k: U32, +res: U32, +h: U32, +ov1: U32, r2: Array<U32> & U32) -> St:
  (m, +ov2) = r2
  m = integer_to_string(m, 4, D(), S())
  t1.k3(k, res, h, ov1, ov2, strcmp(m, S(), STR()))

@unsafe def t1.k3(+k: U32, +res: U32, +h: U32, +ov1: U32, +ov2: U32, r3: Array<U32> & U32) -> St:
  (m, +c3) = r3
  t1.k4(k, res, h, ov1, ov2, c3, integer_from_string(m, 4, L_2147483648(), D()))

@unsafe def t1.k4(+k: U32, +res: U32, +h: U32, +ov1: U32, +ov2: U32, +c3: U32, r4: Array<U32> & U32) -> St:
  (m, +ov4) = r4
  t1.k5(k, res, h, ov1, ov2, c3, ov4, put_d(m, 2147483647, D()))

@unsafe def t1.k5(+k: U32, +res: U32, +h: U32, +ov1: U32, +ov2: U32, +c3: U32, +ov4: U32, r5: Array<U32> & U32) -> St:
  (m, +ov5) = r5
  m = integer_to_string(m, 4, D(), S())
  t1.k6(k, res, h, ov1, ov2, c3, ov4, ov5, strcmp(m, S(), STR()))

@unsafe def t1.k6(+k: U32, +res: U32, +h: U32, +ov1: U32, +ov2: U32, +c3: U32, +ov4: U32, +ov5: U32, r6: Array<U32> & U32) -> St:
  (m, +c6) = r6
  +res1 = orb(orb(orb(orb(orb(orb(res, U32.is_eq(ov1, 0)), U32.is_ne(ov2, 0)), U32.is_ne(c3, 0)),
    U32.is_eq(ov4, 0)), U32.is_ne(ov5, 0)), U32.is_ne(c6, 0))
  t1.loop(4000n, (k - 2000 : U32), St{m, res1, h})

# Test 2: unsigned_integer_from_string and unsigned_integer_to_string
@unsafe def t2.loop(n: Nat, +i: U32, s: St) -> St:
  match n:
    case 0n:
      s
    case 1n+p:
      St{m, +res, +h} = s
      t2.loop.k1(i, p, res, h, put_u(m, i, D()))

@unsafe def t2.loop.k1(+i: U32, +p: Nat, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, +ov) = r1
  m = unsigned_integer_to_string(m, 4, D(), S())
  t2.loop(p, (i + 1 : U32), fin_cmp(m, res, h, ov))

@unsafe def t2(+k: U32, s: St) -> St:
  St{m, +res, +h} = s
  m = reset_arithm(m)
  t2.k1(k, res, h, unsigned_integer_from_string(m, 4, L_4294967296(), D()))

@unsafe def t2.k1(+k: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, +ov1) = r1
  t2.k2(k, res, h, ov1, put_u(m, 4294967295, D()))

@unsafe def t2.k2(+k: U32, +res: U32, +h: U32, +ov1: U32, r2: Array<U32> & U32) -> St:
  (m, +ov2) = r2
  m = unsigned_integer_to_string(m, 4, D(), S())
  t2.k3(k, res, h, ov1, ov2, strcmp(m, S(), STR()))

@unsafe def t2.k3(+k: U32, +res: U32, +h: U32, +ov1: U32, +ov2: U32, r3: Array<U32> & U32) -> St:
  (m, +c3) = r3
  +res1 = orb(orb(orb(res, U32.is_eq(ov1, 0)), U32.is_ne(ov2, 0)), U32.is_ne(c3, 0))
  t2.loop(4000n, k, St{m, res1, h})

# Test 3: add_integer
@unsafe def t3.loop(n: Nat, +i: U32, s: St) -> St:
  match n:
    case 0n:
      s
    case 1n+p:
      St{m, +res, +h} = s
      t3.loop.k1(i, p, res, h, put_d(m, i, D()))

@unsafe def t3.loop.k1(+i: U32, +p: Nat, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t3.loop.k2(i, p, res, h, put_d(m, (i + 1 : U32), E()))

@unsafe def t3.loop.k2(+i: U32, +p: Nat, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t3.loop.k3(i, p, res, h, add_integer(m, 4, D(), E(), D()))

@unsafe def t3.loop.k3(+i: U32, +p: Nat, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +ov) = r3
  m = integer_to_string(m, 4, D(), S())
  t3.loop(p, (i + 1 : U32), fin_atoi(m, res, h, ov, (i + i + 1 : U32)))

@unsafe def t3(+k: U32, s: St) -> St:
  St{m, +res, +h} = s
  m = reset_arithm(m)
  t3.k1(k, res, h, put_d(m, 2147483647, D()))

@unsafe def t3.k1(+k: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t3.k2(k, res, h, integer_from_string(m, 4, L_1(), E()))

@unsafe def t3.k2(+k: U32, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t3.k3(k, res, h, add_integer(m, 4, D(), E(), D()))

@unsafe def t3.k3(+k: U32, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +ov3) = r3
  t3.k4(k, res, h, ov3, put_d(m, (2147483647 - 4 : U32), D()))

@unsafe def t3.k4(+k: U32, +res: U32, +h: U32, +ov3: U32, r4: Array<U32> & U32) -> St:
  (m, o4) = r4
  t3.k5(k, res, h, ov3, put_d(m, 4, E()))

@unsafe def t3.k5(+k: U32, +res: U32, +h: U32, +ov3: U32, r5: Array<U32> & U32) -> St:
  (m, o5) = r5
  t3.k6(k, res, h, ov3, add_integer(m, 4, D(), E(), D()))

@unsafe def t3.k6(+k: U32, +res: U32, +h: U32, +ov3: U32, r6: Array<U32> & U32) -> St:
  (m, +ov6) = r6
  m = integer_to_string(m, 4, D(), S())
  m = sprintf_d(m, STR(), 2147483647)
  t3.k7(k, res, h, ov3, ov6, strcmp(m, S(), STR()))

@unsafe def t3.k7(+k: U32, +res: U32, +h: U32, +ov3: U32, +ov6: U32, r7: Array<U32> & U32) -> St:
  (m, +c7) = r7
  +res1 = orb(orb(orb(res, U32.is_eq(ov3, 0)), U32.is_ne(ov6, 0)), U32.is_ne(c7, 0))
  t3.loop(4000n, (k - 2000 : U32), St{m, res1, h})

# Test 4: add_unsigned_integer
@unsafe def t4.loop(n: Nat, +i: U32, s: St) -> St:
  match n:
    case 0n:
      s
    case 1n+p:
      St{m, +res, +h} = s
      t4.loop.k1(i, p, res, h, put_u(m, i, D()))

@unsafe def t4.loop.k1(+i: U32, +p: Nat, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t4.loop.k2(i, p, res, h, put_u(m, (i + 1 : U32), E()))

@unsafe def t4.loop.k2(+i: U32, +p: Nat, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t4.loop.k3(i, p, res, h, addu(m, 4, D(), E(), D()))

@unsafe def t4.loop.k3(+i: U32, +p: Nat, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +ov) = r3
  m = unsigned_integer_to_string(m, 4, D(), S())
  t4.loop(p, (i + 1 : U32), fin_atoi(m, res, h, ov, (i + i + 1 : U32)))

@unsafe def t4(+k: U32, s: St) -> St:
  St{m, +res, +h} = s
  m = reset_arithm(m)
  t4.k1(k, res, h, put_u(m, 4294967295, D()))

@unsafe def t4.k1(+k: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t4.k2(k, res, h, unsigned_integer_from_string(m, 4, L_1(), E()))

@unsafe def t4.k2(+k: U32, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t4.k3(k, res, h, addu(m, 4, D(), E(), D()))

@unsafe def t4.k3(+k: U32, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +ov3) = r3
  t4.k4(k, res, h, ov3, put_u(m, (4294967295 - 4 : U32), D()))

@unsafe def t4.k4(+k: U32, +res: U32, +h: U32, +ov3: U32, r4: Array<U32> & U32) -> St:
  (m, o4) = r4
  t4.k5(k, res, h, ov3, put_u(m, 4, E()))

@unsafe def t4.k5(+k: U32, +res: U32, +h: U32, +ov3: U32, r5: Array<U32> & U32) -> St:
  (m, o5) = r5
  t4.k6(k, res, h, ov3, addu(m, 4, D(), E(), D()))

@unsafe def t4.k6(+k: U32, +res: U32, +h: U32, +ov3: U32, r6: Array<U32> & U32) -> St:
  (m, +ov6) = r6
  m = unsigned_integer_to_string(m, 4, D(), S())
  m = sprintf_u(m, STR(), 4294967295)
  t4.k7(k, res, h, ov3, ov6, strcmp(m, S(), STR()))

@unsafe def t4.k7(+k: U32, +res: U32, +h: U32, +ov3: U32, +ov6: U32, r7: Array<U32> & U32) -> St:
  (m, +c7) = r7
  +res1 = orb(orb(orb(res, U32.is_eq(ov3, 0)), U32.is_ne(ov6, 0)), U32.is_ne(c7, 0))
  t4.loop(4000n, k, St{m, res1, h})

# Test 5: subtract_integer
@unsafe def t5.loop(n: Nat, +i: U32, s: St) -> St:
  match n:
    case 0n:
      s
    case 1n+p:
      St{m, +res, +h} = s
      t5.loop.k1(i, p, res, h, put_d(m, i, D()))

@unsafe def t5.loop.k1(+i: U32, +p: Nat, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t5.loop.k2(i, p, res, h, put_d(m, (10 - i : U32), E()))

@unsafe def t5.loop.k2(+i: U32, +p: Nat, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t5.loop.k3(i, p, res, h, subtract_integer(m, 4, D(), E(), D()))

@unsafe def t5.loop.k3(+i: U32, +p: Nat, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +ov) = r3
  m = integer_to_string(m, 4, D(), S())
  t5.loop(p, (i + 1 : U32), fin_atoi(m, res, h, ov, (i + i - 10 : U32)))

@unsafe def t5(+k: U32, s: St) -> St:
  St{m, +res, +h} = s
  m = reset_arithm(m)
  t5.k1(k, res, h, put_d(m, 2147483648, D()))

@unsafe def t5.k1(+k: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t5.k2(k, res, h, integer_from_string(m, 4, L_1(), E()))

@unsafe def t5.k2(+k: U32, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t5.k3(k, res, h, subtract_integer(m, 4, D(), E(), D()))

@unsafe def t5.k3(+k: U32, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +ov3) = r3
  t5.k4(k, res, h, ov3, put_d(m, (2147483648 + 4 : U32), D()))

@unsafe def t5.k4(+k: U32, +res: U32, +h: U32, +ov3: U32, r4: Array<U32> & U32) -> St:
  (m, o4) = r4
  t5.k5(k, res, h, ov3, put_d(m, 4, E()))

@unsafe def t5.k5(+k: U32, +res: U32, +h: U32, +ov3: U32, r5: Array<U32> & U32) -> St:
  (m, o5) = r5
  t5.k6(k, res, h, ov3, subtract_integer(m, 4, D(), E(), D()))

@unsafe def t5.k6(+k: U32, +res: U32, +h: U32, +ov3: U32, r6: Array<U32> & U32) -> St:
  (m, +ov6) = r6
  m = integer_to_string(m, 4, D(), S())
  m = sprintf_d(m, STR(), 2147483648)
  t5.k7(k, res, h, ov3, ov6, strcmp(m, S(), STR()))

@unsafe def t5.k7(+k: U32, +res: U32, +h: U32, +ov3: U32, +ov6: U32, r7: Array<U32> & U32) -> St:
  (m, +c7) = r7
  +res1 = orb(orb(orb(res, U32.is_eq(ov3, 0)), U32.is_ne(ov6, 0)), U32.is_ne(c7, 0))
  t5.loop(4000n, (k - 2000 : U32), St{m, res1, h})

# Test 6: subtract_unsigned_integer
@unsafe def t6.loop(n: Nat, +i: U32, s: St) -> St:
  match n:
    case 0n:
      s
    case 1n+p:
      St{m, +res, +h} = s
      t6.loop.k1(i, p, res, h, put_u(m, i, D()))

@unsafe def t6.loop.k1(+i: U32, +p: Nat, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t6.loop.k2(i, p, res, h, put_u(m, (i / 2 : U32), E()))

@unsafe def t6.loop.k2(+i: U32, +p: Nat, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t6.loop.k3(i, p, res, h, subu(m, 4, D(), E(), D()))

@unsafe def t6.loop.k3(+i: U32, +p: Nat, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +ov) = r3
  m = unsigned_integer_to_string(m, 4, D(), S())
  t6.loop(p, (i + 1 : U32), fin_atoi(m, res, h, ov, (i - i / 2 : U32)))

@unsafe def t6(+k: U32, s: St) -> St:
  St{m, +res, +h} = s
  m = reset_arithm(m)
  t6.k1(k, res, h, put_u(m, (4294967295 - 2 : U32), D()))

@unsafe def t6.k1(+k: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t6.k2(k, res, h, put_u(m, (4294967295 - 1 : U32), E()))

@unsafe def t6.k2(+k: U32, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t6.k3(k, res, h, subu(m, 4, D(), E(), D()))

@unsafe def t6.k3(+k: U32, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +ov3) = r3
  t6.k4(k, res, h, ov3, put_u(m, 4294967295, D()))

@unsafe def t6.k4(+k: U32, +res: U32, +h: U32, +ov3: U32, r4: Array<U32> & U32) -> St:
  (m, o4) = r4
  t6.k5(k, res, h, ov3, subu(m, 4, D(), D(), D()))

@unsafe def t6.k5(+k: U32, +res: U32, +h: U32, +ov3: U32, r6: Array<U32> & U32) -> St:
  (m, +ov6) = r6
  m = unsigned_integer_to_string(m, 4, D(), S())
  t6.k6(k, res, h, ov3, ov6, strcmp(m, S(), L_0()))

@unsafe def t6.k6(+k: U32, +res: U32, +h: U32, +ov3: U32, +ov6: U32, r7: Array<U32> & U32) -> St:
  (m, +c7) = r7
  +res1 = orb(orb(orb(res, U32.is_eq(ov3, 0)), U32.is_ne(ov6, 0)), U32.is_ne(c7, 0))
  t6.loop(4000n, k, St{m, res1, h})

# Test 7: multiply_integer
@unsafe def t7.loop(n: Nat, +i: U32, s: St) -> St:
  match n:
    case 0n:
      s
    case 1n+p:
      St{m, +res, +h} = s
      t7.loop.k1(i, p, res, h, put_d(m, i, D()))

@unsafe def t7.loop.k1(+i: U32, +p: Nat, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t7.loop.k2(i, p, res, h, put_d(m, (i + 1000 : U32), E()))

@unsafe def t7.loop.k2(+i: U32, +p: Nat, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t7.loop.k3(i, p, res, h, multiply_integer(m, 4, D(), E(), D()))

@unsafe def t7.loop.k3(+i: U32, +p: Nat, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +ov) = r3
  m = integer_to_string(m, 4, D(), S())
  t7.loop(p, (i + 1 : U32), fin_atoi(m, res, h, ov, (i * (i + 1000) : U32)))

@unsafe def t7(+k: U32, s: St) -> St:
  St{m, +res, +h} = s
  m = reset_arithm(m)
  t7.k1(k, res, h, put_d(m, 1073741824, D()))

@unsafe def t7.k1(+k: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t7.k2(k, res, h, integer_from_string(m, 4, L_2(), E()))

@unsafe def t7.k2(+k: U32, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t7.k3(k, res, h, multiply_integer(m, 4, D(), E(), D()))

@unsafe def t7.k3(+k: U32, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +ov3) = r3
  t7.k4(k, res, h, ov3, put_d(m, (0 - 1073741825 : U32), D()))

@unsafe def t7.k4(+k: U32, +res: U32, +h: U32, +ov3: U32, r4: Array<U32> & U32) -> St:
  (m, o4) = r4
  t7.k5(k, res, h, ov3, integer_from_string(m, 4, L_2(), E()))

@unsafe def t7.k5(+k: U32, +res: U32, +h: U32, +ov3: U32, r5: Array<U32> & U32) -> St:
  (m, o5) = r5
  t7.k6(k, res, h, ov3, multiply_integer(m, 4, D(), E(), D()))

@unsafe def t7.k6(+k: U32, +res: U32, +h: U32, +ov3: U32, r6: Array<U32> & U32) -> St:
  (m, +ov6) = r6
  t7.k7(k, res, h, ov3, ov6, put_d(m, 715827882, D()))

@unsafe def t7.k7(+k: U32, +res: U32, +h: U32, +ov3: U32, +ov6: U32, r7: Array<U32> & U32) -> St:
  (m, o7) = r7
  t7.k8(k, res, h, ov3, ov6, put_d(m, 3, E()))

@unsafe def t7.k8(+k: U32, +res: U32, +h: U32, +ov3: U32, +ov6: U32, r8: Array<U32> & U32) -> St:
  (m, o8) = r8
  t7.k9(k, res, h, ov3, ov6, multiply_integer(m, 4, D(), E(), D()))

@unsafe def t7.k9(+k: U32, +res: U32, +h: U32, +ov3: U32, +ov6: U32, r9: Array<U32> & U32) -> St:
  (m, +ov9) = r9
  m = integer_to_string(m, 4, D(), S())
  m = sprintf_d(m, STR(), 2147483646)
  t7.k10(k, res, h, ov3, ov6, ov9, strcmp(m, S(), STR()))

@unsafe def t7.k10(+k: U32, +res: U32, +h: U32, +ov3: U32, +ov6: U32, +ov9: U32, r10: Array<U32> & U32) -> St:
  (m, +c10) = r10
  t7.k11(k, res, h, ov3, ov6, ov9, c10, put_d(m, (0 - 1073741824 : U32), D()))

@unsafe def t7.k11(+k: U32, +res: U32, +h: U32, +ov3: U32, +ov6: U32, +ov9: U32, +c10: U32, r11: Array<U32> & U32) -> St:
  (m, o11) = r11
  t7.k12(k, res, h, ov3, ov6, ov9, c10, put_d(m, 2, E()))

@unsafe def t7.k12(+k: U32, +res: U32, +h: U32, +ov3: U32, +ov6: U32, +ov9: U32, +c10: U32, r12: Array<U32> & U32) -> St:
  (m, o12) = r12
  t7.k13(k, res, h, ov3, ov6, ov9, c10, multiply_integer(m, 4, D(), E(), D()))

@unsafe def t7.k13(+k: U32, +res: U32, +h: U32, +ov3: U32, +ov6: U32, +ov9: U32, +c10: U32, r13: Array<U32> & U32) -> St:
  (m, +ov13) = r13
  m = integer_to_string(m, 4, D(), S())
  m = sprintf_d(m, STR(), 2147483648)
  t7.k14(k, res, h, ov3, ov6, ov9, c10, ov13, strcmp(m, S(), STR()))

@unsafe def t7.k14(+k: U32, +res: U32, +h: U32, +ov3: U32, +ov6: U32, +ov9: U32, +c10: U32, +ov13: U32, r14: Array<U32> & U32) -> St:
  (m, +c14) = r14
  +res1 = orb(orb(orb(orb(orb(orb(res, U32.is_eq(ov3, 0)), U32.is_eq(ov6, 0)), U32.is_ne(ov9, 0)),
    U32.is_ne(c10, 0)), U32.is_ne(ov13, 0)), U32.is_ne(c14, 0))
  t7.loop(4000n, (k - 2000 : U32), St{m, res1, h})

# Test 8: multiply_unsigned_integer
@unsafe def t8.loop(n: Nat, +i: U32, s: St) -> St:
  match n:
    case 0n:
      s
    case 1n+p:
      St{m, +res, +h} = s
      t8.loop.k1(i, p, res, h, put_u(m, i, D()))

@unsafe def t8.loop.k1(+i: U32, +p: Nat, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t8.loop.k2(i, p, res, h, put_u(m, (i / 2 : U32), E()))

@unsafe def t8.loop.k2(+i: U32, +p: Nat, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t8.loop.k3(i, p, res, h, mulu(m, 4, D(), E(), D()))

@unsafe def t8.loop.k3(+i: U32, +p: Nat, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +ov) = r3
  m = unsigned_integer_to_string(m, 4, D(), S())
  t8.loop(p, (i + 1 : U32), fin_atoi(m, res, h, ov, (i * (i / 2) : U32)))

@unsafe def t8(+k: U32, s: St) -> St:
  St{m, +res, +h} = s
  m = reset_arithm(m)
  t8.k1(k, res, h, put_u(m, 858993460, D()))

@unsafe def t8.k1(+k: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t8.k2(k, res, h, put_u(m, 5, E()))

@unsafe def t8.k2(+k: U32, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t8.k3(k, res, h, mulu(m, 4, D(), E(), D()))

@unsafe def t8.k3(+k: U32, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +ov3) = r3
  t8.k4(k, res, h, ov3, put_u(m, 2147483647, D()))

@unsafe def t8.k4(+k: U32, +res: U32, +h: U32, +ov3: U32, r4: Array<U32> & U32) -> St:
  (m, o4) = r4
  t8.k5(k, res, h, ov3, put_u(m, 2, E()))

@unsafe def t8.k5(+k: U32, +res: U32, +h: U32, +ov3: U32, r5: Array<U32> & U32) -> St:
  (m, o5) = r5
  t8.k6(k, res, h, ov3, mulu(m, 4, D(), E(), D()))

@unsafe def t8.k6(+k: U32, +res: U32, +h: U32, +ov3: U32, r6: Array<U32> & U32) -> St:
  (m, +ov6) = r6
  m = unsigned_integer_to_string(m, 4, D(), S())
  m = sprintf_u(m, STR(), 4294967294)
  t8.k7(k, res, h, ov3, ov6, strcmp(m, S(), STR()))

@unsafe def t8.k7(+k: U32, +res: U32, +h: U32, +ov3: U32, +ov6: U32, r7: Array<U32> & U32) -> St:
  (m, +c7) = r7
  +res1 = orb(orb(orb(res, U32.is_eq(ov3, 0)), U32.is_ne(ov6, 0)), U32.is_ne(c7, 0))
  t8.loop(4000n, k, St{m, res1, h})

# Test 9: divide_integer, into d and into e
@unsafe def t9.loop(n: Nat, +i: U32, s: St) -> St:
  match n:
    case 0n:
      s
    case 1n+p:
      St{m, +res, +h} = s
      +q = I32.div((0 - i : U32), 20)
      +dv = Bool.pick(U32, I32.is_neg(i), (q + 1 : U32), (q - 1 : U32))
      +want = I32.div(i, dv)
      t9.loop.k1(i, p, res, h, dv, want, put_d(m, i, D()))

@unsafe def t9.loop.k1(+i: U32, +p: Nat, +res: U32, +h: U32, +dv: U32, +want: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t9.loop.k2(i, p, res, h, want, put_d(m, dv, E()))

@unsafe def t9.loop.k2(+i: U32, +p: Nat, +res: U32, +h: U32, +want: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t9.loop.k3(i, p, res, h, want, divide_integer(m, 4, D(), E(), D()))

@unsafe def t9.loop.k3(+i: U32, +p: Nat, +res: U32, +h: U32, +want: U32, r3: Array<U32> & U32) -> St:
  (m, +ov) = r3
  m = integer_to_string(m, 4, D(), S())
  t9.loop.k4(i, p, want, fin_atoi(m, res, h, ov, want))

@unsafe def t9.loop.k4(+i: U32, +p: Nat, +want: U32, x: St) -> St:
  St{m, +res2, +h2} = x
  t9.loop.k5(i, p, want, res2, h2, put_d(m, i, D()))

@unsafe def t9.loop.k5(+i: U32, +p: Nat, +want: U32, +res2: U32, +h2: U32, r4: Array<U32> & U32) -> St:
  (m, o4) = r4
  t9.loop.k6(i, p, want, res2, h2, divide_integer(m, 4, D(), E(), E()))

@unsafe def t9.loop.k6(+i: U32, +p: Nat, +want: U32, +res2: U32, +h2: U32, r5: Array<U32> & U32) -> St:
  (m, +ov5) = r5
  m = integer_to_string(m, 4, E(), S())
  t9.loop(p, (i + 1 : U32), fin_atoi(m, res2, h2, ov5, want))

@unsafe def t9(+k: U32, s: St) -> St:
  St{m, +res, +h} = s
  m = reset_arithm(m)
  t9.k1(k, res, h, integer_from_string(m, 4, L_10(), D()))

@unsafe def t9.k1(+k: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t9.k2(k, res, h, integer_from_string(m, 4, L_0(), E()))

@unsafe def t9.k2(+k: U32, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t9.k3(k, res, h, divide_integer(m, 4, D(), E(), D()))

@unsafe def t9.k3(+k: U32, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +ov3) = r3
  t9.loop(4000n, (k - 2000 : U32), St{m, orb(res, U32.is_eq(ov3, 0)), h})

# Test 10: divide_unsigned_integer
@unsafe def t10.loop(n: Nat, +i: U32, s: St) -> St:
  match n:
    case 0n:
      s
    case 1n+p:
      St{m, +res, +h} = s
      +dv = (i / 20 + 1 : U32)
      t10.loop.k1(i, p, res, h, dv, put_u(m, i, D()))

@unsafe def t10.loop.k1(+i: U32, +p: Nat, +res: U32, +h: U32, +dv: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t10.loop.k2(i, p, res, h, dv, put_u(m, dv, E()))

@unsafe def t10.loop.k2(+i: U32, +p: Nat, +res: U32, +h: U32, +dv: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t10.loop.k3(i, p, res, h, dv, divu(m, 4, D(), E(), D()))

@unsafe def t10.loop.k3(+i: U32, +p: Nat, +res: U32, +h: U32, +dv: U32, r3: Array<U32> & U32) -> St:
  (m, +ov) = r3
  m = unsigned_integer_to_string(m, 4, D(), S())
  t10.loop(p, (i + 1 : U32), fin_atoi(m, res, h, ov, (i / dv : U32)))

@unsafe def t10(+k: U32, s: St) -> St:
  St{m, +res, +h} = s
  m = reset_arithm(m)
  t10.k1(k, res, h, unsigned_integer_from_string(m, 4, L_10(), D()))

@unsafe def t10.k1(+k: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t10.k2(k, res, h, unsigned_integer_from_string(m, 4, L_0(), E()))

@unsafe def t10.k2(+k: U32, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t10.k3(k, res, h, divu(m, 4, D(), E(), D()))

@unsafe def t10.k3(+k: U32, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +ov3) = r3
  t10.loop(4000n, k, St{m, orb(res, U32.is_eq(ov3, 0)), h})

# Test 11: unsigned_integer_remainder
@unsafe def t11.loop(n: Nat, +i: U32, s: St) -> St:
  match n:
    case 0n:
      s
    case 1n+p:
      St{m, +res, +h} = s
      +dv = (i / 20 + 1 : U32)
      t11.loop.k1(i, p, res, h, dv, put_u(m, i, D()))

@unsafe def t11.loop.k1(+i: U32, +p: Nat, +res: U32, +h: U32, +dv: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t11.loop.k2(i, p, res, h, dv, put_u(m, dv, E()))

@unsafe def t11.loop.k2(+i: U32, +p: Nat, +res: U32, +h: U32, +dv: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t11.loop.k3(i, p, res, h, dv, remainder(m, 4, D(), E(), D()))

@unsafe def t11.loop.k3(+i: U32, +p: Nat, +res: U32, +h: U32, +dv: U32, r3: Array<U32> & U32) -> St:
  (m, +ov) = r3
  m = unsigned_integer_to_string(m, 4, D(), S())
  t11.loop(p, (i + 1 : U32), fin_atoi(m, res, h, ov, (i % dv : U32)))

@unsafe def t11(+k: U32, s: St) -> St:
  St{m, +res, +h} = s
  m = reset_arithm(m)
  t11.k1(k, res, h, unsigned_integer_from_string(m, 4, L_10(), D()))

@unsafe def t11.k1(+k: U32, +res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t11.k2(k, res, h, unsigned_integer_from_string(m, 4, L_0(), E()))

@unsafe def t11.k2(+k: U32, +res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, o2) = r2
  t11.k3(k, res, h, remainder(m, 4, D(), E(), D()))

@unsafe def t11.k3(+k: U32, +res: U32, +h: U32, r3: Array<U32> & U32) -> St:
  (m, +ov3) = r3
  t11.loop(4000n, k, St{m, orb(res, U32.is_eq(ov3, 0)), h})

# reset_str_arithm on the state
@unsafe def reset_st(s: St) -> St:
  St{m, +res, +h} = s
  St{reset_arithm(m), res, h}

# Tests 12 to 15: shifts (unsigned right, signed right, unsigned left,
# signed left)
@unsafe def t12(s: St) -> St:
  s = reset_st(s)
  s = sh_case(False{}, False{}, L_1348(), 0, 0, L_1348(), s)
  s = sh_case(False{}, False{}, L_1348(), 32, 1, L_0(), s)
  s = sh_case(False{}, False{}, L_1348(), 8, 1, L_5(), s)
  s = sh_case(False{}, False{}, L_134890(), 13, 1, L_16(), s)
  sh_case(True{}, False{}, L_134890(), (0 - 13 : U32), 1, L_16(), s)

@unsafe def t13(s: St) -> St:
  s = reset_st(s)
  s = sh_case(False{}, True{}, L_1348(), 0, 0, L_1348(), s)
  s = sh_case(False{}, True{}, L_1348(), 32, 1, L_0(), s)
  s = sh_case(False{}, True{}, L_1348(), 8, 1, L_5(), s)
  s = sh_case(False{}, True{}, L_134890(), 13, 1, L_16(), s)
  s = sh_case(True{}, True{}, L_134890(), (0 - 13 : U32), 1, L_16(), s)
  s = sh_case(False{}, True{}, L_m1348(), 0, 0, L_m1348(), s)
  s = sh_case(False{}, True{}, L_m1348(), 32, 1, L_m1(), s)
  s = sh_case(False{}, True{}, L_m1348(), 8, 1, L_m6(), s)
  s = sh_case(False{}, True{}, L_m134890(), 13, 1, L_m17(), s)
  sh_case(True{}, True{}, L_m134890(), (0 - 13 : U32), 1, L_m17(), s)

@unsafe def t14(s: St) -> St:
  s = reset_st(s)
  s = sh_case(True{}, False{}, L_1348(), 0, 0, L_1348(), s)
  s = sh_ov_case(True{}, False{}, L_1348(), 22, s)
  s = sh_case(True{}, False{}, L_1348(), 8, 0, L_345088(), s)
  s = sh_case(True{}, False{}, L_134890(), 13, 0, L_1105018880(), s)
  sh_case(False{}, False{}, L_134890(), (0 - 13 : U32), 0, L_1105018880(), s)

@unsafe def t15(s: St) -> St:
  s = reset_st(s)
  s = sh_case(True{}, True{}, L_1348(), 0, 0, L_1348(), s)
  s = sh_ov_case(True{}, True{}, L_1348(), 21, s)
  s = sh_case(True{}, True{}, L_1348(), 8, 0, L_345088(), s)
  s = sh_case(True{}, True{}, L_134890(), 13, 0, L_1105018880(), s)
  s = sh_case(False{}, True{}, L_134890(), (0 - 13 : U32), 0, L_1105018880(), s)
  s = sh_case(True{}, True{}, L_m1348(), 0, 0, L_m1348(), s)
  s = sh_ov_case(True{}, True{}, L_m1348(), 21, s)
  s = sh_case(True{}, True{}, L_m1348(), 8, 0, L_m345088(), s)
  s = sh_case(True{}, True{}, L_m134890(), 13, 0, L_m1105018880(), s)
  sh_case(False{}, True{}, L_m134890(), (0 - 13 : U32), 0, L_m1105018880(), s)

# Tests 16 to 27: comparisons (eq, ne, gt, lt, ge, le; signed, unsigned)
@unsafe def t16_27(s: St) -> St:
  s = reset_st(s)
  s = cmp_case(Eq{}, True{}, L_m10(), L_1348(), 0, s)
  s = cmp_case(Eq{}, True{}, L_m1348(), L_m1348(), 1, s)
  s = reset_st(s)
  s = cmp_case(Eq{}, False{}, L_10(), L_1348(), 0, s)
  s = cmp_case(Eq{}, False{}, L_1348(), L_1348(), 1, s)
  s = reset_st(s)
  s = cmp_case(Ne{}, True{}, L_m10(), L_1348(), 1, s)
  s = cmp_case(Ne{}, True{}, L_m1348(), L_m1348(), 0, s)
  s = reset_st(s)
  s = cmp_case(Ne{}, False{}, L_10(), L_1348(), 1, s)
  s = cmp_case(Ne{}, False{}, L_1348(), L_1348(), 0, s)
  s = reset_st(s)
  s = cmp_case(Gt{}, True{}, L_m10(), L_1348(), 0, s)
  s = cmp_case(Gt{}, True{}, L_m1348(), L_m1348(), 0, s)
  s = cmp_case(Gt{}, True{}, L_m1000000(), L_m1348(), 0, s)
  s = cmp_case(Gt{}, True{}, L_1000000(), L_1348(), 1, s)
  s = reset_st(s)
  s = cmp_case(Gt{}, False{}, L_10(), L_1348(), 0, s)
  s = cmp_case(Gt{}, False{}, L_1348(), L_1348(), 0, s)
  s = cmp_case(Gt{}, False{}, L_1000000(), L_1348(), 1, s)
  s = reset_st(s)
  s = cmp_case(Lt{}, True{}, L_m10(), L_1348(), 1, s)
  s = cmp_case(Lt{}, True{}, L_m1348(), L_m1348(), 0, s)
  s = cmp_case(Lt{}, True{}, L_m1000000(), L_m1348(), 1, s)
  s = cmp_case(Lt{}, True{}, L_1000000(), L_1348(), 0, s)
  s = reset_st(s)
  s = cmp_case(Lt{}, False{}, L_10(), L_1348(), 1, s)
  s = cmp_case(Lt{}, False{}, L_1348(), L_1348(), 0, s)
  s = cmp_case(Lt{}, False{}, L_1000000(), L_1348(), 0, s)
  s = reset_st(s)
  s = cmp_case(Ge{}, True{}, L_m10(), L_1348(), 0, s)
  s = cmp_case(Ge{}, True{}, L_m1348(), L_m1348(), 1, s)
  s = cmp_case(Ge{}, True{}, L_m1000000(), L_m1348(), 0, s)
  s = cmp_case(Ge{}, True{}, L_1000000(), L_1348(), 1, s)
  s = reset_st(s)
  s = cmp_case(Ge{}, False{}, L_10(), L_1348(), 0, s)
  s = cmp_case(Ge{}, False{}, L_1348(), L_1348(), 1, s)
  s = cmp_case(Ge{}, False{}, L_1000000(), L_1348(), 1, s)
  s = reset_st(s)
  s = cmp_case(Le{}, True{}, L_m10(), L_1348(), 1, s)
  s = cmp_case(Le{}, True{}, L_m1348(), L_m1348(), 1, s)
  s = cmp_case(Le{}, True{}, L_m1000000(), L_m1348(), 1, s)
  s = cmp_case(Le{}, True{}, L_1000000(), L_1348(), 0, s)
  s = reset_st(s)
  s = cmp_case(Le{}, False{}, L_10(), L_1348(), 1, s)
  s = cmp_case(Le{}, False{}, L_1348(), L_1348(), 1, s)
  cmp_case(Le{}, False{}, L_1000000(), L_1348(), 0, s)

# Test 28: change_unsigned_integer_size
@unsafe def t28(s: St) -> St:
  St{m, +res, +h} = s
  m = reset_arithm(m)
  t28.k1(res, h, unsigned_integer_from_string(m, 4, L_70000(), D()))

@unsafe def t28.k1(+res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t28.k2(res, h, change_unsigned_integer_size(m, 4, D(), 2, D()))

@unsafe def t28.k2(+res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, +ov2) = r2
  t28.k3(res, h, ov2, unsigned_integer_from_string(m, 4, L_30000(), D()))

@unsafe def t28.k3(+res: U32, +h: U32, +ov2: U32, r3: Array<U32> & U32) -> St:
  (m, o3) = r3
  t28.k4(res, h, ov2, change_unsigned_integer_size(m, 4, D(), 2, D()))

@unsafe def t28.k4(+res: U32, +h: U32, +ov2: U32, r4: Array<U32> & U32) -> St:
  (m, +ov4) = r4
  m = integer_to_string(m, 2, D(), S())
  t28.k5(res, h, ov2, or_cmp(U32.is_ne(ov4, 0), S(), L_30000(), m))

@unsafe def t28.k5(+res: U32, +h: U32, +ov2: U32, r5: Array<U32> & U32) -> St:
  (m, +b5) = r5
  t28.k6(res, h, ov2, b5, unsigned_integer_from_string(m, 4, L_11230000(), G()))

@unsafe def t28.k6(+res: U32, +h: U32, +ov2: U32, +b5: U32, r6: Array<U32> & U32) -> St:
  (m, o6) = r6
  t28.k7(res, h, ov2, b5, change_unsigned_integer_size(m, 4, G(), 6, G()))

@unsafe def t28.k7(+res: U32, +h: U32, +ov2: U32, +b5: U32, r7: Array<U32> & U32) -> St:
  (m, +ov7) = r7
  m = integer_to_string(m, 6, G(), S())
  t28.k8(res, h, ov2, b5, or_cmp(U32.is_ne(ov7, 0), S(), L_11230000(), m))

@unsafe def t28.k8(+res: U32, +h: U32, +ov2: U32, +b5: U32, r8: Array<U32> & U32) -> St:
  (m, +b8) = r8
  St{m, U32.or(U32.or(orb(res, U32.is_eq(ov2, 0)), b5), b8), h}

# Test 29: change_integer_size
@unsafe def t29(s: St) -> St:
  St{m, +res, +h} = s
  m = reset_arithm(m)
  t29.k1(res, h, integer_from_string(m, 4, L_40000(), D()))

@unsafe def t29.k1(+res: U32, +h: U32, r1: Array<U32> & U32) -> St:
  (m, o1) = r1
  t29.k2(res, h, change_integer_size(m, 4, D(), 2, D()))

@unsafe def t29.k2(+res: U32, +h: U32, r2: Array<U32> & U32) -> St:
  (m, +ov2) = r2
  t29.k3(res, h, ov2, integer_from_string(m, 4, L_m33000(), D()))

@unsafe def t29.k3(+res: U32, +h: U32, +ov2: U32, r3: Array<U32> & U32) -> St:
  (m, o3) = r3
  t29.k4(res, h, ov2, change_integer_size(m, 4, D(), 2, D()))

@unsafe def t29.k4(+res: U32, +h: U32, +ov2: U32, r4: Array<U32> & U32) -> St:
  (m, +ov4) = r4
  t29.k5(res, h, ov2, ov4, integer_from_string(m, 4, L_30000(), D()))

@unsafe def t29.k5(+res: U32, +h: U32, +ov2: U32, +ov4: U32, r5: Array<U32> & U32) -> St:
  (m, o5) = r5
  t29.k6(res, h, ov2, ov4, change_integer_size(m, 4, D(), 2, D()))

@unsafe def t29.k6(+res: U32, +h: U32, +ov2: U32, +ov4: U32, r6: Array<U32> & U32) -> St:
  (m, +ov6) = r6
  m = integer_to_string(m, 2, D(), S())
  t29.k7(res, h, ov2, ov4, or_cmp(U32.is_ne(ov6, 0), S(), L_30000(), m))

@unsafe def t29.k7(+res: U32, +h: U32, +ov2: U32, +ov4: U32, r7: Array<U32> & U32) -> St:
  (m, +b7) = r7
  t29.k8(res, h, ov2, ov4, b7, integer_from_string(m, 4, L_m30000(), D()))

@unsafe def t29.k8(+res: U32, +h: U32, +ov2: U32, +ov4: U32, +b7: U32, r8: Array<U32> & U32) -> St:
  (m, o8) = r8
  t29.k9(res, h, ov2, ov4, b7, change_integer_size(m, 4, D(), 2, D()))

@unsafe def t29.k9(+res: U32, +h: U32, +ov2: U32, +ov4: U32, +b7: U32, r9: Array<U32> & U32) -> St:
  (m, +ov9) = r9
  m = integer_to_string(m, 2, D(), S())
  t29.k10(res, h, ov2, ov4, b7, or_cmp(U32.is_ne(ov9, 0), S(), L_m30000(), m))

@unsafe def t29.k10(+res: U32, +h: U32, +ov2: U32, +ov4: U32, +b7: U32, r10: Array<U32> & U32) -> St:
  (m, +b10) = r10
  t29.k11(res, h, ov2, ov4, b7, b10, integer_from_string(m, 4, L_11230000(), G()))

@unsafe def t29.k11(+res: U32, +h: U32, +ov2: U32, +ov4: U32, +b7: U32, +b10: U32, r11: Array<U32> & U32) -> St:
  (m, o11) = r11
  t29.k12(res, h, ov2, ov4, b7, b10, change_integer_size(m, 4, G(), 6, G()))

@unsafe def t29.k12(+res: U32, +h: U32, +ov2: U32, +ov4: U32, +b7: U32, +b10: U32, r12: Array<U32> & U32) -> St:
  (m, +ov12) = r12
  m = integer_to_string(m, 6, G(), S())
  t29.k13(res, h, ov2, ov4, b7, b10, or_cmp(U32.is_ne(ov12, 0), S(), L_11230000(), m))

@unsafe def t29.k13(+res: U32, +h: U32, +ov2: U32, +ov4: U32, +b7: U32, +b10: U32, r13: Array<U32> & U32) -> St:
  (m, +b13) = r13
  t29.k14(res, h, ov2, ov4, b7, b10, b13, integer_from_string(m, 4, L_m11230000(), G()))

@unsafe def t29.k14(+res: U32, +h: U32, +ov2: U32, +ov4: U32, +b7: U32, +b10: U32, +b13: U32, r14: Array<U32> & U32) -> St:
  (m, o14) = r14
  t29.k15(res, h, ov2, ov4, b7, b10, b13, change_integer_size(m, 4, G(), 6, G()))

@unsafe def t29.k15(+res: U32, +h: U32, +ov2: U32, +ov4: U32, +b7: U32, +b10: U32, +b13: U32, r15: Array<U32> & U32) -> St:
  (m, +ov15) = r15
  m = integer_to_string(m, 6, G(), S())
  t29.k16(res, h, ov2, ov4, b7, b10, b13, or_cmp(U32.is_ne(ov15, 0), S(), L_m11230000(), m))

@unsafe def t29.k16(+res: U32, +h: U32, +ov2: U32, +ov4: U32, +b7: U32, +b10: U32, +b13: U32, r16: Array<U32> & U32) -> St:
  (m, +b16) = r16
  St{m, U32.or(U32.or(U32.or(U32.or(orb(orb(res, U32.is_eq(ov2, 0)), U32.is_eq(ov4, 0)), b7), b10), b13), b16), h}

# Tests 30 to 35: or, and, not
@unsafe def t30_35(s: St) -> St:
  s = reset_st(s)
  s = bop_case(True{}, False{}, L_1348(), L_1348(), L_1348(), s)
  s = bop_case(True{}, False{}, L_1348(), L_0(), L_1348(), s)
  s = bop_case(True{}, False{}, L_1348(), L_4294967295(), L_4294967295(), s)
  s = bop_case(True{}, False{}, L_1348(), L_96(), L_1380(), s)
  s = reset_st(s)
  s = bop_case(True{}, True{}, L_1348(), L_1348(), L_1348(), s)
  s = bop_case(True{}, True{}, L_1348(), L_0(), L_1348(), s)
  s = bop_case(True{}, True{}, L_1348(), L_m1(), L_m1(), s)
  s = bop_case(True{}, True{}, L_1348(), L_96(), L_1380(), s)
  s = reset_st(s)
  s = bop_case(False{}, False{}, L_1348(), L_1348(), L_1348(), s)
  s = bop_case(False{}, False{}, L_1348(), L_0(), L_0(), s)
  s = bop_case(False{}, False{}, L_1348(), L_4294967295(), L_1348(), s)
  s = bop_case(False{}, False{}, L_1348(), L_96(), L_64(), s)
  s = reset_st(s)
  s = bop_case(False{}, True{}, L_1348(), L_1348(), L_1348(), s)
  s = bop_case(False{}, True{}, L_1348(), L_0(), L_0(), s)
  s = bop_case(False{}, True{}, L_1348(), L_m1(), L_1348(), s)
  s = bop_case(False{}, True{}, L_1348(), L_96(), L_64(), s)
  s = reset_st(s)
  s = not_case(False{}, L_1348(), L_4294965947(), s)
  s = not_case(False{}, L_0(), L_4294967295(), s)
  s = not_case(False{}, L_4294967295(), L_0(), s)
  s = reset_st(s)
  s = not_case(True{}, L_1348(), L_m1349(), s)
  s = not_case(True{}, L_0(), L_m1(), s)
  not_case(True{}, L_m1(), L_0(), s)

# ammunition_arithm_test: run k's loops start k later
@unsafe def arithm_test(+k: U32, s: St) -> St:
  s = t1(k, s)
  s = t2(k, s)
  s = t3(k, s)
  s = t4(k, s)
  s = t5(k, s)
  s = t6(k, s)
  s = t7(k, s)
  s = t8(k, s)
  s = t9(k, s)
  s = t10(k, s)
  s = t11(k, s)
  s = t12(s)
  s = t13(s)
  s = t14(s)
  s = t15(s)
  s = t16_27(s)
  s = t28(s)
  s = t29(s)
  t30_35(s)

# Runs
# ----

# a string literal written at a, then a 0
@unsafe def put(s: String, +a: U32, m: Array<U32>) -> Array<U32>:
  match s:
    case SNil{}:
      m[a] <- 0
    case SCon{c, t}:
      put(t, (a + 1 : U32), m[a] <- Char.to_u32(c))

# the literals written at their slots, each ended by a 0
@unsafe def lits(m: Array<U32>) -> Array<U32>:
  m = put("-2147483649", 256, m)
  m = put("2147483648", 272, m)
  m = put("4294967296", 288, m)
  m = put("1", 304, m)
  m = put("0", 320, m)
  m = put("2", 336, m)
  m = put("10", 352, m)
  m = put("1348", 368, m)
  m = put("134890", 384, m)
  m = put("-1348", 400, m)
  m = put("-134890", 416, m)
  m = put("-10", 432, m)
  m = put("-1000000", 448, m)
  m = put("1000000", 464, m)
  m = put("70000", 480, m)
  m = put("30000", 496, m)
  m = put("11230000", 512, m)
  m = put("40000", 528, m)
  m = put("-33000", 544, m)
  m = put("-30000", 560, m)
  m = put("-11230000", 576, m)
  m = put("4294967295", 592, m)
  m = put("96", 608, m)
  m = put("-1", 624, m)
  m = put("5", 640, m)
  m = put("16", 656, m)
  m = put("-6", 672, m)
  m = put("-17", 688, m)
  m = put("345088", 704, m)
  m = put("1105018880", 720, m)
  m = put("-345088", 736, m)
  m = put("-1105018880", 752, m)
  m = put("1380", 768, m)
  m = put("64", 784, m)
  m = put("4294965947", 800, m)
  m = put("-1349", 816, m)
  m

# run k: ammunition_result = bits_test() | arithm_test(), folded into the hash
@unsafe def runs(n: Nat, +k: U32, +h: U32, m: Array<U32>) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.k1(k, h, p, bits_test(m))

@unsafe def runs.k1(+k: U32, +h: U32, +p: Nat, r1: Array<U32> & U32) -> U32:
  (m, +rb) = r1
  runs.k2(k, p, rb, arithm_test(k, St{m, 0, h}))

@unsafe def runs.k2(+k: U32, +p: Nat, +rb: U32, s: St) -> U32:
  St{m, +ra, +h2} = s
  runs(p, (k + 1 : U32), fold(h2, U32.or(U32.or(0, rb), ra)), m)

@unsafe def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, lits(Array.new(U32, 10n, 0))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(240n, List.length(&1, String, args))))
