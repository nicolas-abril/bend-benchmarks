# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's fmref (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/fmref/fmref.c and wcclibm.c), the StreamIt FM radio
# reference in C by David Maze (MIT); deviations in tacle/README.md.
# Licence: MIT for this port; fmref is MIT (LICENSES/tacle-fmref-MIT), and its
# math library, ported below, is Sun's fdlibm (float version by Ian Lance
# Taylor, Cygnus Support), which carries this notice:
#   Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
#   Developed at SunPro, a Sun Microsystems, Inc. business.
#   Permission to use, copy, modify, and distribute this
#   software is freely granted, provided that this notice
#   is preserved.
#
# fmref: an FM radio pipeline on F32 samples, RUNS times. A run designs a
# 64-tap low-pass filter (cutoff 108 MHz at 250 MHz sampling, decimation 4)
# and an equalizer of 11 more low-pass filters (55 Hz .. 1760 Hz) whose
# neighbouring outputs, weighted by 10 gains, make 10 bands: each tap is
# sin(w (i - 31.5)) / pi / (i - 31.5) * (0.54 - 0.46 cos(2 pi i / 63)), with
# fmref's own sinf and cosf (fdlibm's, ported below). Then it feeds a ramp
# (run k reads k, k + 1, ..; TACLeBench starts at 0) through the low-pass
# filter (67 times), the demodulator (gain * atanf(x[n] x[n+1]), fdlibm's
# atanf; 66 times) and the equalizer (twice), on fmref's four 200-float
# buffers with their read and write positions. Prints the run count and a
# hash, h = h * 31 + IEEE bits, of the values each run leaves in the
# low-pass, demodulator and equalizer buffers. RUNS is 100,000 times the
# number of command-line words (1 with no arguments).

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

# wcclibm.c: fdlibm's float sin, cos and atan
# -------------------------------------------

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

# large arguments (none here): inf or NaN, and the rest, give x - x
def rem.big(+x: F32, inf: Bool) -> Red:
  match inf:
    case True{}:
      Red{0, (x - x : F32), (x - x : F32)}
    case False{}:
      Red{0, (x - x : F32), (x - x : F32)}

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

# tab is fmref_npio2_hw
def rem(tab: Array<U32>, +x: F32) -> Array<U32> & Red:
  +hx = F32.bits(x)
  rem.a(tab, x, hx, U32.and(hx, 2147483647), U32.is_le(U32.and(hx, 2147483647), 1061752792))

# __sinf's switch (n & 3)
def sinq.q2(+y0: F32, +y1: F32, two: Bool) -> F32:
  match two:
    case True{}:
      F32.neg(ksin(y0, y1, 1))
    case False{}:
      F32.neg(kcos(y0, y1))

def sinq.q1(+y0: F32, +y1: F32, +q: U32, one: Bool) -> F32:
  match one:
    case True{}:
      kcos(y0, y1)
    case False{}:
      sinq.q2(y0, y1, U32.is_eq(q, 2))

def sinq.q0(+y0: F32, +y1: F32, +q: U32, zero: Bool) -> F32:
  match zero:
    case True{}:
      ksin(y0, y1, 1)
    case False{}:
      sinq.q1(y0, y1, q, U32.is_eq(q, 1))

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

def sin.red(got: Array<U32> & Red) -> Array<U32> & F32:
  (tab, red) = got
  Red{+n, +y0, +y1} = red
  (tab, sinq.q0(y0, y1, U32.and(n, 3), U32.is_eq(U32.and(n, 3), 0)))

def cos.red(got: Array<U32> & Red) -> Array<U32> & F32:
  (tab, red) = got
  Red{+n, +y0, +y1} = red
  (tab, cosq.q0(y0, y1, U32.and(n, 3), U32.is_eq(U32.and(n, 3), 0)))

# sin(Inf or NaN) is NaN, else argument reduction
def sin.inf(tab: Array<U32>, +x: F32, inf: Bool) -> Array<U32> & F32:
  match inf:
    case True{}:
      (tab, (x - x : F32))
    case False{}:
      sin.red(rem(tab, x))

def cos.inf(tab: Array<U32>, +x: F32, inf: Bool) -> Array<U32> & F32:
  match inf:
    case True{}:
      (tab, (x - x : F32))
    case False{}:
      cos.red(rem(tab, x))

# |x| ~< pi/4: the kernel alone
def sin.small(tab: Array<U32>, +x: F32, +ix: U32, small: Bool) -> Array<U32> & F32:
  match small:
    case True{}:
      (tab, ksin(x, 0.0, 0))
    case False{}:
      sin.inf(tab, x, U32.is_ge(ix, 2139095040))

def cos.small(tab: Array<U32>, +x: F32, +ix: U32, small: Bool) -> Array<U32> & F32:
  match small:
    case True{}:
      (tab, kcos(x, 0.0))
    case False{}:
      cos.inf(tab, x, U32.is_ge(ix, 2139095040))

# __sinf(x); tab is fmref_npio2_hw
def sinf(tab: Array<U32>, +x: F32) -> Array<U32> & F32:
  +ix = U32.and(F32.bits(x), 2147483647)
  sin.small(tab, x, ix, U32.is_le(ix, 1061752792))

# __cosf(x)
def cosf(tab: Array<U32>, +x: F32) -> Array<U32> & F32:
  +ix = U32.and(F32.bits(x), 2147483647)
  cos.small(tab, x, ix, U32.is_le(ix, 1061752792))

# __atanf(x); hi and lo are fmref_atanhi and fmref_atanlo
type Atr is Type:
  Atr{hi: Array<F32>, lo: Array<F32>, v: F32}

def atan.lo(+x: F32, +hx: U32, +h: F32, +s1: F32, +s2: F32, hi: Array<F32>, got: Array<F32> & F32) -> Atr:
  (lo, +l) = got
  +z = (h - ((x * (s1 + s2) - l) - x) : F32)
  Atr{hi, lo, Bool.pick(F32, I32.is_neg(hx), F32.neg(z), z)}

def atan.hi(+x: F32, +hx: U32, +id: U32, +s1: F32, +s2: F32, lo: Array<F32>, got: Array<F32> & F32) -> Atr:
  (hi, +h) = got
  atan.lo(x, hx, h, s1, s2, hi, Array.get(F32, lo, id))

def atan.fin(hi: Array<F32>, lo: Array<F32>, +x: F32, +hx: U32, +id: U32, +s1: F32, +s2: F32, neg: Bool) -> Atr:
  match neg:
    case True{}:
      Atr{hi, lo, (x - x * (s1 + s2) : F32)}
    case False{}:
      atan.hi(x, hx, id, s1, s2, lo, Array.get(F32, hi, id))

# after the reduction: odd and even polynomials in x^2
def atan.poly(hi: Array<F32>, lo: Array<F32>, +x: F32, +hx: U32, +id: U32) -> Atr:
  +z = (x * x : F32)
  +w = (z * z : F32)
  +s1 = (z * (3.3333334327e-01 + w * (1.4285714924e-01 + w * (9.0908870101e-02 + w * (6.6610731184e-02 + w * (4.9768779427e-02 + w * 1.6285819933e-02))))) : F32)
  +s2 = (w * (F32.neg(2.0000000298e-01) + w * (F32.neg(1.1111110449e-01) + w * (F32.neg(7.6918758452e-02) + w * (F32.neg(5.8335702866e-02) + w * F32.neg(3.6531571299e-02))))) : F32)
  atan.fin(hi, lo, x, hx, id, s1, s2, I32.is_neg(id))

# 1.1875 <= |x|: below 2.4375 id 2, else id 3
def atan.mid2(hi: Array<F32>, lo: Array<F32>, +x: F32, +hx: U32, lt: Bool) -> Atr:
  match lt:
    case True{}:
      atan.poly(hi, lo, ((x - 1.5) / (1.0 + 1.5 * x) : F32), hx, 2)
    case False{}:
      atan.poly(hi, lo, (F32.neg(1.0) / x : F32), hx, 3)

# 7/16 <= |x| < 1.1875: below 11/16 id 0, else id 1
def atan.mid1(hi: Array<F32>, lo: Array<F32>, +x: F32, +hx: U32, lt: Bool) -> Atr:
  match lt:
    case True{}:
      atan.poly(hi, lo, ((2.0 * x - 1.0) / (2.0 + x) : F32), hx, 0)
    case False{}:
      atan.poly(hi, lo, ((x - 1.0) / (x + 1.0) : F32), hx, 1)

def atan.mid(hi: Array<F32>, lo: Array<F32>, +x: F32, +hx: U32, +ix: U32, lt: Bool) -> Atr:
  match lt:
    case True{}:
      atan.mid1(hi, lo, x, hx, U32.is_lt(ix, 1060110336))
    case False{}:
      atan.mid2(hi, lo, x, hx, U32.is_lt(ix, 1075576832))

# |x| < 2^-29: x, raising inexact
def atan.tiny2(hi: Array<F32>, lo: Array<F32>, +x: F32, +hx: U32, ret: Bool) -> Atr:
  match ret:
    case True{}:
      Atr{hi, lo, x}
    case False{}:
      atan.poly(hi, lo, x, hx, 4294967295)

def atan.tiny(hi: Array<F32>, lo: Array<F32>, +x: F32, +hx: U32, tiny: Bool) -> Atr:
  match tiny:
    case True{}:
      atan.tiny2(hi, lo, x, hx, F32.is_gt((1.0e30 + x : F32), 1.0))
    case False{}:
      atan.poly(hi, lo, x, hx, 4294967295)

# |x| < 0.4375: id -1, else the reduction on |x|
def atan.red(hi: Array<F32>, lo: Array<F32>, +x: F32, +hx: U32, +ix: U32, small: Bool) -> Atr:
  match small:
    case True{}:
      atan.tiny(hi, lo, x, hx, U32.is_lt(ix, 822083584))
    case False{}:
      atan.mid(hi, lo, fabsf(x), hx, ix, U32.is_lt(ix, 1066926080))

def atan.inf.lo(+hx: U32, +h: F32, hi: Array<F32>, got: Array<F32> & F32) -> Atr:
  (lo, +l) = got
  Atr{hi, lo, Bool.pick(F32, I32.is_gt(hx, 0), (h + l : F32), (F32.neg(h) - l : F32))}

def atan.inf(+hx: U32, lo: Array<F32>, got: Array<F32> & F32) -> Atr:
  (hi, +h) = got
  atan.inf.lo(hx, h, hi, Array.get(F32, lo, 3))

# |x| >= 2^34: NaN, or +-atan(inf)
def atan.nan(hi: Array<F32>, lo: Array<F32>, +x: F32, +hx: U32, nan: Bool) -> Atr:
  match nan:
    case True{}:
      Atr{hi, lo, (x + x : F32)}
    case False{}:
      atan.inf(hx, lo, Array.get(F32, hi, 3))

def atan.big(hi: Array<F32>, lo: Array<F32>, +x: F32, +hx: U32, +ix: U32, big: Bool) -> Atr:
  match big:
    case True{}:
      atan.nan(hi, lo, x, hx, U32.is_gt(ix, 2139095040))
    case False{}:
      atan.red(hi, lo, x, hx, ix, U32.is_lt(ix, 1054867456))

def atanf(hi: Array<F32>, lo: Array<F32>, +x: F32) -> Atr:
  +hx = F32.bits(x)
  +ix = U32.and(hx, 2147483647)
  atan.big(hi, lo, x, hx, ix, U32.is_ge(ix, 1350565888))

# fmref.c
# -------

# FloatBuffer: 200 floats (IN_BUFFER_LEN) in 256 slots, read and write positions
type FB is Type:
  FB{buff: Array<F32>, rpos: U32, rlen: U32}

# LPFData: 64 taps (NUM_TAPS)
type LPF is Type:
  LPF{coeff: Array<F32>, freq: F32, taps: U32, decimation: U32}

# EqualizerData: lpf[i] and fb[i] as the i-th band of a list, and the gains
type Band is Type:
  Band{lpf: LPF, fb: FB}

type Eq is Type:
  Eq{bands: List<Band>, gain: Array<F32>}

# fmref_fb_compact copies rlen - rpos BYTES from buff + rpos to buff, as
# fmref.c's char loop does (not floats); byte i of the buffer is byte i % 4
# of float i / 4 (little-endian)
def cbyte(+i: U32, +s: F32, +t: F32) -> F32:
  +sh = U32.to_nat(((i % 4) * 8 : U32))
  +b = U32.and(U32.shrn(F32.bits(s), sh), 255)
  F32.of_bits(U32.or(U32.and(F32.bits(t), U32.not(U32.shln(255, sh))), U32.shln(b, sh)))

@unsafe def cbytes(c: Nat, +i: U32, +from: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      cbytes.s(p, i, from, Array.get(F32, a, (from + i / 4 : U32)))

@unsafe def cbytes.s(p: Nat, +i: U32, +from: U32, got: Array<F32> & F32) -> Array<F32>:
  (a, +s) = got
  cbytes.t(p, i, from, s, Array.get(F32, a, (i / 4 : U32)))

@unsafe def cbytes.t(p: Nat, +i: U32, +from: U32, +s: F32, got: Array<F32> & F32) -> Array<F32>:
  (a, +t) = got
  cbytes(p, (i + 1 : U32), from, Array.set(F32, a, (i / 4 : U32), cbyte(i, s, t)))

def compact(fb: FB) -> FB:
  FB{a, +rpos, +rlen} = fb
  FB{cbytes(U32.to_nat((rlen - rpos : U32)), 0, rpos, a), 0, (rlen - rpos : U32)}

# fmref_fb_ensure_writable: compact if fewer than amount slots are free (its
# return value, never used, is dropped)
def ensure.at(fb: FB, full: Bool) -> FB:
  match full:
    case True{}:
      compact(fb)
    case False{}:
      fb

def ensure(fb: FB, +amount: U32) -> FB:
  FB{a, +rpos, +rlen} = fb
  ensure.at(FB{a, rpos, rlen}, I32.is_lt((200 - rlen : U32), amount))

# fbout->buff[fbout->rlen++] = v, after making room
def put.at(+v: F32, fb: FB) -> FB:
  FB{a, +rpos, +rlen} = fb
  FB{Array.set(F32, a, rlen, v), rpos, (rlen + 1 : U32)}

def put(fb: FB, +v: F32) -> FB:
  put.at(v, ensure(fb, 1))

def reset(fb: FB) -> FB:
  FB{a, _, _} = fb
  FB{a, 0, 0}

# fmref_get_floats: compact, then fill the buffer with x, x + 1, ..
def fill(c: Nat, +i: U32, +x: U32, a: Array<F32>) -> Array<F32> & U32:
  match c:
    case 0n:
      (a, x)
    case 1n+p:
      fill(p, (i + 1 : U32), (x + 1 : U32), Array.set(F32, a, i, I32.to_f32(x)))

def get_floats.fin(+rpos: U32, got: Array<F32> & U32) -> FB & U32:
  (a, +x) = got
  (FB{a, rpos, 200}, x)

def get_floats.at(+x: U32, fb: FB) -> FB & U32:
  FB{a, +rpos, +rlen} = fb
  get_floats.fin(rpos, fill(U32.to_nat((200 - rlen : U32)), rlen, x, a))

def get_floats(fb: FB, +x: U32) -> FB & U32:
  get_floats.at(x, compact(fb))

# fmref_init_lpf_data: the taps
def coeff.c(+s: F32, +d: F32, got: Array<U32> & F32) -> Array<U32> & F32:
  (tab, +c) = got
  (tab, (((s / PI()) / d) * (0.54 - 0.46 * c) : F32))

def coeff.s(+i: U32, +m: F32, +d: F32, got: Array<U32> & F32) -> Array<U32> & F32:
  (tab, +s) = got
  coeff.c(s, d, cosf(tab, ((2.0 * PI() * I32.to_f32(i)) / m : F32)))

def coeff(tab: Array<U32>, +i: U32, +w: F32, +m: F32, +d: F32, zero: Bool) -> Array<U32> & F32:
  match zero:
    case True{}:
      (tab, (w / PI() : F32))
    case False{}:
      coeff.s(i, m, d, sinf(tab, (w * d : F32)))

@unsafe def coeffs(c: Nat, +i: U32, +w: F32, +m: F32, tab: Array<U32>, co: Array<F32>) -> Array<U32> & Array<F32>:
  match c:
    case 0n:
      (tab, co)
    case 1n+p:
      coeffs.at(p, i, w, m, co, coeff.d(tab, i, w, m, (I32.to_f32(i) - m / 2.0 : F32)))

def coeff.d(tab: Array<U32>, +i: U32, +w: F32, +m: F32, +d: F32) -> Array<U32> & F32:
  coeff(tab, i, w, m, d, F32.is_eq(d, 0.0))

@unsafe def coeffs.at(p: Nat, +i: U32, +w: F32, +m: F32, co: Array<F32>, got: Array<U32> & F32) -> Array<U32> & Array<F32>:
  (tab, +v) = got
  coeffs(p, (i + 1 : U32), w, m, tab, Array.set(F32, co, i, v))

def init_lpf.fin(+freq: F32, +taps: U32, +dec: U32, got: Array<U32> & Array<F32>) -> Array<U32> & LPF:
  (tab, co) = got
  (tab, LPF{co, freq, taps, dec})

def init_lpf.at(tab: Array<U32>, co: Array<F32>, +freq: F32, +taps: U32, +dec: U32, +w: F32, +m: F32) -> Array<U32> & LPF:
  init_lpf.fin(freq, taps, dec, coeffs(U32.to_nat(taps), 0, w, m, tab, co))

def init_lpf(tab: Array<U32>, d: LPF, +freq: F32, +taps: U32, +dec: U32) -> Array<U32> & LPF:
  LPF{co, _, _, _} = d
  init_lpf.at(tab, co, freq, taps, dec, ((2.0 * PI() * freq) / 250000000.0 : F32), (I32.to_f32(taps) - 1.0 : F32))

# fmref_run_lpf: sum += fbin->buff[fbin->rpos + i] * data->coeff[i]
type Dot is Type:
  Dot{a: Array<F32>, co: Array<F32>, sum: F32}

@unsafe def dot(c: Nat, +i: U32, +at: U32, +sum: F32, a: Array<F32>, co: Array<F32>) -> Dot:
  match c:
    case 0n:
      Dot{a, co, sum}
    case 1n+p:
      dot.x(p, i, at, sum, co, Array.get(F32, a, (at + i : U32)))

@unsafe def dot.x(p: Nat, +i: U32, +at: U32, +sum: F32, co: Array<F32>, got: Array<F32> & F32) -> Dot:
  (a, +x) = got
  dot.k(p, i, at, sum, x, a, Array.get(F32, co, i))

@unsafe def dot.k(p: Nat, +i: U32, +at: U32, +sum: F32, +x: F32, a: Array<F32>, got: Array<F32> & F32) -> Dot:
  (co, +k) = got
  dot(p, (i + 1 : U32), at, (sum + x * k : F32), a, co)

type Lr is Type:
  Lr{fin: FB, fout: FB, lpf: LPF}

def lpf.fin(+rpos: U32, +rlen: U32, +freq: F32, +taps: U32, +dec: U32, fout: FB, d: Dot) -> Lr:
  Dot{a, co, +sum} = d
  Lr{FB{a, (rpos + dec + 1 : U32), rlen}, put(fout, sum), LPF{co, freq, taps, dec}}

def lpf(fin: FB, fout: FB, d: LPF) -> Lr:
  FB{ia, +rpos, +rlen} = fin
  LPF{co, +freq, +taps, +dec} = d
  lpf.fin(rpos, rlen, freq, taps, dec, fout, dot(U32.to_nat(taps), 0, rpos, 0.0, ia, co))

# fmref_run_demod: gain * atan(buff[rpos] * buff[rpos + 1])
type Dm is Type:
  Dm{hi: Array<F32>, lo: Array<F32>, fin: FB, fout: FB}

def demod.fin(+rpos: U32, +rlen: U32, ia: Array<F32>, fout: FB, r: Atr) -> Dm:
  Atr{hi, lo, +t} = r
  +gain = ((27000.0 * 250000000.0) / (10000.0 * PI()) : F32)
  Dm{hi, lo, FB{ia, (rpos + 1 : U32), rlen}, put(fout, (gain * t : F32))}

def demod.b(hi: Array<F32>, lo: Array<F32>, +rpos: U32, +rlen: U32, +a: F32, fout: FB, got: Array<F32> & F32) -> Dm:
  (ia, +b) = got
  demod.fin(rpos, rlen, ia, fout, atanf(hi, lo, (a * b : F32)))

def demod.a(hi: Array<F32>, lo: Array<F32>, +rpos: U32, +rlen: U32, fout: FB, got: Array<F32> & F32) -> Dm:
  (ia, +a) = got
  demod.b(hi, lo, rpos, rlen, a, fout, Array.get(F32, ia, (rpos + 1 : U32)))

def demod(hi: Array<F32>, lo: Array<F32>, fin: FB, fout: FB) -> Dm:
  FB{ia, +rpos, +rlen} = fin
  demod.a(hi, lo, rpos, rlen, fout, Array.get(F32, ia, rpos))

# fmref_init_equalizer
type Ei is Type:
  Ei{tab: Array<U32>, cut: Array<F32>, bands: List<Band>}

def eq.lpfs.cons(l: LPF, f: FB, r: Ei) -> Ei:
  Ei{tab, cut, rest} = r
  Ei{tab, cut, Band{l, f} <> rest}

@unsafe def eq.lpfs.l(rest: List<Band>, +i: U32, cut: Array<F32>, f: FB, got: Array<U32> & LPF) -> Ei:
  (tab, l) = got
  eq.lpfs.cons(l, f, eq.lpfs(rest, (i + 1 : U32), tab, cut))

@unsafe def eq.lpfs.c(rest: List<Band>, +i: U32, tab: Array<U32>, l: LPF, f: FB, got: Array<F32> & F32) -> Ei:
  (cut, +fr) = got
  eq.lpfs.l(rest, i, cut, f, init_lpf(tab, l, fr, 64, 0))

# init_lpf_data(&lpf[i], eq_cutoffs[i], 64, 0) for each band i
@unsafe def eq.lpfs(bs: List<Band>, +i: U32, tab: Array<U32>, cut: Array<F32>) -> Ei:
  match bs:
    case Nil{}:
      Ei{tab, cut, []}
    case Con{b, rest}:
      Band{l, f} = b
      eq.lpfs.c(rest, i, tab, l, f, Array.get(F32, cut, i))

def eq.reset(bs: List<Band>) -> List<Band>:
  match bs:
    case Nil{}:
      []
    case Con{b, rest}:
      Band{l, f} = b
      Band{l, reset(f)} <> eq.reset(rest)

def eq.gain(+val: F32) -> F32:
  Bool.pick(F32, F32.is_gt(val, 0.0), (2.0 - val : F32), (2.0 + val : F32))

def eq.gains(c: Nat, +i: U32, g: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      g
    case 1n+p:
      eq.gains(p, (i + 1 : U32), Array.set(F32, g, i, eq.gain(((I32.to_f32(i) - I32.to_f32(9) / 2.0) / 5.0 : F32))))

def eq.init.fin(gain: Array<F32>, r: Ei) -> Ei & Array<F32>:
  Ei{tab, cut, bands} = r
  (Ei{tab, cut, eq.reset(bands)}, eq.gains(10n, 0, gain))

def eq.init(tab: Array<U32>, cut: Array<F32>, eq: Eq) -> Ei & Array<F32>:
  Eq{bands, gain} = eq
  eq.init.fin(gain, eq.lpfs(bands, 0, tab, cut))

# fmref_run_equalizer: every band's filter from the same read position, then
# sum += (lpf_out[i + 1] - lpf_out[i]) * gain[i]
type Eb is Type:
  Eb{fin: FB, bands: List<Band>, out: Array<F32>}

def eq.bands.cons(l: LPF, f: FB, r: Eb) -> Eb:
  Eb{fin, rest, out} = r
  Eb{fin, Band{l, f} <> rest, out}

# lpf_out[i] = fb[i].buff[fb[i].rpos++]
@unsafe def eq.bands.v(rest: List<Band>, +i: U32, +rpos: U32, fin: FB, l: LPF, +frpos: U32, +frlen: U32, out: Array<F32>, got: Array<F32> & F32) -> Eb:
  (fa, +v) = got
  eq.bands.cons(l, FB{fa, (frpos + 1 : U32), frlen}, eq.bands(rest, (i + 1 : U32), rpos, fin, Array.set(F32, out, i, v)))

@unsafe def eq.bands.f(rest: List<Band>, +i: U32, +rpos: U32, out: Array<F32>, r: Lr) -> Eb:
  Lr{fin, f, l} = r
  FB{fa, +frpos, +frlen} = f
  eq.bands.v(rest, i, rpos, fin, l, frpos, frlen, out, Array.get(F32, fa, frpos))

@unsafe def eq.bands(bs: List<Band>, +i: U32, +rpos: U32, fin: FB, out: Array<F32>) -> Eb:
  match bs:
    case Nil{}:
      Eb{fin, [], out}
    case Con{b, rest}:
      Band{l, f} = b
      FB{ia, _, +rlen} = fin
      eq.bands.f(rest, i, rpos, out, lpf(FB{ia, rpos, rlen}, f, l))

@unsafe def eq.sum(c: Nat, +i: U32, +sum: F32, out: Array<F32>, g: Array<F32>) -> Dot:
  match c:
    case 0n:
      Dot{out, g, sum}
    case 1n+p:
      eq.sum.hi(p, i, sum, g, Array.get(F32, out, (i + 1 : U32)))

@unsafe def eq.sum.hi(p: Nat, +i: U32, +sum: F32, g: Array<F32>, got: Array<F32> & F32) -> Dot:
  (out, +hi) = got
  eq.sum.lo(p, i, sum, hi, g, Array.get(F32, out, i))

@unsafe def eq.sum.lo(p: Nat, +i: U32, +sum: F32, +hi: F32, g: Array<F32>, got: Array<F32> & F32) -> Dot:
  (out, +lo) = got
  eq.sum.g(p, i, sum, hi, lo, out, Array.get(F32, g, i))

@unsafe def eq.sum.g(p: Nat, +i: U32, +sum: F32, +hi: F32, +lo: F32, out: Array<F32>, got: Array<F32> & F32) -> Dot:
  (g, +k) = got
  eq.sum(p, (i + 1 : U32), (sum + (hi - lo) * k : F32), out, g)

type Er is Type:
  Er{fin: FB, fout: FB, eq: Eq}

def eq.run.fin(fin: FB, fout: FB, bands: List<Band>, d: Dot) -> Er:
  Dot{_, gain, +sum} = d
  Er{fin, put(fout, sum), Eq{bands, gain}}

def eq.run.at(fout: FB, gain: Array<F32>, r: Eb) -> Er:
  Eb{fin, bands, out} = r
  eq.run.fin(fin, fout, bands, eq.sum(10n, 0, 0.0, out, gain))

def eq.run(fin: FB, fout: FB, eq: Eq) -> Er:
  FB{ia, +rpos, +rlen} = fin
  Eq{bands, gain} = eq
  eq.run.at(fout, gain, eq.bands(bands, 0, rpos, FB{ia, rpos, rlen}, Array.new(F32, 4n, 0.0)))

# fmref_main
# ----------

# everything fmref.c keeps in globals and locals, plus the libm tables
type St is Type:
  St{tab: Array<U32>, hi: Array<F32>, lo: Array<F32>, cut: Array<F32>, x: U32, fb1: FB, fb2: FB, fb3: FB, fb4: FB, lpf: LPF, eq: Eq}

# if (fb1.rlen - fb1.rpos < NUM_TAPS + 1) fmref_get_floats(&fb1)
def refill.at(fb: FB, +x: U32, low: Bool) -> FB & U32:
  match low:
    case True{}:
      get_floats(fb, x)
    case False{}:
      (fb, x)

def refill(fb: FB, +x: U32) -> FB & U32:
  FB{a, +rpos, +rlen} = fb
  refill.at(FB{a, rpos, rlen}, x, I32.is_lt((rlen - rpos : U32), 65))

# fmref_run_demod(&fb2, &fb3)
def step.dm(tab: Array<U32>, cut: Array<F32>, +x: U32, fb1: FB, fb4: FB, l: LPF, eq: Eq, r: Dm) -> St:
  Dm{hi, lo, fb2, fb3} = r
  St{tab, hi, lo, cut, x, fb1, fb2, fb3, fb4, l, eq}

# fmref_run_lpf(&fb1, &fb2, &lpf_data)
def step.lpf(tab: Array<U32>, hi: Array<F32>, lo: Array<F32>, cut: Array<F32>, +x: U32, fb3: FB, fb4: FB, eq: Eq, r: Lr) -> St:
  Lr{fb1, fb2, l} = r
  step.dm(tab, cut, x, fb1, fb4, l, eq, demod(hi, lo, fb2, fb3))

def step.fill(tab: Array<U32>, hi: Array<F32>, lo: Array<F32>, cut: Array<F32>, fb2: FB, fb3: FB, fb4: FB, l: LPF, eq: Eq, got: FB & U32) -> St:
  (fb1, +x) = got
  step.lpf(tab, hi, lo, cut, x, fb3, fb4, eq, lpf(fb1, fb2, l))

# a step up to the demodulator
def step(st: St) -> St:
  St{tab, hi, lo, cut, +x, fb1, fb2, fb3, fb4, l, eq} = st
  step.fill(tab, hi, lo, cut, fb2, fb3, fb4, l, eq, refill(fb1, x))

# fmref_run_equalizer(&fb3, &fb4, &eq_data)
def step.eq.fin(tab: Array<U32>, hi: Array<F32>, lo: Array<F32>, cut: Array<F32>, +x: U32, fb1: FB, fb2: FB, l: LPF, r: Er) -> St:
  Er{fb3, fb4, eq} = r
  St{tab, hi, lo, cut, x, fb1, fb2, fb3, fb4, l, eq}

def step.eq(st: St) -> St:
  St{tab, hi, lo, cut, +x, fb1, fb2, fb3, fb4, l, eq} = st
  step.eq.fin(tab, hi, lo, cut, x, fb1, fb2, l, eq.run(fb3, fb4, eq))

# the 64 steps up to the demodulator
def warm(c: Nat, st: St) -> St:
  match c:
    case 0n:
      st
    case 1n+p:
      warm(p, step(st))

# the main loop: fmref_numiters = 2 steps through the equalizer
def steps(c: Nat, st: St) -> St:
  match c:
    case 0n:
      st
    case 1n+p:
      steps(p, step.eq(step(st)))

# one fmref_main, the input from k
def run.lpf(tab: Array<U32>, hi: Array<F32>, lo: Array<F32>, cut: Array<F32>, +x: U32, fb3: FB, fb4: FB, eq: Eq, r: Lr) -> St:
  Lr{fb1, fb2, l} = r
  steps(2n, warm(64n, St{tab, hi, lo, cut, x, fb1, fb2, reset(fb3), reset(fb4), l, eq}))

def run.fill(tab: Array<U32>, hi: Array<F32>, lo: Array<F32>, cut: Array<F32>, fb2: FB, fb3: FB, fb4: FB, l: LPF, eq: Eq, got: FB & U32) -> St:
  (fb1, +x) = got
  run.lpf(tab, hi, lo, cut, x, fb3, fb4, eq, lpf(fb1, reset(fb2), l))

def run.eq(+k: U32, hi: Array<F32>, lo: Array<F32>, fb1: FB, fb2: FB, fb3: FB, fb4: FB, l: LPF, got: Ei & Array<F32>) -> St:
  (ei, gain) = got
  Ei{tab, cut, bands} = ei
  run.fill(tab, hi, lo, cut, fb2, fb3, fb4, l, Eq{bands, gain}, get_floats(reset(fb1), k))

def run.l(+k: U32, hi: Array<F32>, lo: Array<F32>, cut: Array<F32>, fb1: FB, fb2: FB, fb3: FB, fb4: FB, eq: Eq, got: Array<U32> & LPF) -> St:
  (tab, l) = got
  run.eq(k, hi, lo, fb1, fb2, fb3, fb4, l, eq.init(tab, cut, eq))

def run(+k: U32, st: St) -> St:
  St{tab, hi, lo, cut, _, fb1, fb2, fb3, fb4, l, eq} = st
  run.l(k, hi, lo, cut, fb1, fb2, fb3, fb4, eq, init_lpf(tab, l, 108000000.0, 64, 4))

# h = h * 31 + bits over buff[0 .. rlen)
@unsafe def hash.go(c: Nat, +i: U32, +h: U32, a: Array<F32>) -> Array<F32> & U32:
  match c:
    case 0n:
      (a, h)
    case 1n+p:
      hash.at(p, i, h, Array.get(F32, a, i))

@unsafe def hash.at(p: Nat, +i: U32, +h: U32, got: Array<F32> & F32) -> Array<F32> & U32:
  (a, +v) = got
  hash.go(p, (i + 1 : U32), (h * 31 + F32.bits(v) : U32), a)

def hash.fin(+rpos: U32, +rlen: U32, got: Array<F32> & U32) -> FB & U32:
  (a, +h) = got
  (FB{a, rpos, rlen}, h)

def hash(+h: U32, fb: FB) -> FB & U32:
  FB{a, +rpos, +rlen} = fb
  hash.fin(rpos, rlen, hash.go(U32.to_nat(rlen), 0, h, a))

def hash.f4(tab: Array<U32>, hi: Array<F32>, lo: Array<F32>, cut: Array<F32>, +x: U32, fb1: FB, fb2: FB, fb3: FB, l: LPF, eq: Eq, got: FB & U32) -> St & U32:
  (fb4, +h) = got
  (St{tab, hi, lo, cut, x, fb1, fb2, fb3, fb4, l, eq}, h)

def hash.f3(tab: Array<U32>, hi: Array<F32>, lo: Array<F32>, cut: Array<F32>, +x: U32, fb1: FB, fb2: FB, fb4: FB, l: LPF, eq: Eq, got: FB & U32) -> St & U32:
  (fb3, +h) = got
  hash.f4(tab, hi, lo, cut, x, fb1, fb2, fb3, l, eq, hash(h, fb4))

def hash.f2(tab: Array<U32>, hi: Array<F32>, lo: Array<F32>, cut: Array<F32>, +x: U32, fb1: FB, fb3: FB, fb4: FB, l: LPF, eq: Eq, got: FB & U32) -> St & U32:
  (fb2, +h) = got
  hash.f3(tab, hi, lo, cut, x, fb1, fb2, fb4, l, eq, hash(h, fb3))

# the run's values in fb2, fb3 and fb4
def hash.st(+h: U32, st: St) -> St & U32:
  St{tab, hi, lo, cut, +x, fb1, fb2, fb3, fb4, l, eq} = st
  hash.f2(tab, hi, lo, cut, x, fb1, fb3, fb4, l, eq, hash(h, fb2))

@unsafe def runs(n: Nat, +k: U32, +h: U32, st: St) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, hash.st(h, run(k, st)))

@unsafe def runs.at(p: Nat, +k: U32, got: St & U32) -> U32:
  (st, +h) = got
  runs(p, (k + 1 : U32), h, st)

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

def buffer() -> FB:
  FB{Array.new(F32, 8n, 0.0), 0, 0}

def filter() -> LPF:
  LPF{Array.new(F32, 6n, 0.0), 0.0, 0, 0}

def bands(c: Nat) -> List<Band>:
  match c:
    case 0n:
      []
    case 1n+p:
      Band{filter(), buffer()} <> bands(p)

# fmref_npio2_hw
def npio2_hw() -> List<&2, U32>:
  [1070141184, 1078529792, 1083624192, 1086918400, 1090212608, 1092012800, 1093659904, 1095307008, 1096954112, 1098601216, 1099577856, 1100401408, 1101224960, 1102048512, 1102872064, 1103695616, 1104519168, 1105342720, 1106166272, 1106989824, 1107554816, 1107966464, 1108378368, 1108790016, 1109201920, 1109613568, 1110025472, 1110437120, 1110849024, 1111260672, 1111672576, 1112084224]

def atanhi() -> List<&2, F32>:
  [4.6364760399e-01, 7.8539812565e-01, 9.8279368877e-01, 1.5707962513e+00]

def atanlo() -> List<&2, F32>:
  [5.0121582440e-09, 3.7748947079e-08, 3.4473217170e-08, 7.5497894159e-08]

# fmref_eq_cutoffs
def cutoffs() -> List<&2, F32>:
  [55.000004, 77.78174, 110.00001, 155.56354, 220.00002, 311.12695, 440.00003, 622.25415, 880.00006, 1244.5078, 1760.0001]

def setup() -> St:
  St{load.u(npio2_hw(), 0, Array.new(U32, 5n, 0)), load.f(atanhi(), 0, Array.new(F32, 2n, 0.0)), load.f(atanlo(), 0, Array.new(F32, 2n, 0.0)), load.f(cutoffs(), 0, Array.new(F32, 4n, 0.0)), 0, buffer(), buffer(), buffer(), buffer(), filter(), Eq{bands(11n), Array.new(F32, 4n, 0.0)}}

def report(+r: Nat, +h: U32) -> String:
  "runs " ++ Nat.show(r) ++ " hash " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(100000n, List.length(&1, String, args))
    IO.print(report(r, runs(r, 0, 0, setup())))
