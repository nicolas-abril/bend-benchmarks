# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/tokens/tokens.sml,
# with MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/Tokenize.sml
# (tokensSeq) and SeqBasis.sml (filter, scan); deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# tokens: splits a text of n characters into its whitespace-separated tokens,
# n = 64,000,000 times the number of command-line words. The text is generated
# (the reference reads a file): character i is a space or a newline when
# hash(i) mod 8 is 0, else a capital letter.
#
# Tokenize.tokenRanges: position i in [0, n] is a token boundary when exactly
# one of characters i - 1 and i is a space (the ends count as spaces).
# SeqBasis.filter 10000 collects the boundaries in order: the positions are cut
# into blocks of 10000; the blocks count their boundaries in parallel, an
# exclusive scan of the counts gives each block its offset, and the blocks
# write their boundaries in parallel. Boundaries 2t and 2t + 1 delimit token t;
# Tokenize.tokensSeq tabulates the tokens as (start, length) slices in
# parallel. Prints the number of tokens and a checksum of what tokens.sml
# writes without --no-output (each token, then a newline).
#
# The arrays are shared between the sides of every fork with Base's @unsafe
# Array.fork and Array.join; each side writes only its own slots.

import Base

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

def join2(l: Array<U32> & Array<U32>, r: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (la, lb) = l
  (ra, rb) = r
  (Array.join(U32, la, ra), Array.join(U32, lb, rb))

def depth(+n: U32) -> Nat:
  1n+U32.log2((n - 1 : U32))

# Char.isSpace: space, tab, newline, vertical tab, form feed, return
def is_space(+c: U32) -> Bool:
  U32.is_eq(c, 32) || ((c >= 9 : U32) && (c <= 13 : U32))

# The text
# --------

def char.at(space: Bool, +h: U32) -> U32:
  match space:
    case True{}:
      (Bool.to_u32(U32.is_zero(U32.and(U32.shrn(h, 3n), 1))) * 22 + 10 : U32)
    case False{}:
      (65 + U32.shrn(h, 3n) % 26 : U32)

# character i: ' ' or '\n' one time in eight, else 'A' to 'Z'
def char(+i: U32) -> U32:
  +h = hash(i)
  char.at(U32.is_zero(U32.and(h, 7)), h)

def text.leaf(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      text.leaf(p, (i + 1 : U32), a[i] <- char(i))

# SeqBasis.tabulate 10000 (lo, lo + k) char
@unsafe
def text(+lo: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  text.at(U32.is_le(k, 10000), lo, k, a)

@unsafe
def text.at(small: Bool, +lo: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      text.leaf(U32.to_nat(k), lo, a)
    case False{}:
      text.fork(lo, U32.shr(k), k, Array.fork(U32, a))

@unsafe
def text.fork(+lo: U32, +h: U32, +k: U32, f: Array<U32> & Array<U32>) -> Array<U32>:
  (a0, a1) = f
  l r = text(lo, h, a0) text((lo + h : U32), (k - h : U32), a1)
  Array.join(U32, l, r)

# Boundaries
# ----------

def check.pair(+x: U32, r: Array<U32> & U32) -> Array<U32> & Bool:
  (s, +y) = r
  (s, Bool.xor(is_space(x), is_space(y)))

def check.mid(+i: U32, r: Array<U32> & U32) -> Array<U32> & Bool:
  (s, +x) = r
  check.pair(x, s[(i - 1 : U32)])

def check.end(r: Array<U32> & U32) -> Array<U32> & Bool:
  (s, +x) = r
  (s, Bool.not(is_space(x)))

def check.at(last: Bool, first: Bool, +i: U32, +n: U32, s: Array<U32>) -> Array<U32> & Bool:
  match last first:
    case True{} _:
      check.end(s[(n - 1 : U32)])
    case False{} True{}:
      check.end(s[0])
    case False{} False{}:
      check.mid(i, s[i])

# Tokenize's check i: is i a token boundary?
def check(+i: U32, +n: U32, s: Array<U32>) -> Array<U32> & Bool:
  check.at(U32.is_eq(i, n), U32.is_zero(i), i, n, s)

@unsafe
def count.step(+k: Nat, +i: U32, +n: U32, +c: U32, r: Array<U32> & Bool) -> Array<U32> & U32:
  (s, b) = r
  count.go(k, (i + 1 : U32), n, (c + Bool.to_u32(b) : U32), s)

# count (i, i + k) c: c plus the boundaries in [i, i + k)
@unsafe
def count.go(+k: Nat, +i: U32, +n: U32, +c: U32, s: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (s, c)
    case 1n+p:
      count.step(p, i, n, c, check(i, n, s))

def block.end(+b: U32, +n: U32) -> U32:
  U32.min(((b + 1) * 10000 : U32), (n + 1 : U32))

def count.put(+b: U32, cs: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (s, +c) = r
  (s, cs[b] <- c)

# block b's boundary count into cs[b]
def count.block(+b: U32, +n: U32, s: Array<U32>, cs: Array<U32>) -> Array<U32> & Array<U32>:
  +lo = (b * 10000 : U32)
  count.put(b, cs, count.go(U32.to_nat((block.end(b, n) - lo : U32)), lo, n, 0, s))

# SeqBasis.tabulate 1 (i, j) of the counts: a parallel for, split in halves
@unsafe
def counts(+i: U32, +j: U32, +n: U32, s: Array<U32>, cs: Array<U32>) -> Array<U32> & Array<U32>:
  counts.at(U32.is_eq((j - i : U32), 1), i, j, n, s, cs)

@unsafe
def counts.at(one: Bool, +i: U32, +j: U32, +n: U32, s: Array<U32>, cs: Array<U32>) -> Array<U32> & Array<U32>:
  match one:
    case True{}:
      count.block(i, n, s, cs)
    case False{}:
      counts.fork(i, (i + U32.shr((j - i : U32)) : U32), j, n, Array.fork(U32, s), Array.fork(U32, cs))

@unsafe
def counts.fork(+i: U32, +mid: U32, +j: U32, +n: U32, fs: Array<U32> & Array<U32>, fc: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (s0, s1) = fs
  (c0, c1) = fc
  l r = counts(i, mid, n, s0, c0) counts(mid, j, n, s1, c1)
  join2(l, r)

@unsafe
def scan.put(+k: Nat, +j: U32, +b: U32, os: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (cs2, +x) = r
  scan.go(k, (j + 1 : U32), (b + x : U32), cs2, os[j] <- b)

# SeqBasis.scan below its grain: os[j] = the sum of cs[0, j), os[m] = the total
@unsafe
def scan.go(+k: Nat, +j: U32, +b: U32, cs: Array<U32>, os: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (cs, os[j] <- b)
    case 1n+p:
      scan.put(p, j, b, os, cs[j])

@unsafe
def write.step(+k: Nat, +i: U32, +n: U32, +c: U32, ids: Array<U32>, r: Array<U32> & Bool) -> Array<U32> & Array<U32>:
  (s, b) = r
  write.pick(b, k, i, n, c, s, ids)

# filterSeq: the boundaries of [i, i + k), written from ids[c]
@unsafe
def write.go(+k: Nat, +i: U32, +n: U32, +c: U32, s: Array<U32>, ids: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (s, ids)
    case 1n+p:
      write.step(p, i, n, c, ids, check(i, n, s))

@unsafe
def write.pick(b: Bool, +k: Nat, +i: U32, +n: U32, +c: U32, s: Array<U32>, ids: Array<U32>) -> Array<U32> & Array<U32>:
  match b:
    case True{}:
      write.go(k, (i + 1 : U32), n, (c + 1 : U32), s, ids[c] <- i)
    case False{}:
      write.go(k, (i + 1 : U32), n, c, s, ids)

type Three is Type:
  Three{s: Array<U32>, os: Array<U32>, ids: Array<U32>}

def three.join(l: Three, r: Three) -> Three:
  Three{ls, los, lids} = l
  Three{rs, ros, rids} = r
  Three{Array.join(U32, ls, rs), Array.join(U32, los, ros), Array.join(U32, lids, rids)}

def write.fin(os: Array<U32>, r: Array<U32> & Array<U32>) -> Three:
  (s, ids) = r
  Three{s, os, ids}

def write.block(+b: U32, +n: U32, s: Array<U32>, ids: Array<U32>, r: Array<U32> & U32) -> Three:
  (os, +c) = r
  +lo = (b * 10000 : U32)
  write.fin(os, write.go(U32.to_nat((block.end(b, n) - lo : U32)), lo, n, c, s, ids))

# parfor 1 (i, j) over the blocks: block b writes from os[b]
@unsafe
def writes(+i: U32, +j: U32, +n: U32, t: Three) -> Three:
  Three{s, os, ids} = t
  writes.at(U32.is_eq((j - i : U32), 1), i, j, n, s, os, ids)

@unsafe
def writes.at(one: Bool, +i: U32, +j: U32, +n: U32, s: Array<U32>, os: Array<U32>, ids: Array<U32>) -> Three:
  match one:
    case True{}:
      write.block(i, n, s, ids, os[i])
    case False{}:
      writes.fork(i, (i + U32.shr((j - i : U32)) : U32), j, n, Array.fork(U32, s), Array.fork(U32, os), Array.fork(U32, ids))

@unsafe
def writes.fork(+i: U32, +mid: U32, +j: U32, +n: U32, fs: Array<U32> & Array<U32>, fo: Array<U32> & Array<U32>, fi: Array<U32> & Array<U32>) -> Three:
  (s0, s1) = fs
  (o0, o1) = fo
  (i0, i1) = fi
  l r = writes(i, mid, n, Three{s0, o0, i0}) writes(mid, j, n, Three{s1, o1, i1})
  three.join(l, r)

# Tokens
# ------

type Toks is Type:
  Toks{ids: Array<U32>, lo: Array<U32>, len: Array<U32>}

def toks.join(l: Toks, r: Toks) -> Toks:
  Toks{a, b, c} = l
  Toks{d, e, f} = r
  Toks{Array.join(U32, a, d), Array.join(U32, b, e), Array.join(U32, c, f)}

@unsafe
def tok.put(+k: Nat, +t: U32, +x: U32, lo: Array<U32>, len: Array<U32>, r: Array<U32> & U32) -> Toks:
  (ids, +y) = r
  tok.leaf(k, (t + 1 : U32), ids, lo[t] <- x, len[t] <- (y - x : U32))

def tok.read(+k: Nat, +t: U32, lo: Array<U32>, len: Array<U32>, r: Array<U32> & U32) -> Toks:
  (ids, +x) = r
  tok.put(k, t, x, lo, len, ids[(2 * t + 1 : U32)])

# token t is the slice s[ids[2t], ids[2t + 1])
@unsafe
def tok.leaf(+k: Nat, +t: U32, ids: Array<U32>, lo: Array<U32>, len: Array<U32>) -> Toks:
  match k:
    case 0n:
      Toks{ids, lo, len}
    case 1n+p:
      tok.read(p, t, lo, len, ids[(2 * t : U32)])

# Seq.tabulate token (ArraySequence: SeqBasis.tabulate 5000)
@unsafe
def toks(+t: U32, +k: U32, q: Toks) -> Toks:
  Toks{ids, lo, len} = q
  toks.at(U32.is_le(k, 5000), t, k, ids, lo, len)

@unsafe
def toks.at(small: Bool, +t: U32, +k: U32, ids: Array<U32>, lo: Array<U32>, len: Array<U32>) -> Toks:
  match small:
    case True{}:
      tok.leaf(U32.to_nat(k), t, ids, lo, len)
    case False{}:
      toks.fork(t, U32.shr(k), k, Array.fork(U32, ids), Array.fork(U32, lo), Array.fork(U32, len))

@unsafe
def toks.fork(+t: U32, +h: U32, +k: U32, fi: Array<U32> & Array<U32>, fl: Array<U32> & Array<U32>, fn: Array<U32> & Array<U32>) -> Toks:
  (i0, i1) = fi
  (l0, l1) = fl
  (n0, n1) = fn
  x y = toks(t, h, Toks{i0, l0, n0}) toks((t + h : U32), (k - h : U32), Toks{i1, l1, n1})
  toks.join(x, y)

# Output
# ------

@unsafe
def out.char(+k: Nat, +j: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (s, +c) = r
  out.token(k, (j + 1 : U32), (h * 31 + c : U32), s)

# the hash of one token's characters, s[j, j + k), then a newline
@unsafe
def out.token(+k: Nat, +j: U32, +h: U32, s: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (s, (h * 31 + 10 : U32))
    case 1n+p:
      out.char(p, j, h, s[j])

type Out is Type:
  Out{s: Array<U32>, lo: Array<U32>, len: Array<U32>, h: U32}

@unsafe
def out.next(+k: Nat, +t: U32, lo: Array<U32>, len: Array<U32>, r: Array<U32> & U32) -> Out:
  (s, +h) = r
  out.go(k, (t + 1 : U32), Out{s, lo, len, h})

def out.len(+k: Nat, +t: U32, +j: U32, +h: U32, s: Array<U32>, lo: Array<U32>, r: Array<U32> & U32) -> Out:
  (len, +m) = r
  out.next(k, t, lo, len, out.token(U32.to_nat(m), j, h, s))

def out.lo(+k: Nat, +t: U32, +h: U32, s: Array<U32>, len: Array<U32>, r: Array<U32> & U32) -> Out:
  (lo, +j) = r
  out.len(k, t, j, h, s, lo, len[t])

# what tokens.sml prints, token after token, hashed: h = h * 31 + byte
@unsafe
def out.go(+k: Nat, +t: U32, o: Out) -> Out:
  match k:
    case 0n:
      o
    case 1n+p:
      Out{s, lo, len, +h} = o
      out.lo(p, t, h, s, len, lo[t])

def out.fin(o: Out) -> U32:
  Out{s, lo, len, h} = o
  h

# Driver
# ------

def report(+m: U32, o: Out) -> String:
  "number of tokens " ++ U32.show(m) ++ "\noutput hash " ++ U32.show(out.fin(o))

def run.out(+m: U32, s: Array<U32>, q: Toks) -> String:
  Toks{ids, lo, len} = q
  report(m, out.go(U32.to_nat(m), 0, Out{s, lo, len, 0}))

def run.tok(t: Three, +total: U32) -> String:
  Three{s, os, ids} = t
  +m = U32.shr(total)
  run.out(m, s, toks(0, m, Toks{ids, Array.new(U32, depth(U32.max(m, 2)), 0), Array.new(U32, depth(U32.max(m, 2)), 0)}))

def run.total(+n: U32, s: Array<U32>, ids: Array<U32>, +m: U32, r: Array<U32> & U32) -> String:
  (os, +total) = r
  run.tok(writes(0, m, n, Three{s, os, ids}), total)

def run.scan2(+n: U32, +m: U32, s: Array<U32>, r: Array<U32> & Array<U32>) -> String:
  (cs, os) = r
  run.total(n, s, Array.new(U32, depth((n + 1 : U32)), 0), m, os[m])

def run.counts(+n: U32, +m: U32, r: Array<U32> & Array<U32>) -> String:
  (s, cs) = r
  run.scan2(n, m, s, scan.go(U32.to_nat(m), 0, 0, cs, Array.new(U32, depth((m + 1 : U32)), 0)))

def run(+n: U32) -> String:
  +m = (1 + n / 10000 : U32)
  run.counts(n, m, counts(0, m, n, text(0, n, Array.new(U32, depth(n), 0)), Array.new(U32, depth(U32.max(m, 2)), 0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(64000000n, List.length(&1, String, args)))))
