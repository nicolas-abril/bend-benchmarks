# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's ndes (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/ndes/ndes.c, a DES from the MRTC suite); deviations in
# tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified,
# and re-distributed freely" (its header, kept in tacle/reference/ndes/ndes.c).
#
# ndes: one DES block (ndes_des, decryption order, isw = 1) with a fresh key
# schedule (newkey = 1), RUNS times, bit by bit as ndes.c does: permute the
# key through ipc1, build the 16 subkeys through ipc2 (ndes_ks), permute the
# input through ip, 16 rounds of ndes_cyfun (expansion through iet, the
# S-boxes is and ibin, and ndes.c's final permutation, which reads ipp[0] and
# so always yields 0, kept as it is), and the output through ipm. Run k
# encrypts the input (35 + k, 26 + k) under ndes.c's key (2, 16). The
# constant tables (ndes_bit and the permutations and S-boxes) are one
# Array<U32>, each table at its own offset; the 16 subkeys (kns) are an
# Array<U32> of 3 words each, and ndes_cyfun's iec an Array<U32>. Prints the
# run count and a hash (h = h * 31 + word) of every run's output (l, r).
# RUNS is 1,000,000 times the number of command-line words (1 with no
# arguments).

import Base

# Tables: offsets in the constant array
# -------------------------------------

def BIT() -> U32:
  0

def IPC1() -> U32:
  64

def IPC2() -> U32:
  128

def IP() -> U32:
  192

def IPM() -> U32:
  320

def IET() -> U32:
  448

def IPP() -> U32:
  512

def IBIN() -> U32:
  576

def IS() -> U32:
  1024

# ndes_ipc1[57] (ndes_init copies it from ndes_ipc1_tmp)
def ipc1() -> List<U32>:
  [0, 57, 49, 41, 33, 25, 17, 9, 1, 58, 50, 42, 34, 26, 18, 10, 2, 59, 51,
   43, 35, 27, 19, 11, 3, 60, 52, 44, 36, 63, 55, 47, 39, 31, 23, 15, 7, 62,
   54, 46, 38, 30, 22, 14, 6, 61, 53, 45, 37, 29, 21, 13, 5, 28, 20, 12, 4]

# ndes_ipc2[49]
def ipc2() -> List<U32>:
  [0, 14, 17, 11, 24, 1, 5, 3, 28, 15, 6, 21, 10, 23, 19, 12, 4, 26, 8, 16,
   7, 27, 20, 13, 2, 41, 52, 31, 37, 47, 55, 30, 40, 51, 45, 33, 48, 44, 49,
   39, 56, 34, 53, 46, 42, 50, 36, 29, 32]

# ndes_des's ip[65]
def ip() -> List<U32>:
  [0, 58, 50, 42, 34, 26, 18, 10, 2, 60, 52, 44, 36, 28, 20, 12, 4, 62, 54,
   46, 38, 30, 22, 14, 6, 64, 56, 48, 40, 32, 24, 16, 8, 57, 49, 41, 33, 25,
   17, 9, 1, 59, 51, 43, 35, 27, 19, 11, 3, 61, 53, 45, 37, 29, 21, 13, 5,
   63, 55, 47, 39, 31, 23, 15, 7]

# ndes_des's ipm[65]
def ipm() -> List<U32>:
  [0, 40, 8, 48, 16, 56, 24, 64, 32, 39, 7, 47, 15, 55, 23, 63, 31, 38, 6,
   46, 14, 54, 22, 62, 30, 37, 5, 45, 13, 53, 21, 61, 29, 36, 4, 44, 12, 52,
   20, 60, 28, 35, 3, 43, 11, 51, 19, 59, 27, 34, 2, 42, 10, 50, 18, 58, 26,
   33, 1, 41, 9, 49, 17, 57, 25]

# ndes_cyfun's iet[49]
def iet() -> List<U32>:
  [0, 32, 1, 2, 3, 4, 5, 4, 5, 6, 7, 8, 9, 8, 9, 10, 11, 12, 13, 12, 13, 14,
   15, 16, 17, 16, 17, 18, 19, 20, 21, 20, 21, 22, 23, 24, 25, 24, 25, 26,
   27, 28, 29, 28, 29, 30, 31, 32, 1]

# ndes_cyfun's ipp[33]
def ipp() -> List<U32>:
  [0, 16, 7, 20, 21, 29, 12, 28, 17, 1, 15, 23, 26, 5, 18, 31, 10, 2, 8, 24,
   14, 32, 27, 3, 9, 19, 13, 30, 6, 22, 11, 4, 25]

# ndes_cyfun's ibin[16]
def ibin() -> List<U32>:
  [0, 8, 4, 12, 2, 10, 6, 14, 1, 9, 5, 13, 3, 11, 7, 15]

# ndes_cyfun's is[16][4][9], row-major
def is_tab() -> List<U32>:
  [0, 14, 15, 10, 7, 2, 12, 4, 13, 0, 0, 3, 13, 13, 14, 10, 13, 1, 0, 4, 0,
   13, 10, 4, 9, 1, 7, 0, 15, 13, 1, 3, 11, 4, 6, 2, 0, 4, 1, 0, 13, 12, 1,
   11, 2, 0, 15, 13, 7, 8, 11, 15, 0, 15, 0, 1, 14, 6, 6, 2, 14, 4, 11, 0,
   12, 8, 10, 15, 8, 3, 11, 1, 0, 13, 8, 9, 14, 4, 10, 2, 8, 0, 7, 4, 0, 11,
   2, 4, 11, 13, 0, 14, 7, 4, 9, 1, 15, 11, 4, 0, 8, 10, 13, 0, 12, 2, 13,
   14, 0, 1, 14, 14, 3, 1, 15, 14, 4, 0, 4, 7, 9, 5, 12, 2, 7, 8, 0, 8, 11,
   9, 0, 11, 5, 13, 1, 0, 2, 1, 0, 6, 7, 12, 8, 7, 0, 2, 6, 6, 0, 7, 9, 15,
   6, 0, 14, 15, 3, 6, 4, 7, 4, 10, 0, 13, 10, 8, 12, 10, 2, 12, 9, 0, 4, 3,
   6, 10, 1, 9, 1, 4, 0, 15, 11, 3, 6, 10, 2, 0, 15, 0, 2, 2, 4, 15, 7, 12,
   9, 3, 0, 6, 4, 15, 11, 13, 8, 3, 12, 0, 9, 15, 9, 1, 14, 5, 4, 10, 0, 11,
   3, 15, 9, 11, 6, 8, 11, 0, 13, 8, 6, 0, 13, 9, 1, 7, 0, 2, 13, 3, 7, 7,
   12, 7, 14, 0, 1, 4, 8, 13, 2, 15, 10, 8, 0, 8, 4, 5, 10, 6, 8, 13, 1, 0,
   1, 14, 10, 3, 1, 5, 10, 4, 0, 11, 1, 0, 13, 8, 3, 14, 2, 0, 7, 2, 7, 8,
   13, 10, 7, 13, 0, 3, 9, 1, 1, 8, 0, 3, 10, 0, 10, 12, 2, 4, 5, 6, 14, 12,
   0, 15, 5, 11, 15, 15, 7, 10, 0, 0, 5, 11, 4, 9, 6, 11, 9, 15, 0, 10, 7,
   13, 2, 5, 13, 12, 9, 0, 6, 0, 8, 7, 0, 1, 3, 5, 0, 12, 8, 1, 1, 9, 0, 15,
   6, 0, 11, 6, 15, 4, 15, 14, 5, 12, 0, 6, 2, 12, 8, 3, 3, 9, 3, 0, 12, 1,
   5, 2, 15, 13, 5, 6, 0, 9, 12, 2, 3, 12, 4, 6, 10, 0, 3, 7, 14, 5, 0, 1, 0,
   9, 0, 12, 13, 7, 5, 15, 4, 7, 14, 0, 11, 10, 14, 12, 10, 14, 12, 11, 0, 7,
   6, 12, 14, 5, 10, 8, 13, 0, 14, 12, 3, 11, 9, 7, 15, 0, 0, 5, 12, 11, 11,
   13, 14, 5, 5, 0, 9, 6, 12, 1, 3, 0, 2, 0, 0, 3, 9, 5, 5, 6, 1, 0, 15, 0,
   10, 0, 11, 12, 10, 6, 14, 3, 0, 9, 0, 4, 12, 0, 7, 10, 0, 0, 5, 9, 11, 10,
   9, 11, 15, 14, 0, 10, 3, 10, 2, 3, 13, 5, 3, 0, 0, 5, 5, 7, 4, 0, 2, 5, 0,
   0, 5, 2, 4, 14, 5, 6, 12, 0, 3, 11, 15, 14, 8, 3, 8, 9, 0, 5, 2, 14, 8, 0,
   11, 9, 5, 0, 6, 14, 2, 2, 5, 8, 3, 6, 0, 7, 10, 8, 15, 9, 11, 1, 7, 0, 8,
   5, 1, 9, 6, 8, 6, 2, 0, 0, 15, 7, 4, 14, 6, 2, 8, 0, 13, 9, 12, 14, 3, 13,
   12, 11]

def load(xs: List<U32>, +i: U32, a: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      a
    case x <> t:
      load(t, (i + 1 : U32), a[i] <- x)

# the initflag block of ndes_des, done once: ndes_bit[j] = 1 << (j - 1)
def bits(n: Nat, +j: U32, +shifter: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      bits(p, (j + 1 : U32), (shifter << 1n : U32), a[j] <- shifter)

def rom() -> Array<U32>:
  a = Array.new(U32, 11n, 0)
  a = load(ipc1(), IPC1(), a)
  a = load(ipc2(), IPC2(), a)
  a = load(ip(), IP(), a)
  a = load(ipm(), IPM(), a)
  a = load(iet(), IET(), a)
  a = load(ipp(), IPP(), a)
  a = load(ibin(), IBIN(), a)
  a = load(is_tab(), IS(), a)
  bits(32n, (BIT() + 1 : U32), 1, a)

# Bits
# ----

type P2 is Type:
  P2{rom: Array<U32>, a: U32, b: U32}

type P3 is Type:
  P3{rom: Array<U32>, a: U32, b: U32, c: U32}

# x & s ? 1 : 0, x read from rom
def test(+s: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (rom, +x) = r
  (rom, Bool.pick(U32, U32.is_zero((x .&. s : U32)), 0, 1))

def getbit.go(le: Bool, +l: U32, +r: U32, +bitno: U32, +nbits: U32, rom: Array<U32>) -> Array<U32> & U32:
  match le:
    case True{}:
      test(r, rom[(BIT() + bitno : U32)])
    case False{}:
      test(l, rom[(BIT() + (bitno - nbits) : U32)])

# ndes_getbit(source, bitno, nbits) (bitno and nbits are small positive ints)
def getbit(+l: U32, +r: U32, +bitno: U32, +nbits: U32, rom: Array<U32>) -> Array<U32> & U32:
  getbit.go(U32.is_le(bitno, nbits), l, r, bitno, nbits, rom)

def tbit.at(+l: U32, +r: U32, +nbits: U32, q: Array<U32> & U32) -> Array<U32> & U32:
  (rom, +bitno) = q
  getbit(l, r, bitno, nbits, rom)

# ndes_getbit(source, table[i], nbits)
def tbit(+i: U32, +l: U32, +r: U32, +nbits: U32, rom: Array<U32>) -> Array<U32> & U32:
  tbit.at(l, r, nbits, rom[i])

# the permutation loops of ndes_des, j from tj and k from tk down:
# a = (a << 1) | getbit(source, table[j], nbits);
# b = (b << 1) | getbit(source, table[k], nbits)
@unsafe def perm2.b(p: Nat, +tj: U32, +tk: U32, +sl: U32, +sr: U32, +nbits: U32, +a: U32, +b: U32, q: Array<U32> & U32) -> P2:
  (rom, +g) = q
  perm2(p, (tj - 1 : U32), (tk - 1 : U32), sl, sr, nbits, a, ((b << 1n) .|. g : U32), rom)

@unsafe def perm2.a(p: Nat, +tj: U32, +tk: U32, +sl: U32, +sr: U32, +nbits: U32, +a: U32, +b: U32, q: Array<U32> & U32) -> P2:
  (rom, +g) = q
  perm2.b(p, tj, tk, sl, sr, nbits, ((a << 1n) .|. g : U32), b, tbit(tk, sl, sr, nbits, rom))

@unsafe def perm2(n: Nat, +tj: U32, +tk: U32, +sl: U32, +sr: U32, +nbits: U32, +a: U32, +b: U32, rom: Array<U32>) -> P2:
  match n:
    case 0n:
      P2{rom, a, b}
    case 1n+p:
      perm2.a(p, tj, tk, sl, sr, nbits, a, b, tbit(tj, sl, sr, nbits, rom))

# Key schedule (ndes_ks)
# ----------------------

# the loop of ndes_ks, j, k, l from tj, tk, tl down: kn.r, kn.c, kn.l
@unsafe def perm3.c(p: Nat, +tj: U32, +tk: U32, +tl: U32, +sl: U32, +sr: U32, +a: U32, +b: U32, +c: U32, q: Array<U32> & U32) -> P3:
  (rom, +g) = q
  perm3(p, (tj - 1 : U32), (tk - 1 : U32), (tl - 1 : U32), sl, sr, a, b, ((c << 1n) .|. g : U32), rom)

@unsafe def perm3.b(p: Nat, +tj: U32, +tk: U32, +tl: U32, +sl: U32, +sr: U32, +a: U32, +b: U32, +c: U32, q: Array<U32> & U32) -> P3:
  (rom, +g) = q
  perm3.c(p, tj, tk, tl, sl, sr, a, ((b << 1n) .|. g : U32), c, tbit(tl, sl, sr, 28, rom))

@unsafe def perm3.a(p: Nat, +tj: U32, +tk: U32, +tl: U32, +sl: U32, +sr: U32, +a: U32, +b: U32, +c: U32, q: Array<U32> & U32) -> P3:
  (rom, +g) = q
  perm3.b(p, tj, tk, tl, sl, sr, ((a << 1n) .|. g : U32), b, c, tbit(tk, sl, sr, 28, rom))

@unsafe def perm3(n: Nat, +tj: U32, +tk: U32, +tl: U32, +sl: U32, +sr: U32, +a: U32, +b: U32, +c: U32, rom: Array<U32>) -> P3:
  match n:
    case 0n:
      P3{rom, a, b, c}
    case 1n+p:
      perm3.a(p, tj, tk, tl, sl, sr, a, b, c, tbit(tj, sl, sr, 28, rom))

# the schedule's state: the tables, the subkeys and ndes_icd (l, r)
type KS is Type:
  KS{rom: Array<U32>, kns: Array<U32>, l: U32, r: U32}

# icd = (icd | ((icd & 1) << 28)) >> 1
def rot28(+x: U32) -> U32:
  ((x .|. ((x .&. 1) << 28n)) >> 1n : U32)

# kns[n] = (l, c, r)
def ks.w(+n: U32, +icl: U32, +icr: U32, kns: Array<U32>, q: P3) -> KS:
  P3{rom, +r, +c, +l} = q
  +i = (n * 3 : U32)
  kns[i] <- l
  kns[(i + 1 : U32)] <- c
  KS{rom, kns[(i + 2 : U32)] <- r, icl, icr}

def ks.p(+n: U32, +icl: U32, +icr: U32, rom: Array<U32>, kns: Array<U32>) -> KS:
  ks.w(n, icl, icr, kns, perm3(16n, (IPC2() + 16 : U32), (IPC2() + 32 : U32), (IPC2() + 48 : U32), icl, icr, 0, 0, 0, rom))

def ks.go(once: Bool, +n: U32, +icl: U32, +icr: U32, rom: Array<U32>, kns: Array<U32>) -> KS:
  match once:
    case True{}:
      ks.p(n, rot28(icl), rot28(icr), rom, kns)
    case False{}:
      ks.p(n, rot28(rot28(icl)), rot28(rot28(icr)), rom, kns)

# ndes_ks(n, &kns[n])
def ks(+n: U32, s: KS) -> KS:
  KS{rom, kns, +icl, +icr} = s
  +once = ((U32.is_eq(n, 1) || U32.is_eq(n, 2)) || U32.is_eq(n, 9)) || U32.is_eq(n, 16)
  ks.go(once, n, icl, icr, rom, kns)

def keys(n: Nat, +i: U32, s: KS) -> KS:
  match n:
    case 0n:
      s
    case 1n+p:
      keys(p, (i + 1 : U32), ks(i, s))

# ndes_cyfun
# ----------

# p[iet[j]] & ir ? 1 : 0
def ebit.at(+ir: U32, q: Array<U32> & U32) -> Array<U32> & U32:
  (rom, +e) = q
  test(ir, rom[(BIT() + e : U32)])

def ebit(+i: U32, +ir: U32, rom: Array<U32>) -> Array<U32> & U32:
  ebit.at(ir, rom[i])

# the expansion loop: ie.r, ie.c, ie.l from iet[j], iet[l], iet[m]
@unsafe def expand.c(p: Nat, +tj: U32, +ir: U32, +a: U32, +b: U32, +c: U32, q: Array<U32> & U32) -> P3:
  (rom, +g) = q
  expand(p, (tj - 1 : U32), ir, a, b, ((c << 1n) .|. g : U32), rom)

@unsafe def expand.b(p: Nat, +tj: U32, +ir: U32, +a: U32, +b: U32, +c: U32, q: Array<U32> & U32) -> P3:
  (rom, +g) = q
  expand.c(p, tj, ir, a, ((b << 1n) .|. g : U32), c, ebit((tj + 32 : U32), ir, rom))

@unsafe def expand.a(p: Nat, +tj: U32, +ir: U32, +a: U32, +b: U32, +c: U32, q: Array<U32> & U32) -> P3:
  (rom, +g) = q
  expand.b(p, tj, ir, ((a << 1n) .|. g : U32), b, c, ebit((tj + 16 : U32), ir, rom))

@unsafe def expand(n: Nat, +tj: U32, +ir: U32, +a: U32, +b: U32, +c: U32, rom: Array<U32>) -> P3:
  match n:
    case 0n:
      P3{rom, a, b, c}
    case 1n+p:
      expand.a(p, tj, ir, a, b, c, ebit(tj, ir, rom))

# iec[j] = ietmp1 & 0x3f; iec[m] = ietmp2 & 0x3f, j = 1 .. 4, m = 5 .. 8
def split(n: Nat, +j: U32, +t1: U32, +t2: U32, iec: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      iec
    case 1n+p:
      iec[j] <- (t1 .&. 63 : U32)
      split(p, (j + 1 : U32), (t1 >> 6n : U32), (t2 >> 6n : U32), iec[(j + 4 : U32)] <- (t2 .&. 63 : U32))

type CY is Type:
  CY{rom: Array<U32>, iec: Array<U32>, v: U32}

# itmp = (itmp << 4) | ibin[is[icol][irow][jj]], jj = 8 .. 1
@unsafe def sbox.bin(n: Nat, +jj: U32, +itmp: U32, iec: Array<U32>, q: Array<U32> & U32) -> CY:
  (rom, +b) = q
  sbox(n, (jj - 1 : U32), ((itmp << 4n) .|. b : U32), rom, iec)

@unsafe def sbox.is(n: Nat, +jj: U32, +itmp: U32, iec: Array<U32>, q: Array<U32> & U32) -> CY:
  (rom, +iss) = q
  sbox.bin(n, jj, itmp, iec, rom[(IBIN() + iss : U32)])

@unsafe def sbox.at(n: Nat, +jj: U32, +itmp: U32, rom: Array<U32>, q: Array<U32> & U32) -> CY:
  (iec, +j) = q
  +irow = (((j .&. 1) << 1n) + ((j .&. 32) >> 5n) : U32)
  +icol = ((((j .&. 2) << 2n) + (j .&. 4)) + (((j .&. 8) >> 2n) + ((j .&. 16) >> 4n)) : U32)
  sbox.is(n, jj, itmp, iec, rom[(IS() + ((icol * 36 + irow * 9) + jj) : U32)])

@unsafe def sbox(n: Nat, +jj: U32, +itmp: U32, rom: Array<U32>, iec: Array<U32>) -> CY:
  match n:
    case 0n:
      CY{rom, iec, itmp}
    case 1n+p:
      sbox.at(p, jj, itmp, rom, iec[jj])

# 32 times *iout = *iout << 1
def shl32(n: Nat, +x: U32) -> U32:
  match n:
    case 0n:
      x
    case 1n+p:
      shl32(p, (x << 1n : U32))

# *iout |= p[ipp[j]] & itmp ? 1 : 0, with j = 0 after the loop
def out.at(+iout: U32, iec: Array<U32>, q: Array<U32> & U32) -> CY:
  (rom, +g) = q
  CY{rom, iec, (iout .|. g : U32)}

def out.ipp(+iout: U32, +itmp: U32, iec: Array<U32>, q: Array<U32> & U32) -> CY:
  (rom, +e) = q
  out.at(iout, iec, test(itmp, rom[(BIT() + e : U32)]))

def cyfun.out(c: CY) -> CY:
  CY{rom, iec, +itmp} = c
  out.ipp(shl32(32n, 0), itmp, iec, rom[(IPP() + 0 : U32)])

def cyfun.ie(+kl: U32, +kc: U32, +kr: U32, iec: Array<U32>, q: P3) -> CY:
  P3{rom, +r, +c, +l} = q
  +er = (r .^. kr : U32)
  +ec = (c .^. kc : U32)
  +el = (l .^. kl : U32)
  +t1 = ((ec << 16n) + er : U32)
  +t2 = ((el << 8n) + (ec >> 8n) : U32)
  cyfun.out(sbox(8n, 8, 0, rom, split(4n, 1, t1, t2, iec)))

# ndes_cyfun(ir, k, &iout)
def cyfun(+ir: U32, +kl: U32, +kc: U32, +kr: U32, rom: Array<U32>, iec: Array<U32>) -> CY:
  cyfun.ie(kl, kc, kr, iec, expand(16n, (IET() + 16 : U32), ir, 0, 0, 0, rom))

# ndes_des
# --------

type D is Type:
  D{rom: Array<U32>, kns: Array<U32>, iec: Array<U32>, l: U32, r: U32}

# the 16 rounds: ic = cyfun(itmp.l, kns[ii]) ^ itmp.r; itmp.r = itmp.l; itmp.l = ic
@unsafe def round.c(p: Nat, +i: U32, +isw: U32, +l: U32, +r: U32, kns: Array<U32>, c: CY) -> D:
  CY{rom, iec, +ic} = c
  rounds(p, (i + 1 : U32), isw, D{rom, kns, iec, (ic .^. r : U32), l})

@unsafe def round.kr(p: Nat, +i: U32, +isw: U32, +l: U32, +r: U32, +kl: U32, +kc: U32, rom: Array<U32>, iec: Array<U32>, q: Array<U32> & U32) -> D:
  (kns, +kr) = q
  round.c(p, i, isw, l, r, kns, cyfun(l, kl, kc, kr, rom, iec))

@unsafe def round.kc(p: Nat, +i: U32, +isw: U32, +l: U32, +r: U32, +ii: U32, +kl: U32, rom: Array<U32>, iec: Array<U32>, q: Array<U32> & U32) -> D:
  (kns, +kc) = q
  round.kr(p, i, isw, l, r, kl, kc, rom, iec, kns[(ii * 3 + 2 : U32)])

@unsafe def round.kl(p: Nat, +i: U32, +isw: U32, +l: U32, +r: U32, +ii: U32, rom: Array<U32>, iec: Array<U32>, q: Array<U32> & U32) -> D:
  (kns, +kl) = q
  round.kc(p, i, isw, l, r, ii, kl, rom, iec, kns[(ii * 3 + 1 : U32)])

@unsafe def rounds(n: Nat, +i: U32, +isw: U32, d: D) -> D:
  match n:
    case 0n:
      d
    case 1n+p:
      D{rom, kns, iec, +l, +r} = d
      +ii = Bool.pick(U32, U32.is_eq(isw, 1), (17 - i : U32), i)
      round.kl(p, i, isw, l, r, ii, rom, iec, kns[(ii * 3 : U32)])

# out from ipm: out.r from ipm[j], out.l from ipm[k]
def des.out(kns: Array<U32>, iec: Array<U32>, q: P2) -> D:
  P2{rom, +r, +l} = q
  D{rom, kns, iec, l, r}

def des.swap(d: D) -> D:
  D{rom, kns, iec, +l, +r} = d
  des.out(kns, iec, perm2(32n, (IPM() + 32 : U32), (IPM() + 64 : U32), r, l, 32, 0, 0, rom))

def des.ip(+isw: U32, kns: Array<U32>, iec: Array<U32>, q: P2) -> D:
  P2{rom, +r, +l} = q
  des.swap(rounds(16n, 1, isw, D{rom, kns, iec, l, r}))

# the state of ndes_des: tables, subkeys, cyfun's iec, ndes_icd
type S is Type:
  S{rom: Array<U32>, kns: Array<U32>, iec: Array<U32>, icl: U32, icr: U32}

type R is Type:
  R{s: S, l: U32, r: U32}

def des.fin(+icl: U32, +icr: U32, d: D) -> R:
  D{rom, kns, iec, +l, +r} = d
  R{S{rom, kns, iec, icl, icr}, l, r}

# from itmp = ip(inp) on
def des.data(+inl: U32, +inr: U32, +isw: U32, +icl: U32, +icr: U32, rom: Array<U32>, kns: Array<U32>, iec: Array<U32>) -> R:
  des.fin(icl, icr, des.ip(isw, kns, iec, perm2(32n, (IP() + 32 : U32), (IP() + 64 : U32), inl, inr, 32, 0, 0, rom)))

def des.ks(+inl: U32, +inr: U32, +isw: U32, iec: Array<U32>, k: KS) -> R:
  KS{rom, kns, +icl, +icr} = k
  des.data(inl, inr, isw, icl, icr, rom, kns, iec)

# icd from the key (icd.r from ipc1[j], icd.l from ipc1[k]), then the subkeys
def des.key(+inl: U32, +inr: U32, +isw: U32, kns: Array<U32>, iec: Array<U32>, q: P2) -> R:
  P2{rom, +icr, +icl} = q
  des.ks(inl, inr, isw, iec, keys(16n, 1, KS{rom, kns, icl, icr}))

# ndes_des(inp, key, &newkey, isw, &out)
def des(newkey: Bool, +inl: U32, +inr: U32, +kl: U32, +kr: U32, +isw: U32, s: S) -> R:
  match newkey:
    case True{}:
      S{rom, kns, iec, _, _} = s
      des.key(inl, inr, isw, kns, iec, perm2(28n, (IPC1() + 28 : U32), (IPC1() + 56 : U32), kl, kr, 32, 0, 0, rom))
    case False{}:
      S{rom, kns, iec, +icl, +icr} = s
      des.data(inl, inr, isw, icl, icr, rom, kns, iec)

# Runs
# ----

@unsafe def runs.at(n: Nat, +k: U32, +h: U32, r: R) -> U32:
  R{s, +l, +x} = r
  runs(n, (k + 1 : U32), ((h * 31 + l) * 31 + x : U32), s)

# run k: ndes_main on input (35 + k, 26 + k), key (2, 16), newkey = isw = 1
@unsafe def runs(n: Nat, +k: U32, +h: U32, s: S) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, h, des(True{}, (35 + k : U32), (26 + k : U32), 2, 16, 1, s))

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, S{rom(), Array.new(U32, 6n, 0), Array.new(U32, 4n, 0), 0, 0}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(1000000n, List.length(&1, String, args))))
