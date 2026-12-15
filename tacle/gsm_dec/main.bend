# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's gsm_dec (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/gsm_dec/gsm_dec.c and its headers): the GSM 06.10 full
# rate (RPE-LTP, 13 kbit/s) speech decoder by Jutta Degener and Carsten
# Bormann, Technische Universitaet Berlin, from MediaBench; deviations in
# tacle/README.md.
# Licence: MIT for this port; the program it ports is
# Copyright 1992, 1993, 1994 by Jutta Degener and Carsten Bormann,
# Technische Universitaet Berlin. Any use of this software is permitted
# provided that this notice is not removed and that neither the authors nor
# the Technische Universitaet Berlin are deemed to have made any
# representations as to the suitability of this software for any purpose nor
# are held responsible for any defects of this software. THERE IS ABSOLUTELY
# NO WARRANTY FOR THIS SOFTWARE. (LICENSES/tacle-gsm_dec-Degener-Bormann)
#
# gsm_dec: GSM 06.10 decoding of TACLeBench's 20 frames (33 bytes each) into
# 20 x 160 samples, RUNS times: each frame's bits are unpacked into its
# parameters (8 log area ratios; per 40-sample subframe the LTP lag and gain,
# the RPE grid position, block maximum and 13 pulses), then the RPE pulses
# are inverse-quantized onto the grid, the long-term synthesis filter adds
# the lagged past residual (120-sample history), the short-term synthesis
# lattice filter (8 reflection coefficients interpolated from the log area
# ratios) makes the signal, and the deemphasis postprocessing scales it, all
# in saturating 16-bit fixed point. Run k decodes frame (i + k) mod 20 into
# output slot i, from a fresh decoder state; the output buffer carries over
# from run to run (the decoder leaves 4 of each frame's samples as they
# were: TACLeBench's pcmdata first). The C's arrays (the state's dp0, LARpp
# and v, the tables, the input and output buffers, the decoder's local
# arrays) are one Array<U32> at fixed offsets; the state's scalars a record
# G. C words (short) and longs are U32s in two's complement, every word
# store sign-extended from 16 bits. Prints the run count and a hash of the
# whole output buffer after every run, h = h * 31 + sample. RUNS is 20,000
# times the number of command-line words (1 with no arguments).

import Base

# C ints and words (short) in a U32 (two's complement)
# ----------------------------------------------------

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

# a >> n (arithmetic; SASR)
def I32.asr(+a: U32, +n: Nat) -> U32:
  Bool.pick(U32, I32.is_neg(a), U32.not(U32.shrn(U32.not(a), n)), U32.shrn(a, n))

def neg(+a: U32) -> U32:
  (0 - a : U32)

# (word) x: the low 16 bits, sign-extended
def s16(+x: U32) -> U32:
  (((x .&. 65535) .^. 32768) - 32768 : U32)

def MIN_WORD() -> U32:
  4294934528

def MAX_WORD() -> U32:
  32767

# add.h
# -----

# GSM_ADD ("nonportable, but faster"): a + b saturated to a word
def gsm.add(+a: U32, +b: U32) -> U32:
  +l = (a + b : U32)
  Bool.pick(U32, U32.is_gt((l + 32768 : U32), 65535), Bool.pick(U32, I32.is_gt(l, 0), MAX_WORD(), MIN_WORD()), l)

# GSM_SUB
def gsm.sub(+a: U32, +b: U32) -> U32:
  +l = (a - b : U32)
  Bool.pick(U32, I32.is_ge(l, MAX_WORD()), MAX_WORD(), Bool.pick(U32, I32.is_le(l, MIN_WORD()), MIN_WORD(), l))

# GSM_MULT_R
def mult_r(+a: U32, +b: U32) -> U32:
  I32.asr(((a * b) + 16384 : U32), 15n)

def saturate(+x: U32) -> U32:
  Bool.pick(U32, I32.is_lt(x, MIN_WORD()), MIN_WORD(), Bool.pick(U32, I32.is_gt(x, MAX_WORD()), MAX_WORD(), x))

# gsm_dec_sub
def dec.sub(+a: U32, +b: U32) -> U32:
  s16(saturate((a - b : U32)))

def asr.d(neg_: Bool, +a: U32, +n: U32) -> U32:
  match neg_:
    case True{}:
      s16((a << U32.to_nat(neg(n)) : U32))
    case False{}:
      s16(I32.asr(a, U32.to_nat(n)))

def asr.b(lo: Bool, +a: U32, +n: U32) -> U32:
  match lo:
    case True{}:
      0
    case False{}:
      asr.d(I32.is_lt(n, 0), a, n)

def asr.a(hi: Bool, +a: U32, +n: U32) -> U32:
  match hi:
    case True{}:
      neg(Bool.to_u32(I32.is_lt(a, 0)))
    case False{}:
      asr.b(I32.is_le(n, neg(16)), a, n)

# gsm_dec_asr
def gsm.asr(+a: U32, +n: U32) -> U32:
  asr.a(I32.is_ge(n, 16), a, n)

def asl.d(neg_: Bool, +a: U32, +n: U32) -> U32:
  match neg_:
    case True{}:
      gsm.asr(a, neg(n))
    case False{}:
      s16((a << U32.to_nat(n) : U32))

def asl.b(lo: Bool, +a: U32, +n: U32) -> U32:
  match lo:
    case True{}:
      neg(Bool.to_u32(I32.is_lt(a, 0)))
    case False{}:
      asl.d(I32.is_lt(n, 0), a, n)

def asl.a(hi: Bool, +a: U32, +n: U32) -> U32:
  match hi:
    case True{}:
      0
    case False{}:
      asl.b(I32.is_le(n, neg(16)), a, n)

# gsm_dec_asl
def gsm.asl(+a: U32, +n: U32) -> U32:
  asl.a(I32.is_ge(n, 16), a, n)

# The C's arrays, at their offsets in one Array<U32> (8192 slots)
# ---------------------------------------------------------------

# gsm_dec_pcmdata: 20 x 160 output samples
def PCM() -> U32:
  0
# gsm_dec_gsmdata: 20 x 33 input bytes
def GSM() -> U32:
  3200
# the state's dp0[280], LARpp[2][8] and v[9]
def DP0() -> U32:
  3872
def LARPP() -> U32:
  4160
def V() -> U32:
  4176
# the tables gsm_dec_FAC and gsm_dec_QLB
def FAC() -> U32:
  4192
def QLB() -> U32:
  4200
# gsm_dec_decode's LARc[8], Nc[4], Mc[4], bc[4], xmaxc[4], xmc[52]
def LARC() -> U32:
  4208
def NC() -> U32:
  4216
def MC() -> U32:
  4220
def BC() -> U32:
  4224
def XMAXC() -> U32:
  4228
def XMC() -> U32:
  4232
# gsm_dec_Decoder's erp[40] and wt[160]; the LARp[8] of
# gsm_dec_Short_Term_Synthesis_Filter; the xMp[13] of gsm_dec_RPE_Decoding
def ERP() -> U32:
  4288
def WT() -> U32:
  4336
def LARP() -> U32:
  4496
def XMP() -> U32:
  4504

# the decoder state's scalars: j, nrp, msr
type G is Data:
  G{j: U32, nrp: U32, msr: U32}

# m[to] = m[from]
def move.at(+to: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +v) = r
  Array.set(U32, m, to, v)

def move(+from: U32, +to: U32, m: Array<U32>) -> Array<U32>:
  move.at(to, m[from])

# m[to + i] = m[from + i], i < c
@unsafe def copy(c: Nat, +from: U32, +to: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      copy(n, (from + 1 : U32), (to + 1 : U32), move(from, to, m))

# m[e + i] = 0, i < c
@unsafe def zeros(c: Nat, +e: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      zeros(n, (e + 1 : U32), Array.set(U32, m, e, 0))

# Unpacking a frame (gsm_dec_decode)
# ----------------------------------

# m[dst] = ((m[src] >> sh) & mask) << ls
def put.at(+sh: Nat, +mask: U32, +ls: Nat, +dst: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +b) = r
  Array.set(U32, m, dst, (((b >> sh) .&. mask) << ls : U32))

def put(+src: U32, +sh: Nat, +mask: U32, +ls: Nat, +dst: U32, m: Array<U32>) -> Array<U32>:
  put.at(sh, mask, ls, dst, m[src])

# m[dst] |= ((m[src] >> sh) & mask) << ls
def orr.d(+v: U32, +dst: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  Array.set(U32, m, dst, (x .|. v : U32))

def orr.at(+sh: Nat, +mask: U32, +ls: Nat, +dst: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +b) = r
  orr.d((((b >> sh) .&. mask) << ls : U32), dst, m[dst])

def orr(+src: U32, +sh: Nat, +mask: U32, +ls: Nat, +dst: U32, m: Array<U32>) -> Array<U32>:
  orr.at(sh, mask, ls, dst, m[src])

# the frame at c into LARc, Nc, bc, Mc, xmaxc and xmc (after the magic
# number check), one statement per statement of the C
def unpack(+c: U32, m: Array<U32>) -> Array<U32>:
  m = put((c + 0 : U32), 0n, 15, 2n, (LARC() + 0 : U32), m)
  m = orr((c + 1 : U32), 6n, 3, 0n, (LARC() + 0 : U32), m)
  m = put((c + 1 : U32), 0n, 63, 0n, (LARC() + 1 : U32), m)
  m = put((c + 2 : U32), 3n, 31, 0n, (LARC() + 2 : U32), m)
  m = put((c + 2 : U32), 0n, 7, 2n, (LARC() + 3 : U32), m)
  m = orr((c + 3 : U32), 6n, 3, 0n, (LARC() + 3 : U32), m)
  m = put((c + 3 : U32), 2n, 15, 0n, (LARC() + 4 : U32), m)
  m = put((c + 3 : U32), 0n, 3, 2n, (LARC() + 5 : U32), m)
  m = orr((c + 4 : U32), 6n, 3, 0n, (LARC() + 5 : U32), m)
  m = put((c + 4 : U32), 3n, 7, 0n, (LARC() + 6 : U32), m)
  m = put((c + 4 : U32), 0n, 7, 0n, (LARC() + 7 : U32), m)
  m = put((c + 5 : U32), 1n, 127, 0n, (NC() + 0 : U32), m)
  m = put((c + 5 : U32), 0n, 1, 1n, (BC() + 0 : U32), m)
  m = orr((c + 6 : U32), 7n, 1, 0n, (BC() + 0 : U32), m)
  m = put((c + 6 : U32), 5n, 3, 0n, (MC() + 0 : U32), m)
  m = put((c + 6 : U32), 0n, 31, 1n, (XMAXC() + 0 : U32), m)
  m = orr((c + 7 : U32), 7n, 1, 0n, (XMAXC() + 0 : U32), m)
  m = put((c + 7 : U32), 4n, 7, 0n, (XMC() + 0 : U32), m)
  m = put((c + 7 : U32), 1n, 7, 0n, (XMC() + 1 : U32), m)
  m = put((c + 7 : U32), 0n, 1, 2n, (XMC() + 2 : U32), m)
  m = orr((c + 8 : U32), 6n, 3, 0n, (XMC() + 2 : U32), m)
  m = put((c + 8 : U32), 3n, 7, 0n, (XMC() + 3 : U32), m)
  m = put((c + 8 : U32), 0n, 7, 0n, (XMC() + 4 : U32), m)
  m = put((c + 9 : U32), 5n, 7, 0n, (XMC() + 5 : U32), m)
  m = put((c + 9 : U32), 2n, 7, 0n, (XMC() + 6 : U32), m)
  m = put((c + 9 : U32), 0n, 3, 1n, (XMC() + 7 : U32), m)
  m = orr((c + 10 : U32), 7n, 1, 0n, (XMC() + 7 : U32), m)
  m = put((c + 10 : U32), 4n, 7, 0n, (XMC() + 8 : U32), m)
  m = put((c + 10 : U32), 1n, 7, 0n, (XMC() + 9 : U32), m)
  m = put((c + 10 : U32), 0n, 1, 2n, (XMC() + 10 : U32), m)
  m = orr((c + 11 : U32), 6n, 3, 0n, (XMC() + 10 : U32), m)
  m = put((c + 11 : U32), 3n, 7, 0n, (XMC() + 11 : U32), m)
  m = put((c + 11 : U32), 0n, 7, 0n, (XMC() + 12 : U32), m)
  m = put((c + 12 : U32), 1n, 127, 0n, (NC() + 1 : U32), m)
  m = put((c + 12 : U32), 0n, 1, 1n, (BC() + 1 : U32), m)
  m = orr((c + 13 : U32), 7n, 1, 0n, (BC() + 1 : U32), m)
  m = put((c + 13 : U32), 5n, 3, 0n, (MC() + 1 : U32), m)
  m = put((c + 13 : U32), 0n, 31, 1n, (XMAXC() + 1 : U32), m)
  m = orr((c + 14 : U32), 7n, 1, 0n, (XMAXC() + 1 : U32), m)
  m = put((c + 14 : U32), 4n, 7, 0n, (XMC() + 13 : U32), m)
  m = put((c + 14 : U32), 1n, 7, 0n, (XMC() + 14 : U32), m)
  m = put((c + 14 : U32), 0n, 1, 2n, (XMC() + 15 : U32), m)
  m = orr((c + 15 : U32), 6n, 3, 0n, (XMC() + 15 : U32), m)
  m = put((c + 15 : U32), 3n, 7, 0n, (XMC() + 16 : U32), m)
  m = put((c + 15 : U32), 0n, 7, 0n, (XMC() + 17 : U32), m)
  m = put((c + 16 : U32), 5n, 7, 0n, (XMC() + 18 : U32), m)
  m = put((c + 16 : U32), 2n, 7, 0n, (XMC() + 19 : U32), m)
  m = put((c + 16 : U32), 0n, 3, 1n, (XMC() + 20 : U32), m)
  m = orr((c + 17 : U32), 7n, 1, 0n, (XMC() + 20 : U32), m)
  m = put((c + 17 : U32), 4n, 7, 0n, (XMC() + 21 : U32), m)
  m = put((c + 17 : U32), 1n, 7, 0n, (XMC() + 22 : U32), m)
  m = put((c + 17 : U32), 0n, 1, 2n, (XMC() + 23 : U32), m)
  m = orr((c + 18 : U32), 6n, 3, 0n, (XMC() + 23 : U32), m)
  m = put((c + 18 : U32), 3n, 7, 0n, (XMC() + 24 : U32), m)
  m = put((c + 18 : U32), 0n, 7, 0n, (XMC() + 25 : U32), m)
  m = put((c + 19 : U32), 1n, 127, 0n, (NC() + 2 : U32), m)
  m = put((c + 19 : U32), 0n, 1, 1n, (BC() + 2 : U32), m)
  m = orr((c + 20 : U32), 7n, 1, 0n, (BC() + 2 : U32), m)
  m = put((c + 20 : U32), 5n, 3, 0n, (MC() + 2 : U32), m)
  m = put((c + 20 : U32), 0n, 31, 1n, (XMAXC() + 2 : U32), m)
  m = orr((c + 21 : U32), 7n, 1, 0n, (XMAXC() + 2 : U32), m)
  m = put((c + 21 : U32), 4n, 7, 0n, (XMC() + 26 : U32), m)
  m = put((c + 21 : U32), 1n, 7, 0n, (XMC() + 27 : U32), m)
  m = put((c + 21 : U32), 0n, 1, 2n, (XMC() + 28 : U32), m)
  m = orr((c + 22 : U32), 6n, 3, 0n, (XMC() + 28 : U32), m)
  m = put((c + 22 : U32), 3n, 7, 0n, (XMC() + 29 : U32), m)
  m = put((c + 22 : U32), 0n, 7, 0n, (XMC() + 30 : U32), m)
  m = put((c + 23 : U32), 5n, 7, 0n, (XMC() + 31 : U32), m)
  m = put((c + 23 : U32), 2n, 7, 0n, (XMC() + 32 : U32), m)
  m = put((c + 23 : U32), 0n, 3, 1n, (XMC() + 33 : U32), m)
  m = orr((c + 24 : U32), 7n, 1, 0n, (XMC() + 33 : U32), m)
  m = put((c + 24 : U32), 4n, 7, 0n, (XMC() + 34 : U32), m)
  m = put((c + 24 : U32), 1n, 7, 0n, (XMC() + 35 : U32), m)
  m = put((c + 24 : U32), 0n, 1, 2n, (XMC() + 36 : U32), m)
  m = orr((c + 25 : U32), 6n, 3, 0n, (XMC() + 36 : U32), m)
  m = put((c + 25 : U32), 3n, 7, 0n, (XMC() + 37 : U32), m)
  m = put((c + 25 : U32), 0n, 7, 0n, (XMC() + 38 : U32), m)
  m = put((c + 26 : U32), 1n, 127, 0n, (NC() + 3 : U32), m)
  m = put((c + 26 : U32), 0n, 1, 1n, (BC() + 3 : U32), m)
  m = orr((c + 27 : U32), 7n, 1, 0n, (BC() + 3 : U32), m)
  m = put((c + 27 : U32), 5n, 3, 0n, (MC() + 3 : U32), m)
  m = put((c + 27 : U32), 0n, 31, 1n, (XMAXC() + 3 : U32), m)
  m = orr((c + 28 : U32), 7n, 1, 0n, (XMAXC() + 3 : U32), m)
  m = put((c + 28 : U32), 4n, 7, 0n, (XMC() + 39 : U32), m)
  m = put((c + 28 : U32), 1n, 7, 0n, (XMC() + 40 : U32), m)
  m = put((c + 28 : U32), 0n, 1, 2n, (XMC() + 41 : U32), m)
  m = orr((c + 29 : U32), 6n, 3, 0n, (XMC() + 41 : U32), m)
  m = put((c + 29 : U32), 3n, 7, 0n, (XMC() + 42 : U32), m)
  m = put((c + 29 : U32), 0n, 7, 0n, (XMC() + 43 : U32), m)
  m = put((c + 30 : U32), 5n, 7, 0n, (XMC() + 44 : U32), m)
  m = put((c + 30 : U32), 2n, 7, 0n, (XMC() + 45 : U32), m)
  m = put((c + 30 : U32), 0n, 3, 1n, (XMC() + 46 : U32), m)
  m = orr((c + 31 : U32), 7n, 1, 0n, (XMC() + 46 : U32), m)
  m = put((c + 31 : U32), 4n, 7, 0n, (XMC() + 47 : U32), m)
  m = put((c + 31 : U32), 1n, 7, 0n, (XMC() + 48 : U32), m)
  m = put((c + 31 : U32), 0n, 1, 2n, (XMC() + 49 : U32), m)
  m = orr((c + 32 : U32), 6n, 3, 0n, (XMC() + 49 : U32), m)
  m = put((c + 32 : U32), 3n, 7, 0n, (XMC() + 50 : U32), m)
  m = put((c + 32 : U32), 0n, 7, 0n, (XMC() + 51 : U32), m)
  m

# 4.2.8: gsm_dec_Decoding_of_the_coded_Log_Area_Ratios (the C's STEP macro)
# --------------------------------------------------------------------------

def lar.at(+b: U32, +mic: U32, +inva: U32, +dst: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  +t1 = s16((gsm.add(x, mic) << 10n : U32))
  +t2 = s16(gsm.sub(t1, (b << 1n : U32)))
  +t3 = s16(mult_r(inva, t2))
  Array.set(U32, m, dst, s16(gsm.add(t3, t3)))

# STEP(B, MIC, INVA) for LARc[i] into LARpp[i]
def lar.step(+i: U32, +b: U32, +mic: U32, +inva: U32, +pp: U32, m: Array<U32>) -> Array<U32>:
  lar.at(b, mic, inva, (pp + i : U32), m[(LARC() + i : U32)])

def decode_lar(+pp: U32, m: Array<U32>) -> Array<U32>:
  m = lar.step(0, 0, neg(32), 13107, pp, m)
  m = lar.step(1, 0, neg(32), 13107, pp, m)
  m = lar.step(2, 2048, neg(16), 13107, pp, m)
  m = lar.step(3, 2560, neg(16), 13107, pp, m)
  m = lar.step(4, 94, neg(8), 19223, pp, m)
  m = lar.step(5, 1792, neg(8), 17476, pp, m)
  m = lar.step(6, 341, neg(4), 31454, pp, m)
  lar.step(7, 1144, neg(4), 29708, pp, m)

# 4.2.9: interpolation of the LARs, and LARp to rp
# ------------------------------------------------

# Coefficients_0_12
def co.c0_12(+a: U32, +b: U32) -> U32:
  +t = s16(gsm.add(I32.asr(a, 2n), I32.asr(b, 2n)))
  s16(gsm.add(t, I32.asr(a, 1n)))

# Coefficients_13_26
def co.c13_26(+a: U32, +b: U32) -> U32:
  s16(gsm.add(I32.asr(a, 1n), I32.asr(b, 1n)))

# Coefficients_27_39
def co.c27_39(+a: U32, +b: U32) -> U32:
  +t = s16(gsm.add(I32.asr(a, 2n), I32.asr(b, 2n)))
  s16(gsm.add(t, I32.asr(b, 1n)))

# LARp[i] = co.0_12(LARpp_j_1[i], LARpp_j[i]), i < 8 (Coefficients_0_12)
@unsafe def coef.c0_12.b(n: Nat, +j1: U32, +j: U32, +p: U32, +a: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +b) = r
  coef.c0_12(n, (j1 + 1 : U32), (j + 1 : U32), (p + 1 : U32), Array.set(U32, m, p, co.c0_12(a, b)))

@unsafe def coef.c0_12.a(n: Nat, +j1: U32, +j: U32, +p: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +a) = r
  coef.c0_12.b(n, j1, j, p, a, m[j])

@unsafe def coef.c0_12(c: Nat, +j1: U32, +j: U32, +p: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      coef.c0_12.a(n, j1, j, p, m[j1])

# LARp[i] = co.13_26(LARpp_j_1[i], LARpp_j[i]), i < 8 (Coefficients_13_26)
@unsafe def coef.c13_26.b(n: Nat, +j1: U32, +j: U32, +p: U32, +a: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +b) = r
  coef.c13_26(n, (j1 + 1 : U32), (j + 1 : U32), (p + 1 : U32), Array.set(U32, m, p, co.c13_26(a, b)))

@unsafe def coef.c13_26.a(n: Nat, +j1: U32, +j: U32, +p: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +a) = r
  coef.c13_26.b(n, j1, j, p, a, m[j])

@unsafe def coef.c13_26(c: Nat, +j1: U32, +j: U32, +p: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      coef.c13_26.a(n, j1, j, p, m[j1])

# LARp[i] = co.27_39(LARpp_j_1[i], LARpp_j[i]), i < 8 (Coefficients_27_39)
@unsafe def coef.c27_39.b(n: Nat, +j1: U32, +j: U32, +p: U32, +a: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +b) = r
  coef.c27_39(n, (j1 + 1 : U32), (j + 1 : U32), (p + 1 : U32), Array.set(U32, m, p, co.c27_39(a, b)))

@unsafe def coef.c27_39.a(n: Nat, +j1: U32, +j: U32, +p: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +a) = r
  coef.c27_39.b(n, j1, j, p, a, m[j])

@unsafe def coef.c27_39(c: Nat, +j1: U32, +j: U32, +p: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      coef.c27_39.a(n, j1, j, p, m[j1])

def rp.mag(+t: U32) -> U32:
  Bool.pick(U32, I32.is_lt(t, 11059), (t << 1n : U32),
    Bool.pick(U32, I32.is_lt(t, 20070), (t + 11059 : U32), gsm.add(I32.asr(t, 2n), 26112)))

def rp.val(+x: U32) -> U32:
  Bool.pick(U32, I32.is_lt(x, 0),
    s16(neg(rp.mag(Bool.pick(U32, U32.is_eq(x, MIN_WORD()), MAX_WORD(), s16(neg(x)))))),
    s16(rp.mag(x)))

# gsm_dec_LARp_to_rp
@unsafe def rp(c: Nat, +p: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      rp.at(n, p, m[p])

@unsafe def rp.at(n: Nat, +p: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +x) = r
  rp(n, (p + 1 : U32), Array.set(U32, m, p, rp.val(x)))

# gsm_dec_Short_term_synthesis_filtering
# --------------------------------------

# tmp1 == MIN_WORD && tmp2 == MIN_WORD ? MAX_WORD : 0x0FFFF & ((tmp1 * tmp2 + 16384) >> 15)
def mr16(+a: U32, +b: U32) -> U32:
  Bool.pick(U32, U32.is_eq(a, MIN_WORD()) && U32.is_eq(b, MIN_WORD()), MAX_WORD(),
    s16((I32.asr(((a * b) + 16384 : U32), 15n) .&. 65535 : U32)))

@unsafe def lat.v(n: Nat, +i: U32, +sri: U32, +t1: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +vi) = r
  +sri2 = s16(gsm.sub(sri, mr16(t1, vi)))
  lat(n, (i - 1 : U32), sri2, Array.set(U32, m, (V() + i + 1 : U32), s16(gsm.add(vi, mr16(t1, sri2)))))

@unsafe def lat.r(n: Nat, +i: U32, +sri: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +t1) = r
  lat.v(n, i, sri, t1, m[(V() + i : U32)])

# the lattice: i from 7 down to 0
@unsafe def lat(c: Nat, +i: U32, +sri: U32, m: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (m, sri)
    case 1n+n:
      lat.r(n, i, sri, m[(LARP() + i : U32)])

@unsafe def synth.o(n: Nat, +w: U32, +s: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +sri) = r
  m = Array.set(U32, m, V(), sri)
  synth(n, (w + 1 : U32), (s + 1 : U32), Array.set(U32, m, s, sri))

@unsafe def synth.w(n: Nat, +w: U32, +s: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +sri) = r
  synth.o(n, w, s, lat(8n, 7, sri, m))

# while (--k): sr[s] = v[0] = the lattice on wt[w]
@unsafe def synth(c: Nat, +w: U32, +s: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      synth.w(n, w, s, m[w])

@unsafe def synthesis(+k: U32, +w: U32, +s: U32, m: Array<U32>) -> Array<U32>:
  synth(U32.to_nat((k - 1 : U32)), w, s, m)

# gsm_dec_Short_Term_Synthesis_Filter: S->j toggles, LARpp[old j] gets the
# new LARs, LARpp[new j] holds the previous frame's
@unsafe def short_term(+jo: U32, +s: U32, m: Array<U32>) -> Array<U32>:
  +pj = (LARPP() + (8 * jo) : U32)
  +pj1 = (LARPP() + (8 * (jo .^. 1)) : U32)
  m = decode_lar(pj, m)
  m = coef.c0_12(8n, pj1, pj, LARP(), m)
  m = rp(8n, LARP(), m)
  m = synthesis(13, WT(), s, m)
  m = coef.c13_26(8n, pj1, pj, LARP(), m)
  m = rp(8n, LARP(), m)
  m = synthesis(14, (WT() + 13 : U32), (s + 13 : U32), m)
  m = coef.c27_39(8n, pj1, pj, LARP(), m)
  m = rp(8n, LARP(), m)
  m = synthesis(13, (WT() + 27 : U32), (s + 27 : U32), m)
  m = copy(8n, pj, LARP(), m)
  m = rp(8n, LARP(), m)
  synthesis(120, (WT() + 40 : U32), (s + 40 : U32), m)

# 4.3.2: gsm_dec_Long_Term_Synthesis_Filtering (drp = dp0 + 120)
# --------------------------------------------------------------

@unsafe def lt.e(n: Nat, +k: U32, +nr: U32, +brp: U32, +drpp: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +e) = r
  lt.loop(n, (k + 1 : U32), nr, brp, Array.set(U32, m, (DP0() + 120 + k : U32), s16(gsm.add(e, drpp))))

@unsafe def lt.d(n: Nat, +k: U32, +nr: U32, +brp: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +d) = r
  lt.e(n, k, nr, brp, s16(mult_r(brp, d)), m[(ERP() + k : U32)])

# drp[k] = erp[k] + brp * drp[k - Nr], k < 40
@unsafe def lt.loop(c: Nat, +k: U32, +nr: U32, +brp: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      lt.d(n, k, nr, brp, m[(DP0() + 120 + k - nr : U32)])

@unsafe def lt.b(+nr: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +brp) = r
  m = lt.loop(40n, 0, nr, brp, m)
  (copy(120n, (DP0() + 40 : U32), DP0(), m), nr)

# answers the new nrp
@unsafe def long_term(+ncr: U32, +bcr: U32, +nrp: U32, m: Array<U32>) -> Array<U32> & U32:
  +nr = Bool.pick(U32, I32.is_lt(ncr, 40) || I32.is_gt(ncr, 120), nrp, ncr)
  lt.b(nr, m[(QLB() + bcr : U32)])

# 4.2.15 - 4.2.17: RPE decoding
# -----------------------------

type EM is Data:
  EM{exp: U32, mant: U32}

@unsafe def em.at(c: Bool, +mant: U32, +exp: U32) -> EM:
  match c:
    case True{}:
      em.loop(s16(((mant << 1n) .|. 1 : U32)), s16((exp - 1 : U32)))
    case False{}:
      EM{exp, s16((mant - 8 : U32))}

@unsafe def em.loop(+mant: U32, +exp: U32) -> EM:
  em.at(I32.is_le(mant, 7), mant, exp)

@unsafe def em.zero(z: Bool, +mant: U32, +exp: U32) -> EM:
  match z:
    case True{}:
      EM{neg(4), 7}
    case False{}:
      em.loop(mant, exp)

# gsm_dec_APCM_quantization_xmaxc_to_exp_mant
@unsafe def xmaxc_to_exp_mant(+xmaxc: U32) -> EM:
  +exp = Bool.pick(U32, I32.is_gt(xmaxc, 15), s16((I32.asr(xmaxc, 3n) - 1 : U32)), 0)
  +mant = s16((xmaxc - (exp << 3n) : U32))
  em.zero(U32.is_eq(mant, 0), mant, exp)

@unsafe def iq.at(n: Nat, +x: U32, +p: U32, +t1: U32, +t2: U32, +t3: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +xm) = r
  +t = s16(((xm << 1n) - 7 : U32))
  +ta = s16((t << 12n : U32))
  +tb = s16(mult_r(t1, ta))
  +tc = s16(gsm.add(tb, t3))
  iq.loop(n, (x + 1 : U32), (p + 1 : U32), t1, t2, t3, Array.set(U32, m, p, gsm.asr(tc, t2)))

@unsafe def iq.loop(c: Nat, +x: U32, +p: U32, +t1: U32, +t2: U32, +t3: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      iq.at(n, x, p, t1, t2, t3, m[x])

@unsafe def iq.fac(+x: U32, +exp: U32, r: Array<U32> & U32) -> Array<U32>:
  (m, +t1) = r
  +t2 = dec.sub(6, exp)
  +t3 = gsm.asl(1, dec.sub(t2, 1))
  iq.loop(13n, x, XMP(), t1, t2, t3, m)

# gsm_dec_APCM_inverse_quantization: xMc (at x) into xMp
@unsafe def inverse_quantization(+x: U32, em: EM, m: Array<U32>) -> Array<U32>:
  EM{+exp, +mant} = em
  iq.fac(x, exp, m[(FAC() + mant : U32)])

# twelve times: ep = 0, 0, xMp[x]
@unsafe def grid.loop(c: Nat, +e: U32, +x: U32, m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+n:
      m = Array.set(U32, m, e, 0)
      m = Array.set(U32, m, (e + 1 : U32), 0)
      grid.loop(n, (e + 3 : U32), (x + 1 : U32), move(x, (e + 2 : U32), m))

# gsm_dec_RPE_grid_positioning: Mc zeros and xMp[0] (the C's switch, its
# cases falling through), 12 times 0, 0, xMp[i], then zeros while ++Mc < 4
@unsafe def grid(+mc: U32, m: Array<U32>) -> Array<U32>:
  m = zeros(U32.to_nat(mc), ERP(), m)
  m = move(XMP(), (ERP() + mc : U32), m)
  m = grid.loop(12n, (ERP() + mc + 1 : U32), (XMP() + 1 : U32), m)
  zeros(U32.to_nat((3 - mc : U32)), (ERP() + mc + 37 : U32), m)

# gsm_dec_Decoder
# ---------------

@unsafe def sub.e(n: Nat, +j: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +nrp) = r
  sub.loop(n, (j + 1 : U32), nrp, copy(40n, (DP0() + 120 : U32), (WT() + (40 * j) : U32), m))

@unsafe def sub.d(n: Nat, +j: U32, +nrp: U32, +ncr: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +bcr) = r
  sub.e(n, j, long_term(ncr, bcr, nrp, m))

@unsafe def sub.c(n: Nat, +j: U32, +nrp: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +ncr) = r
  sub.d(n, j, nrp, ncr, m[(BC() + j : U32)])

# gsm_dec_RPE_Decoding, then Long_Term_Synthesis_Filtering
@unsafe def sub.b(n: Nat, +j: U32, +nrp: U32, +xmaxc: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +mc) = r
  m = grid(mc, inverse_quantization((XMC() + (13 * j) : U32), xmaxc_to_exp_mant(xmaxc), m))
  sub.c(n, j, nrp, m[(NC() + j : U32)])

@unsafe def sub.a(n: Nat, +j: U32, +nrp: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +xmaxc) = r
  sub.b(n, j, nrp, xmaxc, m[(MC() + j : U32)])

# the four subframes; answers nrp
@unsafe def sub.loop(c: Nat, +j: U32, +nrp: U32, m: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (m, nrp)
    case 1n+n:
      sub.a(n, j, nrp, m[(XMAXC() + j : U32)])

@unsafe def post.at(n: Nat, +s: U32, +msr: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  +tmp = s16(mult_r(msr, 28180))
  +msr2 = s16(gsm.add(x, tmp))
  post(n, (s + 1 : U32), msr2, Array.set(U32, m, s, s16((gsm.add(msr2, msr2) .&. 65528 : U32))))

# gsm_dec_Postprocessing: answers msr
@unsafe def post(c: Nat, +s: U32, +msr: U32, m: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (m, msr)
    case 1n+n:
      post.at(n, s, msr, m[s])

@unsafe def decoder.post(+j: U32, +nrp: U32, r: Array<U32> & U32) -> Array<U32> & G:
  (m, +msr) = r
  (m, G{j, nrp, msr})

@unsafe def decoder.st(+s: U32, +j: U32, +msr: U32, r: Array<U32> & U32) -> Array<U32> & G:
  (m, +nrp) = r
  decoder.post((j .^. 1 : U32), nrp, post(159n, s, msr, short_term(j, s, m)))

# into the samples at s
@unsafe def decoder(+s: U32, g: G, m: Array<U32>) -> Array<U32> & G:
  G{+j, +nrp, +msr} = g
  decoder.st(s, j, msr, sub.loop(4n, 0, nrp, m))

# gsm_dec_main: frame (i + k) mod 20 into slot i, stopping at a bad magic
# number (result 1)
# -----------------------------------------------------------------------

type FR is Type:
  FR{m: Array<U32>, g: G, result: U32}

@unsafe def frames.next(n: Nat, +i: U32, +k: U32, r: Array<U32> & G) -> FR:
  (m, g) = r
  frames(n, (i + 1 : U32), k, g, m)

@unsafe def frames.ok(n: Nat, bad: Bool, +i: U32, +k: U32, +c: U32, g: G, m: Array<U32>) -> FR:
  match bad:
    case True{}:
      FR{m, g, 1}
    case False{}:
      frames.next(n, i, k, decoder((PCM() + (160 * i) : U32), g, unpack(c, m)))

@unsafe def frames.at(n: Nat, +i: U32, +k: U32, +c: U32, g: G, r: Array<U32> & U32) -> FR:
  (m, +b) = r
  frames.ok(n, U32.is_ne(((b >> 4n) .&. 15 : U32), 13), i, k, c, g, m)

@unsafe def frames(c: Nat, +i: U32, +k: U32, g: G, m: Array<U32>) -> FR:
  match c:
    case 0n:
      FR{m, g, 0}
    case 1n+n:
      +f = (GSM() + (33 * ((i + k) % 20)) : U32)
      frames.at(n, i, k, f, g, m[f])

# Runs
# ----

# gsm_dec_create: a zeroed state (its arrays here; its scalars G{0, 40, 0})
@unsafe def create(m: Array<U32>) -> Array<U32>:
  zeros(9n, V(), zeros(16n, LARPP(), zeros(280n, DP0(), m)))

# h = h * 31 + pcmdata[i], i < 3200
@unsafe def hash(c: Nat, +i: U32, +h: U32, m: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (m, h)
    case 1n+n:
      hash.at(n, i, h, m[i])

@unsafe def hash.at(n: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (m, +x) = r
  hash(n, (i + 1 : U32), (h * 31 + x : U32), m)

def fr.m(r: FR) -> Array<U32>:
  FR{m, _, _} = r
  m

@unsafe def runs(n: Nat, +k: U32, +h: U32, m: Array<U32>) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, hash(3200n, PCM(), h, fr.m(frames(20n, 0, k, G{0, 40, 0}, create(m)))))

@unsafe def runs.at(p: Nat, +k: U32, r: Array<U32> & U32) -> U32:
  (m, +h) = r
  runs(p, (k + 1 : U32), h, m)

# Setup: the tables, TACLeBench's pcmdata and gsmdata (hex strings)
# ----------------------------------------------------------------

def load(xs: List<U32>, +i: U32, m: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      m
    case Con{x, t}:
      load(t, (i + 1 : U32), Array.set(U32, m, i, x))

def hexd(c: Char) -> U32:
  +x = Char.to_u32(c)
  Bool.pick(U32, U32.is_lt(x, 65), (x - 48 : U32), (x - 55 : U32))

# four hex digits a word, from slot i
@unsafe def load.words(s: String, +i: U32, m: Array<U32>) -> Array<U32>:
  match s:
    case SCon{a, SCon{b, SCon{c, SCon{d, t}}}}:
      +w = ((hexd(a) << 12n) .|. (hexd(b) << 8n) .|. (hexd(c) << 4n) .|. hexd(d) : U32)
      load.words(t, (i + 1 : U32), Array.set(U32, m, i, s16(w)))
    case s:
      m

# two hex digits a byte, from slot i
@unsafe def load.bytes(s: String, +i: U32, m: Array<U32>) -> Array<U32>:
  match s:
    case SCon{a, SCon{b, t}}:
      load.bytes(t, (i + 1 : U32), Array.set(U32, m, i, ((hexd(a) << 4n) .|. hexd(b) : U32)))
    case s:
      m

# gsm_dec_pcmdata, 160 words a string (one frame's samples)
def pcmdata.f0() -> String:
  "0000000000100010001000200020001800280020002000280028002000300030002800100008000000500060005800D000E000D001180128011801280110010000A0005800480058006000580050004800400030002000100008FFF8FFE8FFE0FFD8FFC8FFC0FFC0FF98FF78FF78FFC80000001000400060006800780078007000A800C800C800E000F000E800F800F800F000E000C800B800E8010000F800E800D800C000A80020FFC0FFA0FFA0FFA8FFB0FFD0FFF80000002000300030003000280020FFF0FFD0FFC8FFC8FFD0FFD8FFE8FFF8FFF8000800180018007800B800C0010001300128010800D800C000780038002000200000FFE0FFE0FFD8FFC8FFC8FFA0FF88FF98FF80FF70FF80FF78FF78FF90FF80FF78FF78FF50FF30FF50FF38FF30FF40FF58FF70FF80FF50FF38FF40FF18FF00FF08FF40FF68FF80FF88"

def pcmdata.f1() -> String:
  "FF88FF88FF88FFB8FFE0FFF0FFD0FFB8FFB8FF90FF70FF70FF50FF40FF40FF58FF70FF80FFC80000001800300048004800280008FFF8FFD8FFC8FFB8FF98FF78FF70FFF00058008800B800D000D800E8013801600158017001780160016801600140011800F000C80098007800600018FFC0FF90FF48FF00FEE8FEC8FEB8FEB8FEA0FE88FE80FEB8FEF8FF38FFA0FFE8000800300058006800680070006800500040004000200000FFE8FFF0FFF8FFF800380068007800380008FFF0FFE0FFD8FFD8FFE0FFD0FFC8000000300048006800800088008800880088008800880078009800B000B80098007000580060007800A800B800A800A000800068006000580048003000380038003000500058006000300008FFF8FF90FF48FF28FF10FEF8FEF0FED8FEB0FEB0FEA8FEB8FED8FEF8FF10FF20FF40FF58FF80FFA0FFB8FFC8"

def pcmdata.f2() -> String:
  "FFD8FFE0FFF00048009800B000680018FFF8FFE8FFF0FFF8002000380038005000680070006800600060003800200018004000600068004000100000FFB0FF78FF70FF90FFA8FFC8FF98FF50FF50FF50FF58FF68FF48FF20FF18FF38FF60FF70FF80FF98FFA0FFB8FFD0FFE000180048005800B000F80108011801200118013001480140013001200108009800380018FFD0FF90FF80FF58FF38FF30FF48FF68FF78FF88FFB8FFD8FFE8FFD8FFF00010002000200018002800300030003800600080008000B000D800D000B800A800A800A00090007800700068004800180008000800000000FFE8FFB0FF90FF88FF70FF60FF60FF90FFC0FFD0FFD8FFE0FFE800180050005800300008000000180038003800480050005000200000FFF8FFB0FF70FF68FFB0FFE8FFF8FFF8FFF8FFF000300070009000980098009000A000B0"

def pcmdata.f3() -> String:
  "00B800C000C000A8009800880078005000300020FFD8FF98FF88FF50FF20FF18FEF8FEE0FEE8FE70FE08FE00FE48FE98FEB8FEE8FF10FF28FF18FF10FF18FF48FF70FF88FFE00028004000580068007000780070006800680078008000800088008800800058003000200018001800180050009000A00080006000500030001800100028003800380018FFF8FFF0000000200020003000300030004000500050005000480048004800480048007800A000A800C000C800C000D000E000D800E800F000E0010001180110010000F000D80090004800280020002000200038005000500050004800400050006000600040FFC0FF58FF40FF90FFE800000020003000300068009800A80110016801700148011800F000E800E000D00098006000400000FFD8FFD8FFC0FFB0FFB0FF78FF30FF10FEF0FEE8FEF0FEC8FED0FEF8FF00"

def pcmdata.f4() -> String:
  "FF10FF20FF50FF78FF90FF80FF70FF70FF80FF98FFA0FFB8FFD0FFD8FFF0000000080028004800580078007000580068009800B800D800F000F000E800F8010000D800D000C800E8010000F000E000C800B800A00078005800380020001000100018001000100010001800280008FFE0FFC8FF80FF48FF38FF40FF48FF48FF70FF90FFA8FFB8FFC0FFC8FFC0FFC0FFC0FFB0FFA0FFA0FFA0FFA8FFB0FF68FF28FF08FEF8FEF8FEE8FEE0FED8FEA8FE98FEA8FEA8FEA0FEA0FED0FF00FF30FF28FF38FF58FF48FF40FF48FFB000100038002800100008005000A000B800A000800070009000B000B000B800B800B000C000D000C800A000680038FFF0FFB0FF88FF78FF68FF60FF90FFC0FFE000000020003000A001100138014001480148011000E800C000A0008800680008FFB0FF88FF58FF30FF20FEF8FED8FED8FF00FF20"

def pcmdata.f5() -> String:
  "FF38FF50FF68FF88FFA0FFB80020008000A000D8010001000138016801480128012000F800E800E000C000A800B00098007000480030FFD0FF60FF48FF10FEA8FEA8FEC0FEC0FEE8FEB0FE58FE88FED0FEB8FE48FE58FEE8FF28FF18FF6000A001A0018801780208020801000018FFE0FEE0FD68FD00FD60FD70FDA8FF0000A00170021002D80310021800A0FFA0FDF0FBD8FB08F9C0F830F8D8FCC0003801A003800A180F500DB00C300E180CA80570FF98FE38FBA0F700F5D0F7C8F9A8FB48FBB0FC78FF00FE98FB20FA48FAC0F8C8F6E0F9C0FE08FF8004280B700E180D380D380C2801D0F578F108FB50049804280CE8219029F022E01F68205018100710FA98F438EE68E950EBC8F538FEB80240046009D00978FFF8F810F190E8D0E290DF60DFF0E668EC20F138FAC004F008D008C80B1809F80230FA38FA68FC78F9B8"

def pcmdata.f6() -> String:
  "F850FEA805B8069002E802680498FCB0F018EDF800900F480C70127827B82EA021F81920191815300638F858F720F9F8F600F85005900EE0100010D8146010F80500FBC0F7A8F250EC00EB30F1C8F920FC9001900A600E800DB00AD806900168FF20FBD0F6F8F660F680F5B0F7C0F120EA90F030EC18E190E558FF2010900C50124827882AD0162808F00BA80538EF48E410EB10EF68EA28EC40FC1808A808180778085802F8F8E8F1F0EF40ECD0E958EA70F260FAF0FFA004A00CF810F80EA00D480BE805E003B00358FF18FB40F9B0F9C0F7C0EE90EAA0EE00E888E200EF000948140012701D882CD824880DA804B80548F7B0E3F0E268EFF8F5A0F320FC680BF00FA00A5001F8FE60FC48F340EB28ED58F3C0F5B8F73800F80C700E900DE8119012B010580B9806380868099802B0FE50012002A0FC90F810F9D0F818F290"

def pcmdata.f7() -> String:
  "F240F6D00A481AD818401C182B1829F0160808B807780128F118E868EDA0F310F248F5580058097006880108FD08F988F558F0A0F0B0F540F6E8FCA007580CD00F601338145812780FD00CA80D500D1007980398042804F00278FF9801780088FB08F660F1A8EF18F9E80C0011C812601B6021B018E00B0804C80078F730EF60EB18EC10F290F800FB60FF600080FFA8FB08F1A8ED10EFF0EED0EB10EFE8F8F0FDE002980528059809280A30067008E80BC006980210039005600288F910F468F560F3E0EE10E8B0E508EED003E00638FFA80BB820781FA80EF0064805C8FF18F588EE20ED88F5A0FBA8FBC0FA98FA20F7D8F2D0EF48E998E378E530E868E890EDD0F798FBC0FD200178049004A007580858049004F8085806F005F804500098FE60FDA0F9E0F358EDC0F308FFE00018FB8009481DB81D080F880B480C5009C0"

def pcmdata.f8() -> String:
  "FF78F1A0EF28F6B8F9F0F6F0F688F9E0F9C0F4C8EBD8E7E8EBE0E8C8E100E518F0B8F728F770F878FF5806B00430006003900A180B9806C807100CF008D001F802800238FD78F868F198F67009300A78FB3804F01EB81E980F680EC8154814800C6000B0FEF8083008380160038007E80270FBA0F9C0F450EE08ED08EE10EF20F1C0F800FE7000B002D807C809F009A80A600B280C800D580BD00A480900076803D000E0FFF8FBD8F5E8FE180FE8106005C8107826382580174014E819D017D80E100270012009000870029003A006000100FE28FF28F838F0B8F238F530F440F440FA38019803A803D007800AB80B580B100AD80A08087807C8064801A0FF48FE58FA68F7D0F758F470F5B002A80A58044807C8170819700EC80A400CD00D2808380010FAE0FCB0FEB8FCE8FBA8FD10FBC8F910F960F830F4D8F500F860F9F0"

def pcmdata.f9() -> String:
  "FB58FE48005004180910094008300AC80C880A5007C0070005900268FFF0FBA8F720F698F2E0EB68EDA0FC000358FF30039812201860136810C012F012A00E0807800010FAD8F990F7E0F278EE10EB98E7A0E6F8EA30E980E420E440EBA8EF98EF68F288F7A8FC9001F80528063008E80C980D500B980920067803F00260FE00F810F4B8F0C0EB68EF58FAE8FDE0F680F91006E00C2005D8040805C8045002D00128FB78F668F430F150ED90E870E448E2E0E048DDD0DF08E0E0E098E258E520E6A8EA28EF88F2A8F548FBA801C803F807480C880E980DB80D980D500B68097006C00238FE18FB08F820F780F970F9B0F880FA2800280698094808D009E00DD010100D40095807280308FDA0F9F8F418EC98E8B8E618E200DED0DF48E100E180E160E3C8E898EDD8F250F558FB0002F807B00B801108151816601770187016F8"

def pcmdata.f10() -> String:
  "13000F780FC010700CE80AF80BD80D2810A8137010A01040151817401550139810E00AC806400348FD18F658F1D8EC20E760E550E4B8E418E438E508E738EB18F0C8F618F988FEC8051809D8111817F01BB01E28212023D82638241820801D301CE81D981CA81AD8196017F81A401CF81D381C301A681860148010200B6803E8FBA8F508EE40E820E338DE88DA30D7D0D728D7D8D998DC10DFB0E470E948EF98F5F0FC38022807980D98132017601A701BE01CC01D981A88165812A0118010A80ED00CC80AD809200B700E300EE80D800BE00AC009B80890069001F8FD30F9F0F5B0F188EE38E9E8E5E8E3E0E4A0E608E738E858E980EC20F030F450F878FC68FF6803C808B80D00103812D81490164816B8146811600FA8103810580F880E500CC80CC00FC0122012A010F80F200D280C780BB808D001C8FB38F660F330F078"

def pcmdata.f11() -> String:
  "EC28E6C8E2C0E050DFC8E038E160E300E568E6B8E9A0ED50F238F6D8FB08FF1002E806A00AC00DC81010116810180E900BF80B080A5009F009600888080809C80BA80EE8107010D00F580D600BA00A6008F00608FFB0F938F360F030EE20EB70E7A8E410E140DFC8DFF8E1F0E448E6D0E780E9E8ECF0F248F730FBC0FF80031006700A980D880FD810C00EB00C4808B809980AC00C680B7809C8083808F80A800CA00E100E480D580A28075004F00228FEE8FA80F468EED0EAE0E8B8E718E5B0E4A8E410E480E548E738E9B0ED80F0B8F480F7B0FB70FED0032807200A980E0010F812E012A811B00F580F380E880F080FC00FF010B81138119813D0163817E817581628146010E80CA008480280FC90F700F0F8EB18E638E1B8DE78DC58DBB8DC28DDB0E030E330E6F0EC20F210F7C0FCE00150057008F00C700F5012B81560"

def pcmdata.f12() -> String:
  "16E0163014E8129811B8117011B811C00FE80E580CB80C500D680E980E300C280A1006D802E0FEA0FA18F4E8F018EB68E6E8E310DFC8DD38DBF8DC38DDD0E070E390E760EB88EF20F378F830FCE000F80480076809680AE00BB80C100BB00A7808E006E8054008700BE00ED00E400D100CC80E280FA00FB00F180DD00BC808E806280300FF18FB40F780F388F028ED80EB18E968E8C0E738E658E698E888EB38EDA0F178F5B8FA28FEA8030006C809600B700CE00D700D500C6008900418002801D003F805A80700080809A00B180CC80D900E680EC00E300C2809D807300308FED8FAC0F598F0D8ECE0EAA8E948E8D0E850E888E910EAD0ED68F018F350F6B8FAE0FF0002D805E8083009F80B080B800B600988064802D0015001E8027003E00538065809180C000E8810B812A013E014881448136811200DD00A4006080148"

def pcmdata.f13() -> String:
  "FC80F860F4D8F1C0F008EF38EE78EE98EF90F170F390F5C0F888FB48FDF0007803D006C808F80AA00BC80C480B30097806A8053003F0043803C00350036004E8069807D008D009980A700B480B700AD009C008900730058803580140FF58FD40FB68F9E8F828F6D0F608F5D8F610F668F778F8E8FA48FCC8FF5001C80428064007D009D00B400BF80C300C080B08098807C0067006080590058805B005E006B807480758070006A8062005D80590052803A802400108FF38FD50FBA0FA38F920F860F6E8F640F628F680F720F800F8E0F9A0FA78FB88FD20FEA0000801100200036004E006080738083808D808280738060004A802E00130FFA0FF48FF10FEF0FF30FFD00090009000700060FFE8FF50FEB8FE98FE88FE80FE58FE50FE58FDB0FD08FC80FAF8F988F860F798F720F6E8F728F7C0F8A8F8F8F960FA18FAC0FB58"

def pcmdata.f14() -> String:
  "FC18FCE0FDA0FE20FE88FEF8FEF0FEC8FEA8FDE0FD10FC70FBA8FB10FAB8FAA0FAD0FB18FA90FA18FA10FA80FB10FB88FC90FDB8FEB8FF8000580138011800C800C0FF98FE30FD38FC68FB78FAB8FAE8FB78FBD0FBE8FC18FC98FD28FD48FD68FD68FD90FDB8FD90FD68FD78FCA0FB70FAD0F9F0F870F748F748F770F748F720F7A8F878F930F998FA38FC10FDA0FE700030024803A005680738087009600A100A400A2809B808E807E806E0058804300300026001D00118FFB0FE98FE18FDA0FD08FCB8FCF8FD60FD90FD90FDD8FE50FDA0FCE0FCC0FCE8FCB0FC60FC70FCB8FCE0FD40FDD8FE68FF7800680108027803A004200590070807B807D80808083807D806E8060005B00518041002A0019800D000C800B0006800C001500180022002D80340036003800380033802C802B8028002000100009800800020FFF00000"

def pcmdata.f15() -> String:
  "0020009801200170023002F00350048005B8065006A80738079807B007C0079806680598053004C804100350027801D8014800800000FFC0FFD8FFA8FF60FF8000180070FFE0FF88FFC0FF38FE98FE50FE10FDD8FD90FD30FDB8FE68FE70FE60FE70FED0FF90FFE0FFF000A8016801D001F80210027802680208022001F801980158010000C000A00018FF98FF28FEC0FE80FE60FD88FCF0FCC8FC70FC10FBC8FBB0FBE8FBE8FB80FB88FB40FB18FB20FAB8FA50FA50FAB8FAF8FB18FBB0FC88FD10FD40FD98FE38FEE0FEF8FEF0FF18FF18FF18FF68FF98FF98FFD0FFF80048003800080008FFE0FFB0FFB8FED0FE18FE18FDF0FE38FE90FE90FDA8FD48FD70FD68FD00FCB8FCB8FCF8FD00FC30FBD0FC10FC20FBE0FBA8FC30FD00FD50FD90FE10FEA8FF40FFA0FFD0FFC8FFC8FFD8FFA0FF98FFB8005000B800B001B002E0"

def pcmdata.f16() -> String:
  "0318033002E002C8027801500050FFC0FF88FF18FE90FE40FE30FDE8FDD0FD70FD48FD10FC98FC38FC38FC78FC98FCF0FDA8FE48FEC8FF30FF9800000050005800A800E800D0013801E00218020802300258024802B00318033003580380037804080480046003C8031802B001E800B8FFD8FF30FEC8FE60FE60FE78FE78FDC0FD70FD50FD08FC88FC28FC98FD18FD60FD60FDD8FE90FEE8FF10FF58FF90FFB8FFE0FFF0FFF000D0019001C80180018801B00238029802B80268025802580230022802300258024801F8015000C80058005800380000FF50FF00FEF8FE80FDB8FD70FD00FC90FC40FC28FC58FC98FD10FD78FDE0FE80FF08FF60FFD0003000680110019801C00208026002800320039003980410048804A00448040803E003C803980350030802C8027801D8014800E80040FFA0FF50FDC0FC88FC30FB88FAA8"

def pcmdata.f17() -> String:
  "FA50FA30FA40FA70FAB8FAE0FB28FB58FB80FBB0FC00FC80FCF0FDB8FE58FED800080100018001D0021002480238020001D002D003A003D803C003D803F8037002C0025801B801200090008800A800A8008800680060FFE0FF00FE50FDC8FCF0FC30FBB0FBD8FC20FC58FC30FC40FC78FCC0FCE8FD10FD48FD88FDE8FF100020011001B8024802C0035803B803C8032002880280030003400320038003F80418037802E002880280023801D001680138011001400148015000A80010FFB0FEB8FDE0FD48FCE8FCA8FC78FC48FC50FC70FCA8FCE8FD28FDD0FE70FED800400188025803C004F005B80638067006900708070806B806600650063005C8057805480508047003D00350027801A000F800B000780030FFE8FFC8FFB8FED0FE08FD98FC70FB60FAA8FA10F9B8F980F9A0FA00FA68FB90FCB8FD98FE68FF18FFC00078"

def pcmdata.f18() -> String:
  "00F80218032003C004780510057005D805E005B80508046803E002F00218016800F00060FFD0FF58FEC0FE48FDB0FD58FD38FCD8FC80FC50FC08FB48FA98F9F8F8F8F810F7F8F818F848F8E8F9E0FB08FC38FD10FDE8FF10FFD0004800E0016001B801C801E00200022802400240024002600280028002F0037003C803C803A803A002F8022001500098FFE0FF20FEA0FE50FE18FD38FC60FBE0FAC8F9A0F8B8F830F888F8B8F908FA80FBF8FD48FEC8004001B00298033803C00470052005880610068806C8067005E8057805800578052804980408039003F80458048804680450045803A802D0021001580088FFA8FF00FE88FE30FD88FCB8FC28FB30F9F0F8E8F890F890F8C0F978FA78FBE8FD20FE28FF6000D8022002F8037803E004380488049804A80480044003C002D801E8014000D80068FFE00068013002280260"

def pcmdata.f19() -> String:
  "027802D002D8029001E000D0FFE0FEF8FE08FD28FC88FBE0FB60FAD8FA08F978F8E8F8B0F8B0F8D0F9D0FAF8FC18FDB0FF3800A001F802F803C0046004B804C804C804C00498049004780448042003F80328023801B001700128009000E801B802B802800218021801F001480000FEC0FE08FD70FCA0FBF0FBC0FBA0FB80FB18FB28FB98FBC0FBD0FC08FC78FDC8FEC8FF7800D00238036003980360036803800318025002080220021801F001C80210027002700240029003100360034003100318032002D80240015800A00008FF30FE50FDA8FD28FCC8FC60FBA8FB40FB10FB18FB28FB48FB68FBA8FBF8FCB8FD78FE00FE88FF30FF98FFC8FFE8005000B000E00040FF68FED8FEE8FEE0FE90FEA8FF880080018802080290039004380450042803F803E0038802E00240019000D000000000001800FF006800FE00F800FD"

# gsm_dec_gsmdata, 132 bytes a string (four frames)
def gsmdata.c0() -> String:
  "D51F7421A05040C9247BFA6B52E0B6D68EB92BAEE08B23523B1386E0144A414432D3A183A11DA680BAD29626FB84806D9C251D9BAAC0BB4C95B953AEA0B6E446371BD4A57B1D229700BAA56DD2A17EC0B925D2B4949EE03EDEEDD6D2E2C0D75D8D59ACD3E4839559C0A148D266C72C9EA02AD3EE451C80E06B348C4B29CB00BAF60D269A"

def gsmdata.c1() -> String:
  "D3A4829D637AC06724BAD67CC2C037204F10E0C7806A7763BE6B5AC0B534D1349CD4E856B2585F00B7AF921290D5A439234E468751ACD8DB6DCB1750897B4428036BD5A93636D96BA8933A96EEFF678B36DA09B499672B88E4B5A5DA6547DA1E96FAECD5A945631ACBC9489D835F6FCB081B97C9180A63CBA6E184F562616A84DCB6379E"

def gsmdata.c2() -> String:
  "D6AB3C5393C12AAA818D6B6560A8FB2E22597461A65D7394F8E4C146265E8A86EDD4A62D576BBEE858DA3D9899BEA8C2DB6A2E5162E5805876B8E46C84CA98060BFCD2667C623A5BC5DF7D75491E52C755F784A6DA5D43268598D88FB6C528EB3E7504D227BA2A2BB7031345351B785FC3BADBAE27C25EA4508C8ABB4F60C3EE41464ADF"

def gsmdata.c3() -> String:
  "D227B2ADEB5F434C6A092ACCB7472AB991B6D45B2558D8FD46955AC3275B3FFB12D226C3A9A1B6A2CB1BD073E4BAA1E905BE7923A4C23A4B11E568C4C1BAC1CC8B02D2636CEE195EE1B64C1AB45EF0C2272055BD6D64E1C745A9656D7D4256D8B2B6ECD3615B626160A15BD61529096CA13EAD6534C3C0C1226D4C5710DB41D2E17764F7"

def gsmdata.c4() -> String:
  "D32173A92958C1A15A52B73264C16742742CDC6161658BCB04E560C1C95E8E3683D2A283A9D9CD21B925CDE61D60A1B4AA8FBA75C3010B3B51DBEC62E138CD403BD3D2269429D261216B4A8D24B5BB2112A599A51ACAA1EF5DAAAED364E1A36BAE3539D26673B690C6C132D1BAC9256581A8D2B1E718BEC0FCE485B506B4813546B6C89B"

@unsafe def setup() -> Array<U32>:
  m = Array.new(U32, 13n, 0)
  m = load([18431, 20479, 22527, 24575, 26623, 28671, 30719, 32767], FAC(), m)
  m = load([3277, 11469, 21299, 32767], QLB(), m)
  m = load.words(pcmdata.f0(), (PCM() + 0 : U32), m)
  m = load.words(pcmdata.f1(), (PCM() + 160 : U32), m)
  m = load.words(pcmdata.f2(), (PCM() + 320 : U32), m)
  m = load.words(pcmdata.f3(), (PCM() + 480 : U32), m)
  m = load.words(pcmdata.f4(), (PCM() + 640 : U32), m)
  m = load.words(pcmdata.f5(), (PCM() + 800 : U32), m)
  m = load.words(pcmdata.f6(), (PCM() + 960 : U32), m)
  m = load.words(pcmdata.f7(), (PCM() + 1120 : U32), m)
  m = load.words(pcmdata.f8(), (PCM() + 1280 : U32), m)
  m = load.words(pcmdata.f9(), (PCM() + 1440 : U32), m)
  m = load.words(pcmdata.f10(), (PCM() + 1600 : U32), m)
  m = load.words(pcmdata.f11(), (PCM() + 1760 : U32), m)
  m = load.words(pcmdata.f12(), (PCM() + 1920 : U32), m)
  m = load.words(pcmdata.f13(), (PCM() + 2080 : U32), m)
  m = load.words(pcmdata.f14(), (PCM() + 2240 : U32), m)
  m = load.words(pcmdata.f15(), (PCM() + 2400 : U32), m)
  m = load.words(pcmdata.f16(), (PCM() + 2560 : U32), m)
  m = load.words(pcmdata.f17(), (PCM() + 2720 : U32), m)
  m = load.words(pcmdata.f18(), (PCM() + 2880 : U32), m)
  m = load.words(pcmdata.f19(), (PCM() + 3040 : U32), m)
  m = load.bytes(gsmdata.c0(), (GSM() + 0 : U32), m)
  m = load.bytes(gsmdata.c1(), (GSM() + 132 : U32), m)
  m = load.bytes(gsmdata.c2(), (GSM() + 264 : U32), m)
  m = load.bytes(gsmdata.c3(), (GSM() + 396 : U32), m)
  m = load.bytes(gsmdata.c4(), (GSM() + 528 : U32), m)
  m

@unsafe def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, setup()))

@unsafe def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(20000n, List.length(&1, String, args))))
