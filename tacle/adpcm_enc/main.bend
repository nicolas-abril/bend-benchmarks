# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's adpcm_enc (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/adpcm_enc/adpcm_enc.c): the G.722 ADPCM encoder of the
# SNU-RT Benchmark Suite (Sung-Soo Lim), from P. M. Embree's "C Algorithms for
# Real-Time DSP"; deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified, and
# re-distributed freely, but the SNU-RT Benchmark Suite must be acknowledged"
# (its header, kept in tacle/reference/adpcm_enc/adpcm_enc.c): this is a port
# of a program of the SNU-RT Benchmark Suite for Worst Case Timing Analysis.
#
# adpcm_enc: CCITT G.722 sub-band ADPCM encoding of two pairs of 16 kHz
# samples, RUNS times: each pair goes through the transmit quadrature mirror
# filter (24 taps, 64-bit multiply-accumulates), then the lower and the higher
# sub-band encoders (6-zero and 2-pole adaptive predictors, quantizer, scale
# factor adaptation), giving one 8-bit code. TACLeBench's input is made at
# startup, as adpcm_enc_init makes it, by its own integer cosine (a Taylor
# series in wrapping int arithmetic); run k encodes it plus k, from a reset
# coder. The C's global arrays (tables, delay lines, the QMF taps, the input
# and output) are one Array<U32> at fixed offsets, its pointer arguments
# offsets into it; its scalar globals two Band records (lower, higher). C ints
# are U32s in two's complement. Prints the run count and a hash of every
# run's two codes, h = h * 31 + code. RUNS is 7,000,000 times the number of
# command-line words (1 with no arguments).

import Base

# C ints in a U32 (two's complement)
# ----------------------------------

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

# a >> n (arithmetic)
def I32.asr(+a: U32, +n: Nat) -> U32:
  Bool.pick(U32, I32.is_neg(a), U32.not(U32.shrn(U32.not(a), n)), U32.shrn(a, n))

# a / b (truncating toward zero)
def I32.div(+a: U32, +b: U32) -> U32:
  +q = (I32.abs(a) / I32.abs(b) : U32)
  Bool.pick(U32, Bool.xor(I32.is_neg(a), I32.is_neg(b)), (0 - q : U32), q)

def neg(+a: U32) -> U32:
  (0 - a : U32)

# if (x > hi) x = hi
def lim.hi(+x: U32, +hi: U32) -> U32:
  Bool.pick(U32, I32.is_gt(x, hi), hi, x)

# if (x < lo) x = lo
def lim.lo(+x: U32, +lo: U32) -> U32:
  Bool.pick(U32, I32.is_lt(x, lo), lo, x)

# C long long (64-bit) for the QMF accumulators: two U32 limbs
# ------------------------------------------------------------

type I64 is Data:
  I64{hi: U32, lo: U32}

# (long long) a * b, a and b C ints
def I64.mul(+a: U32, +b: U32) -> I64:
  +a0 = (a .&. 65535 : U32)
  +a1 = (a >> 16n : U32)
  +b0 = (b .&. 65535 : U32)
  +b1 = (b >> 16n : U32)
  +p00 = (a0 * b0 : U32)
  +p01 = (a0 * b1 : U32)
  +p10 = (a1 * b0 : U32)
  +mid = ((p00 >> 16n) + (p01 .&. 65535) + (p10 .&. 65535) : U32)
  +hu = ((a1 * b1) + (p01 >> 16n) + (p10 >> 16n) + (mid >> 16n) : U32)
  +hs = (hu - Bool.pick(U32, I32.is_neg(a), b, 0) - Bool.pick(U32, I32.is_neg(b), a, 0) : U32)
  I64{hs, ((mid << 16n) .|. (p00 .&. 65535) : U32)}

def I64.add(x: I64, y: I64) -> I64:
  I64{+xh, +xl} = x
  I64{+yh, +yl} = y
  +lo = (xl + yl : U32)
  I64{(xh + yh + Bool.to_u32(U32.is_lt(lo, xl)) : U32), lo}

def I64.sub(x: I64, y: I64) -> I64:
  I64{+xh, +xl} = x
  I64{+yh, +yl} = y
  I64{(xh - yh - Bool.to_u32(U32.is_lt(xl, yl)) : U32), (xl - yl : U32)}

# (int) (x >> 15)
def I64.sar15(x: I64) -> U32:
  I64{+h, +l} = x
  ((l >> 15n) .|. (h << 17n) : U32)

# The C's global arrays, at their offsets in one Array<U32> (256 slots)
# ---------------------------------------------------------------------

def H() -> U32:
  0
def TQMF() -> U32:
  24
def DECIS() -> U32:
  48
def POS() -> U32:
  80
def NEG() -> U32:
  112
def QQ4() -> U32:
  144
def WL() -> U32:
  160
def ILB() -> U32:
  176
def QQ2() -> U32:
  208
def WH() -> U32:
  212
def BPL() -> U32:
  216
def DLTX() -> U32:
  222
def BPH() -> U32:
  228
def DHX() -> U32:
  234
def TD() -> U32:
  240
def CMP() -> U32:
  246
# TACLeBench's input (adpcm_enc_init's test data), 6 slots
def BASE() -> U32:
  249

# the scalar globals of one sub-band coder: detl, nbl, al1, al2, plt1, plt2,
# rlt1, rlt2 (lower); deth, nbh, ah1, ah2, ph1, ph2, rh1, rh2 (higher)
type Band is Data:
  Band{det: U32, nb: U32, a1: U32, a2: U32, p1: U32, p2: U32, r1: U32, r2: U32}

type St is Type:
  St{m: Array<U32>, lo: Band, hi: Band}

# what a sub-band encoder hands back: the arrays, its code, its new state
type BR is Type:
  BR{m: Array<U32>, code: U32, b: Band}

# Integer sine (adpcm_enc_sin, built with -fwrapv: ints wrap)
# ----------------------------------------------------------

@unsafe def sin.down(+rad: U32) -> U32:
  sin.down.at(I32.is_gt(rad, 6282), rad)

@unsafe def sin.down.at(c: Bool, +rad: U32) -> U32:
  match c:
    case True{}:
      sin.down((rad - 6282 : U32))
    case False{}:
      rad

@unsafe def sin.up(+rad: U32) -> U32:
  sin.up.at(I32.is_lt(rad, neg(6282)), rad)

@unsafe def sin.up.at(c: Bool, +rad: U32) -> U32:
  match c:
    case True{}:
      sin.up((rad + 6282 : U32))
    case False{}:
      rad

# diff * (-(rad * rad)) / ((2 * inc) * (2 * inc + 1))
def sin.term(+rad: U32, +diff: U32, +inc: U32) -> U32:
  I32.div((diff * (0 - (rad * rad)) : U32), ((2 * inc) * ((2 * inc) + 1) : U32))

@unsafe def sin.loop(+rad: U32, +diff: U32, +app: U32, +inc: U32) -> U32:
  sin.loop.at(I32.is_ge(I32.abs(diff), 1), rad, diff, app, inc)

@unsafe def sin.loop.at(c: Bool, +rad: U32, +diff: U32, +app: U32, +inc: U32) -> U32:
  match c:
    case True{}:
      sin.loop.next(rad, sin.term(rad, diff, inc), app, inc)
    case False{}:
      app

@unsafe def sin.loop.next(+rad: U32, +diff: U32, +app: U32, +inc: U32) -> U32:
  sin.loop(rad, diff, (app + diff : U32), (inc + 1 : U32))

@unsafe def sin(+rad0: U32) -> U32:
  +rad = sin.up(sin.down(rad0))
  +diff = sin.term(rad, rad, 1)
  sin.loop(rad, diff, (rad + diff : U32), 2)

@unsafe def cos(+rad: U32) -> U32:
  sin((1570 - rad : U32))

# Predictor and quantizer pieces
# ------------------------------

def prod.d(+x: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +y) = r
  (m, (x * y : U32))

def prod.b(+d: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  prod.d(x, m[d])

# bpl[b] * dlt[d]
def prod(+b: U32, +d: U32, m: Array<U32>) -> Array<U32> & U32:
  prod.b(d, m[b])

# filtez: bpl[0..5] . dlt[0..5] >> 14 (the sums fit in 32 bits, see README)
@unsafe def filtez.loop(c: Nat, +b: U32, +d: U32, +zl: U32, m: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (m, I32.asr(zl, 14n))
    case 1n+n:
      filtez.acc(n, b, d, zl, prod(b, d, m))

@unsafe def filtez.acc(n: Nat, +b: U32, +d: U32, +zl: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +p) = r
  filtez.loop(n, (b + 1 : U32), (d + 1 : U32), (zl + p : U32), m)

@unsafe def filtez.first(+b: U32, +d: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +p) = r
  filtez.loop(5n, (b + 1 : U32), (d + 1 : U32), p, m)

@unsafe def filtez(+b: U32, +d: U32, m: Array<U32>) -> Array<U32> & U32:
  filtez.first(b, d, prod(b, d, m))

def filtep(+rlt1: U32, +al1: U32, +rlt2: U32, +al2: U32) -> U32:
  +pl = (al1 * (2 * rlt1) : U32)
  I32.asr((pl + (al2 * (2 * rlt2)) : U32), 15n)

# quantl: the first decision level (x detl) at or above |el| (30 if none)
def quantl.end(+mil: U32, +el: U32, m: Array<U32>) -> Array<U32> & U32:
  m[(Bool.pick(U32, I32.is_ge(el, 0), POS(), NEG()) + mil : U32)]

@unsafe def quantl.loop(c: Nat, +mil: U32, +wd: U32, +detl: U32, +el: U32, m: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      quantl.end(mil, el, m)
    case 1n+n:
      quantl.at(n, mil, wd, detl, el, m[(DECIS() + mil : U32)])

@unsafe def quantl.at(n: Nat, +mil: U32, +wd: U32, +detl: U32, +el: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +lv) = r
  quantl.brk(n, I32.is_le(wd, I32.asr((lv * detl : U32), 15n)), mil, wd, detl, el, m)

@unsafe def quantl.brk(n: Nat, stop: Bool, +mil: U32, +wd: U32, +detl: U32, +el: U32, m: Array<U32>) -> Array<U32> & U32:
  match stop:
    case True{}:
      quantl.end(mil, el, m)
    case False{}:
      quantl.loop(n, (mil + 1 : U32), wd, detl, el, m)

@unsafe def quantl(+el: U32, +detl: U32, m: Array<U32>) -> Array<U32> & U32:
  quantl.loop(30n, 0, I32.abs(el), detl, el, m)

def logscl.at(+wd: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +w) = r
  (m, lim.hi(lim.lo((wd + w : U32), 0), 18432))

def logscl(+il: U32, +nbl: U32, m: Array<U32>) -> Array<U32> & U32:
  logscl.at(I32.asr((nbl * 127 : U32), 7n), m[(WL() + (il >> 2n) : U32)])

def logsch.at(+wd: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +w) = r
  (m, lim.hi(lim.lo((wd + w : U32), 0), 22528))

def logsch(+ih: U32, +nbh: U32, m: Array<U32>) -> Array<U32> & U32:
  logsch.at(I32.asr((nbh * 127 : U32), 7n), m[(WH() + ih : U32)])

def scalel.at(+sh: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +w) = r
  (m, (I32.asr(w, U32.to_nat(sh)) << 3n : U32))

def scalel(+nbl: U32, +shift: U32, m: Array<U32>) -> Array<U32> & U32:
  +wd1 = (I32.asr(nbl, 6n) .&. 31 : U32)
  +wd2 = I32.asr(nbl, 11n)
  scalel.at((shift + 1 - wd2 : U32), m[(ILB() + wd1 : U32)])

# upzero: update the zero-section coefficients bli[0..5], then delay dlti
@unsafe def upz.leak(c: Nat, +b: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      upz.leak.at(n, b, m[b])

@unsafe def upz.leak.at(n: Nat, +b: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  upz.leak(n, (b + 1 : U32), Array.set(U32, m, b, I32.asr((255 * x : U32), 8n)))

@unsafe def upz.sum(c: Nat, +dlt: U32, +d: U32, +b: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      upz.sum.d(n, dlt, d, b, m[d])

@unsafe def upz.sum.d(n: Nat, +dlt: U32, +d: U32, +b: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +y) = r
  upz.sum.b(n, dlt, d, b, Bool.pick(U32, I32.is_ge((dlt * y : U32), 0), 128, neg(128)), m[b])

@unsafe def upz.sum.b(n: Nat, +dlt: U32, +d: U32, +b: U32, +wd2: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  +wd3 = I32.asr((255 * x : U32), 8n)
  upz.sum(n, dlt, (d + 1 : U32), (b + 1 : U32), Array.set(U32, m, b, (wd2 + wd3 : U32)))

# m[to] = m[from]
def move.at(+to: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +v) = r
  Array.set(U32, m, to, v)

def move(+from: U32, +to: U32, m: Array<U32>) -> Array<U32>:
  move.at(to, m[from])

@unsafe def upzero.at(zero: Bool, +dlt: U32, +d: U32, +b: U32, m: Array<U32>) -> Array<U32>:
  match zero:
    case True{}:
      upz.leak(6n, b, m)
    case False{}:
      upz.sum(6n, dlt, d, b, m)

# (dlti[2] is not delayed, as in the C)
@unsafe def upzero(+dlt: U32, +d: U32, +b: U32, m: Array<U32>) -> Array<U32>:
  m = upzero.at(U32.is_eq(dlt, 0), dlt, d, b, m)
  m = move((d + 4 : U32), (d + 5 : U32), m)
  m = move((d + 3 : U32), (d + 4 : U32), m)
  m = move((d + 2 : U32), (d + 3 : U32), m)
  m = move(d, (d + 1 : U32), m)
  Array.set(U32, m, d, dlt)

def uppol2(+al1: U32, +al2: U32, +plt: U32, +plt1: U32, +plt2: U32) -> U32:
  +wd2a = (4 * al1 : U32)
  +wd2b = Bool.pick(U32, I32.is_ge((plt * plt1 : U32), 0), neg(wd2a), wd2a)
  +wd2 = I32.asr(wd2b, 7n)
  +wd4 = Bool.pick(U32, I32.is_ge((plt * plt2 : U32), 0), (wd2 + 128 : U32), (wd2 - 128 : U32))
  +apl2 = (wd4 + I32.asr((127 * al2 : U32), 7n) : U32)
  lim.lo(lim.hi(apl2, 12288), neg(12288))

def uppol1(+al1: U32, +apl2: U32, +plt: U32, +plt1: U32) -> U32:
  +wd2 = I32.asr((al1 * 255 : U32), 8n)
  +apl1 = Bool.pick(U32, I32.is_ge((plt * plt1 : U32), 0), (wd2 + 192 : U32), (wd2 - 192 : U32))
  +wd3 = (15360 - apl2 : U32)
  lim.lo(lim.hi(apl1, wd3), neg(wd3))

# The transmit QMF: xa (even taps) and xb (odd taps) over tqmf . h
# ----------------------------------------------------------------

type Q is Data:
  Q{xa: I64, xb: I64}

def tap.h(+x: U32, r: Array<U32> & U32) -> Array<U32> & I64:
  (m, +y) = r
  (m, I64.mul(x, y))

def tap.t(+c: U32, r: Array<U32> & U32) -> Array<U32> & I64:
  (m, +x) = r
  tap.h(x, m[c])

# (long long) tqmf[i] * h[i]
def tap(+i: U32, m: Array<U32>) -> Array<U32> & I64:
  tap.t((H() + i : U32), m[(TQMF() + i : U32)])

def mac.at(+acc: I64, r: Array<U32> & I64) -> Array<U32> & I64:
  (m, +p) = r
  (m, I64.add(acc, p))

def mac(+acc: I64, +i: U32, m: Array<U32>) -> Array<U32> & I64:
  mac.at(acc, tap(i, m))

def qmf.b(+xa: I64, r: Array<U32> & I64) -> Array<U32> & Q:
  (m, +xb) = r
  (m, Q{xa, xb})

def qmf.step.a(+i: U32, +xb: I64, r: Array<U32> & I64) -> Array<U32> & Q:
  (m, +xa) = r
  qmf.b(xa, mac(xb, (i + 1 : U32), m))

# xa += tqmf[i] * h[i]; xb += tqmf[i + 1] * h[i + 1]
def qmf.step(+i: U32, q: Q, m: Array<U32>) -> Array<U32> & Q:
  Q{+xa, +xb} = q
  qmf.step.a(i, xb, mac(xa, i, m))

@unsafe def qmf.loop(c: Nat, +i: U32, q: Q, m: Array<U32>) -> Array<U32> & Q:
  match c:
    case 0n:
      (m, q)
    case 1n+n:
      qmf.loop.at(n, i, qmf.step(i, q, m))

@unsafe def qmf.loop.at(n: Nat, +i: U32, r: Array<U32> & Q) -> Array<U32> & Q:
  (m, q) = r
  qmf.loop(n, (i + 2 : U32), q, m)

def qmf.last(r: Array<U32> & Q) -> Array<U32> & Q:
  (m, q) = r
  qmf.step(22, q, m)

@unsafe def qmf.first.b(+xa: I64, r: Array<U32> & I64) -> Array<U32> & Q:
  (m, +xb) = r
  qmf.last(qmf.loop(10n, 2, Q{xa, xb}, m))

@unsafe def qmf.first.a(r: Array<U32> & I64) -> Array<U32> & Q:
  (m, +xa) = r
  qmf.first.b(xa, tap(1, m))

@unsafe def qmf(m: Array<U32>) -> Array<U32> & Q:
  qmf.first.a(tap(0, m))

# tqmf[d] = tqmf[d - 2], d from 23 down to 2
@unsafe def shift(c: Nat, +d: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      shift.at(n, d, m[(TQMF() + d - 2 : U32)])

@unsafe def shift.at(n: Nat, +d: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +v) = r
  shift(n, (d - 1 : U32), Array.set(U32, m, (TQMF() + d : U32), v))

# The lower sub-band encoder
# --------------------------

@unsafe def lo.fin(+il: U32, +sl: U32, +szl: U32, +dlt: U32, +nbl: U32, +b: Band, r: Array<U32> & U32) -> BR:
  Band{_, _, +al1, +al2, +plt1, +plt2, +rlt1, _} = b
  (m, +detl) = r
  +plt = (dlt + szl : U32)
  m = upzero(dlt, DLTX(), BPL(), m)
  +al2n = uppol2(al1, al2, plt, plt1, plt2)
  +al1n = uppol1(al1, al2n, plt, plt1)
  +rlt = (sl + dlt : U32)
  BR{m, il, Band{detl, nbl, al1n, al2n, plt, plt1, rlt, rlt1}}

@unsafe def lo.nbl(+il: U32, +sl: U32, +szl: U32, +dlt: U32, +b: Band, r: Array<U32> & U32) -> BR:
  (m, +nbl) = r
  lo.fin(il, sl, szl, dlt, nbl, b, scalel(nbl, 8, m))

@unsafe def lo.dlt(+il: U32, +sl: U32, +szl: U32, +b: Band, r: Array<U32> & U32) -> BR:
  Band{+detl, +nbl, _, _, _, _, _, _} = b
  (m, +q) = r
  lo.nbl(il, sl, szl, I32.asr((detl * q : U32), 15n), b, logscl(il, nbl, m))

@unsafe def lo.il(+sl: U32, +szl: U32, +b: Band, r: Array<U32> & U32) -> BR:
  (m, +il) = r
  lo.dlt(il, sl, szl, b, m[(QQ4() + (il >> 2n) : U32)])

@unsafe def lo.szl(+xl: U32, +b: Band, r: Array<U32> & U32) -> BR:
  Band{+detl, _, +al1, +al2, _, _, +rlt1, +rlt2} = b
  (m, +szl) = r
  +sl = (szl + filtep(rlt1, al1, rlt2, al2) : U32)
  lo.il(sl, szl, b, quantl((xl - sl : U32), detl, m))

@unsafe def enc.lo(+xl: U32, +b: Band, m: Array<U32>) -> BR:
  lo.szl(xl, b, filtez(BPL(), DLTX(), m))

# The higher sub-band encoder
# ---------------------------

@unsafe def hi.fin(+ih: U32, +sh: U32, +szh: U32, +dh: U32, +nbh: U32, +b: Band, r: Array<U32> & U32) -> BR:
  Band{_, _, +ah1, +ah2, +ph1, +ph2, +rh1, _} = b
  (m, +deth) = r
  +ph = (dh + szh : U32)
  m = upzero(dh, DHX(), BPH(), m)
  +ah2n = uppol2(ah1, ah2, ph, ph1, ph2)
  +ah1n = uppol1(ah1, ah2n, ph, ph1)
  +yh = (sh + dh : U32)
  BR{m, ih, Band{deth, nbh, ah1n, ah2n, ph, ph1, yh, rh1}}

@unsafe def hi.nbh(+ih: U32, +sh: U32, +szh: U32, +dh: U32, +b: Band, r: Array<U32> & U32) -> BR:
  (m, +nbh) = r
  hi.fin(ih, sh, szh, dh, nbh, b, scalel(nbh, 10, m))

@unsafe def hi.dh(+ih: U32, +sh: U32, +szh: U32, +b: Band, r: Array<U32> & U32) -> BR:
  Band{+deth, +nbh, _, _, _, _, _, _} = b
  (m, +q) = r
  hi.nbh(ih, sh, szh, I32.asr((deth * q : U32), 15n), b, logsch(ih, nbh, m))

# quanth (in line in the C): ih = 3 or 1 by the sign of eh, less one when
# |eh| > decis
@unsafe def hi.szh(+xh: U32, +b: Band, r: Array<U32> & U32) -> BR:
  Band{+deth, _, +ah1, +ah2, _, _, +rh1, +rh2} = b
  (m, +szh) = r
  +sh = (filtep(rh1, ah1, rh2, ah2) + szh : U32)
  +eh = (xh - sh : U32)
  +ih0 = Bool.pick(U32, I32.is_ge(eh, 0), 3, 1)
  +decis = I32.asr((564 * deth : U32), 12n)
  +ih = Bool.pick(U32, I32.is_gt(I32.abs(eh), decis), (ih0 - 1 : U32), ih0)
  hi.dh(ih, sh, szh, b, m[(QQ2() + ih : U32)])

@unsafe def enc.hi(+xh: U32, +b: Band, m: Array<U32>) -> BR:
  hi.szh(xh, b, filtez(BPH(), DHX(), m))

# adpcm_enc_encode
# ----------------

def enc.fin(+il: U32, +lo: Band, r: BR) -> St & U32:
  BR{m, +ih, +hi} = r
  (St{m, lo, hi}, (il .|. (ih << 6n) : U32))

@unsafe def enc.mid(+xh: U32, +hi: Band, r: BR) -> St & U32:
  BR{m, +il, +lo} = r
  enc.fin(il, lo, enc.hi(xh, hi, m))

@unsafe def enc.qmf(+x1: U32, +x2: U32, +lo: Band, +hi: Band, r: Array<U32> & Q) -> St & U32:
  (m, Q{+xa, +xb}) = r
  m = shift(22n, 23, m)
  m = Array.set(U32, m, (TQMF() + 1 : U32), x1)
  m = Array.set(U32, m, TQMF(), x2)
  +xl = I64.sar15(I64.add(xa, xb))
  +xh = I64.sar15(I64.sub(xa, xb))
  enc.mid(xh, hi, enc.lo(xl, lo, m))

@unsafe def encode(+x1: U32, +x2: U32, st: St) -> St & U32:
  St{m, +lo, +hi} = st
  enc.qmf(x1, x2, lo, hi, qmf(m))

# adpcm_enc_main: compressed[i / 2] = encode(test_data[i], test_data[i + 1]),
# i = 0, 2
@unsafe def enc.main(c: Nat, +i: U32, st: St) -> St:
  match c:
    case 0n:
      st
    case 1n+n:
      St{m, +lo, +hi} = st
      enc.main.a(n, i, lo, hi, m[(TD() + i : U32)])

@unsafe def enc.main.a(n: Nat, +i: U32, +lo: Band, +hi: Band, r: Array<U32> & U32) -> St:
  (m, +x1) = r
  enc.main.b(n, i, x1, lo, hi, m[(TD() + i + 1 : U32)])

@unsafe def enc.main.b(n: Nat, +i: U32, +x1: U32, +lo: Band, +hi: Band, r: Array<U32> & U32) -> St:
  (m, +x2) = r
  enc.main.c(n, i, encode(x1, x2, St{m, lo, hi}))

@unsafe def enc.main.c(n: Nat, +i: U32, r: St & U32) -> St:
  (st, +code) = r
  St{m, +lo, +hi} = st
  enc.main(n, (i + 2 : U32), St{Array.set(U32, m, (CMP() + (i >> 1n) : U32), code), lo, hi})

# Reset, input, runs
# ------------------

# m[a + i] = 0, m[b + i] = 0, i < c
@unsafe def zero2(c: Nat, +a: U32, +b: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      zero2(n, (a + 1 : U32), (b + 1 : U32), Array.set(U32, Array.set(U32, m, a, 0), b, 0))

@unsafe def zero(c: Nat, +a: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      zero(n, (a + 1 : U32), Array.set(U32, m, a, 0))

# adpcm_enc_reset (its scalars are the Bands of reset_st)
@unsafe def reset(m: Array<U32>) -> Array<U32>:
  zero(23n, TQMF(), zero2(6n, BPL(), BPH(), zero2(6n, DLTX(), DHX(), m)))

def reset_st(m: Array<U32>) -> St:
  St{m, Band{32, 0, 0, 0, 0, 0, 0, 0}, Band{8, 0, 0, 0, 0, 0, 0, 0}}

# test_data[i] = base[i] + k
@unsafe def data(c: Nat, +i: U32, +k: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      data.at(n, i, k, m[(BASE() + i : U32)])

@unsafe def data.at(n: Nat, +i: U32, +k: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  data(n, (i + 1 : U32), k, Array.set(U32, m, (TD() + i : U32), (x + k : U32)))

# h = h * 31 + compressed[i / 2], i = 0, 2
@unsafe def hash(c: Nat, +i: U32, +h: U32, m: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (m, h)
    case 1n+n:
      hash.at(n, i, h, m[(CMP() + (i >> 1n) : U32)])

@unsafe def hash.at(n: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  hash(n, (i + 2 : U32), (h * 31 + x : U32), m)

def st.m(st: St) -> Array<U32>:
  St{m, _, _} = st
  m

@unsafe def runs(n: Nat, +k: U32, +h: U32, m: Array<U32>) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, hash(2n, 0, h, st.m(enc.main(2n, 0, reset_st(data(6n, 0, k, reset(m)))))))

@unsafe def runs.at(p: Nat, +k: U32, r: Array<U32> & U32) -> U32:
  (m, +h) = r
  runs(p, (k + 1 : U32), h, m)

# Setup: the tables, and TACLeBench's input (adpcm_enc_init)
# -----------------------------------------------------------

def load(xs: List<U32>, +i: U32, m: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      m
    case Con{x, t}:
      load(t, (i + 1 : U32), Array.set(U32, m, i, x))

# test_data[i] = 10 * cos(2000 * PI * i), i < 3 (SIZE); the rest stays 0
@unsafe def init(c: Nat, +i: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      init(n, (i + 1 : U32), Array.set(U32, m, (BASE() + i : U32), (10 * cos((2000 * 3141 * i : U32)) : U32)))

@unsafe def setup() -> Array<U32>:
  m = Array.new(U32, 8n, 0)
  m = load([12, neg(44), neg(44), 212, 48, neg(624), 128, 1448, neg(840), neg(3220), 3804, 15504,
            15504, 3804, neg(3220), neg(840), 1448, 128, neg(624), 48, 212, neg(44), neg(44), 12], H(), m)
  m = load([280, 576, 880, 1200, 1520, 1864, 2208, 2584, 2960, 3376, 3784, 4240, 4696, 5200, 5712,
            6288, 6864, 7520, 8184, 8968, 9752, 10712, 11664, 12896, 14120, 15840, 17560, 20456,
            23352, 32767], DECIS(), m)
  m = load([61, 60, 59, 58, 57, 56, 55, 54, 53, 52, 51, 50, 49, 48, 47, 46, 45, 44, 43, 42, 41, 40,
            39, 38, 37, 36, 35, 34, 33, 32, 32], POS(), m)
  m = load([63, 62, 31, 30, 29, 28, 27, 26, 25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12,
            11, 10, 9, 8, 7, 6, 5, 4, 4], NEG(), m)
  m = load([0, neg(20456), neg(12896), neg(8968), neg(6288), neg(4240), neg(2584), neg(1200),
            20456, 12896, 8968, 6288, 4240, 2584, 1200, 0], QQ4(), m)
  m = load([neg(60), 3042, 1198, 538, 334, 172, 58, neg(30), 3042, 1198, 538, 334, 172, 58,
            neg(30), neg(60)], WL(), m)
  m = load([2048, 2093, 2139, 2186, 2233, 2282, 2332, 2383, 2435, 2489, 2543, 2599, 2656, 2714,
            2774, 2834, 2896, 2960, 3025, 3091, 3158, 3228, 3298, 3371, 3444, 3520, 3597, 3676,
            3756, 3838, 3922, 4008], ILB(), m)
  m = load([neg(7408), neg(1616), 7408, 1616], QQ2(), m)
  m = load([798, neg(214), 798, neg(214)], WH(), m)
  init(3n, 0, m)

@unsafe def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, setup()))

@unsafe def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(7000000n, List.length(&1, String, args))))
