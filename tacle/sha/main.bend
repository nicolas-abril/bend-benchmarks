# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's sha (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/sha: sha.c, sha.h, input_small.c, and the glibc memcpy and
# memset it calls), Peter C. Gutmann's NIST Secure Hash Algorithm (SHA, the
# 1993 one: no rotation in the message schedule) as modified by Uwe
# Hollerbach; deviations in tacle/README.md.
# Licence: LGPL, as sha.c is (GNU Lesser General Public License, version not
# stated; LICENSES/LGPL-2.1); its input and sha.h "may be used, modified, and
# re-distributed freely" (their headers, kept in tacle/reference/sha/).
#
# sha: the SHA digest of TACLeBench's 32,743-byte input (a text of 32,742
# characters and a 0 byte), RUNS times, as sha_stream does it: read the input
# 8,192 bytes at a time into a buffer (sha_fread), copy each 64-byte block into
# sha_info.data (with TACLeBench's glibc memcpy, which moves only 3 of the 16
# words: see sha_glibc_memcpy below), reverse each word's bytes and transform
# (80-word schedule, 4 rounds of 20 steps); then pad, append the bit count and
# transform the last block (sha_final). The C's types are a 32-bit machine's
# (unsigned long and op_t 32 bits), as TACLeBench intends. Run k first adds 1
# to input byte k mod 32743 (so the input changes every run; the work stays
# the same). The input, the buffer and sha_info.data are bytes, one per U32
# slot of an Array<U32> (the C's data is LONG[16], read as words by
# sha_transform, which here joins 4 bytes); the digest and the schedule W are
# Array<U32>s of words. Prints the run count and a hash (h = h * 31 + word)
# of every run's 5 digest words. RUNS is 10,000 times the number of
# command-line words (1 with no arguments).

import Base

type A2 is Type:
  A2{a: Array<U32>, b: Array<U32>}

# an array and four words read from it
type Q is Type:
  Q{arr: Array<U32>, a: U32, b: U32, c: U32, d: U32}

# struct SHA_INFO (digest[5], count_lo, count_hi, data, as 64 bytes) and
# sha_transform's W[80], allocated once and passed along with it
type Info is Type:
  Info{dig: Array<U32>, lo: U32, hi: U32, data: Array<U32>, w: Array<U32>}

# Array helpers
# -------------

def get4.d(+a: U32, +b: U32, +c: U32, r: Array<U32> & U32) -> Q:
  (arr, +d) = r
  Q{arr, a, b, c, d}

def get4.c(+i: U32, +a: U32, +b: U32, r: Array<U32> & U32) -> Q:
  (arr, +c) = r
  get4.d(a, b, c, arr[(i + 3 : U32)])

def get4.b(+i: U32, +a: U32, r: Array<U32> & U32) -> Q:
  (arr, +b) = r
  get4.c(i, a, b, arr[(i + 2 : U32)])

def get4.a(+i: U32, r: Array<U32> & U32) -> Q:
  (arr, +a) = r
  get4.b(i, a, arr[(i + 1 : U32)])

# arr[i .. i + 3]
def get4(+i: U32, arr: Array<U32>) -> Q:
  get4.a(i, arr[i])

def set4(arr: Array<U32>, +i: U32, +a: U32, +b: U32, +c: U32, +d: U32) -> Array<U32>:
  arr[i] <- a
  arr[(i + 1 : U32)] <- b
  arr[(i + 2 : U32)] <- c
  arr[(i + 3 : U32)] <- d

# the bytes of a word, little-endian, at arr[i .. i + 3]
def put_word(arr: Array<U32>, +i: U32, +x: U32) -> Array<U32>:
  set4(arr, i, (x .&. 255 : U32), ((x >> 8n) .&. 255 : U32), ((x >> 16n) .&. 255 : U32), (x >> 24n : U32))

# sha_glibc_memset: n bytes from i set to v
def memset(n: Nat, +i: U32, +v: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      memset(p, (i + 1 : U32), v, a[i] <- v)

# a byte loop: n bytes from src[i] to dst[o] (sha_fread's loop, and the byte
# loops of sha_glibc_memcpy)
@unsafe def copy.at(n: Nat, +o: U32, +i: U32, dst: Array<U32>, r: Array<U32> & U32) -> A2:
  (src, +v) = r
  copy(n, (o + 1 : U32), (i + 1 : U32), dst[o] <- v, src)

@unsafe def copy(n: Nat, +o: U32, +i: U32, dst: Array<U32>, src: Array<U32>) -> A2:
  match n:
    case 0n:
      A2{dst, src}
    case 1n+p:
      copy.at(p, o, i, dst, src[i])

# sha_glibc_memcpy, as TACLeBench has it, with op_t a 4-byte word (a 32-bit
# machine's unsigned long): an op_t load or store is 4 byte slots,
# little-endian. Offsets stand for addresses: the arrays are word-aligned.

def ld.at(q: Q) -> Array<U32> & U32:
  Q{arr, +b0, +b1, +b2, +b3} = q
  (arr, (((b0 .|. (b1 << 8n)) .|. (b2 << 16n)) .|. (b3 << 24n) : U32))

# the op_t at arr[i]
def ld(+i: U32, arr: Array<U32>) -> Array<U32> & U32:
  ld.at(get4(i, arr))

# sha_wordcopy_fwd_aligned(dst + dp, src + sp, len op_t's). TACLeBench added
# a break to every case of its unrolled loop's switch (glibc falls through),
# so each pass of the loop moves one op_t: case t moves op_t j = 8 - t
# (t even: a0 = src[j], dst[j] = a1; t odd: a1 = src[j], dst[j] = a0), and
# later passes start at case 8.
def wc.fin(+dp: U32, +a1: U32, dst: Array<U32>, src: Array<U32>) -> A2:
  A2{put_word(dst, dp, a1), src}

@unsafe def wc.cont(p: Nat, +dp: U32, +sp: U32, +len: U32, +a0: U32, +a1: U32, go: Bool, dst: Array<U32>, src: Array<U32>) -> A2:
  match go:
    case True{}:
      wc.loop(p, 8, dp, sp, len, a0, a1, dst, src)
    case False{}:
      wc.fin(dp, a1, dst, src)

@unsafe def wc.next(p: Nat, +dp: U32, +sp: U32, +len: U32, +keep: U32, +even: Bool, dst: Array<U32>, r: Array<U32> & U32) -> A2:
  (src, +x) = r
  wc.cont(p, (dp + 32 : U32), (sp + 32 : U32), (len - 8 : U32), Bool.pick(U32, even, x, keep), Bool.pick(U32, even, keep, x), U32.is_ne((len - 8 : U32), 0), dst, src)

@unsafe def wc.case(p: Nat, +t: U32, +dp: U32, +sp: U32, +len: U32, +a0: U32, +a1: U32, even: Bool, dst: Array<U32>, src: Array<U32>) -> A2:
  match even:
    case True{}:
      +j = ((8 - t) * 4 : U32)
      wc.next(p, dp, sp, len, a1, True{}, put_word(dst, (dp + j : U32), a1), ld((sp + j : U32), src))
    case False{}:
      +j = ((8 - t) * 4 : U32)
      wc.next(p, dp, sp, len, a0, False{}, put_word(dst, (dp + j : U32), a0), ld((sp + j : U32), src))

# do { switch (switch_target) ... } while (len != 0)
@unsafe def wc.loop(f: Nat, +t: U32, +dp: U32, +sp: U32, +len: U32, +a0: U32, +a1: U32, dst: Array<U32>, src: Array<U32>) -> A2:
  match f:
    case 0n:
      wc.fin(dp, a1, dst, src)
    case 1n+p:
      wc.case(p, t, dp, sp, len, a0, a1, U32.is_eq((t .&. 1 : U32), 0), dst, src)

def wc.first(+dp: U32, +sp: U32, +len: U32, +t: U32, +even: Bool, dst: Array<U32>, r: Array<U32> & U32) -> A2:
  (src, +x) = r
  wc.loop(U32.to_nat(len), t, dp, sp, len, Bool.pick(U32, even, x, 0), Bool.pick(U32, even, 0, x), dst, src)

# the first switch, on len % 8 = m: with M = m (2 .. 7), 8 (m = 0) or 9
# (m = 1), each case reads src[0] into a0 (M even) or a1 (M odd) and sets
# srcp -= 8 - M, dstp -= 9 - M, len += 8 - M op_t's, switch_target = M - 1
def wordcopy(+dp: U32, +sp: U32, +len: U32, dst: Array<U32>, src: Array<U32>) -> A2:
  +m = (len .&. 7 : U32)
  +M = Bool.pick(U32, U32.is_eq(m, 0), 8, Bool.pick(U32, U32.is_eq(m, 1), 9, m))
  wc.first((dp - (9 - M) * 4 : U32), (sp - (8 - M) * 4 : U32), ((len + 8) - M : U32), (M - 1 : U32), U32.is_eq((M .&. 1 : U32), 0), dst, ld(sp, src))

# WORD_COPY_FWD: if src is word-aligned, copy len / OPSIZ op_t's (and, as
# TACLeBench's macro has it, leave src where it was); else skip them
def wcf.at(+o: U32, +i: U32, +len: U32, r: A2) -> A2:
  A2{dst, src} = r
  copy(U32.to_nat((len .&. 3 : U32)), (o + (len .&. 4294967292) : U32), i, dst, src)

def wcf(aligned: Bool, +o: U32, +i: U32, +len: U32, dst: Array<U32>, src: Array<U32>) -> A2:
  match aligned:
    case True{}:
      wcf.at(o, i, len, wordcopy(o, i, (len >> 2n : U32), dst, src))
    case False{}:
      copy(U32.to_nat((len .&. 3 : U32)), (o + (len .&. 4294967292) : U32), (i + (len .&. 4294967292) : U32), dst, src)

# after the bytes that align dst
def big.at(+o: U32, +i: U32, +len: U32, r: A2) -> A2:
  A2{dst, src} = r
  wcf(U32.is_eq((i .&. 3 : U32), 0), o, i, len, dst, src)

def memcpy.go(big: Bool, +o: U32, +i: U32, +len: U32, dst: Array<U32>, src: Array<U32>) -> A2:
  match big:
    case True{}:
      +na = ((0 - o) .&. 3 : U32)
      big.at((o + na : U32), (i + na : U32), (len - na : U32), copy(U32.to_nat(na), o, i, dst, src))
    case False{}:
      copy(U32.to_nat(len), o, i, dst, src)

# sha_glibc_memcpy(dst + o, src + i, len)
def memcpy(+o: U32, +i: U32, +len: U32, dst: Array<U32>, src: Array<U32>) -> A2:
  memcpy.go(U32.is_ge(len, 16), o, i, len, dst, src)

# sha_transform
# -------------

def rot(+x: U32, +n: Nat) -> U32:
  ((x << n) .|. (x >> (32n - n : Nat)) : U32)

def f1(+x: U32, +y: U32, +z: U32) -> U32:
  ((x .&. y) .|. (U32.not(x) .&. z) : U32)

def f2(+x: U32, +y: U32, +z: U32) -> U32:
  ((x .^. y) .^. z : U32)

def f3(+x: U32, +y: U32, +z: U32) -> U32:
  (((x .&. y) .|. (x .&. z)) .|. (y .&. z) : U32)

def f4(+x: U32, +y: U32, +z: U32) -> U32:
  ((x .^. y) .^. z : U32)

# W[i] = sha_info->data[i], the word at data bytes 4i .. 4i + 3
@unsafe def wload.at(n: Nat, +i: U32, w: Array<U32>, q: Q) -> A2:
  Q{data, +b0, +b1, +b2, +b3} = q
  wload(n, (i + 1 : U32), w[i] <- (((b0 .|. (b1 << 8n)) .|. (b2 << 16n)) .|. (b3 << 24n) : U32), data)

@unsafe def wload(n: Nat, +i: U32, w: Array<U32>, data: Array<U32>) -> A2:
  match n:
    case 0n:
      A2{w, data}
    case 1n+p:
      wload.at(p, i, w, get4((i * 4 : U32), data))

# W[i] = W[i - 3] ^ W[i - 8] ^ W[i - 14] ^ W[i - 16]
@unsafe def wexp.d(p: Nat, +i: U32, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (w, +y) = r
  wexp(p, (i + 1 : U32), w[i] <- (x .^. y : U32))

@unsafe def wexp.c(p: Nat, +i: U32, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (w, +y) = r
  wexp.d(p, i, (x .^. y : U32), w[(i - 16 : U32)])

@unsafe def wexp.b(p: Nat, +i: U32, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (w, +y) = r
  wexp.c(p, i, (x .^. y : U32), w[(i - 14 : U32)])

@unsafe def wexp.a(p: Nat, +i: U32, r: Array<U32> & U32) -> Array<U32>:
  (w, +x) = r
  wexp.b(p, i, x, w[(i - 8 : U32)])

@unsafe def wexp(n: Nat, +i: U32, w: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      w
    case 1n+p:
      wexp.a(p, i, w[(i - 3 : U32)])

# the round state: W and A, B, C, D, E
type V is Type:
  V{w: Array<U32>, a: U32, b: U32, c: U32, d: U32, e: U32}

# FUNC(n, i): temp = ROT32(A, 5) + fn(B, C, D) + E + W[i] + CONSTn;
# E = D; D = C; C = ROT32(B, 30); B = A; A = temp
@unsafe def r1.at(p: Nat, +i: U32, +a: U32, +b: U32, +c: U32, +d: U32, +e: U32, q: Array<U32> & U32) -> V:
  (w, +x) = q
  r1(p, (i + 1 : U32), V{w, (((rot(a, 5n) + f1(b, c, d)) + e) + x + 1518500249 : U32), a, rot(b, 30n), c, d})

@unsafe def r1(n: Nat, +i: U32, v: V) -> V:
  match n:
    case 0n:
      v
    case 1n+p:
      V{w, +a, +b, +c, +d, +e} = v
      r1.at(p, i, a, b, c, d, e, w[i])

@unsafe def r2.at(p: Nat, +i: U32, +a: U32, +b: U32, +c: U32, +d: U32, +e: U32, q: Array<U32> & U32) -> V:
  (w, +x) = q
  r2(p, (i + 1 : U32), V{w, (((rot(a, 5n) + f2(b, c, d)) + e) + x + 1859775393 : U32), a, rot(b, 30n), c, d})

@unsafe def r2(n: Nat, +i: U32, v: V) -> V:
  match n:
    case 0n:
      v
    case 1n+p:
      V{w, +a, +b, +c, +d, +e} = v
      r2.at(p, i, a, b, c, d, e, w[i])

@unsafe def r3.at(p: Nat, +i: U32, +a: U32, +b: U32, +c: U32, +d: U32, +e: U32, q: Array<U32> & U32) -> V:
  (w, +x) = q
  r3(p, (i + 1 : U32), V{w, (((rot(a, 5n) + f3(b, c, d)) + e) + x + 2400959708 : U32), a, rot(b, 30n), c, d})

@unsafe def r3(n: Nat, +i: U32, v: V) -> V:
  match n:
    case 0n:
      v
    case 1n+p:
      V{w, +a, +b, +c, +d, +e} = v
      r3.at(p, i, a, b, c, d, e, w[i])

@unsafe def r4.at(p: Nat, +i: U32, +a: U32, +b: U32, +c: U32, +d: U32, +e: U32, q: Array<U32> & U32) -> V:
  (w, +x) = q
  r4(p, (i + 1 : U32), V{w, (((rot(a, 5n) + f4(b, c, d)) + e) + x + 3395469782 : U32), a, rot(b, 30n), c, d})

@unsafe def r4(n: Nat, +i: U32, v: V) -> V:
  match n:
    case 0n:
      v
    case 1n+p:
      V{w, +a, +b, +c, +d, +e} = v
      r4.at(p, i, a, b, c, d, e, w[i])

# digest[0 .. 4] += A .. E
def transform.i(+lo: U32, +hi: U32, data: Array<U32>, w: Array<U32>, +e: U32, r: Array<U32> & U32) -> Info:
  (dig, +de) = r
  Info{dig[4] <- (de + e : U32), lo, hi, data, w}

def transform.h(+lo: U32, +hi: U32, data: Array<U32>, w: Array<U32>, +e: U32, dig: Array<U32>) -> Info:
  transform.i(lo, hi, data, w, e, dig[4])

def transform.g(+lo: U32, +hi: U32, data: Array<U32>, w: Array<U32>, +a: U32, +b: U32, +c: U32, +d: U32, +e: U32, q: Q) -> Info:
  Q{dig, +da, +db, +dc, +dd} = q
  transform.h(lo, hi, data, w, e, set4(dig, 0, (da + a : U32), (db + b : U32), (dc + c : U32), (dd + d : U32)))

def transform.f(+lo: U32, +hi: U32, data: Array<U32>, dig: Array<U32>, v: V) -> Info:
  V{w, +a, +b, +c, +d, +e} = v
  transform.g(lo, hi, data, w, a, b, c, d, e, get4(0, dig))

def transform.e(+lo: U32, +hi: U32, data: Array<U32>, w: Array<U32>, +a: U32, +b: U32, +c: U32, +d: U32, r: Array<U32> & U32) -> Info:
  (dig, +e) = r
  transform.f(lo, hi, data, dig, r4(20n, 60, r3(20n, 40, r2(20n, 20, r1(20n, 0, V{w, a, b, c, d, e})))))

def transform.d(+lo: U32, +hi: U32, data: Array<U32>, w: Array<U32>, q: Q) -> Info:
  Q{dig, +a, +b, +c, +d} = q
  transform.e(lo, hi, data, w, a, b, c, d, dig[4])

def transform.w(dig: Array<U32>, +lo: U32, +hi: U32, r: A2) -> Info:
  A2{w, data} = r
  transform.d(lo, hi, data, wexp(64n, 16, w), get4(0, dig))

def transform(i: Info) -> Info:
  Info{dig, +lo, +hi, data, w} = i
  transform.w(dig, lo, hi, wload(16n, 0, w, data))

# sha_byte_reverse(data, 64): reverse the bytes of each of the 16 words
@unsafe def brev.at(n: Nat, +i: U32, q: Q) -> Array<U32>:
  Q{data, +b0, +b1, +b2, +b3} = q
  brev(n, (i + 4 : U32), set4(data, i, b3, b2, b1, b0))

@unsafe def brev(n: Nat, +i: U32, data: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      data
    case 1n+p:
      brev.at(p, i, get4(i, data))

# sha_init
def init(i: Info) -> Info:
  Info{dig, _, _, data, w} = i
  dig = set4(dig, 0, 1732584193, 4023233417, 2562383102, 271733878)
  Info{dig[4] <- 3285377520, 0, 0, memset(64n, 0, 0, data), w}

# sha_update
# ----------

type IB is Type:
  IB{info: Info, buf: Array<U32>}

def utail.at(dig: Array<U32>, +lo: U32, +hi: U32, w: Array<U32>, r: A2) -> IB:
  A2{data, buf} = r
  IB{Info{dig, lo, hi, data, w}, buf}

# sha_glibc_memcpy(sha_info->data, buffer, count)
def utail(+off: U32, +count: U32, i: Info, buf: Array<U32>) -> IB:
  Info{dig, +lo, +hi, data, w} = i
  utail.at(dig, lo, hi, w, memcpy(0, off, count, data, buf))

# while (count >= SHA_BLOCKSIZE): copy, reverse, transform the block at off
@unsafe def uloop.cp(p: Nat, +off: U32, +count: U32, dig: Array<U32>, +lo: U32, +hi: U32, w: Array<U32>, r: A2) -> IB:
  A2{data, buf} = r
  uloop(p, (off + 64 : U32), (count - 64 : U32), transform(Info{dig, lo, hi, brev(16n, 0, data), w}), buf)

@unsafe def uloop.at(p: Nat, +off: U32, +count: U32, go: Bool, i: Info, buf: Array<U32>) -> IB:
  match go:
    case True{}:
      Info{dig, +lo, +hi, data, w} = i
      uloop.cp(p, off, count, dig, lo, hi, w, memcpy(0, off, 64, data, buf))
    case False{}:
      utail(off, count, i, buf)

@unsafe def uloop(f: Nat, +off: U32, +count: U32, i: Info, buf: Array<U32>) -> IB:
  match f:
    case 0n:
      utail(off, count, i, buf)
    case 1n+p:
      uloop.at(p, off, count, U32.is_ge(count, 64), i, buf)

# sha_update(sha_info, buffer, count)
def update(i: Info, buf: Array<U32>, +count: U32) -> IB:
  Info{dig, +lo, +hi, data, w} = i
  +bits = (count << 3n : U32)
  +hi1 = Bool.pick(U32, U32.is_lt((lo + bits : U32), lo), (hi + 1 : U32), hi)
  uloop(U32.to_nat(count), 0, count, Info{dig, (lo + bits : U32), (hi1 + (count >> 29n) : U32), data, w}, buf)

# sha_final
# ---------

# reverse, data[14] = hi_bit_count, data[15] = lo_bit_count, transform
def final.end(+lo_bits: U32, +hi_bits: U32, i: Info) -> Info:
  Info{dig, +lo, +hi, data, w} = i
  data = put_word(brev(16n, 0, data), 56, hi_bits)
  transform(Info{dig, lo, hi, put_word(data, 60, lo_bits), w})

def final.big(+lo_bits: U32, +hi_bits: U32, i: Info) -> Info:
  Info{dig, +lo, +hi, data, w} = i
  final.end(lo_bits, hi_bits, Info{dig, lo, hi, memset(56n, 0, 0, data), w})

def final.go(big: Bool, +count: U32, +lo: U32, +hi: U32, dig: Array<U32>, w: Array<U32>, data: Array<U32>) -> Info:
  match big:
    case True{}:
      final.big(lo, hi, transform(Info{dig, lo, hi, brev(16n, 0, memset(U32.to_nat((64 - count : U32)), count, 0, data)), w}))
    case False{}:
      final.end(lo, hi, Info{dig, lo, hi, memset(U32.to_nat((56 - count : U32)), count, 0, data), w})

def final(i: Info) -> Info:
  Info{dig, +lo, +hi, data, w} = i
  +count = ((lo >> 3n) .&. 63 : U32)
  final.go(U32.is_gt((count + 1 : U32), 56), (count + 1 : U32), lo, hi, dig, w, data[count] <- 128)

# sha_stream
# ----------

type F is Type:
  F{inp: Array<U32>, buf: Array<U32>, n: U32}

def fread.at(+n: U32, r: A2) -> F:
  A2{buf, inp} = r
  F{inp, buf, n}

# sha_fread(data, 1, BLOCK_SIZE, fin) at cur_pos pos
def fread(+pos: U32, +size: U32, inp: Array<U32>, buf: Array<U32>) -> F:
  +left = (size - pos : U32)
  +n = Bool.pick(U32, U32.is_ge(left, 8192), 8192, left)
  fread.at(n, copy(U32.to_nat(n), 0, pos, buf, inp))

type SR is Type:
  SR{info: Info, inp: Array<U32>, buf: Array<U32>}

@unsafe def stream.up(p: Nat, +pos: U32, inp: Array<U32>, r: IB) -> SR:
  IB{i, buf} = r
  stream(p, pos, i, inp, buf)

@unsafe def stream.go(p: Nat, +pos: U32, go: Bool, +n: U32, i: Info, inp: Array<U32>, buf: Array<U32>) -> SR:
  match go:
    case True{}:
      stream.up(p, pos, inp, update(i, buf, n))
    case False{}:
      SR{final(i), inp, buf}

@unsafe def stream.rd(p: Nat, +pos: U32, i: Info, r: F) -> SR:
  F{inp, buf, +n} = r
  stream.go(p, (pos + n : U32), U32.is_gt(n, 0), n, i, inp, buf)

# while ((i = sha_fread(data, 1, BLOCK_SIZE, fin)) > 0) sha_update(...);
# sha_final(sha_info)
@unsafe def stream(f: Nat, +pos: U32, i: Info, inp: Array<U32>, buf: Array<U32>) -> SR:
  match f:
    case 0n:
      SR{final(i), inp, buf}
    case 1n+p:
      stream.rd(p, pos, i, fread(pos, 32743, inp, buf))

# Runs
# ----

def SIZE() -> U32:
  32743

@unsafe def runs.h5(p: Nat, +k: U32, +h: U32, +lo: U32, +hi: U32, data: Array<U32>, w: Array<U32>, inp: Array<U32>, buf: Array<U32>, r: Array<U32> & U32) -> U32:
  (dig, +e) = r
  runs(p, (k + 1 : U32), (h * 31 + e : U32), SR{Info{dig, lo, hi, data, w}, inp, buf})

@unsafe def runs.h(p: Nat, +k: U32, +h: U32, +lo: U32, +hi: U32, data: Array<U32>, w: Array<U32>, inp: Array<U32>, buf: Array<U32>, q: Q) -> U32:
  Q{dig, +a, +b, +c, +d} = q
  runs.h5(p, k, ((((h * 31 + a) * 31 + b) * 31 + c) * 31 + d : U32), lo, hi, data, w, inp, buf, dig[4])

@unsafe def runs.go(p: Nat, +k: U32, +h: U32, s: SR) -> U32:
  SR{i, inp, buf} = s
  Info{dig, +lo, +hi, data, w} = i
  runs.h(p, k, h, lo, hi, data, w, inp, buf, get4(0, dig))

@unsafe def runs.bump(p: Nat, +k: U32, +h: U32, i: Info, buf: Array<U32>, +j: U32, r: Array<U32> & U32) -> U32:
  (inp, +v) = r
  runs.go(p, k, h, stream(8n, 0, init(i), inp[j] <- ((v + 1) .&. 255 : U32), buf))

# run k: input byte k mod 32743 plus 1, then sha_init, sha_main
@unsafe def runs(n: Nat, +k: U32, +h: U32, s: SR) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      SR{i, inp, buf} = s
      +j = (k % SIZE() : U32)
      runs.bump(p, k, h, i, buf, j, inp[j])

# sha_data (input_small.c): 32,742 characters (then a 0 byte), in pieces of
# 1,024
def text0() -> String:
  "KurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonneguKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedB"

def text1() -> String:
  "uttrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestof"

def text2() -> String:
  "myadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworryKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonneguKurtVonnegutsCom"

def text3() -> String:
  "mencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllook"

def text4() -> String:
  "backatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthattsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefutureKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscree"

def text5() -> String:
  "nwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedY"

def text6() -> String:
  "ouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepoweraKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutur"

def text7() -> String:
  "eOrworrybutknowthatKurtVonneguKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryou"

def text8() -> String:
  "thuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthattsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefutureKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97Wearsunscreen"

def text9() -> String:
  "IfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibi"

def text10() -> String:
  "litylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepoweraKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYo"

def text11() -> String:
  "uarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonneguKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermind"

def text12() -> String:
  "YouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthattsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefutureKurtVonnegutsCommencementAddressatMI"

def text13() -> String:
  "TLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourse"

def text14() -> String:
  "lfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatsunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyo"

def text15() -> String:
  "fyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatndbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatsunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatndbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoullloo"

def text16() -> String:
  "kbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatsunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatbutknowthattsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefutureKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereli"

def text17() -> String:
  "ablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadie"

def text18() -> String:
  "sandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatsunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworry"

def text19() -> String:
  "aboutthefutureOrworrybutknowthat\nKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonneguKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandb"

def text20() -> String:
  "eautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenp"

def text21() -> String:
  "rovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworryKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutkn"

def text22() -> String:
  "owthatKurtVonneguKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyve"

def text23() -> String:
  "fadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthattsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefutureKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldoffer"

def text24() -> String:
  "youonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybefore"

def text25() -> String:
  "youandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepoweraKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfata"

def text26() -> String:
  "syouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonneguKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotund"

def text27() -> String:
  "erstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthattsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefutureKurtVonnegutsCommencementAddressatMITLadiesandgen"

def text28() -> String:
  "tlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallin"

def text29() -> String:
  "awayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepoweraKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforey"

def text30() -> String:
  "ouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonneguKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepow"

def text31() -> String:
  "erandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthattsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldoffery\n"

def load(s: String, +i: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SNil{}:
      a
    case SCon{c, t}:
      load(t, (i + 1 : U32), a[i] <- Char.to_u32(c))

def input() -> Array<U32>:
  a = Array.new(U32, 15n, 0)
  a = load(text0(), 0, a)
  a = load(text1(), 1024, a)
  a = load(text2(), 2048, a)
  a = load(text3(), 3072, a)
  a = load(text4(), 4096, a)
  a = load(text5(), 5120, a)
  a = load(text6(), 6144, a)
  a = load(text7(), 7168, a)
  a = load(text8(), 8192, a)
  a = load(text9(), 9216, a)
  a = load(text10(), 10240, a)
  a = load(text11(), 11264, a)
  a = load(text12(), 12288, a)
  a = load(text13(), 13312, a)
  a = load(text14(), 14336, a)
  a = load(text15(), 15360, a)
  a = load(text16(), 16384, a)
  a = load(text17(), 17408, a)
  a = load(text18(), 18432, a)
  a = load(text19(), 19456, a)
  a = load(text20(), 20480, a)
  a = load(text21(), 21504, a)
  a = load(text22(), 22528, a)
  a = load(text23(), 23552, a)
  a = load(text24(), 24576, a)
  a = load(text25(), 25600, a)
  a = load(text26(), 26624, a)
  a = load(text27(), 27648, a)
  a = load(text28(), 28672, a)
  a = load(text29(), 29696, a)
  a = load(text30(), 30720, a)
  a = load(text31(), 31744, a)
  a

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, SR{Info{Array.new(U32, 3n, 0), 0, 0, Array.new(U32, 6n, 0), Array.new(U32, 7n, 0)}, input(), Array.new(U32, 13n, 0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(10000n, List.length(&1, String, args))))
