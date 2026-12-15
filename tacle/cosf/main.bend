# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's cosf (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/cosf/cosf.c, with the part of its wcclibm.c that cosf uses:
# Sun's fdlibm float cosine); deviations in tacle/README.md.
# Licence: MIT for this port. cosf.c is "FREE with no restrictions"; the
# library it ports (tacle/reference/cosf/wcclibm.c) carries this notice:
#   Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
#   Developed at SunPro, a Sun Microsystems, Inc. business.
#   Permission to use, copy, modify, and distribute this
#   software is freely granted, provided that this notice
#   is preserved.
#
# cosf: sums cos(i) for i = 0, 0.1, .. while i < 10 (100 floats, stepped in
# float), with TACLeBench's own single-precision cosine: argument reduction
# by pi/2 in two or three pieces (__ieee754_rem_pio2f, with its 32-entry
# table of multiples of pi/2), then the sine or cosine polynomial
# (__kernel_sinf, __kernel_cosf) by the quadrant, reading and writing float
# bits (F32.bits, F32.of_bits) where the C uses GET/SET_FLOAT_WORD. Run k
# adds d = (k mod 1000) * 0.0001 to every argument. Prints the run count and
# a hash of every run's sum, h = h * 31 + its bits. RUNS is 2,000,000 times the
# number of command-line words (1 with no arguments).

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

# cosf.c
# ------

@unsafe def sum.add(+i: F32, +d: F32, +s: F32, r: Array<U32> & F32) -> Array<U32> & F32:
  (hw, +c) = r
  sum((i + 0.1 : F32), d, (s + c : F32), hw)

@unsafe def sum.at(+i: F32, +d: F32, +s: F32, go: Bool, hw: Array<U32>) -> Array<U32> & F32:
  match go:
    case True{}:
      sum.add(i, d, s, cosf((i + d : F32), hw))
    case False{}:
      (hw, s)

# for ( i = 0.0f; i < 10; i += 0.1f ) cosf_solutions += cosf( i + d )
@unsafe def sum(+i: F32, +d: F32, +s: F32, hw: Array<U32>) -> Array<U32> & F32:
  sum.at(i, d, s, F32.is_lt(i, 10.0), hw)

@unsafe def runs.at(n: Nat, +k: U32, +h: U32, r: Array<U32> & F32) -> U32:
  (hw, +s) = r
  runs(n, (k + 1 : U32), (h * 31 + F32.bits(s) : U32), hw)

# run k: cosf_init, cosf_main with d = (k mod 1000) * 0.0001; h folds the sum
@unsafe def runs(n: Nat, +k: U32, +h: U32, hw: Array<U32>) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, h, sum(0.0, (U32.to_f32((k % 1000 : U32)) * 0.0001 : F32), 0.0, hw))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(2000000n, List.length(&1, String, args))
    hw : Array<U32> = npio2_hw.load(npio2_hw(), 0, Array.new(U32, 5n, 0))
    IO.print("runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, hw)))
