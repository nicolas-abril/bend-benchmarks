# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's jfdctint (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/jfdctint/jfdctint.c), the Independent JPEG Group's
# jpeg_fdct_islow (jfdctint.c, Thomas G. Lane, 1991-1994), from the SNU-RT
# Benchmark Suite (Seoul National University); deviations in tacle/README.md.
# Licence: the IJG's, as the program it ports is (LICENSES/tacle-jfdctint-IJG,
# TACLeBench's README of jfdctint). This software is based in part on the
# work of the Independent JPEG Group; it changes the IJG's jfdctint.c as
# tacle/README.md describes.
#
# jfdctint: IJG's slow-but-accurate integer forward DCT of one 8x8 block of C
# ints (Loeffler, Ligtenberg and Moschytz's 12-multiply method in 13-bit
# fixed point), RUNS times: run k fills the block with the next 64 values of
# TACLeBench's generator (seed = (seed * 133 + 81) % 65535, from seed 1; run
# 0 is TACLeBench's block), transforms its 8 rows and then its 8 columns in
# place, and folds the 64 outputs into a hash, h = h * 31 + value. The block
# is an Array<U32> holding the C ints in two's complement. Prints the run
# count and the hash. RUNS is 4,500,000 times the number of command-line words
# (1 with no arguments).

import Base

# C int helpers (two's complement in a U32)
# -----------------------------------------

def I32.is_neg(+a: U32) -> Bool:
  U32.is_ne(U32.and(a, 2147483648), 0)

# a >> n as C ints (arithmetic)
def I32.asr(+a: U32, +n: Nat) -> U32:
  Bool.pick(U32, I32.is_neg(a), U32.not(U32.shrn(U32.not(a), n)), U32.shrn(a, n))

# DESCALE(x, n): (x + (1 << (n - 1))) >> n
def DESCALE(+x: U32, +n: Nat) -> U32:
  I32.asr((x + (1 << n) / 2 : U32), n)

# The DCT (jfdctint_jpeg_fdct_islow); CONST_BITS 13, PASS1_BITS 2; the FIX_
# constants are written out (FIX_0_298631336 = 2446, ..), negated ones as
# 0 - c
# ------------------------------------------------------------------------

# dataptr[ 0 ], .., dataptr[ 7 ] at p, p + s, .., p + 7 * s, with the array
type B8 is Type:
  B8{a: Array<U32>, d0: U32, d1: U32, d2: U32, d3: U32, d4: U32, d5: U32, d6: U32, d7: U32}

def get8.r8(+d0: U32, +d1: U32, +d2: U32, +d3: U32, +d4: U32, +d5: U32, +d6: U32, r: Array<U32> & U32) -> B8:
  (a, +d7) = r
  B8{a, d0, d1, d2, d3, d4, d5, d6, d7}

def get8.r7(+q: U32, +s: U32, +d0: U32, +d1: U32, +d2: U32, +d3: U32, +d4: U32, +d5: U32, r: Array<U32> & U32) -> B8:
  (a, +d6) = r
  get8.r8(d0, d1, d2, d3, d4, d5, d6, a[q])

def get8.r6(+q: U32, +s: U32, +d0: U32, +d1: U32, +d2: U32, +d3: U32, +d4: U32, r: Array<U32> & U32) -> B8:
  (a, +d5) = r
  get8.r7((q + s : U32), s, d0, d1, d2, d3, d4, d5, a[q])

def get8.r5(+q: U32, +s: U32, +d0: U32, +d1: U32, +d2: U32, +d3: U32, r: Array<U32> & U32) -> B8:
  (a, +d4) = r
  get8.r6((q + s : U32), s, d0, d1, d2, d3, d4, a[q])

def get8.r4(+q: U32, +s: U32, +d0: U32, +d1: U32, +d2: U32, r: Array<U32> & U32) -> B8:
  (a, +d3) = r
  get8.r5((q + s : U32), s, d0, d1, d2, d3, a[q])

def get8.r3(+q: U32, +s: U32, +d0: U32, +d1: U32, r: Array<U32> & U32) -> B8:
  (a, +d2) = r
  get8.r4((q + s : U32), s, d0, d1, d2, a[q])

def get8.r2(+q: U32, +s: U32, +d0: U32, r: Array<U32> & U32) -> B8:
  (a, +d1) = r
  get8.r3((q + s : U32), s, d0, d1, a[q])

def get8.r1(+q: U32, +s: U32, r: Array<U32> & U32) -> B8:
  (a, +d0) = r
  get8.r2((q + s : U32), s, d0, a[q])

def get8(a: Array<U32>, +p: U32, +s: U32) -> B8:
  get8.r1((p + s : U32), s, a[p])

# Pass 1: the row at dataptr = p
def row(+p: U32, b: B8) -> Array<U32>:
  B8{a, +d0, +d1, +d2, +d3, +d4, +d5, +d6, +d7} = b
  +tmp0 = (d0 + d7 : U32)
  +tmp7 = (d0 - d7 : U32)
  +tmp1 = (d1 + d6 : U32)
  +tmp6 = (d1 - d6 : U32)
  +tmp2 = (d2 + d5 : U32)
  +tmp5 = (d2 - d5 : U32)
  +tmp3 = (d3 + d4 : U32)
  +tmp4 = (d3 - d4 : U32)
  +tmp10 = (tmp0 + tmp3 : U32)
  +tmp13 = (tmp0 - tmp3 : U32)
  +tmp11 = (tmp1 + tmp2 : U32)
  +tmp12 = (tmp1 - tmp2 : U32)
  a[p] <- ((tmp10 + tmp11) << 2n : U32)
  a[(p + 4 : U32)] <- ((tmp10 - tmp11) << 2n : U32)
  +z1 = ((tmp12 + tmp13) * 4433 : U32)
  a[(p + 2 : U32)] <- DESCALE((z1 + tmp13 * 6270 : U32), 11n)
  a[(p + 6 : U32)] <- DESCALE((z1 + tmp12 * (0 - 15137) : U32), 11n)
  +z1 = (tmp4 + tmp7 : U32)
  +z2 = (tmp5 + tmp6 : U32)
  +z3 = (tmp4 + tmp6 : U32)
  +z4 = (tmp5 + tmp7 : U32)
  +z5 = ((z3 + z4) * 9633 : U32)
  +tmp4 = (tmp4 * 2446 : U32)
  +tmp5 = (tmp5 * 16819 : U32)
  +tmp6 = (tmp6 * 25172 : U32)
  +tmp7 = (tmp7 * 12299 : U32)
  +z1 = (z1 * (0 - 7373) : U32)
  +z2 = (z2 * (0 - 20995) : U32)
  +z3 = (z3 * (0 - 16069) : U32)
  +z4 = (z4 * (0 - 3196) : U32)
  +z3 = (z3 + z5 : U32)
  +z4 = (z4 + z5 : U32)
  a[(p + 7 : U32)] <- DESCALE((tmp4 + z1 + z3 : U32), 11n)
  a[(p + 5 : U32)] <- DESCALE((tmp5 + z2 + z4 : U32), 11n)
  a[(p + 3 : U32)] <- DESCALE((tmp6 + z2 + z3 : U32), 11n)
  a[(p + 1 : U32)] <- DESCALE((tmp7 + z1 + z4 : U32), 11n)

# Pass 2: the column at dataptr = p (stride DCTSIZE = 8)
def col(+p: U32, b: B8) -> Array<U32>:
  B8{a, +d0, +d1, +d2, +d3, +d4, +d5, +d6, +d7} = b
  +tmp0 = (d0 + d7 : U32)
  +tmp7 = (d0 - d7 : U32)
  +tmp1 = (d1 + d6 : U32)
  +tmp6 = (d1 - d6 : U32)
  +tmp2 = (d2 + d5 : U32)
  +tmp5 = (d2 - d5 : U32)
  +tmp3 = (d3 + d4 : U32)
  +tmp4 = (d3 - d4 : U32)
  +tmp10 = (tmp0 + tmp3 : U32)
  +tmp13 = (tmp0 - tmp3 : U32)
  +tmp11 = (tmp1 + tmp2 : U32)
  +tmp12 = (tmp1 - tmp2 : U32)
  a[p] <- DESCALE((tmp10 + tmp11 : U32), 2n)
  a[(p + 32 : U32)] <- DESCALE((tmp10 - tmp11 : U32), 2n)
  +z1 = ((tmp12 + tmp13) * 4433 : U32)
  a[(p + 16 : U32)] <- DESCALE((z1 + tmp13 * 6270 : U32), 15n)
  a[(p + 48 : U32)] <- DESCALE((z1 + tmp12 * (0 - 15137) : U32), 15n)
  +z1 = (tmp4 + tmp7 : U32)
  +z2 = (tmp5 + tmp6 : U32)
  +z3 = (tmp4 + tmp6 : U32)
  +z4 = (tmp5 + tmp7 : U32)
  +z5 = ((z3 + z4) * 9633 : U32)
  +tmp4 = (tmp4 * 2446 : U32)
  +tmp5 = (tmp5 * 16819 : U32)
  +tmp6 = (tmp6 * 25172 : U32)
  +tmp7 = (tmp7 * 12299 : U32)
  +z1 = (z1 * (0 - 7373) : U32)
  +z2 = (z2 * (0 - 20995) : U32)
  +z3 = (z3 * (0 - 16069) : U32)
  +z4 = (z4 * (0 - 3196) : U32)
  +z3 = (z3 + z5 : U32)
  +z4 = (z4 + z5 : U32)
  a[(p + 56 : U32)] <- DESCALE((tmp4 + z1 + z3 : U32), 15n)
  a[(p + 40 : U32)] <- DESCALE((tmp5 + z2 + z4 : U32), 15n)
  a[(p + 24 : U32)] <- DESCALE((tmp6 + z2 + z3 : U32), 15n)
  a[(p + 8 : U32)] <- DESCALE((tmp7 + z1 + z4 : U32), 15n)

# for ( ctr = DCTSIZE - 1; ctr >= 0; ctr-- ), dataptr += DCTSIZE
def rows(c: Nat, +p: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+r:
      rows(r, (p + 8 : U32), row(p, get8(a, p, 1)))

# for ( ctr = DCTSIZE - 1; ctr >= 0; ctr-- ), dataptr++
def cols(c: Nat, +p: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+r:
      cols(r, (p + 1 : U32), col(p, get8(a, p, 8)))

def fdct(a: Array<U32>) -> Array<U32>:
  cols(8n, 0, rows(8n, 0, a))

# jfdctint_init, its seed kept between runs: data[i] = seed = (seed * 133 + 81)
# % 65535 (the seeds stay in 0 .. 65534, so the C's signed % is this one)
def init(c: Nat, +i: U32, +seed: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, seed)
    case 1n+r:
      +s = ((seed * 133 + 81) % 65535 : U32)
      init(r, (i + 1 : U32), s, a[i] <- s)

# h = h * 31 + value over the 64 values, in order
@unsafe def hash(c: Nat, +i: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, h)
    case 1n+r:
      hash.at(r, i, h, a[i])

@unsafe def hash.at(c: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  hash(c, (i + 1 : U32), (h * 31 + x : U32), a)

@unsafe def runs(n: Nat, +seed: U32, +h: U32, a: Array<U32>) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.fdct(p, h, init(64n, 0, seed, a))

@unsafe def runs.fdct(n: Nat, +h: U32, r: Array<U32> & U32) -> U32:
  (a, +seed) = r
  runs.next(n, seed, hash(64n, 0, h, fdct(a)))

@unsafe def runs.next(n: Nat, +seed: U32, r: Array<U32> & U32) -> U32:
  (a, +h) = r
  runs(n, seed, h, a)

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 1, 0, Array.new(U32, 6n, 0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(4500000n, List.length(&1, String, args))))
