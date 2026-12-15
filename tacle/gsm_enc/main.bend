# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's gsm_enc (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/gsm_enc/gsm_enc.c, private.h and data.h), the GSM 06.10
# full-rate speech encoder of Jutta Degener and Carsten Bormann (TU Berlin,
# 1992-1994); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports is Copyright 1992, 1993,
# 1994 by Jutta Degener and Carsten Bormann, Technische Universitaet Berlin,
# used under their conditions (LICENSES/tacle-gsm_enc-TUB): any use is
# permitted provided that their notice is not removed, and neither the
# authors nor TU Berlin are deemed to have made any representations as to the
# suitability of this software for any purpose nor are held responsible for
# any defects of it. THERE IS ABSOLUTELY NO WARRANTY FOR THIS SOFTWARE.
#
# gsm_enc: RPE-LTP encoding of TACLeBench's 20 frames of 160 16-bit speech
# samples into 20 frames of 33 bytes, RUNS times, each run from a fresh
# encoder state; run k starts at frame k % 20 (frame i of run k is input
# frame (i + k) % 20). Per frame: preprocessing (offset compensation and
# preemphasis), LPC analysis (autocorrelation, Schur recursion, log area
# ratios), the short-term analysis filter (as TACLeBench has it: each part
# filters its first sample k_n times), and four sub-frames of long-term
# prediction (a cross-correlation over 81 lags) and RPE encoding (weighting
# filter, grid selection, APCM quantization); then the parameters are packed
# into the frame's bytes. All in 16- and 32-bit signed fixed point with
# saturation. The C's arrays are Array<U32>s holding the shorts sign-extended
# and the longs as 32 bits, in two's complement. Prints the run count and an
# FNV-1a hash of every run's 660 output bytes. RUNS is 6,400 times the
# number of command-line words (1 with no arguments).

import Base

# C int helpers (two's complement in a U32)
# -----------------------------------------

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

# a >> n as C ints (arithmetic)
def I32.asr(+a: U32, +n: Nat) -> U32:
  Bool.pick(U32, I32.is_neg(a), U32.not(U32.shrn(U32.not(a), n)), U32.shrn(a, n))

# a >> n, a << n for an int n in 0 .. 31
def asrv(+a: U32, +n: U32) -> U32:
  I32.asr(a, U32.to_nat(n))

def shlv(+a: U32, +n: U32) -> U32:
  U32.shln(a, U32.to_nat(n))

# GSM arithmetic (private.h and gsm_enc.c's macros); a word (short) is kept
# sign-extended, a longword as its 32 bits
# -------------------------------------------------------------------------

def MIN_WORD() -> U32:
  4294934528

# (word) x: its low 16 bits, sign-extended
def word(+x: U32) -> U32:
  (((x .&. 65535) .^. 32768) - 32768 : U32)

def saturate(+x: U32) -> U32:
  Bool.pick(U32, I32.is_lt(x, MIN_WORD()), MIN_WORD(), Bool.pick(U32, I32.is_gt(x, 32767), 32767, x))

def GSM_ADD(+a: U32, +b: U32) -> U32:
  +l = (a + b : U32)
  Bool.pick(U32, U32.is_gt((l - MIN_WORD() : U32), 65535), Bool.pick(U32, I32.is_gt(l, 0), 32767, MIN_WORD()), l)

def GSM_SUB(+a: U32, +b: U32) -> U32:
  +l = (a - b : U32)
  Bool.pick(U32, I32.is_ge(l, 32767), 32767, Bool.pick(U32, I32.is_le(l, MIN_WORD()), MIN_WORD(), l))

def GSM_MULT_R(+a: U32, +b: U32) -> U32:
  I32.asr((a * b + 16384 : U32), 15n)

def GSM_MULT(+a: U32, +b: U32) -> U32:
  I32.asr((a * b : U32), 15n)

def GSM_ABS(+a: U32) -> U32:
  Bool.pick(U32, I32.is_neg(a), Bool.pick(U32, U32.is_eq(a, MIN_WORD()), 32767, (0 - a : U32)), a)

def GSM_L_ADD.at(neg: Bool, +a: U32, +b: U32) -> U32:
  match neg:
    case True{}:
      +u = ((0 - (a + 1)) + (0 - (b + 1)) : U32)
      Bool.pick(U32, I32.is_ge(b, 0), (a + b : U32), Bool.pick(U32, U32.is_ge(u, 2147483647), 2147483648, (0 - u - 2 : U32)))
    case False{}:
      +u = (a + b : U32)
      Bool.pick(U32, I32.is_le(b, 0), u, Bool.pick(U32, U32.is_ge(u, 2147483647), 2147483647, u))

def GSM_L_ADD(+a: U32, +b: U32) -> U32:
  GSM_L_ADD.at(I32.is_neg(a), a, b)

# gsm_enc_sub
def gsm_sub(+a: U32, +b: U32) -> U32:
  saturate((a - b : U32))

# gsm_enc_asr( a, n )
def gsm_asr.neg(neg: Bool, +a: U32, +n: U32) -> U32:
  match neg:
    case True{}:
      word(shlv(a, (0 - n : U32)))
    case False{}:
      asrv(a, n)

def gsm_asr.lo(lo: Bool, +a: U32, +n: U32) -> U32:
  match lo:
    case True{}:
      0
    case False{}:
      gsm_asr.neg(I32.is_neg(n), a, n)

def gsm_asr.hi(hi: Bool, +a: U32, +n: U32) -> U32:
  match hi:
    case True{}:
      (0 - Bool.to_u32(I32.is_neg(a)) : U32)
    case False{}:
      gsm_asr.lo(I32.is_le(n, (0 - 16 : U32)), a, n)

def gsm_asr(+a: U32, +n: U32) -> U32:
  gsm_asr.hi(I32.is_ge(n, 16), a, n)

# gsm_enc_asl( a, n )
def gsm_asl.neg(neg: Bool, +a: U32, +n: U32) -> U32:
  match neg:
    case True{}:
      gsm_asr(a, (0 - n : U32))
    case False{}:
      word(shlv(a, n))

def gsm_asl.lo(lo: Bool, +a: U32, +n: U32) -> U32:
  match lo:
    case True{}:
      (0 - Bool.to_u32(I32.is_neg(a)) : U32)
    case False{}:
      gsm_asl.neg(I32.is_neg(n), a, n)

def gsm_asl.hi(hi: Bool, +a: U32, +n: U32) -> U32:
  match hi:
    case True{}:
      0
    case False{}:
      gsm_asl.lo(I32.is_le(n, (0 - 16 : U32)), a, n)

def gsm_asl(+a: U32, +n: U32) -> U32:
  gsm_asl.hi(I32.is_ge(n, 16), a, n)

# gsm_enc_div( num, denum ): 15 steps of restoring division
def div.loop(c: Nat, +L_num: U32, +L_denum: U32, +d: U32) -> U32:
  match c:
    case 0n:
      d
    case 1n+q:
      +d2 = (d << 1n : U32)
      +n2 = (L_num << 1n : U32)
      +ge = I32.is_ge(n2, L_denum)
      div.loop(q, Bool.pick(U32, ge, (n2 - L_denum : U32), n2), L_denum, Bool.pick(U32, ge, (d2 + 1 : U32), d2))

def div.at(z: Bool, +num: U32, +denum: U32) -> U32:
  match z:
    case True{}:
      0
    case False{}:
      div.loop(15n, num, denum, 0)

def gsm_div(+num: U32, +denum: U32) -> U32:
  div.at(U32.is_eq(num, 0), num, denum)

# Arrays
# ------

# an array with a value (an accumulator, or a value read)
type EA is Type:
  EA{a: Array<U32>, v: U32}

type A2 is Type:
  A2{a: Array<U32>, b: Array<U32>}

type P2 is Type:
  P2{a: Array<U32>, x: U32, y: U32}

def get2.y(+x: U32, r: Array<U32> & U32) -> P2:
  (a, +y) = r
  P2{a, x, y}

def get2.x(+j: U32, r: Array<U32> & U32) -> P2:
  (a, +x) = r
  get2.y(x, a[j])

# a[i], a[j]
def get2(a: Array<U32>, +i: U32, +j: U32) -> P2:
  get2.x(j, a[i])

# v + a[i] * h
def tap.at(+v: U32, +h: U32, r: Array<U32> & U32) -> EA:
  (a, +x) = r
  EA{a, (v + x * h : U32)}

def tap(+i: U32, +h: U32, s: EA) -> EA:
  EA{a, +v} = s
  tap.at(v, h, a[i])

# a[i] = 0 for c slots from i
def zeros(c: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+q:
      zeros(q, (i + 1 : U32), Array.set(U32, a, i, 0))

# a[i] = f(a[i], p) for c slots from i
def amap(~f: @+x:U32 -> @+p:U32 -> U32, c: Nat, +i: U32, +p: U32, r: Array<U32> & U32) -> Array<U32>:
  match c:
    case 0n:
      (a, +x) = r
      Array.set(U32, a, i, f(x, p))
    case 1n+q:
      (a, +x) = r
      amap(~f, q, (i + 1 : U32), p, Array.get(U32, Array.set(U32, a, i, f(x, p)), (i + 1 : U32)))

# the largest GSM_ABS( a[ i ] ) of c values from i and m (signed)
@unsafe def maxabs(c: Nat, +i: U32, +m: U32, a: Array<U32>) -> EA:
  match c:
    case 0n:
      EA{a, m}
    case 1n+q:
      maxabs.at(q, i, m, a[i])

@unsafe def maxabs.at(c: Nat, +i: U32, +m: U32, r: Array<U32> & U32) -> EA:
  (a, +x) = r
  +t = GSM_ABS(x)
  maxabs(c, (i + 1 : U32), Bool.pick(U32, I32.is_gt(t, m), t, m), a)

# gsm_enc_norm( a ): the left shifts that normalize a, by the table
# gsm_enc_bitoff (bo)
# -----------------------------------------------------------------

def norm.at(+o: U32, r: Array<U32> & U32) -> EA:
  (bo, +x) = r
  EA{bo, (x + o : U32)}

def norm.pos(bo: Array<U32>, +a: U32) -> EA:
  +hi = U32.is_ne((a .&. 4294901760 : U32), 0)
  +b3 = U32.is_ne((a .&. 4278190080 : U32), 0)
  +b1 = U32.is_ne((a .&. 65280 : U32), 0)
  +o = Bool.pick(U32, hi, Bool.pick(U32, b3, 4294967295, 7), Bool.pick(U32, b1, 15, 23))
  +x = Bool.pick(U32, hi, Bool.pick(U32, b3, (a >> 24n : U32), (a >> 16n : U32)), Bool.pick(U32, b1, (a >> 8n : U32), a))
  norm.at(o, bo[(x .&. 255 : U32)])

def norm.min(m: Bool, bo: Array<U32>, +a: U32) -> EA:
  match m:
    case True{}:
      EA{bo, 0}
    case False{}:
      norm.pos(bo, U32.not(a))

def norm.neg(neg: Bool, bo: Array<U32>, +a: U32) -> EA:
  match neg:
    case True{}:
      norm.min(I32.is_le(a, 3221225472), bo, a)
    case False{}:
      norm.pos(bo, a)

def norm(bo: Array<U32>, +a: U32) -> EA:
  norm.neg(I32.is_neg(a), bo, a)

# 4.2.0 .. 4.2.3 Preprocessing (gsm_enc_Gsm_Preprocess)
# -----------------------------------------------------

# the frame's samples, so, and the state's z1, L_z2, mp after it
type Pre is Type:
  Pre{pcm: Array<U32>, so: Array<U32>, z1: U32, l_z2: U32, mp: U32}

# c samples: s = pcm[ i .. ], so[ n .. ]
@unsafe def pre(c: Nat, +i: U32, +n: U32, +z1: U32, +l_z2: U32, +mp: U32, pcm: Array<U32>, so: Array<U32>) -> Pre:
  match c:
    case 0n:
      Pre{pcm, so, z1, l_z2, mp}
    case 1n+q:
      pre.at(q, i, n, z1, l_z2, mp, so, pcm[i])

@unsafe def pre.at(c: Nat, +i: U32, +n: U32, +z1: U32, +l_z2: U32, +mp: U32, so: Array<U32>, r: Array<U32> & U32) -> Pre:
  (pcm, +s) = r
  # 4.2.1 downscaling; 4.2.2 offset compensation
  +SO = (I32.asr(s, 3n) << 2n : U32)
  +s1 = (SO - z1 : U32)
  +L_s2 = (s1 << 15n : U32)
  +msp = word(I32.asr(l_z2, 15n))
  +lsp = word((l_z2 - (msp << 15n) : U32))
  +L_s2 = (L_s2 + GSM_MULT_R(lsp, 32735) : U32)
  +L_temp = (msp * 32735 : U32)
  +l_z2 = GSM_L_ADD(L_temp, L_s2)
  +L_temp = GSM_L_ADD(l_z2, 16384)
  # 4.2.3 preemphasis
  +msp = GSM_MULT_R(mp, (0 - 28180 : U32))
  +mp = word(I32.asr(L_temp, 15n))
  pre(c, (i + 1 : U32), (n + 1 : U32), SO, l_z2, mp, pcm, Array.set(U32, so, n, GSM_ADD(mp, msp)))

# 4.2.4 Autocorrelation (gsm_enc_Autocorrelation)
# -----------------------------------------------

type AC is Type:
  AC{so: Array<U32>, bo: Array<U32>, lacf: Array<U32>}

type SL is Type:
  SL{so: Array<U32>, lacf: Array<U32>}

# STEP( k ): L_ACF[ k ] += sl * s[ i - k ], for c values of k from k
@unsafe def acf.k(c: Nat, +i: U32, +k: U32, +sl: U32, so: Array<U32>, lacf: Array<U32>) -> SL:
  match c:
    case 0n:
      SL{so, lacf}
    case 1n+q:
      acf.k.s(q, i, k, sl, lacf, so[(i - k : U32)])

@unsafe def acf.k.s(c: Nat, +i: U32, +k: U32, +sl: U32, lacf: Array<U32>, r: Array<U32> & U32) -> SL:
  (so, +x) = r
  acf.k.l(c, i, k, sl, (sl * x : U32), so, lacf[k])

@unsafe def acf.k.l(c: Nat, +i: U32, +k: U32, +sl: U32, +p: U32, so: Array<U32>, r: Array<U32> & U32) -> SL:
  (lacf, +y) = r
  acf.k(c, i, (k + 1 : U32), sl, so, Array.set(U32, lacf, k, (y + p : U32)))

# sl = s[ i ], then STEP( 0 ) .. STEP( min( i, 8 ) ) (the C unrolls i = 0 .. 7)
@unsafe def acf.i(c: Nat, +i: U32, s: SL) -> SL:
  match c:
    case 0n:
      s
    case 1n+q:
      SL{so, lacf} = s
      acf.i.sl(q, i, lacf, so[i])

@unsafe def acf.i.sl(c: Nat, +i: U32, lacf: Array<U32>, r: Array<U32> & U32) -> SL:
  (so, +sl) = r
  acf.i(c, (i + 1 : U32), acf.k(U32.to_nat(Bool.pick(U32, U32.is_lt(i, 8), (i + 1 : U32), 9)), i, 0, sl, so, lacf))

def scale1(+x: U32, +f: U32) -> U32:
  GSM_MULT_R(x, f)

def rescale1(+x: U32, +n: U32) -> U32:
  word(shlv(x, n))

def dbl1(+x: U32, +n: U32) -> U32:
  (x << 1n : U32)

# rescaling of s[ 0..159 ], if scalauto > 0
def autoc.up(pos: Bool, +sa: U32, bo: Array<U32>, s: SL) -> AC:
  match pos:
    case True{}:
      SL{so, lacf} = s
      AC{amap(~rescale1, 159n, 0, sa, so[0]), bo, amap(~dbl1, 8n, 0, 0, lacf[0])}
    case False{}:
      SL{so, lacf} = s
      AC{so, bo, amap(~dbl1, 8n, 0, 0, lacf[0])}

# the L_ACF[ k ] sums, then L_ACF[ k ] <<= 1
def autoc.acf(+sa: U32, so: Array<U32>, bo: Array<U32>, lacf: Array<U32>) -> AC:
  autoc.up(I32.is_gt(sa, 0), sa, bo, acf.i(160n, 0, SL{so, lacf}))

# scaling of s[ 0..159 ] if scalauto > 0: the C's switch over scalauto = 1 .. 4
# runs the loop with 16384 >> ( scalauto - 1 )
def autoc.down(pos: Bool, +sa: U32, so: Array<U32>, bo: Array<U32>, lacf: Array<U32>) -> AC:
  match pos:
    case True{}:
      autoc.acf(sa, amap(~scale1, 159n, 0, asrv(16384, (sa - 1 : U32)), so[0]), bo, lacf)
    case False{}:
      autoc.acf(sa, so, bo, lacf)

def autoc.scal(+sa: U32, so: Array<U32>, bo: Array<U32>, lacf: Array<U32>) -> AC:
  autoc.down(I32.is_gt(sa, 0), sa, so, bo, lacf)

def autoc.norm(so: Array<U32>, lacf: Array<U32>, r: EA) -> AC:
  EA{bo, +n} = r
  autoc.scal((4 - n : U32), so, bo, lacf)

def autoc.zero(z: Bool, +smax: U32, so: Array<U32>, bo: Array<U32>, lacf: Array<U32>) -> AC:
  match z:
    case True{}:
      autoc.scal(0, so, bo, lacf)
    case False{}:
      autoc.norm(so, lacf, norm(bo, (smax << 16n : U32)))

def autoc.max(bo: Array<U32>, lacf: Array<U32>, r: EA) -> AC:
  EA{so, +smax} = r
  autoc.zero(U32.is_eq(smax, 0), smax, so, bo, lacf)

def autoc(so: Array<U32>, bo: Array<U32>, lacf: Array<U32>) -> AC:
  autoc.max(bo, lacf, maxabs(160n, 0, 0, so))

# 4.2.5 Reflection coefficients (gsm_enc_Reflection_coefficients); r is LARc
# ---------------------------------------------------------------------------

type RC is Type:
  RC{prm: Array<U32>, bo: Array<U32>}

type PK is Type:
  PK{p: Array<U32>, k: Array<U32>, r: Array<U32>}

# the Schur recursion's inner loop, for c values of m from m
@unsafe def refl.m(c: Nat, +m: U32, +rn: U32, s: PK) -> PK:
  match c:
    case 0n:
      s
    case 1n+q:
      PK{p, k, r} = s
      refl.m.k(q, m, rn, p, r, k[m])

@unsafe def refl.m.k(c: Nat, +m: U32, +rn: U32, p: Array<U32>, r: Array<U32>, g: Array<U32> & U32) -> PK:
  (k, +km) = g
  refl.m.p(c, m, rn, km, k, r, p[(m + 1 : U32)])

@unsafe def refl.m.p(c: Nat, +m: U32, +rn: U32, +km: U32, k: Array<U32>, r: Array<U32>, g: Array<U32> & U32) -> PK:
  (p, +pm1) = g
  +t1 = GSM_MULT_R(km, rn)
  +t2 = GSM_MULT_R(pm1, rn)
  refl.m(c, (m + 1 : U32), rn, PK{Array.set(U32, p, m, GSM_ADD(pm1, t1)), Array.set(U32, k, m, GSM_ADD(km, t2)), r})

# for ( n = 1; n <= 8; n++, r++ )
@unsafe def refl.n(c: Nat, +n: U32, s: PK) -> Array<U32>:
  match c:
    case 0n:
      PK{p, k, r} = s
      r
    case 1n+q:
      PK{p, k, r} = s
      refl.n.p(q, n, k, r, get2(p, 1, 0))

@unsafe def refl.n.p(c: Nat, +n: U32, k: Array<U32>, r: Array<U32>, g: P2) -> Array<U32>:
  P2{p, +p1, +p0} = g
  +temp = GSM_ABS(p1)
  refl.n.lt(I32.is_lt(p0, temp), c, n, temp, p1, p0, p, k, r)

@unsafe def refl.n.lt(stop: Bool, c: Nat, +n: U32, +temp: U32, +p1: U32, +p0: U32, p: Array<U32>, k: Array<U32>, r: Array<U32>) -> Array<U32>:
  match stop:
    case True{}:
      zeros(U32.to_nat((9 - n : U32)), (n - 1 : U32), r)
    case False{}:
      +d = gsm_div(temp, p0)
      +rn = Bool.pick(U32, I32.is_gt(p1, 0), (0 - d : U32), d)
      refl.n.last(U32.is_eq(n, 8), c, n, rn, p1, p0, p, k, Array.set(U32, r, (n - 1 : U32), rn))

@unsafe def refl.n.last(last: Bool, c: Nat, +n: U32, +rn: U32, +p1: U32, +p0: U32, p: Array<U32>, k: Array<U32>, r: Array<U32>) -> Array<U32>:
  match last:
    case True{}:
      r
    case False{}:
      +temp = GSM_MULT_R(p1, rn)
      refl.n(c, (n + 1 : U32), refl.m(U32.to_nat((8 - n : U32)), 1, rn, PK{Array.set(U32, p, 0, GSM_ADD(p0, temp)), k, r}))

# dst[ i ] = src[ i ] for c values from i
@unsafe def copy(c: Nat, +i: U32, s: A2) -> A2:
  match c:
    case 0n:
      s
    case 1n+q:
      A2{a, b} = s
      copy.at(q, i, b, a[i])

@unsafe def copy.at(c: Nat, +i: U32, b: Array<U32>, r: Array<U32> & U32) -> A2:
  (a, +x) = r
  copy(c, (i + 1 : U32), A2{a, Array.set(U32, b, i, x)})

# ACF[ i ] = SASR( L_ACF[ i ] << temp, 16 )
@unsafe def refl.acf(c: Nat, +i: U32, +t: U32, lacf: Array<U32>, acf: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      acf
    case 1n+q:
      refl.acf.at(q, i, t, acf, lacf[i])

@unsafe def refl.acf.at(c: Nat, +i: U32, +t: U32, acf: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  (lacf, +x) = r
  refl.acf(c, (i + 1 : U32), t, lacf, Array.set(U32, acf, i, I32.asr(shlv(x, t), 16n)))

def refl.pp(prm: Array<U32>, bo: Array<U32>, k: Array<U32>, s: A2) -> RC:
  A2{acf, p} = s
  RC{refl.n(8n, 1, PK{p, k, prm}), bo}

def refl.kk(prm: Array<U32>, bo: Array<U32>, s: A2) -> RC:
  A2{acf, k} = s
  refl.pp(prm, bo, k, copy(9n, 0, A2{acf, Array.new(U32, 4n, 0)}))

def refl.norm(lacf: Array<U32>, prm: Array<U32>, r: EA) -> RC:
  EA{bo, +t} = r
  refl.kk(prm, bo, copy(7n, 1, A2{refl.acf(9n, 0, t, lacf, Array.new(U32, 4n, 0)), Array.new(U32, 4n, 0)}))

def refl.zero(z: Bool, +l0: U32, lacf: Array<U32>, prm: Array<U32>, bo: Array<U32>) -> RC:
  match z:
    case True{}:
      RC{zeros(8n, 0, prm), bo}
    case False{}:
      refl.norm(lacf, prm, norm(bo, l0))

def refl.at(prm: Array<U32>, bo: Array<U32>, r: Array<U32> & U32) -> RC:
  (lacf, +l0) = r
  refl.zero(U32.is_eq(l0, 0), l0, lacf, prm, bo)

def refl(lacf: Array<U32>, prm: Array<U32>, bo: Array<U32>) -> RC:
  refl.at(prm, bo, lacf[0])

# 4.2.6 Transformation to log area ratios, in place
@unsafe def tlar(c: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+q:
      tlar.at(q, i, a[i])

@unsafe def tlar.at(c: Nat, +i: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +ri) = r
  +temp = GSM_ABS(ri)
  +temp = Bool.pick(U32, I32.is_lt(temp, 22118), I32.asr(temp, 1n),
            Bool.pick(U32, I32.is_lt(temp, 31130), (temp - 11059 : U32), ((temp - 26112) << 2n : U32)))
  tlar(c, (i + 1 : U32), Array.set(U32, a, i, Bool.pick(U32, I32.is_neg(ri), (0 - temp : U32), temp)))

# 4.2.7 Quantization and coding: STEP( A, B, MAC, MIC ) on LAR[ i ]
def qc.at(+i: U32, +A: U32, +B: U32, +MAC: U32, +MIC: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  +temp = GSM_MULT(A, x)
  +temp = GSM_ADD(temp, B)
  +temp = GSM_ADD(temp, 256)
  +temp = I32.asr(temp, 9n)
  Array.set(U32, a, i, Bool.pick(U32, I32.is_gt(temp, MAC), (MAC - MIC : U32),
    Bool.pick(U32, I32.is_lt(temp, MIC), 0, (temp - MIC : U32))))

def qc(+i: U32, +A: U32, +B: U32, +MAC: U32, +MIC: U32, a: Array<U32>) -> Array<U32>:
  qc.at(i, A, B, MAC, MIC, a[i])

def quant(a: Array<U32>) -> Array<U32>:
  a = qc(0, 20480, 0, 31, (0 - 32 : U32), a)
  a = qc(1, 20480, 0, 31, (0 - 32 : U32), a)
  a = qc(2, 20480, 2048, 15, (0 - 16 : U32), a)
  a = qc(3, 20480, (0 - 2560 : U32), 15, (0 - 16 : U32), a)
  a = qc(4, 13964, 94, 7, (0 - 8 : U32), a)
  a = qc(5, 15360, (0 - 1792 : U32), 7, (0 - 8 : U32), a)
  a = qc(6, 8534, (0 - 341 : U32), 3, (0 - 4 : U32), a)
  qc(7, 9036, (0 - 1144 : U32), 3, (0 - 4 : U32), a)

# gsm_enc_Gsm_LPC_Analysis: L_ACF is its local array
type LP is Type:
  LP{so: Array<U32>, prm: Array<U32>, bo: Array<U32>}

def lpc.end(so: Array<U32>, r: RC) -> LP:
  RC{prm, bo} = r
  LP{so, quant(tlar(8n, 0, prm)), bo}

def lpc.refl(prm: Array<U32>, r: AC) -> LP:
  AC{so, bo, lacf} = r
  lpc.end(so, refl(lacf, prm, bo))

def lpc(so: Array<U32>, prm: Array<U32>, bo: Array<U32>) -> LP:
  lpc.refl(prm, autoc(so, bo, Array.new(U32, 4n, 0)))

# 4.2.8 .. 4.2.10 Short term analysis filter (gsm_enc_Gsm_Short_Term_Analysis_Filter)
# -----------------------------------------------------------------------------------
# LARpp[ 2 ][ 8 ] is an array of 16, row j at 8 * j; LARp[ 8 ] is the
# filter's local array

# 4.2.8 Decoding of the coded log area ratios: STEP( B, MIC, INVA ), with
# B2 = B * 2 (the C's B >= 0 ? B << 1 : -( ( -B ) << 1 ))
def dlar.at(+i: U32, +MIC: U32, +B2: U32, +INVA: U32, +lj: U32, larpp: Array<U32>, r: Array<U32> & U32) -> A2:
  (prm, +x) = r
  +temp1 = word((GSM_ADD(x, MIC) << 10n : U32))
  +temp1 = GSM_SUB(temp1, B2)
  +temp1 = GSM_MULT_R(INVA, temp1)
  A2{prm, Array.set(U32, larpp, (lj + i : U32), GSM_ADD(temp1, temp1))}

def dlar(+i: U32, +MIC: U32, +B2: U32, +INVA: U32, +lj: U32, s: A2) -> A2:
  A2{prm, larpp} = s
  dlar.at(i, MIC, B2, INVA, lj, larpp, prm[i])

def dlars(+lj: U32, s: A2) -> A2:
  s = dlar(0, (0 - 32 : U32), 0, 13107, lj, s)
  s = dlar(1, (0 - 32 : U32), 0, 13107, lj, s)
  s = dlar(2, (0 - 16 : U32), 4096, 13107, lj, s)
  s = dlar(3, (0 - 16 : U32), (0 - 5120 : U32), 13107, lj, s)
  s = dlar(4, (0 - 8 : U32), 188, 19223, lj, s)
  s = dlar(5, (0 - 8 : U32), (0 - 3584 : U32), 17476, lj, s)
  s = dlar(6, (0 - 4 : U32), (0 - 682 : U32), 31454, lj, s)
  dlar(7, (0 - 4 : U32), (0 - 2288 : U32), 29708, lj, s)

# 4.2.9.1 Interpolation: LARp[ i ] = f( LARpp_j_1[ i ], LARpp_j[ i ] )
def c0_12(+a: U32, +b: U32) -> U32:
  GSM_ADD(GSM_ADD(I32.asr(a, 2n), I32.asr(b, 2n)), I32.asr(a, 1n))

def c13_26(+a: U32, +b: U32) -> U32:
  GSM_ADD(I32.asr(a, 1n), I32.asr(b, 1n))

def c27_39(+a: U32, +b: U32) -> U32:
  GSM_ADD(GSM_ADD(I32.asr(a, 2n), I32.asr(b, 2n)), I32.asr(b, 1n))

# gsm_enc_Coefficients_0_12, _13_26, _27_39: slot i, then c more; g holds
# LARpp_j_1[ i ] and LARpp_j[ i ]
def coef(~f: @+a:U32 -> @+b:U32 -> U32, c: Nat, +i: U32, +lj1: U32, +lj: U32, larp: Array<U32>, g: P2) -> A2:
  match c:
    case 0n:
      P2{larpp, +a, +b} = g
      A2{larpp, Array.set(U32, larp, i, f(a, b))}
    case 1n+q:
      P2{larpp, +a, +b} = g
      coef(~f, q, (i + 1 : U32), lj1, lj, Array.set(U32, larp, i, f(a, b)),
           get2(larpp, (lj1 + i + 1 : U32), (lj + i + 1 : U32)))

# gsm_enc_Coefficients_40_159: LARp[ i ] = LARpp_j[ i ]
def coef4(c: Nat, +i: U32, +lj: U32, larp: Array<U32>, r: Array<U32> & U32) -> A2:
  match c:
    case 0n:
      (larpp, +b) = r
      A2{larpp, Array.set(U32, larp, i, b)}
    case 1n+q:
      (larpp, +b) = r
      coef4(q, (i + 1 : U32), lj, Array.set(U32, larp, i, b), larpp[(lj + i + 1 : U32)])

# 4.2.9.2 gsm_enc_LARp_to_rp, in place
def rp1(+temp: U32) -> U32:
  Bool.pick(U32, I32.is_lt(temp, 11059), (temp << 1n : U32),
    Bool.pick(U32, I32.is_lt(temp, 20070), (temp + 11059 : U32), GSM_ADD(I32.asr(temp, 2n), 26112)))

def l2rp.at(neg: Bool, +x: U32) -> U32:
  match neg:
    case True{}:
      (0 - rp1(Bool.pick(U32, U32.is_eq(x, MIN_WORD()), 32767, (0 - x : U32))) : U32)
    case False{}:
      rp1(x)

def l2rp1(+x: U32, +p: U32) -> U32:
  word(l2rp.at(I32.is_neg(x), x))

# 4.2.10 gsm_enc_Short_term_analysis_filtering: u is the state's u[ 8 ], rp
# the coefficients

type UR is Type:
  UR{u: Array<U32>, rp: Array<U32>, di: U32}

# the 8 stages for one sample, from stage i
@unsafe def lat(c: Nat, +i: U32, +di: U32, +sav: U32, u: Array<U32>, rp: Array<U32>) -> UR:
  match c:
    case 0n:
      UR{u, rp, di}
    case 1n+q:
      lat.u(q, i, di, sav, rp, u[i])

@unsafe def lat.u(c: Nat, +i: U32, +di: U32, +sav: U32, rp: Array<U32>, r: Array<U32> & U32) -> UR:
  (u, +ui) = r
  lat.rp(c, i, di, sav, ui, u, rp[i])

@unsafe def lat.rp(c: Nat, +i: U32, +di: U32, +sav: U32, +ui: U32, u: Array<U32>, r: Array<U32> & U32) -> UR:
  (rp, +rpi) = r
  +zzz = GSM_MULT_R(rpi, di)
  +sav2 = GSM_ADD(ui, zzz)
  +zzz = GSM_MULT_R(rpi, ui)
  +di2 = GSM_ADD(di, zzz)
  lat(c, (i + 1 : U32), di2, sav2, Array.set(U32, u, i, sav), rp)

type URS is Type:
  URS{u: Array<U32>, rp: Array<U32>, so: Array<U32>}

# c samples at s[ j ]: TACLeBench's filter reads and writes *s without
# advancing s (its ChangeLog: "Fix memory corruption in
# gsm_enc_Short_term_analysis_filtering"), so it filters the part's first
# sample k_n times, and so does this
@unsafe def stfilt(c: Nat, +j: U32, u: Array<U32>, rp: Array<U32>, so: Array<U32>) -> URS:
  match c:
    case 0n:
      URS{u, rp, so}
    case 1n+q:
      stfilt.s(q, j, u, rp, so[j])

@unsafe def stfilt.s(c: Nat, +j: U32, u: Array<U32>, rp: Array<U32>, r: Array<U32> & U32) -> URS:
  (so, +s) = r
  stfilt.w(c, j, so, lat(8n, 0, s, s, u, rp))

@unsafe def stfilt.w(c: Nat, +j: U32, so: Array<U32>, r: UR) -> URS:
  UR{u, rp, +di} = r
  stfilt(c, j, u, rp, Array.set(U32, so, j, di))

# the filter's state through its four parts
type Q is Type:
  Q{larpp: Array<U32>, larp: Array<U32>, u: Array<U32>, so: Array<U32>}

def seg.end(larpp: Array<U32>, r: URS) -> Q:
  URS{u, rp, so} = r
  Q{larpp, rp, u, so}

# gsm_enc_LARp_to_rp( LARp ), then FILTER( S, LARp, k_n, s + base )
def seg.at(+k_n: Nat, +base: U32, u: Array<U32>, so: Array<U32>, r: A2) -> Q:
  A2{larpp, larp} = r
  seg.end(larpp, stfilt(k_n, base, u, amap(~l2rp1, 7n, 0, 0, larp[0]), so))

def seg(~f: @+a:U32 -> @+b:U32 -> U32, +lj1: U32, +lj: U32, +k_n: Nat, +base: U32, s: Q) -> Q:
  Q{larpp, larp, u, so} = s
  seg.at(k_n, base, u, so, coef(~f, 7n, 0, lj1, lj, larp, get2(larpp, lj1, lj)))

def seg4(+lj: U32, +k_n: Nat, +base: U32, s: Q) -> Q:
  Q{larpp, larp, u, so} = s
  seg.at(k_n, base, u, so, coef4(7n, 0, lj, larp, larpp[lj]))

type SF is Type:
  SF{larpp: Array<U32>, u: Array<U32>, prm: Array<U32>, so: Array<U32>}

def stf.end(prm: Array<U32>, s: Q) -> SF:
  Q{larpp, larp, u, so} = s
  SF{larpp, u, prm, so}

def stf.go(+lj1: U32, +lj: U32, u: Array<U32>, so: Array<U32>, r: A2) -> SF:
  A2{prm, larpp} = r
  stf.end(prm,
    seg4(lj, 120n, 40,
      seg(~c27_39, lj1, lj, 13n, 27,
        seg(~c13_26, lj1, lj, 14n, 13,
          seg(~c0_12, lj1, lj, 13n, 0, Q{larpp, Array.new(U32, 3n, 0), u, so})))))

# LARpp_j = LARpp[ j ], LARpp_j_1 = LARpp[ j ^ 1 ] (the caller flips S->j)
def stf(+j: U32, larpp: Array<U32>, u: Array<U32>, prm: Array<U32>, so: Array<U32>) -> SF:
  stf.go(((j .^. 1) * 8 : U32), (j * 8 : U32), u, so, dlars((j * 8 : U32), A2{prm, larpp}))

# 4.2.11 Calculation of the LTP parameters (gsm_enc_Calculation_of_the_LTP_parameters)
# ------------------------------------------------------------------------------------
# d[ 0..39 ] is so[ d .. ], dp[ -120..-1 ] is dp0[ dp - 120 .. dp - 1 ]; wt[ 40 ]
# is its local array

type A2v is Type:
  A2v{a: Array<U32>, b: Array<U32>, v: U32}

# wt[ k ] = SASR( d[ k ], scal )
@unsafe def wtfill(c: Nat, +d: U32, +k: U32, +scal: U32, so: Array<U32>, wt: Array<U32>) -> A2:
  match c:
    case 0n:
      A2{so, wt}
    case 1n+q:
      wtfill.at(q, d, k, scal, wt, so[(d + k : U32)])

@unsafe def wtfill.at(c: Nat, +d: U32, +k: U32, +scal: U32, wt: Array<U32>, r: Array<U32> & U32) -> A2:
  (so, +x) = r
  wtfill(c, d, (k + 1 : U32), scal, so, Array.set(U32, wt, k, asrv(x, scal)))

# L_result = STEP( 0 ) + .. + STEP( 39 ), STEP( k ) = wt[ k ] * dp[ k - lambda ]
# (dp0[ at ] for at = dp - lambda + k)
@unsafe def xc(c: Nat, +k: U32, +at: U32, +acc: U32, wt: Array<U32>, dp0: Array<U32>) -> A2v:
  match c:
    case 0n:
      A2v{wt, dp0, acc}
    case 1n+q:
      xc.w(q, k, at, acc, dp0, wt[k])

@unsafe def xc.w(c: Nat, +k: U32, +at: U32, +acc: U32, dp0: Array<U32>, r: Array<U32> & U32) -> A2v:
  (wt, +w) = r
  xc.d(c, k, at, acc, w, wt, dp0[at])

@unsafe def xc.d(c: Nat, +k: U32, +at: U32, +acc: U32, +w: U32, wt: Array<U32>, r: Array<U32> & U32) -> A2v:
  (dp0, +x) = r
  xc(c, (k + 1 : U32), (at + 1 : U32), (acc + w * x : U32), wt, dp0)

type Lag is Type:
  Lag{wt: Array<U32>, dp0: Array<U32>, nc: U32, lmax: U32}

# for ( lambda = 40; lambda <= 120; lambda++ )
@unsafe def lam(c: Nat, +lambda: U32, +dp: U32, +Nc: U32, +L_max: U32, wt: Array<U32>, dp0: Array<U32>) -> Lag:
  match c:
    case 0n:
      Lag{wt, dp0, Nc, L_max}
    case 1n+q:
      lam.at(q, lambda, dp, Nc, L_max, xc(40n, 0, (dp - lambda : U32), 0, wt, dp0))

@unsafe def lam.at(c: Nat, +lambda: U32, +dp: U32, +Nc: U32, +L_max: U32, r: A2v) -> Lag:
  A2v{wt, dp0, +L_result} = r
  +gt = I32.is_gt(L_result, L_max)
  lam(c, (lambda + 1 : U32), dp, Bool.pick(U32, gt, lambda, Nc), Bool.pick(U32, gt, L_result, L_max), wt, dp0)

# L_power += SASR( dp[ k - Nc ], 3 ) ^ 2 for c values from dp0[ at ]
@unsafe def pw(c: Nat, +at: U32, +acc: U32, dp0: Array<U32>) -> EA:
  match c:
    case 0n:
      EA{dp0, acc}
    case 1n+q:
      pw.at(q, at, acc, dp0[at])

@unsafe def pw.at(c: Nat, +at: U32, +acc: U32, r: Array<U32> & U32) -> EA:
  (dp0, +x) = r
  +t = I32.asr(x, 3n)
  pw(c, (at + 1 : U32), (acc + t * t : U32), dp0)

# for ( bc = 0; bc <= 2; bc++ ) if ( R <= GSM_MULT( S, DLB[ bc ] ) ) break;
@unsafe def bcs(c: Nat, +bc: U32, +R: U32, +S: U32, dlb: Array<U32>) -> EA:
  match c:
    case 0n:
      EA{dlb, bc}
    case 1n+q:
      bcs.at(q, bc, R, S, dlb[bc])

@unsafe def bcs.at(c: Nat, +bc: U32, +R: U32, +S: U32, r: Array<U32> & U32) -> EA:
  (dlb, +x) = r
  bcs.br(I32.is_le(R, GSM_MULT(S, x)), c, bc, R, S, dlb)

@unsafe def bcs.br(stop: Bool, c: Nat, +bc: U32, +R: U32, +S: U32, dlb: Array<U32>) -> EA:
  match stop:
    case True{}:
      EA{dlb, bc}
    case False{}:
      bcs(c, (bc + 1 : U32), R, S, dlb)

# the parameters' results: Nc and bc, with the arrays
type Lt is Type:
  Lt{so: Array<U32>, dp0: Array<U32>, bo: Array<U32>, dlb: Array<U32>, nc: U32, bc: U32}

def ltp.bc(so: Array<U32>, dp0: Array<U32>, bo: Array<U32>, +Nc: U32, r: EA) -> Lt:
  EA{dlb, +bc} = r
  Lt{so, dp0, bo, dlb, Nc, bc}

def ltp.rs(+L_max: U32, +L_power: U32, +Nc: U32, so: Array<U32>, dp0: Array<U32>, dlb: Array<U32>, r: EA) -> Lt:
  EA{bo, +temp} = r
  +R = I32.asr(shlv(L_max, temp), 16n)
  +S = I32.asr(shlv(L_power, temp), 16n)
  ltp.bc(so, dp0, bo, Nc, bcs(3n, 0, R, S, dlb))

def ltp.ge(ge: Bool, +L_max: U32, +L_power: U32, +Nc: U32, so: Array<U32>, dp0: Array<U32>, bo: Array<U32>, dlb: Array<U32>) -> Lt:
  match ge:
    case True{}:
      Lt{so, dp0, bo, dlb, Nc, 3}
    case False{}:
      ltp.rs(L_max, L_power, Nc, so, dp0, dlb, norm(bo, L_power))

def ltp.le(le: Bool, +L_max: U32, +L_power: U32, +Nc: U32, so: Array<U32>, dp0: Array<U32>, bo: Array<U32>, dlb: Array<U32>) -> Lt:
  match le:
    case True{}:
      Lt{so, dp0, bo, dlb, Nc, 0}
    case False{}:
      ltp.ge(I32.is_ge(L_max, L_power), L_max, L_power, Nc, so, dp0, bo, dlb)

def ltp.pw(+L_max: U32, +Nc: U32, so: Array<U32>, bo: Array<U32>, dlb: Array<U32>, r: EA) -> Lt:
  EA{dp0, +L_power} = r
  +L_power = (L_power << 1n : U32)
  ltp.le(I32.is_le(L_max, 0), L_max, L_power, Nc, so, dp0, bo, dlb)

def ltp.lag(+dp: U32, +scal: U32, so: Array<U32>, bo: Array<U32>, dlb: Array<U32>, r: Lag) -> Lt:
  Lag{wt, dp0, +Nc, +L_max} = r
  +L_max = (L_max << 1n : U32)
  +L_max = asrv(L_max, (6 - scal : U32))
  ltp.pw(L_max, Nc, so, bo, dlb, pw(40n, (dp - Nc : U32), 0, dp0))

def ltp.wt(+dp: U32, +scal: U32, dp0: Array<U32>, bo: Array<U32>, dlb: Array<U32>, r: A2) -> Lt:
  A2{so, wt} = r
  ltp.lag(dp, scal, so, bo, dlb, lam(81n, 40, dp, 40, 0, wt, dp0))

def ltp.scal(+d: U32, +dp: U32, so: Array<U32>, dp0: Array<U32>, dlb: Array<U32>, r: EA) -> Lt:
  EA{bo, +temp} = r
  +scal = Bool.pick(U32, I32.is_gt(temp, 6), 0, (6 - temp : U32))
  ltp.wt(dp, scal, dp0, bo, dlb, wtfill(40n, d, 0, scal, so, Array.new(U32, 6n, 0)))

def ltp.nz(nz: Bool, +d: U32, +dp: U32, +dmax: U32, so: Array<U32>, dp0: Array<U32>, bo: Array<U32>, dlb: Array<U32>) -> Lt:
  match nz:
    case True{}:
      ltp.scal(d, dp, so, dp0, dlb, norm(bo, (dmax << 16n : U32)))
    case False{}:
      ltp.scal(d, dp, so, dp0, dlb, EA{bo, 0})

def ltp.dmax(+d: U32, +dp: U32, dp0: Array<U32>, bo: Array<U32>, dlb: Array<U32>, r: EA) -> Lt:
  EA{so, +dmax} = r
  ltp.nz(U32.is_ne(dmax, 0), d, dp, dmax, so, dp0, bo, dlb)

def ltp(+d: U32, +dp: U32, so: Array<U32>, dp0: Array<U32>, bo: Array<U32>, dlb: Array<U32>) -> Lt:
  ltp.dmax(d, dp, dp0, bo, dlb, maxabs(40n, d, 0, so))

# 4.2.12 Long term analysis filtering (gsm_enc_Long_term_analysis_filtering):
# dpp[ k ] = GSM_MULT_R( BP, dp[ k - Nc ] ), e[ k ] = GSM_SUB( d[ k ], dpp[ k ] );
# dpp is dp (dp0[ dp .. ]), e[ k ] is e[ 5 + k ]; the C's switch over bc
# picks BP and runs this loop
# ---------------------------------------------------------------------------

type LF is Type:
  LF{dp0: Array<U32>, so: Array<U32>, e: Array<U32>}

@unsafe def ltf(c: Nat, +k: U32, +BP: U32, +rd: U32, +dp: U32, +d: U32, s: LF) -> LF:
  match c:
    case 0n:
      s
    case 1n+q:
      LF{dp0, so, e} = s
      ltf.dp(q, k, BP, rd, dp, d, so, e, dp0[(rd + k : U32)])

@unsafe def ltf.dp(c: Nat, +k: U32, +BP: U32, +rd: U32, +dp: U32, +d: U32, so: Array<U32>, e: Array<U32>, r: Array<U32> & U32) -> LF:
  (dp0, +x) = r
  +dpp = GSM_MULT_R(BP, x)
  ltf.d(c, k, BP, rd, dp, d, dpp, Array.set(U32, dp0, (dp + k : U32), dpp), e, so[(d + k : U32)])

@unsafe def ltf.d(c: Nat, +k: U32, +BP: U32, +rd: U32, +dp: U32, +d: U32, +dpp: U32, dp0: Array<U32>, e: Array<U32>, r: Array<U32> & U32) -> LF:
  (so, +dk) = r
  ltf(c, (k + 1 : U32), BP, rd, dp, d, LF{dp0, so, Array.set(U32, e, (5 + k : U32), GSM_SUB(dk, dpp))})

def BP(+bc: U32) -> U32:
  Bool.pick(U32, U32.is_eq(bc, 0), 3277, Bool.pick(U32, U32.is_eq(bc, 1), 11469,
    Bool.pick(U32, U32.is_eq(bc, 2), 21299, 32767)))

# 4.2.13 Weighting filter (gsm_enc_Weighting_filter): x[ k ] from e[ k .. k + 10 ]
# (the C's e - 5), the taps H[ i ] of table 4.4 written out
# --------------------------------------------------------------------------------

def wf.put(+k: U32, x: Array<U32>, r: EA) -> A2:
  EA{e, +L_result} = r
  +L_result = I32.asr(L_result, 13n)
  A2{e, Array.set(U32, x, k, saturate(L_result))}

def wf(c: Nat, +k: U32, s: A2) -> A2:
  match c:
    case 0n:
      s
    case 1n+q:
      A2{e, x} = s
      wf(q, (k + 1 : U32), wf.put(k, x,
        tap((k + 10 : U32), (0 - 134 : U32),
        tap((k + 9 : U32), (0 - 374 : U32),
        tap((k + 7 : U32), 2054,
        tap((k + 6 : U32), 5741,
        tap((k + 5 : U32), 8192,
        tap((k + 4 : U32), 5741,
        tap((k + 3 : U32), 2054,
        tap((k + 1 : U32), (0 - 374 : U32),
        tap(k, (0 - 134 : U32), EA{e, 4096})))))))))))

# 4.2.14 RPE grid selection (gsm_enc_RPE_grid_selection)
# ------------------------------------------------------

# STEP( m, i ): L_result += SASR( x[ m + 3 * i ], 2 ) ^ 2, for c values of i,
# x[ at ], x[ at + 3 ], ..
@unsafe def sq(c: Nat, +at: U32, s: EA) -> EA:
  match c:
    case 0n:
      s
    case 1n+q:
      EA{x, +v} = s
      sq.at(q, at, v, x[at])

@unsafe def sq.at(c: Nat, +at: U32, +v: U32, r: Array<U32> & U32) -> EA:
  (x, +y) = r
  +t = I32.asr(y, 2n)
  sq(c, (at + 3 : U32), EA{x, (v + t * t : U32)})

type Gs is Type:
  Gs{x: Array<U32>, xM: Array<U32>, mc: U32}

# xM[ i ] = x[ Mc + 3 * i ]
@unsafe def dsamp(c: Nat, +i: U32, +at: U32, x: Array<U32>, xM: Array<U32>) -> A2:
  match c:
    case 0n:
      A2{x, xM}
    case 1n+q:
      dsamp.at(q, i, at, xM, x[at])

@unsafe def dsamp.at(c: Nat, +i: U32, +at: U32, xM: Array<U32>, r: Array<U32> & U32) -> A2:
  (x, +v) = r
  dsamp(c, (i + 1 : U32), (at + 3 : U32), x, Array.set(U32, xM, i, v))

def gsel.end(+Mc: U32, s: A2) -> Gs:
  A2{x, xM} = s
  Gs{x, xM, Mc}

# i = 3: L_common_0_3 + STEP( 3, 12 )
def gsel.m3(+Mc: U32, +EM: U32, xM: Array<U32>, r: EA) -> Gs:
  EA{x, +L_result} = r
  +L_result = (L_result << 1n : U32)
  +Mc = Bool.pick(U32, I32.is_gt(L_result, EM), 3, Mc)
  gsel.end(Mc, dsamp(13n, 0, Mc, x, xM))

def gsel.m2(+c03: U32, +Mc: U32, +EM: U32, xM: Array<U32>, r: EA) -> Gs:
  EA{x, +L_result} = r
  +L_result = (L_result << 1n : U32)
  +gt = I32.is_gt(L_result, EM)
  gsel.m3(Bool.pick(U32, gt, 2, Mc), Bool.pick(U32, gt, L_result, EM), xM, sq(1n, 39, EA{x, c03}))

def gsel.m1(+c03: U32, +EM: U32, xM: Array<U32>, r: EA) -> Gs:
  EA{x, +L_result} = r
  +L_result = (L_result << 1n : U32)
  +gt = I32.is_gt(L_result, EM)
  gsel.m2(c03, Bool.pick(U32, gt, 1, 0), Bool.pick(U32, gt, L_result, EM), xM, sq(13n, 2, EA{x, 0}))

def gsel.m0(+c03: U32, xM: Array<U32>, r: EA) -> Gs:
  EA{x, +L_result} = r
  gsel.m1(c03, (L_result << 1n : U32), xM, sq(13n, 1, EA{x, 0}))

# the common part of 0 and 3: STEP( 0, 1 ) .. STEP( 0, 12 )
def gsel.c03(xM: Array<U32>, r: EA) -> Gs:
  EA{x, +c03} = r
  gsel.m0(c03, xM, sq(1n, 0, EA{x, c03}))

def gsel(x: Array<U32>, xM: Array<U32>) -> Gs:
  gsel.c03(xM, sq(12n, 3, EA{x, 0}))

# 4.2.15 APCM quantization (gsm_enc_APCM_quantization); xMc[ 0..12 ] is
# prm[ o .. ]
# -------------------------------------------------------------------------

# gsm_enc_APCM_quantization_xmaxc_to_exp_mant: ( exp, mant )
@unsafe def xm2em.w(c: Nat, +exp: U32, +mant: U32) -> U32 & U32:
  match c:
    case 0n:
      (exp, (mant - 8 : U32))
    case 1n+q:
      xm2em.w.at(I32.is_le(mant, 7), q, exp, mant)

@unsafe def xm2em.w.at(go: Bool, c: Nat, +exp: U32, +mant: U32) -> U32 & U32:
  match go:
    case True{}:
      xm2em.w(c, (exp - 1 : U32), ((mant << 1n) .|. 1 : U32))
    case False{}:
      (exp, (mant - 8 : U32))

def xm2em.z(z: Bool, +exp: U32, +mant: U32) -> U32 & U32:
  match z:
    case True{}:
      ((0 - 4 : U32), 7)
    case False{}:
      xm2em.w(4n, exp, mant)

def xm2em(+xmaxc: U32) -> U32 & U32:
  +exp = Bool.pick(U32, I32.is_gt(xmaxc, 15), (I32.asr(xmaxc, 3n) - 1 : U32), 0)
  +mant = (xmaxc - (exp << 3n) : U32)
  xm2em.z(U32.is_eq(mant, 0), exp, mant)

# the exponent: itest |= ( temp <= 0 ); temp = SASR( temp, 1 ); if ( itest == 0 ) exp++
def expo(c: Nat, +temp: U32, +itest: U32, +exp: U32) -> U32:
  match c:
    case 0n:
      exp
    case 1n+q:
      +itest = (itest .|. Bool.to_u32(I32.is_le(temp, 0)) : U32)
      expo(q, I32.asr(temp, 1n), itest, Bool.pick(U32, U32.is_eq(itest, 0), (exp + 1 : U32), exp))

# xMc[ i ] = SASR( GSM_MULT( xM[ i ] << temp1, temp2 ), 12 ) + 4
@unsafe def aq(c: Nat, +i: U32, +o: U32, +temp1: U32, +temp2: U32, xM: Array<U32>, prm: Array<U32>) -> A2:
  match c:
    case 0n:
      A2{xM, prm}
    case 1n+q:
      aq.at(q, i, o, temp1, temp2, prm, xM[i])

@unsafe def aq.at(c: Nat, +i: U32, +o: U32, +temp1: U32, +temp2: U32, prm: Array<U32>, r: Array<U32> & U32) -> A2:
  (xM, +x) = r
  +temp = word(shlv(x, temp1))
  +temp = GSM_MULT(temp, temp2)
  +temp = I32.asr(temp, 12n)
  aq(c, (i + 1 : U32), o, temp1, temp2, xM, Array.set(U32, prm, (o + i : U32), (temp + 4 : U32)))

type Ap is Type:
  Ap{xM: Array<U32>, prm: Array<U32>, nrfac: Array<U32>, mant: U32, exp: U32, xmaxc: U32}

def apcm.end(+mant: U32, +exp: U32, +xmaxc: U32, nrfac: Array<U32>, s: A2) -> Ap:
  A2{xM, prm} = s
  Ap{xM, prm, nrfac, mant, exp, xmaxc}

def apcm.q(+o: U32, +xmaxc: U32, +exp: U32, +mant: U32, xM: Array<U32>, prm: Array<U32>, r: Array<U32> & U32) -> Ap:
  (nrfac, +temp2) = r
  apcm.end(mant, exp, xmaxc, nrfac, aq(13n, 0, o, (6 - exp : U32), temp2, xM, prm))

def apcm.em(+o: U32, +xmaxc: U32, xM: Array<U32>, prm: Array<U32>, nrfac: Array<U32>, em: U32 & U32) -> Ap:
  (+exp, +mant) = em
  apcm.q(o, xmaxc, exp, mant, xM, prm, nrfac[mant])

def apcm.x(+o: U32, prm: Array<U32>, nrfac: Array<U32>, r: EA) -> Ap:
  EA{xM, +xmax} = r
  +exp = expo(6n, I32.asr(xmax, 9n), 0, 0)
  +temp = (exp + 5 : U32)
  +xmaxc = saturate((asrv(xmax, temp) + (exp << 3n) : U32))
  apcm.em(o, xmaxc, xM, prm, nrfac, xm2em(xmaxc))

def apcm(+o: U32, xM: Array<U32>, prm: Array<U32>, nrfac: Array<U32>) -> Ap:
  apcm.x(o, prm, nrfac, maxabs(13n, 0, 0, xM))

# 4.2.16 APCM inverse quantization (gsm_enc_APCM_inverse_quantization)
# --------------------------------------------------------------------

@unsafe def aiq(c: Nat, +i: U32, +o: U32, +temp1: U32, +temp2: U32, +temp3: U32, prm: Array<U32>, xMp: Array<U32>) -> A2:
  match c:
    case 0n:
      A2{prm, xMp}
    case 1n+q:
      aiq.at(q, i, o, temp1, temp2, temp3, xMp, prm[(o + i : U32)])

@unsafe def aiq.at(c: Nat, +i: U32, +o: U32, +temp1: U32, +temp2: U32, +temp3: U32, xMp: Array<U32>, r: Array<U32> & U32) -> A2:
  (prm, +x) = r
  +temp = word(((x << 1n) - 7 : U32))
  +temp = word((temp << 12n : U32))
  +temp = GSM_MULT_R(temp1, temp)
  +temp = GSM_ADD(temp, temp3)
  aiq(c, (i + 1 : U32), o, temp1, temp2, temp3, prm, Array.set(U32, xMp, i, gsm_asr(temp, temp2)))

type Ai is Type:
  Ai{prm: Array<U32>, xMp: Array<U32>, fac: Array<U32>}

def apci.end(fac: Array<U32>, s: A2) -> Ai:
  A2{prm, xMp} = s
  Ai{prm, xMp, fac}

def apci.f(+o: U32, +exp: U32, prm: Array<U32>, xMp: Array<U32>, r: Array<U32> & U32) -> Ai:
  (fac, +temp1) = r
  +temp2 = gsm_sub(6, exp)
  +temp3 = gsm_asl(1, gsm_sub(temp2, 1))
  apci.end(fac, aiq(13n, 0, o, temp1, temp2, temp3, prm, xMp))

def apci(+o: U32, +mant: U32, +exp: U32, prm: Array<U32>, xMp: Array<U32>, fac: Array<U32>) -> Ai:
  apci.f(o, exp, prm, xMp, fac[mant])

# 4.2.17 RPE grid positioning (gsm_enc_RPE_grid_positioning): ep[ 0..39 ] is
# e[ 5 .. 44 ]; the C's switch falls through from case Mc, writing Mc zeros
# and xMp[ 0 ], here a loop of Mc zeros, then xMp[ 0 ]
# --------------------------------------------------------------------------

# do { *ep++ = 0; *ep++ = 0; *ep++ = *xMp++; } while ( --i ), from xMp[ j ]
@unsafe def gpos.do(c: Nat, +ep: U32, +j: U32, e: Array<U32>, xMp: Array<U32>) -> A2:
  match c:
    case 0n:
      A2{e, xMp}
    case 1n+q:
      gpos.do.at(q, ep, j, Array.set(U32, Array.set(U32, e, ep, 0), (ep + 1 : U32), 0), xMp[j])

@unsafe def gpos.do.at(c: Nat, +ep: U32, +j: U32, e: Array<U32>, r: Array<U32> & U32) -> A2:
  (xMp, +v) = r
  gpos.do(c, (ep + 3 : U32), (j + 1 : U32), Array.set(U32, e, (ep + 2 : U32), v), xMp)

def gpos.end(+Mc: U32, s: A2) -> Array<U32>:
  A2{e, xMp} = s
  # while ( ++Mc < 4 ) *ep++ = 0, from ep = 5 + Mc + 37
  zeros(U32.to_nat((3 - Mc : U32)), (42 + Mc : U32), e)

def gpos.first(+Mc: U32, e: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  (xMp, +v) = r
  gpos.end(Mc, gpos.do(12n, (6 + Mc : U32), 1, Array.set(U32, e, (5 + Mc : U32), v), xMp))

def gpos(+Mc: U32, xMp: Array<U32>, e: Array<U32>) -> Array<U32>:
  gpos.first(Mc, zeros(U32.to_nat(Mc), 5, e), xMp[0])

# gsm_enc_Gsm_RPE_Encoding: x[ 40 ], xM[ 13 ], xMp[ 13 ] are its local arrays;
# xmaxc[ k ] is prm[ 20 + k ], Mc[ k ] prm[ 16 + k ], xMc prm[ 24 + 13 k .. ]
# ----------------------------------------------------------------------------

type R4 is Type:
  R4{e: Array<U32>, prm: Array<U32>, nrfac: Array<U32>, fac: Array<U32>}

def rpe.pos(+Mc: U32, e: Array<U32>, nrfac: Array<U32>, r: Ai) -> R4:
  Ai{prm, xMp, fac} = r
  R4{gpos(Mc, xMp, e), prm, nrfac, fac}

def rpe.q(+k: U32, +Mc: U32, e: Array<U32>, fac: Array<U32>, r: Ap) -> R4:
  Ap{xM, prm, nrfac, +mant, +exp, +xmaxc} = r
  prm = Array.set(U32, Array.set(U32, prm, (16 + k : U32), Mc), (20 + k : U32), xmaxc)
  rpe.pos(Mc, e, nrfac, apci((24 + 13 * k : U32), mant, exp, prm, Array.new(U32, 4n, 0), fac))

def rpe.g(+k: U32, e: Array<U32>, prm: Array<U32>, nrfac: Array<U32>, fac: Array<U32>, r: Gs) -> R4:
  Gs{x, xM, +Mc} = r
  rpe.q(k, Mc, e, fac, apcm((24 + 13 * k : U32), xM, prm, nrfac))

def rpe.w(+k: U32, prm: Array<U32>, nrfac: Array<U32>, fac: Array<U32>, r: A2) -> R4:
  A2{e, x} = r
  rpe.g(k, e, prm, nrfac, fac, gsel(x, Array.new(U32, 4n, 0)))

def rpe(+k: U32, e: Array<U32>, prm: Array<U32>, nrfac: Array<U32>, fac: Array<U32>) -> R4:
  rpe.w(k, prm, nrfac, fac, wf(40n, 0, A2{e, Array.new(U32, 6n, 0)}))

# gsm_enc_encode's packing of the parameters into the frame's 33 bytes,
# *c++ = .. | .. for each byte, as the C writes it: put( i, r, m, l ) ORs
# ( ( prm[ i ] >> r ) & m ) << l into the byte, emit writes it
type Pk is Type:
  Pk{prm: Array<U32>, out: Array<U32>, o: U32, acc: U32}

def put.at(+r: Nat, +m: U32, +l: Nat, out: Array<U32>, +o: U32, +acc: U32, g: Array<U32> & U32) -> Pk:
  (prm, +x) = g
  Pk{prm, out, o, (acc .|. (((x >> r) .&. m) << l) : U32)}

def put(+i: U32, +r: Nat, +m: U32, +l: Nat, p: Pk) -> Pk:
  Pk{prm, out, +o, +acc} = p
  put.at(r, m, l, out, o, acc, prm[i])

def lit(+v: U32, p: Pk) -> Pk:
  Pk{prm, out, +o, +acc} = p
  Pk{prm, out, o, (acc .|. v : U32)}

def emit(p: Pk) -> Pk:
  Pk{prm, out, +o, +acc} = p
  Pk{prm, Array.set(U32, out, o, acc), (o + 1 : U32), 0}

# LARc[ i ] is prm[ i ], Nc[ k ] prm[ 8 + k ], bc[ k ] prm[ 12 + k ], Mc[ k ]
# prm[ 16 + k ], xmaxc[ k ] prm[ 20 + k ], xmc[ i ] prm[ 24 + i ]
def pack(p: Pk) -> Pk:
  p = emit(put(0, 2n, 15, 0n, lit(208, p)))
  p = emit(put(1, 0n, 63, 0n, put(0, 0n, 3, 6n, p)))
  p = emit(put(3, 2n, 7, 0n, put(2, 0n, 31, 3n, p)))
  p = emit(put(5, 2n, 3, 0n, put(4, 0n, 15, 2n, put(3, 0n, 3, 6n, p))))
  p = emit(put(7, 0n, 7, 0n, put(6, 0n, 7, 3n, put(5, 0n, 3, 6n, p))))
  p = emit(put(12, 1n, 1, 0n, put(8, 0n, 127, 1n, p)))
  p = emit(put(20, 1n, 31, 0n, put(16, 0n, 3, 5n, put(12, 0n, 1, 7n, p))))
  p = emit(put(26, 2n, 1, 0n, put(25, 0n, 7, 1n, put(24, 0n, 7, 4n, put(20, 0n, 1, 7n, p)))))
  p = emit(put(28, 0n, 7, 0n, put(27, 0n, 7, 3n, put(26, 0n, 3, 6n, p))))
  p = emit(put(31, 1n, 3, 0n, put(30, 0n, 7, 2n, put(29, 0n, 7, 5n, p))))
  p = emit(put(34, 2n, 1, 0n, put(33, 0n, 7, 1n, put(32, 0n, 7, 4n, put(31, 0n, 1, 7n, p)))))
  p = emit(put(36, 0n, 7, 0n, put(35, 0n, 7, 3n, put(34, 0n, 3, 6n, p))))
  p = emit(put(13, 1n, 1, 0n, put(9, 0n, 127, 1n, p)))
  p = emit(put(21, 1n, 31, 0n, put(17, 0n, 3, 5n, put(13, 0n, 1, 7n, p))))
  p = emit(put(39, 2n, 1, 0n, put(38, 0n, 7, 1n, put(37, 0n, 7, 4n, put(21, 0n, 1, 7n, p)))))
  p = emit(put(41, 0n, 7, 0n, put(40, 0n, 7, 3n, put(39, 0n, 3, 6n, p))))
  p = emit(put(44, 1n, 3, 0n, put(43, 0n, 7, 2n, put(42, 0n, 7, 5n, p))))
  p = emit(put(47, 2n, 1, 0n, put(46, 0n, 7, 1n, put(45, 0n, 7, 4n, put(44, 0n, 1, 7n, p)))))
  p = emit(put(49, 0n, 7, 0n, put(48, 0n, 7, 3n, put(47, 0n, 3, 6n, p))))
  p = emit(put(14, 1n, 1, 0n, put(10, 0n, 127, 1n, p)))
  p = emit(put(22, 1n, 31, 0n, put(18, 0n, 3, 5n, put(14, 0n, 1, 7n, p))))
  p = emit(put(52, 2n, 1, 0n, put(51, 0n, 7, 1n, put(50, 0n, 7, 4n, put(22, 0n, 1, 7n, p)))))
  p = emit(put(54, 0n, 7, 0n, put(53, 0n, 7, 3n, put(52, 0n, 3, 6n, p))))
  p = emit(put(57, 1n, 3, 0n, put(56, 0n, 7, 2n, put(55, 0n, 7, 5n, p))))
  p = emit(put(60, 2n, 1, 0n, put(59, 0n, 7, 1n, put(58, 0n, 7, 4n, put(57, 0n, 1, 7n, p)))))
  p = emit(put(62, 0n, 7, 0n, put(61, 0n, 7, 3n, put(60, 0n, 3, 6n, p))))
  p = emit(put(15, 1n, 1, 0n, put(11, 0n, 127, 1n, p)))
  p = emit(put(23, 1n, 31, 0n, put(19, 0n, 3, 5n, put(15, 0n, 1, 7n, p))))
  p = emit(put(65, 2n, 1, 0n, put(64, 0n, 7, 1n, put(63, 0n, 7, 4n, put(23, 0n, 1, 7n, p)))))
  p = emit(put(67, 0n, 7, 0n, put(66, 0n, 7, 3n, put(65, 0n, 3, 6n, p))))
  p = emit(put(70, 1n, 3, 0n, put(69, 0n, 7, 2n, put(68, 0n, 7, 5n, p))))
  p = emit(put(73, 2n, 1, 0n, put(72, 0n, 7, 1n, put(71, 0n, 7, 4n, put(70, 0n, 1, 7n, p)))))
  emit(put(75, 0n, 7, 0n, put(74, 0n, 7, 3n, put(73, 0n, 3, 6n, p))))

# gsm_enc_pcmdata (data.h): 20 frames of 160 samples, four hex digits a short
def pcmdata() -> String:
  ("0000000000100010001000200020001800280020002000280028002000300030002800100008000000500060005800d000e000d0011801280118012801100100"
   ++ "00a0005800480058006000580050004800400030002000100008fff8ffe8ffe0ffd8ffc8ffc0ffc0ff98ff78ff78ffc800000010004000600068007800780070"
   ++ "00a800c800c800e000f000e800f800f800f000e000c800b800e8010000f800e800d800c000a80020ffc0ffa0ffa0ffa8ffb0ffd0fff800000020003000300030"
   ++ "00280020fff0ffd0ffc8ffc8ffd0ffd8ffe8fff8fff8000800180018007800b800c0010001300128010800d800c000780038002000200000ffe0ffe0ffd8ffc8"
   ++ "ffc8ffa0ff88ff98ff80ff70ff80ff78ff78ff90ff80ff78ff78ff50ff30ff50ff38ff30ff40ff58ff70ff80ff50ff38ff40ff18ff00ff08ff40ff68ff80ff88"
   ++ "ff88ff88ff88ffb8ffe0fff0ffd0ffb8ffb8ff90ff70ff70ff50ff40ff40ff58ff70ff80ffc80000001800300048004800280008fff8ffd8ffc8ffb8ff98ff78"
   ++ "ff70fff00058008800b800d000d800e8013801600158017001780160016801600140011800f000c80098007800600018ffc0ff90ff48ff00fee8fec8feb8feb8"
   ++ "fea0fe88fe80feb8fef8ff38ffa0ffe8000800300058006800680070006800500040004000200000ffe8fff0fff8fff800380068007800380008fff0ffe0ffd8"
   ++ "ffd8ffe0ffd0ffc8000000300048006800800088008800880088008800880078009800b000b80098007000580060007800a800b800a800a00080006800600058"
   ++ "0048003000380038003000500058006000300008fff8ff90ff48ff28ff10fef8fef0fed8feb0feb0fea8feb8fed8fef8ff10ff20ff40ff58ff80ffa0ffb8ffc8"
   ++ "ffd8ffe0fff00048009800b000680018fff8ffe8fff0fff8002000380038005000680070006800600060003800200018004000600068004000100000ffb0ff78"
   ++ "ff70ff90ffa8ffc8ff98ff50ff50ff50ff58ff68ff48ff20ff18ff38ff60ff70ff80ff98ffa0ffb8ffd0ffe000180048005800b000f801080118012001180130"
   ++ "01480140013001200108009800380018ffd0ff90ff80ff58ff38ff30ff48ff68ff78ff88ffb8ffd8ffe8ffd8fff0001000200020001800280030003000380060"
   ++ "0080008000b000d800d000b800a800a800a00090007800700068004800180008000800000000ffe8ffb0ff90ff88ff70ff60ff60ff90ffc0ffd0ffd8ffe0ffe8"
   ++ "00180050005800300008000000180038003800480050005000200000fff8ffb0ff70ff68ffb0ffe8fff8fff8fff8fff000300070009000980098009000a000b0"
   ++ "00b800c000c000a8009800880078005000300020ffd8ff98ff88ff50ff20ff18fef8fee0fee8fe70fe08fe00fe48fe98feb8fee8ff10ff28ff18ff10ff18ff48"
   ++ "ff70ff88ffe00028004000580068007000780070006800680078008000800088008800800058003000200018001800180050009000a000800060005000300018"
   ++ "00100028003800380018fff8fff0000000200020003000300030004000500050005000480048004800480048007800a000a800c000c800c000d000e000d800e8"
   ++ "00f000e0010001180110010000f000d80090004800280020002000200038005000500050004800400050006000600040ffc0ff58ff40ff90ffe8000000200030"
   ++ "00300068009800a80110016801700148011800f000e800e000d00098006000400000ffd8ffd8ffc0ffb0ffb0ff78ff30ff10fef0fee8fef0fec8fed0fef8ff00"
   ++ "ff10ff20ff50ff78ff90ff80ff70ff70ff80ff98ffa0ffb8ffd0ffd8fff0000000080028004800580078007000580068009800b800d800f000f000e800f80100"
   ++ "00d800d000c800e8010000f000e000c800b800a00078005800380020001000100018001000100010001800280008ffe0ffc8ff80ff48ff38ff40ff48ff48ff70"
   ++ "ff90ffa8ffb8ffc0ffc8ffc0ffc0ffc0ffb0ffa0ffa0ffa0ffa8ffb0ff68ff28ff08fef8fef8fee8fee0fed8fea8fe98fea8fea8fea0fea0fed0ff00ff30ff28"
   ++ "ff38ff58ff48ff40ff48ffb000100038002800100008005000a000b800a000800070009000b000b000b800b800b000c000d000c800a000680038fff0ffb0ff88"
   ++ "ff78ff68ff60ff90ffc0ffe000000020003000a001100138014001480148011000e800c000a0008800680008ffb0ff88ff58ff30ff20fef8fed8fed8ff00ff20"
   ++ "ff38ff50ff68ff88ffa0ffb80020008000a000d8010001000138016801480128012000f800e800e000c000a800b00098007000480030ffd0ff60ff48ff10fea8"
   ++ "fea8fec0fec0fee8feb0fe58fe88fed0feb8fe48fe58fee8ff28ff18ff6000a001a0018801780208020801000018ffe0fee0fd68fd00fd60fd70fda8ff0000a0"
   ++ "0170021002d80310021800a0ffa0fdf0fbd8fb08f9c0f830f8d8fcc0003801a003800a180f500db00c300e180ca80570ff98fe38fba0f700f5d0f7c8f9a8fb48"
   ++ "fbb0fc78ff00fe98fb20fa48fac0f8c8f6e0f9c0fe08ff8004280b700e180d380d380c2801d0f578f108fb50049804280ce8219029f022e01f68205018100710"
   ++ "fa98f438ee68e950ebc8f538feb80240046009d00978fff8f810f190e8d0e290df60dff0e668ec20f138fac004f008d008c80b1809f80230fa38fa68fc78f9b8"
   ++ "f850fea805b8069002e802680498fcb0f018edf800900f480c70127827b82ea021f81920191815300638f858f720f9f8f600f85005900ee0100010d8146010f8"
   ++ "0500fbc0f7a8f250ec00eb30f1c8f920fc9001900a600e800db00ad806900168ff20fbd0f6f8f660f680f5b0f7c0f120ea90f030ec18e190e558ff2010900c50"
   ++ "124827882ad0162808f00ba80538ef48e410eb10ef68ea28ec40fc1808a808180778085802f8f8e8f1f0ef40ecd0e958ea70f260faf0ffa004a00cf810f80ea0"
   ++ "0d480be805e003b00358ff18fb40f9b0f9c0f7c0ee90eaa0ee00e888e200ef000948140012701d882cd824880da804b80548f7b0e3f0e268eff8f5a0f320fc68"
   ++ "0bf00fa00a5001f8fe60fc48f340eb28ed58f3c0f5b8f73800f80c700e900de8119012b010580b9806380868099802b0fe50012002a0fc90f810f9d0f818f290"
   ++ "f240f6d00a481ad818401c182b1829f0160808b807780128f118e868eda0f310f248f5580058097006880108fd08f988f558f0a0f0b0f540f6e8fca007580cd0"
   ++ "0f601338145812780fd00ca80d500d1007980398042804f00278ff9801780088fb08f660f1a8ef18f9e80c0011c812601b6021b018e00b0804c80078f730ef60"
   ++ "eb18ec10f290f800fb60ff600080ffa8fb08f1a8ed10eff0eed0eb10efe8f8f0fde002980528059809280a30067008e80bc006980210039005600288f910f468"
   ++ "f560f3e0ee10e8b0e508eed003e00638ffa80bb820781fa80ef0064805c8ff18f588ee20ed88f5a0fba8fbc0fa98fa20f7d8f2d0ef48e998e378e530e868e890"
   ++ "edd0f798fbc0fd200178049004a007580858049004f8085806f005f804500098fe60fda0f9e0f358edc0f308ffe00018fb8009481db81d080f880b480c5009c0"
   ++ "ff78f1a0ef28f6b8f9f0f6f0f688f9e0f9c0f4c8ebd8e7e8ebe0e8c8e100e518f0b8f728f770f878ff5806b00430006003900a180b9806c807100cf008d001f8"
   ++ "02800238fd78f868f198f67009300a78fb3804f01eb81e980f680ec8154814800c6000b0fef8083008380160038007e80270fba0f9c0f450ee08ed08ee10ef20"
   ++ "f1c0f800fe7000b002d807c809f009a80a600b280c800d580bd00a480900076803d000e0fff8fbd8f5e8fe180fe8106005c8107826382580174014e819d017d8"
   ++ "0e100270012009000870029003a006000100fe28ff28f838f0b8f238f530f440f440fa38019803a803d007800ab80b580b100ad80a08087807c8064801a0ff48"
   ++ "fe58fa68f7d0f758f470f5b002a80a58044807c8170819700ec80a400cd00d2808380010fae0fcb0feb8fce8fba8fd10fbc8f910f960f830f4d8f500f860f9f0"
   ++ "fb58fe48005004180910094008300ac80c880a5007c0070005900268fff0fba8f720f698f2e0eb68eda0fc000358ff30039812201860136810c012f012a00e08"
   ++ "07800010fad8f990f7e0f278ee10eb98e7a0e6f8ea30e980e420e440eba8ef98ef68f288f7a8fc9001f80528063008e80c980d500b980920067803f00260fe00"
   ++ "f810f4b8f0c0eb68ef58fae8fde0f680f91006e00c2005d8040805c8045002d00128fb78f668f430f150ed90e870e448e2e0e048ddd0df08e0e0e098e258e520"
   ++ "e6a8ea28ef88f2a8f548fba801c803f807480c880e980db80d980d500b68097006c00238fe18fb08f820f780f970f9b0f880fa2800280698094808d009e00dd0"
   ++ "10100d40095807280308fda0f9f8f418ec98e8b8e618e200ded0df48e100e180e160e3c8e898edd8f250f558fb0002f807b00b801108151816601770187016f8"
   ++ "13000f780fc010700ce80af80bd80d2810a8137010a01040151817401550139810e00ac806400348fd18f658f1d8ec20e760e550e4b8e418e438e508e738eb18"
   ++ "f0c8f618f988fec8051809d8111817f01bb01e28212023d82638241820801d301ce81d981ca81ad8196017f81a401cf81d381c301a681860148010200b6803e8"
   ++ "fba8f508ee40e820e338de88da30d7d0d728d7d8d998dc10dfb0e470e948ef98f5f0fc38022807980d98132017601a701be01cc01d981a88165812a0118010a8"
   ++ "0ed00cc80ad809200b700e300ee80d800be00ac009b80890069001f8fd30f9f0f5b0f188ee38e9e8e5e8e3e0e4a0e608e738e858e980ec20f030f450f878fc68"
   ++ "ff6803c808b80d00103812d81490164816b8146811600fa8103810580f880e500cc80cc00fc0122012a010f80f200d280c780bb808d001c8fb38f660f330f078"
   ++ "ec28e6c8e2c0e050dfc8e038e160e300e568e6b8e9a0ed50f238f6d8fb08ff1002e806a00ac00dc81010116810180e900bf80b080a5009f009600888080809c8"
   ++ "0ba80ee8107010d00f580d600ba00a6008f00608ffb0f938f360f030ee20eb70e7a8e410e140dfc8dff8e1f0e448e6d0e780e9e8ecf0f248f730fbc0ff800310"
   ++ "06700a980d880fd810c00eb00c4808b809980ac00c680b7809c8083808f80a800ca00e100e480d580a28075004f00228fee8fa80f468eed0eae0e8b8e718e5b0"
   ++ "e4a8e410e480e548e738e9b0ed80f0b8f480f7b0fb70fed0032807200a980e0010f812e012a811b00f580f380e880f080fc00ff010b81138119813d0163817e8"
   ++ "17581628146010e80ca008480280fc90f700f0f8eb18e638e1b8de78dc58dbb8dc28ddb0e030e330e6f0ec20f210f7c0fce00150057008f00c700f5012b81560"
   ++ "16e0163014e8129811b8117011b811c00fe80e580cb80c500d680e980e300c280a1006d802e0fea0fa18f4e8f018eb68e6e8e310dfc8dd38dbf8dc38ddd0e070"
   ++ "e390e760eb88ef20f378f830fce000f80480076809680ae00bb80c100bb00a7808e006e8054008700be00ed00e400d100cc80e280fa00fb00f180dd00bc808e8"
   ++ "06280300ff18fb40f780f388f028ed80eb18e968e8c0e738e658e698e888eb38eda0f178f5b8fa28fea8030006c809600b700ce00d700d500c60089004180028"
   ++ "01d003f805a80700080809a00b180cc80d900e680ec00e300c2809d807300308fed8fac0f598f0d8ece0eaa8e948e8d0e850e888e910ead0ed68f018f350f6b8"
   ++ "fae0ff0002d805e8083009f80b080b800b600988064802d0015001e8027003e00538065809180c000e8810b812a013e014881448136811200dd00a4006080148"
   ++ "fc80f860f4d8f1c0f008ef38ee78ee98ef90f170f390f5c0f888fb48fdf0007803d006c808f80aa00bc80c480b30097806a8053003f0043803c00350036004e8"
   ++ "069807d008d009980a700b480b700ad009c008900730058803580140ff58fd40fb68f9e8f828f6d0f608f5d8f610f668f778f8e8fa48fcc8ff5001c804280640"
   ++ "07d009d00b400bf80c300c080b08098807c0067006080590058805b005e006b807480758070006a8062005d80590052803a802400108ff38fd50fba0fa38f920"
   ++ "f860f6e8f640f628f680f720f800f8e0f9a0fa78fb88fd20fea0000801100200036004e006080738083808d808280738060004a802e00130ffa0ff48ff10fef0"
   ++ "ff30ffd00090009000700060ffe8ff50feb8fe98fe88fe80fe58fe50fe58fdb0fd08fc80faf8f988f860f798f720f6e8f728f7c0f8a8f8f8f960fa18fac0fb58"
   ++ "fc18fce0fda0fe20fe88fef8fef0fec8fea8fde0fd10fc70fba8fb10fab8faa0fad0fb18fa90fa18fa10fa80fb10fb88fc90fdb8feb8ff8000580138011800c8"
   ++ "00c0ff98fe30fd38fc68fb78fab8fae8fb78fbd0fbe8fc18fc98fd28fd48fd68fd68fd90fdb8fd90fd68fd78fca0fb70fad0f9f0f870f748f748f770f748f720"
   ++ "f7a8f878f930f998fa38fc10fda0fe700030024803a005680738087009600a100a400a2809b808e807e806e0058804300300026001d00118ffb0fe98fe18fda0"
   ++ "fd08fcb8fcf8fd60fd90fd90fdd8fe50fda0fce0fcc0fce8fcb0fc60fc70fcb8fce0fd40fdd8fe68ff7800680108027803a004200590070807b807d808080838"
   ++ "07d806e8060005b00518041002a0019800d000c800b0006800c001500180022002d80340036003800380033802c802b8028002000100009800800020fff00000"
   ++ "0020009801200170023002f00350048005b8065006a80738079807b007c0079806680598053004c804100350027801d8014800800000ffc0ffd8ffa8ff60ff80"
   ++ "00180070ffe0ff88ffc0ff38fe98fe50fe10fdd8fd90fd30fdb8fe68fe70fe60fe70fed0ff90ffe0fff000a8016801d001f80210027802680208022001f80198"
   ++ "0158010000c000a00018ff98ff28fec0fe80fe60fd88fcf0fcc8fc70fc10fbc8fbb0fbe8fbe8fb80fb88fb40fb18fb20fab8fa50fa50fab8faf8fb18fbb0fc88"
   ++ "fd10fd40fd98fe38fee0fef8fef0ff18ff18ff18ff68ff98ff98ffd0fff80048003800080008ffe0ffb0ffb8fed0fe18fe18fdf0fe38fe90fe90fda8fd48fd70"
   ++ "fd68fd00fcb8fcb8fcf8fd00fc30fbd0fc10fc20fbe0fba8fc30fd00fd50fd90fe10fea8ff40ffa0ffd0ffc8ffc8ffd8ffa0ff98ffb8005000b800b001b002e0"
   ++ "0318033002e002c8027801500050ffc0ff88ff18fe90fe40fe30fde8fdd0fd70fd48fd10fc98fc38fc38fc78fc98fcf0fda8fe48fec8ff30ff98000000500058"
   ++ "00a800e800d0013801e00218020802300258024802b00318033003580380037804080480046003c8031802b001e800b8ffd8ff30fec8fe60fe60fe78fe78fdc0"
   ++ "fd70fd50fd08fc88fc28fc98fd18fd60fd60fdd8fe90fee8ff10ff58ff90ffb8ffe0fff0fff000d0019001c80180018801b00238029802b80268025802580230"
   ++ "022802300258024801f8015000c80058005800380000ff50ff00fef8fe80fdb8fd70fd00fc90fc40fc28fc58fc98fd10fd78fde0fe80ff08ff60ffd000300068"
   ++ "0110019801c00208026002800320039003980410048804a00448040803e003c803980350030802c8027801d8014800e80040ffa0ff50fdc0fc88fc30fb88faa8"
   ++ "fa50fa30fa40fa70fab8fae0fb28fb58fb80fbb0fc00fc80fcf0fdb8fe58fed800080100018001d0021002480238020001d002d003a003d803c003d803f80370"
   ++ "02c0025801b801200090008800a800a8008800680060ffe0ff00fe50fdc8fcf0fc30fbb0fbd8fc20fc58fc30fc40fc78fcc0fce8fd10fd48fd88fde8ff100020"
   ++ "011001b8024802c0035803b803c8032002880280030003400320038003f80418037802e002880280023801d001680138011001400148015000a80010ffb0feb8"
   ++ "fde0fd48fce8fca8fc78fc48fc50fc70fca8fce8fd28fdd0fe70fed800400188025803c004f005b80638067006900708070806b806600650063005c805780548"
   ++ "0508047003d00350027801a000f800b000780030ffe8ffc8ffb8fed0fe08fd98fc70fb60faa8fa10f9b8f980f9a0fa00fa68fb90fcb8fd98fe68ff18ffc00078"
   ++ "00f80218032003c004780510057005d805e005b80508046803e002f00218016800f00060ffd0ff58fec0fe48fdb0fd58fd38fcd8fc80fc50fc08fb48fa98f9f8"
   ++ "f8f8f810f7f8f818f848f8e8f9e0fb08fc38fd10fde8ff10ffd0004800e0016001b801c801e00200022802400240024002600280028002f0037003c803c803a8"
   ++ "03a002f8022001500098ffe0ff20fea0fe50fe18fd38fc60fbe0fac8f9a0f8b8f830f888f8b8f908fa80fbf8fd48fec8004001b00298033803c0047005200588"
   ++ "0610068806c8067005e8057805800578052804980408039003f80458048804680450045803a802d0021001580088ffa8ff00fe88fe30fd88fcb8fc28fb30f9f0"
   ++ "f8e8f890f890f8c0f978fa78fbe8fd20fe28ff6000d8022002f8037803e004380488049804a80480044003c002d801e8014000d80068ffe00068013002280260"
   ++ "027802d002d8029001e000d0ffe0fef8fe08fd28fc88fbe0fb60fad8fa08f978f8e8f8b0f8b0f8d0f9d0faf8fc18fdb0ff3800a001f802f803c0046004b804c8"
   ++ "04c804c00498049004780448042003f80328023801b001700128009000e801b802b802800218021801f001480000fec0fe08fd70fca0fbf0fbc0fba0fb80fb18"
   ++ "fb28fb98fbc0fbd0fc08fc78fdc8fec8ff7800d00238036003980360036803800318025002080220021801f001c8021002700270024002900310036003400310"
   ++ "0318032002d80240015800a00008ff30fe50fda8fd28fcc8fc60fba8fb40fb10fb18fb28fb48fb68fba8fbf8fcb8fd78fe00fe88ff30ff98ffc8ffe8005000b0"
   ++ "00e00040ff68fed8fee8fee0fe90fea8ff880080018802080290039004380450042803f803e0038802e00240019000d000000000001800ff006800fe00f800fd")

# gsm_enc_bitoff[ 256 ] (gsm_enc.c), a digit a value
def bitoff() -> String:
  ("8766555544444444333333333333333322222222222222222222222222222222"
   ++ "1111111111111111111111111111111111111111111111111111111111111111"
   ++ "0000000000000000000000000000000000000000000000000000000000000000"
   ++ "0000000000000000000000000000000000000000000000000000000000000000")

# gsm_enc_Gsm_Coder
# -----------------
# dp = S->dp0 + 120 at sub-frame 0 and dpp = dp, both advancing by 40: dp0[ dp .. ]
# with dp = 120 + 40 k; d = so + 40 k; e is the coder's static e[ 50 ]

# dp[ i ] = GSM_ADD( e[ 5 + i ], dpp[ i ] )
@unsafe def upd(c: Nat, +i: U32, +dp: U32, e: Array<U32>, dp0: Array<U32>) -> A2:
  match c:
    case 0n:
      A2{e, dp0}
    case 1n+q:
      upd.e(q, i, dp, dp0, e[(5 + i : U32)])

@unsafe def upd.e(c: Nat, +i: U32, +dp: U32, dp0: Array<U32>, r: Array<U32> & U32) -> A2:
  (e, +x) = r
  upd.d(c, i, dp, x, e, dp0[(dp + i : U32)])

@unsafe def upd.d(c: Nat, +i: U32, +dp: U32, +x: U32, e: Array<U32>, r: Array<U32> & U32) -> A2:
  (dp0, +y) = r
  upd(c, (i + 1 : U32), dp, e, Array.set(U32, dp0, (dp + i : U32), GSM_ADD(x, y)))

# what the four sub-frames use: the tables bitoff (bo), DLB, NRFAC, FAC, the
# state's dp0, e, so and the parameters
type W is Type:
  W{bo: Array<U32>, dlb: Array<U32>, nrfac: Array<U32>, fac: Array<U32>,
    dp0: Array<U32>, e: Array<U32>, so: Array<U32>, prm: Array<U32>}

def sub.end(bo: Array<U32>, dlb: Array<U32>, nrfac: Array<U32>, fac: Array<U32>, so: Array<U32>, prm: Array<U32>, r: A2) -> W:
  A2{e, dp0} = r
  W{bo, dlb, nrfac, fac, dp0, e, so, prm}

def sub.rpe(+k: U32, bo: Array<U32>, dlb: Array<U32>, dp0: Array<U32>, so: Array<U32>, r: R4) -> W:
  R4{e, prm, nrfac, fac} = r
  sub.end(bo, dlb, nrfac, fac, so, prm, upd(40n, 0, (120 + 40 * k : U32), e, dp0))

def sub.lf(+k: U32, bo: Array<U32>, dlb: Array<U32>, nrfac: Array<U32>, fac: Array<U32>, prm: Array<U32>, r: LF) -> W:
  LF{dp0, so, e} = r
  sub.rpe(k, bo, dlb, dp0, so, rpe(k, e, prm, nrfac, fac))

def sub.lt(+k: U32, nrfac: Array<U32>, fac: Array<U32>, e: Array<U32>, prm: Array<U32>, r: Lt) -> W:
  Lt{so, dp0, bo, dlb, +Nc, +bc} = r
  +dp = (120 + 40 * k : U32)
  sub.lf(k, bo, dlb, nrfac, fac, Array.set(U32, Array.set(U32, prm, (8 + k : U32), Nc), (12 + k : U32), bc),
    ltf(40n, 0, BP(bc), (dp - Nc : U32), dp, (40 * k : U32), LF{dp0, so, e}))

# sub-frame k: gsm_enc_Gsm_Long_Term_Predictor, gsm_enc_Gsm_RPE_Encoding, dp's update
def sub(+k: U32, w: W) -> W:
  W{bo, dlb, nrfac, fac, dp0, e, so, prm} = w
  sub.lt(k, nrfac, fac, e, prm, ltp((40 * k : U32), (120 + 40 * k : U32), so, dp0, bo, dlb))

# Frames and runs
# ---------------

# the encoder: the tables, the input (pcm) and output (out) frames, the
# state (S->dp0, u, LARpp, z1, L_z2, mp, j) and the coder's static e
type G is Type:
  G{bo: Array<U32>, dlb: Array<U32>, nrfac: Array<U32>, fac: Array<U32>,
    pcm: Array<U32>, out: Array<U32>, dp0: Array<U32>, u: Array<U32>,
    larpp: Array<U32>, e: Array<U32>, z1: U32, l_z2: U32, mp: U32, j: U32}

def frame.end(+z1: U32, +l_z2: U32, +mp: U32, +j: U32, bo: Array<U32>, dlb: Array<U32>, nrfac: Array<U32>,
              fac: Array<U32>, pcm: Array<U32>, dp0: Array<U32>, u: Array<U32>, larpp: Array<U32>, e: Array<U32>, p: Pk) -> G:
  Pk{prm, out, +o, +acc} = p
  G{bo, dlb, nrfac, fac, pcm, out, dp0, u, larpp, e, z1, l_z2, mp, j}

def frame.sub(+i: U32, +z1: U32, +l_z2: U32, +mp: U32, +j: U32, pcm: Array<U32>, out: Array<U32>,
              u: Array<U32>, larpp: Array<U32>, r: W) -> G:
  W{bo, dlb, nrfac, fac, dp0, e, so, prm} = r
  frame.end(z1, l_z2, mp, j, bo, dlb, nrfac, fac, pcm, dp0, u, larpp, e, pack(Pk{prm, out, (i * 33 : U32), 0}))

def frame.stf(+i: U32, +z1: U32, +l_z2: U32, +mp: U32, +j: U32, bo: Array<U32>, dlb: Array<U32>,
              nrfac: Array<U32>, fac: Array<U32>, pcm: Array<U32>, out: Array<U32>, dp0: Array<U32>,
              e: Array<U32>, r: SF) -> G:
  SF{larpp, u, prm, so} = r
  frame.sub(i, z1, l_z2, mp, (j .^. 1 : U32), pcm, out, u, larpp,
    sub(3, sub(2, sub(1, sub(0, W{bo, dlb, nrfac, fac, dp0, e, so, prm})))))

def frame.lpc(+i: U32, +z1: U32, +l_z2: U32, +mp: U32, +j: U32, dlb: Array<U32>, nrfac: Array<U32>,
              fac: Array<U32>, pcm: Array<U32>, out: Array<U32>, dp0: Array<U32>, u: Array<U32>,
              larpp: Array<U32>, e: Array<U32>, r: LP) -> G:
  LP{so, prm, bo} = r
  frame.stf(i, z1, l_z2, mp, j, bo, dlb, nrfac, fac, pcm, out, dp0, e, stf(j, larpp, u, prm, so))

def frame.pre(+i: U32, +j: U32, bo: Array<U32>, dlb: Array<U32>, nrfac: Array<U32>, fac: Array<U32>,
              out: Array<U32>, dp0: Array<U32>, u: Array<U32>, larpp: Array<U32>, e: Array<U32>, r: Pre) -> G:
  Pre{pcm, so, +z1, +l_z2, +mp} = r
  frame.lpc(i, z1, l_z2, mp, j, dlb, nrfac, fac, pcm, out, dp0, u, larpp, e, lpc(so, Array.new(U32, 7n, 0), bo))

# gsm_enc_encode( S, pcm frame f, output frame i ): so[ 160 ] is the coder's
# local array, prm its parameters (encode's locals)
def frame(+i: U32, +f: U32, g: G) -> G:
  G{bo, dlb, nrfac, fac, pcm, out, dp0, u, larpp, e, +z1, +l_z2, +mp, +j} = g
  frame.pre(i, j, bo, dlb, nrfac, fac, out, dp0, u, larpp, e,
    pre(160n, (f * 160 : U32), 0, z1, l_z2, mp, pcm, Array.new(U32, 8n, 0)))

# run k: frame i is pcm frame (i + k) % 20
def frames(c: Nat, +i: U32, +k: U32, g: G) -> G:
  match c:
    case 0n:
      g
    case 1n+q:
      frames(q, (i + 1 : U32), k, frame(i, ((i + k) % 20 : U32), g))

# gsm_enc_create: the state zeroed
def reset(g: G) -> G:
  G{bo, dlb, nrfac, fac, pcm, out, dp0, u, larpp, e, +z1, +l_z2, +mp, +j} = g
  G{bo, dlb, nrfac, fac, pcm, out, zeros(280n, 0, dp0), zeros(8n, 0, u), zeros(16n, 0, larpp), e, 0, 0, 0, 0}

# FNV-1a over c bytes from at
@unsafe def fnv(c: Nat, +at: U32, +h: U32, a: Array<U32>) -> EA:
  match c:
    case 0n:
      EA{a, h}
    case 1n+q:
      fnv.at(q, at, h, a[at])

@unsafe def fnv.at(c: Nat, +at: U32, +h: U32, r: Array<U32> & U32) -> EA:
  (a, +x) = r
  fnv(c, (at + 1 : U32), ((h .^. x) * 16777619 : U32), a)

@unsafe def runs(n: Nat, +k: U32, +h: U32, g: G) -> U32:
  match n:
    case 0n:
      h
    case 1n+q:
      runs.h(q, k, h, frames(20n, 0, k, reset(g)))

@unsafe def runs.h(n: Nat, +k: U32, +h: U32, g: G) -> U32:
  G{bo, dlb, nrfac, fac, pcm, out, dp0, u, larpp, e, +z1, +l_z2, +mp, +j} = g
  runs.n(n, k, bo, dlb, nrfac, fac, pcm, dp0, u, larpp, e, fnv(660n, 0, h, out))

@unsafe def runs.n(n: Nat, +k: U32, bo: Array<U32>, dlb: Array<U32>, nrfac: Array<U32>, fac: Array<U32>,
                   pcm: Array<U32>, dp0: Array<U32>, u: Array<U32>, larpp: Array<U32>, e: Array<U32>, r: EA) -> U32:
  EA{out, +h} = r
  runs(n, (k + 1 : U32), h, G{bo, dlb, nrfac, fac, pcm, out, dp0, u, larpp, e, 0, 0, 0, 0})

# The input
# ---------

def hex(+c: U32) -> U32:
  Bool.pick(U32, U32.is_lt(c, 58), (c - 48 : U32), (c - 87 : U32))

# four hex digits a short, into a from slot i
def load4(s: String, +i: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SCon{c0, SCon{c1, SCon{c2, SCon{c3, t}}}}:
      +x = ((hex(Char.to_u32(c0)) << 12n) .|. (hex(Char.to_u32(c1)) << 8n) .|. (hex(Char.to_u32(c2)) << 4n) .|. hex(Char.to_u32(c3)) : U32)
      load4(t, (i + 1 : U32), Array.set(U32, a, i, word(x)))
    case s:
      a

# a digit a value, into a from slot i
def load1(s: String, +i: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SCon{c, t}:
      load1(t, (i + 1 : U32), Array.set(U32, a, i, (Char.to_u32(c) - 48 : U32)))
    case SNil{}:
      a

def loadl(xs: List<U32>, +i: U32, a: Array<U32>) -> Array<U32>:
  match xs:
    case []:
      a
    case x <> t:
      loadl(t, (i + 1 : U32), Array.set(U32, a, i, x))

def input() -> G:
  G{load1(bitoff(), 0, Array.new(U32, 8n, 0)),
    loadl([6554, 16384, 26214, 32767], 0, Array.new(U32, 2n, 0)),
    loadl([29128, 26215, 23832, 21846, 20165, 18725, 17476, 16384], 0, Array.new(U32, 3n, 0)),
    loadl([18431, 20479, 22527, 24575, 26623, 28671, 30719, 32767], 0, Array.new(U32, 3n, 0)),
    load4(pcmdata(), 0, Array.new(U32, 12n, 0)), Array.new(U32, 10n, 0),
    Array.new(U32, 9n, 0), Array.new(U32, 3n, 0), Array.new(U32, 4n, 0), Array.new(U32, 6n, 0), 0, 0, 0, 0}

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 2166136261, input()))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(6400n, List.length(&1, String, args))))
