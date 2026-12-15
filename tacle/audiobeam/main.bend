# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's audiobeam (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/audiobeam/audiobeam.c, audiobeamlibm.c, audiobeaminput.c),
# Eugene Weinstein's delay-and-sum beamformer from StreamIt (MIT); deviations
# in tacle/README.md.
# Licence: MIT for this port; audiobeam is MIT (LICENSES/tacle-audiobeam-MIT),
# and its math library, ported below, is Sun's fdlibm (float version by Ian
# Lance Taylor and J.T. Conklin), which carries this notice:
#   Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
#   Developed at SunPro, a Sun Microsystems, Inc. business.
#   Permission to use, copy, modify, and distribute this
#   software is freely granted, provided that this notice
#   is preserved.
#
# audiobeam: focus a beam of 15 microphones on a point, RUNS times. A run
# computes each microphone's distance to the source (audiobeam's own
# bit-by-bit sqrtf) and its delay in samples (342 m/s, 16 kHz), shifts the
# delays so the smallest is just above 1 (floorf), takes max_delay (ceilf,
# 14), splits each delay into floor, ceil and fraction, and makes 15 Hamming
# weights (audiobeam's cosf). Then it reads TACLeBench's 384 lines of 15
# samples into a queue of max_delay + 1 rows and, for each line after the
# first 13, sums every microphone's sample interpolated at its delay times
# its weight: 371 beamformed samples. Run k moves the source by
# (k mod 1024) * 2^-22 along x. Prints the run count and a hash,
# h = h * 31 + value, of every run's samples (IEEE bits) and its checksum
# (int(sample[0] * 1000)). RUNS is 120,000 times the number of command-line
# words (1 with no arguments).

import Base

# C ints and float bits (tacle/helpers.bend)
# ------------------------------------------

def I32.flip(+a: U32) -> U32:
  U32.xor(a, 2147483648)

def I32.is_neg(+a: U32) -> Bool:
  U32.is_ne(U32.and(a, 2147483648), 0)

def I32.is_lt(+a: U32, +b: U32) -> Bool:
  U32.is_lt(I32.flip(a), I32.flip(b))

def I32.is_gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(I32.flip(a), I32.flip(b))

# (float) a
def I32.to_f32(+a: U32) -> F32:
  Bool.pick(F32, I32.is_neg(a), F32.neg(U32.to_f32((0 - a : U32))), U32.to_f32(a))

# (int) x: truncates toward zero
def I32.of_f32(+x: F32) -> U32:
  Bool.pick(U32, F32.is_lt(x, 0.0), (0 - F32.to_u32(F32.neg(x)) : U32), F32.to_u32(x))

# SET_FLOAT_WORD; F32.bits is GET_FLOAT_WORD
def F32.of_bits(u: U32) -> F32:
  U32{w} = u
  F32{w}

# a >> n as C ints (arithmetic)
def I32.asr(+a: U32, +n: Nat) -> U32:
  Bool.pick(U32, I32.is_neg(a), U32.not(U32.shrn(U32.not(a), n)), U32.shrn(a, n))

# audiobeamlibm.c: fdlibm's float cos, sqrt, floor and ceil
# ------------------------------------------------------

def PI() -> F32:
  3.1415926535897932384626433832795

def fabsf(+x: F32) -> F32:
  F32.of_bits(U32.and(F32.bits(x), 2147483647))

# __kernel_cosf(x, y): cos(x + y) for |x + y| <= pi/4
# |x| < 0.3, else qx is 0.28125 above 0.78125 and x/4 below
def kcos.big(+x: F32, +y: F32, +ix: U32, +z: F32, +r: F32, small: Bool) -> F32:
  match small:
    case True{}:
      (1.0 - (0.5 * z - (z * r - x * y)) : F32)
    case False{}:
      +qx = Bool.pick(F32, U32.is_gt(ix, 1061683200), 0.28125, F32.of_bits((ix - 16777216 : U32)))
      +hz = (0.5 * z - qx : F32)
      +a = (1.0 - qx : F32)
      (a - (hz - (z * r - x * y)) : F32)

def kcos.poly(+x: F32, +y: F32, +ix: U32) -> F32:
  +z = (x * x : F32)
  +r = (z * (4.1666667908e-02 + z * (F32.neg(1.3888889225e-03) + z * (2.4801587642e-05 + z * (F32.neg(2.7557314297e-07) + z * (2.0875723372e-09 + z * F32.neg(1.1359647598e-11)))))) : F32)
  kcos.big(x, y, ix, z, r, U32.is_lt(ix, 1050253722))

def kcos.zero(+x: F32, +y: F32, +ix: U32, zero: Bool) -> F32:
  match zero:
    case True{}:
      1.0
    case False{}:
      kcos.poly(x, y, ix)

def kcos.tiny(+x: F32, +y: F32, +ix: U32, tiny: Bool) -> F32:
  match tiny:
    case True{}:
      kcos.zero(x, y, ix, U32.is_eq(I32.of_f32(x), 0))
    case False{}:
      kcos.poly(x, y, ix)

def kcos(+x: F32, +y: F32) -> F32:
  +ix = U32.and(F32.bits(x), 2147483647)
  kcos.tiny(x, y, ix, U32.is_lt(ix, 838860800))

# __kernel_sinf(x, y, iy): sin(x + y) for |x + y| <= pi/4; iy = 0 if y is 0
def ksin.iy(+x: F32, +y: F32, +z: F32, +v: F32, +r: F32, iy0: Bool) -> F32:
  match iy0:
    case True{}:
      (x + v * (F32.neg(1.6666667163e-01) + z * r) : F32)
    case False{}:
      (x - ((z * (0.5 * y - v * r) - y) - v * F32.neg(1.6666667163e-01)) : F32)

def ksin.poly(+x: F32, +y: F32, +iy: U32) -> F32:
  +z = (x * x : F32)
  +v = (z * x : F32)
  +r = (8.3333337680e-03 + z * (F32.neg(1.9841270114e-04) + z * (2.7557314297e-06 + z * (F32.neg(2.5050759689e-08) + z * 1.5896910177e-10))) : F32)
  ksin.iy(x, y, z, v, r, U32.is_eq(iy, 0))

def ksin.zero(+x: F32, +y: F32, +iy: U32, zero: Bool) -> F32:
  match zero:
    case True{}:
      x
    case False{}:
      ksin.poly(x, y, iy)

def ksin.tiny(+x: F32, +y: F32, +iy: U32, +ix: U32, tiny: Bool) -> F32:
  match tiny:
    case True{}:
      ksin.zero(x, y, iy, U32.is_eq(I32.of_f32(x), 0))
    case False{}:
      ksin.poly(x, y, iy)

def ksin(+x: F32, +y: F32, +iy: U32) -> F32:
  +ix = U32.and(F32.bits(x), 2147483647)
  ksin.tiny(x, y, iy, ix, U32.is_lt(ix, 838860800))

# __ieee754_rem_pio2f(x, y): n and y[0] + y[1] = x - n pi/2
type Red is Data:
  Red{n: U32, y0: F32, y1: F32}

def rem.sign(+n: U32, +y0: F32, +y1: F32, neg: Bool) -> Red:
  match neg:
    case True{}:
      Red{(0 - n : U32), F32.neg(y0), F32.neg(y1)}
    case False{}:
      Red{n, y0, y1}

def rem.fin(+hx: U32, +n: U32, +r: F32, +w: F32, +y0: F32) -> Red:
  rem.sign(n, y0, ((r - y0) - w : F32), I32.is_neg(hx))

# 3rd iteration, 74 bits
def rem.it3(+hx: U32, +n: U32, +fn: F32, +r: F32, +w: F32, +y0: F32, more: Bool) -> Red:
  match more:
    case True{}:
      +t = r
      +w2 = (fn * 6.0770943833e-11 : F32)
      +r2 = (t - w2 : F32)
      +w3 = (fn * 6.1232342629e-17 - ((t - r2) - w2) : F32)
      rem.fin(hx, n, r2, w3, (r2 - w3 : F32))
    case False{}:
      rem.fin(hx, n, r, w, y0)

# 2nd iteration, 57 bits
def rem.it2(+hx: U32, +j: U32, +n: U32, +fn: F32, +r: F32, +w: F32, +y0: F32, more: Bool) -> Red:
  match more:
    case True{}:
      +t = r
      +w2 = (fn * 1.0804273188e-05 : F32)
      +r2 = (t - w2 : F32)
      +w3 = (fn * 6.0770999344e-11 - ((t - r2) - w2) : F32)
      +y02 = (r2 - w3 : F32)
      +i = (j - U32.and(U32.shrn(F32.bits(y02), 23n), 255) : U32)
      rem.it3(hx, n, fn, r2, w3, y02, I32.is_gt(i, 25))
    case False{}:
      rem.fin(hx, n, r, w, y0)

def rem.slow(+hx: U32, +ix: U32, +n: U32, +fn: F32, +r: F32, +w: F32) -> Red:
  +j = U32.shrn(ix, 23n)
  +y0 = (r - w : F32)
  +i = (j - U32.and(U32.shrn(F32.bits(y0), 23n), 255) : U32)
  rem.it2(hx, j, n, fn, r, w, y0, I32.is_gt(i, 8))

def rem.quick(+hx: U32, +ix: U32, +n: U32, +fn: F32, +r: F32, +w: F32, quick: Bool) -> Red:
  match quick:
    case True{}:
      rem.fin(hx, n, r, w, (r - w : F32))
    case False{}:
      rem.slow(hx, ix, n, fn, r, w)

def rem.hw(+hx: U32, +ix: U32, +n: U32, +fn: F32, +r: F32, +w: F32, got: Array<U32> & U32) -> Array<U32> & Red:
  (tab, +hw) = got
  (tab, rem.quick(hx, ix, n, fn, r, w, U32.is_ne(U32.and(ix, 4294967040), hw)))

# n < 32 && (ix & 0xffffff00) != npio2_hw[n - 1]: no cancellation
def rem.lt32(tab: Array<U32>, +hx: U32, +ix: U32, +n: U32, +fn: F32, +r: F32, +w: F32, lt: Bool) -> Array<U32> & Red:
  match lt:
    case True{}:
      rem.hw(hx, ix, n, fn, r, w, Array.get(U32, tab, (n - 1 : U32)))
    case False{}:
      (tab, rem.slow(hx, ix, n, fn, r, w))

# |x| ~<= 2^7 (pi/2), medium size
def rem.med(tab: Array<U32>, +x: F32, +hx: U32, +ix: U32) -> Array<U32> & Red:
  +t = fabsf(x)
  +n = I32.of_f32((t * 6.3661980629e-01 + 0.5 : F32))
  +fn = I32.to_f32(n)
  +r = (t - fn * 1.5707855225e+00 : F32)
  +w = (fn * 1.0804334124e-05 : F32)
  rem.lt32(tab, hx, ix, n, fn, r, w, I32.is_lt(n, 32))

# |x| < 3pi/4, n = +-1; near pi/2 the 24+24+24 bit pi
def rem.pos(+z: F32, ok: Bool) -> Red:
  match ok:
    case True{}:
      +y0 = (z - 1.0804334124e-05 : F32)
      Red{1, y0, ((z - y0) - 1.0804334124e-05 : F32)}
    case False{}:
      +z2 = (z - 1.0804273188e-05 : F32)
      +y0 = (z2 - 6.0770999344e-11 : F32)
      Red{1, y0, ((z2 - y0) - 6.0770999344e-11 : F32)}

def rem.neg(+z: F32, ok: Bool) -> Red:
  match ok:
    case True{}:
      +y0 = (z + 1.0804334124e-05 : F32)
      Red{4294967295, y0, ((z - y0) + 1.0804334124e-05 : F32)}
    case False{}:
      +z2 = (z + 1.0804273188e-05 : F32)
      +y0 = (z2 + 6.0770999344e-11 : F32)
      Red{4294967295, y0, ((z2 - y0) + 6.0770999344e-11 : F32)}

def rem.one(+x: F32, ok: Bool, pos: Bool) -> Red:
  match pos:
    case True{}:
      rem.pos((x - 1.5707855225e+00 : F32), ok)
    case False{}:
      rem.neg((x + 1.5707855225e+00 : F32), ok)

# large arguments (none here): inf or NaN give x - x, the rest n = 0 and
# y as the caller set it (0, 0)
def rem.big(+x: F32, inf: Bool) -> Red:
  match inf:
    case True{}:
      Red{0, (x - x : F32), (x - x : F32)}
    case False{}:
      Red{0, 0.0, 0.0}

def rem.c(tab: Array<U32>, +x: F32, +hx: U32, +ix: U32, med: Bool) -> Array<U32> & Red:
  match med:
    case True{}:
      rem.med(tab, x, hx, ix)
    case False{}:
      (tab, rem.big(x, U32.is_ge(ix, 2139095040)))

def rem.b(tab: Array<U32>, +x: F32, +hx: U32, +ix: U32, one: Bool) -> Array<U32> & Red:
  match one:
    case True{}:
      (tab, rem.one(x, U32.is_ne(U32.and(ix, 4294967280), 1070141392), I32.is_gt(hx, 0)))
    case False{}:
      rem.c(tab, x, hx, ix, U32.is_le(ix, 1128861568))

def rem.a(tab: Array<U32>, +x: F32, +hx: U32, +ix: U32, small: Bool) -> Array<U32> & Red:
  match small:
    case True{}:
      (tab, Red{0, x, 0.0})
    case False{}:
      rem.b(tab, x, hx, ix, U32.is_lt(ix, 1075235812))

# tab is audiobeam_npio2_hw
def rem(tab: Array<U32>, +x: F32) -> Array<U32> & Red:
  +hx = F32.bits(x)
  rem.a(tab, x, hx, U32.and(hx, 2147483647), U32.is_le(U32.and(hx, 2147483647), 1061752792))


# __cosf's switch (n & 3)
def cosq.q2(+y0: F32, +y1: F32, two: Bool) -> F32:
  match two:
    case True{}:
      F32.neg(kcos(y0, y1))
    case False{}:
      ksin(y0, y1, 1)

def cosq.q1(+y0: F32, +y1: F32, +q: U32, one: Bool) -> F32:
  match one:
    case True{}:
      F32.neg(ksin(y0, y1, 1))
    case False{}:
      cosq.q2(y0, y1, U32.is_eq(q, 2))

def cosq.q0(+y0: F32, +y1: F32, +q: U32, zero: Bool) -> F32:
  match zero:
    case True{}:
      kcos(y0, y1)
    case False{}:
      cosq.q1(y0, y1, q, U32.is_eq(q, 1))

def cos.red(got: Array<U32> & Red) -> Array<U32> & F32:
  (tab, red) = got
  Red{+n, +y0, +y1} = red
  (tab, cosq.q0(y0, y1, U32.and(n, 3), U32.is_eq(U32.and(n, 3), 0)))

def cos.inf(tab: Array<U32>, +x: F32, inf: Bool) -> Array<U32> & F32:
  match inf:
    case True{}:
      (tab, (x - x : F32))
    case False{}:
      cos.red(rem(tab, x))

def cos.small(tab: Array<U32>, +x: F32, +ix: U32, small: Bool) -> Array<U32> & F32:
  match small:
    case True{}:
      (tab, kcos(x, 0.0))
    case False{}:
      cos.inf(tab, x, U32.is_ge(ix, 2139095040))

# __cosf(x)
def cosf(tab: Array<U32>, +x: F32) -> Array<U32> & F32:
  +ix = U32.and(F32.bits(x), 2147483647)
  cos.small(tab, x, ix, U32.is_le(ix, 1061752792))


# __ieee754_sqrtf(x): bit by bit
def sq.fin(+q: U32, +m: U32) -> F32:
  F32.of_bits((I32.asr(q, 1n) + 1056964608 + U32.shln(m, 23n) : U32))

def sq.round2(+q: U32, +m: U32, gt: Bool) -> F32:
  match gt:
    case True{}:
      sq.fin((q + 2 : U32), m)
    case False{}:
      sq.fin((q + U32.and(q, 1) : U32), m)

def sq.round1(+q: U32, +m: U32, ge: Bool) -> F32:
  match ge:
    case True{}:
      sq.round2(q, m, F32.is_gt((1.0 + 1.0e-30 : F32), 1.0))
    case False{}:
      sq.fin(q, m)

# if (ix != 0): z = one - tiny, and so on, to round
def sq.round(+q: U32, +m: U32, nz: Bool) -> F32:
  match nz:
    case True{}:
      sq.round1(q, m, F32.is_ge((1.0 - 1.0e-30 : F32), 1.0))
    case False{}:
      sq.fin(q, m)

# while (r != 0): t = s + r; if (t <= ix) { s = t + r; ix -= t; q += r; }
# ix += ix; r >>= 1
@unsafe def sq.loop(+r: U32, +s: U32, +q: U32, +ix: U32, +m: U32) -> F32:
  sq.loop.at(r, s, q, ix, m, U32.is_ne(r, 0))

@unsafe def sq.loop.at(+r: U32, +s: U32, +q: U32, +ix: U32, +m: U32, go: Bool) -> F32:
  match go:
    case True{}:
      sq.step(r, s, q, ix, m, (s + r : U32))
    case False{}:
      sq.round(q, m, U32.is_ne(ix, 0))

@unsafe def sq.step(+r: U32, +s: U32, +q: U32, +ix: U32, +m: U32, +t: U32) -> F32:
  sq.step.at(r, s, q, ix, m, t, Bool.not(I32.is_gt(t, ix)))

@unsafe def sq.step.at(+r: U32, +s: U32, +q: U32, +ix: U32, +m: U32, +t: U32, le: Bool) -> F32:
  match le:
    case True{}:
      sq.next(r, (t + r : U32), (q + r : U32), (ix - t : U32), m)
    case False{}:
      sq.next(r, s, q, ix, m)

@unsafe def sq.next(+r: U32, +s: U32, +q: U32, +ix: U32, +m: U32) -> F32:
  sq.loop(U32.shr(r), s, q, (ix + ix : U32), m)

# m >>= 1; ix += ix; q = s = 0; r = 0x01000000
@unsafe def sq.half(+ix: U32, +m: U32) -> F32:
  sq.loop(16777216, 0, 0, (ix + ix : U32), I32.asr(m, 1n))

# if (m & 1) ix += ix
@unsafe def sq.odd(+ix: U32, +m: U32, odd: Bool) -> F32:
  match odd:
    case True{}:
      sq.half((ix + ix : U32), m)
    case False{}:
      sq.half(ix, m)

# m -= 127; ix = (ix & 0x007fffff) | 0x00800000
@unsafe def sq.mant(+ix: U32, +m: U32) -> F32:
  sq.odd(U32.or(U32.and(ix, 8388607), 8388608), (m - 127 : U32), U32.is_ne(U32.and((m - 127 : U32), 1), 0))

# subnormal x: for (i = 0; (ix & 0x00800000) == 0; i++) ix <<= 1; m -= i - 1
@unsafe def sq.subn(+ix: U32, +m: U32, +i: U32) -> F32:
  sq.subn.at(ix, m, i, U32.is_eq(U32.and(ix, 8388608), 0))

@unsafe def sq.subn.at(+ix: U32, +m: U32, +i: U32, go: Bool) -> F32:
  match go:
    case True{}:
      sq.subn(U32.shl(ix), m, (i + 1 : U32))
    case False{}:
      sq.mant(ix, (m - (i - 1) : U32))

@unsafe def sq.norm(+ix: U32, +m: U32, sub: Bool) -> F32:
  match sub:
    case True{}:
      sq.subn(ix, m, 0)
    case False{}:
      sq.mant(ix, m)

@unsafe def sq.go(+ix: U32) -> F32:
  sq.norm(ix, I32.asr(ix, 23n), U32.is_eq(I32.asr(ix, 23n), 0))

# x <= 0: +-0 is itself, a negative number NaN
@unsafe def sq.neg(+x: F32, +ix: U32, neg: Bool) -> F32:
  match neg:
    case True{}:
      ((x - x) / (x - x) : F32)
    case False{}:
      sq.go(ix)

@unsafe def sq.zero(+x: F32, +ix: U32, zero: Bool) -> F32:
  match zero:
    case True{}:
      x
    case False{}:
      sq.neg(x, ix, I32.is_neg(ix))

@unsafe def sq.pos(+x: F32, +ix: U32, nonpos: Bool) -> F32:
  match nonpos:
    case True{}:
      sq.zero(x, ix, U32.is_eq(U32.and(ix, 2147483647), 0))
    case False{}:
      sq.go(ix)

@unsafe def sq.inf(+x: F32, +ix: U32, inf: Bool) -> F32:
  match inf:
    case True{}:
      (x * x + x : F32)
    case False{}:
      sq.pos(x, ix, Bool.not(I32.is_gt(ix, 0)))

@unsafe def sqrtf(+x: F32) -> F32:
  sq.inf(x, F32.bits(x), U32.is_eq(U32.and(F32.bits(x), 2139095040), 2139095040))

# __floorf(x)
def fl.whole(+x: F32, +i0: U32, +i: U32, +j0: U32, big: Bool) -> F32:
  match big:
    case True{}:
      +i1 = Bool.pick(U32, I32.is_neg(i0), (i0 + U32.shrn(8388608, U32.to_nat(j0)) : U32), i0)
      F32.of_bits(U32.and(i1, U32.not(i)))
    case False{}:
      F32.of_bits(i0)

def fl.frac(+x: F32, +i0: U32, +i: U32, +j0: U32, int: Bool) -> F32:
  match int:
    case True{}:
      x
    case False{}:
      fl.whole(x, i0, i, j0, F32.is_gt((1.0e30 + x : F32), 0.0))

def fl.small(+i0: U32, big: Bool) -> F32:
  match big:
    case True{}:
      F32.of_bits(Bool.pick(U32, I32.is_neg(i0), Bool.pick(U32, U32.is_ne(U32.and(i0, 2147483647), 0), 3212836864, i0), 0))
    case False{}:
      F32.of_bits(i0)

def fl.lt0(+x: F32, +i0: U32, +j0: U32, neg: Bool) -> F32:
  match neg:
    case True{}:
      fl.small(i0, F32.is_gt((1.0e30 + x : F32), 0.0))
    case False{}:
      fl.frac(x, i0, U32.shrn(8388607, U32.to_nat(j0)), j0, U32.is_eq(U32.and(i0, U32.shrn(8388607, U32.to_nat(j0))), 0))

def fl.lt23(+x: F32, +i0: U32, +j0: U32, lt: Bool) -> F32:
  match lt:
    case True{}:
      fl.lt0(x, i0, j0, I32.is_neg(j0))
    case False{}:
      Bool.pick(F32, U32.is_eq(j0, 128), (x + x : F32), x)

def floorf(+x: F32) -> F32:
  +i0 = F32.bits(x)
  +j0 = (U32.and(I32.asr(i0, 23n), 255) - 127 : U32)
  fl.lt23(x, i0, j0, I32.is_lt(j0, 23))

# __ceilf(x)
def ce.whole(+x: F32, +i0: U32, +i: U32, +j0: U32, big: Bool) -> F32:
  match big:
    case True{}:
      +i1 = Bool.pick(U32, I32.is_gt(i0, 0), (i0 + U32.shrn(8388608, U32.to_nat(j0)) : U32), i0)
      F32.of_bits(U32.and(i1, U32.not(i)))
    case False{}:
      F32.of_bits(i0)

def ce.frac(+x: F32, +i0: U32, +i: U32, +j0: U32, int: Bool) -> F32:
  match int:
    case True{}:
      x
    case False{}:
      ce.whole(x, i0, i, j0, F32.is_gt((1.0e30 + x : F32), 0.0))

def ce.small(+i0: U32, big: Bool) -> F32:
  match big:
    case True{}:
      F32.of_bits(Bool.pick(U32, I32.is_neg(i0), 2147483648, Bool.pick(U32, U32.is_ne(i0, 0), 1065353216, i0)))
    case False{}:
      F32.of_bits(i0)

def ce.lt0(+x: F32, +i0: U32, +j0: U32, neg: Bool) -> F32:
  match neg:
    case True{}:
      ce.small(i0, F32.is_gt((1.0e30 + x : F32), 0.0))
    case False{}:
      ce.frac(x, i0, U32.shrn(8388607, U32.to_nat(j0)), j0, U32.is_eq(U32.and(i0, U32.shrn(8388607, U32.to_nat(j0))), 0))

def ce.lt23(+x: F32, +i0: U32, +j0: U32, lt: Bool) -> F32:
  match lt:
    case True{}:
      ce.lt0(x, i0, j0, I32.is_neg(j0))
    case False{}:
      Bool.pick(F32, U32.is_eq(j0, 128), (x + x : F32), x)

def ceilf(+x: F32) -> F32:
  +i0 = F32.bits(x)
  +j0 = (U32.and(I32.asr(i0, 23n), 255) - 127 : U32)
  ce.lt23(x, i0, j0, I32.is_lt(j0, 23))

# audiobeam.c
# -----------

type A2 is Type:
  A2{a: Array<F32>, b: Array<F32>}

type A3 is Type:
  A3{a: Array<F32>, b: Array<F32>, c: Array<F32>}

# audiobeam_calc_distances: distances[i] = sqrt of the squared distance from
# microphone i (mic_locations[i][0 .. 2], slots 3i .. 3i + 2) to the source
@unsafe def dists(c: Nat, +i: U32, mics: Array<F32>, src: Array<F32>, dist: Array<F32>) -> A3:
  match c:
    case 0n:
      A3{mics, src, dist}
    case 1n+p:
      dists.m0(p, i, src, dist, Array.get(F32, mics, (i * 3 : U32)))

@unsafe def dists.m0(p: Nat, +i: U32, src: Array<F32>, dist: Array<F32>, got: Array<F32> & F32) -> A3:
  (mics, +m0) = got
  dists.m1(p, i, m0, src, dist, Array.get(F32, mics, (i * 3 + 1 : U32)))

@unsafe def dists.m1(p: Nat, +i: U32, +m0: F32, src: Array<F32>, dist: Array<F32>, got: Array<F32> & F32) -> A3:
  (mics, +m1) = got
  dists.m2(p, i, m0, m1, src, dist, Array.get(F32, mics, (i * 3 + 2 : U32)))

@unsafe def dists.m2(p: Nat, +i: U32, +m0: F32, +m1: F32, src: Array<F32>, dist: Array<F32>, got: Array<F32> & F32) -> A3:
  (mics, +m2) = got
  dists.s0(p, i, m0, m1, m2, mics, dist, Array.get(F32, src, 0))

@unsafe def dists.s0(p: Nat, +i: U32, +m0: F32, +m1: F32, +m2: F32, mics: Array<F32>, dist: Array<F32>, got: Array<F32> & F32) -> A3:
  (src, +s0) = got
  dists.s1(p, i, m0, m1, m2, s0, mics, dist, Array.get(F32, src, 1))

@unsafe def dists.s1(p: Nat, +i: U32, +m0: F32, +m1: F32, +m2: F32, +s0: F32, mics: Array<F32>, dist: Array<F32>, got: Array<F32> & F32) -> A3:
  (src, +s1) = got
  dists.s2(p, i, m0, m1, m2, s0, s1, mics, dist, Array.get(F32, src, 2))

@unsafe def dists.s2(p: Nat, +i: U32, +m0: F32, +m1: F32, +m2: F32, +s0: F32, +s1: F32, mics: Array<F32>, dist: Array<F32>, got: Array<F32> & F32) -> A3:
  (src, +s2) = got
  +d0 = (m0 - s0 : F32)
  +d1 = (m1 - s1 : F32)
  +d2 = (m2 - s2 : F32)
  dists(p, (i + 1 : U32), mics, src, Array.set(F32, dist, i, sqrtf((((d0 * d0) + (d1 * d1)) + (d2 * d2) : F32))))

# audiobeam_calc_delays: delays[i] = (distances[i] / sound_speed) * sampling_rate
@unsafe def cdel(c: Nat, +i: U32, dist: Array<F32>, del: Array<F32>) -> A2:
  match c:
    case 0n:
      A2{dist, del}
    case 1n+p:
      cdel.at(p, i, del, Array.get(F32, dist, i))

@unsafe def cdel.at(p: Nat, +i: U32, del: Array<F32>, got: Array<F32> & F32) -> A2:
  (dist, +d) = got
  cdel(p, (i + 1 : U32), dist, Array.set(F32, del, i, ((d / I32.to_f32(342)) * I32.to_f32(16000) : F32)))

# audiobeam_find_min_in_arr, before its floor: min from arr[0]
@unsafe def fmin(c: Nat, +i: U32, +mn: F32, a: Array<F32>) -> Array<F32> & F32:
  match c:
    case 0n:
      (a, mn)
    case 1n+p:
      fmin.at(p, i, mn, Array.get(F32, a, i))

@unsafe def fmin.at(p: Nat, +i: U32, +mn: F32, got: Array<F32> & F32) -> Array<F32> & F32:
  (a, +v) = got
  fmin(p, (i + 1 : U32), Bool.pick(F32, F32.is_lt(v, mn), v, mn), a)

def fmin.first(got: Array<F32> & F32) -> Array<F32> & F32:
  (a, +v) = got
  fmin(15n, 0, v, a)

# audiobeam_find_max_in_arr, before its ceil: max from 0
@unsafe def fmax(c: Nat, +i: U32, +mx: F32, a: Array<F32>) -> Array<F32> & F32:
  match c:
    case 0n:
      (a, mx)
    case 1n+p:
      fmax.at(p, i, mx, Array.get(F32, a, i))

@unsafe def fmax.at(p: Nat, +i: U32, +mx: F32, got: Array<F32> & F32) -> Array<F32> & F32:
  (a, +v) = got
  fmax(p, (i + 1 : U32), Bool.pick(F32, F32.is_gt(v, mx), v, mx), a)

# audiobeam_adjust_delays: delays[i] -= min_delay
@unsafe def sub(c: Nat, +i: U32, +md: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      sub.at(p, i, md, Array.get(F32, a, i))

@unsafe def sub.at(p: Nat, +i: U32, +md: U32, got: Array<F32> & F32) -> Array<F32>:
  (a, +v) = got
  sub(p, (i + 1 : U32), md, Array.set(F32, a, i, (v - I32.to_f32(md) : F32)))

# min_delay = find_min_in_arr(delays) - 1
def adjust(got: Array<F32> & F32) -> Array<F32>:
  (a, +mn) = got
  sub(15n, 0, (I32.of_f32(floorf(mn)) - 1 : U32), a)

# audiobeam_calc_weights_left_only: Hamming weights, y from -half to half
@unsafe def wts(c: Nat, +y: U32, +idx: U32, +half: U32, tab: Array<U32>, w: Array<F32>) -> Array<U32> & Array<F32>:
  match c:
    case 0n:
      (tab, w)
    case 1n+p:
      wts.at(p, y, idx, half, w, cosf(tab, ((PI() * I32.to_f32(y)) / I32.to_f32(half) : F32)))

@unsafe def wts.at(p: Nat, +y: U32, +idx: U32, +half: U32, w: Array<F32>, got: Array<U32> & F32) -> Array<U32> & Array<F32>:
  (tab, +c) = got
  wts(p, (y + 1 : U32), (idx + 1 : U32), half, tab, Array.set(F32, w, idx, (0.54 + 0.46 * c : F32)))

def weights(tab: Array<U32>, w: Array<F32>, +half: U32) -> Array<U32> & Array<F32>:
  wts(U32.to_nat((half + half + 1 : U32)), (0 - half : U32), 0, half, tab, w)

# the beamformer's arrays: the sample queue (row r, mic i at slot 15r + i),
# preprocessed_delays[i] as low[i], high[i] and offset[i], and the weights
type B is Type:
  B{q: Array<F32>, lo: Array<U32>, hi: Array<U32>, off: Array<F32>, w: Array<F32>}

# audiobeam_preprocess_delays (its delay field, never read, is not kept)
@unsafe def prep(c: Nat, +i: U32, del: Array<F32>, b: B) -> Array<F32> & B:
  match c:
    case 0n:
      (del, b)
    case 1n+p:
      prep.at(p, i, b, Array.get(F32, del, i))

@unsafe def prep.at(p: Nat, +i: U32, b: B, got: Array<F32> & F32) -> Array<F32> & B:
  B{q, lo, hi, off, w} = b
  (del, +d) = got
  +low = I32.of_f32(floorf(d))
  prep(p, (i + 1 : U32), del, B{q, Array.set(U32, lo, i, low), Array.set(U32, hi, i, I32.of_f32(ceilf(d))), Array.set(F32, off, i, (d - I32.to_f32(low) : F32)), w})

# audiobeam_wrapped_inc
def inc(+i: U32, +max: U32) -> U32:
  Bool.pick(U32, I32.is_gt((i + 1 : U32), max), (i + 1 - max - 1 : U32), (i + 1 : U32))

# the inline wrap around of do_beamforming
def wrap(+x: U32, +max: U32) -> U32:
  Bool.pick(U32, I32.is_gt(x, max), (x - (max + 1) : U32), x)

# audiobeam_do_beamforming: the weighted sum of every mic's sample, delayed
# by its fractional delay (interpolated between the two queue rows around it)
@unsafe def bf(c: Nat, +i: U32, +head: U32, +max: U32, +sum: F32, b: B) -> B & F32:
  match c:
    case 0n:
      (b, sum)
    case 1n+p:
      B{q, lo, hi, off, w} = b
      bf.lo(p, i, head, max, sum, q, hi, off, w, Array.get(U32, lo, i))

@unsafe def bf.lo(p: Nat, +i: U32, +head: U32, +max: U32, +sum: F32, q: Array<F32>, hi: Array<U32>, off: Array<F32>, w: Array<F32>, got: Array<U32> & U32) -> B & F32:
  (lo, +dfl) = got
  bf.hi(p, i, head, max, sum, dfl, q, lo, off, w, Array.get(U32, hi, i))

@unsafe def bf.hi(p: Nat, +i: U32, +head: U32, +max: U32, +sum: F32, +dfl: U32, q: Array<F32>, lo: Array<U32>, off: Array<F32>, w: Array<F32>, got: Array<U32> & U32) -> B & F32:
  (hi, +dce) = got
  +li = wrap((head + dfl : U32), max)
  bf.qh(p, i, head, max, sum, li, lo, hi, off, w, Array.get(F32, q, (wrap((head + dce : U32), max) * 15 + i : U32)))

@unsafe def bf.qh(p: Nat, +i: U32, +head: U32, +max: U32, +sum: F32, +li: U32, lo: Array<U32>, hi: Array<U32>, off: Array<F32>, w: Array<F32>, got: Array<F32> & F32) -> B & F32:
  (q, +vh) = got
  bf.ql(p, i, head, max, sum, vh, lo, hi, off, w, Array.get(F32, q, (li * 15 + i : U32)))

@unsafe def bf.ql(p: Nat, +i: U32, +head: U32, +max: U32, +sum: F32, +vh: F32, lo: Array<U32>, hi: Array<U32>, off: Array<F32>, w: Array<F32>, got: Array<F32> & F32) -> B & F32:
  (q, +vl) = got
  bf.off(p, i, head, max, sum, vh, vl, q, lo, hi, w, Array.get(F32, off, i))

@unsafe def bf.off(p: Nat, +i: U32, +head: U32, +max: U32, +sum: F32, +vh: F32, +vl: F32, q: Array<F32>, lo: Array<U32>, hi: Array<U32>, w: Array<F32>, got: Array<F32> & F32) -> B & F32:
  (off, +o) = got
  bf.w(p, i, head, max, sum, (((vh - vl) * o) + vl : F32), q, lo, hi, off, Array.get(F32, w, i))

@unsafe def bf.w(p: Nat, +i: U32, +head: U32, +max: U32, +sum: F32, +v: F32, q: Array<F32>, lo: Array<U32>, hi: Array<U32>, off: Array<F32>, got: Array<F32> & F32) -> B & F32:
  (w, +wt) = got
  bf(p, (i + 1 : U32), head, max, (sum + v * wt : F32), B{q, lo, hi, off, w})

# audiobeam_parse_line: the next 15 input samples into queue row r
type Iq is Type:
  Iq{input: Array<F32>, q: Array<F32>, pos: U32}

@unsafe def parse(c: Nat, +i: U32, +r: U32, +pos: U32, input: Array<F32>, q: Array<F32>) -> Iq:
  match c:
    case 0n:
      Iq{input, q, pos}
    case 1n+p:
      parse.at(p, i, r, pos, q, Array.get(F32, input, pos))

@unsafe def parse.at(p: Nat, +i: U32, +r: U32, +pos: U32, q: Array<F32>, got: Array<F32> & F32) -> Iq:
  (input, +v) = got
  parse(p, (i + 1 : U32), r, (pos + 1 : U32), input, Array.set(F32, q, (r * 15 + i : U32), v))

# audiobeam_process_signal's state: the input and its position, the
# beamformer, the results and the queue head
type Pr is Type:
  Pr{input: Array<F32>, b: B, res: Array<F32>, pos: U32, head: U32}

# the first max_delay - 1 lines into the queue; False if the input ran out
@unsafe def pre(+i: U32, +max: U32, pr: Pr) -> Pr & Bool:
  pre.at(i, max, I32.is_lt(i, (max - 1 : U32)), pr)

@unsafe def pre.at(+i: U32, +max: U32, go: Bool, pr: Pr) -> Pr & Bool:
  match go:
    case True{}:
      Pr{input, b, res, +pos, +head} = pr
      pre.in(i, max, pos, head, I32.is_lt(pos, 5760), input, b, res)
    case False{}:
      (pr, True{})

@unsafe def pre.in(+i: U32, +max: U32, +pos: U32, +head: U32, ok: Bool, input: Array<F32>, b: B, res: Array<F32>) -> Pr & Bool:
  match ok:
    case True{}:
      B{q, lo, hi, off, w} = b
      pre.next(i, max, head, lo, hi, off, w, res, parse(15n, 0, head, pos, input, q))
    case False{}:
      (Pr{input, b, res, pos, head}, False{})

@unsafe def pre.next(+i: U32, +max: U32, +head: U32, lo: Array<U32>, hi: Array<U32>, off: Array<F32>, w: Array<F32>, res: Array<F32>, iq: Iq) -> Pr & Bool:
  Iq{input, q, +pos} = iq
  pre((i + 1 : U32), max, Pr{input, B{q, lo, hi, off, w}, res, pos, inc(head, max)})

# the main loop, while i < window or window < 0 (it is -1: until the input
# runs out): a line into the queue, then one beam (num_beams is 1) from the
# row after the head, divided by num_mic; answers the result count
@unsafe def sig(+i: U32, +max: U32, +window: U32, pr: Pr) -> Pr & U32:
  sig.at(i, max, window, Bool.or(I32.is_lt(i, window), I32.is_neg(window)), pr)

@unsafe def sig.at(+i: U32, +max: U32, +window: U32, go: Bool, pr: Pr) -> Pr & U32:
  match go:
    case True{}:
      Pr{input, b, res, +pos, +head} = pr
      sig.in(i, max, window, pos, head, I32.is_lt(pos, 5760), input, b, res)
    case False{}:
      (pr, i)

@unsafe def sig.in(+i: U32, +max: U32, +window: U32, +pos: U32, +head: U32, ok: Bool, input: Array<F32>, b: B, res: Array<F32>) -> Pr & U32:
  match ok:
    case True{}:
      B{q, lo, hi, off, w} = b
      sig.line(i, max, window, head, lo, hi, off, w, res, parse(15n, 0, head, pos, input, q))
    case False{}:
      (Pr{input, b, res, pos, head}, i)

@unsafe def sig.line(+i: U32, +max: U32, +window: U32, +head: U32, lo: Array<U32>, hi: Array<U32>, off: Array<F32>, w: Array<F32>, res: Array<F32>, iq: Iq) -> Pr & U32:
  Iq{input, q, +pos} = iq
  sig.beam(i, max, window, head, pos, input, res, bf(15n, 0, inc(head, max), max, 0.0, B{q, lo, hi, off, w}))

@unsafe def sig.beam(+i: U32, +max: U32, +window: U32, +head: U32, +pos: U32, input: Array<F32>, res: Array<F32>, got: B & F32) -> Pr & U32:
  (b, +sum) = got
  sig((i + 1 : U32), max, window, Pr{input, b, Array.set(F32, res, i, (sum / I32.to_f32(15) : F32)), pos, inc(head, max)})

# the main loop runs only if the queue filled
@unsafe def signal.at(+max: U32, got: Pr & Bool) -> Pr & U32:
  (pr, ok) = got
  signal.ok(max, ok, pr)

@unsafe def signal.ok(+max: U32, ok: Bool, pr: Pr) -> Pr & U32:
  match ok:
    case True{}:
      sig(0, max, 4294967295, pr)
    case False{}:
      (pr, 0)

# audiobeam_process_signal from audiobeam_input_pos 0 and queue head 0
@unsafe def signal(+max: U32, input: Array<F32>, res: Array<F32>, got: Array<F32> & B) -> Array<F32> & (Pr & U32):
  (del, b) = got
  (del, signal.at(max, pre(0, max, Pr{input, b, res, 0, 0})))

# audiobeam_calc_single_pos
# -------------------------

# one queue slot per (max_delay + 1) * 15 samples, rounded up to a power of two
def depth(+m: U32) -> Nat:
  1n+U32.log2((U32.max(m, 2) - 1 : U32))

# h = h * 31 + bits over the n results
@unsafe def hres(c: Nat, +i: U32, +h: U32, res: Array<F32>) -> Array<F32> & U32:
  match c:
    case 0n:
      (res, h)
    case 1n+p:
      hres.at(p, i, h, Array.get(F32, res, i))

@unsafe def hres.at(p: Nat, +i: U32, +h: U32, got: Array<F32> & F32) -> Array<F32> & U32:
  (res, +v) = got
  hres(p, (i + 1 : U32), (h * 31 + F32.bits(v) : U32), res)

# everything the run uses: the cos table (audiobeam_npio2_hw), the input,
# the microphones and the source, the distances and delays, the
# beamformer, beamform_results[0]
type St is Type:
  St{tab: Array<U32>, input: Array<F32>, mics: Array<F32>, src: Array<F32>, dist: Array<F32>, del: Array<F32>, b: B, res: Array<F32>}

# audiobeam_checksum += beamform_results[0][0] * 1000 (from 0), folded in
# after the results
def run.cs(tab: Array<U32>, input: Array<F32>, mics: Array<F32>, src: Array<F32>, dist: Array<F32>, del: Array<F32>, b: B, +h: U32, got: Array<F32> & F32) -> St & U32:
  (res, +r0) = got
  (St{tab, input, mics, src, dist, del, b, res}, (h * 31 + I32.of_f32((I32.to_f32(0) + r0 * 1000.0 : F32)) : U32))

def run.h(tab: Array<U32>, input: Array<F32>, mics: Array<F32>, src: Array<F32>, dist: Array<F32>, del: Array<F32>, b: B, got: Array<F32> & U32) -> St & U32:
  (res, +h) = got
  run.cs(tab, input, mics, src, dist, del, b, h, Array.get(F32, res, 0))

@unsafe def run.p(tab: Array<U32>, mics: Array<F32>, src: Array<F32>, dist: Array<F32>, del: Array<F32>, +h: U32, got: Pr & U32) -> St & U32:
  (pr, +n) = got
  Pr{input, b, res, _, _} = pr
  run.h(tab, input, mics, src, dist, del, b, hres(U32.to_nat(n), 0, h, res))

@unsafe def run.s(tab: Array<U32>, mics: Array<F32>, src: Array<F32>, dist: Array<F32>, +h: U32, got: Array<F32> & (Pr & U32)) -> St & U32:
  (del, pn) = got
  run.p(tab, mics, src, dist, del, h, pn)

# audiobeam_calc_beamforming_result: the weights (15 mics, odd: left only),
# a fresh zeroed queue of max_delay + 1 rows (audiobeam_init_data_queue),
# then the signal (calculate_energy's window is -1: it sums nothing, and its
# result is never read, so it is not run)
@unsafe def run.w(+max: U32, +h: U32, input: Array<F32>, mics: Array<F32>, src: Array<F32>, dist: Array<F32>, del: Array<F32>, lo: Array<U32>, hi: Array<U32>, off: Array<F32>, res: Array<F32>, got: Array<U32> & Array<F32>) -> St & U32:
  (tab, w) = got
  run.s(tab, mics, src, dist, h, signal(max, input, res, prep(15n, 0, del, B{Array.new(F32, depth(((max + 1) * 15 : U32)), 0.0), lo, hi, off, w})))

# max_delay = find_max_in_arr(delays)
@unsafe def run.m(tab: Array<U32>, input: Array<F32>, mics: Array<F32>, src: Array<F32>, dist: Array<F32>, b: B, res: Array<F32>, +h: U32, got: Array<F32> & F32) -> St & U32:
  B{_, lo, hi, off, w} = b
  (del, +mx) = got
  run.w(I32.of_f32(ceilf(mx)), h, input, mics, src, dist, del, lo, hi, off, res, weights(tab, w, (15 / 2 : U32)))

# the delays, adjusted
@unsafe def run.c(tab: Array<U32>, input: Array<F32>, mics: Array<F32>, src: Array<F32>, b: B, res: Array<F32>, +h: U32, r: A2) -> St & U32:
  A2{dist, del} = r
  run.m(tab, input, mics, src, dist, b, res, h, fmax(15n, 0, 0.0, adjust(fmin.first(Array.get(F32, del, 0)))))

@unsafe def run.d(tab: Array<U32>, input: Array<F32>, del: Array<F32>, b: B, res: Array<F32>, +h: U32, r: A3) -> St & U32:
  A3{mics, src, dist} = r
  run.c(tab, input, mics, src, b, res, h, cdel(15n, 0, dist, del))

# one run, the source moved by (k mod 1024) * 2^-22 along x
@unsafe def run(+k: U32, +x0: F32, +h: U32, st: St) -> St & U32:
  St{tab, input, mics, src, dist, del, b, res} = st
  run.d(tab, input, del, b, res, h, dists(15n, 0, mics, Array.set(F32, src, 0, (x0 + U32.to_f32(U32.and(k, 1023)) * 2.38418579e-07 : F32)), dist))

@unsafe def runs(n: Nat, +k: U32, +x0: F32, +h: U32, st: St) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, x0, run(k, x0, h, st))

@unsafe def runs.at(p: Nat, +k: U32, +x0: F32, got: St & U32) -> U32:
  (st, +h) = got
  runs(p, (k + 1 : U32), x0, h, st)

# Setup
# -----

def load.u(xs: List<&2, U32>, +i: U32, a: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      a
    case Con{x, t}:
      load.u(t, (i + 1 : U32), Array.set(U32, a, i, x))

def load.f(xs: List<&2, F32>, +i: U32, a: Array<F32>) -> Array<F32>:
  match xs:
    case Nil{}:
      a
    case Con{x, t}:
      load.f(t, (i + 1 : U32), Array.set(F32, a, i, x))

def hex(+c: U32) -> U32:
  Bool.pick(U32, U32.is_le(c, 57), (c - 48 : U32), (c - 87 : U32))

# a string of 8-hex-digit IEEE bits into a from slot i; answers the next slot
@unsafe def hexload(s: String, +n: U32, +v: U32, +i: U32, a: Array<F32>) -> Array<F32> & U32:
  match s:
    case SNil{}:
      (a, i)
    case SCon{c, t}:
      hexload.at(t, n, (v * 16 + hex(Char.to_u32(c)) : U32), i, U32.is_eq(n, 7), a)

@unsafe def hexload.at(t: String, +n: U32, +v: U32, +i: U32, full: Bool, a: Array<F32>) -> Array<F32> & U32:
  match full:
    case True{}:
      hexload(t, 0, 0, (i + 1 : U32), Array.set(F32, a, i, F32.of_bits(v)))
    case False{}:
      hexload(t, (n + 1 : U32), v, i, a)

@unsafe def load.input(ss: List<String>, +i: U32, a: Array<F32>) -> Array<F32>:
  match ss:
    case Nil{}:
      a
    case Con{s, t}:
      load.input.at(t, hexload(s, 0, 0, i, a))

@unsafe def load.input.at(ss: List<String>, got: Array<F32> & U32) -> Array<F32>:
  (a, +i) = got
  load.input(ss, i, a)

# audiobeam_input[5760], as the IEEE bits of each float (8 hex digits), 120
# floats (8 lines of 15 mics) a string
def inp0() -> String:
  "bcb12db5bd7d0f703c4fa7b13d3a9a94bd0311693c76739ebcb46e62bdef6fe5bc3c1de3bc6cb29bbc81121cbda505313ca8f016bb0144b6bdfbe33bbdaa8e48bc315f523d9a4f8fbb726ec23c54aaf63d744a3f3c9ab3f8bd64d6513d2b9f07bcab8a1d3ca83a68bdcc55ebbc7b26673caeef513c5cf20a3bcd57cebc29555cbd2afb0b3d323ae3bd2d132ebce0d7083d38df583d6599a43d801e4a3d2eb5313bfa0c813c70db343d608bbdbc64631bbdb5acd73c6ba9c13b84971d3d12de0d3cdf69533ca9bf203d100bddbcdd3e7fbc5b047fbd8c819abde31b7d3d959703bd55438fbba780c0bd1a9815bc42e345bd6acb9ebbb39341bc09be8b3c8011d13d3ca86fbd7d6267bd074f803c8cc1ea3df1d10a3c06a149bc70b3d3ba3e798b3d3f06d3ba36aeb3bce393aa3d73e4f1bbb7aa32bd112e403c52751bbdd49040bdafd9dd3c9d3938bb2e9e023bb25c1bbc16e9d53da27f743d4158ee3dc65161bdd822e0ba5f13fe3d738d0d3d37ae95bcec69103d36426cbd2370893d638fcfbc419025bd6f78d6bc3031663d6ad9583cd9c3ea3cb53317bc6d0fbf3d03a6e5bdd3033dbaf727a53d1c4f09bd17ece8bba7fa2d3d2e502dbd6f79943d2cd321bc74f5af3c8ebbd63ce1708cbdb86b45bcd6af3bbc3d026b3d3a08d5bdbbe5bc"

def inp1() -> String:
  "3c861a9d3c07116fbc93239abd9a6d38bbdae2f6bc17aa74bc948c90bd8b1b2dbd0806b43d42eb84bd35ad3fbda3b753bdd3334fbd3e0268bd8c459b3c0ef4adbc247fd5bcc462b93afdfbdcbc4a92b2bd074e953d7eed4ebd441cf0bca139cfbd03e2e5bb856fcdbc933c343c19dcdfbdba9c0f3d139aa5bc18d6d0bd20b964be0f96d93de36189bdbad2f0bd2512df3d9346bc3c766d7f3da7373b3d23d279bc5b59a73ca0ce253b6a08bf3c36f280bd24677e3d149e943d2997c1bd70a86fbbffef38bd5b2ac03c551469bc8a90333daea26d3d23c18f3d3b6703bcff41323d4994673d7b24243d31b5b5bc35ed15bcf0f675bc549a913d8084153cd5fa35bcc9a7bebd153dce3d91c8003cba64d23cf74d3ebcfe082ebdaf57edbd3f55293c24f90abdf683513d0e4c323ddf92f3bd9a3162bd5bdc53bc86518e3d560ddabcb533363d30e4b63d5197673d88c7023dadc58cbd57d89ebbd65a083db1b7813c0fdb373ced117abbe086c73d52fcdebcedc9183d1c5bd73cb6fec33cf7198cbd3071fb3da371003d41d060bd00768f3cfd2a25bc56d6273d3d71ef3cd377b6bd55c3413bc341793c2559fb3c4650d03ce445d03d0ef504bcd2d5fd3c58c0d73b707aca3d0738553cefe6d93cf642373d3a66bebd1772143d9dc436bd8bbaf8"

def inp2() -> String:
  "3d5b9ec0bd7c76b13d29bb363c3a3e8cbd3442e5bcc3544fbc88d4cc3d18a3cebc007ddc3d9025bdbcc66678bd11ec153c938b053c440fc13b270fda3b4ccf35bcd59cc2bd336a30bc53b06f3d0784f4bb7fd5c0bce796553d2a2886bda9d76c3d6812313d0cddecbd64a8fd3d8d4a3f3aa462cdbd9f2cc3bb97d4163d020627bd6357f7bd0d1732bc1a1286bce3f99e3ddefab23c5f6d26bd19f3563d258e1abc611327bba570923e071c913d94c925bd1446b6bd2ac0bcbe380ed1bdcc0a86bdb544d6bd034c613c8b8fde3c9409be3d380d3bbc31fefb3c22929fbc87b332bd0e45943d1254c03cf8957fbd1729c23c704a1abdbb6d65bd0737ef3d6e78d7bbdefab93d1593b53db27fd4bc675b4b3d5fe9bd3ca95bcebd6f931abdd35fe93c8bb013bb9290df3a3b7deebd88db90bcfae0243d69918abc429c323c8c14c93d33f16d3d7bae053d2283bd3d9e27f73d84f55fbbb932753d64fe8cbcad4b5d3cc63ccc3c4956963d11fb93bd1845bebd76e1133bd3f3c83cae36f9bd8c79843c3741103b9905f9bdd3e360bd9e70453b9b440bbc6fb63c3d1ae1953c85778abd44a5f73da5e3203b09a7853e1f2421bbc915c6bd92f586bc93c1173d3750293c0a09463ca678563cbd352dbd438a0ebd15ab3ebc64c2dbbc6c69b53d5dbc46"

def inp3() -> String:
  "bd0ea63cbdc48351bb2894293ccee9edbc935709bd04dc883d984eaf3da112013c2e999e3c0a168e3ccefbae3c30a7bf3d8f9c6e3d3b01e6bc8c1d943d2f3aa3bc1e966cbbd22454bdbe4fc03d603a19bd99dd21bd9681d3bb44fae8bc01eafbbcae3c4ebc93b4de3c95129ebdbc4bc6bd853ae8bce6d5503d805f6fbcd44d38bc81b2443d8b65383bf230b13c235fa63c7303dcba5fbb293c907ef63cf96ad2bc4b1aa7bd7007e7bbbcd533bbea7897bbd10f04bda3377a3ccac73b3c0e2524bd4bb07d3caa47f9bd9ccbf43c9970cc3cb1e5193d2b8b15bd247891bcf7d9cc3d9af84a3cd9b93d3d78de443d29043ebd93ba0cbd5d592b3d3bba003ceec968bdcc4f94bcc722f7bd737af83d2331f7bd44d916bc83bcf63d5828063c9cbb4a3c5d2e6fbccf5dff3d2b6d2f3ce927893d11cf42bd2c1c7a3cf5f1bd3aad00c33daacac53cbc00a23d2a420d3c3a8368bcdcb0d2bc9b584fbd8192e53d6ee5e63d47d8013d65855cbca44fca3d460fb13d83482b3c0bddb7bb932fac3d59a671bb617cb1bccdd5b03b6fa1e33dc5d2cc3d990b0dbd89c2d3bd48c3de389717933dd01e9c3d0cf12e3bf0b90bbda44d0b3d471a563d03f704bce5f730bd16cb6b3cf996dc3d314e91bc6103233cd319e03cd95a903d8277e93a6c36d8bc125c60"

def inp4() -> String:
  "3d26e2863cb2a5b33da33b30bbf838563d90bdb53d19f0793b80e44abcd25da73cb98768bd8487bb3cc731eb3c7dde1bbd239b313d093336bd74b2493d114de53d8859a33d8bfbd3bd9e0d6dbd0843edbd32a7bb3e04d1323d7971733b8e5bc9bdd508a43d3092a13c5e739f3d0adb633bf1869ebc8276d23d83f9063adfcf233ddad05c3c600d93baed6569bce98a00bd8657983c97d94b3cbf06f63d41c02d3bfd190cbccc39c8bd121a7b3d4716103dc7e1e63d0997a73c6507bc3cb90ebfbd61ea8ebcc35482bced04d2bd3b88fbbcd18cb53db193173db01c1ebd37a02e3c8eb3cc3c746649bd80800cbcadd2df3d74bc553b2d7c063c70c7d6bdf40c97bd97aa1e3d0a0b24bd94fb013ca519bfbd42d116bd04c90c3c99e0ff3dc18e503db042a2bc4f619ebd1c8c45bd7560b73d1e6cb23d06cba13c5ad702bc9ba8c9bd2329833c849762bcb0940abddee491bcf2c71b3c52ecfd3ce42b703b696730bd41c4bcbddc9c47ba4fda1f3de1b8e0bbc8be373d580130bd4ddf083d0373183d009ece3cda2725bb43d63ebd770fb1bcfd77f8bd1d2f80bdda61d6bc352d59bd671db7bbfc665bbd2842f3bcb12fa7bcdcf81abd3beaf43c7ea64cbd492040bc2ceda0bd50ae72bd02854a3db856a33d3b99df3c81546b3d7d33bf3d23bcdb"

def inp5() -> String:
  "bda40c623d15df0ebd2405bcbbb1728fbcde02913b0775533d2c53ddbd46d31bbd79d5cc3d9401e63c97f1ec3d045edfbd1a4a5c3cbd27a2bc0a16ac3c538448bb995a05bd9b6876bd38582e3d798bc73c788eb8bc043ff1bd02b7da3cf13def3d69665abcb7ad3e3ce087e7bdcddfd2bcf89157bda44b13bd585a723c6a1668bd106dddbc50473f3c28b985bd98ab6fbbead31fbd811fffbb591cc2bd17a12bbdbcbc173b9125a3bccfa07bba03886bbcb7b6ad3d90fab33d3cb12b3c5ad503bd9a51533dbcf971bd7759a03d80c764bd3fbf163d83ce6f3d861898bd4e60823c387a55bceaa31b3bc68c0f3c00387fbd24314ebc56bf16bccd67da3c7ab3e4bd7b4a25bd275d273d393d9ebd37e1393db43cb7bd085321bd662d4bbdf45c25bd8b4dc4bbe7830b3dcf22a43cdb8b8cbd3a04653d96dc723cd53011bd9e19f93c97529a3bd2c7fb3dd7c5b7bda8ec97bdde98923db28f023b8ab5f13bd942a63d4f7921bcd768fb3c397669bd5be876bdab63883d1bdec1bcd45dc03db369ad3d38380b3ca8e1093d1a510c3d6728373de0cf283b0beaf5b91c9e733d8b1f5a3b52485dbd3beb8bbd34f7443cca787e3da3d4383d5690b6bc1bf5ccbd1888713ca2e26d3b85775ebdef279fbcd80fecbda29bc1bd11812abc94b25dbd18568f"

def inp6() -> String:
  "bdddd6c73d6217d63da97b44bd655c57bd8600dc3c84cd3cbd8baf9bbcf0fb953d5a58b43c8f230a3b7488a1bd52f070bd7f0165bcf33e61bcc8a5f6bb330a693d70e81ebd8188ca3ca9d3ae3c1c9239bcba1fd13ccf39d5bca2d8d3bd0c3e19bcca29313d8dcc0bbd0e263ebd210bfc3d6c8b5a3d0c214abd4ebf9e3cce3a16bd407eee3c84e3bdbcd6aa213c2e2b803b9526973dabc0953d47cd913cc1ca87bdaede87bbfbab6a3c5e8def3dd002933dee0c7f3cfb860fbc99ee7dbcd05c243cd5a8cabda5d5873b9bbdca3d53ccd8bcde6fbb3d077db93dc436e3bc8926aa3d5876663d97f1413c0ab58fbc8c4f7c3ccff8c4bcc818513c29cacd3d06c3c53cc502e1bd14f277bc96851f3c9d0ad63d130b2a3cbb7825b9e15f6bbd18a1a3bcc57dc2bc2678e1bbab31c33dad7e1cbb596a9cbd8d2557bddc4fe13ca3cc913c242500ba837befbcda4a1dbc67ac65bc9c6a293da8c7f83d4f21afbafc4edf3c8a19513d3656763cf2c4b0bd98ef9f3d8d93213c9222b1bc80abf63cc07e89bcdf4965bc8a61e9bd7ffed73c9a20f93d8adc3abd385d70ba50e915bc867e43bc87c110bd03c524bd00d33f3d722fd53d2e10913d6f5f67bd1aac303e14ee0f3b97afecbc103b34bd1917bc3d360b43bd06f28f3ce2ff44bd3e46d6bbb18da9"

def inp7() -> String:
  "3c9c52303a9175a5bd91f7413aed68c23b3047bcbcfb62a2bca270e83cfcde0dbd8087b2bcbb280e3d781bb43d193ffb3d1426e5bb19a1fd3cd4b14dbd4e8364bbe830513cbab927bd39715c3d354ec4bd6310b8bd7794fdbd3737c7bb2efebd3cfbabb33b813d823dab72aebc521f223db667babd2b2d5fba7cfc7abcb57441bd5e46debda3578a3b42cc98ba0f4489bdaab3793c27cb57bdc49e033c34ef22bdcd8de13d5ddd653d5adf253c2db4ea3cf4af83bb2133a13c3b658dbd2d2d5abc11612bbcf179983d164cab380b26f3bbf1c1afbd205651bc087e453d3fa8f6badf50503d3bf9803c7f8eadbd65bc04b82c6af6bc2f0981bcd5d801bc0a32893d0368d13e18f7a23d23b223bc00365a3d3f60123dbee01f3cc86ad03a5b76c23c79dcc2bdfdf618bcea9db6bc829204bcd256f9bd545da43ae735d23ba1a243bc81e55fba6f5b9bbc7ed8903cd482a3bcf3c6fc3df9e5493da5d5493c8c77d43c7172f53d77acdc3d600c073cd3fa7e3c2687453d1c78ddbd77e1f3bc63ab873d0e3f29bdefd8f1bc37c664bd2123cebcdfb8b33bc18a483ca9e3c8bc624d62bd6d7eaabdbfdbd0bd4b6f68bcd954d53d582178bcb02df03dbea6eebd0fb21d3c6cbe723d6eabcb3dd389bcbd0c590ebca3d4423d24bd093ca92e253bab13b7"

def inp8() -> String:
  "3cb006e93cc6497f3cfb47b3bc0bbeb4bd5cfcf83db80b483dd5be74bc1f7d72bc1f91e63d55a82f3bdfc6dabd0af666bd10c6d8bcaf77ca3cc8bc013d37cc4cbd16c7323d3f88e23d49b2ee3cf1f4e0bbf6cacf3c0b26e03e0789013dac6799bd821a0f3b887f253bcfce45bc5611b7bd6c1daf3c9b3de23d1665923df6f4103cf34aea3d827be4bda1a47cbde32b383d99dc5b3d16b4313c93d8323c861f7cbc3a194fbc361854bb4b3d513e02979dbaab39163cef007d3c30079a3c0be9b63cfa4fa23ca2961abb08e30f3a42458dbd8d457ebd8e6a9ebd933bcd3cd8f2f7bdd92e3c3c74e0b7bcab18db3da728993b12bebcbd3092a0bce834bc3cb252b9bd2a05a23d4e29c4bb4981933c052b68bcea14acbd19d5af3d3ce4b1bd9ab9513d2e04f8bc50a6b5bd4788353d0b97c03d1c190dbda3b4093ba6afb8bd175f2ebbd6fc8c3d7c2d763d22ce65bbe7ebedbc247a9f3dd9d11dbd0425c03d87c03dbc7fa38a3dca65773ceba5913d4cc1063ce60eb73b780e6d3d1c0dbcbd809ee9bc0389943c90d2c23e1d89a13cfab725bcbbe9d8bbd8c07f3c03722a3d817e563ca2ec69bc4c8955bd0740de3d5e5a14bcb49b123d9c339abd1c29fd3d2c82db3d8bc6323d4b098ebc479540bd0b0f50bd094477bd23fe973d1dc41ebcf96618"

def inp9() -> String:
  "bc98716d3c8026d13d24de353ca2035bbd014616bb4caa0fbb294c403ce51d51bd66fc033d41fd1c3b7d18773dcc93ebbaee8a263b4bf1e1bdba95ccbc6de2263d179820bc37b9a03cae222ebd5d21e13d6d0506bd2e98f2bd092647bd58ac7ebd89ad723d529b6d3ab692093d5515443dd8edcabd8d4f4bbd9665273cfa0cbebbbb4f75bd063b693c1755dabbddfee73c294c29bc7f3a59bd8ae3d2bd8842cabd830a183d66434e3c7f4236bb31a23e3cab38ecbc3a9a5a3cc72ed03c1dcfefbd111a113cf44109bdd8bc5c3da1db673d7167613d49aab9bca8be083cdf4a873daaf40f3dcdc3da3d9def733d21de243bcece68bd8b96923c079644bc7060583ddfd305bd5b77abbd48b48d3dcca3603d12536f3cfb0ce83b0ef087bd114b34bd6dc31c3d3e8d0d3d5936b13c8493743d412c393c7de47fbcd586f83d5da0b93de39c0bbd312de03c896ee6bdbe02633dddd6413cd980023d68b0a83b88ab72bdbed9d6bd183b653d94ad18bd70bd2dbc09c145bdab7c02bc73b4793d2b8d7abd05fd70bce4fe033c395b053d4adab73b05003c3d1cd187bc700244bd0f66f83d032556bc8c8185bdc5b52cbd3f640c3c8da0913c8157633bad2c323d2b31b43d3dc5df3d915294bd073024bc7ea256bd84ea323d378ede3cae9c253cd43352"

def inp10() -> String:
  "3d00aaea3ce28e733be8613b3d14450cbcf3dd1a3d6da0f2bd708c38bc5183333e03a4dabd90b5e9bdcaca96bd070af53cff837f3bd82089bc8b29b03d243433bdde5ec03c3a8b773d8cc5c53c168078bcba66833d866e293d36c325ba0c0c5f3d0504c2bd654e45bbc2b1e6bcd61df33d42b307bd33d6523d411519bd4f026dbbac0fc2bc0a2f2d3c8d719ebd87135cbde853c1bcd34fe33d5bde67bc2c08f23d68d947bcf8cc94ba71e2b5bc3ff6d7bd8987fabd4ab811bcde6bf13ba0d767bd07bb82bd69bfbebb6aaae0bc9bbf49bcc06dddbd877830bca1a2b4bd6c0001bc915b513d8081e53cfbdf29bcadbe1d3c2fb6d0bdc32a0dbc0920c53cecfbb13d9ed130bce8ed513d1fbf503c9852d13d96be23bd262cf43d2597f03d55a7f33d8ec99e3ab66adfbd2be5bf3c4544cabdba14a43cfad60b3da37ce0bdc3c09e3b9361933d594b22bd20e4a63b0f09a43cdbd7c5bc2f32b33c4cecf73db34e38bd2cbb6b3d979859bd4ddb303b8b11853ce975663d26c1eb3c5f53283d19a04c3cedbf173c1b993f3d96df6abc2ae4ca3c00d80ebca06545bc5ace023d3eaf25bc7ba5fcbd17619e3d207e7c3db9e225bd6abee23d8c6d403cf8de82bc8c5828bd4c2a953d87a741bd10493d3d293e92bc2aa22bbd95baecbbdbbe76bb148415"

def inp11() -> String:
  "3d5e103ebd685fc93da42ff93d8cb6df3d532c48bcbca6053b1c468a3d315174bba4211dbc0c139abcbbd5c5bc74b156bc9e5de53d02e0f63cbb15e6bbd7b9373dbf9e8cbd5b0cdcbb9cd1563da05752bd83a4903d572df2bc0b4010bccf83f2b8f4c09cbc8994cbb81af6933da33d1a3c938d9b3d39710e3ca04ef53d3892aebcda95b7bc9a2088bc0be6eabd4017aabda1d382b7b0a6083d710c7fbcce1f7a3d76c3b5bda93d53bd8e10fabc76cf6abd0f15423b921458bbc197f23db818283da797483c85d8b5bd5dece0bbae8c20bb3a9f933c8ef439bcc65c333be9e939bdaf4245bdc811193d5d4abd3d8cc6a5bd022ed13cf07857bc89fa9cbd0c32c2bd490f87bc112db4bd2da7053d76fcafbd230b5ebd23b6b9bc33c51bbd02ad14bcbc975a3dc3578cbd1c301cbce4ead83da36ccb3c76abd7bd76ad713caee5bf3e0f7862bd901b9c3dc3862abd626e0c3db9b4ba3c0357bb3d1bf1583d0d1de33e011dab3bf458e83cb5b25dbba89754bac803293cc7c9793ce6af983d821b3c3d94657ebd88a70c3d4c25633c28931ebb75e9a33cca04ff3ddf568e3ca8379bbc883101bd42433e3d9351293ccb0a7ebc4f5ec3bb8d5e45bdae369a3c3ace533d2ccb5d3c931352bc1c6b9cbce44b413bf887a23d13fc48be041096bc759ec6"

def inp12() -> String:
  "3d20581abd9d99233cbdad943d05a8703b6c240f3cc776d7bba3db0bbd22a8a2bcd4a56abc0ad89cbd8bbe74bceb79f43cbf36283d3028393c5047a13ce8e1bfbc8272483d3445b3bc80b5433d36b5d1bc8f3a73bdfe6da13bcca63c3d87832b3cacbb143c14af17bca8373e3d8d6976bc17bcf9bb3581ddbd28609d3cb3b1d2bc0b27c63da3561b3cecff00bc80ff26bd62c9ef3d47b8a8bcbe90e33b02e08a3c8cc01fbcda6aed3b412d9c3d15167ebc2f9d56bc5bde4fbc6a5881bd53fafabc1137a2bd87f510bc9669583d27ec4dbcb2c2d93c9f4e453da045cd3a9c706b3e01c04e3bb11d483db7684f3d536824bd742d4b3dd656533d10b173bd992ffdbd888cd43ce719ae3b817fba3d2dbfd73d479cfd3d4bb5f3bda8798cba88b8e93bd63e9e3cde0942bd7bec0dbde1e6b0bde3172f3d4008c4bd486a89bc4206f9bd047aca3ce610573bd61c8d3bd25cb6bd54ac3b3d7429babb47d554bca4280c3bdaff593d0fe02c3d495970bc3e0d85ba63d07dbdb15af43d7f2da93c1a59ce3d95e8943bf5f5633c78d9613c0a643b3c859b96bd150411bc807d6ab905b3f0bd21f54dbcd5b3aa3d50d2dfbd1fb8bdbda00e96bcae647d3d03962ebd48d248bd55107f3b9fdd623db3a14f3d1950663d176667bac3b2cfbd882c643de6fb24"

def inp13() -> String:
  "3c8533a4bde916af3cf7b03a3a4f2fd1bd1e43393d30bbd93db47d8fbc74560f3b82048a3d176a4a3d811b7fbd48d9cdbb46875d3d9469a73b5be5033c3e5fac3ccd3258bab5de7b3b8e29cfbc9d7f14bd0c1ac9bd7a08c53ce4b8f93c81cda3bd0234833bb517e0bc1044773d53572dbcd820ed3c5da7943a7ec5e23d39ee3e3e12f3f8bdabf8b4bd595411bc8ca5053d557f48bddeb830bdad734f3ca7b2743c61dfe5bd3231a8bbb6af73bdc684fbbd75ff8cbd4dc4ea3cb3df783d402d793bb36e00be039a0b3d5b266ebda139803ccdfa633d1c2e8c3de52fa4bb1190103b6169e7bd87769dbc591a553c6a0db0bd42429a3d32027c3ca04c32bd06e5b33c02e206bd173b33bd5774e4bd19f655bd6cfd8dbb80f631bca120393c9326a03d936a8abc4595b43d0da3b3bc9a556abc9036ee3da16f4a3c09e6e5bc84b1f83bfd61cdbe1528bf3d913da03ce4e9e33c82af4f3d5a54fdbdaba1efbd892fbbbc581fb3bd2f92dfbd739e903d4c6a823d35de343d42ec273cd07fbebd179da93c9ace493daf7c903ba9ff023b8fd54b3c9820333d615f10bd267c2cbd50129fbcbce9c6bd594783bcf51d88bd2d9113bb078f8fbd0146acbcd941ff3cbb20a53d41802a3ad0e73abd0095fdbcb4c6dc3c5fcd54bd024c0d3d5525ea3d626fba"

def inp14() -> String:
  "3d965668bdaf73703cfa08b7375ba129bd41309e3b9fcb34bcf0e70a3ca28dfdbce25c983c6b98db3d04272b3d604384bd0b654bbc23108c3cd1ffd03b28ae91bbb510b83d29d89dbce570e13da9e8713d5b9482bbd907a3bdec1e44bd1166c33ca4a7f93d3c34c23c92d9d9bd71e57dbdc63da3bcc78aabbd7a1de23b041c623db282afbdb828c6bc21a79bba75e0813d3b8ff53c0bae3b3d191407bd5a3bef3a4c8d363c420a8dbd97fca23de9c3c9bd29ecc9bb10c47cbbca16513c2215f3bda02b25bb9dd07dbd9393cdbd1323c5bca216d43c81b5f23d573a343c23c7803dd67fbebcd81c653d805636bc2f7947bd67ebafbd8049da3ccc08663d4aa1e83c7f4c35bc34cb493d184947bda1f6933cfea8f5bc603a90bd19d102bcf1e4e7bc8b55293d181db33d3b47edbd8a86d33c2a9378bdc480a1bd9ca7763dd75b3abd9443fb3cd82401ba803164bc4789fcbd315941bc675119bbd118c23d136792bc0357dcbcab7b81bc5811e5bd31e3b6bcfa908d3dcab3303d641600bde34e153d0cfcba3cda2c123cebac97bd681051bcc4e6663d36ad943d56a2bbbd0309383b7e75813d424dd63d8b2428bcbc7202bd82fb2f3dce79b4bb90df5cbd290374bd718b7fbcc779033d069fc4b97bbe1d3d8ef8aa3c7d248e3cbf0903bdcceb37"

def inp15() -> String:
  "3bcd680b3b5995f9bd77cba5bc11a0a83ad37a3abd947e823af6e095bc15b433bd206d74bcf91a473e08ed1cbdadbd3ebca48516bd8aec263ced13753d063047b8eedbc7bd321cb4bd7409cd3daffd36bdfc27663d38a67b3da147a93daec89e3c08ba713d1f463dbd6048b9bd58daaebc0b7dd23d885121bd6f48503cc38d173c9b15f63d7397f9bdb1a5cebd34bb2b3c8e5623bd830bb13bce8aa1bd5821fd3e28926c3d0df1873c98e6963cab7b3ebb8e9744bcbc08b8bd2b0aa93d6b3c68bd5b82ecbd3fe6ba3d2baad738e9fb3ebcb962083d8587b9bb163cc7bc2afe78bd73a52dbb6d59a2bc5c2e713c47afeabc5556103d0ac49cbcbb96dcbcbcdbe73d41f0563ce976e6badf8120bc615577bcf28eeabc556950bbc9c04d3c109058bd36ad48bda0f2dbbc950d4bbd785a8c3b6159653d7324ef3da839543c74c5d5bd019842bc522142bd104071bca0daac3d020118bcde0fff3d2d41f43ca12e19bcd75c61bd195984bd87230e3b8c1433bd092548bcdaa577bd14cfb0bd34d616bc7806993ced18abbc8b1198bd73e4423d9925573ce913e53d7e9fdcbd258b3cbd2d088f3d3ec39ebc97b8eebd8f2b7f3c3864a93d988b7c3b1bcfd3bca19800bc414d46bd3a74b13ce16691bd93d888bcf55651bb976fabba4f196b3d4d12ad"

def inp16() -> String:
  "3a0b037dbc9a98c8bc9cdea43c68b3523cfc7390bdba35a93ca830e4bd89b3a33d107184bd318b743d33250cbd4f3a8ebca03dc23d991b8dbc7df6bebd0429d4bc7558ebbb507f0b3d92b193bc2415f3bd37235d3db24c61bd8857ab3d817f59bd20ffd7bceba235bd0db28ebc8dfe2f3ce532c9bd3682bd3d2522ebbc20a7fdbde4c2143b2ccd19bd813e6dbd44014d3c72da22bd64a9ae3dad5e1d3d18af3d3d6f20243a871e77bc8fb40fbda67da93cd917ca3c3daa1cbce945a8bd15349f3c2bd1833d12d9933c8cf6a4bd2d0f4f3dbe09393caac997bc2b9c9cbc9ae10eb9cdf7f3bdd989e63cfd18fa3d9417adbd4a16e8bd8766203c8f6e043a946614bcca73ebbd2ede3b3d157da4bc0f5d86bcbcffdd3d789e55bc84ce373ce10358bcbe64133bf9f117bd82b7d73d89be7e3cbbfc2c3c91b3703b8908363d110af93a85bb8bbbe737a6bcaa38b23d044f3a3b9e33febcbd30b3bd738e633d2e05d2bdabf8b43d0272d83c725c863daa0e5ebc9c7281bd19df2bbc9e0e80bcf398e5bc8532f83c0eeb023c811d6e3c4279193d07a89ebc7383cd3c3a54eabd031bf6bcf39dc23d980ccf3d34accdbcd98b94bc69fbabbd02dc993ce1e0e13b8f6700bc77e28bbc914acabb91a3bebd70180dbce1da55bd38e58abd93dde93c5fecd4"

def inp17() -> String:
  "3d6a432ebd826fea3bb4cbfcbd71394bbd1469113db07f7cbd83da363da7bfb5bc075b53bdb2e1e0bd1644fcbd321fb0bce36d04bd34092c3ddc6665bd0b07b7bd6874b63d5c34e0bda8ad20bca4b878be0920e7bce4468ebb76d7c03b2e80983caf97403d4b27bcbdbbff4f3d688134bd9429e23d31b532bd83b16cbcd58b8e3d00bdc5bd462a31bae0b4da3d1dcc583d41c854bc0b3d563ccd97e1bb1350873d4521ff3d1aad523abd01b4bd349d803b94f40abb54821cbc4d57b23d43a7e7bcea762c3da14839bc8665e13d786ac0bd6d726abc907c2abd8e0be8bd1ba3633d2062233de7df793dace244bc3a927abc84b528bcf5138dbb36f69bbda3376b3da94fad3c5a3b49bc92e270bc1614863d2803ac3d9b82bb3dcd8b313d1f9b2f3b99feecbd38eec1bd4699f2bd2bbbea3c3955213d16cff13c933d5d3bde7dc53c82c583bd4c4c4ebd17cb5c3c6cc15e3ca49abe3d0cc571bbb46a77bd89827fbd473f74bd8e47903ccdaed3bd3f9d96bce011e6bd448dd4bbebb727bcbdd5923d832f90bc9eae6fbba1e98d3d0dc94dbd57a092bd0c32313d720293bd8a413e3abdab0d3d98dc99bd22e2af3d1275e4bbe6ebd2bb8086553d9581df3cbe07babb286f29bd86eb023b349d6f3ca07f82bdbf694bbc322029bcf32522bca1b27a"

def inp18() -> String:
  "bcde6f233cc399493d3bf0fcbccb2817bca89ab6bd5e4798bb2d6a1d3d52612cbd8d565d3d343ee63d8305bcbb2ab4a83c454bf63c8360d3bd520f64bd2cd470bad8783b3cecc50a3cdbf554bd777e943bc00a143c4735033d9496623d00432dbdbe9ca43cff49623c59b00f3d222ed83d24aaee3d86b12bbc4727f13d0a3ef3bd03c6b23d44e1e2bd20e6783c0861e33d8e9f5c3cdfec08be1e82ca3c89881ebd010305bd2d30ef3d823b853ccdc037bc0d8d693d083c15bdad8286bb5ad4cdbde651853d2aac71bd7029a13c9a1ac0bcdcd27a3d0d5220bc7811abbdede2b73c9f87d0bcc5f501bd433acd3cce068bbd2ec43abcfb6cb7bd7f9481bcb6d3123d929a67bc8f5f02bbf299613d1671a6bc3840763cd9421cbda71a85bd8e26073abf9fdd3b7c023bbbcfbd6ebd75ffedbb9e1c7a3d1bf44dbda014233caf30dbbcb3960abd247f4abd8bdd993a6d62223cda70843a3b6f9c3ca8a50b3d1cf2993c4ece313cf93e85bbc49569bd04e8dfbdad425d3cabc1ef3cfad075bb8953d73d3338d73d12db573da93d233d578470bd3451c9bd3c088b3cced3943c7f63aabce6c6f7bb5576bd3cffcab13cc0cb553cc8aba93cc23f5e3d3847f03cc9fcf73c520acb3d6ba2bcbbcee614bdc9cc07bd71db1f3d3c16923d49f2a7bd526585"

def inp19() -> String:
  "3cc68d5bbd10666f3d9c4b6cbd80a238bc3536ba3c45cc2a3da74e393da8e0883a9e065dbddd2d44bd9393753d51d0193dee4bfb3d8182d63d2a06adbcf4072d3d47c41fbd6823a03ca2c643bc4fbad2bce4b7f83ce817de3d01cf403c3d6f8cbce708493cae3f45bd2f7f80bd065f663c78c7ff3d5d4138bbf40f1f3d2110843db56ef03c9a9342bd46acea3ca36073bd26d5c2baaa119bbadb7b723d41aa6bbce3ab253c0479efbd45566cbd6eb850bd058075bcb22510bc24205e3cf1e7f7bc73b6eebd3c5b163d4aa93abcec0071bc5f09f0bd04d338bd96f5123b3e1cabbccc630d3cf0fda9bd5088183d93dd30bb7c5499bdccc57bbdcf11f43cdf278439c3336bbd4642e1bd2f6d52bd27b1e33cae2da73cea1fe0bd1c1632bcd01a943d258493be0a4f393d8942463d9d882fbd8033d1bd36615d3dfb4d713cc465a1bb6ec62c3d3ee7923da6f635bcfb332c3d3450713db148543d86a981bd896fffbdd3d008bc97df43bcf704b53bdcd815bd381d99baa40c0e3cfb0ebf3d635ef4bd559367bd8893853c77f7443c5d26fcbd5f0775bc12af893cf688043d03e6c03c64890fbd899e99bdae1c7a3d8191f33d2f4d9fbca69224bd256997bc62c7f23d8220f2bc74ffb03bf1a9b03d3ced75bd0793633adec0723d0212b43de8ad20"

def inp20() -> String:
  "3cc158acbbc86bf83c6fe05abe052692bd75ba00bcb5bf59bb66b3ebbd060b76bc8987a8bd8d9b3fbcf68f583dfe90ae3d057305bd4d45763ba4d83abd3821c03d1383f0bc5c64e63c8657713e0e9366bba2f1273bcb5535bdee7d74bb695c5b3d842ea53cd21982bd2152653d0dcd79bd644410bd2a3ba33af3cf38bd9efd9bbde5567c3aea3e5b3d0624c53d81d958bd5f730cbd5a256b3d08936d3d67a800bce78d72bcbf76bebd935c5b3d4c6b5bbcd6979fbd001444bcba46acbb722b493cbcdf1c3d1a7934bd07ac1d3d83067a3c532950bd84d735bd3deef1bc511ac0bc3a8a943d5a3a943b86080e3b22e65c3cdc43d3bd138a953c8ed8f83ca4fbce3cef88863d1bce6fbdc5f3fa3c7a65e0bdc1e9cf3d1171e7bcc385173ba179febd22fe90bc38e73fbc417cf63ce24a5d3b0f0f8b3cee85c2bcc280e9bd1698853ca8862b3d65b8ef3e055e93bd9b6a6e3ce4f2433cbdb066bd001d5dbc6c87b5bccaf7a5bbe097bebc25738dbdb59b583e22675fbdba5f473c4e8407bc2bc465bce7ac543d933694bd6869763d88d1083d7de9563da70bb23cba201fbc4b40ba3d9333d9bdd24765bcfd9d643da2c4973cafa4c8bd15e3fc3c4ff84ebd1370b2bd37885c3cf731e73d769bd0bb91fcab3d56cfc5bd8996e63d0c6b603c456ddb"

def inp21() -> String:
  "3bdcaba8bd0db67a3d809d0b3db96a9a3d3f7dd33d3ad802bd43b03d3d08f55d3d8187f1bccd813f3d775e71bdd3d95b3c2c91963c049404bca856963da3890b3d73c05cbc28d2bebb7055093c2898c5bd14a0afbc403a0fbdac84bf3d08c4bebd530a7cbd9f22f53d9567b83d64ff9a3bb727843d5e3a233d50ff81bd68fa87bd7e1069bd677541bd30f1a1bd911e15bce165b3bc28d6113a7e4c52bbdc479f3c170fc63b7eccd0bd85ee0a3d88ae973d7ba33ebda1a814bdadbddbbce080fabcd6732fbd0b2949bb67dcf63d501b3cbd77bfe3bbeb66f03cdaacda3d59da283c686315bcb52cb8bc61257d3d7b4230bb78fe533d188716bddbf26ebc6e5f6b3d256bce3c4deed93d112ed9bd1d7115bc6e54503cbe7b983d7099a5bd39a1c23d44f64bbb97407dbd61ca35bd0aca3abc85413fbc845380ba3c7ce63d423fa73d3a76443d6e5819bc848993bc0b607cbcaffa2a3d71e16f3d9d9327bd28aed63dc0490b3d0549c9bd50c2383c44716e3c5cf2243c3ff63abd0965793ddc4bd93cc1debe3d537d103d08c7493cdce648bc19a029bd256025bd9c36003c96641ebd612a35bd7b72843d26e734bcf8bf78bd1c5f493b0fe6223c768781bb98ef4cbd1828adbd196b223b73a9ffbc0cb0753d12bb5f3caad662bd660d80bdbe37c9"

def inp22() -> String:
  "3c74fb82bc884b4f3ce1b79c3deb637fbd10ce11bd8d72293d9f9955bd728191bc9b90213c41c9a8bd1e05093c877985bd38f1eebda57b2dbd0e2ab8bcab3b0f3d11582cbd938e693d22dc3bbcac6d303b40c165bc485911bc2cd905bc608c7ebd2d4b7fbdaebd913a14b1923d1cbb5d3d312e923ceb8dd83b5b309e3cefe2b53d46e383bd0a6ce23d27d8323d1495103d096e9d3cf4b6213d81a7233c75a29dbd6e668bbcf72330bd0483ad3d9bfcbc3d92feb3bc9141f23d1a32ba3bbfcf213dabf418bbfa30e0bb6f95aabd7cc755bd44d85dbd3d7f6fbd0e8244bce098bfbab4259abc9e2804bd4f02863ce2bbd5bcb94936bdada3a43d9608ef3d73e923bd9408edbd5003223dba6d313e2c46c53d33e7e23ca93f333aa928afbbc3717fbbdb70983cacf1fd3d3b766a3c9cba9a3cdba73abd3fcbda3c40d00ebcf940bdbbe6837dbd9baf1d3cacace4bdbbf73f3ce011783ce393d63c09578bbc82cea3bc2d590d3d1c28ae3d175a29bccce45f3cedba9b3d0984fd3c47de58bd81b22dbdd2cfce3d7f400cba971dad3dd8f1aebcc2ff2abd2fa787bcbd88173c1d7343bd1f81e53dd95c4e3c3dceebbced1e4b3df5531f3d095c09bd07f5493d83bbb93d3176b13cb9a4773cac9695bc896c44bdebca2f3c837b663d16e9ed3cee2a11"

def inp23() -> String:
  "bd89bd633d69e4313d907abfbcaa9d41bd6bdd0d3cf6f4d1bca0f7a83d5156a2bdf6c4b03c1615e9bd35b9753c33401fbd97c7183dcd5bae3dab217fbd4f0b623cf6c5573d8fc333bdaaf24b3d0ac8dd3d7c58363d377990bdc5ca89bba530a2bc76d9e83ccc05203c39ccec3cedfefa3cdbe0d9bca346923d57257bbd4bc7c7bda25bec3ce60bb2bd28d9a03c56b6d8bb2e202fbd037dfcbcd7ebc73cb57963bb4eb328bd0e7b78bc2d8ac9bd251290bc80a2ffbc994bea3d07fa27bd1499693d2f7726bc8714d73cc9ec853ba7f1cfbda6598abd6741d1bd566af9bd900c46b80bd54abd0458b73d98efcdbd18241fbd8be2b9ba379689bd19d12cbd87cb1b3df9c9c03cb4e9f83d29e297ba8e6202bd246de7bd1b6ed23cc160913cbd78d23e2e13523c0f5f35bc83c7e03c86aa4e3d59711a3d2f3857bd5294ebbc15592e3d92d97ebd80dbfcbb872ce3bce3bd893c5ba674bca0e3413caa1f46bda54a01bc01a4053c459bde3da038d83b28ff973dc546433d2cba513d3b83593c3f917a3d1603b1bcaf0df53db04e98bd20ef17bc163b823d024f7e3cc5ecccba9ae5f33de74c103d130d373cc4506d3c6f1dd63daae40a3b36ac1d3dbe3c443d67d2ae3d09f2593c38e86dbc5aa909bd1b87c53d1f253c3d259ebdbd113c043d0c0485"

def inp24() -> String:
  "3dc9369bbd9be2acbc40d4d3bd1d3acfbc9b733abdc07d10bbb61ca1bc98aa883ce88a3fbcc6404a3d28f8a9bd8b43c8bd1924d3bcf5d8dcbca43fa93cd0e3b3bd1a00a6bd3779f63d4b71763ce9b035bbf9c098bdcfe22fbd01941a3d7971a9bb855fcb3d172d5c3d789c2cbdae47d53d5c14453b75f2303dbf8a4ebc741ad63ce31cf1bc566d72bc0cbf80bb84e0cd3bad08b83d8cc59a3acade363b8595983ccc5fe5bcc21df63caa371c3d9f4dd7bd858f6cbc88a524bd54da6a3bf7ef41bc5930063cf2b1e8bd22cbf73ccebc82bd042e293d8051523d0a2a653b10acb1bcf269913d005fecbd9bd1bf3d7b1289bd6839ab3cb6df2f3b1af2e73ccd0e9b3d62f9963d79bfb5bd974ffc3c5577ac3d8609fdbcc26accbc83ce02bcaca4653d6d5bc43db16380bdbb05d9bc267c943ca0cdfb3c9e9a3abce6246dbd2fdd1d3c2f76903da11db43cc3437a3c94cf5abbb1a619bc02e9553d388f23bd035504bd7052e43c4772013d75bb623cbd8dc73c04b56abd37809abccba5dcbc81fea4bd565163bd3c4e7fbb17139a3c05aa5a3d8b65ea3a4860df3d257255bd8719acbd4f512cbd6283dabb8b77673d75817abcaf29b4bca960e4bd12ccadbc4b3716bc95cbc5bd3b1cf33cd130303c693902bc9dc57dbcd237cf3cf74674bd68ba66"

def inp25() -> String:
  "3d04582fbb1f43b1bc49fd6cbd6067a3bd485c7d3d456300bd793e523d9ef73cbd8823053d5260a3bd35bacf3d72abae3baf39e73b796dc9bd7a8f68bcf20495bc08e7dcbd28c3d2bd5a32dd3d9c9e183c613c7bbd2edecbbd4355433db85b3bbd61c9c6bd4a77f93ca287643d7a20a9be0a6f143d3b6cc63ce5e20f3cba459abc18950f3da30ee9bdf998063d3acccbbcf9af8f3d1e7d9abc947a623d1aa95d3aee002fbcddc33bbcc19dd23d57c3b5bbaa722fbd5f9d2bbc85d8e5bda5b9543c0fa4323d6edd0ebd8d9b66bd4040173c87f0a7bd9d4155bbd03be93d45939b3c87d087bce7348ebdb2acda3d6484f73b96a7bebb850403bd92a7d83d154e89bd13ab3238d8ebd03d25dc243caebd26bd07de09bb9217c93d014025bde9c5173d68edb13d26682ebd71178dbdccdd84bd45f26cbc4eadd9bcb0d6f5bd02cee93cc5749a3c6d6264ba53f79fbb7f759f3d9969f8bce5c768bcab5de1bcca70b23d5af3b4bc1fc59dbcc829213d1a2d683cc8320b3b971b09bcacdc44bcbb345dbd94a0d03d16930c3cda55aebd3089c8bd5d962a3da862fb3d63cb653d5fa84bbe0b27403cbf434b3d3e46243b1444a43d786668bd9ad4febdb6ab5ebd0cf1debb612e893d53a0743c4c360abb16eec7bd1fc3573c419dcabd0bbeefbceb0da8"

def inp26() -> String:
  "bc8282473a537d913c96b6c1bcfe616f3d4badbebca9f74abbc6b299bda29ac33d462234bd936a213cdbd0c23cefcf8fbb9e64da3b845b13bdc264673d7e398b3d4c4a55bd0a4188bcc8b50c3db9ab63bdc9684ebbccd0c53df594823ced1cad3b304868bd839ee03cedb9a53ca39aab3c0431b03c565219bd002365bce96254bdef55b3bc61342a3d5be61bbd55ccc0bd091356bd0fb3a53c83323c3cc8a685bcbeeca4bca1273bbd9d2e5abd91bbe1bd16dd1ebded6a17bdf1b8003cec4860bd72262bbc35f825bd2679c7bd0adeda3d8d5dd7bd08a1693d0153d33d260c1d3d30acce3d1ae3a93d83b7eabd64e9fbbd7aab2b3d943a22bd37b1ca3d3835053db75cd03ce1353f3d127f48bd6edaf9bc830a3cbd324361bce7de38bd321efa3dde324d3cb72f2fbbc9122f3d598b74bdb561b73dadc2293c2e20953b92e4d93bfd2279bd12ffbb3d39fb963c1c3baa3d1bd9803c41500a3dafed383d94ca41bc2e7609bd110d01bbad2f92bce56d60bbbf8c213c172a453c700db9bdea130e3da498353cd745843cab9ad23d726d803cfdaf87bdebab62b9b38390bcab892a3d8d85583c9d31cebc8b5398bc69178c3b0655a03b9f653cbd4dcbbd3cd9ad03bcd2ff8dbd7e829a3cfcf14abd070809bd3faf9abd9539ffbd90a1643d011549"

def inp27() -> String:
  "3d423a9cbcf2cd92bd9956b13dd24b04bd83e894bd53d251bc72ad5ebcda56f6bd08cd39bdba8f21bcf29860bd068d01bcb28674bd4850a13d1cc965bdd8a4963d235ce2bd252928bd9ddf30bc3d6795bc1d6a3bbbacfb90bc8ee9e33d28cc3bbd02efacbd2e9634bd1c917dbcc02ffebc96197d3e1a1a82bd030ba93d302fa4bd35b925bc9db51bbc53561bbd797233bd75583abd67a8943d3cb1b73cab10c1bd9353fcbdc46f00be014c22bd16b3f63ce58f40bd0f0a20bcb6ba43bd046b20bd47ebfabcdc93debd2c80683db23991bb76c57e3d8df90e3c183a553d6b41023ca0a43fbc3d92743d7a0f51bd8512bfbd4f6da7bd4c1acb3cf2a3e4bd315307bd80bd1a3d81f18e3d81a4debd17f201bd3ff0a43c885899bcec081ab907c7c1bba4d5b7bd5312493dd09974bc10f1e8bd839adf3cbc3172bc0ee1c33cb1caaebd0576793c9d2026bd3ee45a3d743471bcbdcd903c92d41a3d902da9bbd082f5bd805528bba685923d9c486f3d1d739c3cbd4d723de11e0fbd8737233c296513bc4c0fbf3cfbe42c3d1ea6f8bda5f2cfbbd15b99bae2e4c8bd8609b2bc5e4c03bc700bb1bad6fdb7bd277b403d0843c1bdb38c23bdf0e584bb46d21cbdd8a9d03d1d86333d7bee5dbc4bca17bcabe16b3c0e0fb73d292f7b3d6d9c203d0bfd9e"

def inp28() -> String:
  "3d7c5f083d1a97613b11fa9bbd08b33bbc62c56bbc7e4551bdf1113cbd2641633dea2334bcead2ddbdc6d5c73ceb6fc33dbe4b8c3df48233bceda794bd0e380ebd0ec517bc4699f9bdd00b443dc87d3ebda1340fbda3cafb3d9c073cbcec35253c965b8fbe3417f2bda112153cb653cfbcb109963cc531c539ed1fd7bd94cd40bd93cd35bc3ba4463c848fd73d3bb959bb192805bceb561b3bf5c6f4bc130781bd285897bc83c99b3bf478cd3cf53731be01f2d3bd1ff2b73ce3163f3c93075a3d0cf2503bb69d8fbc93975ebd48024e3d0601c5bd0c3764bc8691dc3d500f42bd02380b3d1a72aa3d38b300bd4714333cf15426bd3e25313b80c41fbcecc0273c379f01bd0fe6083cf9f1e93dcffcb53bcbc6e73d8a3f243d41766abcade3e7bc09e0e53cab538a3be5cb11bc4bf4e33c86c0eb3d38f13a3d3fd7aebca9782cbd96d2f3bdd222e539da12ff3cbc1cc8bd168ad1bd162564bd237bb43c4496893c485ad93d8f2d1f3cc4e6fa3be8ea6f3d1562e5bad064b4bd80fc59bb9d59983dcc00583d0e1263be18a4c03d809cf9bb7f25193d10a4ba3bd1fa4e3d9f27823ca0fd9a3d09564a3d8b42963d25d05dbd38edb33dfdc4803d77b1acbd260af5bcedb4dc3c24fbbdbd32b5e93c85ab40bc05a245bcf114d5bc23f4cf3a99fd68"

def inp29() -> String:
  "bb765022bc2612c83d8e56a5bd7e477d3d67a1dcb9a3b5583c78944a3d116265bce9addc3d91464abcb309b1bdb98716bd4e857abd8386393da503363d36eb3d3d1f55a93cbcbad4bcee0ed03d2b2cddbabe08c1bc697059bbedc13d3d8fc9bc3d9201c4bc32d20f3dda8bcabd204d54bc57dcde3c6185423decd2a7bbd1608ebd800e873db54642bcedf12f3c797b65bd4f88fd3e009ef93d99926b3d0a8c593acb593dbd572c8d3c8b8106bd06f09abd7cec773cd849e4bcdc619dbde266e93d3936113d94c19d3b9a6c7c3d5aae0e3c713fa33d479d26bcc8c744bdbb8e853baabe85be2030eebba0365cbd59327fb9e773d43d04e4a4bb1766b73dc255f2bd9fda1b3bc5b754bd259ddabd202c563d27e9af3d9ebf81bc948c85bc9a05373dcb1f2f3d71e0513d05af603d3b7cb83c1827b7bd3819f6bd4f37e2bd08aaa53d1184c93bf3278e3c75d543bb63102c3d632f5c3de9d030bcd8c7713d8ca3ddbbce72563c3dca803b4b7d6dbdcef48cbc2e9ba4bdc8f9f3bce7752e3d6f1db9bcbc8b50bc8ed9dabcb96cecbd456533bd42e7af3c9f0b7bbcdda8623c8c90373e085e06bd619cebbd4cdf143d9d50703dc1b4e4bd8d736d3c9ca2ba3cae25713d9391dbbd355088bd03ea22bcebc201bcc05d333c911247bc9e32653d5acd16"

def inp30() -> String:
  "3cc994763ba69d3ebca78daf3d113ff53c590447bc7367a7bd2c0376bbe055f53d31de99bd2d97f3bdff678cbd885421bac8e92b3cad07abbdb8038b3958de77bd7061233d92789c3cdd966d3b8dcaf7bc9b91503b88c989bd8a7b0fbc82ed55bc0e1d233be15625bbe58cb23dab745a3d6e16e8bdc0f857bc5cd45abd04f1b9be33b4e33ce96ae23dd53e76ba9273123bea1ee23cdd9c323b0efacebdb583bdbddb29eebd28c9513b72fe643db249193c6a03c93d8317b8bd1a56453daa364d3d6826e53ab856acbdd4426d3d14bbf1bcd6192e3d01db73bd10227e3c8351f0bd91500bbc866d423c81ef2abd2540613dbf2bbebd04a6ec3cef2849bd59642ebd6f30293c71069a3c894057bd285030bd6b8f3b3bbf1c013d0ce8853d1052be3bd37c9c3be096a2bdcfbd7ebcd3857dbcaa925b3d36e576bd0b8ffabcd9fbd93d0ad018bd59fe0abccbefc0bdc4e4b2bd0745243c92022fbb8a41c5bd5bf8c63c34f3e23c67fbdc3bb85bcd3e14f01cbb89e2f4bdc40ba6bb6e9bdb3d76945e3cf5c061bd9651dbbd458ba73d08058bbbb9b858bbdb124dbcfc31b83b8a0a613d8f98b7bd2382a93d265aefbcf8cd913d9547e93cc0d0e03cf3c2b8bd1a7212bc08c2223bfbf0b4bdacac76bcf0d7aebc6f0a903c93003bbdeab44cbd7e0656"

def inp31() -> String:
  "3d0cee96bce3411fbd3da042bce3d75ebcfd05213c4488d2bd070b13bbe2ba26bcf40d6c3ca70e3dbb9bde5bbdc99cfabc4fd91bbcb34b98bc7d3ac6bdf14b9f3d7b172c3cb32ed4bc2d090dbcbe012a3d8ecd603ac09871be0aafc5b9d5fe2d3d6667b5bdbb67583bbb62973d9179d3bda1cc1cbd293dc93d4c26e13c8dcbd83d6a0772bcadaad0bd7acd813d93d1ec3cd37cc2bd2293a6bdac309e3c9b00773d24f62fbd4e191bbc498b533ab8651b3d200c3a3c36889cbdb8866b3c87b7793cb7651fbbb51970bc6640893daf8e523bd84766bd0d8d50bcb05bf53d0c15393c08770ebd0bb1aa3bf793c93ddb2afb3c5b1229bd605e43bd60c7ecbd2b6d9fbb83fa583c3320a13cfec810bd3d1c93bda1054ebd26bf29bcb5ab60bd7acd553c8617cebddbfef8bd0c66ec3d79e597bdab59fa3c394ce73a0de4353dad5426bd814a83bc367bd7bd4e7d7dbd5dde01bd3e7ba53da0cdda3d018a60bc952f39bb6604e7bc46bcedbc5c99ad3d4fcbd7bb8cf1473da9695abc5827e0bc61bebe3bb5b4f4bc195535bc0d6c25bd16fd75bd0679873c0ae899bc7b2af63de3f1e13bf176cdbbd1eb443d217a7c3da72c03bcb99c5a3d9e9321bae16586bd5323c93daf34fb3a862098bcdec57c3d6f93963d805b21bd212951bd2003eabc516fff"

def inp32() -> String:
  "bd815d5f3b34eef0bb9b71753b88ed61bb54056dbd07cf0cbd5d96a2bd67a44f3d6e05693c3cc95fbbb2b1a6bc836711bd5532633c3559973d90963fbda93da9bd0795f6bc8c1bd1bd57f49b38ef97dabca7896fbd1d7ef7bd20799b3ddee21bbd73cbc7bc866696bd197481bc81d9723b386f803c0b7025bd0dbf7f3cb07133bd531db6bd780a30bb480dc13dd0a71bbc8460b4bb980a26bd0ee2193bbc08b73d9d6f903c8a7c4fb9d194b0bd84682e3ca8189b3c6f37453dc02a0d3df1fad63da9e305390e67f5bd3ab5e2bdacca113c2460c43da096393d30f31ebe1a03bbbdf6b270bcfae9993b98bd333d848712bcd8c9bd3da4cc243c8135f9bdb8625a3d1c39b23cc52a3fbc6cdade3ccd2b20bd616083bd00ed813d3d0c6a3d2be848bcb06e5fbc639e97bda396cdbd876f37bd0b254a3a02591dbcbf24613d3824fb3d3c3be73d95ada53c6abf6a3d37d71dbd3a2db43d0518a4b9b8ac47bd0ce700bd71f3babccadc203d5de1a8bdc018efbcc76f873bf858e03bd7c509bde201963d83934fbd82696cbce24fd4bd4bd2223c9f3d11bb0445823d20b8853d97250ebbf48981bd0fc5ba3c41c5a8bd4f59e63d31d8febcb7d08c3d25d15ebcd2ea57bb965c96bd2ede2b3bc54f81bd4abb15bd8e9e33bd7610f6bc61fa163d6f19b9"

def inp33() -> String:
  "368961babd297f653d652d44bcf2b8423c47b4993c17513e3c9c72273d6ef7fcbd7030d8bd254249bca50e6cbd97828fbbfab2debcd814233c1967e03a159e9cbc8d34ebbc66d218bd8699453e359b033d2083f8bbae1fc13a2d0c77bd1a277e3db20d5e3cd08c7fbbafc7c4bd0fa7f53c90a016bc8b48a7bc4388123ddf6fc3bd39b8713cf2ed64bd9782aa3da7a3fabd28648f3ce6d7773cfddecabd1d72e03d3ccbdb3ca7edcebd242989bd9a35e13db0a3893ca739613c6a04fc3b5aa89f3d3ae1dc3cea3cd13dd2d34c3d3d63053cc274513ac2a47a3d3ae368bd00349b3cdf1676bcd190c4bd2d9939bd2a8e4abc4fd72ebd8bfa56bd0fa596bc9caf03bd51b96cbcb1bea23bd1a7d43d7d8024bdc39d92bd0fc3fdbbf902b13cd9f9a1bbd70d093d25f7923944b41ebda976793d44efabbdc1323fbc8f85173c0a92ebbc2cd15abb40575e3cb7da6dbc0952c73d0cc06b3d0f6795bcde3fa1baf144a1bce3b2233d9b28e2bd50eb083cb5e9c33bb6e5d23c57ede03c612cda3dac66ddbd399f8dbd255ac3bd63eadf3c360d723d4cb8cdbd5a6f01bccf2c40bd5af3a9bb93d60a3c4daac83cc6251abd85904ebd899824bd0dddba3cd54bddbc544e01bd842848bd43b0253d9f5140bd2b61513d11719b3d144f8b3cec9ddcbcb94282"

def inp34() -> String:
  "bd7fdde63cadae8ebd84fe54bcd2ae9e3dcf837fbde112f53c8e6dc8bca298633d3e77013db2577b3d7a1170bd8ea8f23af1d04dbd82dcae3c1c0d79bc8c13563db1b0b7bd512ff8bd2c03efbc7798e93dc227cdbb6e068e3d675269bbac85df3d634e4bbd1441c33cf699bc3dc4da333cf427b8bdabc4cebd3fc5d6bd889994bda142a03cbd3da43d25f6d2bd624d0a3d0c206c3bd116653cf22a6abda3d3d1bc0cf3e53d4b2884bd5a8c8abd31ef4c3b988fa6bd6eff7a3d9043f63d098e923d10b2b8babb39323b738147bd7dc764bcce3c0538d858843c61dc95bd0d6d973dc1fbdcbc0cc9493bcc5222bc9d94c7bd4f9aedbdba24ce3cf29a93bd714614bd74251c3c8dfc3cba251b6c3d9d35bdbe212bf13d4243debbf3ea483d062888bbd355bcbdcf82bb3d0239e9bca0ff8ebc6525c3bdd47b753d73107f3d983ebebd983de6ba675f6d3dac85b73d169d863b98bf2cbddeeff03d24bc14bd962d483d0df89dbcb6b8be3c15652ebcfe79a63d17abebbc0c3ee4bb4da434bd0bfe13bd14bbe03d610a75bcd3d0793dca76dfbd2ad6633d36ff3a3dcd0f453c4981243d221875bbb3962bbccf8c803ca7e61ebb3c9842bc49360bbd173fe6bd8460ed3d001b2abd26ce603da90dde3c8db3673ae02e2ebd13b730bc9f050c3cd0cee8"

def inp35() -> String:
  "3d5b9f63bacfb5d8bda92e433d849c223d0be6863c47eee2bd82c391bd2e9c0cbdbf53013c984e2dbd7ffa6e3cddc91ebc88db3d3a60aa433d62aa7fbc425e783cc59760bca129ebbc14d3b1bdac3764bc88094b3c4cf2c13b4258223d110f08bdbb6f033a0b9877bd2001b53d339a2abd86fa09bd8065c6bd9a7b5fbd8de6e2bd9734d2bb15beb73d2be7ab3c15f0a23d81083d3b85c6efbc3e17913d0b8521bd16925abbd9c54e3d39aa7a3c7b3aa23cfe9f643a9026ae3d248c6dbd51b93e3cf76f7cbdbbc44d3d88fb22bc711006bc99df4bbcdaf36ebd263ead3c8e26bb3cc52c123dc021593e156f33bcd6fcff3b8af8953d69ac98bc2bf39b3d62b998bc7535b03d713477bcf11d273c76078e3c99c78e3cf38f30bdb7c344bcec9403bcc8f474bcb238053cd80aa83c86dff0bb41f4ccbce5a5efbd1f94b1bc6d94ea390275dc3d8f219ebc5a55eebd34f32a3ddab811bd9ecd9e3d9695573d92cf7d3cc845153c590c463cd0c5bbbca691783ddd994ebe1c96f63d26f844bd5b734cbd0a24dc3d75b30b3c6a7bdc3c3224943d453d9cbdca304e3d1122c9bcf82fc9bd4be2723d83b683bd1e41a13d27f1a23ce80805bccc6e503cfbc074bd26e7ed3dce4115bd2dda5d3d97ad173d904477bdaea7f93cb792bdbcf979d63d5a16f1"

def inp36() -> String:
  "bcddfc573dbf81a9bd25cf6e3cfdd4173d7e71a63ccef5af3d42a888bdaaedd4bd25af863cc713ad3cc548343cde8b213cd2dc5bbd3643f5bdc00f583c58c54b3d66d5e8bd01ee31bde8e1193d52403d3d23057a3d36b1883d249b17bd0b15a8bd0cd0233cf794633c5b6bd7bdf33ddbbd7bf5463d52295bb9b4634bbd68cd703cff296a3e04f4dc3d8dd5b4bd97589b3d34affe3d2a72dabdaaa92ebd8acacd3c2325e33dae1a813d022977bcf80388bb013faabceadebfbd54cb763cd601acbd40537f3d2113d7be14e2c0bd3846d23c4ca2fc3dc9075abdb559843d903b5f3c8571403d9cf6b33da932193c78daf33ddb7cf13c008c43bdcaa0933d5f383cbca08ca0bd46004d3dba64873d38af6a3cdd31633d223153bcf50c05bd39465fbcdc458a3da967033d2bc7b7bc495f0dbdbaa864bdbfee603d504484bd8ed7bd3c828d923c14d57abda23d073d2e2d3cbd0c6d293d80e2143c9c17943c2ae73dbc8f75703c8309c9bd8f0f22bd14011b3d54834dbd610ad53ccd9d883cb3d057bd955941bc48915dbb2568eb3c27c957bd1021cebc6fd35c3d2e6122bd4053db3d4bce233db6461cbbbbe6fbbdc1dcf63cba3824bd821a70bd807874bdae5584bcba4dd53ba0c2be3d7218fa3d88625bbca72209bd0b7aad3dd0a600bd20468a"

def inp37() -> String:
  "3c8908173da2fb8e3cc06f68bdae8ab53d3ad09f3cd129f0bc648d9b3df487813cff11f13cac908bbd978c4bbd08f1fc3d84c37abbd9da5e3cb33b1fbd63b2923d7e7f253d762aca3cdb24b7bd0335c13d467216bb7e1751bd44fa51bcf171bbbc8741563bb7b203bce976413e1550fe3bed2ef53d8d6f5d3d00044c3de7553cbcaa52703cd7395e3979e5e2393956773cbc4ca43bc142b23b91965c3d9a39f23ce170243b2c6407bbf5d56f3dc7e920ba9551f83d827e103d2dd0ebbd8b4b053d994d133d0538403d906dc53ca64763bcdf46e2bc564d29bdf585833d2e58443db7d2593c8d121cbd38104ebcee25cdbd366d80bda10a41bced874fbc6ac0db3cd8a0173db7a4723ae7034f3d06df20bd012af8bbda3b5f3dd09da33c1340893ce87a42bd61d6d13d0a90aa3be9e10fbc6e32613d20b77a3d8cab11bb58a5553c3d0c783c106a04bca306483ca8c2353cf7ce53bbf0e6dc3d84662cba6304a13c08d32dbd5fc09abbd2e8053c8a637c3bb58a62bb1ee455bcab9f9abcbc0f4e3c00ac2a3cc5292c3d7b5c5abd084337bc8d637fbbf136adbc7f37e43daffe093ba4de80bd6c4e27bcff78d5bc240ccdbc187b8dbe0262debcca04bcbd8eb96e3d8aa904bdb966b7bc12364abd15b209bc00a5393d76e58f3db484a3bd1633cf"

def inp38() -> String:
  "3d7419a5bd80b9f63c0a8b9c3d2e35833dffcdbabc54b97f3d4809c53ce8a26b3a01256cbd4cdb83bd83f8123d827a0abdaafa50bc5fdabbbc34640db9da43a13d187f9a3d6f04f53c7284b9bc17f04d3d8faaeebd9ae0d1bc9944873da790293dd7b6c3bd88a2463c359901bd989041bc226f7c3d8072963cddd661bcd3fba2bd451d733d7d5e23bd2ecc20bd7e9ec1bd9819febcf02d0abd07ccc83d4769d1bcc52104bdb06df0bbebd703bd3542c3bb0ab057bd11f86fbba4d1c93ca0274cbd02c7ebbd3ab3713d43e8c53db27b833d2676ab3c6a3fd73c20ed8e3d0691463d8cc7cbbdf9633e3dc1cb27bc813db0bd051a463cfc4806bc7bccafbda2de9abd7fcf593d743001bd839b283c82cc7c3d0101683d8653dbbd0dc79abd8db3e1bcab00913c5f51433d5a7adc3c8446b73d2ec505bcd239263b9499053d7b45e53d2a26ebbd4c56e6bd6f799bbcadbabb3c019558bc4a17cabdd9709b3db7dfcabd8bd3b83cad1dfd3bbbeb2abc17a705bd17b546bce7565f3c94ebcbbd236b483c27f1453d81ce7d3d00f4ddbc6f64abbb86911a3d6c1a993c489eb03d1954d23cbaf5ab3dbe43ac3c399021bd7e0ea83c7dc86cbc848a1bbae859743db306c63cf3f64bbd853b95bc8d696cbc45a2c93d2ba3e8bd0c9f503df9228b3d4b2d53"

def inp39() -> String:
  "bc5600f13c3457adbc68ec84bd127c763c4506a53da9f6973ca526b2bc89cfba3bf0f0733cab68593bacb9b5bcd277313d39f109bacf21c33d8cddfb3de3c9cb3dcd53073e0e70e5bdaffffb3d0432903d467097bd9c388ebdc26bd6bd3edb753d8e7961bcaa92c83cebca36bc98f888ba86582e3b49c0ba3d9b68cdbbcf12d03d9f42c5bd329e62bc5703ce3b715576bd727cddbcbd592fbdb53957bc34c107bb191f52bd865a033e12bcea3dc2d47e3d2f93f8bdc69d30bd11fa0e3db8bdd83ca2d6bbbdfff3a93cd35efa3d3fdbf1bd40fea8bde06f65bd3f3b2a3b588ffebd3192893d62f007be18989ebbd7bb7cbdabd876bc0aea3a3cdb5f17bd92274c3cf3d0453d1d3346bc601a643c27db1fbd8ce845bda29a8d3db6760cbccd63943e281a64bd08df5dbdb46d03bce99c7bbce6c7933c716c063cb00ce73c3429afbda1d0083c64f1a93dae7b83bd0f0acf3d0d0a9c3d3bcd46bd87bffabdd8843fbd880d293d771828bc1784bbbcbb88eabd2345923d9dfaa33c3c4cc83d00e238bc46dfc03d4317b6bc1f6f723c619bc6bbf15f063d983d4abb700bd03c50f0113c62b98f39dd2524bd5eb9473cb38cd4bc4eacdbbcbf3833bd850fe13c83f9cf3c7173a93cf8f0dbbc89d4593c8daec43c3126aebd630559bd49d7753d4fb2ce"

def inp40() -> String:
  "3d2bb7403c9730f53d4e4c803d35723d3bfa73ad3d75b797bd9d82363ce9b83a3dc3e608bd937e11bc0425683dce843f3d49a814bd87a9e43b41b33cbd134b5d3c3b1ac33bdaf99c3cf17aa2bcf170993d623fdc3cec8a14bcb717a7bc7042abbd8ba4fabb091434bbcd13c43bc23a9b3dc75d243c8bd65bbd12a33e3d1d4734bd3f884bbd4dffc5bcb3870bbaf01444bd58e882bb92d6c13d821281bd6b648f3b5d56a9bd80abc5bdda935bbcc05b95bd49f8d3bc1e77843d6fc80cbc7493473d3c26bcbaccdfddbc961f743d06b1dc3cc048f43c9f94c0bc78766c3a0591e33d173e4e3b8301d23cde2f193d263dd8ba3375913cc65e2fbcd97af3bccb07723db5e57d3d64e48b3bafb218bdef0880bda85f5ebdc68ead3d96488abaa5acfd3d2b86c23cd01f0a3cc985ca3c684d133bb62bfa3d2fec833aec1ef8bdfa2bab3dd6e6123d01fcc53bb6a72ebd0508c83cda93413ce588f8bc035dd73d00fad33b8d02e9bd1a221c3d593f8f3d52f89fbc91fc68bcc9b323bd6299643ccce420bd440fe7bc30e405bd08c658bd43b8a8bc943be6bd9485c7bd85eaf73d21a584bc21e3af3cfef13fbd5e88e83c8ae487bd4884393d977ebd3d4323163cf8aec83c1cdceebd2a5a583de72aabbc0d95dfbcb9bf983b0c2bb73d6380783c24965c"

def inp41() -> String:
  "bdb33f1d3c0fb86d3d89f1cdbc8461703c0ee82e3d76230bbdc0e40bbd148eb8bcaec0efbd01c5063cead2ab3cd96cd7bddaeb07bd912094bdea27413d0ecd7c3c2f773dbd6361a2bc7fdf0e3afe44613d889008bd124f13bd62a77bbdbf730e3cc13e803c49a67dbd2b6e5f3d036cff3c5865fdbc5366bf3d263343bcff613ebd41fc133d05b12b3d8ceade3cf630e5bc86072c3d96ec1b3cbe2b4fbafcb338bcf0108a3c66e562bd1d981b3d24ae3f3d11f8933d0250b13d5df9f03cde0321bda0c098bc55dd053dcaa3233d058d84bd5a6cb43d40b28b3c9d0cc4bd90aba3bcdcb6323cb3619d3d35a0123cd03cc93d8631febd80ded03d2fcbe93d6d3258bca3f933ba3c56403b5a27a73d56988e3d52561b3d8e04c33c88ee103dd1d34c3bd6d418bd300a013d5468843c862609bde605b93c9728c53cdeca76bd4465fb3d1f15a4bda67ee5bd3519273d0a66b8bdb81f44bd45e0843cf8a1563c192124bd327d133d4e4a84bd0a0eff3d8f580e3dc1601abd1b1256bcca56d23d4e6084bd5e11e23d8ebb173dcfe13c3c8fc2273c2223cabd68e8e83d29c3163ca0da80bd025effbbf7092abcb9a78bbc18bdb33d0a6c00bc761f6bbdabef46bb9245af3d50cd7cbd68ef493da87686bd095470bd1ebba8bdb7ec5b3a33f0153d94002f"

def inp42() -> String:
  "bdfb2f843c33a4b2bd81de4d3df7eefbbdaebcb9bd1b7d71bd295f9ebd8966dd3d4ba608bd0abf85bd92d6f13cce76cb3ca6b5563d84613abd951ab73cbef23f3ac81220bde5323dbd784c9dbb12c80e3d8c9666bc1be3d0bc123db6bcb909bfbc103fa63ce4b2773cfb85db3d26ed7bbc9d14363d9c3bb23bb53deb3d8b35143c8a928cbd08d6433cbe93b83d01493d3a1e1cbfbd002666bc3eb54dbc4f6ae53aa8dd51bd4d8029bba383eebdd1789dbd4692c5bcf52c3dbd6508593d438639baae40b4bbf634bf3d5e8a8abd2dfa6ebd0479a9bcacd2113d487c92bd9e2c233d3e2759bd9177fbbc081e92bc9a679abd07682f3cc7140abca36ff0bcdb1bf0bcfff38c3d4994c2bd338f37bcd95d5fbd03c8f33cffdf9b3c96b3403b8a1528bd824d7b3d1bedb6bd9a28f3bd5e57853dd48df4bd5d711e3c244339bbd9be9d3da93afdbdf5a5243cfe21ddbcfeeb823d50b48fbd536029bd46ef58bbf3c32bbd441b78bc1b923dbb307fd73cbdc5413bc3cd9c3cd42d88bc767542bc6d3f4d3d2c567a3db73f743d38bbbdbd53533b3d792d5c3d27e4c7bc8e95aa3d75c1563c4b6f973c9869ab3ddf1455bd051626bcff0feebcf440723ca5869d3c87b7163d8f81aebd4b098d3d238506bceb5b6cbc9014a93d926ed63d17071dbd0daa4b"

def inp43() -> String:
  "bc8b062e3d0de70cbcab39323d2c9ca9bd9c4d5b3d3c6968bd96529fbda7c3d93d1d8d6fbc3cc5173d94e11abd2120dd3d7202b1bd0c5206bdb0a015bcd0b6833c7869503b8f2694bc3efcecbc7efebd3d80054abc318c2c3dfe9e69bcbc14f03ab4aa333d08458a3d1eb900bc5fbf943d75147e3c726e73bb144b173d494c63bde88b043c5b673ebc6233593cdef97bbd202a0e3c30f884bd0f3e0bbcbdf976bc84aabfbc9e5f05bb3380e83c93a453bc81b382bc17a0b3bd84812b3d42ee6a3d5f99c6bcaaf4603b9e81f83d11f6a63d48cfd5bceca2b43ccc056a3d3fcbd9bb87e152bd99399f3cc5e11ebc46ff13bd46628abd524393ba48d56bbb04f6bb3d34c3e73c6379d03d08f716bc8ba336bab741693d779b283c834af4bc247750bd7200d2bbdf0944bca9dc7d3d8359093c0b6170bcb747b53d32aa923c82c4f0bcf7ce94bdab9d56bd0c65763d5b8c56bd3cdf8e3d0396213d710ecbbd9fd3a33d5616d03d0d0bf33cb0983fbc8c9b44bd50410abd051255bc8fc0be3b4f492a3de311983d70ef2a3b34e19bbc97479f3cfe1c523d8ec6bc3cd69b6ebcccd1b13b0b30c83d82284dbd0c137b3d4783b0bd94118bbd30458f3d1279a13d59ad113ce609023a43ca283d0994efbce436163dbf10e9bb4d78caba932794bd38b31c"

def inp44() -> String:
  "bccf5063bddda646bd86e70a3ba5f56dbd6b42423d031eb1bb65a49bbd23aa943c85df63bbfaabe6bccee7603cea2d02bd83b248bd90ca3bbdbdbb23bd66b878bda56ccebd8545c43b04fffbbcc534943d2de87c3b9ce0fabd2c9e6abce809d2bcf042a7bdbdce373d3ad9a23c4fd691bd5e94623d2c643c3d23e896bdfbe4b43dd492c83d698e3abd21f984bc99bc3b3d03b82e3d9765bebb98c21abd62818c3d353b003b73a06d3b60d5443d2ce889bdba8b4c3acf109cbdcebb30bcfe4d093c85a265bd6c1c1b3c0b5663bd6e3fc63ca262d9be1381c0bd63aa55bb9375f2bc0d5294bc270a88bd12e27abd8e328abd1cbcd5bd2799cdbc425db63d50b0a7bda44332bcd6f6573d9d08aabd85f91ebc6a99e5bd340d54bcb40b84bd83f012bcba3a953c535dc4bc91fa97bb9c95533d0e13253d8314e6bd5a68febc97808e3d49e450bd38969fbcf040bc3cbe28f2bd48a56d3b42049fbbe63481bdbd3adfbd9c93b0bd0be71dbdce7d69bda3fd443d73a95ebd034accbd0df219bd2f8bc73d31e8cbbd7c5b473cc10a683d4e6beabc3213e83ce2b4ac39dbff9e3deb002c3c7df9343d5c12f53da88a413d13d36f3d04bbc13da113273c55d0e4bc88f4b1bd2e24213b074261bdd229803d636665bb2c134e3d9761d7bd033aa23bc24561"

def inp45() -> String:
  "bd4af85d3b8463c43c9bb29e3c7660c4bd1d6acdbb5f68d1bb3d63fdbd54a657bdc030d93cf53fdcbd20ef8e3d356999bd2d0f32bc881fa9bc2e8aacbd0f0516bd02783d3c9b53843d782d6c3c92ccedbcb20e253b26aa31bb188bd73b9c3cae3cdb4f3dbda41f2ebd4b92953cc84201bd948e65bc9b62fd3d884b9e3d8a66e7bd006a183c84218b3d13dee53c377cd53c01ac003d241dc93bc686c5bbf468f63cadf6aa3bce9341ba987d7b3cb6574dbd0c47a9bd3ba4c43c2d52d5bd6341b5bd8c4debbd9dde2ebd5cd4003d74e66fbcaabada3cbd13623de51deebd92364b3b42700cbcf49e063d3f36e33dafc807bcab31243d069b8a3cb6e0cb3d4613c93c0f764b3c726153bcd4df48bd3f5e47bd74de82bd3015903da033cc3deb8b753df64230bd6898b0bd4655a9bcd0340c3cca0e003c91af483ca7a8ca3da02ad1bda8bcb0bc654be6bcabb542bd67e8dfbcdac4d1bda6f9ea3bd3e4c83d69408b3d4cd0a43d121ee13da5a204bd364079bcd695993d39173fbd2de6133d6a7e49bd3cefebbd609f9bbd4ea2eab96ad433bd80fcb13d15ba283b9440b03bdf54393e26f84f3b81bed5bc30d3a9bce5d34ebdcc332b3cc408bab9baf4a53d8849843d9c407ebd25a4f9bda6a61bbd9df5383d0ec6903d3113303cb568b0bd1e8204"

def inp46() -> String:
  "bd5db66dbd05a32ebd8fd0a7bd53fcd4bdc415dfbae6d23c3c0f21b6bd3f7b1bbd37b5a23da88c483c26e267b9a1d4653c889b5dbd2fdd09bd01aa65bd677e3ab9f9db293ddf06c23c451657bc5cbc1c3d1419943d3784553c7a44b2bd4352f33d771d893c60ecc83d476efebd1090d1bd98ac783cf8fe193db0ea38bd4cb6d23c6474a0bda896013cd5a26dbd452e0fbd7085163bae9e8abcc9106cbcfe5ba1bd8ce46c3cd60f8f3bd49a4ebc8f16523d8e2b233dc5b8c33c88f0cc3dcf31dc3d0116aabe21b711bd02b9aabd30f5e7bc55a2e83c31f4ee3ca4a4edbd71623c3d3866b7bd379d7ebdaf8df33d40f1d43da6d1c53c7e39e6bd4f0c723bc1bfacbd9ac8bd3dee28793d4290283d499eba3cb64186bc8bc8113d8992ddbc10393cbda20b3abce18f4f3c93bb92bd812803bd07232dbc5bc80fbd1a3723bbb431313d4af3f2bda04530bd3dd6e1bd1b0300bd3f65413d526ab4bd02ed8dbac7a79abd8b8ed0bd61ac31bc328120bb27cc743cdd67f3bbfc41ebbdc34067bc98a954bddc3013bd65a9f43c676617bc95096c3d3670083c5ed54b3d0424373d37c068bc81f4c6bc255c30bb817ce43d1d20653d7d270f3dde9fb23d421523bd4f385dbd5575413d569a423c4782df3d800ddb3c0845ccbcc530ad3cea22bbbbc4b373"

def inp47() -> String:
  "3c79ab0c3baa79dcbd15090fbc192173bc1fd3093d29b75abd11f95f3d7c01523c53035abc3572bc3bf8783abd31f96abd0b60643d8275a1bd561bd7bceb857f3d24020dbda7de08bc2b64fd3cd081583d896f8dbd0aedcdbdd1297abd821a993d01c15dbd86b6aebc89d0de3b16a7a9bd4599e3bc6eec3fbd48f366bb6081153d28a4843d063c323ccbe6403b623fdd3d371c28bd75a0613c6e403abda2a24bbd85637abd2c3e853d2c7434ba8158dabba6fe13bcb93112bdfc6fa23dc2bcabbc9c8442bd54f5cbbd8a1c15bc816af3bd9b69e93c904c813cfab16fbd3b384d3d4df1e03c5ed038bdad5e7d3c69e3623d5c355f3c5720bdbbbd59dd3de12ec53d13f0543cb556ba3c3889cfbd4a179b3d2dbc64bd8231163d530be23db71c08bd324e183ccfeecd3d6b16b73df23adcbc6ae1543cc97f55bc96af063c5cdb11bd632080bc6389e53d1930aa3d2ede8dbdbb1375bd8370553d530fea3df4333b3c03b732bbf31ba03c36d0f73cbd4a9f3ccf2c34bd9ff7eb3d345ce23cf4ae793cd29d283bd6744c3c8d8cf43db5f6aabd2dab113d044a09bd0a463b3d5bd1093d1a2028bc5edee63daa3847bd34c27b3c7eb474bd6a3ea43d0a11dc3c024c3f3d952c50ba647bfd3dca73183d313335bcb795acbca3971a3c55cdf43e0a72f2"

def inputs() -> List<String>:
  [inp0(), inp1(), inp2(), inp3(), inp4(), inp5(), inp6(), inp7(), inp8(), inp9(), inp10(), inp11(), inp12(), inp13(), inp14(), inp15(), inp16(), inp17(), inp18(), inp19(), inp20(), inp21(), inp22(), inp23(), inp24(), inp25(), inp26(), inp27(), inp28(), inp29(), inp30(), inp31(), inp32(), inp33(), inp34(), inp35(), inp36(), inp37(), inp38(), inp39(), inp40(), inp41(), inp42(), inp43(), inp44(), inp45(), inp46(), inp47()]

# audiobeam_npio2_hw
def npio2_hw() -> List<&2, U32>:
  [1070141184, 1078529792, 1083624192, 1086918400, 1090212608, 1092012800, 1093659904, 1095307008, 1096954112, 1098601216, 1099577856, 1100401408, 1101224960, 1102048512, 1102872064, 1103695616, 1104519168, 1105342720, 1106166272, 1106989824, 1107554816, 1107966464, 1108378368, 1108790016, 1109201920, 1109613568, 1110025472, 1110437120, 1110849024, 1111260672, 1111672576, 1112084224]

# audiobeam_mic_locations[15][3]
def mic_locations() -> List<&2, F32>:
  [1.5, 2.79, 0.0, 1.5, 2.82, 0.0, 1.5, 2.85, 0.0, 1.5, 2.88, 0.0, 1.5, 2.91, 0.0, 1.5, 2.94, 0.0, 1.5, 2.97, 0.0, 1.5, 3.0, 0.0, 1.5, 3.03, 0.0, 1.5, 3.06, 0.0, 1.5, 3.09, 0.0, 1.5, 3.12, 0.0, 1.5, 3.15, 0.0, 1.5, 3.18, 0.0, 1.5, 3.21, 0.0]

# audiobeam_source_location (audiobeam_origin_location is never read)
def source_location() -> List<&2, F32>:
  [1.1677, 2.1677, 1.0]

def setup() -> St:
  St{load.u(npio2_hw(), 0, Array.new(U32, 5n, 0)), load.input(inputs(), 0, Array.new(F32, 13n, 0.0)), load.f(mic_locations(), 0, Array.new(F32, 6n, 0.0)), load.f(source_location(), 0, Array.new(F32, 2n, 0.0)), Array.new(F32, 4n, 0.0), Array.new(F32, 4n, 0.0), B{Array.new(F32, 0n, 0.0), Array.new(U32, 4n, 0), Array.new(U32, 4n, 0), Array.new(F32, 4n, 0.0), Array.new(F32, 4n, 0.0)}, Array.new(F32, 9n, 0.0)}

def report(+r: Nat, +h: U32) -> String:
  "runs " ++ Nat.show(r) ++ " hash " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(120000n, List.length(&1, String, args))
    IO.print(report(r, runs(r, 0, 1.1677, 0, setup())))
