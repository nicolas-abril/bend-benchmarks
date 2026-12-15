# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's g723_enc (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/g723_enc/g723_enc.c): Sun Microsystems' G.723 24 kbit/s
# ADPCM encoder (g72x.c, g723_24.c, g711.c); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports is Sun Microsystems'
# source "provided for unrestricted use" (LICENSES/tacle-g723_enc-Sun, kept
# beside it as tacle/reference/g723_enc/license.txt).
#
# g723_enc: G.723 (24 kbit/s) ADPCM encoding of 256 A-law bytes, RUNS times:
# each byte is expanded to linear PCM and coded into a 3-bit code by the
# adaptive predictor (2 poles, 6 zeros, multiplications in a small floating
# point format, fmult) and the adaptive quantizer (log-domain step size,
# speed control, tone detection), all in C short fixed-point arithmetic; the
# codes are packed into 96 output bytes. Run k encodes TACLeBench's input
# rotated by k bytes (sample i is INPUT[(i + k) mod 256]) from a fresh coder
# state. The C's arrays (the state struct's a, b, pk, dq, sr, the tables,
# INPUT and OUTPUT) are one Array<U32> at fixed offsets; the state's scalars
# a record S, the packer's statics a record P. C shorts and ints are U32s in
# two's complement, every short store sign-extended from 16 bits as in the C.
# Prints the run count and a hash of every run's OUTPUT array (256 entries),
# h = h * 31 + byte. RUNS is 48,000 times the number of command-line words
# (1 with no arguments).

import Base

# C ints and shorts in a U32 (two's complement)
# ---------------------------------------------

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

# (short) x: the low 16 bits, sign-extended
def s16(+x: U32) -> U32:
  (((x .&. 65535) .^. 32768) - 32768 : U32)

def nz(+x: U32) -> Bool:
  U32.is_ne(x, 0)

# The C's arrays, at their offsets in one Array<U32> (1024 slots)
# ---------------------------------------------------------------

def POW2() -> U32:
  0
def QTAB() -> U32:
  16
def DQLN() -> U32:
  20
def WI() -> U32:
  36
def FI() -> U32:
  52
# g723_enc_state's arrays
def A() -> U32:
  68
def B() -> U32:
  70
def PK() -> U32:
  76
def DQ() -> U32:
  78
def SR() -> U32:
  84
def INPUT() -> U32:
  128
def OUTPUT() -> U32:
  384
# TACLeBench's input, kept to rotate it per run
def BASE() -> U32:
  640

# g723_enc_state's scalars: yl, yu, dms, dml, ap, td
type S is Data:
  S{yl: U32, yu: U32, dms: U32, dml: U32, ap: U32, td: U32}

# g723_enc_pack_output's statics: out_buffer, out_bits, i
type P is Data:
  P{buf: U32, bits: U32, i: U32}

# m[to] = m[from]
def move.at(+to: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +v) = r
  Array.set(U32, m, to, v)

def move(+from: U32, +to: U32, m: Array<U32>) -> Array<U32>:
  move.at(to, m[from])

# g723_enc_quan: the first i < size with val < table[i], or 0 (the loop
# runs size times, comparing until it finds one)
# ----------------------------------------------------------------------

@unsafe def quan.loop(c: Nat, +i: U32, +val: U32, +t: U32, +j: U32, k: Bool, m: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (m, j)
    case 1n+n:
      quan.k(n, k, i, val, t, j, m)

@unsafe def quan.k(n: Nat, k: Bool, +i: U32, +val: U32, +t: U32, +j: U32, m: Array<U32>) -> Array<U32> & U32:
  match k:
    case True{}:
      quan.at(n, i, val, t, j, m[t])
    case False{}:
      quan.loop(n, (i + 1 : U32), val, t, j, False{}, m)

@unsafe def quan.at(n: Nat, +i: U32, +val: U32, +t: U32, +j: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  quan.hit(n, I32.is_lt(val, x), i, val, t, j, m)

@unsafe def quan.hit(n: Nat, hit: Bool, +i: U32, +val: U32, +t: U32, +j: U32, m: Array<U32>) -> Array<U32> & U32:
  match hit:
    case True{}:
      quan.loop(n, (i + 1 : U32), val, (t + 1 : U32), i, False{}, m)
    case False{}:
      quan.loop(n, (i + 1 : U32), val, (t + 1 : U32), j, True{}, m)

@unsafe def quan(+val: U32, +t: U32, +size: Nat, m: Array<U32>) -> Array<U32> & U32:
  quan.loop(size, 0, val, t, 0, True{}, m)

# g723_enc_fmult: an (14-bit) times srn (4-bit exponent, 6-bit mantissa)
# ---------------------------------------------------------------------

# (e >= 0) ? x >> e : x << -e
def sh.at(ge: Bool, +x: U32, +e: U32) -> U32:
  match ge:
    case True{}:
      I32.asr(x, U32.to_nat(e))
    case False{}:
      (x << U32.to_nat(neg(e)) : U32)

# (e >= 0) ? ((x << e) & 0x7FFF) : (x >> -e)
def retv.at(ge: Bool, +x: U32, +e: U32) -> U32:
  match ge:
    case True{}:
      ((x << U32.to_nat(e)) .&. 32767 : U32)
    case False{}:
      I32.asr(x, U32.to_nat(neg(e)))

def fmult.fin(+an: U32, +srn: U32, +anmag: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +q) = r
  +anexp = s16((q - 6 : U32))
  +anmant = s16(Bool.pick(U32, U32.is_eq(anmag, 0), 32, sh.at(I32.is_ge(anexp, 0), anmag, anexp)))
  +wanexp = s16((anexp + (I32.asr(srn, 6n) .&. 15) - 13 : U32))
  +wanmant = s16(I32.asr(((anmant * (srn .&. 63)) + 48 : U32), 4n))
  +retval = s16(retv.at(I32.is_ge(wanexp, 0), wanmant, wanexp))
  (m, Bool.pick(U32, I32.is_neg((an .^. srn : U32)), neg(retval), retval))

@unsafe def fmult(+an: U32, +srn: U32, m: Array<U32>) -> Array<U32> & U32:
  +anmag = s16(Bool.pick(U32, I32.is_gt(an, 0), an, (neg(an) .&. 8191 : U32)))
  fmult.fin(an, srn, anmag, quan(anmag, POW2(), 3n, m))

# Predictors
# ----------

# fmult(c[i] >> 2, x[i]) (c, x: b and dq, or a and sr)
@unsafe def cf.x(+cv: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +xv) = r
  fmult(I32.asr(cv, 2n), xv, m)

@unsafe def cf.c(+x: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +cv) = r
  cf.x(cv, m[x])

@unsafe def cf(+c: U32, +x: U32, m: Array<U32>) -> Array<U32> & U32:
  cf.c(x, m[c])

@unsafe def pz.loop(c: Nat, +i: U32, +sezi: U32, m: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (m, sezi)
    case 1n+n:
      pz.acc(n, i, sezi, cf((B() + i : U32), (DQ() + i : U32), m))

@unsafe def pz.acc(n: Nat, +i: U32, +sezi: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +f) = r
  pz.loop(n, (i + 1 : U32), (sezi + f : U32), m)

@unsafe def pz.first(r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +f) = r
  pz.loop(5n, 1, f, m)

# g723_enc_predictor_zero: sum of fmult(b[i] >> 2, dq[i]), i < 6
@unsafe def predictor_zero(m: Array<U32>) -> Array<U32> & U32:
  pz.first(cf(B(), DQ(), m))

@unsafe def pp.b(+f1: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +f0) = r
  (m, (f1 + f0 : U32))

@unsafe def pp.a(r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +f1) = r
  pp.b(f1, cf(A(), SR(), m))

# g723_enc_predictor_pole: fmult(a[1] >> 2, sr[1]) + fmult(a[0] >> 2, sr[0])
@unsafe def predictor_pole(m: Array<U32>) -> Array<U32> & U32:
  pp.a(cf((A() + 1 : U32), (SR() + 1 : U32), m))

# g723_enc_step_size
def ss.dif(+y: U32, +dif: U32, +al: U32) -> U32:
  Bool.pick(U32, I32.is_gt(dif, 0), (y + I32.asr((dif * al : U32), 6n) : U32),
    Bool.pick(U32, I32.is_lt(dif, 0), (y + I32.asr(((dif * al) + 63 : U32), 6n) : U32), y))

def ss.at(big: Bool, +yl: U32, +yu: U32, +ap: U32) -> U32:
  match big:
    case True{}:
      yu
    case False{}:
      +y = I32.asr(yl, 6n)
      ss.dif(y, (yu - y : U32), I32.asr(ap, 2n))

def step_size(s: S) -> U32:
  S{+yl, +yu, _, _, +ap, _} = s
  ss.at(I32.is_ge(ap, 256), yl, yu, ap)

# Quantizer
# ---------

def qz.fin(+d: U32, +size: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +i) = r
  +top = ((size << 1n) + 1 : U32)
  (m, Bool.pick(U32, I32.is_lt(d, 0), (top - i : U32), Bool.pick(U32, U32.is_eq(i, 0), top, i)))

@unsafe def qz.dl(+d: U32, +y: U32, +size: U32, +dqm: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +q) = r
  +exp = s16(q)
  +mant = s16((I32.asr((dqm << 7n : U32), U32.to_nat(exp)) .&. 127 : U32))
  +dl = s16(((exp << 7n) + mant : U32))
  +dln = s16((dl - I32.asr(y, 2n) : U32))
  qz.fin(d, size, quan(dln, QTAB(), U32.to_nat(size), m))

# g723_enc_quantize (table: qtab_723_24)
@unsafe def quantize(+d: U32, +y: U32, +size: U32, m: Array<U32>) -> Array<U32> & U32:
  +dqm = s16(I32.abs(d))
  qz.dl(d, y, size, dqm, quan(I32.asr(dqm, 1n), POW2(), 15n, m))

def rc.at(neg_: Bool, +sign: U32, +dql: U32) -> U32:
  match neg_:
    case True{}:
      Bool.pick(U32, nz(sign), neg(32768), 0)
    case False{}:
      +dex = s16((I32.asr(dql, 7n) .&. 15 : U32))
      +dqt = s16((128 + (dql .&. 127) : U32))
      +dq = s16(I32.asr((dqt << 7n : U32), U32.to_nat((14 - dex : U32))))
      Bool.pick(U32, nz(sign), (dq - 32768 : U32), dq)

# g723_enc_reconstruct
def reconstruct(+sign: U32, +dqln: U32, +y: U32) -> U32:
  +dql = s16((dqln + I32.asr(y, 2n) : U32))
  rc.at(I32.is_lt(dql, 0), sign, dql)

# g723_enc_update
# ---------------

# m[a + i] = 0, i < c
@unsafe def zero(c: Nat, +a: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      zero(n, (a + 1 : U32), Array.set(U32, m, a, 0))

# UPB: b[i] -= b[i] >> (8 or 9); b[i] += 128 or -128 by the signs of dq and
# dq[i], unless dq's magnitude is 0
@unsafe def upb(c: Nat, +i: U32, +code_size: U32, +dq: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      upb.b(n, i, code_size, dq, m[(B() + i : U32)])

@unsafe def upb.b(n: Nat, +i: U32, +code_size: U32, +dq: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +bv) = r
  +b1 = s16((bv - Bool.pick(U32, U32.is_eq(code_size, 5), I32.asr(bv, 9n), I32.asr(bv, 8n)) : U32))
  upb.d(n, i, code_size, dq, b1, m[(DQ() + i : U32)])

@unsafe def upb.d(n: Nat, +i: U32, +code_size: U32, +dq: U32, +b1: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +dqi) = r
  +b2 = Bool.pick(U32, nz((dq .&. 32767 : U32)),
    s16(Bool.pick(U32, I32.is_ge((dq .^. dqi : U32), 0), (b1 + 128 : U32), (b1 - 128 : U32))), b1)
  upb(n, (i + 1 : U32), code_size, dq, Array.set(U32, m, (B() + i : U32), b2))

# LIMC
def limc(+pkx: U32, +a2p: U32) -> U32:
  Bool.pick(U32, nz(pkx),
    Bool.pick(U32, I32.is_le(a2p, neg(12160)), neg(12288),
      Bool.pick(U32, I32.is_ge(a2p, 12416), 12288, s16((a2p - 128 : U32)))),
    Bool.pick(U32, I32.is_le(a2p, neg(12416)), neg(12288),
      Bool.pick(U32, I32.is_ge(a2p, 12160), 12288, s16((a2p + 128 : U32)))))

# UPA2 (a[1]), UPA1 and LIMD (a[0]), then UPB; answers a2p
@unsafe def pred.pk1(+pk0: U32, +pks1: U32, +a2p0: U32, +a0: U32, +code_size: U32, +dq: U32, +dqsez: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +pk1) = r
  +fa1 = s16(Bool.pick(U32, nz(pks1), a0, neg(a0)))
  +a2pa = s16(Bool.pick(U32, I32.is_lt(fa1, neg(8191)), (a2p0 - 256 : U32),
    Bool.pick(U32, I32.is_gt(fa1, 8191), (a2p0 + 255 : U32), (a2p0 + I32.asr(fa1, 5n) : U32))))
  +a2p = Bool.pick(U32, nz(dqsez), limc((pk0 .^. pk1 : U32), a2pa), a2p0)
  m = Array.set(U32, m, (A() + 1 : U32), a2p)
  +a0a = s16((a0 - I32.asr(a0, 8n) : U32))
  +a0b = Bool.pick(U32, nz(dqsez), s16(Bool.pick(U32, nz(pks1), (a0a - 192 : U32), (a0a + 192 : U32))), a0a)
  +a1ul = s16((15360 - a2p : U32))
  +a0c = Bool.pick(U32, I32.is_lt(a0b, neg(a1ul)), s16(neg(a1ul)), Bool.pick(U32, I32.is_gt(a0b, a1ul), a1ul, a0b))
  m = Array.set(U32, m, A(), a0c)
  (upb(6n, 0, code_size, dq, m), a2p)

@unsafe def pred.a0(+pk0: U32, +pks1: U32, +a2p0: U32, +code_size: U32, +dq: U32, +dqsez: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +a0) = r
  pred.pk1(pk0, pks1, a2p0, a0, code_size, dq, dqsez, m[(PK() + 1 : U32)])

@unsafe def pred.a1(+pk0: U32, +pks1: U32, +code_size: U32, +dq: U32, +dqsez: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +a1) = r
  +a2p0 = s16((a1 - I32.asr(a1, 7n) : U32))
  pred.a0(pk0, pks1, a2p0, code_size, dq, dqsez, m[A()])

@unsafe def pred.pk(+pk0: U32, +code_size: U32, +dq: U32, +dqsez: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +pkz) = r
  pred.a1(pk0, s16((pk0 .^. pkz : U32)), code_size, dq, dqsez, m[(A() + 1 : U32)])

# the adaptive predictor coefficients: reset for a modem signal (tr), else
# updated; answers a2p (unused when tr)
@unsafe def pred(tr: Bool, +pk0: U32, +code_size: U32, +dq: U32, +dqsez: U32, m: Array<U32>) -> Array<U32> & U32:
  match tr:
    case True{}:
      (zero(6n, B(), zero(2n, A(), m)), 0)
    case False{}:
      pred.pk(pk0, code_size, dq, dqsez, m[PK()])

# dq[cnt] = dq[cnt - 1], cnt from 5 down to 1
@unsafe def dq.delay(c: Nat, +cnt: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      dq.delay(n, (cnt - 1 : U32), move((DQ() + cnt - 1 : U32), (DQ() + cnt : U32), m))

# (exp << 6) + ((mag << 6) >> exp) - off, into slot at
def float.q(+at: U32, +mag: U32, +off: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +q) = r
  +exp = s16(q)
  Array.set(U32, m, at, s16(((exp << 6n) + I32.asr((mag << 6n : U32), U32.to_nat(exp)) - off : U32)))

# FLOAT A: dq into dq[0]
@unsafe def float.a(zero_: Bool, +mag: U32, +dq: U32, m: Array<U32>) -> Array<U32>:
  match zero_:
    case True{}:
      Array.set(U32, m, DQ(), Bool.pick(U32, I32.is_ge(dq, 0), 32, s16(64544)))
    case False{}:
      float.q(DQ(), mag, Bool.pick(U32, I32.is_ge(dq, 0), 0, 1024), quan(mag, POW2(), 15n, m))

# FLOAT B: sr into sr[0]
@unsafe def float.b.neg(big: Bool, +sr: U32, m: Array<U32>) -> Array<U32>:
  match big:
    case True{}:
      +mag = s16(neg(sr))
      float.q(SR(), mag, 1024, quan(mag, POW2(), 15n, m))
    case False{}:
      Array.set(U32, m, SR(), s16(64544))

@unsafe def float.b.pos(pos: Bool, +sr: U32, m: Array<U32>) -> Array<U32>:
  match pos:
    case True{}:
      float.q(SR(), sr, 0, quan(sr, POW2(), 15n, m))
    case False{}:
      float.b.neg(I32.is_gt(sr, neg(32768)), sr, m)

@unsafe def float.b(zero_: Bool, +sr: U32, m: Array<U32>) -> Array<U32>:
  match zero_:
    case True{}:
      Array.set(U32, m, SR(), 32)
    case False{}:
      float.b.pos(I32.is_gt(sr, 0), sr, m)

# ap += (0x200 - ap) >> 4
def ap.up(+ap: U32) -> U32:
  s16((ap + I32.asr((512 - ap : U32), 4n) : U32))

# after the predictor update: the delays, TONE and the speed control
@unsafe def update.fin(+y: U32, +fi: U32, +mag: U32, +dq: U32, +sr: U32, +pk0: U32, +trn: U32, +yl: U32, +yu: U32, +dms: U32, +dml: U32, +ap: U32, r: Array<U32> & U32) -> Array<U32> & S:
  (m, +a2p) = r
  m = float.a(U32.is_eq(mag, 0), mag, dq, dq.delay(5n, 5, m))
  m = float.b(U32.is_eq(sr, 0), sr, move(SR(), (SR() + 1 : U32), m))
  m = Array.set(U32, move(PK(), (PK() + 1 : U32), m), PK(), pk0)
  +tr = nz(trn)
  +td = Bool.pick(U32, tr, 0, Bool.pick(U32, I32.is_lt(a2p, neg(11776)), 1, 0))
  +dms2 = s16((dms + I32.asr((fi - dms : U32), 5n) : U32))
  +dml2 = s16((dml + I32.asr(((fi << 2n) - dml : U32), 7n) : U32))
  +ap2 = Bool.pick(U32, tr, 256,
    Bool.pick(U32, I32.is_lt(y, 1536), ap.up(ap),
      Bool.pick(U32, U32.is_eq(td, 1), ap.up(ap),
        Bool.pick(U32, I32.is_ge(I32.abs(((dms2 << 2n) - dml2 : U32)), I32.asr(dml2, 3n)), ap.up(ap),
          s16((ap + I32.asr(neg(ap), 4n) : U32))))))
  (m, S{yl, yu, dms2, dml2, ap2, td})

@unsafe def update(+code_size: U32, +y: U32, +wi: U32, +fi: U32, +dq: U32, +sr: U32, +dqsez: U32, s: S, m: Array<U32>) -> Array<U32> & S:
  S{+yl, +yu, +dms, +dml, +ap, +td} = s
  +pk0 = Bool.pick(U32, I32.is_lt(dqsez, 0), 1, 0)
  +mag = s16((dq .&. 32767 : U32))
  +ylint = s16(I32.asr(yl, 15n))
  +ylfrac = s16((I32.asr(yl, 10n) .&. 31 : U32))
  +thr1 = s16(((32 + ylfrac) << U32.to_nat(ylint) : U32))
  +thr2 = Bool.pick(U32, I32.is_gt(ylint, 9), 31744, thr1)
  +dqthr = s16(I32.asr((thr2 + I32.asr(thr2, 1n) : U32), 1n))
  +trn = Bool.pick(U32, U32.is_eq(td, 0), 0, Bool.pick(U32, I32.is_le(mag, dqthr), 0, 1))
  +yu1 = s16((y + I32.asr((wi - y : U32), 5n) : U32))
  +yu2 = Bool.pick(U32, I32.is_lt(yu1, 544), 544, Bool.pick(U32, I32.is_gt(yu1, 5120), 5120, yu1))
  +yl2 = (yl + (yu2 + I32.asr(neg(yl), 6n)) : U32)
  update.fin(y, fi, mag, dq, sr, pk0, trn, yl2, yu2, dms, dml, ap, pred(nz(trn), pk0, code_size, dq, dqsez, m))

# g723_enc_alaw2linear
# --------------------

def alaw.seg(dflt: Bool, +t: U32, +seg: U32) -> U32:
  match dflt:
    case True{}:
      ((t + 264) << U32.to_nat((seg - 1 : U32)) : U32)
    case False{}:
      Bool.pick(U32, U32.is_eq(seg, 0), (t + 8 : U32), (t + 264 : U32))

def alaw2linear(+a_val: U32) -> U32:
  +a = (a_val .^. 85 : U32)
  +seg = ((a .&. 112) >> 4n : U32)
  +t = alaw.seg(U32.is_gt(seg, 1), ((a .&. 15) << 4n : U32), seg)
  Bool.pick(U32, nz((a .&. 128 : U32)), t, neg(t))

# g723_enc_g723_24_encoder (in_coding: A-law)
# -------------------------------------------

type E is Type:
  E{m: Array<U32>, s: S, i: U32}

@unsafe def enc.wf(+i: U32, +y: U32, +wi: U32, +dq: U32, +sr: U32, +dqsez: U32, +s: S, r: Array<U32> & U32) -> E:
  (m, +fi) = r
  enc.fin(i, update(3, y, wi, fi, dq, sr, dqsez, s, m))

@unsafe def enc.fin(+i: U32, r: Array<U32> & S) -> E:
  (m, s) = r
  E{m, s, i}

@unsafe def enc.wi(+i: U32, +y: U32, +dq: U32, +sr: U32, +dqsez: U32, +s: S, r: Array<U32> & U32) -> E:
  (m, +wi) = r
  enc.wf(i, y, wi, dq, sr, dqsez, s, m[(FI() + i : U32)])

@unsafe def enc.dqln(+i: U32, +y: U32, +se: U32, +sez: U32, +s: S, r: Array<U32> & U32) -> E:
  (m, +dqln) = r
  +dq = s16(reconstruct((i .&. 4 : U32), dqln, y))
  +sr = s16(Bool.pick(U32, I32.is_lt(dq, 0), (se - (dq .&. 16383) : U32), (se + dq : U32)))
  +dqsez = s16((sr + sez - se : U32))
  enc.wi(i, y, dq, sr, dqsez, s, m[(WI() + i : U32)])

@unsafe def enc.i(+y: U32, +se: U32, +sez: U32, +s: S, r: Array<U32> & U32) -> E:
  (m, +ii) = r
  +i = s16(ii)
  enc.dqln(i, y, se, sez, s, m[(DQLN() + i : U32)])

@unsafe def enc.sei(+sl: U32, +sezi: U32, +s: S, r: Array<U32> & U32) -> E:
  (m, +p) = r
  +sez = I32.asr(sezi, 1n)
  +se = I32.asr(s16((sezi + p : U32)), 1n)
  +d = s16((sl - se : U32))
  +y = s16(step_size(s))
  enc.i(y, se, sez, s, quantize(d, y, 3, m))

@unsafe def enc.sezi(+sl: U32, +s: S, r: Array<U32> & U32) -> E:
  (m, +z) = r
  +sezi = s16(z)
  enc.sei(sl, sezi, s, predictor_pole(m))

@unsafe def encoder(+sl: U32, +s: S, m: Array<U32>) -> E:
  enc.sezi(I32.asr(alaw2linear((sl .&. 255 : U32)), 2n), s, predictor_zero(m))

# g723_enc_pack_output: answers resid
# -----------------------------------

type PO is Type:
  PO{m: Array<U32>, p: P, resid: Bool}

def pack.at(full: Bool, +buf: U32, +bits: U32, +i: U32, m: Array<U32>) -> PO:
  match full:
    case True{}:
      +bits2 = (bits - 8 : U32)
      PO{Array.set(U32, m, (OUTPUT() + i : U32), (buf .&. 255 : U32)), P{(buf >> 8n : U32), bits2, (i + 1 : U32)}, I32.is_gt(bits2, 0)}
    case False{}:
      PO{m, P{buf, bits, i}, I32.is_gt(bits, 0)}

def pack_output(+code: U32, +nbits: U32, p: P, m: Array<U32>) -> PO:
  P{+buf, +bits, +i} = p
  +buf2 = (buf .|. (code << U32.to_nat(bits)) : U32)
  +bits2 = (bits + nbits : U32)
  pack.at(I32.is_ge(bits2, 8), buf2, bits2, i, m)

# g723_enc_main
# -------------

type St is Type:
  St{m: Array<U32>, s: S, p: P}

# while (resid) resid = pack_output(0, 3)
@unsafe def flush(resid: Bool, p: P, m: Array<U32>) -> St & Bool:
  match resid:
    case True{}:
      flush.at(pack_output(0, 3, p, m))
    case False{}:
      (St{m, S{0, 0, 0, 0, 0, 0}, p}, False{})

@unsafe def flush.at(r: PO) -> St & Bool:
  PO{m, p, resid} = r
  flush(resid, p, m)

@unsafe def main.loop(c: Nat, +j: U32, s: S, p: P, resid: Bool, m: Array<U32>) -> St:
  match c:
    case 0n:
      main.end(s, flush(resid, p, m))
    case 1n+n:
      main.x(n, j, s, p, m[(INPUT() + j : U32)])

@unsafe def main.end(s: S, r: St & Bool) -> St:
  (st, _) = r
  St{m, _, p} = st
  St{m, s, p}

@unsafe def main.x(n: Nat, +j: U32, s: S, p: P, r: Array<U32> & U32) -> St:
  (m, +x) = r
  main.code(n, j, p, encoder(s16(x), s, m))

@unsafe def main.code(n: Nat, +j: U32, p: P, r: E) -> St:
  E{m, s, +code} = r
  main.pack(n, j, s, pack_output((code .&. 255 : U32), 3, p, m))

@unsafe def main.pack(n: Nat, +j: U32, s: S, r: PO) -> St:
  PO{m, p, resid} = r
  main.loop(n, (j + 1 : U32), s, p, resid, m)

# Runs
# ----

# g723_enc_init_state's arrays: a, pk = 0, sr = 32; b = 0, dq = 32
@unsafe def init.two(c: Nat, +i: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      m = Array.set(U32, m, (A() + i : U32), 0)
      m = Array.set(U32, m, (PK() + i : U32), 0)
      init.two(n, (i + 1 : U32), Array.set(U32, m, (SR() + i : U32), 32))

@unsafe def init.six(c: Nat, +i: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      m = Array.set(U32, m, (B() + i : U32), 0)
      init.six(n, (i + 1 : U32), Array.set(U32, m, (DQ() + i : U32), 32))

# INPUT[j] = base[(j + k) mod 256]
@unsafe def input(c: Nat, +j: U32, +k: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      input.at(n, j, k, m[(BASE() + ((j + k) .&. 255) : U32)])

@unsafe def input.at(n: Nat, +j: U32, +k: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  input(n, (j + 1 : U32), k, Array.set(U32, m, (INPUT() + j : U32), x))

# h = h * 31 + OUTPUT[j], j < 256
@unsafe def hash(c: Nat, +j: U32, +h: U32, m: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (m, h)
    case 1n+n:
      hash.at(n, j, h, m[(OUTPUT() + j : U32)])

@unsafe def hash.at(n: Nat, +j: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  hash(n, (j + 1 : U32), (h * 31 + x : U32), m)

def st.m(st: St) -> Array<U32>:
  St{m, _, _} = st
  m

@unsafe def run1(+k: U32, m: Array<U32>) -> Array<U32>:
  m = input(256n, 0, k, init.six(6n, 0, init.two(2n, 0, m)))
  st.m(main.loop(256n, 0, S{34816, 544, 0, 0, 0, 0}, P{0, 0, 0}, False{}, m))

@unsafe def runs(n: Nat, +k: U32, +h: U32, m: Array<U32>) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, hash(256n, 0, h, run1(k, m)))

@unsafe def runs.at(p: Nat, +k: U32, r: Array<U32> & U32) -> U32:
  (m, +h) = r
  runs(p, (k + 1 : U32), h, m)

# Setup: the tables and TACLeBench's input
# ----------------------------------------

def load(xs: List<U32>, +i: U32, m: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      m
    case Con{x, t}:
      load(t, (i + 1 : U32), Array.set(U32, m, i, x))

def setup() -> Array<U32>:
  m = Array.new(U32, 10n, 0)
  m = load([1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 16384], POW2(), m)
  m = load([8, 218, 331], QTAB(), m)
  m = load([neg(2048), 4, 135, 213, 273, 323, 373, 425, 425, 373, 323, 273, 213, 135, 4, neg(2048)], DQLN(), m)
  m = load([neg(12), 18, 41, 64, 112, 198, 355, 1122, 1122, 355, 198, 112, 64, 41, 18, neg(12)], WI(), m)
  m = load([0, 0, 0, 512, 512, 512, 1536, 3584, 3584, 1536, 512, 512, 512, 0, 0, 0], FI(), m)
  load([51, 17, 31, 53, 95, 17, 70, 22, 49, 12, 8, 39, 28, 37, 99, 54,
        77, 65, 77, 78, 83, 15, 63, 31, 35, 92, 52, 40, 61, 79, 94, 87,
        87, 68, 76, 58, 39, 35, 20, 83, 42, 46, 98, 12, 21, 96, 74, 41,
        78, 76, 96, 2, 32, 76, 24, 59, 4, 96, 32, 5, 44, 92, 57, 12,
        57, 25, 50, 23, 48, 41, 88, 43, 36, 38, 4, 16, 52, 70, 9, 40,
        78, 24, 34, 23, 30, 30, 89, 3, 65, 40, 68, 73, 94, 23, 84, 97,
        78, 43, 68, 81, 16, 28, 13, 87, 75, 21, 14, 29, 81, 22, 56, 72,
        19, 99, 25, 43, 76, 86, 90, 98, 39, 43, 12, 46, 24, 99, 65, 61,
        24, 45, 79, 7, 48, 15, 24, 95, 62, 99, 48, 80, 75, 38, 48, 53,
        9, 60, 35, 14, 78, 71, 45, 71, 9, 97, 55, 74, 58, 64, 78, 18,
        30, 28, 69, 29, 57, 42, 30, 44, 57, 49, 61, 42, 13, 25, 3, 98,
        11, 38, 65, 35, 55, 36, 57, 48, 16, 62, 17, 56, 29, 88, 84, 85,
        90, 60, 54, 16, 66, 69, 26, 10, 82, 19, 42, 35, 84, 13, 26, 17,
        48, 38, 50, 50, 35, 53, 12, 52, 61, 74, 56, 34, 80, 59, 26, 67,
        55, 79, 89, 89, 6, 80, 91, 65, 16, 30, 16, 28, 85, 54, 3, 20,
        2, 36, 62, 52, 55, 15, 83, 3, 2, 38, 62, 2, 63, 92, 37, 73], BASE(), m)

@unsafe def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, setup()))

@unsafe def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(48000n, List.length(&1, String, args))))
