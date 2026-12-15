# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's md5 (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/md5/md5.c, the MD5 of Netbench's Diffie-Hellman application);
# deviations in tacle/README.md.
# Derived from the RSA Data Security, Inc. MD5 Message-Digest Algorithm.
# Licence: MIT for this port, under RSA Data Security, Inc.'s conditions for
# derivative works (its header, kept in tacle/reference/md5/md5.c): "License
# is also granted to make and use derivative works provided that such works
# are identified as 'derived from the RSA Data Security, Inc. MD5
# Message-Digest Algorithm' in all material mentioning or referencing the
# derived work." RSA Data Security, Inc. makes no representations concerning
# either the merchantability of this software or the suitability of this
# software for any particular purpose. It is provided "as is" without express
# or implied warranty of any kind.
#
# md5: RSAREF's random-structure seeding, RUNS times: md5_main seeds one
# random structure, then another ten times; each seeding mixes the seed byte
# in 256 times, each mix an MD5 (init, update with the 1 byte, final: pad,
# length, one md5_transform) whose 16-byte digest is added into the 128-bit
# state. Run k uses seed byte k mod 256 (TACLeBench: always 0), so every run
# does the same 2,816 MD5s. Bytes are one per U32 slot of an Array<U32>
# (buffer, digest, padding, state); MD5's state, count and block words are
# Array<U32>s too. Prints the run count and a hash (h = h * 31 + byte) of
# both random structures' 16 state bytes after every run. RUNS is 2,500 times
# the number of command-line words (1 with no arguments).

import Base

# MD5 context (C: MD5_CTX: state[16], count[2], buffer[64]) and
# md5_transform's x[16], allocated once and passed along with it
type Ctx is Type:
  Ctx{st: Array<U32>, cnt: Array<U32>, buf: Array<U32>, x: Array<U32>}

# the arrays a seeding works on: the context, md5_RandomUpdate's digest[64],
# md5_final's bits[8], md5_PADDING[64] and the seed byte
type W is Type:
  W{ctx: Ctx, dig: Array<U32>, bits: Array<U32>, pad: Array<U32>, seed: Array<U32>}

# C: R_RANDOM_STRUCT (bytesNeeded, state[16], outputAvailable; output[16] is
# never used)
type RS is Type:
  RS{need: U32, st: Array<U32>, avail: U32}

type RW is Type:
  RW{rs: RS, w: W}

# an array and four words read from it (also MD5's a, b, c, d with x)
type Q is Type:
  Q{arr: Array<U32>, a: U32, b: U32, c: U32, d: U32}

type A2 is Type:
  A2{a: Array<U32>, b: Array<U32>}

# the context and the input array md5_update read from
type CI is Type:
  CI{ctx: Ctx, inp: Array<U32>}

type T3 is Type:
  T3{st: Array<U32>, blk: Array<U32>, x: Array<U32>}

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

# md5_memset / md5_memset_x: n slots from i set to v
def memset(n: Nat, +i: U32, +v: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      memset(p, (i + 1 : U32), v, a[i] <- v)

# md5_memcpy: n slots from src[i] to dst[o]
@unsafe def memcpy.at(n: Nat, +o: U32, +i: U32, dst: Array<U32>, r: Array<U32> & U32) -> A2:
  (src, +v) = r
  memcpy(n, (o + 1 : U32), (i + 1 : U32), dst[o] <- v, src)

@unsafe def memcpy(n: Nat, +o: U32, +i: U32, dst: Array<U32>, src: Array<U32>) -> A2:
  match n:
    case 0n:
      A2{dst, src}
    case 1n+p:
      memcpy.at(p, o, i, dst, src[i])

# MD5 basics
# ----------

def F(+x: U32, +y: U32, +z: U32) -> U32:
  ((x .&. y) .|. (U32.not(x) .&. z) : U32)

def G(+x: U32, +y: U32, +z: U32) -> U32:
  ((x .&. z) .|. (y .&. U32.not(z)) : U32)

def H(+x: U32, +y: U32, +z: U32) -> U32:
  ((x .^. y) .^. z : U32)

def I(+x: U32, +y: U32, +z: U32) -> U32:
  (y .^. (x .|. U32.not(z)) : U32)

def rotl(+x: U32, +n: Nat) -> U32:
  ((x << n) .|. (x >> (32n - n : Nat)) : U32)

# FF, GG, HH, II: a = b + ROTATE_LEFT(a + f(b, c, d) + x[k] + ac, s), with
# the next step's names rotated (a, b, c, d := d, a, b, c), so a step always
# updates the first word

def FF.go(+s: Nat, +ac: U32, +a: U32, +b: U32, +c: U32, +d: U32, r: Array<U32> & U32) -> Q:
  (x, +v) = r
  Q{x, d, (rotl((a + F(b, c, d) + v + ac : U32), s) + b : U32), b, c}

def FF(+k: U32, +s: Nat, +ac: U32, q: Q) -> Q:
  Q{x, +a, +b, +c, +d} = q
  FF.go(s, ac, a, b, c, d, x[k])

def GG.go(+s: Nat, +ac: U32, +a: U32, +b: U32, +c: U32, +d: U32, r: Array<U32> & U32) -> Q:
  (x, +v) = r
  Q{x, d, (rotl((a + G(b, c, d) + v + ac : U32), s) + b : U32), b, c}

def GG(+k: U32, +s: Nat, +ac: U32, q: Q) -> Q:
  Q{x, +a, +b, +c, +d} = q
  GG.go(s, ac, a, b, c, d, x[k])

def HH.go(+s: Nat, +ac: U32, +a: U32, +b: U32, +c: U32, +d: U32, r: Array<U32> & U32) -> Q:
  (x, +v) = r
  Q{x, d, (rotl((a + H(b, c, d) + v + ac : U32), s) + b : U32), b, c}

def HH(+k: U32, +s: Nat, +ac: U32, q: Q) -> Q:
  Q{x, +a, +b, +c, +d} = q
  HH.go(s, ac, a, b, c, d, x[k])

def II.go(+s: Nat, +ac: U32, +a: U32, +b: U32, +c: U32, +d: U32, r: Array<U32> & U32) -> Q:
  (x, +v) = r
  Q{x, d, (rotl((a + I(b, c, d) + v + ac : U32), s) + b : U32), b, c}

def II(+k: U32, +s: Nat, +ac: U32, q: Q) -> Q:
  Q{x, +a, +b, +c, +d} = q
  II.go(s, ac, a, b, c, d, x[k])

# the 64 steps of md5_transform
def rounds(r: Q) -> Q:
  r = FF(0, 7n, 3614090360, r) # 1: 0xd76aa478
  r = FF(1, 12n, 3905402710, r) # 2: 0xe8c7b756
  r = FF(2, 17n, 606105819, r) # 3: 0x242070db
  r = FF(3, 22n, 3250441966, r) # 4: 0xc1bdceee
  r = FF(4, 7n, 4118548399, r) # 5: 0xf57c0faf
  r = FF(5, 12n, 1200080426, r) # 6: 0x4787c62a
  r = FF(6, 17n, 2821735955, r) # 7: 0xa8304613
  r = FF(7, 22n, 4249261313, r) # 8: 0xfd469501
  r = FF(8, 7n, 1770035416, r) # 9: 0x698098d8
  r = FF(9, 12n, 2336552879, r) # 10: 0x8b44f7af
  r = FF(10, 17n, 4294925233, r) # 11: 0xffff5bb1
  r = FF(11, 22n, 2304563134, r) # 12: 0x895cd7be
  r = FF(12, 7n, 1804603682, r) # 13: 0x6b901122
  r = FF(13, 12n, 4254626195, r) # 14: 0xfd987193
  r = FF(14, 17n, 2792965006, r) # 15: 0xa679438e
  r = FF(15, 22n, 1236535329, r) # 16: 0x49b40821
  r = GG(1, 5n, 4129170786, r) # 17: 0xf61e2562
  r = GG(6, 9n, 3225465664, r) # 18: 0xc040b340
  r = GG(11, 14n, 643717713, r) # 19: 0x265e5a51
  r = GG(0, 20n, 3921069994, r) # 20: 0xe9b6c7aa
  r = GG(5, 5n, 3593408605, r) # 21: 0xd62f105d
  r = GG(10, 9n, 38016083, r) # 22: 0x2441453
  r = GG(15, 14n, 3634488961, r) # 23: 0xd8a1e681
  r = GG(4, 20n, 3889429448, r) # 24: 0xe7d3fbc8
  r = GG(9, 5n, 568446438, r) # 25: 0x21e1cde6
  r = GG(14, 9n, 3275163606, r) # 26: 0xc33707d6
  r = GG(3, 14n, 4107603335, r) # 27: 0xf4d50d87
  r = GG(8, 20n, 1163531501, r) # 28: 0x455a14ed
  r = GG(13, 5n, 2850285829, r) # 29: 0xa9e3e905
  r = GG(2, 9n, 4243563512, r) # 30: 0xfcefa3f8
  r = GG(7, 14n, 1735328473, r) # 31: 0x676f02d9
  r = GG(12, 20n, 2368359562, r) # 32: 0x8d2a4c8a
  r = HH(5, 4n, 4294588738, r) # 33: 0xfffa3942
  r = HH(8, 11n, 2272392833, r) # 34: 0x8771f681
  r = HH(11, 16n, 1839030562, r) # 35: 0x6d9d6122
  r = HH(14, 23n, 4259657740, r) # 36: 0xfde5380c
  r = HH(1, 4n, 2763975236, r) # 37: 0xa4beea44
  r = HH(4, 11n, 1272893353, r) # 38: 0x4bdecfa9
  r = HH(7, 16n, 4139469664, r) # 39: 0xf6bb4b60
  r = HH(10, 23n, 3200236656, r) # 40: 0xbebfbc70
  r = HH(13, 4n, 681279174, r) # 41: 0x289b7ec6
  r = HH(0, 11n, 3936430074, r) # 42: 0xeaa127fa
  r = HH(3, 16n, 3572445317, r) # 43: 0xd4ef3085
  r = HH(6, 23n, 76029189, r) # 44: 0x4881d05
  r = HH(9, 4n, 3654602809, r) # 45: 0xd9d4d039
  r = HH(12, 11n, 3873151461, r) # 46: 0xe6db99e5
  r = HH(15, 16n, 530742520, r) # 47: 0x1fa27cf8
  r = HH(2, 23n, 3299628645, r) # 48: 0xc4ac5665
  r = II(0, 6n, 4096336452, r) # 49: 0xf4292244
  r = II(7, 10n, 1126891415, r) # 50: 0x432aff97
  r = II(14, 15n, 2878612391, r) # 51: 0xab9423a7
  r = II(5, 21n, 4237533241, r) # 52: 0xfc93a039
  r = II(12, 6n, 1700485571, r) # 53: 0x655b59c3
  r = II(3, 10n, 2399980690, r) # 54: 0x8f0ccc92
  r = II(10, 15n, 4293915773, r) # 55: 0xffeff47d
  r = II(1, 21n, 2240044497, r) # 56: 0x85845dd1
  r = II(8, 6n, 1873313359, r) # 57: 0x6fa87e4f
  r = II(15, 10n, 4264355552, r) # 58: 0xfe2ce6e0
  r = II(6, 15n, 2734768916, r) # 59: 0xa3014314
  r = II(13, 21n, 1309151649, r) # 60: 0x4e0811a1
  r = II(4, 6n, 4149444226, r) # 61: 0xf7537e82
  r = II(11, 10n, 3174756917, r) # 62: 0xbd3af235
  r = II(2, 15n, 718787259, r) # 63: 0x2ad7d2bb
  r = II(9, 21n, 3951481745, r) # 64: 0xeb86d391
  r

# md5_decode: x[i] = the little-endian word at blk[j .. j + 3], 16 words
@unsafe def decode.w(n: Nat, +i: U32, +j: U32, x: Array<U32>, q: Q) -> A2:
  Q{blk, +b0, +b1, +b2, +b3} = q
  decode(n, (i + 1 : U32), (j + 4 : U32), x[i] <- (((b0 .|. (b1 << 8n)) .|. (b2 << 16n)) .|. (b3 << 24n) : U32), blk)

@unsafe def decode(n: Nat, +i: U32, +j: U32, x: Array<U32>, blk: Array<U32>) -> A2:
  match n:
    case 0n:
      A2{x, blk}
    case 1n+p:
      decode.w(p, i, j, x, get4(j, blk))

# md5_encode: out[j .. j + 3] = the bytes of inp[i], little-endian
@unsafe def encode.w(n: Nat, +i: U32, +j: U32, out: Array<U32>, r: Array<U32> & U32) -> A2:
  (inp, +w) = r
  encode(n, (i + 1 : U32), (j + 4 : U32), set4(out, j, (w .&. 255 : U32), ((w >> 8n) .&. 255 : U32), ((w >> 16n) .&. 255 : U32), ((w >> 24n) .&. 255 : U32)), inp)

@unsafe def encode(n: Nat, +i: U32, +j: U32, out: Array<U32>, inp: Array<U32>) -> A2:
  match n:
    case 0n:
      A2{out, inp}
    case 1n+p:
      encode.w(p, i, j, out, inp[i])

# md5_transform(state, blk + off)
def transform.end(blk: Array<U32>, r: Q, s: Q) -> T3:
  Q{x, +a, +b, +c, +d} = r
  Q{st, +sa, +sb, +sc, +sd} = s
  T3{set4(st, 0, (sa + a : U32), (sb + b : U32), (sc + c : U32), (sd + d : U32)), blk, memset(16n, 0, 0, x)}

def transform.rd(blk: Array<U32>, st: Array<U32>, r: Q) -> T3:
  transform.end(blk, r, get4(0, st))

def transform.st(blk: Array<U32>, x: Array<U32>, s: Q) -> T3:
  Q{st, +a, +b, +c, +d} = s
  transform.rd(blk, st, rounds(Q{x, a, b, c, d}))

def transform.dec(st: Array<U32>, r: A2) -> T3:
  A2{x, blk} = r
  transform.st(blk, x, get4(0, st))

def transform(+off: U32, st: Array<U32>, blk: Array<U32>, x: Array<U32>) -> T3:
  transform.dec(st, decode(16n, 0, off, x, blk))

# MD5 init, update, final
# ----------------------

# md5_orig_init
def orig_init(c: Ctx) -> Ctx:
  Ctx{st, cnt, buf, x} = c
  cnt[1] <- 0
  cnt[0] <- 0
  st = set4(st, 0, 1732584193, 4023233417, 2562383102, 271733878)
  st = set4(st, 4, 0, 0, 0, 0)
  st = set4(st, 8, 0, 0, 0, 0)
  Ctx{set4(st, 12, 0, 0, 0, 0), cnt, buf, x}

# md5_update(ctx, inp, len)

# buffer the remaining input: buf[index ..] = inp[i .. len - 1]
def update.fin(st: Array<U32>, cnt: Array<U32>, x: Array<U32>, r: A2) -> CI:
  A2{buf, inp} = r
  CI{Ctx{st, cnt, buf, x}, inp}

def update.tail(+len: U32, +index: U32, +i: U32, c: Ctx, inp: Array<U32>) -> CI:
  Ctx{st, cnt, buf, x} = c
  update.fin(st, cnt, x, memcpy(U32.to_nat((len - i : U32)), index, i, buf, inp))

# for (i = partLen; i + 63 < inputLen; i += 64) md5_transform(state, &input[i])
@unsafe def update.loop.at(p: Nat, +i: U32, +len: U32, cnt: Array<U32>, buf: Array<U32>, go: Bool, t: T3) -> CI:
  match go:
    case True{}:
      T3{st, inp, x} = t
      update.loop(p, (i + 64 : U32), len, cnt, buf, transform(i, st, inp, x))
    case False{}:
      T3{st, inp, x} = t
      update.tail(len, 0, i, Ctx{st, cnt, buf, x}, inp)

@unsafe def update.loop(f: Nat, +i: U32, +len: U32, cnt: Array<U32>, buf: Array<U32>, t: T3) -> CI:
  match f:
    case 0n:
      T3{st, inp, x} = t
      update.tail(len, 0, i, Ctx{st, cnt, buf, x}, inp)
    case 1n+p:
      update.loop.at(p, i, len, cnt, buf, U32.is_lt((i + 63 : U32), len), t)

def update.big.t(+len: U32, +partLen: U32, cnt: Array<U32>, inp: Array<U32>, t: T3) -> CI:
  T3{st, buf, x} = t
  update.loop(U32.to_nat(len), partLen, len, cnt, buf, T3{st, inp, x})

def update.big(+len: U32, +partLen: U32, st: Array<U32>, cnt: Array<U32>, x: Array<U32>, r: A2) -> CI:
  A2{buf, inp} = r
  update.big.t(len, partLen, cnt, inp, transform(0, st, buf, x))

def update.go(big: Bool, +len: U32, +index: U32, +partLen: U32, c: Ctx, inp: Array<U32>) -> CI:
  match big:
    case True{}:
      Ctx{st, cnt, buf, x} = c
      update.big(len, partLen, st, cnt, x, memcpy(U32.to_nat(partLen), index, 0, buf, inp))
    case False{}:
      update.tail(len, index, 0, c, inp)

def update.c1(+len: U32, +index: U32, +carry: U32, st: Array<U32>, buf: Array<U32>, x: Array<U32>, inp: Array<U32>, r: Array<U32> & U32) -> CI:
  (cnt, +c1) = r
  +partLen = (64 - index : U32)
  update.go(U32.is_ge(len, partLen), len, index, partLen, Ctx{st, cnt[1] <- ((c1 + carry) + (len >> 29n) : U32), buf, x}, inp)

def update.c0(+len: U32, st: Array<U32>, buf: Array<U32>, x: Array<U32>, inp: Array<U32>, r: Array<U32> & U32) -> CI:
  (cnt, +c0) = r
  +index = ((c0 >> 3n) .&. 63 : U32)
  +n0 = (c0 + (len << 3n) : U32)
  cnt[0] <- n0
  update.c1(len, index, Bool.pick(U32, U32.is_lt(n0, (len << 3n : U32)), 1, 0), st, buf, x, inp, cnt[1])

def update(c: Ctx, inp: Array<U32>, +len: U32) -> CI:
  Ctx{st, cnt, buf, x} = c
  update.c0(len, st, buf, x, inp, cnt[0])

# md5_final(digest, ctx)
def final.enc(cnt: Array<U32>, buf: Array<U32>, x: Array<U32>, bits: Array<U32>, pad: Array<U32>, seed: Array<U32>, r: A2) -> W:
  A2{dig, st} = r
  W{Ctx{memset(16n, 0, 0, st), memset(2n, 0, 0, cnt), memset(64n, 0, 0, buf), x}, dig, bits, pad, seed}

def final.len(dig: Array<U32>, pad: Array<U32>, seed: Array<U32>, r: CI) -> W:
  CI{c, bits} = r
  Ctx{st, cnt, buf, x} = c
  final.enc(cnt, buf, x, bits, pad, seed, encode(16n, 0, 0, dig, st))

def final.pad(dig: Array<U32>, bits: Array<U32>, seed: Array<U32>, r: CI) -> W:
  CI{c, pad} = r
  final.len(dig, pad, seed, update(c, bits, 8))

def final.idx(dig: Array<U32>, bits: Array<U32>, pad: Array<U32>, seed: Array<U32>, st: Array<U32>, buf: Array<U32>, x: Array<U32>, r: Array<U32> & U32) -> W:
  (cnt, +c0) = r
  +index = ((c0 >> 3n) .&. 63 : U32)
  +padLen = Bool.pick(U32, U32.is_lt(index, 56), (56 - index : U32), (120 - index : U32))
  final.pad(dig, bits, seed, update(Ctx{st, cnt, buf, x}, pad, padLen))

def final.bits(dig: Array<U32>, pad: Array<U32>, seed: Array<U32>, st: Array<U32>, buf: Array<U32>, x: Array<U32>, r: A2) -> W:
  A2{bits, cnt} = r
  final.idx(dig, bits, pad, seed, st, buf, x, cnt[0])

def final(w: W) -> W:
  W{c, dig, bits, pad, seed} = w
  Ctx{st, cnt, buf, x} = c
  final.bits(dig, pad, seed, st, buf, x, encode(2n, 0, 0, bits, cnt))

# Random structure
# ----------------

# add the digest into the state, a 128-bit big-endian number:
# x += state[15 - i] + digest[15 - i]; state[15 - i] = x & 255; x >>= 8
@unsafe def addd.s(p: Nat, +i: U32, +x: U32, +s: U32, st: Array<U32>, r: Array<U32> & U32) -> A2:
  (dig, +d) = r
  +y = ((x + s) + d : U32)
  addd(p, (i + 1 : U32), (y >> 8n : U32), st[(15 - i : U32)] <- (y .&. 255 : U32), dig)

@unsafe def addd.d(p: Nat, +i: U32, +x: U32, dig: Array<U32>, r: Array<U32> & U32) -> A2:
  (st, +s) = r
  addd.s(p, i, x, s, st, dig[(15 - i : U32)])

@unsafe def addd(n: Nat, +i: U32, +x: U32, st: Array<U32>, dig: Array<U32>) -> A2:
  match n:
    case 0n:
      A2{st, dig}
    case 1n+p:
      addd.d(p, i, x, dig, st[(15 - i : U32)])

def rupdate.add(+len: U32, +need: U32, +avail: U32, c: Ctx, bits: Array<U32>, pad: Array<U32>, seed: Array<U32>, r: A2) -> RW:
  A2{rst, dig} = r
  +need2 = Bool.pick(U32, U32.is_lt(need, len), 0, (need - len : U32))
  RW{RS{need2, rst, avail}, W{c, memset(64n, 0, 0, dig), bits, pad, seed}}

def rupdate.f(+len: U32, rs: RS, w: W) -> RW:
  RS{+need, rst, +avail} = rs
  W{c, dig, bits, pad, seed} = w
  rupdate.add(len, need, avail, c, bits, pad, seed, addd(16n, 0, 0, rst, dig))

def rupdate.u(+len: U32, rs: RS, dig: Array<U32>, bits: Array<U32>, pad: Array<U32>, r: CI) -> RW:
  CI{c, seed} = r
  rupdate.f(len, rs, final(W{c, dig, bits, pad, seed}))

# md5_R_RandomUpdate(rs, seed, len)
def rupdate(+len: U32, rs: RS, w: W) -> RW:
  W{c, dig, bits, pad, seed} = w
  rupdate.u(len, rs, dig, bits, pad, update(orig_init(c), seed, len))

# md5_R_RandomInit
def rinit(rs: RS) -> RS:
  RS{_, st, _} = rs
  RS{256, memset(16n, 0, 0, st), 0}

# md5_InitRandomStruct: mix in the seed byte until no bytes are needed
@unsafe def irs.next(p: Nat, r: RW) -> RW:
  RW{rs, w} = r
  irs.loop(p, rs, w)

@unsafe def irs.at(p: Nat, stop: Bool, rs: RS, w: W) -> RW:
  match stop:
    case True{}:
      RW{rs, w}
    case False{}:
      irs.next(p, rupdate(1, rs, w))

@unsafe def irs.loop(f: Nat, rs: RS, w: W) -> RW:
  match f:
    case 0n:
      RW{rs, w}
    case 1n+p:
      RS{+need, st, +avail} = rs
      irs.at(p, U32.is_eq(need, 0), RS{need, st, avail}, w)

def irs(rs: RS, w: W) -> RW:
  irs.loop(257n, rinit(rs), w)

# md5_main: seed randomStruct once, then randomStruct2 EXCHANGEKEYS times
type M is Type:
  M{rs: RS, rs2: RS, w: W}

@unsafe def keys.at(n: Nat, rs: RS, r: RW) -> M:
  RW{rs2, w} = r
  keys(n, rs, rs2, w)

@unsafe def keys(n: Nat, rs: RS, rs2: RS, w: W) -> M:
  match n:
    case 0n:
      M{rs, rs2, w}
    case 1n+p:
      keys.at(p, rs, irs(rs2, w))

def md5_main.at(rs2: RS, r: RW) -> M:
  RW{rs, w} = r
  keys(10n, rs, rs2, w)

def md5_main(m: M) -> M:
  M{rs, rs2, w} = m
  md5_main.at(rs2, irs(rs, w))

# Runs
# ----

# h = h * 31 + byte over a 16-byte state
@unsafe def hash.at(p: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  hash(p, (i + 1 : U32), (h * 31 + x : U32), a)

@unsafe def hash(n: Nat, +i: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (a, h)
    case 1n+p:
      hash.at(p, i, h, a[i])

@unsafe def runs.h2(n: Nat, +k: U32, rs: RS, +need: U32, +avail: U32, w: W, r: Array<U32> & U32) -> U32:
  (st2, +h) = r
  runs(n, (k + 1 : U32), h, M{rs, RS{need, st2, avail}, w})

@unsafe def runs.h1(n: Nat, +k: U32, rs2: RS, +need: U32, +avail: U32, w: W, r: Array<U32> & U32) -> U32:
  RS{+need2, st2, +avail2} = rs2
  (st, +h) = r
  runs.h2(n, k, RS{need, st, avail}, need2, avail2, w, hash(16n, 0, h, st2))

@unsafe def runs.at(n: Nat, +h: U32, +k: U32, m: M) -> U32:
  M{rs, rs2, w} = m
  RS{+need, st, +avail} = rs
  runs.h1(n, k, rs2, need, avail, w, hash(16n, 0, h, st))

# run k: md5_main with seed byte k & 255
@unsafe def runs(n: Nat, +k: U32, +h: U32, m: M) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      M{rs, rs2, w} = m
      W{c, dig, bits, pad, seed} = w
      runs.at(p, h, k, md5_main(M{rs, rs2, W{c, dig, bits, pad, seed[0] <- (k .&. 255 : U32)}}))

def ctx0() -> Ctx:
  Ctx{Array.new(U32, 4n, 0), Array.new(U32, 1n, 0), Array.new(U32, 6n, 0), Array.new(U32, 4n, 0)}

# md5_PADDING: 0x80, then 63 zeros
def m0() -> M:
  pad = Array.new(U32, 6n, 0)
  pad[0] <- 128
  M{RS{0, Array.new(U32, 4n, 0), 0}, RS{0, Array.new(U32, 4n, 0), 0}, W{ctx0(), Array.new(U32, 6n, 0), Array.new(U32, 3n, 0), pad, Array.new(U32, 0n, 0)}}

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, m0()))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(2500n, List.length(&1, String, args))))
