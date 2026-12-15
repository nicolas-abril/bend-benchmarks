# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's cubic (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/cubic/cubic.c, from MiBench's basicmath_small, with the part
# of its wcclibm.c that cubic uses: Sun's fdlibm float acos, sqrt, cos, pow
# and helpers); deviations in tacle/README.md.
# Licence: MIT for this port. cubic.c is "FREE with no restrictions" (public
# domain by Ross Cottrell); the library it ports
# (tacle/reference/cubic/wcclibm.c) carries this notice:
#   Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
#   Developed at SunPro, a Sun Microsystems, Inc. business.
#   Permission to use, copy, modify, and distribute this
#   software is freely granted, provided that this notice
#   is preserved.
#
# cubic: solves cubic equations a x^3 + b x^2 + c x + d = 0 in float by
# Cardano's method (solveCubic): three real roots from acos and three
# cosines, or one from powf(.., 1/3). One run solves TACLeBench's 4 fixed
# equations and its 875-equation grid (a = 1, 3, .., 9; b = 10, 8, .., 2;
# c = 5, 6.5, .., 14; d = -1, -3, .., -9, all stepped in float), with every d
# lowered by e = (k mod 1000) * 0.001 on run k. All the maths is
# TACLeBench's own single-precision library, which reads and writes float
# bits (F32.bits, F32.of_bits) where the C uses GET/SET_FLOAT_WORD. Prints
# the run count, the total number of solutions and a hash of every solve's
# solution count and three roots (cubic_x, h = h * 31 + value, floats as
# their bits). RUNS is 16,000 times the number of command-line words (1 with
# no arguments).

import Base

# C ints and float bits (from tacle/helpers.bend)
# ----------------------

def I32.flip(+a: U32) -> U32:
  U32.xor(a, 2147483648)

def I32.is_neg(+a: U32) -> Bool:
  U32.is_ne(U32.and(a, 2147483648), 0)

def I32.is_lt(+a: U32, +b: U32) -> Bool:
  U32.is_lt(I32.flip(a), I32.flip(b))

def I32.is_gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(I32.flip(a), I32.flip(b))

# a >> n as C ints (arithmetic)
def I32.asr(+a: U32, +n: Nat) -> U32:
  Bool.pick(U32, I32.is_neg(a), U32.not(U32.shrn(U32.not(a), n)), U32.shrn(a, n))

# (float) a
def I32.to_f32(+a: U32) -> F32:
  Bool.pick(F32, I32.is_neg(a), F32.neg(U32.to_f32((0 - a : U32))), U32.to_f32(a))

# (int) x: truncates toward zero
def I32.of_f32(+x: F32) -> U32:
  Bool.pick(U32, F32.is_lt(x, 0.0), (0 - F32.to_u32(F32.neg(x)) : U32), F32.to_u32(x))

# SET_FLOAT_WORD; F32.bits(x) is GET_FLOAT_WORD
def F32.of_bits(u: U32) -> F32:
  U32{w} = u
  F32{w}

# wcclibm (fdlibm's float functions, as TACLeBench carries them)
# --------
# Constants are written as their C literals (hex in comments). An `if`
# that returns or branches is a match on a Bool in a helper def (named
# function.test), a conditional assignment a Bool.pick.

# s_fabsf.c
def fabsf(+x: F32) -> F32:
  F32.of_bits((F32.bits(x) .&. 2147483647 : U32))

def kernel_cosf.qx(+x: F32, +y: F32, +z: F32, +r: F32, +qx: F32) -> F32:
  +hz = (0.5 * z - qx : F32)
  +a = (1.0 - qx : F32)
  (a - (hz - (z * r - x * y)) : F32)

# if x > 0.78125 (0x3f480000) qx = 0.28125 else qx = x/4 (ix - 0x01000000)
def kernel_cosf.big(+x: F32, +y: F32, +ix: U32, +z: F32, +r: F32, big: Bool) -> F32:
  match big:
    case True{}:
      kernel_cosf.qx(x, y, z, r, 0.28125)
    case False{}:
      kernel_cosf.qx(x, y, z, r, F32.of_bits((ix - 16777216 : U32)))

# if |x| < 0.3 (0x3e99999a)
def kernel_cosf.small(+x: F32, +y: F32, +ix: U32, +z: F32, +r: F32, small: Bool) -> F32:
  match small:
    case True{}:
      (1.0 - (0.5 * z - (z * r - x * y)) : F32)
    case False{}:
      kernel_cosf.big(x, y, ix, z, r, U32.is_gt(ix, 1061683200))

# C1 .. C6: 0x3d2aaaab, 0xbab60b61, 0x37d00d01, 0xb493f27c, 0x310f74f6, 0xad47d74e
def kernel_cosf.poly(+x: F32, +y: F32, +ix: U32) -> F32:
  +z = (x * x : F32)
  +r = (z * (4.1666667908e-02 + z * (F32.neg(1.3888889225e-03) + z * (2.4801587642e-05 + z * (F32.neg(2.7557314297e-07) + z * (2.0875723372e-09 + z * F32.neg(1.1359647598e-11)))))) : F32)
  kernel_cosf.small(x, y, ix, z, r, U32.is_lt(ix, 1050253722))

def kernel_cosf.int(+x: F32, +y: F32, +ix: U32, zero: Bool) -> F32:
  match zero:
    case True{}:
      1.0
    case False{}:
      kernel_cosf.poly(x, y, ix)

# if x < 2**27 (0x32000000): if (int)x == 0 return one
def kernel_cosf.tiny(+x: F32, +y: F32, +ix: U32, tiny: Bool) -> F32:
  match tiny:
    case True{}:
      kernel_cosf.int(x, y, ix, U32.is_eq(I32.of_f32(x), 0))
    case False{}:
      kernel_cosf.poly(x, y, ix)

# k_cosf.c: cos(x + y) for |x| ~<= pi/4, y the tail of x
def kernel_cosf(+x: F32, +y: F32) -> F32:
  +ix = (F32.bits(x) .&. 2147483647 : U32)
  kernel_cosf.tiny(x, y, ix, U32.is_lt(ix, 838860800))

# S1: 0xbe2aaaab; half: 0x3f000000
def kernel_sinf.fin(+x: F32, +y: F32, +z: F32, +v: F32, +r: F32, iy0: Bool) -> F32:
  match iy0:
    case True{}:
      (x + v * (F32.neg(1.6666667163e-01) + z * r) : F32)
    case False{}:
      (x - ((z * (5.0000000000e-01 * y - v * r) - y) - v * F32.neg(1.6666667163e-01)) : F32)

# S2 .. S6: 0x3c088889, 0xb9500d01, 0x3638ef1b, 0xb2d72f34, 0x2f2ec9d3
def kernel_sinf.poly(+x: F32, +y: F32, +iy: U32) -> F32:
  +z = (x * x : F32)
  +v = (z * x : F32)
  +r = (8.3333337680e-03 + z * (F32.neg(1.9841270114e-04) + z * (2.7557314297e-06 + z * (F32.neg(2.5050759689e-08) + z * 1.5896910177e-10))) : F32)
  kernel_sinf.fin(x, y, z, v, r, U32.is_eq(iy, 0))

def kernel_sinf.int(+x: F32, +y: F32, +iy: U32, zero: Bool) -> F32:
  match zero:
    case True{}:
      x
    case False{}:
      kernel_sinf.poly(x, y, iy)

# if |x| < 2**-27 (0x32000000): if (int)x == 0 return x
def kernel_sinf.tiny(+x: F32, +y: F32, +iy: U32, tiny: Bool) -> F32:
  match tiny:
    case True{}:
      kernel_sinf.int(x, y, iy, U32.is_eq(I32.of_f32(x), 0))
    case False{}:
      kernel_sinf.poly(x, y, iy)

# k_sinf.c: sin(x + y) for |x| ~<= pi/4, y the tail of x, iy = 0 if y is 0
def kernel_sinf(+x: F32, +y: F32, +iy: U32) -> F32:
  +ix = (F32.bits(x) .&. 2147483647 : U32)
  kernel_sinf.tiny(x, y, iy, U32.is_lt(ix, 838860800))

# e_rem_pio2f.c: x rem pi/2, as n and y[0] + y[1]
type Rem is Data:
  Rem{n: U32, y0: F32, y1: F32}

# npio2_hw: the 32 multiples of pi/2 (single precision, last 8 bits 0), the
# C's table, into an Array<U32> once
def npio2_hw() -> List<U32>:
  [1070141184, 1078529792, 1083624192, 1086918400, 1090212608, 1092012800,
   1093659904, 1095307008, 1096954112, 1098601216, 1099577856, 1100401408,
   1101224960, 1102048512, 1102872064, 1103695616, 1104519168, 1105342720,
   1106166272, 1106989824, 1107554816, 1107966464, 1108378368, 1108790016,
   1109201920, 1109613568, 1110025472, 1110437120, 1110849024, 1111260672,
   1111672576, 1112084224]

def npio2_hw.load(xs: List<U32>, +i: U32, a: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      a
    case Con{x, t}:
      npio2_hw.load(t, (i + 1 : U32), a[i] <- x)

def rem_pio2f.one.pos(+z: F32, ok: Bool) -> Rem:
  match ok:
    case True{}:
      +y0 = (z - 1.0804334124e-05 : F32)
      Rem{1, y0, ((z - y0) - 1.0804334124e-05 : F32)}
    case False{}:
      +z2 = (z - 1.0804273188e-05 : F32)
      +y0 = (z2 - 6.0770999344e-11 : F32)
      Rem{1, y0, ((z2 - y0) - 6.0770999344e-11 : F32)}

def rem_pio2f.one.neg(+z: F32, ok: Bool) -> Rem:
  match ok:
    case True{}:
      +y0 = (z + 1.0804334124e-05 : F32)
      Rem{4294967295, y0, ((z - y0) + 1.0804334124e-05 : F32)}
    case False{}:
      +z2 = (z + 1.0804273188e-05 : F32)
      +y0 = (z2 + 6.0770999344e-11 : F32)
      Rem{4294967295, y0, ((z2 - y0) + 6.0770999344e-11 : F32)}

# pio2_1 0x3fc90f80, pio2_1t 0x37354443; near pi/2 ((ix & 0xfffffff0) ==
# 0x3fc90fd0) also pio2_2 0x37354400, pio2_2t 0x2e85a308
def rem_pio2f.one(+x: F32, +ix: U32, pos: Bool) -> Rem:
  match pos:
    case True{}:
      rem_pio2f.one.pos((x - 1.5707855225e+00 : F32), U32.is_ne((ix .&. 4294967280 : U32), 1070141392))
    case False{}:
      rem_pio2f.one.neg((x + 1.5707855225e+00 : F32), U32.is_ne((ix .&. 4294967280 : U32), 1070141392))

def rem_pio2f.sign(+n: U32, +y0: F32, +y1: F32, neg: Bool) -> Rem:
  match neg:
    case True{}:
      Rem{(0 - n : U32), F32.neg(y0), F32.neg(y1)}
    case False{}:
      Rem{n, y0, y1}

# y[1] = (r - y[0]) - w; both negated (and n) if x < 0
def rem_pio2f.fin(+hx: U32, +n: U32, +r: F32, +w: F32, +y0: F32) -> Rem:
  rem_pio2f.sign(n, y0, ((r - y0) - w : F32), I32.is_neg(hx))

# 3rd iteration, 74 bits: pio2_3 0x2e85a300, pio2_3t 0x248d3132
def rem_pio2f.third(+hx: U32, +n: U32, +fn: F32, +r: F32, +w: F32, +y0: F32, go: Bool) -> Rem:
  match go:
    case True{}:
      +t = r
      +w1 = (fn * 6.0770943833e-11 : F32)
      +r1 = (t - w1 : F32)
      +w2 = (fn * 6.1232342629e-17 - ((t - r1) - w1) : F32)
      rem_pio2f.fin(hx, n, r1, w2, (r1 - w2 : F32))
    case False{}:
      rem_pio2f.fin(hx, n, r, w, y0)

# 2nd iteration, good to 57 bits: pio2_2 0x37354400, pio2_2t 0x2e85a308
def rem_pio2f.second(+hx: U32, +n: U32, +fn: F32, +j: U32, +r: F32, +w: F32, +y0: F32, go: Bool) -> Rem:
  match go:
    case True{}:
      +t = r
      +w1 = (fn * 1.0804273188e-05 : F32)
      +r1 = (t - w1 : F32)
      +w2 = (fn * 6.0770999344e-11 - ((t - r1) - w1) : F32)
      +y1 = (r1 - w2 : F32)
      +i = (j - (U32.shrn(F32.bits(y1), 23n) .&. 255) : U32)
      rem_pio2f.third(hx, n, fn, r1, w2, y1, I32.is_gt(i, 25))
    case False{}:
      rem_pio2f.fin(hx, n, r, w, y0)

# y[0] = r - w; a 2nd iteration if the exponent dropped by more than 8
def rem_pio2f.slow(+hx: U32, +ix: U32, +n: U32, +fn: F32, +r: F32, +w: F32) -> Rem:
  +j = U32.shrn(ix, 23n)
  +y0 = (r - w : F32)
  +i = (j - (U32.shrn(F32.bits(y0), 23n) .&. 255) : U32)
  rem_pio2f.second(hx, n, fn, j, r, w, y0, I32.is_gt(i, 8))

def rem_pio2f.cancel(+hx: U32, +ix: U32, +n: U32, +fn: F32, +r: F32, +w: F32, ok: Bool) -> Rem:
  match ok:
    case True{}:
      rem_pio2f.fin(hx, n, r, w, (r - w : F32))
    case False{}:
      rem_pio2f.slow(hx, ix, n, fn, r, w)

def rem_pio2f.hw(+hx: U32, +ix: U32, +n: U32, +fn: F32, +r: F32, +w: F32, got: Array<U32> & U32) -> Array<U32> & Rem:
  (hw, +h) = got
  (hw, rem_pio2f.cancel(hx, ix, n, fn, r, w, U32.is_ne((ix .&. 4294967040 : U32), h)))

# n < 32 && (ix & 0xffffff00) != npio2_hw[n - 1]: no cancellation
def rem_pio2f.quick(+hx: U32, +ix: U32, +n: U32, +fn: F32, +r: F32, +w: F32, lt: Bool, hw: Array<U32>) -> Array<U32> & Rem:
  match lt:
    case True{}:
      rem_pio2f.hw(hx, ix, n, fn, r, w, hw[(n - 1 : U32)])
    case False{}:
      (hw, rem_pio2f.slow(hx, ix, n, fn, r, w))

# all other (large) arguments: inf or NaN (0x7f800000), or the dummy case
def rem_pio2f.large(+x: F32, inf: Bool) -> Rem:
  match inf:
    case True{}:
      Rem{0, (x - x : F32), (x - x : F32)}
    case False{}:
      Rem{0, (x - x : F32), (x - x : F32)}

# |x| ~<= 2^7*(pi/2) (0x43490f80): medium size; invpio2 0x3f22f984
def rem_pio2f.medium(+x: F32, +hx: U32, +ix: U32, medium: Bool, hw: Array<U32>) -> Array<U32> & Rem:
  match medium:
    case True{}:
      +t = fabsf(x)
      +n = I32.of_f32((t * 6.3661980629e-01 + 5.0000000000e-01 : F32))
      +fn = I32.to_f32(n)
      +r = (t - fn * 1.5707855225e+00 : F32)
      +w = (fn * 1.0804334124e-05 : F32)
      rem_pio2f.quick(hx, ix, n, fn, r, w, I32.is_lt(n, 32), hw)
    case False{}:
      (hw, rem_pio2f.large(x, U32.is_ge(ix, 2139095040)))

# |x| < 3pi/4 (0x4016cbe4): n = +-1
def rem_pio2f.three(+x: F32, +hx: U32, +ix: U32, small: Bool, hw: Array<U32>) -> Array<U32> & Rem:
  match small:
    case True{}:
      (hw, rem_pio2f.one(x, ix, I32.is_gt(hx, 0)))
    case False{}:
      rem_pio2f.medium(x, hx, ix, U32.is_le(ix, 1128861568), hw)

# |x| ~<= pi/4 (0x3f490fd8): no reduction
def rem_pio2f.quarter(+x: F32, +hx: U32, +ix: U32, small: Bool, hw: Array<U32>) -> Array<U32> & Rem:
  match small:
    case True{}:
      (hw, Rem{0, x, 0.0})
    case False{}:
      rem_pio2f.three(x, hx, ix, U32.is_lt(ix, 1075235812), hw)

def rem_pio2f(+x: F32, hw: Array<U32>) -> Array<U32> & Rem:
  +hx = F32.bits(x)
  +ix = (hx .&. 2147483647 : U32)
  rem_pio2f.quarter(x, hx, ix, U32.is_le(ix, 1061752792), hw)

def cosf.case2(+y0: F32, +y1: F32, hit: Bool) -> F32:
  match hit:
    case True{}:
      F32.neg(kernel_cosf(y0, y1))
    case False{}:
      kernel_sinf(y0, y1, 1)

def cosf.case1(+y0: F32, +y1: F32, +q: U32, hit: Bool) -> F32:
  match hit:
    case True{}:
      F32.neg(kernel_sinf(y0, y1, 1))
    case False{}:
      cosf.case2(y0, y1, U32.is_eq(q, 2))

# switch ( n & 3 )
def cosf.case0(+y0: F32, +y1: F32, +q: U32, hit: Bool) -> F32:
  match hit:
    case True{}:
      kernel_cosf(y0, y1)
    case False{}:
      cosf.case1(y0, y1, q, U32.is_eq(q, 1))

def cosf.rem(r: Array<U32> & Rem) -> Array<U32> & F32:
  (hw, y) = r
  Rem{+n, +y0, +y1} = y
  +q = (n .&. 3 : U32)
  (hw, cosf.case0(y0, y1, q, U32.is_eq(q, 0)))

# cos(Inf or NaN) is NaN (0x7f800000), else argument reduction
def cosf.nan(+x: F32, nan: Bool, hw: Array<U32>) -> Array<U32> & F32:
  match nan:
    case True{}:
      (hw, (x - x : F32))
    case False{}:
      cosf.rem(rem_pio2f(x, hw))

# |x| ~< pi/4 (0x3f490fd8)
def cosf.small(+x: F32, +ix: U32, small: Bool, hw: Array<U32>) -> Array<U32> & F32:
  match small:
    case True{}:
      (hw, kernel_cosf(x, 0.0))
    case False{}:
      cosf.nan(x, U32.is_ge(ix, 2139095040), hw)

# s_cosf.c
def cosf(+x: F32, hw: Array<U32>) -> Array<U32> & F32:
  +ix = (F32.bits(x) .&. 2147483647 : U32)
  cosf.small(x, ix, U32.is_le(ix, 1061752792), hw)

# a <= b as C ints
def I32.is_le(+a: U32, +b: U32) -> Bool:
  U32.is_le(I32.flip(a), I32.flip(b))

@unsafe def sqrtf.step(+ix: U32, +s: U32, +q: U32, +r: U32, +m: U32, +t: U32, le: Bool) -> F32:
  match le:
    case True{}:
      +ix2 = (ix - t : U32)
      sqrtf.loop((ix2 + ix2 : U32), (t + r : U32), (q + r : U32), U32.shrn(r, 1n), m)
    case False{}:
      sqrtf.loop((ix + ix : U32), s, q, U32.shrn(r, 1n), m)

# the rounding direction by floating adds (one 1.0f, tiny 1.0e-30f)
def sqrtf.fin(+q: U32, +m: U32) -> F32:
  F32.of_bits((U32.shrn(q, 1n) + 1056964608 + U32.shln(m, 23n) : U32))

def sqrtf.up(+q: U32, +m: U32, ge: Bool) -> F32:
  match ge:
    case True{}:
      +z = (1.0 + 1.0e-30 : F32)
      sqrtf.fin(Bool.pick(U32, F32.is_gt(z, 1.0), (q + 2 : U32), (q + (q .&. 1) : U32)), m)
    case False{}:
      sqrtf.fin(q, m)

def sqrtf.round(+q: U32, +m: U32, inexact: Bool) -> F32:
  match inexact:
    case True{}:
      +z = (1.0 - 1.0e-30 : F32)
      sqrtf.up(q, m, F32.is_ge(z, 1.0))
    case False{}:
      sqrtf.fin(q, m)

@unsafe def sqrtf.loop.at(+ix: U32, +s: U32, +q: U32, +r: U32, +m: U32, go: Bool) -> F32:
  match go:
    case True{}:
      +t = (s + r : U32)
      sqrtf.step(ix, s, q, r, m, t, I32.is_le(t, ix))
    case False{}:
      sqrtf.round(q, m, U32.is_ne(ix, 0))

# while ( r != 0 ) { t = s + r; if ( t <= ix ) { s = t + r; ix -= t; q += r; } ix += ix; r >>= 1; }
@unsafe def sqrtf.loop(+ix: U32, +s: U32, +q: U32, +r: U32, +m: U32) -> F32:
  sqrtf.loop.at(ix, s, q, r, m, U32.is_ne(r, 0))

# unbias the exponent, double x for an odd one, m = [m/2]; then the loop
# with q = s = 0 and the moving bit r = 0x01000000
def sqrtf.m(+ix0: U32, +m0: U32) -> F32:
  +m = (m0 - 127 : U32)
  +ix1 = ((ix0 .&. 8388607) .|. 8388608 : U32)
  +ix = Bool.pick(U32, U32.is_ne((m .&. 1 : U32), 0), (ix1 + ix1 : U32), ix1)
  sqrtf.loop((ix + ix : U32), 0, 0, 16777216, I32.asr(m, 1n))

@unsafe def sqrtf.shift.at(+ix: U32, +i: U32, +m: U32, go: Bool) -> F32:
  match go:
    case True{}:
      sqrtf.shift(U32.shln(ix, 1n), (i + 1 : U32), m)
    case False{}:
      sqrtf.m(ix, (m - (i - 1) : U32))

# for ( i = 0; ( ix & 0x00800000 ) == 0; i++ ) ix <<= 1; m -= i - 1
@unsafe def sqrtf.shift(+ix: U32, +i: U32, +m: U32) -> F32:
  sqrtf.shift.at(ix, i, m, U32.is_eq((ix .&. 8388608 : U32), 0))

def sqrtf.sub(+ix: U32, +m: U32, sub: Bool) -> F32:
  match sub:
    case True{}:
      sqrtf.shift(ix, 0, m)
    case False{}:
      sqrtf.m(ix, m)

# normalize x: m = ix >> 23, a subnormal x shifted up
def sqrtf.norm(+ix: U32) -> F32:
  +m = I32.asr(ix, 23n)
  sqrtf.sub(ix, m, U32.is_eq(m, 0))

def sqrtf.neg(+x: F32, +ix: U32, neg: Bool) -> F32:
  match neg:
    case True{}:
      ((x - x) / (x - x) : F32)
    case False{}:
      sqrtf.norm(ix)

def sqrtf.zero(+x: F32, +ix: U32, zero: Bool) -> F32:
  match zero:
    case True{}:
      x
    case False{}:
      sqrtf.neg(x, ix, I32.is_neg(ix))

# ix <= 0: sqrt(+-0) = +-0, sqrt(-ve) = sNaN
def sqrtf.le0(+x: F32, +ix: U32, le0: Bool) -> F32:
  match le0:
    case True{}:
      sqrtf.zero(x, ix, U32.is_eq((ix .&. 2147483647 : U32), 0))
    case False{}:
      sqrtf.norm(ix)

# Inf and NaN (exponent 0x7f800000): sqrt(NaN) = NaN, sqrt(+inf) = +inf,
# sqrt(-inf) = sNaN
def sqrtf.nan(+x: F32, +ix: U32, nan: Bool) -> F32:
  match nan:
    case True{}:
      (x * x + x : F32)
    case False{}:
      sqrtf.le0(x, ix, I32.is_le(ix, 0))

# e_sqrtf.c: the root bit by bit
def sqrtf(+x: F32) -> F32:
  +ix = F32.bits(x)
  sqrtf.nan(x, ix, U32.is_eq((ix .&. 2139095040 : U32), 2139095040))

# e_acosf.c
# pS0 .. pS5: 0x3e2aaaab, 0xbea6b090, 0x3e4e0aa8, 0xbd241146, 0x3a4f7f04,
# 0x3811ef08; qS1 .. qS4: 0xc019d139, 0x4001572d, 0xbf303361, 0x3d9dc62e;
# pi 0x40490fda, pio2_hi 0x3fc90fda, pio2_lo 0x33a22168
def acosf.p(+z: F32) -> F32:
  (z * (1.6666667163e-01 + z * (F32.neg(3.2556581497e-01) + z * (2.0121252537e-01 + z * (F32.neg(4.0055535734e-02) + z * (7.9153501429e-04 + z * 3.4793309169e-05))))) : F32)

def acosf.q(+z: F32) -> F32:
  (1.0 + z * (F32.neg(2.4033949375e+00) + z * (2.0209457874e+00 + z * (F32.neg(6.8828397989e-01) + z * 7.7038154006e-02))) : F32)

# |x| < 2**-57 (0x23000000): pio2_hi + pio2_lo
def acosf.tiny(+x: F32, tiny: Bool) -> F32:
  match tiny:
    case True{}:
      (1.5707962513e+00 + 7.5497894159e-08 : F32)
    case False{}:
      +z = (x * x : F32)
      +r = (acosf.p(z) / acosf.q(z) : F32)
      (1.5707962513e+00 - (x - (7.5497894159e-08 - x * r)) : F32)

# x < -0.5, else x > 0.5 (df: s with its low 12 bits cleared, 0xfffff000)
def acosf.neg(+x: F32, neg: Bool) -> F32:
  match neg:
    case True{}:
      +z = ((1.0 + x) * 0.5 : F32)
      +s = sqrtf(z)
      +r = (acosf.p(z) / acosf.q(z) : F32)
      +w = (r * s - 7.5497894159e-08 : F32)
      (3.1415925026e+00 - 2.0 * (s + w) : F32)
    case False{}:
      +z = ((1.0 - x) * 0.5 : F32)
      +s = sqrtf(z)
      +df = F32.of_bits((F32.bits(s) .&. 4294963200 : U32))
      +c = ((z - df * df) / (s + df) : F32)
      +r = (acosf.p(z) / acosf.q(z) : F32)
      +w = (r * s + c : F32)
      (2.0 * (df + w) : F32)

# |x| < 0.5 (0x3f000000)
def acosf.half(+x: F32, +hx: U32, +ix: U32, small: Bool) -> F32:
  match small:
    case True{}:
      acosf.tiny(x, U32.is_le(ix, 587202560))
    case False{}:
      acosf.neg(x, I32.is_neg(hx))

# |x| > 1: NaN
def acosf.big(+x: F32, +hx: U32, +ix: U32, big: Bool) -> F32:
  match big:
    case True{}:
      ((x - x) / (x - x) : F32)
    case False{}:
      acosf.half(x, hx, ix, U32.is_lt(ix, 1056964608))

# |x| == 1 (0x3f800000): acos(1) = 0, acos(-1) = pi
def acosf.one(+x: F32, +hx: U32, +ix: U32, one: Bool) -> F32:
  match one:
    case True{}:
      Bool.pick(F32, I32.is_gt(hx, 0), 0.0, (3.1415925026e+00 + 2.0 * 7.5497894159e-08 : F32))
    case False{}:
      acosf.big(x, hx, ix, U32.is_gt(ix, 1065353216))

def acosf(+x: F32) -> F32:
  +hx = F32.bits(x)
  +ix = (hx .&. 2147483647 : U32)
  acosf.one(x, hx, ix, U32.is_eq(ix, 1065353216))

# s_copysignf.c
def copysignf(+x: F32, +y: F32) -> F32:
  F32.of_bits(((F32.bits(x) .&. 2147483647) .|. (F32.bits(y) .&. 2147483648) : U32))

# s_isinff.c: 1 if x is inf, -1 if -inf, else 0, with no branches
def isinff(+x: F32) -> U32:
  +ix = F32.bits(x)
  +t = ((ix .&. 2147483647) .^. 2139095040 : U32)
  +u = (t .|. (0 - t) : U32)
  (U32.not(I32.asr(u, 31n)) .&. I32.asr(ix, 30n) : U32)

def scalbnf.tiny(+x: F32, +ix: U32, +k: U32, tiny: Bool) -> F32:
  match tiny:
    case True{}:
      (1.0e-30 * copysignf(1.0e-30, x) : F32)
    case False{}:
      (F32.of_bits(((ix .&. 2155872255) .|. U32.shln((k + 25 : U32), 23n) : U32)) * 2.9802322388e-08 : F32)

def scalbnf.normal(+x: F32, +ix: U32, +k: U32, normal: Bool) -> F32:
  match normal:
    case True{}:
      F32.of_bits(((ix .&. 2155872255) .|. U32.shln(k, 23n) : U32))
    case False{}:
      scalbnf.tiny(x, ix, k, I32.is_le(k, (0 - 25 : U32)))

def scalbnf.under(+x: F32, +ix: U32, +k: U32, under: Bool) -> F32:
  match under:
    case True{}:
      (1.0e-30 * copysignf(1.0e-30, x) : F32)
    case False{}:
      scalbnf.normal(x, ix, k, I32.is_gt(k, 0))

def scalbnf.over(+x: F32, +ix: U32, +n: U32, +k: U32, over: Bool) -> F32:
  match over:
    case True{}:
      (1.0e30 * copysignf(1.0e30, x) : F32)
    case False{}:
      scalbnf.under(x, ix, k, I32.is_lt(n, (0 - 50000 : U32)))

# k == 0xff: NaN or Inf
def scalbnf.nan(+x: F32, +ix: U32, +n: U32, +k: U32, nan: Bool) -> F32:
  match nan:
    case True{}:
      (x + x : F32)
    case False{}:
      +k2 = (k + n : U32)
      scalbnf.over(x, ix, n, k2, I32.is_gt(n, 50000) || I32.is_gt(k2, 254))

def scalbnf.zero(+x: F32, +ix: U32, +n: U32, zero: Bool) -> F32:
  match zero:
    case True{}:
      x
    case False{}:
      +x2 = (x * 3.355443200e+07 : F32)
      +ix2 = F32.bits(x2)
      +k = (U32.shrn((ix2 .&. 2139095040 : U32), 23n) - 25 : U32)
      scalbnf.nan(x2, ix2, n, k, U32.is_eq(k, 255))

def scalbnf.sub.at(+x: F32, +ix: U32, +n: U32, +k: U32, sub: Bool) -> F32:
  match sub:
    case True{}:
      scalbnf.zero(x, ix, n, U32.is_eq((ix .&. 2147483647 : U32), 0))
    case False{}:
      scalbnf.nan(x, ix, n, k, U32.is_eq(k, 255))

# k == 0: 0 or subnormal x
def scalbnf.sub(+x: F32, +ix: U32, +n: U32, +k: U32) -> F32:
  scalbnf.sub.at(x, ix, n, k, U32.is_eq(k, 0))

# s_scalbnf.c: x * 2^n; huge 1.0e30, tiny 1.0e-30, two25 0x4c000000,
# twom25 0x33000000
def scalbnf(+x: F32, +n: U32) -> F32:
  +ix = F32.bits(x)
  scalbnf.sub(x, ix, n, U32.shrn((ix .&. 2139095040 : U32), 23n))

# e_powf.c: x ** y
# ---------

# the C's two-entry tables bp, dp_h, dp_l, indexed by k (0 or 1)
def bp(+k: U32) -> F32:
  Bool.pick(F32, U32.is_eq(k, 0), 1.0, 1.5)

def dp_h(+k: U32) -> F32:
  Bool.pick(F32, U32.is_eq(k, 0), 0.0, 5.84960938e-01)

def dp_l(+k: U32) -> F32:
  Bool.pick(F32, U32.is_eq(k, 0), 0.0, 1.56322085e-06)

# the low 12 bits cleared (is & 0xfffff000)
def hi(+x: F32) -> F32:
  F32.of_bits((F32.bits(x) .&. 4294963200 : U32))

# inf**+-1 is NaN; (|x|>1)**+-inf = inf,0; (|x|<1)**-,+inf = inf,0
def powf.yinf.x(+y: F32, +hy: U32, +ix: U32, one: Bool) -> F32:
  match one:
    case True{}:
      (y - y : F32)
    case False{}:
      Bool.pick(F32, U32.is_gt(ix, 1065353216),
        Bool.pick(F32, Bool.not(I32.is_neg(hy)), y, 0.0),
        Bool.pick(F32, I32.is_neg(hy), F32.neg(y), 0.0))

# x < 0: (-1)**non-int is NaN, (x<0)**odd = -(|x|**odd)
def powf.xspecial.sign(+hx: U32, +ix: U32, +yisint: U32, +z: F32, neg: Bool) -> F32:
  match neg:
    case True{}:
      Bool.pick(F32, U32.is_eq(((ix - 1065353216) .|. yisint : U32), 0), ((z - z) / (z - z) : F32),
        Bool.pick(F32, U32.is_eq(yisint, 1), F32.neg(z), z))
    case False{}:
      z

# a subnormal output: scalbnf
def powf.fin(+s: F32, +z: F32, +n: U32, +j: U32, sub: Bool) -> F32:
  match sub:
    case True{}:
      (s * scalbnf(z, n) : F32)
    case False{}:
      (s * F32.of_bits(j) : F32)

# lg2 0x3f317218, lg2_h 0x3f317200, lg2_l 0x35bfbe8c; P1 .. P5 0x3e2aaaab,
# 0xbb360b61, 0x388ab355, 0xb5ddea0e, 0x3331bb4c
def powf.poly(+s: F32, +p_l: F32, +p_h: F32, +n: U32) -> F32:
  +t = hi((p_l + p_h : F32))
  +u = (t * 6.93145752e-01 : F32)
  +v = ((p_l - (t - p_h)) * 6.9314718246e-01 + t * 1.42860654e-06 : F32)
  +z = (u + v : F32)
  +w = (v - (z - u) : F32)
  +tt = (z * z : F32)
  +t1 = (z - tt * (1.6666667163e-01 + tt * (F32.neg(2.7777778450e-03) + tt * (6.6137559770e-05 + tt * (F32.neg(1.6533901999e-06) + tt * 4.1381369442e-08)))) : F32)
  +r = ((z * t1) / (t1 - 2.0) - (w + z * w) : F32)
  +z2 = (1.0 - (r - z) : F32)
  +j = (F32.bits(z2) + U32.shln(n, 23n) : U32)
  powf.fin(s, z2, n, j, I32.is_le(I32.asr(j, 23n), 0))

def powf.exp2.n(+s: F32, +p_l: F32, +p_h: F32, +j: U32, +k0: U32, big: Bool) -> F32:
  match big:
    case True{}:
      +n0 = (j + U32.shrn(8388608, U32.to_nat((k0 + 1 : U32))) : U32)
      +k = (U32.shrn((n0 .&. 2147483647 : U32), 23n) - 127 : U32)
      +t = F32.of_bits((n0 .&. U32.not(U32.shrn(8388607, U32.to_nat(k))) : U32))
      +n1 = U32.shrn(((n0 .&. 8388607) .|. 8388608 : U32), U32.to_nat((23 - k : U32)))
      powf.poly(s, p_l, (p_h - t : F32), Bool.pick(U32, I32.is_neg(j), (0 - n1 : U32), n1))
    case False{}:
      powf.poly(s, p_l, p_h, 0)

# 2**(p_h+p_l): if |z| > 0.5 (0x3f000000), n = [z+0.5] and p_h -= n
def powf.exp2(+s: F32, +p_l: F32, +p_h: F32, +j: U32) -> F32:
  +i = (j .&. 2147483647 : U32)
  +k = (U32.shrn(i, 23n) - 127 : U32)
  powf.exp2.n(s, p_l, p_h, j, k, U32.is_gt(i, 1056964608))

def powf.eq128.at(+s: F32, +p_l: F32, +p_h: F32, +j: U32, over: Bool) -> F32:
  match over:
    case True{}:
      (s * 1.0e30 * 1.0e30 : F32)
    case False{}:
      powf.exp2(s, p_l, p_h, j)

def powf.eq150.at(+s: F32, +p_l: F32, +p_h: F32, +j: U32, under: Bool) -> F32:
  match under:
    case True{}:
      (s * 1.0e-30 * 1.0e-30 : F32)
    case False{}:
      powf.exp2(s, p_l, p_h, j)

# z == -150 (0xc3160000): underflow if p_l <= z - p_h
def powf.eq150(+s: F32, +p_l: F32, +p_h: F32, +z: F32, +j: U32, eq: Bool) -> F32:
  match eq:
    case True{}:
      powf.eq150.at(s, p_l, p_h, j, F32.is_le(p_l, (z - p_h : F32)))
    case False{}:
      powf.exp2(s, p_l, p_h, j)

# z <= -150 (0x43160000): underflow (tiny 1.0e-30)
def powf.under(+s: F32, +p_l: F32, +p_h: F32, +z: F32, +j: U32, under: Bool) -> F32:
  match under:
    case True{}:
      (s * 1.0e-30 * 1.0e-30 : F32)
    case False{}:
      powf.eq150(s, p_l, p_h, z, j, U32.is_eq(j, 3272998912))

# z == 128: overflow if p_l + ovt > z - p_h (ovt 4.2995665694e-08)
def powf.eq128(+s: F32, +p_l: F32, +p_h: F32, +z: F32, +j: U32, eq: Bool) -> F32:
  match eq:
    case True{}:
      powf.eq128.at(s, p_l, p_h, j, F32.is_gt((p_l + 4.2995665694e-08 : F32), (z - p_h : F32)))
    case False{}:
      powf.under(s, p_l, p_h, z, j, U32.is_gt((j .&. 2147483647 : U32), 1125515264))

# z > 128 (0x43000000): overflow (huge 1.0e30)
def powf.over(+s: F32, +p_l: F32, +p_h: F32, +z: F32, +j: U32, over: Bool) -> F32:
  match over:
    case True{}:
      (s * 1.0e30 * 1.0e30 : F32)
    case False{}:
      powf.eq128(s, p_l, p_h, z, j, U32.is_eq(j, 1124073472))

# s: the sign of the result (-1 for (-ve)**(odd int)); y split into y1 + y2;
# z = (y1+y2)*(t1+t2) = p_l + p_h
def powf.exp(+y: F32, +hx: U32, +yisint: U32, +t1: F32, +t2: F32) -> F32:
  +s = Bool.pick(F32, U32.is_eq(((U32.shrn(hx, 31n) - 1) .|. (yisint - 1) : U32), 0), F32.neg(1.0), 1.0)
  +y1 = hi(y)
  +p_l = ((y - y1) * t1 + y * t2 : F32)
  +p_h = (y1 * t1 : F32)
  +z = (p_l + p_h : F32)
  +j = F32.bits(z)
  powf.over(s, p_l, p_h, z, j, I32.is_gt(j, 1124073472))

# |1-x| is tiny <= 2**-20: log(x) by x-x^2/2+x^3/3-x^4/4; ivln2 0x3fb8aa3b,
# ivln2_h 0x3fb8aa00, ivln2_l 0x36eca570
def powf.yhuge.hi(+x: F32, +y: F32, +hx: U32, +hy: U32, +yisint: U32, big: Bool) -> F32:
  match big:
    case True{}:
      Bool.pick(F32, I32.is_gt(hy, 0), (1.0e30 * 1.0e30 : F32), (1.0e-30 * 1.0e-30 : F32))
    case False{}:
      +t = (x - 1.0 : F32)
      +w = ((t * t) * (0.5 - t * (0.333333333333 - t * 0.25)) : F32)
      +u = (1.4426879883e+00 * t : F32)
      +v = (t * 7.0526075433e-06 - w * 1.4426950216e+00 : F32)
      +t1 = hi((u + v : F32))
      powf.exp(y, hx, yisint, t1, (v - (t1 - u) : F32))

def powf.yhuge.lo(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +yisint: U32, lo: Bool) -> F32:
  match lo:
    case True{}:
      Bool.pick(F32, I32.is_neg(hy), (1.0e30 * 1.0e30 : F32), (1.0e-30 * 1.0e-30 : F32))
    case False{}:
      powf.yhuge.hi(x, y, hx, hy, yisint, U32.is_gt(ix, 1065353223))

# u + v = s*(1+...); 2/(3log2)*(s+...): cp 0x3f76384f, cp_h 0x3f763800,
# cp_l 0x369dc3a0; log2(ax) = n + dp_h + z_h + z_l
def powf.log.p(+y: F32, +hx: U32, +yisint: U32, +n: U32, +k: U32, +u: F32, +v: F32) -> F32:
  +p_h = hi((u + v : F32))
  +p_l = (v - (p_h - u) : F32)
  +z_h = (9.6179199219e-01 * p_h : F32)
  +z_l = (4.7017383622e-06 * p_h + p_l * 9.6179670095e-01 + dp_l(k) : F32)
  +t = I32.to_f32(n)
  +t1 = hi((((z_h + z_l) + dp_h(k)) + t : F32))
  powf.exp(y, hx, yisint, t1, (z_l - (((t1 - t) - dp_h(k)) - z_h) : F32))

# s = s_h + s_l = (x-1)/(x+1) or (x-1.5)/(x+1.5); t_h = ax + bp[k] high;
# then log(ax): L1 .. L6 0x3f19999a, 0x3edb6db7, 0x3eaaaaab, 0x3e8ba305,
# 0x3e6c3255, 0x3e53f142
def powf.log.s(+y: F32, +hx: U32, +yisint: U32, +n: U32, +ix: U32, +k: U32) -> F32:
  +ax = F32.of_bits(ix)
  +u = (ax - bp(k) : F32)
  +v = (1.0 / (ax + bp(k)) : F32)
  +s = (u * v : F32)
  +s_h = hi(s)
  +t_h = F32.of_bits(((U32.shrn(ix, 1n) .|. 536870912) + 262144 + U32.shln(k, 21n) : U32))
  +t_l = (ax - (t_h - bp(k)) : F32)
  +s_l = (v * ((u - s_h * t_h) - s_h * t_l) : F32)
  +s2 = (s * s : F32)
  +r0 = (s2 * s2 * (6.0000002384e-01 + s2 * (4.2857143283e-01 + s2 * (3.3333334327e-01 + s2 * (2.7272811532e-01 + s2 * (2.3066075146e-01 + s2 * 2.0697501302e-01))))) : F32)
  +r = (r0 + s_l * (s_h + s) : F32)
  +s2h = (s_h * s_h : F32)
  +t_h2 = hi((3.0 + s2h + r : F32))
  +t_l2 = (r - ((t_h2 - 3.0) - s2h) : F32)
  powf.log.p(y, hx, yisint, n, k, (s_h * t_h2 : F32), (s_l * t_h2 + t_l2 * s : F32))

def powf.log.k1(+y: F32, +hx: U32, +yisint: U32, +n: U32, +ix: U32, k1: Bool) -> F32:
  match k1:
    case True{}:
      powf.log.s(y, hx, yisint, n, ix, 1)
    case False{}:
      powf.log.s(y, hx, yisint, (n + 1 : U32), (ix - 8388608 : U32), 0)

def powf.log.k(+y: F32, +hx: U32, +yisint: U32, +n: U32, +j: U32, +ix: U32, k0: Bool) -> F32:
  match k0:
    case True{}:
      powf.log.s(y, hx, yisint, n, ix, 0)
    case False{}:
      powf.log.k1(y, hx, yisint, n, ix, U32.is_lt(j, 6140887))

# n += (ix >> 23) - 0x7f; j = ix & 0x007fffff; ix = j | 0x3f800000; then
# the interval: k = 0 if j <= 0x1cc471 (|x| < sqrt(3/2)), 1 if j < 0x5db3d7
# (|x| < sqrt(3)), else k = 0 with n + 1 and ix - 0x00800000
def powf.log.n(+y: F32, +hx: U32, +yisint: U32, +n0: U32, +ix0: U32) -> F32:
  +n = (n0 + (U32.shrn(ix0, 23n) - 127) : U32)
  +j = (ix0 .&. 8388607 : U32)
  +ix = (j .|. 1065353216 : U32)
  powf.log.k(y, hx, yisint, n, j, ix, U32.is_le(j, 1885297))

def powf.log.sub(+y: F32, +hx: U32, +yisint: U32, +ax: F32, +ix: U32, sub: Bool) -> F32:
  match sub:
    case True{}:
      +ax2 = (ax * 16777216.0 : F32)
      powf.log.n(y, hx, yisint, (0 - 24 : U32), F32.bits(ax2))
    case False{}:
      powf.log.n(y, hx, yisint, 0, ix)

# log2(ax) as t1 + t2: n the exponent, a subnormal x scaled by two24
def powf.log(+y: F32, +hx: U32, +yisint: U32, +ax: F32, +ix: U32) -> F32:
  powf.log.sub(y, hx, yisint, ax, ix, U32.is_lt(ix, 8388608))

# |y| > 2**27 (0x4d000000): over/underflow if x is not close to one
def powf.yhuge(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32, +ax: F32, huge: Bool) -> F32:
  match huge:
    case True{}:
      powf.yhuge.lo(x, y, hx, hy, ix, yisint, U32.is_lt(ix, 1065353208))
    case False{}:
      powf.log(y, hx, yisint, ax, ix)

# (x<0)**(non-int) is NaN
def powf.negx(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32, +ax: F32, nan: Bool) -> F32:
  match nan:
    case True{}:
      ((x - x) / (x - x) : F32)
    case False{}:
      powf.yhuge(x, y, hx, hy, ix, iy, yisint, ax, U32.is_gt(iy, 1291845632))

def powf.xspecial.at(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32, +ax: F32, special: Bool) -> F32:
  match special:
    case True{}:
      powf.xspecial.sign(hx, ix, yisint, Bool.pick(F32, I32.is_neg(hy), (1.0 / ax : F32), ax), I32.is_neg(hx))
    case False{}:
      powf.negx(x, y, hx, hy, ix, iy, yisint, ax, U32.is_eq(((U32.shrn(hx, 31n) - 1) .|. yisint : U32), 0))

# ax = |x|; x is +-0, +-inf or +-1 (0x7f800000, 0, 0x3f800000)
def powf.xspecial(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32) -> F32:
  +ax = fabsf(x)
  powf.xspecial.at(x, y, hx, hy, ix, iy, yisint, ax, U32.is_eq(ix, 2139095040) || U32.is_eq(ix, 0) || U32.is_eq(ix, 1065353216))

def powf.yhalf.pos(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32, pos: Bool) -> F32:
  match pos:
    case True{}:
      sqrtf(x)
    case False{}:
      powf.xspecial(x, y, hx, hy, ix, iy, yisint)

# y is 0.5 (0x3f000000): sqrt(x) if x >= +0
def powf.yhalf(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32, half: Bool) -> F32:
  match half:
    case True{}:
      powf.yhalf.pos(x, y, hx, hy, ix, iy, yisint, Bool.not(I32.is_neg(hx)))
    case False{}:
      powf.xspecial(x, y, hx, hy, ix, iy, yisint)

# y is 2 (0x40000000)
def powf.y2(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32, two: Bool) -> F32:
  match two:
    case True{}:
      (x * x : F32)
    case False{}:
      powf.yhalf(x, y, hx, hy, ix, iy, yisint, U32.is_eq(hy, 1056964608))

# y is +-1 (0x3f800000)
def powf.y1(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32, one: Bool) -> F32:
  match one:
    case True{}:
      Bool.pick(F32, I32.is_neg(hy), (1.0 / x : F32), x)
    case False{}:
      powf.y2(x, y, hx, hy, ix, iy, yisint, U32.is_eq(hy, 1073741824))

# y is +-inf (0x7f800000)
def powf.yinf(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32, inf: Bool) -> F32:
  match inf:
    case True{}:
      powf.yinf.x(y, hy, ix, U32.is_eq(ix, 1065353216))
    case False{}:
      powf.y1(x, y, hx, hy, ix, iy, yisint, U32.is_eq(iy, 1065353216))

# iy >= 0x3f800000: k = exponent, j = iy >> (23 - k); an integer if
# j << (23 - k) == iy
def powf.yisint.int(+iy: U32, ge1: Bool) -> U32:
  match ge1:
    case True{}:
      +k = (U32.shrn(iy, 23n) - 127 : U32)
      +j = U32.shrn(iy, U32.to_nat((23 - k : U32)))
      Bool.pick(U32, U32.is_eq(U32.shln(j, U32.to_nat((23 - k : U32))), iy), (2 - (j .&. 1) : U32), 0)
    case False{}:
      0

# iy >= 0x4b800000: an even integer
def powf.yisint.even(+iy: U32, even: Bool) -> U32:
  match even:
    case True{}:
      2
    case False{}:
      powf.yisint.int(iy, U32.is_ge(iy, 1065353216))

def powf.yisint(+iy: U32, neg: Bool) -> U32:
  match neg:
    case True{}:
      powf.yisint.even(iy, U32.is_ge(iy, 1266679808))
    case False{}:
      0

# +-NaN: x + y; else yisint: 0 if y is not an integer, 1 if odd, 2 if even
# (when x < 0)
def powf.nan(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, nan: Bool) -> F32:
  match nan:
    case True{}:
      (x + y : F32)
    case False{}:
      powf.yinf(x, y, hx, hy, ix, iy, powf.yisint(iy, I32.is_neg(hx)), U32.is_eq(iy, 2139095040))

def powf.xm1.inf(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, inf: Bool) -> F32:
  match inf:
    case True{}:
      1.0
    case False{}:
      powf.nan(x, y, hx, hy, ix, iy, U32.is_gt(ix, 2139095040) || U32.is_gt(iy, 2139095040))

# x == -1 && isinff(y)
def powf.xm1(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, xm1: Bool) -> F32:
  match xm1:
    case True{}:
      powf.xm1.inf(x, y, hx, hy, ix, iy, U32.is_ne(isinff(y), 0))
    case False{}:
      powf.nan(x, y, hx, hy, ix, iy, U32.is_gt(ix, 2139095040) || U32.is_gt(iy, 2139095040))

# x == 1
def powf.x1(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, x1: Bool) -> F32:
  match x1:
    case True{}:
      1.0
    case False{}:
      powf.xm1(x, y, hx, hy, ix, iy, F32.is_eq(x, F32.neg(1.0)))

# y == zero: x**0 = 1
def powf.y0(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, y0: Bool) -> F32:
  match y0:
    case True{}:
      1.0
    case False{}:
      powf.x1(x, y, hx, hy, ix, iy, F32.is_eq(x, 1.0))

def powf(+x: F32, +y: F32) -> F32:
  +hx = F32.bits(x)
  +hy = F32.bits(y)
  +ix = (hx .&. 2147483647 : U32)
  +iy = (hy .&. 2147483647 : U32)
  powf.y0(x, y, hx, hy, ix, iy, U32.is_eq(iy, 0))

# cubic.c
# -------

# cubic_x, the roots: x1 and x2 keep their values when there is one root
type Xs is Data:
  Xs{x0: F32, x1: F32, x2: F32}

# the state: rem_pio2f's table, cubic_x, the total of the solution counts
# (cubic_checksum, over all runs) and the hash
type St is Type:
  St{hw: Array<U32>, x: Xs, sum: U32, h: U32}

# *solutions and x[] of one solve, folded into the sum and the hash
def put(+sol: U32, +x0: F32, +x1: F32, +x2: F32, hw: Array<U32>, +sum: U32, +h: U32) -> St:
  +h1 = (h * 31 + sol : U32)
  +h2 = (h1 * 31 + F32.bits(x0) : U32)
  +h3 = (h2 * 31 + F32.bits(x1) : U32)
  St{hw, Xs{x0, x1, x2}, (sum + sol : U32), (h3 * 31 + F32.bits(x2) : U32)}

# three roots: x[i] = -2.0f * sqrt(Q) * cos((theta + 2 i PI) / 3.0f) - a1 / 3.0f,
# PI = 3.14f
def three.x2(+a1: F32, +q: F32, +c0: F32, +c1: F32, +sum: U32, +h: U32, r: Array<U32> & F32) -> St:
  (hw, +c2) = r
  put(3, (F32.neg(2.0) * sqrtf(q) * c0 - a1 / 3.0 : F32), (F32.neg(2.0) * sqrtf(q) * c1 - a1 / 3.0 : F32), (F32.neg(2.0) * sqrtf(q) * c2 - a1 / 3.0 : F32), hw, sum, h)

def three.x1(+a1: F32, +q: F32, +theta: F32, +c0: F32, +sum: U32, +h: U32, r: Array<U32> & F32) -> St:
  (hw, +c1) = r
  three.x2(a1, q, c0, c1, sum, h, cosf(((theta + 4.0 * 3.14) / 3.0 : F32), hw))

def three.x0(+a1: F32, +q: F32, +theta: F32, +sum: U32, +h: U32, r: Array<U32> & F32) -> St:
  (hw, +c0) = r
  three.x1(a1, q, theta, c0, sum, h, cosf(((theta + 2.0 * 3.14) / 3.0 : F32), hw))

# R2_Q3 <= 0: three roots, else one
def solve.roots(+a1: F32, +q: F32, +r: F32, +r2_q3: F32, three: Bool, st: St) -> St:
  match three:
    case True{}:
      St{hw, _, +sum, +h} = st
      +theta = acosf((r / sqrtf((q * q * q : F32)) : F32))
      three.x0(a1, q, theta, sum, h, cosf((theta / 3.0 : F32), hw))
    case False{}:
      St{hw, x, +sum, +h} = st
      Xs{_, +x1, +x2} = x
      +y0 = powf((sqrtf(r2_q3) + fabsf(r) : F32), (1.0 / 3.0 : F32))
      +y1 = (y0 + q / y0 : F32)
      +y2 = (y1 * Bool.pick(F32, F32.is_lt(r, 0.0), 1.0, F32.neg(1.0)) : F32)
      put(1, (y2 - a1 / 3.0 : F32), x1, x2, hw, sum, h)

# cubic_solveCubic
def solve(+a: F32, +b: F32, +c: F32, +d: F32, st: St) -> St:
  +a1 = (b / a : F32)
  +a2 = (c / a : F32)
  +a3 = (d / a : F32)
  +q = ((a1 * a1 - 3.0 * a2) / 9.0 : F32)
  +r = ((2.0 * a1 * a1 * a1 - 9.0 * a1 * a2 + 27.0 * a3) / 54.0 : F32)
  +r2_q3 = (r * r - q * q * q : F32)
  solve.roots(a1, q, r, r2_q3, F32.is_le(r2_q3, 0.0), st)

@unsafe def loop.d.at(+a: F32, +b: F32, +c: F32, +d: F32, go: Bool, st: St) -> St:
  match go:
    case True{}:
      loop.d(a, b, c, (d - 2.0 : F32), solve(a, b, c, d, st))
    case False{}:
      st

# for ( d1 = -1 - e; d1 > -11; d1 -= 2 )
@unsafe def loop.d(+a: F32, +b: F32, +c: F32, +d: F32, st: St) -> St:
  loop.d.at(a, b, c, d, F32.is_gt(d, F32.neg(11.0)), st)

@unsafe def loop.c.at(+a: F32, +b: F32, +c: F32, +e: F32, go: Bool, st: St) -> St:
  match go:
    case True{}:
      loop.c(a, b, (c + 1.5 : F32), e, loop.d(a, b, c, (F32.neg(1.0) - e : F32), st))
    case False{}:
      st

# for ( c1 = 5; c1 < 15; c1 += 1.5f )
@unsafe def loop.c(+a: F32, +b: F32, +c: F32, +e: F32, st: St) -> St:
  loop.c.at(a, b, c, e, F32.is_lt(c, 15.0), st)

@unsafe def loop.b.at(+a: F32, +b: F32, +e: F32, go: Bool, st: St) -> St:
  match go:
    case True{}:
      loop.b(a, (b - 2.0 : F32), e, loop.c(a, b, 5.0, e, st))
    case False{}:
      st

# for ( b1 = 10; b1 > 0; b1 -= 2 )
@unsafe def loop.b(+a: F32, +b: F32, +e: F32, st: St) -> St:
  loop.b.at(a, b, e, F32.is_gt(b, 0.0), st)

@unsafe def loop.a.at(+a: F32, +e: F32, go: Bool, st: St) -> St:
  match go:
    case True{}:
      loop.a((a + 2.0 : F32), e, loop.b(a, 10.0, e, st))
    case False{}:
      st

# for ( a1 = 1; a1 < 10; a1 += 2 )
@unsafe def loop.a(+a: F32, +e: F32, st: St) -> St:
  loop.a.at(a, e, F32.is_lt(a, 10.0), st)

# cubic_main: the four fixed equations (d lowered by e), then the grid
def cubic_main(+e: F32, st: St) -> St:
  loop.a(1.0, e,
    solve(1.0, F32.neg(13.7), 1.0, (F32.neg(35.0) - e : F32),
      solve(1.0, F32.neg(3.5), 22.0, (F32.neg(31.0) - e : F32),
        solve(1.0, F32.neg(4.5), 17.0, (F32.neg(30.0) - e : F32),
          solve(1.0, F32.neg(10.5), 32.0, (F32.neg(30.0) - e : F32), st)))))

# run k: e = (k mod 1000) * 0.001f
@unsafe def runs(n: Nat, +k: U32, st: St) -> St:
  match n:
    case 0n:
      st
    case 1n+p:
      runs(p, (k + 1 : U32), cubic_main((U32.to_f32((k % 1000 : U32)) * 0.001 : F32), st))

def report(+n: Nat, st: St) -> String:
  St{_, _, +sum, +h} = st
  "runs " ++ Nat.show(n) ++ " solutions " ++ U32.show(sum) ++ " hash " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(16000n, List.length(&1, String, args))
    hw : Array<U32> = npio2_hw.load(npio2_hw(), 0, Array.new(U32, 5n, 0))
    IO.print(report(n, runs(n, 0, St{hw, Xs{0.0, 0.0, 0.0}, 0, 0})))
