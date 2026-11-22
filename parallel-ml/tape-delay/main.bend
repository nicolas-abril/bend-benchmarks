# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/tape-delay/
# main.sml, with mpllib's Signal.delay (delay') and NewWaveIO (readSound's
# samples, writeSound's bytes); deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# tape-delay: an echo (delay 0.5 s, decay 0.2) on a mono sound of n samples at
# 44.1 kHz, n = 128,860,284 (twelve times mangore-waltz.wav's length) times
# the number of command-line words, generated as ../reverb's: sample j is the 16-bit word hash(j) mod 2^16, read as readSound
# reads one (signed, / 32768). Signal.delay is one comb filter, delay' at
# D = 22050 samples: the samples, laid out as rows of D, are cut into strips
# of 600 columns (parfor 1), each strip's blocks of 50 rows summarised in
# parallel (parfor 1), the summaries combed recursively, and the blocks filled
# in parallel (parfor 1); below 10,000 samples a comb is sequential. Prints
# main.sml's lines, then the size and a hash of the WAV file it writes with
# -output.
#
# Arrays read or written by both sides of a fork are shared with Base's
# @unsafe Array.fork and Array.join; each side writes only its own slots.

import Base

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

def depth(+n: U32) -> Nat:
  1n+U32.log2((U32.max(n, 2) - 1 : U32))

def fpick(c: Bool, +a: F32, +b: F32) -> F32:
  match c:
    case True{}:
      a
    case False{}:
      b

# Util.ceilDiv n k
def cdiv(+n: U32, +k: U32) -> U32:
  (1 + (n - 1 : U32) / k : U32)

type A2 is Type:
  A2{a: Array<F32>, b: Array<F32>}

type A3 is Type:
  A3{a: Array<F32>, b: Array<F32>, c: Array<F32>}

def a2.split(fa: Array<F32> & Array<F32>, fb: Array<F32> & Array<F32>) -> A2 & A2:
  (a0, a1) = fa
  (b0, b1) = fb
  (A2{a0, b0}, A2{a1, b1})

def a2.fork(x: A2) -> A2 & A2:
  A2{a, b} = x
  a2.split(Array.fork(F32, a), Array.fork(F32, b))

def a2.join(x: A2, y: A2) -> A2:
  A2{a0, b0} = x
  A2{a1, b1} = y
  A2{Array.join(F32, a0, a1), Array.join(F32, b0, b1)}

def a3.split(fa: Array<F32> & Array<F32>, fb: Array<F32> & Array<F32>, fc: Array<F32> & Array<F32>) -> A3 & A3:
  (a0, a1) = fa
  (b0, b1) = fb
  (c0, c1) = fc
  (A3{a0, b0, c0}, A3{a1, b1, c1})

def a3.fork(x: A3) -> A3 & A3:
  A3{a, b, c} = x
  a3.split(Array.fork(F32, a), Array.fork(F32, b), Array.fork(F32, c))

def a3.join(x: A3, y: A3) -> A3:
  A3{a0, b0, c0} = x
  A3{a1, b1, c1} = y
  A3{Array.join(F32, a0, a1), Array.join(F32, b0, b1), Array.join(F32, c0, c1)}

# Signal.delay'
# -------------

# pow a n, by squaring, as Signal.pow
@unsafe
def pow(+a: F32, +n: U32) -> F32:
  pow.at(U32.is_le(n, 1), U32.is_even(n), a, n)

@unsafe
def pow.at(one: Bool, even: Bool, +a: F32, +n: U32) -> F32:
  match one even:
    case True{} _:
      a
    case False{} True{}:
      pow((a * a : F32), (n / 2 : U32))
    case False{} False{}:
      (a * pow((a * a : F32), (n / 2 : U32)) : F32)

def input.at(inside: Bool, +k: U32, d: Array<F32>) -> Array<F32> & F32:
  match inside:
    case True{}:
      Array.get(F32, d, k)
    case False{}:
      (d, 0.0)

# input i j: data[i * D + j], 0 past n (k = i * D + j)
def input(+k: U32, +n: U32, d: Array<F32>) -> Array<F32> & F32:
  input.at((k < n : U32), k, d)

def set.out.at(inside: Bool, +k: U32, +x: F32, o: Array<F32>) -> Array<F32>:
  match inside:
    case True{}:
      Array.set(F32, o, k, x)
    case False{}:
      o

# setOutput: only below n
def set.out(+k: U32, +n: U32, +x: F32, o: Array<F32>) -> Array<F32>:
  set.out.at((k < n : U32), k, x, o)

# delaySequential D a data
@unsafe
def seq.x(+k: Nat, +i: U32, +dd: U32, +al: F32, o: Array<F32>, r: Array<F32> & F32) -> A2:
  (d, +x) = r
  seq.x.at((i < dd : U32), k, i, dd, al, x, d, o)

@unsafe
def seq.x.at(early: Bool, +k: Nat, +i: U32, +dd: U32, +al: F32, +x: F32, d: Array<F32>, o: Array<F32>) -> A2:
  match early:
    case True{}:
      seq.go(k, (i + 1 : U32), dd, al, A2{d, Array.set(F32, o, i, x)})
    case False{}:
      seq.old2(k, i, dd, al, x, d, Array.get(F32, o, (i - dd : U32)))

@unsafe
def seq.old2(+k: Nat, +i: U32, +dd: U32, +al: F32, +x: F32, d: Array<F32>, r: Array<F32> & F32) -> A2:
  (o, +y) = r
  seq.go(k, (i + 1 : U32), dd, al, A2{d, Array.set(F32, o, i, (x + (al * y : F32) : F32))})

@unsafe
def seq.go(+k: Nat, +i: U32, +dd: U32, +al: F32, s: A2) -> A2:
  match k:
    case 0n:
      s
    case 1n+p:
      A2{d, o} = s
      seq.x(p, i, dd, al, o, Array.get(F32, d, i))

# doBlock b: the summary row of block b (rows ilo .. ihi - 1) of a strip,
# s = A2{data, summaries}
@unsafe
def blk.row0(+k: Nat, +j: U32, +ilo: U32, +jlo: U32, +dd: U32, +n: U32, +so: U32, s: A2) -> A2:
  match k:
    case 0n:
      s
    case 1n+p:
      A2{d, sm} = s
      blk.row0.put(p, j, ilo, jlo, dd, n, so, sm, input((ilo * dd + jlo + j : U32), n, d))

@unsafe
def blk.row0.put(+k: Nat, +j: U32, +ilo: U32, +jlo: U32, +dd: U32, +n: U32, +so: U32, sm: Array<F32>, r: Array<F32> & F32) -> A2:
  (d, +x) = r
  blk.row0(k, (j + 1 : U32), ilo, jlo, dd, n, so, A2{d, Array.set(F32, sm, (so + j : U32), x)})

@unsafe
def blk.cell(+k: Nat, +i: U32, +j: U32, +jlo: U32, +dd: U32, +n: U32, +so: U32, +al: F32, s: A2) -> A2:
  match k:
    case 0n:
      s
    case 1n+p:
      A2{d, sm} = s
      blk.cell.x(p, i, j, jlo, dd, n, so, al, sm, input((i * dd + jlo + j : U32), n, d))

@unsafe
def blk.cell.x(+k: Nat, +i: U32, +j: U32, +jlo: U32, +dd: U32, +n: U32, +so: U32, +al: F32, sm: Array<F32>, r: Array<F32> & F32) -> A2:
  (d, +x) = r
  blk.cell.s(k, i, j, jlo, dd, n, so, al, x, d, Array.get(F32, sm, (so + j : U32)))

@unsafe
def blk.cell.s(+k: Nat, +i: U32, +j: U32, +jlo: U32, +dd: U32, +n: U32, +so: U32, +al: F32, +x: F32, d: Array<F32>, r: Array<F32> & F32) -> A2:
  (sm, +y) = r
  blk.cell(k, i, (j + 1 : U32), jlo, dd, n, so, al, A2{d, Array.set(F32, sm, (so + j : U32), (x + (al * y : F32) : F32))})

def blk.rows(+k: Nat, +i: U32, +w: U32, +jlo: U32, +dd: U32, +n: U32, +so: U32, +al: F32, s: A2) -> A2:
  match k:
    case 0n:
      s
    case 1n+p:
      blk.rows(p, (i + 1 : U32), w, jlo, dd, n, so, al, blk.cell(U32.to_nat(w), i, 0, jlo, dd, n, so, al, s))

def do_block(+b: U32, +w: U32, +jlo: U32, +dd: U32, +n: U32, +rows: U32, +al: F32, s: A2) -> A2:
  +ilo = (50 * b : U32)
  +ihi = U32.min(rows, (ilo + 50 : U32))
  blk.rows(U32.to_nat((ihi - ilo - 1 : U32)), (ilo + 1 : U32), w, jlo, dd, n, (w * b : U32), al, blk.row0(U32.to_nat(w), 0, ilo, jlo, dd, n, (w * b : U32), s))

# ForkJoin.parfor 1 (lo, lo + k) doBlock
@unsafe
def blocks(+lo: U32, +k: U32, +w: U32, +jlo: U32, +dd: U32, +n: U32, +rows: U32, +al: F32, s: A2) -> A2:
  blocks.at(U32.is_le(k, 1), lo, k, w, jlo, dd, n, rows, al, s)

@unsafe
def blocks.at(small: Bool, +lo: U32, +k: U32, +w: U32, +jlo: U32, +dd: U32, +n: U32, +rows: U32, +al: F32, s: A2) -> A2:
  match small:
    case True{}:
      blocks.one(U32.is_zero(k), lo, w, jlo, dd, n, rows, al, s)
    case False{}:
      blocks.fork(lo, U32.shr(k), k, w, jlo, dd, n, rows, al, a2.fork(s))

def blocks.one(none: Bool, +lo: U32, +w: U32, +jlo: U32, +dd: U32, +n: U32, +rows: U32, +al: F32, s: A2) -> A2:
  match none:
    case True{}:
      s
    case False{}:
      do_block(lo, w, jlo, dd, n, rows, al, s)

@unsafe
def blocks.fork(+lo: U32, +hf: U32, +k: U32, +w: U32, +jlo: U32, +dd: U32, +n: U32, +rows: U32, +al: F32, f: A2 & A2) -> A2:
  (s0, s1) = f
  x y = blocks(lo, hf, w, jlo, dd, n, rows, al, s0) blocks((lo + hf : U32), (k - hf : U32), w, jlo, dd, n, rows, al, s1)
  a2.join(x, y)

# fillOutputBlock b, s = A3{data, summaries', output}
@unsafe
def fill.top(+k: Nat, +j: U32, +dd: U32, +n: U32, s: A3) -> A3:
  match k:
    case 0n:
      s
    case 1n+p:
      A3{d, sm, o} = s
      fill.top.put(p, j, dd, n, sm, o, input(j, n, d))

@unsafe
def fill.top.put(+k: Nat, +j: U32, +dd: U32, +n: U32, sm: Array<F32>, o: Array<F32>, r: Array<F32> & F32) -> A3:
  (d, +x) = r
  fill.top(k, (j + 1 : U32), dd, n, A3{d, sm, set.out(j, n, x, o)})

@unsafe
def fill.first(+k: Nat, +j: U32, +ilo: U32, +jlo: U32, +dd: U32, +n: U32, +so: U32, +al: F32, s: A3) -> A3:
  match k:
    case 0n:
      s
    case 1n+p:
      A3{d, sm, o} = s
      fill.first.x(p, j, ilo, jlo, dd, n, so, al, sm, o, input((ilo * dd + jlo + j : U32), n, d))

@unsafe
def fill.first.x(+k: Nat, +j: U32, +ilo: U32, +jlo: U32, +dd: U32, +n: U32, +so: U32, +al: F32, sm: Array<F32>, o: Array<F32>, r: Array<F32> & F32) -> A3:
  (d, +x) = r
  fill.first.s(k, j, ilo, jlo, dd, n, so, al, x, d, o, Array.get(F32, sm, (so + j : U32)))

@unsafe
def fill.first.s(+k: Nat, +j: U32, +ilo: U32, +jlo: U32, +dd: U32, +n: U32, +so: U32, +al: F32, +x: F32, d: Array<F32>, o: Array<F32>, r: Array<F32> & F32) -> A3:
  (sm, +y) = r
  fill.first(k, (j + 1 : U32), ilo, jlo, dd, n, so, al, A3{d, sm, set.out((ilo * dd + jlo + j : U32), n, (x + (al * y : F32) : F32), o)})

@unsafe
def fill.cell(+k: Nat, +i: U32, +j: U32, +dd: U32, +n: U32, +al: F32, s: A3) -> A3:
  match k:
    case 0n:
      s
    case 1n+p:
      A3{d, sm, o} = s
      fill.cell.x(p, i, j, dd, n, al, sm, o, input((i * dd + j : U32), n, d))

@unsafe
def fill.cell.x(+k: Nat, +i: U32, +j: U32, +dd: U32, +n: U32, +al: F32, sm: Array<F32>, o: Array<F32>, r: Array<F32> & F32) -> A3:
  (d, +x) = r
  fill.cell.o(k, i, j, dd, n, al, x, d, sm, Array.get(F32, o, ((i - 1) * dd + j : U32)))

@unsafe
def fill.cell.o(+k: Nat, +i: U32, +j: U32, +dd: U32, +n: U32, +al: F32, +x: F32, d: Array<F32>, sm: Array<F32>, r: Array<F32> & F32) -> A3:
  (o, +y) = r
  fill.cell(k, i, (j + 1 : U32), dd, n, al, A3{d, sm, set.out((i * dd + j : U32), n, (x + (al * y : F32) : F32), o)})

def fill.rows(+k: Nat, +i: U32, +w: U32, +jlo: U32, +dd: U32, +n: U32, +al: F32, s: A3) -> A3:
  match k:
    case 0n:
      s
    case 1n+p:
      fill.rows(p, (i + 1 : U32), w, jlo, dd, n, al, fill.cell(U32.to_nat(w), i, jlo, dd, n, al, s))

def fill.head(top: Bool, +b: U32, +w: U32, +jlo: U32, +ilo: U32, +dd: U32, +n: U32, +al: F32, s: A3) -> A3:
  match top:
    case True{}:
      fill.top(U32.to_nat(w), jlo, dd, n, s)
    case False{}:
      fill.first(U32.to_nat(w), 0, ilo, jlo, dd, n, (w * (b - 1) : U32), al, s)

def fill_block(+b: U32, +w: U32, +jlo: U32, +dd: U32, +n: U32, +rows: U32, +al: F32, s: A3) -> A3:
  +ilo = (50 * b : U32)
  +ihi = U32.min(rows, (ilo + 50 : U32))
  fill.rows(U32.to_nat((ihi - ilo - 1 : U32)), (ilo + 1 : U32), w, jlo, dd, n, al, fill.head(U32.is_zero(b), b, w, jlo, ilo, dd, n, al, s))

# ForkJoin.parfor 1 (lo, lo + k) fillOutputBlock
@unsafe
def fills(+lo: U32, +k: U32, +w: U32, +jlo: U32, +dd: U32, +n: U32, +rows: U32, +al: F32, s: A3) -> A3:
  fills.at(U32.is_le(k, 1), lo, k, w, jlo, dd, n, rows, al, s)

@unsafe
def fills.at(small: Bool, +lo: U32, +k: U32, +w: U32, +jlo: U32, +dd: U32, +n: U32, +rows: U32, +al: F32, s: A3) -> A3:
  match small:
    case True{}:
      fills.one(U32.is_zero(k), lo, w, jlo, dd, n, rows, al, s)
    case False{}:
      fills.fork(lo, U32.shr(k), k, w, jlo, dd, n, rows, al, a3.fork(s))

def fills.one(none: Bool, +lo: U32, +w: U32, +jlo: U32, +dd: U32, +n: U32, +rows: U32, +al: F32, s: A3) -> A3:
  match none:
    case True{}:
      s
    case False{}:
      fill_block(lo, w, jlo, dd, n, rows, al, s)

@unsafe
def fills.fork(+lo: U32, +hf: U32, +k: U32, +w: U32, +jlo: U32, +dd: U32, +n: U32, +rows: U32, +al: F32, f: A3 & A3) -> A3:
  (s0, s1) = f
  x y = fills(lo, hf, w, jlo, dd, n, rows, al, s0) fills((lo + hf : U32), (k - hf : U32), w, jlo, dd, n, rows, al, s1)
  a3.join(x, y)

# doColumnStrip c, s = A2{data, output}
@unsafe
def strip.filled(r: A3) -> A2:
  A3{d, sm, o2} = r
  A2{d, o2}

@unsafe
def strip.combed(+w: U32, +jlo: U32, +dd: U32, +n: U32, +rows: U32, +nrs: U32, +al: F32, d: Array<F32>, o: Array<F32>, r: A2) -> A2:
  A2{sm, sm2} = r
  strip.filled(fills(0, nrs, w, jlo, dd, n, rows, al, A3{d, sm2, o}))

@unsafe
def strip.summed(+w: U32, +jlo: U32, +dd: U32, +n: U32, +rows: U32, +nrs: U32, +al: F32, +pa: F32, o: Array<F32>, r: A2) -> A2:
  A2{d, sm} = r
  strip.combed(w, jlo, dd, n, rows, nrs, al, d, o, delay(w, pa, (w * nrs : U32), sm))

@unsafe
def strip(+c: U32, +dd: U32, +n: U32, +rows: U32, +nrs: U32, +al: F32, +pa: F32, s: A2) -> A2:
  A2{d, o} = s
  +jlo = (600 * c : U32)
  +w = (U32.min(dd, (jlo + 600 : U32)) - jlo : U32)
  strip.summed(w, jlo, dd, n, rows, nrs, al, pa, o, blocks(0, nrs, w, jlo, dd, n, rows, al, A2{d, Array.new(F32, depth((w * nrs : U32)), 0.0)}))

# ForkJoin.parfor 1 (lo, lo + k) doColumnStrip
@unsafe
def strips(+lo: U32, +k: U32, +dd: U32, +n: U32, +rows: U32, +nrs: U32, +al: F32, +pa: F32, s: A2) -> A2:
  strips.at(U32.is_le(k, 1), lo, k, dd, n, rows, nrs, al, pa, s)

@unsafe
def strips.at(small: Bool, +lo: U32, +k: U32, +dd: U32, +n: U32, +rows: U32, +nrs: U32, +al: F32, +pa: F32, s: A2) -> A2:
  match small:
    case True{}:
      strips.one(U32.is_zero(k), lo, dd, n, rows, nrs, al, pa, s)
    case False{}:
      strips.fork(lo, U32.shr(k), k, dd, n, rows, nrs, al, pa, a2.fork(s))

@unsafe
def strips.one(none: Bool, +lo: U32, +dd: U32, +n: U32, +rows: U32, +nrs: U32, +al: F32, +pa: F32, s: A2) -> A2:
  match none:
    case True{}:
      s
    case False{}:
      strip(lo, dd, n, rows, nrs, al, pa, s)

@unsafe
def strips.fork(+lo: U32, +hf: U32, +k: U32, +dd: U32, +n: U32, +rows: U32, +nrs: U32, +al: F32, +pa: F32, f: A2 & A2) -> A2:
  (s0, s1) = f
  x y = strips(lo, hf, dd, n, rows, nrs, al, pa, s0) strips((lo + hf : U32), (k - hf : U32), dd, n, rows, nrs, al, pa, s1)
  a2.join(x, y)

@unsafe
def delay.at(small: Bool, +dd: U32, +al: F32, +n: U32, d: Array<F32>) -> A2:
  match small:
    case True{}:
      seq.go(U32.to_nat(n), 0, dd, al, A2{d, Array.new(F32, depth(n), 0.0)})
    case False{}:
      +rows = cdiv(n, dd)
      strips(0, cdiv(dd, 600), dd, n, rows, cdiv(rows, 50), al, pow(al, 50), A2{d, Array.new(F32, depth(n), 0.0)})

# Signal.delay' D alpha data (n samples): the data back, and the output
@unsafe
def delay(+dd: U32, +al: F32, +n: U32, d: Array<F32>) -> A2:
  delay.at(U32.is_le(n, 10000), dd, al, n, d)

# Tabulating
# ----------

# readSample16 of the generated sample j, summed over the one channel
def sample(+j: U32) -> F32:
  +w = (hash(j) .&. 65535 : U32)
  (0.0 + ((U32.to_f32(w) - fpick((w >= 32768 : U32), 65536.0, 0.0) : F32) / 32768.0 : F32) : F32)

def dry.leaf(+k: Nat, +i: U32, a: Array<F32>) -> Array<F32>:
  match k:
    case 0n:
      a
    case 1n+p:
      dry.leaf(p, (i + 1 : U32), Array.set(F32, a, i, sample(i)))

# SeqBasis.tabulate 1000 (lo, lo + k) of the samples
@unsafe
def dry(+lo: U32, +k: U32, a: Array<F32>) -> Array<F32>:
  dry.at(U32.is_le(k, 1000), lo, k, a)

@unsafe
def dry.at(small: Bool, +lo: U32, +k: U32, a: Array<F32>) -> Array<F32>:
  match small:
    case True{}:
      dry.leaf(U32.to_nat(k), lo, a)
    case False{}:
      dry.fork(lo, U32.shr(k), k, Array.fork(F32, a))

@unsafe
def dry.fork(+lo: U32, +hf: U32, +k: U32, f: Array<F32> & Array<F32>) -> Array<F32>:
  (a0, a1) = f
  x y = dry(lo, hf, a0) dry((lo + hf : U32), (k - hf : U32), a1)
  Array.join(F32, x, y)

# NewWaveIO.writeSound's bytes
# ----------------------------

def b8(+c: U32, +x: U32) -> U32:
  (c * 31 + (x .&. 255 : U32) : U32)

def w16l(+c: U32, +x: U32) -> U32:
  b8(b8(c, x), (x >> 8n : U32))

def w32l(+c: U32, +x: U32) -> U32:
  w16l(w16l(c, x), (x >> 16n : U32))

def w32b(+c: U32, +x: U32) -> U32:
  b8(b8(b8(b8(c, (x >> 24n : U32)), (x >> 16n : U32)), (x >> 8n : U32)), x)

# Real.round: to nearest, ties to even (y integral-valued below 2^24)
def rnd.at(+f: F32, +d: F32) -> F32:
  (f + fpick((d > 0.5 : F32) || (F32.is_eq(d, 0.5) && Bool.not(F32.is_eq(F32.mod(f, 2.0), 0.0))), 1.0, 0.0) : F32)

def rnd(+y: F32) -> F32:
  +f = F32.floor(y)
  rnd.at(f, (y - f : F32))

# a sample as writeSound writes it: clamped, Real.round (s * 32767), + 65536
# when negative
def word(+s: F32) -> U32:
  +r = rnd((F32.max(F32.neg(1.0), F32.min(1.0, s)) * 32767.0 : F32))
  F32.to_u32((r + fpick((r < 0.0 : F32), 65536.0, 0.0) : F32))

@unsafe
def wav.go(+k: Nat, +i: U32, +c: U32, a: Array<F32>) -> U32:
  match k:
    case 0n:
      c
    case 1n+p:
      wav.put(p, i, c, Array.get(F32, a, i))

def wav.put(+k: Nat, +i: U32, +c: U32, r: Array<F32> & F32) -> U32:
  (a, +x) = r
  wav.go(k, (i + 1 : U32), w16l(c, word(x)), a)

@unsafe
def wav(+sr: U32, +len: U32, a: Array<F32>) -> U32:
  +c0 = w32b(w32l(w32b(0, 1380533830), (44 + len * 2 - 8 : U32)), 1463899717)
  +c1 = w16l(w16l(w32l(w32l(w16l(w16l(w32l(w32b(c0, 1718449184), 16), 1), 1), sr), (sr * 2 : U32)), 2), 16)
  wav.go(U32.to_nat(len), 0, w32l(w32b(c1, 1684108385), (2 * len : U32)), a)

# Signal.delay 0.5 0.2
# --------------------

def out(+n: U32, a: Array<F32>) -> String:
  "delay 0.5s\ndecay 0.2 (-14dB)\nuse -output file.wav to hear results\nwav " ++ U32.show((44 + 2 * n : U32)) ++ " bytes\ncheck " ++ U32.show(wav(44100, n, a))

@unsafe
def echoed(+n: U32, r: A2) -> String:
  A2{d, o} = r
  out(n, o)

@unsafe
def run(+s: U32) -> String:
  +n = (128860284 * s : U32)
  echoed(n, delay(22050, 0.2, n, dry(0, n, Array.new(F32, depth(n), 0.0))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(List.length(&1, String, args))))
