# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's rosace thread 2 (tacle/tacle-bench @ c6a0d73e47,
# bench/parallel/rosace/thread2/: ros_th2.c, common.c, assemblage.c,
# assemblage_includes.c, io.c, and the float math library math_all.c; ONERA's
# ROSACE case study as Prelude / SchedMCore generate it); deviations in
# tacle/README.md.
# Licence: LGPL-2.1-or-later, as rosace is (LICENSES/LGPL-2.1; its notice is
# kept in tacle/reference/rosace/thread2/*.c): Copyright (C) 2009-2011, ONERA,
# Toulouse, FRANCE - LIFL, Lille, FRANCE. This port is free software; you can
# redistribute it and/or modify it under the terms of the GNU Lesser General
# Public License as published by the Free Software Foundation; either version
# 2.1 of the License, or (at your option) any later version. It is distributed
# in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even
# the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
# The math library it ports (math_all.c, fdlibm's float functions):
# Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved. Developed
# at SunPro, a Sun Microsystems, Inc. business. Permission to use, copy,
# modify, and distribute this software is freely granted, provided that this
# notice is preserved. (Conversion to float by Ian Lance Taylor, Cygnus
# Support; isinff by J.T. Conklin, public domain.)
#
# rosace thread 2: the second of the five threads of ROSACE's flight
# controller, alone, over a 60,000-step (300 s at 200 Hz) simulation: every
# step the elevator (a second-order actuator) and the aircraft's flight
# dynamics (atmosphere density by powf, angle of attack by atanf, airspeed by
# sqrtf, eleven sinf/cosf, Euler steps of u, w, q, theta, h; 200 Hz), every 2
# steps the altitude filter (100 Hz), every 20 the altitude command input
# (10 Hz), every 4 the altitude hold and the vertical-speed controller (50 Hz)
# and the elevator command output. The tasks talk through the double and
# triple buffers of Prelude's protocol. Alone, the filters of the other
# threads never run, so the vertical-speed controller sees Vz_f = q_f = az_f =
# 0 and the engine's thrust stays at its trim value: the aircraft climbs,
# stalls and loops, with theta reaching tens of radians, so the trigonometry
# reduces its arguments (fdlibm's medium path) in most later steps. In
# float: TACLeBench's double is F32 here, and math_all.c's fdlibm functions
# are ported below (see the README). Run k (0, 1, ..) is a fresh simulation
# with the altitude command 11000 - 0.5 * (k mod 13) (TACLeBench's 11000 in
# run 0): the 13 commands of that form under which the tumbling aircraft
# stays bounded (|theta| < 25; from 11000 - 0.5 * 13 on, some runs blow up to
# inf and NaN). Prints the run count and a hash, h = h * 31 + (IEEE bits), of
# every elevator command output (15,000 a run) and, at the end of each run,
# of what the thread hands to the others. RUNS is 80 times the number of
# command-line words (1 with no arguments).

import Base

# C ints (two's complement in a U32), from tacle/helpers.bend
# ------
# Words masked to their low 31 bits (ix, iy, ..) are never negative, so the
# C's int comparisons on them are U32 comparisons here; signed ones use these.

def I32.flip(+a: U32) -> U32:
  U32.xor(a, 2147483648)

def I32.is_neg(+a: U32) -> Bool:
  U32.is_ne(U32.and(a, 2147483648), 0)

# a < b as C ints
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

# a float from its IEEE bits (C: SET_FLOAT_WORD); F32.bits(x) is GET_FLOAT_WORD
def F32.of_bits(u: U32) -> F32:
  U32{w} = u
  F32{w}

# math_all.c: the fdlibm float functions thread 2 calls
# -----------
# Each C branch is a def matching on its condition. The constant tables that
# a computed index reads (npio2_hw, atanhi, atanlo, bp, dp_h, dp_l) are defs
# matching on the index.

# fabsf
def fabsf(x: F32) -> F32:
  F32.of_bits((F32.bits(x) .&. 2147483647 : U32))

# copysignf
def copysignf(x: F32, y: F32) -> F32:
  F32.of_bits(((F32.bits(x) .&. 2147483647) .|. (F32.bits(y) .&. 2147483648) : U32))

# isinff: 1 if x is inf, -1 if -inf, else 0
def isinff(+x: F32) -> U32:
  +ix = F32.bits(x)
  +t0 = ((ix .&. 2147483647) .^. 2139095040 : U32)
  +t = (t0 .|. (0 - t0) : U32)
  (U32.not(I32.asr(t, 31n)) .&. I32.asr(ix, 30n) : U32)

# scalbnf( x, n ): x * 2^n
def scalbnf.small(+x: F32, +ix: U32, +k: U32, under: Bool) -> F32:
  match under:
    case True{}:
      (1.0e-30 * copysignf(1.0e-30, x) : F32)
    case False{}:
      +x2 = F32.of_bits(((ix .&. 2155872255) .|. ((k + 25 : U32) << 23n) : U32))
      (x2 * 2.9802322388e-08 : F32)

def scalbnf.norm(+x: F32, +ix: U32, +k: U32, pos: Bool) -> F32:
  match pos:
    case True{}:
      F32.of_bits(((ix .&. 2155872255) .|. (k << 23n) : U32))
    case False{}:
      scalbnf.small(x, ix, k, Bool.not(I32.is_gt(k, (0 - 25 : U32))))

def scalbnf.unf(+x: F32, +n: U32, +ix: U32, +k: U32, under: Bool) -> F32:
  match under:
    case True{}:
      (1.0e-30 * copysignf(1.0e-30, x) : F32)
    case False{}:
      scalbnf.norm(x, ix, k, I32.is_gt(k, 0))

def scalbnf.ovf(+x: F32, +n: U32, +ix: U32, +k: U32, over: Bool) -> F32:
  match over:
    case True{}:
      (1.0e30 * copysignf(1.0e30, x) : F32)
    case False{}:
      scalbnf.unf(x, n, ix, k, I32.is_lt(n, (0 - 50000 : U32)))

def scalbnf.nan(+x: F32, +n: U32, +ix: U32, +k: U32, nan: Bool) -> F32:
  match nan:
    case True{}:
      (x + x : F32)
    case False{}:
      +k2 = (k + n : U32)
      scalbnf.ovf(x, n, ix, k2, I32.is_gt(n, 50000) || I32.is_gt(k2, 254))

def scalbnf.k(+x: F32, +n: U32, +ix: U32, +k: U32) -> F32:
  scalbnf.nan(x, n, ix, k, U32.is_eq(k, 255))

def scalbnf.zero(+x: F32, +n: U32, +ix: U32, zero: Bool) -> F32:
  match zero:
    case True{}:
      x
    case False{}:
      +x2 = (x * 3.3554432000e+07 : F32)
      +ix2 = F32.bits(x2)
      scalbnf.k(x2, n, ix2, (U32.shrn((ix2 .&. 2139095040 : U32), 23n) - 25 : U32))

def scalbnf.sub(+x: F32, +n: U32, +ix: U32, +k: U32, sub: Bool) -> F32:
  match sub:
    case True{}:
      scalbnf.zero(x, n, ix, U32.is_eq((ix .&. 2147483647 : U32), 0))
    case False{}:
      scalbnf.k(x, n, ix, k)

def scalbnf(+x: F32, +n: U32) -> F32:
  +ix = F32.bits(x)
  +k = U32.shrn((ix .&. 2139095040 : U32), 23n)
  scalbnf.sub(x, n, ix, k, U32.is_eq(k, 0))

# __ieee754_sqrtf: bit by bit
def sqrtf.done(+m: U32, +q: U32) -> F32:
  F32.of_bits((U32.shrn(q, 1n) + 1056964608 + (m << 23n) : U32))

def sqrtf.r3(+m: U32, +q: U32, gt: Bool) -> F32:
  match gt:
    case True{}:
      sqrtf.done(m, (q + 2 : U32))
    case False{}:
      sqrtf.done(m, (q + (q .&. 1) : U32))

def sqrtf.r2(+m: U32, +q: U32, ge: Bool) -> F32:
  match ge:
    case True{}:
      sqrtf.r3(m, q, F32.is_gt((1.0 + 1.0e-30 : F32), 1.0))
    case False{}:
      sqrtf.done(m, q)

# use floating add to find out rounding direction
def sqrtf.r1(+m: U32, +q: U32, inexact: Bool) -> F32:
  match inexact:
    case True{}:
      sqrtf.r2(m, q, F32.is_ge((1.0 - 1.0e-30 : F32), 1.0))
    case False{}:
      sqrtf.done(m, q)

# while ( r != 0 ): 25 rounds, r = 0x01000000 >> round
def sqrtf.bits(c: Nat, +m: U32, +ix: U32, +s: U32, +q: U32, +r: U32) -> F32:
  match c:
    case 0n:
      sqrtf.r1(m, q, U32.is_ne(ix, 0))
    case 1n+p:
      +t = (s + r : U32)
      +le = Bool.not(I32.is_gt(t, ix))
      +ix2 = Bool.pick(U32, le, (ix - t : U32), ix)
      sqrtf.bits(p, m, (ix2 + ix2 : U32), Bool.pick(U32, le, (t + r : U32), s),
        Bool.pick(U32, le, (q + r : U32), q), U32.shrn(r, 1n))

def sqrtf.norm(+ix0: U32, +m0: U32) -> F32:
  +m = (m0 - 127 : U32)
  +ix1 = ((ix0 .&. 8388607) .|. 8388608 : U32)
  +ix2 = Bool.pick(U32, U32.is_ne((m .&. 1 : U32), 0), (ix1 + ix1 : U32), ix1)
  sqrtf.bits(25n, I32.asr(m, 1n), (ix2 + ix2 : U32), 0, 0, 16777216)

# subnormal x: for ( i = 0; ( ix & 0x00800000 ) == 0; i++ ) ix <<= 1
@unsafe def sqrtf.sub(+ix: U32, +i: U32, +m: U32) -> F32:
  sqrtf.sub.at(ix, i, m, U32.is_ne((ix .&. 8388608 : U32), 0))

@unsafe def sqrtf.sub.at(+ix: U32, +i: U32, +m: U32, done: Bool) -> F32:
  match done:
    case True{}:
      sqrtf.norm(ix, (m - (i - 1) : U32))
    case False{}:
      sqrtf.sub((ix << 1n : U32), (i + 1 : U32), m)

def sqrtf.m(+ix: U32, +m: U32, sub: Bool) -> F32:
  match sub:
    case True{}:
      sqrtf.sub(ix, 0, m)
    case False{}:
      sqrtf.norm(ix, m)

def sqrtf.neg(+x: F32, +ix: U32, neg: Bool) -> F32:
  match neg:
    case True{}:
      ((x - x) / (x - x) : F32)
    case False{}:
      +m = U32.shrn(ix, 23n)
      sqrtf.m(ix, m, U32.is_eq(m, 0))

def sqrtf.zero(+x: F32, +ix: U32, zero: Bool) -> F32:
  match zero:
    case True{}:
      x
    case False{}:
      sqrtf.neg(x, ix, I32.is_neg(ix))

def sqrtf.le0(+x: F32, +ix: U32, le0: Bool) -> F32:
  match le0:
    case True{}:
      sqrtf.zero(x, ix, U32.is_eq((ix .&. 2147483647 : U32), 0))
    case False{}:
      +m = U32.shrn(ix, 23n)
      sqrtf.m(ix, m, U32.is_eq(m, 0))

def sqrtf.inf(+x: F32, +ix: U32, inf: Bool) -> F32:
  match inf:
    case True{}:
      (x * x + x : F32)
    case False{}:
      sqrtf.le0(x, ix, Bool.not(I32.is_gt(ix, 0)))

def sqrtf(+x: F32) -> F32:
  +ix = F32.bits(x)
  sqrtf.inf(x, ix, U32.is_eq((ix .&. 2139095040 : U32), 2139095040))

# __kernel_sinf( x, y, iy ): sin on [-pi/4, pi/4], y the tail of x
def kernel_sinf.ret(+x: F32, +y: F32, +z: F32, +v: F32, +r: F32, iy0: Bool) -> F32:
  match iy0:
    case True{}:
      (x + v * (F32.neg(1.6666667163e-01) + z * r) : F32)
    case False{}:
      (x - ((z * (0.5 * y - v * r) - y) - v * F32.neg(1.6666667163e-01)) : F32)

def kernel_sinf.poly(+x: F32, +y: F32, +iy: U32) -> F32:
  +z = (x * x : F32)
  +v = (z * x : F32)
  +r = (8.3333337680e-03 + z * (F32.neg(1.9841270114e-04) + z * (2.7557314297e-06
    + z * (F32.neg(2.5050759689e-08) + z * 1.5896910177e-10))) : F32)
  kernel_sinf.ret(x, y, z, v, r, U32.is_eq(iy, 0))

def kernel_sinf.zero(+x: F32, +y: F32, +iy: U32, zero: Bool) -> F32:
  match zero:
    case True{}:
      x
    case False{}:
      kernel_sinf.poly(x, y, iy)

def kernel_sinf.small(+x: F32, +y: F32, +iy: U32, small: Bool) -> F32:
  match small:
    case True{}:
      kernel_sinf.zero(x, y, iy, U32.is_eq(I32.of_f32(x), 0))
    case False{}:
      kernel_sinf.poly(x, y, iy)

def kernel_sinf(+x: F32, +y: F32, +iy: U32) -> F32:
  kernel_sinf.small(x, y, iy, U32.is_lt((F32.bits(x) .&. 2147483647 : U32), 838860800))

# __kernel_cosf( x, y ): cos on [-pi/4, pi/4], y the tail of x
def kernel_cosf.big(+x: F32, +y: F32, +z: F32, +r: F32, +qx: F32) -> F32:
  +hz = (0.5 * z - qx : F32)
  +a = (1.0 - qx : F32)
  (a - (hz - (z * r - x * y)) : F32)

def kernel_cosf.qx(+ix: U32, big: Bool) -> F32:
  match big:
    case True{}:
      0.28125
    case False{}:
      F32.of_bits((ix - 16777216 : U32))

def kernel_cosf.ret(+x: F32, +y: F32, +ix: U32, +z: F32, +r: F32, small: Bool) -> F32:
  match small:
    case True{}:
      (1.0 - (0.5 * z - (z * r - x * y)) : F32)
    case False{}:
      kernel_cosf.big(x, y, z, r, kernel_cosf.qx(ix, U32.is_gt(ix, 1061683200)))

def kernel_cosf.poly(+x: F32, +y: F32, +ix: U32) -> F32:
  +z = (x * x : F32)
  +r = (z * (4.1666667908e-02 + z * (F32.neg(1.3888889225e-03) + z * (2.4801587642e-05
    + z * (F32.neg(2.7557314297e-07) + z * (2.0875723372e-09
    + z * F32.neg(1.1359647598e-11)))))) : F32)
  kernel_cosf.ret(x, y, ix, z, r, U32.is_lt(ix, 1050253722))

def kernel_cosf.zero(+x: F32, +y: F32, +ix: U32, zero: Bool) -> F32:
  match zero:
    case True{}:
      1.0
    case False{}:
      kernel_cosf.poly(x, y, ix)

def kernel_cosf.small(+x: F32, +y: F32, +ix: U32, small: Bool) -> F32:
  match small:
    case True{}:
      kernel_cosf.zero(x, y, ix, U32.is_eq(I32.of_f32(x), 0))
    case False{}:
      kernel_cosf.poly(x, y, ix)

def kernel_cosf(+x: F32, +y: F32) -> F32:
  +ix = (F32.bits(x) .&. 2147483647 : U32)
  kernel_cosf.small(x, y, ix, U32.is_lt(ix, 838860800))

# npio2_hw[ i ]: n * pi / 2 in float, its last 8 bits 0
def npio2_hw(i: Nat) -> U32:
  match i:
    case 0n:
      1070141184
    case 1n:
      1078529792
    case 2n:
      1083624192
    case 3n:
      1086918400
    case 4n:
      1090212608
    case 5n:
      1092012800
    case 6n:
      1093659904
    case 7n:
      1095307008
    case 8n:
      1096954112
    case 9n:
      1098601216
    case 10n:
      1099577856
    case 11n:
      1100401408
    case 12n:
      1101224960
    case 13n:
      1102048512
    case 14n:
      1102872064
    case 15n:
      1103695616
    case 16n:
      1104519168
    case 17n:
      1105342720
    case 18n:
      1106166272
    case 19n:
      1106989824
    case 20n:
      1107554816
    case 21n:
      1107966464
    case 22n:
      1108378368
    case 23n:
      1108790016
    case 24n:
      1109201920
    case 25n:
      1109613568
    case 26n:
      1110025472
    case 27n:
      1110437120
    case 28n:
      1110849024
    case 29n:
      1111260672
    case 30n:
      1111672576
    case _:
      1112084224

# __ieee754_rem_pio2f's answer: n and x - n * pi / 2 as y0 + y1
type Rem is Data:
  Rem{n: U32, y0: F32, y1: F32}

def rem_pio2f.sign(+n: U32, +y0: F32, +y1: F32, neg: Bool) -> Rem:
  match neg:
    case True{}:
      Rem{(0 - n : U32), F32.neg(y0), F32.neg(y1)}
    case False{}:
      Rem{n, y0, y1}

def rem_pio2f.fin(+hx: U32, +n: U32, +r: F32, +w: F32, +y0: F32) -> Rem:
  rem_pio2f.sign(n, y0, ((r - y0) - w : F32), I32.is_neg(hx))

# 3rd iteration needed, 74 bits acc
def rem_pio2f.it3(+hx: U32, +n: U32, +fn: F32, +r: F32, +w: F32, +y0: F32, more: Bool) -> Rem:
  match more:
    case True{}:
      +t = r
      +w2 = (fn * 6.0770943833e-11 : F32)
      +r2 = (t - w2 : F32)
      +w3 = (fn * 6.1232342629e-17 - ((t - r2) - w2) : F32)
      rem_pio2f.fin(hx, n, r2, w3, (r2 - w3 : F32))
    case False{}:
      rem_pio2f.fin(hx, n, r, w, y0)

# 2nd iteration needed, good to 57
def rem_pio2f.it2(+hx: U32, +n: U32, +fn: F32, +j: U32, +r: F32, +w: F32, +y0: F32,
    more: Bool) -> Rem:
  match more:
    case True{}:
      +t = r
      +w2 = (fn * 1.0804273188e-05 : F32)
      +r2 = (t - w2 : F32)
      +w3 = (fn * 6.0770999344e-11 - ((t - r2) - w2) : F32)
      +y02 = (r2 - w3 : F32)
      +i = (j - (U32.shrn(F32.bits(y02), 23n) .&. 255) : U32)
      rem_pio2f.it3(hx, n, fn, r2, w3, y02, I32.is_gt(i, 25))
    case False{}:
      rem_pio2f.fin(hx, n, r, w, y0)

def rem_pio2f.slow(+hx: U32, +ix: U32, +n: U32, +fn: F32, +r: F32, +w: F32) -> Rem:
  +j = U32.shrn(ix, 23n)
  +y0 = (r - w : F32)
  +i = (j - (U32.shrn(F32.bits(y0), 23n) .&. 255) : U32)
  rem_pio2f.it2(hx, n, fn, j, r, w, y0, I32.is_gt(i, 8))

# quick check no cancellation
def rem_pio2f.quick(+hx: U32, +ix: U32, +n: U32, +fn: F32, +r: F32, +w: F32, quick: Bool) -> Rem:
  match quick:
    case True{}:
      rem_pio2f.fin(hx, n, r, w, (r - w : F32))
    case False{}:
      rem_pio2f.slow(hx, ix, n, fn, r, w)

def rem_pio2f.lt32(+hx: U32, +ix: U32, +n: U32, +fn: F32, +r: F32, +w: F32, lt32: Bool) -> Rem:
  match lt32:
    case True{}:
      rem_pio2f.quick(hx, ix, n, fn, r, w,
        U32.is_ne((ix .&. 4294967040 : U32), npio2_hw(U32.to_nat((n - 1 : U32)))))
    case False{}:
      rem_pio2f.slow(hx, ix, n, fn, r, w)

# |x| ~<= 2^7*(pi/2), medium size
def rem_pio2f.medium(+x: F32, +hx: U32, +ix: U32) -> Rem:
  +t = fabsf(x)
  +n = I32.of_f32((t * 6.3661980629e-01 + 0.5 : F32))
  +fn = I32.to_f32(n)
  +r = (t - fn * 1.5707855225e+00 : F32)
  +w = (fn * 1.0804334124e-05 : F32)
  rem_pio2f.lt32(hx, ix, n, fn, r, w, I32.is_lt(n, 32))

# all other (large) arguments: inf or NaN gives NaN; the finite ones, which
# __kernel_rem_pio2f reduces with 2/pi's digits, are not ported (TACLeBench
# bounds that path's loops at 0 iterations, and no run reaches it: the
# driver checks that every argument stays below 2^7 * pi / 2); they give NaN
def rem_pio2f.large(+x: F32) -> Rem:
  Rem{0, ((x - x) / (x - x) : F32), ((x - x) / (x - x) : F32)}

def rem_pio2f.c(+x: F32, +hx: U32, +ix: U32, medium: Bool) -> Rem:
  match medium:
    case True{}:
      rem_pio2f.medium(x, hx, ix)
    case False{}:
      rem_pio2f.large(x)

# near pi/2: 24+24+24 bit pi; else 24+24 bit pi is OK
def rem_pio2f.pos(+z: F32, +c: F32) -> Rem:
  +y0 = (z - c : F32)
  Rem{1, y0, ((z - y0) - c : F32)}

def rem_pio2f.neg(+z: F32, +c: F32) -> Rem:
  +y0 = (z + c : F32)
  Rem{4294967295, y0, ((z - y0) + c : F32)}

def rem_pio2f.p1(+z: F32, ok: Bool) -> Rem:
  match ok:
    case True{}:
      rem_pio2f.pos(z, 1.0804334124e-05)
    case False{}:
      rem_pio2f.pos((z - 1.0804273188e-05 : F32), 6.0770999344e-11)

def rem_pio2f.n1(+z: F32, ok: Bool) -> Rem:
  match ok:
    case True{}:
      rem_pio2f.neg(z, 1.0804334124e-05)
    case False{}:
      rem_pio2f.neg((z + 1.0804273188e-05 : F32), 6.0770999344e-11)

# |x| < 3pi/4, special case with n=+-1
def rem_pio2f.one(+x: F32, +ix: U32, pos: Bool) -> Rem:
  match pos:
    case True{}:
      rem_pio2f.p1((x - 1.5707855225e+00 : F32), U32.is_ne((ix .&. 4294967280 : U32), 1070141392))
    case False{}:
      rem_pio2f.n1((x + 1.5707855225e+00 : F32), U32.is_ne((ix .&. 4294967280 : U32), 1070141392))

def rem_pio2f.b(+x: F32, +hx: U32, +ix: U32, one: Bool) -> Rem:
  match one:
    case True{}:
      rem_pio2f.one(x, ix, I32.is_gt(hx, 0))
    case False{}:
      rem_pio2f.c(x, hx, ix, U32.is_le(ix, 1128861568))

def rem_pio2f.a(+x: F32, +hx: U32, +ix: U32, small: Bool) -> Rem:
  match small:
    case True{}:
      Rem{0, x, 0.0}
    case False{}:
      rem_pio2f.b(x, hx, ix, U32.is_lt(ix, 1075235812))

# __ieee754_rem_pio2f
def rem_pio2f(+x: F32) -> Rem:
  +hx = F32.bits(x)
  +ix = (hx .&. 2147483647 : U32)
  rem_pio2f.a(x, hx, ix, U32.is_le(ix, 1061752792))

# cosf
def cosf.q(q: Nat, +y0: F32, +y1: F32) -> F32:
  match q:
    case 0n:
      kernel_cosf(y0, y1)
    case 1n:
      F32.neg(kernel_sinf(y0, y1, 1))
    case 2n:
      F32.neg(kernel_cosf(y0, y1))
    case _:
      kernel_sinf(y0, y1, 1)

def cosf.rem(r: Rem) -> F32:
  Rem{+n, +y0, +y1} = r
  cosf.q(U32.to_nat((n .&. 3 : U32)), y0, y1)

def cosf.nan(+x: F32, nan: Bool) -> F32:
  match nan:
    case True{}:
      (x - x : F32)
    case False{}:
      cosf.rem(rem_pio2f(x))

def cosf.small(+x: F32, +ix: U32, small: Bool) -> F32:
  match small:
    case True{}:
      kernel_cosf(x, 0.0)
    case False{}:
      cosf.nan(x, U32.is_ge(ix, 2139095040))

def cosf(+x: F32) -> F32:
  +ix = (F32.bits(x) .&. 2147483647 : U32)
  cosf.small(x, ix, U32.is_le(ix, 1061752792))

# sinf
def sinf.q(q: Nat, +y0: F32, +y1: F32) -> F32:
  match q:
    case 0n:
      kernel_sinf(y0, y1, 1)
    case 1n:
      kernel_cosf(y0, y1)
    case 2n:
      F32.neg(kernel_sinf(y0, y1, 1))
    case _:
      F32.neg(kernel_cosf(y0, y1))

def sinf.rem(r: Rem) -> F32:
  Rem{+n, +y0, +y1} = r
  sinf.q(U32.to_nat((n .&. 3 : U32)), y0, y1)

def sinf.nan(+x: F32, nan: Bool) -> F32:
  match nan:
    case True{}:
      (x - x : F32)
    case False{}:
      sinf.rem(rem_pio2f(x))

def sinf.small(+x: F32, +ix: U32, small: Bool) -> F32:
  match small:
    case True{}:
      kernel_sinf(x, 0.0, 0)
    case False{}:
      sinf.nan(x, U32.is_ge(ix, 2139095040))

def sinf(+x: F32) -> F32:
  +ix = (F32.bits(x) .&. 2147483647 : U32)
  sinf.small(x, ix, U32.is_le(ix, 1061752792))

# atanf
def atanhi(i: Nat) -> F32:
  match i:
    case 0n:
      4.6364760399e-01
    case 1n:
      7.8539812565e-01
    case 2n:
      9.8279368877e-01
    case _:
      1.5707962513e+00

def atanlo(i: Nat) -> F32:
  match i:
    case 0n:
      5.0121582440e-09
    case 1n:
      3.7748947079e-08
    case 2n:
      3.4473217170e-08
    case _:
      7.5497894159e-08

def atanf.sign(+z: F32, neg: Bool) -> F32:
  match neg:
    case True{}:
      F32.neg(z)
    case False{}:
      z

def atanf.fin(+hx: U32, +id: U32, +x: F32, +s: F32, noid: Bool) -> F32:
  match noid:
    case True{}:
      (x - x * s : F32)
    case False{}:
      +z = (atanhi(U32.to_nat(id)) - ((x * s - atanlo(U32.to_nat(id))) - x) : F32)
      atanf.sign(z, I32.is_neg(hx))

# atan(x) = atanhi[id] + atan of the reduced x: odd and even polynomials
def atanf.poly(+hx: U32, +id: U32, +x: F32) -> F32:
  +z = (x * x : F32)
  +w = (z * z : F32)
  +s1 = (z * (3.3333334327e-01 + w * (1.4285714924e-01 + w * (9.0908870101e-02
    + w * (6.6610731184e-02 + w * (4.9768779427e-02 + w * 1.6285819933e-02))))) : F32)
  +s2 = (w * (F32.neg(2.0000000298e-01) + w * (F32.neg(1.1111110449e-01)
    + w * (F32.neg(7.6918758452e-02) + w * (F32.neg(5.8335702866e-02)
    + w * F32.neg(3.6531571299e-02))))) : F32)
  atanf.fin(hx, id, x, (s1 + s2 : F32), I32.is_neg(id))

def atanf.red3(+hx: U32, +x: F32, lt: Bool) -> F32:
  match lt:
    case True{}:
      atanf.poly(hx, 2, ((x - 1.5) / (1.0 + 1.5 * x) : F32))
    case False{}:
      atanf.poly(hx, 3, (F32.neg(1.0) / x : F32))

def atanf.red2(+hx: U32, +x: F32, lt: Bool) -> F32:
  match lt:
    case True{}:
      atanf.poly(hx, 0, ((2.0 * x - 1.0) / (2.0 + x) : F32))
    case False{}:
      atanf.poly(hx, 1, ((x - 1.0) / (x + 1.0) : F32))

def atanf.red(+hx: U32, +ix: U32, +x: F32, lt: Bool) -> F32:
  match lt:
    case True{}:
      atanf.red2(hx, x, U32.is_lt(ix, 1060110336))
    case False{}:
      atanf.red3(hx, x, U32.is_lt(ix, 1075576832))

def atanf.tiny2(+x: F32, +hx: U32, inexact: Bool) -> F32:
  match inexact:
    case True{}:
      x
    case False{}:
      atanf.poly(hx, 4294967295, x)

def atanf.tiny(+x: F32, +hx: U32, tiny: Bool) -> F32:
  match tiny:
    case True{}:
      atanf.tiny2(x, hx, F32.is_gt((1.0e30 + x : F32), 1.0))
    case False{}:
      atanf.poly(hx, 4294967295, x)

def atanf.small(+x: F32, +hx: U32, +ix: U32, small: Bool) -> F32:
  match small:
    case True{}:
      atanf.tiny(x, hx, U32.is_lt(ix, 822083584))
    case False{}:
      atanf.red(hx, ix, fabsf(x), U32.is_lt(ix, 1066926080))

def atanf.inf(+x: F32, +hx: U32, nan: Bool) -> F32:
  match nan:
    case True{}:
      (x + x : F32)
    case False{}:
      Bool.pick(F32, I32.is_gt(hx, 0), (atanhi(3n) + atanlo(3n) : F32),
        (F32.neg(atanhi(3n)) - atanlo(3n) : F32))

def atanf.big(+x: F32, +hx: U32, +ix: U32, big: Bool) -> F32:
  match big:
    case True{}:
      atanf.inf(x, hx, U32.is_gt(ix, 2139095040))
    case False{}:
      atanf.small(x, hx, ix, U32.is_lt(ix, 1054867456))

def atanf(+x: F32) -> F32:
  +hx = F32.bits(x)
  +ix = (hx .&. 2147483647 : U32)
  atanf.big(x, hx, ix, U32.is_ge(ix, 1350565888))

# __ieee754_powf( x, y )
def pow.bp(k: Nat) -> F32:
  match k:
    case 0n:
      1.0
    case _:
      1.5

def pow.dp_h(k: Nat) -> F32:
  match k:
    case 0n:
      0.0
    case _:
      5.84960938e-01

def pow.dp_l(k: Nat) -> F32:
  match k:
    case 0n:
      0.0
    case _:
      1.56322085e-06

def pow.out(+s: F32, +n: U32, +z: F32, +j: U32, sub: Bool) -> F32:
  match sub:
    case True{}:
      (s * scalbnf(z, n) : F32)
    case False{}:
      (s * F32.of_bits(j) : F32)

# compute 2**(p_h+p_l)
def pow.exp2(+s: F32, +n: U32, +p_l: F32, +p_h: F32) -> F32:
  +t = F32.of_bits((F32.bits((p_l + p_h : F32)) .&. 4294963200 : U32))
  +u = (t * 6.93145752e-01 : F32)
  +v = ((p_l - (t - p_h)) * 6.9314718246e-01 + t * 1.42860654e-06 : F32)
  +z = (u + v : F32)
  +w = (v - (z - u) : F32)
  +tt = (z * z : F32)
  +t1 = (z - tt * (1.6666667163e-01 + tt * (F32.neg(2.7777778450e-03) + tt * (6.6137559770e-05
    + tt * (F32.neg(1.6533901999e-06) + tt * 4.1381369442e-08)))) : F32)
  +r = ((z * t1) / (t1 - 2.0) - (w + z * w) : F32)
  +z2 = (1.0 - (r - z) : F32)
  +j = (F32.bits(z2) + (n << 23n) : U32)
  pow.out(s, n, z2, j, Bool.not(I32.is_gt(I32.asr(j, 23n), 0)))

# if |z| > 0.5, set n = [z+0.5]
def pow.n2(+s: F32, +j: U32, +k: U32, +p_l: F32, +p_h: F32, big: Bool) -> F32:
  match big:
    case True{}:
      +n0 = (j + U32.shrn(8388608, U32.to_nat((k + 1 : U32))) : U32)
      +k2 = (U32.shrn((n0 .&. 2147483647 : U32), 23n) - 127 : U32)
      +t = F32.of_bits((n0 .&. U32.not(U32.shrn(8388607, U32.to_nat(k2))) : U32))
      +n1 = U32.shrn(((n0 .&. 8388607) .|. 8388608 : U32), U32.to_nat((23 - k2 : U32)))
      pow.exp2(s, Bool.pick(U32, I32.is_neg(j), (0 - n1 : U32), n1), p_l, (p_h - t : F32))
    case False{}:
      pow.exp2(s, 0, p_l, p_h)

def pow.n(+s: F32, +j: U32, +p_l: F32, +p_h: F32) -> F32:
  +i = (j .&. 2147483647 : U32)
  pow.n2(s, j, (U32.shrn(i, 23n) - 127 : U32), p_l, p_h, U32.is_gt(i, 1056964608))

# z == -150: underflow if p_l <= z - p_h
def pow.eq150(+s: F32, +j: U32, +p_l: F32, +p_h: F32, under: Bool) -> F32:
  match under:
    case True{}:
      (s * 1.0e-30 * 1.0e-30 : F32)
    case False{}:
      pow.n(s, j, p_l, p_h)

def pow.is150(+s: F32, +j: U32, +z: F32, +p_l: F32, +p_h: F32, eq: Bool) -> F32:
  match eq:
    case True{}:
      pow.eq150(s, j, p_l, p_h, F32.is_le(p_l, (z - p_h : F32)))
    case False{}:
      pow.n(s, j, p_l, p_h)

# z <= -150: underflow
def pow.under(+s: F32, +j: U32, +z: F32, +p_l: F32, +p_h: F32, under: Bool) -> F32:
  match under:
    case True{}:
      (s * 1.0e-30 * 1.0e-30 : F32)
    case False{}:
      pow.is150(s, j, z, p_l, p_h, U32.is_eq(j, 3272998912))

# z == 128: overflow if p_l + ovt > z - p_h
def pow.eq128(+s: F32, +j: U32, +p_l: F32, +p_h: F32, over: Bool) -> F32:
  match over:
    case True{}:
      (s * 1.0e30 * 1.0e30 : F32)
    case False{}:
      pow.n(s, j, p_l, p_h)

def pow.is128(+s: F32, +j: U32, +z: F32, +p_l: F32, +p_h: F32, eq: Bool) -> F32:
  match eq:
    case True{}:
      pow.eq128(s, j, p_l, p_h, F32.is_gt((p_l + 4.2995665694e-08 : F32), (z - p_h : F32)))
    case False{}:
      pow.under(s, j, z, p_l, p_h, U32.is_gt((j .&. 2147483647 : U32), 1125515264))

# z > 128: overflow
def pow.over(+s: F32, +j: U32, +z: F32, +p_l: F32, +p_h: F32, over: Bool) -> F32:
  match over:
    case True{}:
      (s * 1.0e30 * 1.0e30 : F32)
    case False{}:
      pow.is128(s, j, z, p_l, p_h, U32.is_eq(j, 1124073472))

# split up y into y1+y2 and compute (y1+y2)*(t1+t2), log2(x) = t1 + t2
def pow.mul(+y: F32, +hx: U32, +yisint: U32, +t1: F32, +t2: F32) -> F32:
  +s = Bool.pick(F32, U32.is_eq(((U32.shrn(hx, 31n) - 1) .|. (yisint - 1) : U32), 0),
    F32.neg(1.0), 1.0)
  +y1 = F32.of_bits((F32.bits(y) .&. 4294963200 : U32))
  +p_l = ((y - y1) * t1 + y * t2 : F32)
  +p_h = (y1 * t1 : F32)
  +z = (p_l + p_h : F32)
  +j = F32.bits(z)
  pow.over(s, j, z, p_l, p_h, I32.is_gt(j, 1124073472))

# log2(|x|) as t1 + t2, ax = |x| normalized to [sqrt(3/2)/2, sqrt(3)) by k
def pow.log2(+y: F32, +hx: U32, +yisint: U32, +k: U32, +n: U32, +ix: U32) -> F32:
  +kn = U32.to_nat(k)
  +bpk = pow.bp(kn)
  +ax = F32.of_bits(ix)
  +u = (ax - bpk : F32)
  +v = (1.0 / (ax + bpk) : F32)
  +s = (u * v : F32)
  +s_h = F32.of_bits((F32.bits(s) .&. 4294963200 : U32))
  +t_h = F32.of_bits(((U32.shrn(ix, 1n) .|. 536870912) + 262144 + (k << 21n) : U32))
  +t_l = (ax - (t_h - bpk) : F32)
  +s_l = (v * ((u - s_h * t_h) - s_h * t_l) : F32)
  +s2 = (s * s : F32)
  +r0 = (s2 * s2 * (6.0000002384e-01 + s2 * (4.2857143283e-01 + s2 * (3.3333334327e-01
    + s2 * (2.7272811532e-01 + s2 * (2.3066075146e-01 + s2 * 2.0697501302e-01))))) : F32)
  +r = (r0 + s_l * (s_h + s) : F32)
  +s2h = (s_h * s_h : F32)
  +t_h2 = F32.of_bits((F32.bits((3.0 + s2h + r : F32)) .&. 4294963200 : U32))
  +t_l2 = (r - ((t_h2 - 3.0) - s2h) : F32)
  +u2 = (s_h * t_h2 : F32)
  +v2 = (s_l * t_h2 + t_l2 * s : F32)
  +p_h = F32.of_bits((F32.bits((u2 + v2 : F32)) .&. 4294963200 : U32))
  +p_l = (v2 - (p_h - u2) : F32)
  +z_h = (9.6179199219e-01 * p_h : F32)
  +z_l = (4.7017383622e-06 * p_h + p_l * 9.6179670095e-01 + pow.dp_l(kn) : F32)
  +t = I32.to_f32(n)
  +t1 = F32.of_bits((F32.bits((((z_h + z_l) + pow.dp_h(kn)) + t : F32)) .&. 4294963200 : U32))
  pow.mul(y, hx, yisint, t1, (z_l - (((t1 - t) - pow.dp_h(kn)) - z_h) : F32))

# determine interval: |x| < sqrt(3/2), |x| < sqrt(3), else halved
def pow.k2(+y: F32, +hx: U32, +yisint: U32, +n: U32, +ix: U32, lt: Bool) -> F32:
  match lt:
    case True{}:
      pow.log2(y, hx, yisint, 1, n, ix)
    case False{}:
      pow.log2(y, hx, yisint, 0, (n + 1 : U32), (ix - 8388608 : U32))

def pow.k1(+y: F32, +hx: U32, +yisint: U32, +n: U32, +ix: U32, +j: U32, le: Bool) -> F32:
  match le:
    case True{}:
      pow.log2(y, hx, yisint, 0, n, ix)
    case False{}:
      pow.k2(y, hx, yisint, n, ix, U32.is_lt(j, 6140887))

def pow.norm(+y: F32, +hx: U32, +yisint: U32, +n0: U32, +ix: U32) -> F32:
  +n = (n0 + (U32.shrn(ix, 23n) - 127) : U32)
  +j = (ix .&. 8388607 : U32)
  pow.k1(y, hx, yisint, n, (j .|. 1065353216 : U32), j, U32.is_le(j, 1885297))

# take care subnormal number
def pow.sub(+y: F32, +hx: U32, +yisint: U32, +ax: F32, +ix: U32, sub: Bool) -> F32:
  match sub:
    case True{}:
      pow.norm(y, hx, yisint, (0 - 24 : U32), F32.bits((ax * 16777216.0 : F32)))
    case False{}:
      pow.norm(y, hx, yisint, 0, ix)

# |y| is huge: over/underflow if x is not close to one, else log(x) by its series
def pow.huge2(+x: F32, +y: F32, +hx: U32, +hy: U32, +yisint: U32, far: Bool) -> F32:
  match far:
    case True{}:
      Bool.pick(F32, I32.is_gt(hy, 0), (1.0e30 * 1.0e30 : F32), (1.0e-30 * 1.0e-30 : F32))
    case False{}:
      +t = (x - 1.0 : F32)
      +w = ((t * t) * (0.5 - t * (0.333333333333 - t * 0.25)) : F32)
      +u = (1.4426879883e+00 * t : F32)
      +v = (t * 7.0526075433e-06 - w * 1.4426950216e+00 : F32)
      +t1 = F32.of_bits((F32.bits((u + v : F32)) .&. 4294963200 : U32))
      pow.mul(y, hx, yisint, t1, (v - (t1 - u) : F32))

def pow.huge(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +yisint: U32, far: Bool) -> F32:
  match far:
    case True{}:
      Bool.pick(F32, I32.is_neg(hy), (1.0e30 * 1.0e30 : F32), (1.0e-30 * 1.0e-30 : F32))
    case False{}:
      pow.huge2(x, y, hx, hy, yisint, U32.is_gt(ix, 1065353223))

def pow.y(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +yisint: U32, +ax: F32,
    huge: Bool) -> F32:
  match huge:
    case True{}:
      pow.huge(x, y, hx, hy, ix, yisint, U32.is_lt(ix, 1065353208))
    case False{}:
      pow.sub(y, hx, yisint, ax, ix, U32.is_lt(ix, 8388608))

# (x<0)**(non-int) is NaN
def pow.negx(+x: F32, +y: F32, +hx: U32, +hy: U32, +iy: U32, +ix: U32, +yisint: U32,
    +ax: F32, nan: Bool) -> F32:
  match nan:
    case True{}:
      ((x - x) / (x - x) : F32)
    case False{}:
      pow.y(x, y, hx, hy, ix, yisint, ax, U32.is_gt(iy, 1291845632))

# special value of x: +-0, +-inf, +-1
def pow.spx3(+yisint: U32, +z: F32, nan: Bool) -> F32:
  match nan:
    case True{}:
      ((z - z) / (z - z) : F32)
    case False{}:
      Bool.pick(F32, U32.is_eq(yisint, 1), F32.neg(z), z)

def pow.spx2(+ix: U32, +yisint: U32, +z: F32, neg: Bool) -> F32:
  match neg:
    case True{}:
      pow.spx3(yisint, z, U32.is_eq(((ix - 1065353216) .|. yisint : U32), 0))
    case False{}:
      z

def pow.spx(+hx: U32, +ix: U32, +yisint: U32, +ax: F32, inv: Bool) -> F32:
  match inv:
    case True{}:
      pow.spx2(ix, yisint, (1.0 / ax : F32), I32.is_neg(hx))
    case False{}:
      pow.spx2(ix, yisint, ax, I32.is_neg(hx))

def pow.x(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32, +ax: F32,
    sp: Bool) -> F32:
  match sp:
    case True{}:
      pow.spx(hx, ix, yisint, ax, I32.is_neg(hy))
    case False{}:
      pow.negx(x, y, hx, hy, iy, ix, yisint, ax,
        U32.is_eq(((U32.shrn(hx, 31n) - 1) .|. yisint : U32), 0))

def pow.ax(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32) -> F32:
  pow.x(x, y, hx, hy, ix, iy, yisint, fabsf(x),
    U32.is_eq(ix, 2139095040) || U32.is_eq(ix, 0) || U32.is_eq(ix, 1065353216))

# y is 0.5: sqrt(x) when x >= +0
def pow.half2(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32,
    pos: Bool) -> F32:
  match pos:
    case True{}:
      sqrtf(x)
    case False{}:
      pow.ax(x, y, hx, hy, ix, iy, yisint)

def pow.half(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32,
    half: Bool) -> F32:
  match half:
    case True{}:
      pow.half2(x, y, hx, hy, ix, iy, yisint, Bool.not(I32.is_neg(hx)))
    case False{}:
      pow.ax(x, y, hx, hy, ix, iy, yisint)

# y is 2
def pow.two(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32,
    two: Bool) -> F32:
  match two:
    case True{}:
      (x * x : F32)
    case False{}:
      pow.half(x, y, hx, hy, ix, iy, yisint, U32.is_eq(hy, 1056964608))

# y is +-1
def pow.one2(+x: F32, neg: Bool) -> F32:
  match neg:
    case True{}:
      (1.0 / x : F32)
    case False{}:
      x

def pow.one(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32,
    one: Bool) -> F32:
  match one:
    case True{}:
      pow.one2(x, I32.is_neg(hy))
    case False{}:
      pow.two(x, y, hx, hy, ix, iy, yisint, U32.is_eq(hy, 1073741824))

# y is +-inf
def pow.inf2(+y: F32, +hy: U32, big: Bool) -> F32:
  match big:
    case True{}:
      Bool.pick(F32, Bool.not(I32.is_neg(hy)), y, 0.0)
    case False{}:
      Bool.pick(F32, I32.is_neg(hy), F32.neg(y), 0.0)

def pow.inf1(+y: F32, +hy: U32, +ix: U32, one: Bool) -> F32:
  match one:
    case True{}:
      (y - y : F32)
    case False{}:
      pow.inf2(y, hy, U32.is_gt(ix, 1065353216))

def pow.inf(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, +yisint: U32,
    inf: Bool) -> F32:
  match inf:
    case True{}:
      pow.inf1(y, hy, ix, U32.is_eq(ix, 1065353216))
    case False{}:
      pow.one(x, y, hx, hy, ix, iy, yisint, U32.is_eq(iy, 1065353216))

# yisint: 0 if y is not an integer, 1 if an odd one, 2 if an even one (when x < 0)
def pow.yisint3(+iy: U32, int: Bool) -> U32:
  match int:
    case True{}:
      +k = (U32.shrn(iy, 23n) - 127 : U32)
      +j = U32.shrn(iy, U32.to_nat((23 - k : U32)))
      Bool.pick(U32, U32.is_eq(U32.shln(j, U32.to_nat((23 - k : U32))), iy), (2 - (j .&. 1) : U32), 0)
    case False{}:
      0

def pow.yisint2(+iy: U32, even: Bool) -> U32:
  match even:
    case True{}:
      2
    case False{}:
      pow.yisint3(iy, U32.is_ge(iy, 1065353216))

def pow.yisint(+iy: U32, neg: Bool) -> U32:
  match neg:
    case True{}:
      pow.yisint2(iy, U32.is_ge(iy, 1266679808))
    case False{}:
      0

# +-NaN return x+y
def pow.nan(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, nan: Bool) -> F32:
  match nan:
    case True{}:
      (x + y : F32)
    case False{}:
      +yisint = pow.yisint(iy, I32.is_neg(hx))
      pow.inf(x, y, hx, hy, ix, iy, yisint, U32.is_eq(iy, 2139095040))

def pow.isnan(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32) -> F32:
  pow.nan(x, y, hx, hy, ix, iy, U32.is_gt(ix, 2139095040) || U32.is_gt(iy, 2139095040))

# x == -1 and y is +-inf
def pow.m1inf(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, inf: Bool) -> F32:
  match inf:
    case True{}:
      1.0
    case False{}:
      pow.isnan(x, y, hx, hy, ix, iy)

def pow.m1(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, m1: Bool) -> F32:
  match m1:
    case True{}:
      pow.m1inf(x, y, hx, hy, ix, iy, U32.is_ne(isinff(y), 0))
    case False{}:
      pow.isnan(x, y, hx, hy, ix, iy)

# x == 1
def pow.x1(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, one: Bool) -> F32:
  match one:
    case True{}:
      1.0
    case False{}:
      pow.m1(x, y, hx, hy, ix, iy, F32.is_eq(x, F32.neg(1.0)))

# y == 0: x**0 = 1
def pow.y0(+x: F32, +y: F32, +hx: U32, +hy: U32, +ix: U32, +iy: U32, zero: Bool) -> F32:
  match zero:
    case True{}:
      1.0
    case False{}:
      pow.x1(x, y, hx, hy, ix, iy, F32.is_eq(x, 1.0))

def powf(+x: F32, +y: F32) -> F32:
  +hx = F32.bits(x)
  +hy = F32.bits(y)
  +iy = (hy .&. 2147483647 : U32)
  pow.y0(x, y, hx, hy, (hx .&. 2147483647 : U32), iy, U32.is_eq(iy, 0))

# Buffers
# -------

# assemblage.c's 2- and 3-cell communication buffers (C: double x[2], x[3])
type B2 is Data:
  B2{c0: F32, c1: F32}

type B3 is Data:
  B3{c0: F32, c1: F32, c2: F32}

# buf[i], for a buffer given by its cells
def B2.at(+i: U32, +c0: F32, +c1: F32) -> F32:
  Bool.pick(F32, U32.is_eq(i, 0), c0, c1)

def B3.at(+i: U32, +c0: F32, +c1: F32, +c2: F32) -> F32:
  Bool.pick(F32, U32.is_eq(i, 0), c0, Bool.pick(F32, U32.is_eq(i, 1), c1, c2))

# buf[i] = v
def B2.set(b: B2, +i: U32, +v: F32) -> B2:
  B2{+c0, +c1} = b
  B2{Bool.pick(F32, U32.is_eq(i, 0), v, c0), Bool.pick(F32, U32.is_eq(i, 1), v, c1)}

def B3.set(b: B3, +i: U32, +v: F32) -> B3:
  B3{+c0, +c1, +c2} = b
  B3{Bool.pick(F32, U32.is_eq(i, 0), v, c0), Bool.pick(F32, U32.is_eq(i, 1), v, c1),
    Bool.pick(F32, U32.is_eq(i, 2), v, c2)}

# if (c) buf[i] = v
def B2.put(c: Bool, b: B2, +i: U32, +v: F32) -> B2:
  match c:
    case True{}:
      B2.set(b, i, v)
    case False{}:
      b

# must_write (com_patterns.h) for the protocol all these buffers use (no
# prefix, periodic pattern {true, false}): instance n writes iff n % 2 == 0
def must_write(+n: U32) -> Bool:
  U32.is_eq((n % 2 : U32), 0)

# the write cell after a write on c
def next_cell(c: Bool, +i: U32) -> U32:
  Bool.pick(U32, c, ((i + 1) % 2 : U32), i)

# aircraft_dynamics
# -----------------

# aircraft_dynamics's statics: the state (u, w, q, theta, h) and debut
type AdS is Data:
  AdS{u: F32, w: F32, q: F32, theta: F32, h: F32, debut: Bool}

# its new statics and its outputs (aircraft_dynamics_outs_t)
type AdOut is Data:
  AdOut{s: AdS, va: F32, vz: F32, q: F32, az: F32, h: F32}

# Flight dynamics: ODE solver, Euler method with fixed-step dt = 0.005 s
def aircraft_dynamics.go(+u: F32, +w: F32, +q: F32, +theta: F32, +h: F32, +delta_e: F32,
    +thrust: F32) -> AdOut:
  +rho = (1.225 * powf((1.0 + F32.neg(0.0065) / 288.15 * h : F32),
    (F32.neg(9.80665) / (287.05 * F32.neg(0.0065)) - 1.0 : F32)) : F32)
  +alpha = atanf((w / u : F32))
  +v = sqrtf((u * u + w * w : F32))
  +qbar = (0.5 * rho * v * v : F32)
  +cl = (0.193 * delta_e + 5.5 * (alpha - F32.neg(0.05)) : F32)
  +cd = (0.016 + 0.05 * delta_e + 2.5 * (alpha - F32.neg(0.05)) * (alpha - F32.neg(0.05)) : F32)
  +cm = (0.04 + F32.neg(1.5) * delta_e + F32.neg(0.83) * alpha
    + 0.5 * F32.neg(30.0) * q * 4.29 / v : F32)
  +xa = (F32.neg(qbar) * 122.6 * (cd * cosf(alpha) - cl * sinf(alpha)) : F32)
  +za = (F32.neg(qbar) * 122.6 * (cd * sinf(alpha) + cl * cosf(alpha)) : F32)
  +ma = (qbar * 4.29 * 122.6 * cm : F32)
  +o_vz = (w * cosf(theta) - u * sinf(theta) : F32)
  +o_az = (9.80665 * cosf(theta) + za / 57837.5 : F32)
  +u_dot = (F32.neg(9.80665) * sinf(theta) - q * w + (xa + thrust) / 57837.5 : F32)
  +w_dot = (9.80665 * cosf(theta) + q * u + za / 57837.5 : F32)
  +q_dot = (ma / 3781272.0 : F32)
  +h_dot = (u * sinf(theta) - w * cosf(theta) : F32)
  AdOut{AdS{(u + 0.005 * u_dot : F32), (w + 0.005 * w_dot : F32), (q + 0.005 * q_dot : F32),
    (theta + 0.005 * q : F32), (h + 0.005 * h_dot : F32), False{}}, v, o_vz, q, o_az, h}

# on the first call (debut): the trim state
def aircraft_dynamics.start(debut: Bool, +u: F32, +w: F32, +q: F32, +theta: F32, +h: F32,
    +delta_e: F32, +thrust: F32) -> AdOut:
  match debut:
    case True{}:
      aircraft_dynamics.go((230.0 * cosf(0.026485847681737) : F32),
        (230.0 * sinf(0.026485847681737) : F32), 0.0, 0.026485847681737, 10000.0, delta_e,
        thrust)
    case False{}:
      aircraft_dynamics.go(u, w, q, theta, h, delta_e, thrust)

def aircraft_dynamics(s: AdS, +delta_e: F32, +thrust: F32) -> AdOut:
  AdS{+u, +w, +q, +theta, +h, debut} = s
  aircraft_dynamics.start(debut, u, w, q, theta, h, delta_e, thrust)

# State
# -----

# elevator's statics (y, x1, x2) and elevator489_fun's write cell
type El is Data:
  El{y: F32, x1: F32, x2: F32, wcell: U32}

# aircraft_dynamics495_fun's statics: read cells, write cells, instance
type AdT is Data:
  AdT{de_rc: U32, t_rc: U32, va_wc: U32, vz_wc: U32, q_wc: U32, az_wc: U32, h_wc: U32, inst: U32}

# h_filter_100's statics (y, x1, x2, debut) and h_filter_100446_fun's
type HF is Data:
  HF{y: F32, x1: F32, x2: F32, debut: Bool, rcell: U32, wcell: U32, inst: U32}

# altitude_hold_50's statics (y, integrator) and altitude_hold_50464_fun's
type Alt is Data:
  Alt{y: F32, integ: F32, rcell: U32}

# Vz_control_50's statics (y, integrator) and Vz_control_50483_fun's
type VzC is Data:
  VzC{y: F32, integ: F32, vz_rc: U32, q_rc: U32, az_rc: U32}

# Everything else thread 2 keeps between steps: the statics above,
# assemblage.c's globals it reads or writes (named after their C names,
# shortened): de_el: Vz_control_50483_delta_e_c_elevator489_delta_e_c; de:
# elevator489_delta_e_aircraft_dynamics495_delta_e; t:
# engine486_T_aircraft_dynamics495_T; ad_x: aircraft_dynamics495_x_x_filter_..;
# hf_alt: h_filter_100446_h_f_altitude_hold_50464_h_f; h_c_alt:
# h_c_altitude_hold_50464_h_c; vz_c_vz: altitude_hold_50464_Vz_c_Vz_control_..;
# vzf_vz, qf_vz, azf_vz: {Vz,q,az}_filter_.._Vz_control_50483_..; dec:
# Vz_control_50483_delta_e_c_delta_e_c; h_c: the altitude command
# (assemblage_includes.c's h_c); and the hash
type R is Data:
  R{el: El, adt: AdT, hf: HF, alt: Alt, vzc: VzC, de_el: F32, de: B3, t: B3, ad_va: B2,
    ad_vz: B2, ad_q: B2, ad_az: B2, ad_h: B2, hf_alt: B2, h_c_alt: F32, vz_c_vz: F32,
    vzf_vz: B2, qf_vz: B2, azf_vz: B2, dec: F32, h_c: F32, h: U32}

# Thread 2's state: aircraft_dynamics's statics and the rest
type W is Data:
  W{ads: AdS, r: R}

# Tasks
# -----
# Each is assemblage.c's task function with the assemblage_includes.c node
# it calls written in place (aircraft_dynamics is its own def, above).

# elevator489_fun: delta_e = elevator( delta_e_c ) into the elevator buffer;
# elevator: y = x1, x1 += dt * x2, x2 += dt * (-omega^2 x1 - 2 xi omega x2 +
# omega^2 delta_e_c), omega = 25, xi = 0.85
def elevator489_fun(w: W) -> W:
  W{ads, R{El{_, +x1, +x2, +wc}, adt, hf, alt, vzc, +de_el, de, t, ad_va, ad_vz, ad_q, ad_az,
    ad_h, hf_alt, +h_c_alt, +vz_c_vz, vzf_vz, qf_vz, azf_vz, +dec, +h_c, +h}} = w
  +x2_dot = (F32.neg(25.0) * 25.0 * x1 - 2.0 * 0.85 * 25.0 * x2 + 25.0 * 25.0 * de_el : F32)
  W{ads, R{El{x1, (x1 + 0.005 * x2 : F32), (x2 + 0.005 * x2_dot : F32), ((wc + 1) % 3 : U32)},
    adt, hf, alt, vzc, de_el, B3.set(de, wc, x1), t, ad_va, ad_vz, ad_q, ad_az, ad_h, hf_alt,
    h_c_alt, vz_c_vz, vzf_vz, qf_vz, azf_vz, dec, h_c, h}}

# aircraft_dynamics495_fun, after aircraft_dynamics: its outputs into their
# buffers on even instances
def aircraft_dynamics495_fun.k(r: R, o: AdOut) -> W:
  R{el, AdT{+de_rc, +t_rc, +va_wc, +vz_wc, +q_wc, +az_wc, +h_wc, +inst}, hf, alt, vzc, +de_el,
    de, t, ad_va, ad_vz, ad_q, ad_az, ad_h, hf_alt, +h_c_alt, +vz_c_vz, vzf_vz, qf_vz, azf_vz,
    +dec, +h_c, +h} = r
  AdOut{s, +va, +vz, +q, +az, +hh} = o
  +mw = must_write(inst)
  W{s, R{el, AdT{de_rc, t_rc, next_cell(mw, va_wc), next_cell(mw, vz_wc), next_cell(mw, q_wc),
    next_cell(mw, az_wc), next_cell(mw, h_wc), (inst + 1 : U32)}, hf, alt, vzc, de_el, de, t,
    B2.put(mw, ad_va, va_wc, va), B2.put(mw, ad_vz, vz_wc, vz), B2.put(mw, ad_q, q_wc, q),
    B2.put(mw, ad_az, az_wc, az), B2.put(mw, ad_h, h_wc, hh), hf_alt, h_c_alt, vz_c_vz, vzf_vz,
    qf_vz, azf_vz, dec, h_c, h}}

# aircraft_dynamics495_fun: aircraft_dynamics( delta_e[ delta_e_rcell ],
# T[ T_rcell ], &outs )
def aircraft_dynamics495_fun(w: W) -> W:
  W{ads, R{el, AdT{+de_rc, +t_rc, +va_wc, +vz_wc, +q_wc, +az_wc, +h_wc, +inst}, hf, alt, vzc,
    +de_el, B3{+de0, +de1, +de2}, B3{+t0, +t1, +t2}, ad_va, ad_vz, ad_q, ad_az, ad_h, hf_alt,
    +h_c_alt, +vz_c_vz, vzf_vz, qf_vz, azf_vz, +dec, +h_c, +h}} = w
  +delta_e = B3.at(de_rc, de0, de1, de2)
  +thrust = B3.at(t_rc, t0, t1, t2)
  aircraft_dynamics495_fun.k(R{el, AdT{((de_rc + 1) % 3 : U32), ((t_rc + 1) % 3 : U32), va_wc,
    vz_wc, q_wc, az_wc, h_wc, inst}, hf, alt, vzc, de_el, B3{de0, de1, de2}, B3{t0, t1, t2},
    ad_va, ad_vz, ad_q, ad_az, ad_h, hf_alt, h_c_alt, vz_c_vz, vzf_vz, qf_vz, azf_vz, dec, h_c,
    h}, aircraft_dynamics(ads, delta_e, thrust))

# h_filter_100's state on its first call (debut): x1 = h_eq * (1 + a1 - b1), x2 = h_eq
def h_filter_100.x1(debut: Bool, +x: F32) -> F32:
  match debut:
    case True{}:
      (10000.0 * (1.0 + F32.neg(1.734903205885821) - 0.016239246974013) : F32)
    case False{}:
      x

def h_filter_100.x2(debut: Bool, +x: F32) -> F32:
  match debut:
    case True{}:
      10000.0
    case False{}:
      x

# h_filter_100446_fun: h_f = h_filter_100( h[ h_rcell ] ), written on even
# instances; h_filter_100: y = x2, x1 = -a0 x2 + b0 h, x2 = x1 - a1 x2 + b1 h
def h_filter_100446_fun(w: W) -> W:
  W{ads, R{el, adt, HF{_, +x1o, +x2o, +debut, +rc, +wc, +inst}, alt, vzc, +de_el, de, t, ad_va,
    ad_vz, ad_q, ad_az, B2{+h0, +h1}, hf_alt, +h_c_alt, +vz_c_vz, vzf_vz, qf_vz, azf_vz, +dec,
    +h_c, +h}} = w
  +hin = B2.at(rc, h0, h1)
  +x1 = h_filter_100.x1(debut, x1o)
  +x2 = h_filter_100.x2(debut, x2o)
  +mw = must_write(inst)
  +f1 = (F32.neg(0.766000101841272) * x2 + 0.014857648981438 * hin : F32)
  +f2 = (x1 - F32.neg(1.734903205885821) * x2 + 0.016239246974013 * hin : F32)
  W{ads, R{el, adt, HF{x2, f1, f2, False{}, ((rc + 1) % 2 : U32), next_cell(mw, wc),
    (inst + 1 : U32)}, alt, vzc, de_el, de, t, ad_va, ad_vz, ad_q, ad_az, B2{h0, h1},
    B2.put(mw, hf_alt, wc, x2), h_c_alt, vz_c_vz, vzf_vz, qf_vz, azf_vz, dec, h_c, h}}

# h_c0_fun: h_c = input_h_c( ) (the command)
def h_c0_fun(w: W) -> W:
  W{ads, R{el, adt, hf, alt, vzc, +de_el, de, t, ad_va, ad_vz, ad_q, ad_az, ad_h, hf_alt, _,
    +vz_c_vz, vzf_vz, qf_vz, azf_vz, +dec, +h_c, +h}} = w
  W{ads, R{el, adt, hf, alt, vzc, de_el, de, t, ad_va, ad_vz, ad_q, ad_az, ad_h, hf_alt, h_c,
    vz_c_vz, vzf_vz, qf_vz, azf_vz, dec, h_c, h}}

# a controller's statics (y, integrator)
type Ctl is Data:
  Ctl{y: F32, integ: F32}

# altitude_hold_50: below the band, Vz_c; above, -Vz_c (Vz_c = -2.5); in it,
# y = Kp_h (h_f - h_c) + Ki_h integrator, integrator += Ts_h (h_f - h_c),
# Ts_h = 1 / 50; d = h_f - h_c
def altitude_hold_50.in(+d: F32, +integ: F32, above: Bool) -> Ctl:
  match above:
    case True{}:
      Ctl{F32.neg(F32.neg(2.5)), integ}
    case False{}:
      Ctl{(0.1014048 * d + 0.0048288 * integ : F32), (integ + 0.02 * d : F32)}

def altitude_hold_50(+d: F32, +integ: F32, below: Bool) -> Ctl:
  match below:
    case True{}:
      Ctl{F32.neg(2.5), integ}
    case False{}:
      altitude_hold_50.in(d, integ, F32.is_gt(d, 50.0))

def altitude_hold_50464_fun.k(ads: AdS, r: R, c: Ctl) -> W:
  R{el, adt, hf, Alt{_, _, +rc}, vzc, +de_el, de, t, ad_va, ad_vz, ad_q, ad_az, ad_h, hf_alt,
    +h_c_alt, _, vzf_vz, qf_vz, azf_vz, +dec, +h_c, +h} = r
  Ctl{+y, +integ} = c
  W{ads, R{el, adt, hf, Alt{y, integ, rc}, vzc, de_el, de, t, ad_va, ad_vz, ad_q, ad_az, ad_h,
    hf_alt, h_c_alt, y, vzf_vz, qf_vz, azf_vz, dec, h_c, h}}

# altitude_hold_50464_fun: Vz_c = altitude_hold_50( h_f[ h_f_rcell ], h_c )
def altitude_hold_50464_fun(w: W) -> W:
  W{ads, R{el, adt, hf, Alt{+y, +integ, +rc}, vzc, +de_el, de, t, ad_va, ad_vz, ad_q, ad_az,
    ad_h, B2{+hf0, +hf1}, +h_c_alt, +vz_c_vz, vzf_vz, qf_vz, azf_vz, +dec, +h_c, +h}} = w
  +d = (B2.at(rc, hf0, hf1) - h_c_alt : F32)
  altitude_hold_50464_fun.k(ads, R{el, adt, hf, Alt{y, integ, ((rc + 1) % 2 : U32)}, vzc, de_el,
    de, t, ad_va, ad_vz, ad_q, ad_az, ad_h, B2{hf0, hf1}, h_c_alt, vz_c_vz, vzf_vz, qf_vz,
    azf_vz, dec, h_c, h}, altitude_hold_50(d, integ, F32.is_lt(d, F32.neg(50.0))))

# Vz_control_50483_fun: delta_e_c = Vz_control_50( Vz_f, Vz_c, q_f, az_f ),
# each read at its read cell; Vz_control_50: y = K2_intVz integrator +
# K2_Vz Vz_f + K2_q q_f + K2_az az_f + delta_e_eq, integrator += Ts_K2 (Vz_c
# - Vz_f), Ts_K2 = 1 / 50
def Vz_control_50483_fun(w: W) -> W:
  W{ads, R{el, adt, hf, alt, VzC{_, +integ, +vz_rc, +q_rc, +az_rc}, _, de, t, ad_va, ad_vz, ad_q,
    ad_az, ad_h, hf_alt, +h_c_alt, +vz_c, B2{+vzf0, +vzf1}, B2{+qf0, +qf1}, B2{+azf0, +azf1}, _,
    +h_c, +h}} = w
  +vz_f = B2.at(vz_rc, vzf0, vzf1)
  +q_f = B2.at(q_rc, qf0, qf1)
  +az_f = B2.at(az_rc, azf0, azf1)
  +y = (0.000627342822264 * integ + F32.neg(0.003252836726554) * vz_f + 0.376071446897134 * q_f
    + F32.neg(0.001566907423747) * az_f + 0.012009615652468 : F32)
  W{ads, R{el, adt, hf, alt, VzC{y, (integ + 0.02 * (vz_c - vz_f) : F32), ((vz_rc + 1) % 2 : U32),
    ((q_rc + 1) % 2 : U32), ((az_rc + 1) % 2 : U32)}, y, de, t, ad_va, ad_vz, ad_q, ad_az, ad_h,
    hf_alt, h_c_alt, vz_c, B2{vzf0, vzf1}, B2{qf0, qf1}, B2{azf0, azf1}, y, h_c, h}}

# delta_e_c0_fun: output_delta_e_c( delta_e_c ), folded into the hash
def delta_e_c0_fun(w: W) -> W:
  W{ads, R{el, adt, hf, alt, vzc, +de_el, de, t, ad_va, ad_vz, ad_q, ad_az, ad_h, hf_alt,
    +h_c_alt, +vz_c_vz, vzf_vz, qf_vz, azf_vz, +dec, +h_c, +h}} = w
  W{ads, R{el, adt, hf, alt, vzc, de_el, de, t, ad_va, ad_vz, ad_q, ad_az, ad_h, hf_alt, h_c_alt,
    vz_c_vz, vzf_vz, qf_vz, azf_vz, dec, h_c, (h * 31 + F32.bits(dec) : U32)}}

# Thread
# ------

# if (c) task
def when(~f: W -> W, c: Bool, w: W) -> W:
  match c:
    case True{}:
      f(w)
    case False{}:
      w

# ros_th2_thread2: n more steps from step m (mystep_simu)
def thread2(n: Nat, +m: U32, w: W) -> W:
  match n:
    case 0n:
      w
    case 1n+p:
      w = elevator489_fun(w)
      w = aircraft_dynamics495_fun(w)
      w = when(~h_filter_100446_fun, U32.is_eq((m % 2 : U32), 0), w)
      w = when(~h_c0_fun, U32.is_eq((m % 20 : U32), 0), w)
      +m4 = (m % 4 : U32)
      w = when(~altitude_hold_50464_fun, U32.is_eq(m4, 0), w)
      w = when(~Vz_control_50483_fun, U32.is_eq(m4, 0), w)
      w = when(~delta_e_c0_fun, U32.is_eq(m4, 3), w)
      thread2(p, (m + 1 : U32), w)

# A run's start: every static and global at its initial value, the command
# h_c set (ROSACE_update_altitude_command), and the hash so far
def start(+h_c: F32, +h: U32) -> W:
  +z = {B2{0.0, 0.0} : B2}
  W{AdS{0.0, 0.0, 0.0, 0.0, 0.0, True{}}, R{El{0.012009615652468, 0.012009615652468, 0.0, 1},
    AdT{0, 0, 0, 0, 0, 0, 0, 0}, HF{0.0, 0.0, 0.0, True{}, 0, 0, 0}, Alt{0.0, 532.2730285, 0},
    VzC{0.0, 0.0, 0, 0, 0}, 0.0, B3{0.0120096156525, 0.0120096156525, 0.0120096156525},
    B3{41813.9211946, 41813.9211946, 41813.9211946}, z, z, z, z, z, z, 0.0, 0.0, z, z, z, 0.0,
    h_c, h}}

def fold(+h: U32, +x: F32) -> U32:
  (h * 31 + F32.bits(x) : U32)

# The end of a run: what thread 2 hands to the others (the elevator buffer,
# the aircraft's outputs, the filtered altitude), folded into the hash
def finish(w: W) -> U32:
  W{_, R{_, _, _, _, _, _, B3{+d0, +d1, +d2}, _, B2{+a0, +a1}, B2{+b0, +b1}, B2{+c0, +c1},
    B2{+e0, +e1}, B2{+f0, +f1}, B2{+g0, +g1}, _, _, _, _, _, _, _, +h}} = w
  +h = fold(fold(fold(fold(fold(fold(fold(h, d0), d1), d2), a0), a1), b0), b1)
  +h = fold(fold(fold(fold(fold(fold(h, c0), c1), e0), e1), f0), f1)
  fold(fold(h, g0), g1)

# n runs from run k: ros_th2_init (rosace_init), ros_th2_main (run_rosace
# of 300 * 200 steps)
def runs(n: Nat, +k: U32, +h: U32) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      +h_c = (11000.0 - 0.5 * U32.to_f32((k % 13 : U32)) : F32)
      runs(p, (k + 1 : U32), finish(thread2(60000n, 0, start(h_c, h))))

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(80n, List.length(&1, String, args))))
