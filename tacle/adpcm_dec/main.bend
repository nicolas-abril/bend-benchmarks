# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's adpcm_dec (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/adpcm_dec/adpcm_dec.c): the G.722 ADPCM decoder of the
# SNU-RT Benchmark Suite (Sung-Soo Lim), from P. M. Embree's "C Algorithms for
# Real-Time DSP"; deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified, and
# re-distributed freely, but the SNU-RT Benchmark Suite must be acknowledged"
# (its header, kept in tacle/reference/adpcm_dec/adpcm_dec.c): this is a port
# of a program of the SNU-RT Benchmark Suite for Worst Case Timing Analysis.
#
# adpcm_dec: CCITT G.722 sub-band ADPCM decoding of two 8-bit codes, RUNS
# times: each code is split into its lower (6-bit) and higher (2-bit)
# sub-band codes, decoded by the two sub-band decoders (6-zero and 2-pole
# adaptive predictors, inverse quantizers, scale factor adaptation), and the
# two sub-band signals go through the receive quadrature mirror filter
# (24 taps) into two output samples. Run k decodes TACLeBench's codes
# compressed[0] + k and compressed[1] + k / 256 (mod 256), from a reset
# coder. The C's global arrays (tables, delay lines, QMF accumulators, input
# and output) are one Array<U32> at fixed offsets, its pointer arguments
# offsets into it; its decoder's scalar globals two Band records (lower,
# higher). C ints (and longs, whose values fit in 32 bits here) are U32s in
# two's complement. Prints the run count and a hash of every run's four
# samples, h = h * 31 + sample. RUNS is 12,000,000 times the number of
# command-line words (1 with no arguments).

import Base

# The C's global arrays, at their offsets in one Array<U32> (256 slots)
# ---------------------------------------------------------------------

def H() -> U32:
  0
def ACCUMC() -> U32:
  24
def ACCUMD() -> U32:
  35
def QQ4() -> U32:
  48
def QQ6() -> U32:
  64
def WL() -> U32:
  128
def ILB() -> U32:
  144
def QQ2() -> U32:
  176
def WH() -> U32:
  180
# delay_dhx and delay_bph: the encoder's, unused here but cleared by reset
def DHX() -> U32:
  184
def BPH() -> U32:
  190
def DEC_BPL() -> U32:
  196
def DEC_DLTX() -> U32:
  202
def DEC_BPH() -> U32:
  208
def DEC_DHX() -> U32:
  214
def CMP() -> U32:
  220
def RES() -> U32:
  224
# TACLeBench's codes (compressed[0..2]), kept to vary them per run
def BASE() -> U32:
  230

# adpcm_dec_il: never set by the decoder, so 0
def IL() -> U32:
  0

# the decoder's scalar globals of one sub-band: dec_detl, dec_nbl, dec_al1,
# dec_al2, dec_plt1, dec_plt2, dec_rlt1, dec_rlt2 (lower); dec_deth,
# dec_nbh, dec_ah1, dec_ah2, dec_ph1, dec_ph2, dec_rh1, dec_rh2 (higher)
type Band is Data:
  Band{det: U32, nb: U32, a1: U32, a2: U32, p1: U32, p2: U32, r1: U32, r2: U32}

type St is Type:
  St{m: Array<U32>, lo: Band, hi: Band}

# what a sub-band decoder hands back: the arrays, its reconstructed signal
# (rl, rh), its new state
type BR is Type:
  BR{m: Array<U32>, out: U32, b: Band}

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

def neg(+a: U32) -> U32:
  (0 - a : U32)

# if (x > hi) x = hi
def lim.hi(+x: U32, +hi: U32) -> U32:
  Bool.pick(U32, I32.is_gt(x, hi), hi, x)

# if (x < lo) x = lo
def lim.lo(+x: U32, +lo: U32) -> U32:
  Bool.pick(U32, I32.is_lt(x, lo), lo, x)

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

# filtez: bpl[0..5] . dlt[0..5] >> 14 (C long: the sums fit in 32 bits, see README)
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

# The lower sub-band decoder
# --------------------------

@unsafe def lo.fin(+rl: U32, +sl: U32, +szl: U32, +dlt: U32, +nbl: U32, +b: Band, r: Array<U32> & U32) -> BR:
  Band{_, _, +al1, +al2, +plt1, +plt2, +rlt1, _} = b
  (m, +detl) = r
  +plt = (dlt + szl : U32)
  m = upzero(dlt, DEC_DLTX(), DEC_BPL(), m)
  +al2n = uppol2(al1, al2, plt, plt1, plt2)
  +al1n = uppol1(al1, al2n, plt, plt1)
  +rlt = (sl + dlt : U32)
  BR{m, rl, Band{detl, nbl, al1n, al2n, plt, plt1, rlt, rlt1}}

@unsafe def lo.nbl(+rl: U32, +sl: U32, +szl: U32, +dlt: U32, +b: Band, r: Array<U32> & U32) -> BR:
  (m, +nbl) = r
  lo.fin(rl, sl, szl, dlt, nbl, b, scalel(nbl, 8, m))

# dl = (dec_detl * qq6_code6_table[il]) >> 15; rl = dl + dec_sl
@unsafe def lo.dl(+ilr: U32, +sl: U32, +szl: U32, +dlt: U32, +b: Band, r: Array<U32> & U32) -> BR:
  Band{+detl, +nbl, _, _, _, _, _, _} = b
  (m, +q6) = r
  +rl = (I32.asr((detl * q6 : U32), 15n) + sl : U32)
  lo.nbl(rl, sl, szl, dlt, b, logscl(ilr, nbl, m))

@unsafe def lo.dlt(+ilr: U32, +sl: U32, +szl: U32, +b: Band, r: Array<U32> & U32) -> BR:
  Band{+detl, _, _, _, _, _, _, _} = b
  (m, +q4) = r
  lo.dl(ilr, sl, szl, I32.asr((detl * q4 : U32), 15n), b, m[(QQ6() + IL() : U32)])

@unsafe def lo.szl(+ilr: U32, +b: Band, r: Array<U32> & U32) -> BR:
  Band{_, _, +al1, +al2, _, _, +rlt1, +rlt2} = b
  (m, +szl) = r
  +sl = (filtep(rlt1, al1, rlt2, al2) + szl : U32)
  lo.dlt(ilr, sl, szl, b, m[(QQ4() + (ilr >> 2n) : U32)])

@unsafe def dec.lo(+ilr: U32, +b: Band, m: Array<U32>) -> BR:
  lo.szl(ilr, b, filtez(DEC_BPL(), DEC_DLTX(), m))

# The higher sub-band decoder
# ---------------------------

@unsafe def hi.fin(+sh: U32, +szh: U32, +dh: U32, +nbh: U32, +b: Band, r: Array<U32> & U32) -> BR:
  Band{_, _, +ah1, +ah2, +ph1, +ph2, +rh1, _} = b
  (m, +deth) = r
  +ph = (dh + szh : U32)
  m = upzero(dh, DEC_DHX(), DEC_BPH(), m)
  +ah2n = uppol2(ah1, ah2, ph, ph1, ph2)
  +ah1n = uppol1(ah1, ah2n, ph, ph1)
  +rh = (sh + dh : U32)
  BR{m, rh, Band{deth, nbh, ah1n, ah2n, ph, ph1, rh, rh1}}

@unsafe def hi.nbh(+sh: U32, +szh: U32, +dh: U32, +b: Band, r: Array<U32> & U32) -> BR:
  (m, +nbh) = r
  hi.fin(sh, szh, dh, nbh, b, scalel(nbh, 10, m))

@unsafe def hi.dh(+ih: U32, +sh: U32, +szh: U32, +b: Band, r: Array<U32> & U32) -> BR:
  Band{+deth, +nbh, _, _, _, _, _, _} = b
  (m, +q) = r
  hi.nbh(sh, szh, I32.asr((deth * q : U32), 15n), b, logsch(ih, nbh, m))

@unsafe def hi.szh(+ih: U32, +b: Band, r: Array<U32> & U32) -> BR:
  Band{_, _, +ah1, +ah2, _, _, +rh1, +rh2} = b
  (m, +szh) = r
  +sh = (filtep(rh1, ah1, rh2, ah2) + szh : U32)
  hi.dh(ih, sh, szh, b, m[(QQ2() + ih : U32)])

@unsafe def dec.hi(+ih: U32, +b: Band, m: Array<U32>) -> BR:
  hi.szh(ih, b, filtez(DEC_BPH(), DEC_DHX(), m))

# The receive QMF: xa1 over xd, accumc and the even taps, xa2 over xs,
# accumd and the odd taps
# --------------------------------------------------------------------

type X2 is Data:
  X2{xa1: U32, xa2: U32}

def rq.step.b(+xa1: U32, +xa2: U32, r: Array<U32> & U32) -> Array<U32> & X2:
  (m, +p) = r
  (m, X2{xa1, (xa2 + p : U32)})

def rq.step.a(+i: U32, +xa1: U32, +xa2: U32, r: Array<U32> & U32) -> Array<U32> & X2:
  (m, +p) = r
  rq.step.b((xa1 + p : U32), xa2, prod((ACCUMD() + i : U32), (H() + (2 * i) + 3 : U32), m))

# xa1 += accumc[i] * h[2 i + 2]; xa2 += accumd[i] * h[2 i + 3]
def rq.step(+i: U32, x: X2, m: Array<U32>) -> Array<U32> & X2:
  X2{+xa1, +xa2} = x
  rq.step.a(i, xa1, xa2, prod((ACCUMC() + i : U32), (H() + (2 * i) + 2 : U32), m))

@unsafe def rq.loop(c: Nat, +i: U32, x: X2, m: Array<U32>) -> Array<U32> & X2:
  match c:
    case 0n:
      (m, x)
    case 1n+n:
      rq.loop.at(n, i, rq.step(i, x, m))

@unsafe def rq.loop.at(n: Nat, +i: U32, r: Array<U32> & X2) -> Array<U32> & X2:
  (m, x) = r
  rq.loop(n, (i + 1 : U32), x, m)

def rq.last(r: Array<U32> & X2) -> Array<U32> & X2:
  (m, x) = r
  rq.step(10, x, m)

@unsafe def rq.first.b(+xa1: U32, +xs: U32, r: Array<U32> & U32) -> Array<U32> & X2:
  (m, +h1) = r
  rq.last(rq.loop(10n, 0, X2{xa1, (xs * h1 : U32)}, m))

@unsafe def rq.first.a(+xd: U32, +xs: U32, r: Array<U32> & U32) -> Array<U32> & X2:
  (m, +h0) = r
  rq.first.b((xd * h0 : U32), xs, m[(H() + 1 : U32)])

@unsafe def rqmf(+xd: U32, +xs: U32, m: Array<U32>) -> Array<U32> & X2:
  rq.first.a(xd, xs, m[H()])

# accumc[d] = accumc[d - 1]; accumd[d] = accumd[d - 1], d from 10 down to 1
@unsafe def rq.shift(c: Nat, +d: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      m = move((ACCUMC() + d - 1 : U32), (ACCUMC() + d : U32), m)
      rq.shift(n, (d - 1 : U32), move((ACCUMD() + d - 1 : U32), (ACCUMD() + d : U32), m))

# adpcm_dec_decode: (xout1, xout2)
# --------------------------------

@unsafe def dec.out(+xd: U32, +xs: U32, +lo: Band, +hi: Band, r: Array<U32> & X2) -> St & X2:
  (m, X2{+xa1, +xa2}) = r
  m = rq.shift(10n, 10, m)
  m = Array.set(U32, m, ACCUMC(), xd)
  m = Array.set(U32, m, ACCUMD(), xs)
  (St{m, lo, hi}, X2{I32.asr(xa1, 14n), I32.asr(xa2, 14n)})

@unsafe def dec.fin(+rl: U32, +lo: Band, r: BR) -> St & X2:
  BR{m, +rh, +hi} = r
  +xd = (rl - rh : U32)
  +xs = (rl + rh : U32)
  dec.out(xd, xs, lo, hi, rqmf(xd, xs, m))

@unsafe def dec.mid(+ih: U32, +hi: Band, r: BR) -> St & X2:
  BR{m, +rl, +lo} = r
  dec.fin(rl, lo, dec.hi(ih, hi, m))

@unsafe def decode(+input: U32, st: St) -> St & X2:
  St{m, +lo, +hi} = st
  dec.mid(I32.asr(input, 6n), hi, dec.lo((input .&. 63 : U32), lo, m))

# adpcm_dec_main: decode(compressed[i / 2]); result[i] = xout1;
# result[i + 1] = xout2; i = 0, 2
@unsafe def dec.main(c: Nat, +i: U32, st: St) -> St:
  match c:
    case 0n:
      st
    case 1n+n:
      St{m, +lo, +hi} = st
      dec.main.a(n, i, lo, hi, m[(CMP() + (i >> 1n) : U32)])

@unsafe def dec.main.a(n: Nat, +i: U32, +lo: Band, +hi: Band, r: Array<U32> & U32) -> St:
  (m, +x) = r
  dec.main.b(n, i, decode(x, St{m, lo, hi}))

@unsafe def dec.main.b(n: Nat, +i: U32, r: St & X2) -> St:
  (st, x) = r
  St{m, +lo, +hi} = st
  X2{+o1, +o2} = x
  m = Array.set(U32, m, (RES() + i : U32), o1)
  dec.main(n, (i + 2 : U32), St{Array.set(U32, m, (RES() + i + 1 : U32), o2), lo, hi})

# Reset, input, runs
# ------------------

# m[a + i] = m[b + i] = m[c + i] = 0, i < n
@unsafe def zero3(n: Nat, +a: U32, +b: U32, +c: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      m = Array.set(U32, m, a, 0)
      m = Array.set(U32, m, b, 0)
      zero3(p, (a + 1 : U32), (b + 1 : U32), (c + 1 : U32), Array.set(U32, m, c, 0))

@unsafe def zero2(n: Nat, +a: U32, +b: U32, m: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      m
    case 1n+p:
      zero2(p, (a + 1 : U32), (b + 1 : U32), Array.set(U32, Array.set(U32, m, a, 0), b, 0))

# adpcm_dec_reset (its decoder scalars are the Bands of reset_st)
@unsafe def reset(m: Array<U32>) -> Array<U32>:
  m = zero3(6n, DHX(), DEC_DLTX(), DEC_DHX(), m)
  m = zero3(6n, BPH(), DEC_BPL(), DEC_BPH(), m)
  zero2(11n, ACCUMC(), ACCUMD(), m)

def reset_st(m: Array<U32>) -> St:
  St{m, Band{32, 0, 0, 0, 0, 0, 0, 0}, Band{8, 0, 0, 0, 0, 0, 0, 0}}

# compressed[1] = (base[1] + k / 256) & 255
def input.b(+k: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +c1) = r
  Array.set(U32, m, (CMP() + 1 : U32), ((c1 + (k >> 8n)) .&. 255 : U32))

# compressed[0] = (base[0] + k) & 255
def input.a(+k: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +c0) = r
  m = Array.set(U32, m, CMP(), ((c0 + k) .&. 255 : U32))
  input.b(k, m[(BASE() + 1 : U32)])

def input(+k: U32, m: Array<U32>) -> Array<U32>:
  input.a(k, m[BASE()])

# h = h * 31 + result[i], i < 4
@unsafe def hash(c: Nat, +i: U32, +h: U32, m: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (m, h)
    case 1n+n:
      hash.at(n, i, h, m[(RES() + i : U32)])

@unsafe def hash.at(n: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  hash(n, (i + 1 : U32), (h * 31 + x : U32), m)

def st.m(st: St) -> Array<U32>:
  St{m, _, _} = st
  m

@unsafe def runs(n: Nat, +k: U32, +h: U32, m: Array<U32>) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, hash(4n, 0, h, st.m(dec.main(2n, 0, reset_st(input(k, reset(m)))))))

@unsafe def runs.at(p: Nat, +k: U32, r: Array<U32> & U32) -> U32:
  (m, +h) = r
  runs(p, (k + 1 : U32), h, m)

# Setup: the tables and TACLeBench's codes
# ----------------------------------------

def load(xs: List<U32>, +i: U32, m: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      m
    case Con{x, t}:
      load(t, (i + 1 : U32), Array.set(U32, m, i, x))

def setup() -> Array<U32>:
  m = Array.new(U32, 8n, 0)
  m = load([12, neg(44), neg(44), 212, 48, neg(624), 128, 1448, neg(840), neg(3220), 3804, 15504,
            15504, 3804, neg(3220), neg(840), 1448, 128, neg(624), 48, 212, neg(44), neg(44), 12], H(), m)
  m = load([0, neg(20456), neg(12896), neg(8968), neg(6288), neg(4240), neg(2584), neg(1200),
            20456, 12896, 8968, 6288, 4240, 2584, 1200, 0], QQ4(), m)
  m = load([neg(136), neg(136), neg(136), neg(136), neg(24808), neg(21904), neg(19008), neg(16704),
            neg(14984), neg(13512), neg(12280), neg(11192), neg(10232), neg(9360), neg(8576), neg(7856),
            neg(7192), neg(6576), neg(6000), neg(5456), neg(4944), neg(4464), neg(4008), neg(3576),
            neg(3168), neg(2776), neg(2400), neg(2032), neg(1688), neg(1360), neg(1040), neg(728),
            24808, 21904, 19008, 16704, 14984, 13512, 12280, 11192,
            10232, 9360, 8576, 7856, 7192, 6576, 6000, 5456,
            4944, 4464, 4008, 3576, 3168, 2776, 2400, 2032,
            1688, 1360, 1040, 728, 432, 136, neg(432), neg(136)], QQ6(), m)
  m = load([neg(60), 3042, 1198, 538, 334, 172, 58, neg(30), 3042, 1198, 538, 334, 172, 58,
            neg(30), neg(60)], WL(), m)
  m = load([2048, 2093, 2139, 2186, 2233, 2282, 2332, 2383, 2435, 2489, 2543, 2599, 2656, 2714,
            2774, 2834, 2896, 2960, 3025, 3091, 3158, 3228, 3298, 3371, 3444, 3520, 3597, 3676,
            3756, 3838, 3922, 4008], ILB(), m)
  m = load([neg(7408), neg(1616), 7408, 1616], QQ2(), m)
  m = load([798, neg(214), 798, neg(214)], WH(), m)
  load([0, 253, 32], BASE(), m)

@unsafe def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, setup()))

@unsafe def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(12000000n, List.length(&1, String, args))))
