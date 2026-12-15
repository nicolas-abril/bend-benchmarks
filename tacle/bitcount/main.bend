# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's bitcount (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/bitcount/: bitcount.c, bitcnt_1.c .. bitcnt_4.c, bitops.h, from
# MiBench's bitcount, Bob Stout's and others' SNIPPETS); deviations in
# tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified, and
# re-distributed freely" (its headers, kept in tacle/reference/bitcount/) and
# "is FREE with no restrictions" (its LICENSE, LICENSES/tacle-bitcount-free).
#
# bitcount: count the set bits of 10 numbers with each of 8 bit-counting
# methods, RUNS times, summing the counts: x & (x - 1) until zero, the
# parallel adds of bitcnt_2, nybble table lookups (8 at once, or recursively
# while nonzero), byte table lookups (two orders of 4 at once, or recursively
# while nonzero) and shifting x right while nonzero. Each method counts from
# its own Park-Miller random number (bitcount_random) and the 9 that follow
# it 13 apart. The generator is seeded with 1 once (so run 0 is
# TACLeBench's) and goes on from run to run. The two 256-entry tables (bitcnt_3.c's and
# bitcnt_4.c's, the same values) are Array<U32>s, made once from a string of
# digits. The C's longs hold values below 2^32 (the generator's are below
# 2^31, and 9 * 13 more), so they are U32s here. Prints the run count and a
# hash of every run's sum, h = h * 31 + sum. RUNS is 2,300,000 times the
# number of command-line words (1 with no arguments).

import Base

# a <= 0 as a C int (two's complement in a U32)
def I32.is_le0(+a: U32) -> Bool:
  Bool.or(U32.is_eq(a, 0), U32.is_ne(U32.and(a, 2147483648), 0))

# the tables of bitcnt_3.c and bitcnt_4.c
type T is Type:
  T{bits3: Array<U32>, bits4: Array<U32>}

def bits() -> String:
  "0112122312232334122323342334344512232334233434452334344534454556122323342334344523343445344545562334344534454556344545564556566712232334233434452334344534454556233434453445455634454556455656672334344534454556344545564556566734454556455656674556566756676778"

def load(s: String, +i: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SNil{}:
      a
    case SCon{c, t}:
      load(t, (i + 1 : U32), Array.set(U32, a, i, (Char.to_u32(c) - 48 : U32)))

# bitcnt_1.c, bitcount_bit_count: if (x) do n++ while (0 != (x = x & (x - 1)))
# (at most 32 times, the fuel)
@unsafe def bit_count.loop(c: Nat, +n: U32, +x: U32) -> U32:
  match c:
    case 0n:
      n
    case 1n+p:
      +y = U32.and(x, (x - 1 : U32))
      bit_count.more(p, (n + 1 : U32), y, U32.is_ne(y, 0))

@unsafe def bit_count.more(p: Nat, +n: U32, +x: U32, more: Bool) -> U32:
  match more:
    case True{}:
      bit_count.loop(p, n, x)
    case False{}:
      n

@unsafe def bit_count.go(+x: U32, nz: Bool) -> U32:
  match nz:
    case True{}:
      bit_count.loop(32n, 0, x)
    case False{}:
      0

@unsafe def bit_count(+x: U32) -> U32:
  bit_count.go(x, U32.is_ne(x, 0))

# bitcnt_2.c, bitcount_bitcount
def bitcount(+i: U32) -> U32:
  +i1 = (U32.shrn(U32.and(i, 2863311530), 1n) + U32.and(i, 1431655765) : U32)
  +i2 = (U32.shrn(U32.and(i1, 3435973836), 2n) + U32.and(i1, 858993459) : U32)
  +i3 = (U32.shrn(U32.and(i2, 4042322160), 4n) + U32.and(i2, 252645135) : U32)
  +i4 = (U32.shrn(U32.and(i3, 4278255360), 8n) + U32.and(i3, 16711935) : U32)
  (U32.shrn(U32.and(i4, 4294901760), 16n) + U32.and(i4, 65535) : U32)

# table reads: sum = s + table[i]
def tab.at(+s: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +v) = r
  (a, (s + v : U32))

def tab(+i: U32, +s: U32, a: Array<U32>) -> Array<U32> & U32:
  tab.at(s, a[i])

def tab.then(+i: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +s) = r
  tab(i, s, a)

# cnt + a count
def tab.add(+cnt: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +c) = r
  (a, (cnt + c : U32))

# bitcnt_3.c, bitcount_ntbl_bitcount: the 8 nybbles' counts, low to high
def ntbl_bitcount(+x: U32, a: Array<U32>) -> Array<U32> & U32:
  r0 = tab(U32.and(x, 15), 0, a)
  r1 = tab.then(U32.shrn(U32.and(x, 240), 4n), r0)
  r2 = tab.then(U32.shrn(U32.and(x, 3840), 8n), r1)
  r3 = tab.then(U32.shrn(U32.and(x, 61440), 12n), r2)
  r4 = tab.then(U32.shrn(U32.and(x, 983040), 16n), r3)
  r5 = tab.then(U32.shrn(U32.and(x, 15728640), 20n), r4)
  r6 = tab.then(U32.shrn(U32.and(x, 251658240), 24n), r5)
  tab.then(U32.shrn(U32.and(x, 4026531840), 28n), r6)

# byte n of x (the union's ch[n] on a little-endian machine)
def byte(+x: U32, +n: Nat) -> U32:
  U32.and(U32.shrn(x, n), 255)

# bitcnt_3.c, bitcount_BW_btbl_bitcount: bytes 0, 1, 3, 2
def BW_btbl_bitcount(+x: U32, a: Array<U32>) -> Array<U32> & U32:
  r0 = tab(byte(x, 0n), 0, a)
  r1 = tab.then(byte(x, 8n), r0)
  r2 = tab.then(byte(x, 24n), r1)
  tab.then(byte(x, 16n), r2)

# bitcnt_3.c, bitcount_AR_btbl_bitcount: bytes 0, 1, 2, 3
def AR_btbl_bitcount(+x: U32, a: Array<U32>) -> Array<U32> & U32:
  r0 = tab(byte(x, 0n), 0, a)
  r1 = tab.then(byte(x, 8n), r0)
  r2 = tab.then(byte(x, 16n), r1)
  tab.then(byte(x, 24n), r2)

# bitcnt_4.c, bitcount_ntbl_bitcnt: cnt = bits[x & 0xF];
# if (0 != (x >>= 4)) cnt += bitcount_ntbl_bitcnt(x)
@unsafe def ntbl_bitcnt(+x: U32, a: Array<U32>) -> Array<U32> & U32:
  ntbl_bitcnt.at(U32.shrn(x, 4n), a[U32.and(x, 15)])

@unsafe def ntbl_bitcnt.at(+y: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +cnt) = r
  ntbl_bitcnt.more(y, cnt, U32.is_ne(y, 0), a)

@unsafe def ntbl_bitcnt.more(+y: U32, +cnt: U32, more: Bool, a: Array<U32>) -> Array<U32> & U32:
  match more:
    case True{}:
      tab.add(cnt, ntbl_bitcnt(y, a))
    case False{}:
      (a, cnt)

# bitcnt_4.c, bitcount_btbl_bitcnt: cnt = bits[low byte of x];
# if (0 != (x >>= 8)) cnt += bitcount_btbl_bitcnt(x)
@unsafe def btbl_bitcnt(+x: U32, a: Array<U32>) -> Array<U32> & U32:
  btbl_bitcnt.at(U32.shrn(x, 8n), a[U32.and(x, 255)])

@unsafe def btbl_bitcnt.at(+y: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +cnt) = r
  btbl_bitcnt.more(y, cnt, U32.is_ne(y, 0), a)

@unsafe def btbl_bitcnt.more(+y: U32, +cnt: U32, more: Bool, a: Array<U32>) -> Array<U32> & U32:
  match more:
    case True{}:
      tab.add(cnt, btbl_bitcnt(y, a))
    case False{}:
      (a, cnt)

# bitcount.c, bitcount_bit_shifter: for (i = n = 0; x && i < 64; ++i, x >>= 1)
# n += x & 1 (i < 64 is the fuel)
@unsafe def bit_shifter.loop(c: Nat, +n: U32, +x: U32) -> U32:
  match c:
    case 0n:
      n
    case 1n+p:
      bit_shifter.at(p, n, x, U32.is_ne(x, 0))

@unsafe def bit_shifter.at(p: Nat, +n: U32, +x: U32, go: Bool) -> U32:
  match go:
    case False{}:
      n
    case True{}:
      bit_shifter.loop(p, (n + U32.and(x, 1) : U32), U32.shrn(x, 1n))

@unsafe def bit_shifter(+x: U32) -> U32:
  bit_shifter.loop(64n, 0, x)

# results of the table methods, with the tables put back
def t3(b4: Array<U32>, r: Array<U32> & U32) -> T & U32:
  (b3, +n) = r
  (T{b3, b4}, n)

def t4(b3: Array<U32>, r: Array<U32> & U32) -> T & U32:
  (b4, +n) = r
  (T{b3, b4}, n)

# switch (i): the method i (the C's switch, cases 0 .. 7, as nested matches)
@unsafe def count.sw(i: Nat, +x: U32, b3: Array<U32>, b4: Array<U32>) -> T & U32:
  match i:
    case 0n:
      (T{b3, b4}, bit_count(x))
    case 1n:
      (T{b3, b4}, bitcount(x))
    case 2n:
      t4(b3, ntbl_bitcnt(x, b4))
    case 3n:
      t4(b3, btbl_bitcnt(x, b4))
    case 4n:
      t3(b4, ntbl_bitcount(x, b3))
    case 5n:
      t3(b4, BW_btbl_bitcount(x, b3))
    case 6n:
      t3(b4, AR_btbl_bitcount(x, b3))
    case _:
      (T{b3, b4}, bit_shifter(x))

@unsafe def count(+i: Nat, +x: U32, t: T) -> T & U32:
  T{b3, b4} = t
  count.sw(i, x, b3, b4)

# bitcount_random: x[n + 1] = (7^5 x[n]) mod (2^31 - 1), Schrage's way, in C
# longs (the values fit C ints: two's complement in a U32)
def random.fix(+t: U32, le0: Bool) -> U32:
  match le0:
    case True{}:
      (t + 2147483647 : U32)
    case False{}:
      t

def random(+x: U32) -> U32:
  +hi = (x / 127773 : U32)
  +lo = (x % 127773 : U32)
  +t = (16807 * lo - 2836 * hi : U32)
  random.fix(t, I32.is_le0(t))

# the inner loop: j < bitcount_iterations (10, the fuel), seed += 13;
# bitcount_n += bitcount_res
@unsafe def inner(c: Nat, +i: Nat, +seed: U32, +n: U32, t: T) -> T & U32:
  match c:
    case 0n:
      (t, n)
    case 1n+p:
      inner.at(p, i, seed, n, count(i, seed, t))

@unsafe def inner.at(p: Nat, +i: Nat, +seed: U32, +n: U32, r: T & U32) -> T & U32:
  (t, +res) = r
  inner(p, i, (seed + 13 : U32), (n + res : U32), t)

# the generator's state (bitcount_randseed) and bitcount_n
type G is Data:
  G{rs: U32, n: U32}

# bitcount_main: for (i = 0; i < FUNCS; i++) (8, the fuel), the inner loop from
# seed = bitcount_random(); the generator's state goes on, and is returned
@unsafe def outer(c: Nat, +i: Nat, +rs: U32, +n: U32, t: T) -> T & G:
  match c:
    case 0n:
      (t, G{rs, n})
    case 1n+p:
      +s = random(rs)
      outer.at(p, i, s, inner(10n, i, s, n, t))

@unsafe def outer.at(p: Nat, +i: Nat, +rs: U32, r: T & U32) -> T & G:
  (t, +n) = r
  outer(p, 1n+i, rs, n, t)

# run after run: bitcount_n = 0, bitcount_main, fold bitcount_n into the hash
@unsafe def runs(c: Nat, +rs: U32, +h: U32, t: T) -> U32:
  match c:
    case 0n:
      h
    case 1n+p:
      runs.at(p, h, outer(8n, 0n, rs, 0, t))

@unsafe def runs.at(c: Nat, +h: U32, r: T & G) -> U32:
  (t, g) = r
  G{+rs, +n} = g
  runs(c, rs, (h * 31 + n : U32), t)

# bitcount_init: bitcount_randseed = 1; bitcount_init3 and bitcount_init4
def run(+r: Nat) -> String:
  "runs " ++ Nat.show(r) ++ " hash " ++ U32.show(runs(r, 1, 0, T{load(bits(), 0, Array.new(U32, 8n, 0)), load(bits(), 0, Array.new(U32, 8n, 0))}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(2300000n, List.length(&1, String, args))))
