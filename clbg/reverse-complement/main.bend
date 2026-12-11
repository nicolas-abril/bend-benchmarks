# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of benchmarksgame-team/benchmarksgame @ 40296663ed,
# public/download/benchmarksgame-sourcecode.zip, revcomp/revcomp.gcc-4.gcc
# (Bob W's C program); deviations in clbg/README.md.
# Licence: BSD-3-Clause (LICENSES/benchmarksgame-BSD-3-Clause, for the program it ports).
#
# reverse-complement: for each of the sequences of fasta's output, write
# its header and then the sequence reversed, each letter replaced by its
# complement (A-T, C-G, and the IUB codes), in lines of 60. Reads the file
# named by its argument (fasta's output; clbg/inputs.sh makes it) with
# byte-words into an Array<U32>, four bytes a word, as the C reads its
# input; each sequence is complemented a word at a time, from the C's
# 256-entry table, into a packed output buffer filled from its end down,
# then cut into lines of 60 at the buffer's start, as the C does. Instead
# of writing the output (as large as the input) it prints its byte count
# and FNV-1a hash, as clbg/digest.c computes them from the reference's
# output.
# Usage, as the C's stdin: reverse-complement FILE (fasta 25000000).

import Base
import ../../tools/lib/byte-words/words.bend as W
import ../../tools/lib/byte-words/io.bend as WIO

# The complement table
# --------------------
# the C's xtab: a letter (either case) to its upper-case complement, every
# other byte (the newline among them) to 0, which the C drops

def tab.load(xs: List<(U32 & U32)>, a: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      a
    case Con{p, t}:
      (+i, +c) = p
      tab.load(t, Array.set(U32, Array.set(U32, a, (64 + i : U32), c), (96 + i : U32), c))

# the C's V32 at 64 and 96: A-T B-V C-G D-H G-C H-D K-M M-K N-N R-Y S-S
# T-A V-B W-W Y-R
def tab() -> Array<U32>:
  tab.load([(1, 84), (2, 86), (3, 71), (4, 72), (7, 67), (8, 68), (11, 77),
    (13, 75), (14, 78), (18, 89), (19, 83), (20, 65), (22, 66), (23, 87),
    (25, 82)], [0 : U32*256n])

# memchr
# ------
# as calx/logs: a word at a time, (x - 0x01010101) & ~x & 0x80808080 on x =
# w ^ (ch * 0x01010101) flagging the first byte equal to ch; in the first
# word the bytes before p are made 0xff. z0, last and b: whether word q - 1
# had no flag, whether it was the last word to look at, and where its first
# flag is; r: word q, read (at most one word past the bytes, which the
# three spare words cover)

type TP is Type:
  TP{tx: Array<U32>, p: U32}

def wf(fl: Nat, z0: Bool, last: Bool, +q: U32, +e: U32, +pat: U32, +b: U32,
       r: Array<U32> & U32) -> TP:
  match fl z0 last:
    case _ False{} _:
      (tx, w) = r
      TP{tx, Bool.pick(U32, (b < e : U32), b, e)}
    case 1n+k True{} False{}:
      (tx, +w) = r
      +x = (w .^. pat : U32)
      +z = (((x - 16843009) .&. U32.not(x)) .&. 2155905152 : U32)
      wf(k, U32.is_zero(z), U32.is_ge(((q + 1) << 2n : U32), e), (q + 1 : U32),
        e, pat, ((q << 2n) + (U32.from_nat(U32.ctz(z)) >> 3n) : U32),
        Array.get(U32, tx, (q + 1 : U32)))
    case _ _ _:
      (tx, w) = r
      TP{tx, e}

def find.w(+p: U32, +n: U32, +pat: U32, r: Array<U32> & U32) -> TP:
  (tx, +w) = r
  +q = (p >> 2n : U32)
  +e = (p + n : U32)
  +x = ((w .^. pat) .|. (U32.shln(1, U32.to_nat(((p .&. 3) << 3n : U32))) - 1) : U32)
  +z = (((x - 16843009) .&. U32.not(x)) .&. 2155905152 : U32)
  wf(U32.to_nat(((n >> 2n) + 2 : U32)), U32.is_zero(z),
    U32.is_ge(((q + 1) << 2n : U32), e), (q + 1 : U32), e, pat,
    ((q << 2n) + (U32.from_nat(U32.ctz(z)) >> 3n) : U32),
    Array.get(U32, tx, (q + 1 : U32)))

# where ch is among the n bytes at p, else p + n
def find(tx: Array<U32>, +p: U32, +n: U32, +ch: U32) -> TP:
  find.w(p, n, (ch * 16843009 : U32), Array.get(U32, tx, (p >> 2n : U32)))

# Shifts by 8 k bits, k from 0 to 3
def shl8(+v: U32, +k: U32) -> U32:
  U32.shln(v, U32.to_nat((k << 3n : U32)))

def shr8(+v: U32, +k: U32) -> U32:
  U32.shrn(v, U32.to_nat((k << 3n : U32)))

# The k low bytes of v, k from 1 to 4
def low(+v: U32, +k: U32) -> U32:
  (v .&. ((shl8(1, (k - 1 : U32)) << 8n) - 1) : U32)

# Pass 1: the sequence reversed and complemented
# ----------------------------------------------
# The C fills its buffer from the end down (*--pr = xtab[c]). Here a word
# of the text at a time: its bytes outside the sequence masked to 0, each
# byte looked up in the table, the non-zero ones (a newline is 0) gathered
# into v, the first byte highest, and v's k bytes put below the ones before
# it. acc holds the c bytes (below 4) of buffer word wq already placed, in
# its high lanes; a word goes into the buffer when it fills. n counts the
# bytes placed.

type S1 is Type:
  S1{tx: Array<U32>, tab: Array<U32>, buf: Array<U32>, acc: U32, c: U32, wq: U32, n: U32}

def put1.at(tx: Array<U32>, tab: Array<U32>, buf: Array<U32>, +acc: U32, +c: U32,
            +wq: U32, +n: U32, +v: U32, +k: U32, full: Bool) -> S1:
  match full:
    case True{}:
      +ck = (c + k - 4 : U32)
      S1{tx, tab, Array.set(U32, buf, wq, (acc .|. shr8(v, ck) : U32)),
        (shl8(v, (3 - ck : U32)) << 8n : U32), ck, (wq - 1 : U32), (n + k : U32)}
    case False{}:
      S1{tx, tab, buf, (acc .|. shl8(v, (4 - c - k : U32)) : U32), (c + k : U32), wq,
        (n + k : U32)}

# x is a looked-up byte: v and k with it put in
def gather(+v: U32, +k: U32, +x: U32) -> U32 & U32:
  +nz = ((x + 255) >> 8n : U32)
  ((v * (1 + 255 * nz) + x : U32), (k + nz : U32))

def p1.fin(tx: Array<U32>, tab: Array<U32>, buf: Array<U32>, +acc: U32, +c: U32, +wq: U32,
           +n: U32, vk: U32 & U32) -> S1:
  (+v, +k) = vk
  put1.at(tx, tab, buf, acc, c, wq, n, v, k, ((c + k) >= 4 : U32))

def p1.x3(tx: Array<U32>, buf: Array<U32>, +acc: U32, +c: U32, +wq: U32, +n: U32,
          vk: U32 & U32, r: Array<U32> & U32) -> S1:
  (+v, +k) = vk
  (tab, +x) = r
  p1.fin(tx, tab, buf, acc, c, wq, n, gather(v, k, x))

def p1.x2(tx: Array<U32>, buf: Array<U32>, +acc: U32, +c: U32, +wq: U32, +n: U32,
          +w: U32, vk: U32 & U32, r: Array<U32> & U32) -> S1:
  (+v, +k) = vk
  (tab, +x) = r
  p1.x3(tx, buf, acc, c, wq, n, gather(v, k, x), Array.get(U32, tab, (w >> 24n : U32)))

def p1.x1(tx: Array<U32>, buf: Array<U32>, +acc: U32, +c: U32, +wq: U32, +n: U32,
          +w: U32, vk: U32 & U32, r: Array<U32> & U32) -> S1:
  (+v, +k) = vk
  (tab, +x) = r
  p1.x2(tx, buf, acc, c, wq, n, w, gather(v, k, x),
    Array.get(U32, tab, ((w >> 16n) .&. 255 : U32)))

def p1.x0(tx: Array<U32>, buf: Array<U32>, +acc: U32, +c: U32, +wq: U32, +n: U32,
          +w: U32, r: Array<U32> & U32) -> S1:
  (tab, +x) = r
  p1.x1(tx, buf, acc, c, wq, n, w, gather(0, 0, x),
    Array.get(U32, tab, ((w >> 8n) .&. 255 : U32)))

# word q of the text, its bytes from s up to e kept
def p1.w(tab: Array<U32>, buf: Array<U32>, +acc: U32, +c: U32, +wq: U32, +n: U32,
         +q: U32, +s: U32, +e: U32, r: Array<U32> & U32) -> S1:
  (tx, +w) = r
  +b = (q << 2n : U32)
  +dl = (s - b : U32)
  +lo = shl8(4294967295, (dl * Bool.to_u32((dl < 4 : U32)) : U32))
  +w1 = (w .&. lo .&. low(4294967295, U32.min((e - b : U32), 4)) : U32)
  p1.x0(tx, buf, acc, c, wq, n, w1, Array.get(U32, tab, (w1 .&. 255 : U32)))

def p1.step(+q: U32, +s: U32, +e: U32, st: S1) -> S1:
  S1{tx, tab, buf, +acc, +c, +wq, +n} = st
  p1.w(tab, buf, acc, c, wq, n, q, s, e, Array.get(U32, tx, q))

def p1(f: Nat, +q: U32, +s: U32, +e: U32, st: S1) -> S1:
  match f:
    case 0n:
      st
    case 1n+k:
      p1(k, (q + 1 : U32), s, e, p1.step(q, s, e, st))

# Pass 2: lines of 60
# -------------------
# The C moves the reversed sequence (now from byte pr0 up, L bytes) to the
# buffer's start, 60 bytes and a newline at a time. Here four bytes at a
# time (le32_at, at any offset) put at the output's end: acc holds the c
# bytes (below 4) of output word wp already placed, in its low lanes. The
# output stays behind the bytes still to move: the buffer has room for a
# newline a line and more below pr0.

type S2 is Type:
  S2{buf: Array<U32>, acc: U32, c: U32, wp: U32}

def put2.at(buf: Array<U32>, +acc: U32, +c: U32, +wp: U32, +v: U32, +k: U32, full: Bool) -> S2:
  match full:
    case True{}:
      S2{Array.set(U32, buf, wp, (acc .|. shl8(v, c) : U32)),
        (shr8(v, (3 - c : U32)) >> 8n : U32), (c + k - 4 : U32), (wp + 1 : U32)}
    case False{}:
      S2{buf, (acc .|. shl8(v, c) : U32), (c + k : U32), wp}

# put the k low bytes of v (the rest 0)
def put2(st: S2, +v: U32, +k: U32) -> S2:
  S2{buf, +acc, +c, +wp} = st
  put2.at(buf, acc, c, wp, v, k, ((c + k) >= 4 : U32))

def mv.got(+acc: U32, +c: U32, +wp: U32, +k: U32, r: Array<U32> & U32) -> S2:
  (buf, +v) = r
  put2.at(buf, acc, c, wp, low(v, k), k, ((c + k) >= 4 : U32))

def mv.step(+j: U32, +k: U32, st: S2) -> S2:
  S2{buf, +acc, +c, +wp} = st
  mv.got(acc, c, wp, k, W.le32_at(buf, j))

# rem bytes from j, four at a time
def mv(f: Nat, +j: U32, +rem: U32, st: S2) -> S2:
  match f:
    case 0n:
      st
    case 1n+k:
      +m = U32.min(rem, 4)
      mv(k, (j + 4 : U32), (rem - m : U32), mv.step(j, m, st))

# one line a turn: x = min(60, the bytes left) moved, then a newline
def lines(f: Nat, +j: U32, +e: U32, st: S2) -> S2:
  match f:
    case 0n:
      st
    case 1n+k:
      +x = U32.min((e - j : U32), 60)
      lines(k, (j + x : U32), e, put2(mv(U32.to_nat(((x + 3) >> 2n : U32)), j, x, st), 10, 1))

# The digest
# ----------
# clbg/digest.c's: the byte count and the 32-bit FNV-1a hash of the output

type Out is Data:
  Out{bytes: U32, hash: U32}

def fnv(+h: U32, +b: U32) -> U32:
  ((h .^. b) * 16777619 : U32)

# a word's four bytes, lowest first
def fnv4(+h: U32, +w: U32) -> U32:
  fnv(fnv(fnv(fnv(h, (w .&. 255 : U32)), ((w >> 8n) .&. 255 : U32)),
    ((w >> 16n) .&. 255 : U32)), (w >> 24n : U32))

type AH is Type:
  AH{a: Array<U32>, h: U32}

# the hash over words from q (r: word q, read)
def hw(f: Nat, +q: U32, +h: U32, r: Array<U32> & U32) -> AH:
  match f:
    case 0n:
      (a, w) = r
      AH{a, h}
    case 1n+k:
      (a, +w) = r
      hw(k, (q + 1 : U32), fnv4(h, w), Array.get(U32, a, (q + 1 : U32)))

# the hash over bytes from p (r: byte p, read)
def hb(f: Nat, +p: U32, +h: U32, r: Array<U32> & U32) -> AH:
  match f:
    case 0n:
      (a, x) = r
      AH{a, h}
    case 1n+k:
      (a, +x) = r
      hb(k, (p + 1 : U32), fnv(h, x), W.byte_at(a, (p + 1 : U32)))

def hb.from(+p: U32, +n: U32, r: AH) -> AH:
  AH{a, +h} = r
  hb(U32.to_nat(n), p, h, W.byte_at(a, p))

# the n bytes from 0 (the output) hashed into h
def hash.out(a: Array<U32>, +n: U32, +h: U32) -> AH:
  hb.from((n .&. 4294967292 : U32), (n .&. 3 : U32),
    hw(U32.to_nat((n >> 2n : U32)), 0, h, Array.get(U32, a, 0)))

# One sequence
# ------------
# The text tx (len bytes), the table, the buffer (cap words, reused, grown
# when a sequence needs more, as the C reallocs), the digest so far, and
# where the next sequence's header starts (more: before len).

type St is Type:
  St{tx: Array<U32>, tab: Array<U32>, buf: Array<U32>, cap: U32, o: Out, p: U32, more: Bool}

def seq.out(tx: Array<U32>, tab: Array<U32>, +cap: U32, +n: U32, +len: U32, +e: U32,
            r: AH) -> St:
  AH{buf, +h} = r
  St{tx, tab, buf, cap, Out{n, h}, e, (e < len : U32)}

# the output's on bytes hashed and counted
def seq.p2(tab: Array<U32>, +cap: U32, +n: U32, +h: U32, +len: U32, +e: U32,
           tx: Array<U32>, r: S2) -> St:
  S2{buf, +acc, +c, +wp} = r
  +on = ((wp << 2n) + c : U32)
  seq.out(tx, tab, cap, (n + on : U32), len, e, hash.out(Array.set(U32, buf, wp, acc), on, h))

def seq.p1(+cap: U32, +n: U32, +h: U32, +len: U32, +e: U32, +top: U32, r: S1) -> St:
  S1{tx, tab, buf, +acc, +c, +wq, +L} = r
  +pr0 = (top - L : U32)
  seq.p2(tab, cap, n, h, len, e, tx,
    lines(U32.to_nat(((L + 59) / 60 : U32)), pr0, top,
      S2{Array.set(U32, buf, wq, acc), 0, 0, 0}))

# room for the sequence of m bytes, its newlines, and spare words
def room.at(buf: Array<U32>, +cap: U32, +need: U32, ok: Bool) -> Array<U32> & U32:
  match ok:
    case True{}:
      (buf, cap)
    case False{}:
      +d = W.depth_for(need)
      (Array.new(U32, d, 0), U32.shln(1, d))

def seq.room(tx: Array<U32>, tab: Array<U32>, +n: U32, +h: U32, +len: U32, +s: U32, +e: U32,
             r: Array<U32> & U32) -> St:
  (buf, +cap) = r
  +top = ((cap - 4) << 2n : U32)
  seq.p1(cap, n, h, len, e, top,
    p1(U32.to_nat((((e + 3) >> 2n) - (s >> 2n) : U32)), (s >> 2n : U32), s, e,
      S1{tx, tab, buf, 0, 0, (((top >> 2n) - 1) : U32), 0}))

def seq.body(tab: Array<U32>, buf: Array<U32>, +cap: U32, +n: U32, +h: U32, +len: U32, +s: U32,
             r: TP) -> St:
  TP{tx, +e} = r
  +m = (e - s : U32)
  +need = (((m + (m / 60) + 64) >> 2n) + 8 : U32)
  seq.room(tx, tab, n, h, len, s, e, room.at(buf, cap, need, (need <= cap : U32)))

# the header, its newline included, as the C's fputs
def seq.head(tab: Array<U32>, buf: Array<U32>, +cap: U32, +n: U32, +len: U32, +p: U32,
             +he: U32, r: AH) -> St:
  AH{tx, +h} = r
  +s = (he + 1 : U32)
  seq.body(tab, buf, cap, (n + s - p : U32), h, len, s, find(tx, s, (len - s : U32), 62))

def seq.nl(tab: Array<U32>, buf: Array<U32>, +cap: U32, +n: U32, +h: U32, +len: U32,
           +p: U32, r: TP) -> St:
  TP{tx, +he} = r
  seq.head(tab, buf, cap, n, len, p, he,
    hb(U32.to_nat((he + 1 - p : U32)), p, h, W.byte_at(tx, p)))

# the sequence whose header starts at p
def seq(+len: U32, st: St) -> St:
  St{tx, tab, buf, +cap, o, +p, more} = st
  Out{+n, +h} = o
  seq.nl(tab, buf, cap, n, h, len, p, find(tx, p, (len - p : U32), 10))

def all(f: Nat, +len: U32, st: St) -> St:
  match f st:
    case 1n+k St{tx, tab, buf, cap, o, p, True{}}:
      all(k, len, seq(len, St{tx, tab, buf, cap, o, p, True{}}))
    case _ st:
      st

def show(st: St) -> String:
  St{tx, tab, buf, cap, o, p, more} = st
  Out{+n, +h} = o
  "bytes " ++ U32.show(n) ++ "\nfnv1a " ++ U32.show(h)

def run(r: Array<U32> & U32) -> String:
  (tx, +len) = r
  show(all(U32.to_nat(len), len,
    St{tx, tab(), Array.new(U32, 4n, 0), 16, Out{0, 2166136261}, 0, (0 < len : U32)}))

# argv[i]: IO.args() starts with the program's own path
def arg(i: Nat, args: List<String>) -> String:
  match i args:
    case 0n x <> t:
      x
    case 1n+k x <> t:
      arg(k, t)
    case _ Nil{}:
      ""

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    text : Array<U32> & U32 <- WIO.read(arg(1n, args))
    IO.print(run(text))
