# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of kostya/benchmarks @ 5bc68b3705, base64/test-nolib.c (the C
# program with its own encoder and decoder rather than a library's);
# deviations in kostya/README.md.
# Licence: MIT (LICENSES/kostya-benchmarks-MIT, for the program it ports).
#
# Base64: encode a buffer of 131,072 'a' bytes, and decode the result, TRIES
# times each, summing the output sizes. A buffer is an Array<U32> holding one
# byte per cell (C: a char array); the output buffers are allocated once and
# reused by every try (C: a stack array per try, which costs nothing to
# allocate). The encoder reads three bytes and writes four characters through
# a 64-entry table; the decoder strips trailing '=' and line breaks, skips line
# breaks between groups, and turns four characters into three bytes through a
# 256-entry table, failing on a character outside the alphabet. Both check
# themselves on two fixtures first, as the reference does. TRIES is 8192 x
# length(IO.args), as in the reference.

import Base

# a byte buffer and its two tables, threaded together
type B is Type:
  B{src: Array<U32>, dst: Array<U32>, tbl: Array<U32>}

def chars() -> String:
  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

# write a string's bytes into an array from index i
def fill(s: String, +i: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SNil{}:
      a
    case SCon{c, t}:
      fill(t, U32.inc(i), a[i] <- Char.to_u32(c))

def encode_table() -> Array<U32>:
  fill(chars(), 0, [0 : U32*64n])

def in_range(+ch: U32, +lo: U32, +hi: U32) -> Bool:
  U32.is_ge(ch, lo) && U32.is_le(ch, hi)

# init_decode_table: the code of each byte, 0xFFFFFFFF (C: -1) for none
def decode_code(+ch: U32) -> U32:
  Bool.pick(U32, in_range(ch, 65, 90), U32.sub(ch, 65),
  Bool.pick(U32, in_range(ch, 97, 122), U32.sub(ch, 71),
  Bool.pick(U32, in_range(ch, 48, 57), U32.add(ch, 4),
  Bool.pick(U32, U32.is_eq(ch, 43) || U32.is_eq(ch, 45), 62,
  Bool.pick(U32, U32.is_eq(ch, 47) || U32.is_eq(ch, 95), 63, 4294967295)))))

def decode_table.go(n: Nat, +ch: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      decode_table.go(p, U32.inc(ch), a[ch] <- decode_code(ch))

def decode_table() -> Array<U32>:
  decode_table.go(256n, 0, [0 : U32*256n])

# Encoding
# --------

def enc.t4(+o: U32, src: Array<U32>, dst: Array<U32>, r: Array<U32> & U32) -> B:
  (tbl, x) = r
  B{src, dst[U32.add(o, 3)] <- x, tbl}

def enc.t3(+o: U32, +n: U32, src: Array<U32>, dst: Array<U32>, r: Array<U32> & U32) -> B:
  (tbl, x) = r
  enc.t4(o, src, dst[U32.add(o, 2)] <- x, Array.get(U32, tbl, U32.and(U32.shrn(n, 8n), 63)))

def enc.t2(+o: U32, +n: U32, src: Array<U32>, dst: Array<U32>, r: Array<U32> & U32) -> B:
  (tbl, x) = r
  enc.t3(o, n, src, dst[U32.add(o, 1)] <- x, Array.get(U32, tbl, U32.and(U32.shrn(n, 14n), 63)))

def enc.t1(+o: U32, +n: U32, src: Array<U32>, dst: Array<U32>, r: Array<U32> & U32) -> B:
  (tbl, x) = r
  enc.t2(o, n, src, dst[o] <- x, Array.get(U32, tbl, U32.and(U32.shrn(n, 20n), 63)))

def enc.g3(+o: U32, +a: U32, +b: U32, dst: Array<U32>, tbl: Array<U32>, r: Array<U32> & U32) -> B:
  (src, c) = r
  +n = U32.or(U32.or(U32.shln(a, 24n), U32.shln(b, 16n)), U32.shln(c, 8n))
  enc.t1(o, n, src, dst, Array.get(U32, tbl, U32.and(U32.shrn(n, 26n), 63)))

def enc.g2(+i: U32, +o: U32, +a: U32, dst: Array<U32>, tbl: Array<U32>, r: Array<U32> & U32) -> B:
  (src, b) = r
  enc.g3(o, a, b, dst, tbl, Array.get(U32, src, U32.add(i, 2)))

def enc.g1(+i: U32, +o: U32, dst: Array<U32>, tbl: Array<U32>, r: Array<U32> & U32) -> B:
  (src, a) = r
  enc.g2(i, o, a, dst, tbl, Array.get(U32, src, U32.inc(i)))

# one group: three bytes at i to four characters at o
def enc.group(+i: U32, +o: U32, st: B) -> B:
  B{src, dst, tbl} = st
  enc.g1(i, o, dst, tbl, Array.get(U32, src, i))

def enc.groups(n: Nat, +i: U32, +o: U32, st: B) -> B:
  match n:
    case 0n:
      st
    case 1n+p:
      enc.groups(p, U32.add(i, 3), U32.add(o, 4), enc.group(i, o, st))

# the last one or two bytes, padded with '='
def enc.pad2.t2(+o: U32, src: Array<U32>, dst: Array<U32>, r: Array<U32> & U32) -> B:
  (tbl, x) = r
  B{src, dst[U32.add(o, 1)] <- x, tbl}

def enc.pad2.t1(+o: U32, +n: U32, src: Array<U32>, dst: Array<U32>, r: Array<U32> & U32) -> B:
  (tbl, x) = r
  enc.pad2.t2(o, src, dst[o] <- x, Array.get(U32, tbl, U32.and(U32.shrn(n, 12n), 63)))

def enc.pad1.fin(+o: U32, src: Array<U32>, dst: Array<U32>, r: Array<U32> & U32) -> B:
  (tbl, x) = r
  B{src, dst[U32.add(o, 2)] <- x, tbl}

def enc.pad2(+o: U32, +n: U32, src: Array<U32>, dst: Array<U32>, tbl: Array<U32>) -> B:
  enc.pad2.t1(o, n, src, dst, Array.get(U32, tbl, U32.and(U32.shrn(n, 18n), 63)))

def enc.tail.two.c(+o: U32, +n: U32, st: B) -> B:
  B{src, dst, tbl} = st
  enc.pad1.fin(o, src, dst[U32.add(o, 3)] <- 61, Array.get(U32, tbl, U32.and(U32.shrn(n, 6n), 63)))

def enc.tail.two.b(+o: U32, +a: U32, dst: Array<U32>, tbl: Array<U32>, r: Array<U32> & U32) -> B:
  (src, b) = r
  +n = U32.or(U32.shln(a, 16n), U32.shln(b, 8n))
  enc.tail.two.c(o, n, enc.pad2(o, n, src, dst, tbl))

def enc.tail.two(+i: U32, +o: U32, dst: Array<U32>, tbl: Array<U32>, r: Array<U32> & U32) -> B:
  (src, a) = r
  enc.tail.two.b(o, a, dst, tbl, Array.get(U32, src, U32.inc(i)))

def enc.tail.one.c(+o: U32, st: B) -> B:
  B{src, dst, tbl} = st
  d1 = dst[U32.add(o, 2)] <- 61
  B{src, d1[U32.add(o, 3)] <- 61, tbl}

def enc.tail.one(+o: U32, dst: Array<U32>, tbl: Array<U32>, r: Array<U32> & U32) -> B:
  (src, a) = r
  enc.tail.one.c(o, enc.pad2(o, U32.shln(a, 16n), src, dst, tbl))

def enc.fin(+o: U32, st: B) -> B & U32:
  B{src, dst, tbl} = st
  (B{src, dst[o] <- 0, tbl}, o)

def enc.tail(+i: U32, +o: U32, st: B, one: Bool, two: Bool) -> B & U32:
  match st one two:
    case B{src, dst, tbl} True{} _:
      enc.fin(U32.add(o, 4), enc.tail.one(o, dst, tbl, Array.get(U32, src, i)))
    case B{src, dst, tbl} False{} True{}:
      enc.fin(U32.add(o, 4), enc.tail.two(i, o, dst, tbl, Array.get(U32, src, i)))
    case st False{} False{}:
      enc.fin(o, st)

# *out = '\0'; the encoded size
# encode: the src buffer's first `size` bytes into dst; answers the size written
def encode(+size: U32, st: B) -> B & U32:
  +g = U32.div(size, 3)
  +pd = U32.sub(size, U32.mul(g, 3))
  enc.tail(U32.mul(g, 3), U32.mul(g, 4), enc.groups(U32.to_nat(g), 0, 0, st), U32.is_eq(pd, 1), U32.is_eq(pd, 2))

# Decoding
# --------
# the decoder reads characters from src, writes bytes to dst and looks codes
# up in tbl, the 256-entry decode table; a code above 63 is C's -1. ok turns
# False when a character is outside the alphabet (C: decode returns false).

type D is Type:
  D{src: Array<U32>, dst: Array<U32>, tbl: Array<U32>, ok: Bool}

def is_trail(+c: U32) -> Bool:
  U32.is_eq(c, 10) || U32.is_eq(c, 13) || U32.is_eq(c, 61)

def is_break(+c: U32) -> Bool:
  U32.is_eq(c, 10) || U32.is_eq(c, 13)

def trail_at.go(r: Array<U32> & U32) -> Array<U32> & Bool:
  (src, +c) = r
  (src, is_trail(c))

# whether src[i] is a trailing '\n', '\r' or '='
def trail_at(src: Array<U32>, +i: U32) -> Array<U32> & Bool:
  trail_at.go(Array.get(U32, src, i))

# while (size > 0 && src[size - 1] is '\n', '\r' or '=') size--;
# n counts down with size; r holds src and the test of src[size - 1]
def strip(n: Nat, +size: U32, r: Array<U32> & Bool) -> Array<U32> & U32:
  match n:
    case 0n:
      (src, t) = r
      (src, size)
    case 1n+p:
      match r:
        case (src, True{}):
          +s1 = U32.sub(size, 1)
          strip(p, s1, trail_at(src, U32.sub(s1, 1)))
        case (src, False{}):
          (src, size)

def brk_at.go(dst: Array<U32>, tbl: Array<U32>, ok: Bool, r: Array<U32> & U32) -> D & Bool:
  (src, +c) = r
  (D{src, dst, tbl, ok}, is_break(c))

# whether src[i] is a line break
def brk_at(st: D, +i: U32) -> D & Bool:
  D{src, dst, tbl, ok} = st
  brk_at.go(dst, tbl, ok, Array.get(U32, src, i))

def code_at.go(src: Array<U32>, dst: Array<U32>, ok: Bool, r: Array<U32> & U32) -> D & U32:
  (tbl, x) = r
  (D{src, dst, tbl, ok}, x)

def code_at.ch(dst: Array<U32>, tbl: Array<U32>, ok: Bool, r: Array<U32> & U32) -> D & U32:
  (src, c) = r
  code_at.go(src, dst, ok, Array.get(U32, tbl, c))

# decode_table[src[i]]
def code_at(st: D, +i: U32) -> D & U32:
  D{src, dst, tbl, ok} = st
  code_at.ch(dst, tbl, ok, Array.get(U32, src, i))

def byte(+x: U32) -> U32:
  U32.and(x, 255)

# a group's three bytes, if its four codes are all in the alphabet
def dec.fin(+o: U32, st: D) -> D & U32:
  D{src, dst, tbl, ok} = st
  (D{src, dst[o] <- 0, tbl, ok}, o)

def dec.put3(+o: U32, +a: U32, +b: U32, +c: U32, +d: U32, st: D, valid: Bool) -> D:
  match st valid:
    case D{src, dst, tbl, ok} True{}:
      d0 = dst[o] <- byte(U32.or(U32.shln(a, 2n), U32.shrn(b, 4n)))
      d1 = d0[U32.add(o, 1)] <- byte(U32.or(U32.shln(b, 4n), U32.shrn(c, 2n)))
      D{src, d1[U32.add(o, 2)] <- byte(U32.or(U32.shln(c, 6n), d)), tbl, ok}
    case D{src, dst, tbl, ok} False{}:
      D{src, dst, tbl, False{}}

def dec.g4(+o: U32, +a: U32, +b: U32, +c: U32, r: D & U32) -> D:
  (st, +d) = r
  dec.put3(o, a, b, c, d, st, U32.is_lt(U32.or(U32.or(a, b), U32.or(c, d)), 64))

def dec.g3(+pos: U32, +o: U32, +a: U32, +b: U32, r: D & U32) -> D:
  (st, +c) = r
  dec.g4(o, a, b, c, code_at(st, U32.add(pos, 3)))

def dec.g2(+pos: U32, +o: U32, +a: U32, r: D & U32) -> D:
  (st, +b) = r
  dec.g3(pos, o, a, b, code_at(st, U32.add(pos, 2)))

def dec.g1(+pos: U32, +o: U32, r: D & U32) -> D:
  (st, +a) = r
  dec.g2(pos, o, a, code_at(st, U32.inc(pos)))

# one group: four characters at pos to three bytes at o
def dec.group(+pos: U32, +o: U32, st: D) -> D:
  dec.g1(pos, o, code_at(st, pos))

# *out = '\0'; the decoded size
# the last two or three characters, to one or two bytes
def dec.put2(+o: U32, +a: U32, +b: U32, +c: U32, st: D, valid: Bool) -> D & U32:
  match st valid:
    case D{src, dst, tbl, ok} True{}:
      d0 = dst[o] <- byte(U32.or(U32.shln(a, 2n), U32.shrn(b, 4n)))
      dec.fin(U32.add(o, 2), D{src, d0[U32.add(o, 1)] <- byte(U32.or(U32.shln(b, 4n), U32.shrn(c, 2n))), tbl, ok})
    case D{src, dst, tbl, ok} False{}:
      (D{src, dst, tbl, False{}}, o)

def dec.put1(+o: U32, +a: U32, +b: U32, st: D, valid: Bool) -> D & U32:
  match st valid:
    case D{src, dst, tbl, ok} True{}:
      dec.fin(U32.inc(o), D{src, dst[o] <- byte(U32.or(U32.shln(a, 2n), U32.shrn(b, 4n))), tbl, ok})
    case D{src, dst, tbl, ok} False{}:
      (D{src, dst, tbl, False{}}, o)

def dec.m3c(+o: U32, +a: U32, +b: U32, r: D & U32) -> D & U32:
  (st, +c) = r
  dec.put2(o, a, b, c, st, U32.is_lt(U32.or(U32.or(a, b), c), 64))

def dec.m3b(+pos: U32, +o: U32, +a: U32, r: D & U32) -> D & U32:
  (st, +b) = r
  dec.m3c(o, a, b, code_at(st, U32.add(pos, 2)))

def dec.m3a(+pos: U32, +o: U32, r: D & U32) -> D & U32:
  (st, +a) = r
  dec.m3b(pos, o, a, code_at(st, U32.inc(pos)))

def dec.m2b(+o: U32, +a: U32, r: D & U32) -> D & U32:
  (st, +b) = r
  dec.put1(o, a, b, st, U32.is_lt(U32.or(a, b), 64))

def dec.m2a(+pos: U32, +o: U32, r: D & U32) -> D & U32:
  (st, +a) = r
  dec.m2b(o, a, code_at(st, U32.inc(pos)))

# after the groups: (ends - str + 4) % 4 characters are left
def dec.tail(+pos: U32, +o: U32, st: D, two: Bool, three: Bool) -> D & U32:
  match two three:
    case True{} _:
      dec.m2a(pos, o, code_at(st, pos))
    case False{} True{}:
      dec.m3a(pos, o, code_at(st, pos))
    case False{} False{}:
      dec.fin(o, st)

def dec.end(+pos: U32, +o: U32, +size: U32, st: D) -> D & U32:
  +m = U32.and(U32.sub(size, pos), 3)
  dec.tail(pos, o, st, U32.is_eq(m, 2), U32.is_eq(m, 3))

# the group loop: stop is str > ends; r holds the state and whether the
# character at pos is a line break (skipped, as C's inner while does);
# n counts down at least once per character
def dec.loop.end(+pos: U32, +o: U32, +size: U32, r: D & Bool) -> D & U32:
  match r:
    case (D{src, dst, tbl, False{}}, b):
      (D{src, dst, tbl, False{}}, o)
    case (st, b):
      dec.end(pos, o, size, st)

def dec.loop(n: Nat, +pos: U32, +o: U32, +size: U32, stop: Bool, r: D & Bool) -> D & U32:
  match n stop:
    case 1n+p False{}:
      match r:
        case (D{src, dst, tbl, False{}}, b):
          (D{src, dst, tbl, False{}}, o)
        case (st, True{}):
          +q = U32.inc(pos)
          dec.loop(p, q, o, size, U32.is_gt(U32.add(q, 4), size), brk_at(st, q))
        case (st, False{}):
          +q = U32.add(pos, 4)
          dec.loop(p, q, U32.add(o, 3), size, U32.is_gt(U32.add(q, 4), size), brk_at(dec.group(pos, o, st), q))
    case n s:
      dec.loop.end(pos, o, size, r)

def dec.start(r: Array<U32> & U32, dst: Array<U32>, tbl: Array<U32>, ok: Bool) -> D & U32:
  (src, +size) = r
  dec.loop(U32.to_nat(size), 0, 0, size, U32.is_gt(4, size), brk_at(D{src, dst, tbl, ok}, 0))

# decode: the src buffer's first `size` characters into dst; answers the
# number of bytes written
def decode(+size: U32, st: D) -> D & U32:
  D{src, dst, tbl, ok} = st
  dec.start(strip(U32.to_nat(size), size, trail_at(src, U32.sub(size, 1))), dst, tbl, ok)

# The benchmark
# -------------

# the first n bytes of a buffer as a string; r holds the buffer and its byte
# at i, acc the bytes before i, reversed
def prefix.go(n: Nat, +i: U32, r: Array<U32> & U32, acc: String) -> Array<U32> & String:
  match n:
    case 0n:
      (a, c) = r
      (a, String.reverse(acc))
    case 1n+p:
      (a, c) = r
      +j = U32.inc(i)
      prefix.go(p, j, Array.get(U32, a, j), SCon{Chr{c}, acc})

def prefix.str(r: Array<U32> & String) -> String:
  (a, s) = r
  s

def prefix(n: Nat, a: Array<U32>) -> String:
  prefix.str(prefix.go(n, 0, Array.get(U32, a, 0), ""))

# the two fixtures: encode src to dst and decode dst back to src
def fx.dec.at(+src: String, r: D & U32) -> Bool:
  match r:
    case (D{s, d, t, ok}, +sz):
      ok && U32.is_eq(sz, U32.from_nat(String.length(src))) && String.eq(prefix(String.length(src), d), src)

def fx.enc.at(+src: String, +dst: String, r: B & U32) -> Bool:
  match r:
    case (B{s, d, t}, +sz):
      +n = String.length(dst)
      U32.is_eq(sz, U32.from_nat(n)) && String.eq(prefix(n, d), dst) &&
        fx.dec.at(src, decode(U32.from_nat(n), D{fill(dst, 0, [0 : U32*16n]), [0 : U32*16n], decode_table(), True{}}))

def fixture(+src: String, +dst: String) -> Bool:
  fx.enc.at(src, dst, encode(U32.from_nat(String.length(src)), B{fill(src, 0, [0 : U32*16n]), [0 : U32*16n], encode_table()}))

# STR_SIZE bytes of 'a'
def fill_a(n: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      fill_a(p, U32.inc(i), a[i] <- 97)

def sum.add(+acc: U32, r: B & U32) -> B & U32:
  (st, +k) = r
  (st, U32.add(acc, k))

# for (i < TRIES) s_encoded += b64_encode(str2, str, STR_SIZE)
def enc_loop(n: Nat, r: B & U32) -> B & U32:
  match n:
    case 0n:
      r
    case 1n+p:
      (st, +acc) = r
      enc_loop(p, sum.add(acc, encode(131072, st)))

def dsum.add(+acc: U32, r: D & U32) -> D & U32:
  (st, +k) = r
  (st, U32.add(acc, k))

# for (i < TRIES) s_decoded += b64_decode(str3, str2, str2_size)
def dec_loop(n: Nat, +size: U32, r: D & U32) -> D & U32:
  match n:
    case 0n:
      r
    case 1n+p:
      (st, +acc) = r
      dec_loop(p, size, dsum.add(acc, decode(size, st)))

def bench.d(str: Array<U32>, str3: Array<U32>, +s_enc: U32, r: D & U32) -> String:
  match r:
    case (D{str2, scratch, dtbl, ok}, +s_dec):
      +p2 = prefix(4n, str2)
      Bool.pick(String, ok,
        "encode " ++ prefix(4n, str) ++ "... to " ++ p2 ++ "...: " ++ U32.show(s_enc) ++ "\n" ++
        "decode " ++ p2 ++ "... to " ++ prefix(4n, str3) ++ "...: " ++ U32.show(s_dec) ++ "\n",
        "error when decoding\n")

def bench.c(+tries: Nat, str2: Array<U32>, str3: Array<U32>, dtbl: Array<U32>, ok: Bool, +n2: U32,
            r: B & U32) -> String:
  match r:
    case (B{str, scratch, etbl}, +s_enc):
      bench.d(str, str3, s_enc, dec_loop(tries, n2, (D{str2, [0 : U32*262144n], dtbl, ok}, 0)))

def bench.b(+tries: Nat, str: Array<U32>, etbl: Array<U32>, +n2: U32, r: D & U32) -> String:
  match r:
    case (D{str2, str3, dtbl, ok}, n3):
      bench.c(tries, str2, str3, dtbl, ok, n2, enc_loop(tries, (B{str, [0 : U32*262144n], etbl}, 0)))

def bench.a(+tries: Nat, r: B & U32) -> String:
  match r:
    case (B{str, str2, etbl}, +n2):
      bench.b(tries, str, etbl, n2, decode(n2, D{str2, [0 : U32*262144n], decode_table(), True{}}))

# str = 'a' x STR_SIZE; str2 = encode(str); str3 = decode(str2); then TRIES
# encodes of str and TRIES decodes of str2
def bench(+tries: Nat) -> String:
  bench.a(tries, encode(131072, B{fill_a(131072n, 0, [0 : U32*131072n]), [0 : U32*262144n], encode_table()}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    ok : Bool = fixture("hello", "aGVsbG8=") && fixture("world", "d29ybGQ=")
    IO.write(Bool.pick(String, ok, "", "fixtures failed\n") ++ bench(Nat.mul(8192n, List.length(&1, String, args))))
