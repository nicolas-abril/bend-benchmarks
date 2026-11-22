# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/reverb/
# main.sml, with mpllib's Signal.reverb (delay', allPass') and NewWaveIO
# (readSound's samples, compress, writeSound's bytes); deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# reverb: reverberates a mono sound of n = 32,215,071 samples at 44.1 kHz
# (times the number of command-line words; three times the length of
# mangore-waltz.wav, the harness's input), generated: sample j is the 16-bit
# word hash(j) mod 2^16, read as readSound reads one (signed, / 32768). Four comb filters run in
# parallel (par4), each Signal.delay': the samples, laid out as rows of D,
# are cut into strips of 600 columns (parfor 1), each strip's blocks of 50
# rows summarised in parallel (parfor 1), the summaries combed recursively,
# and the blocks filled in parallel (parfor 1); below 10,000 samples a comb
# is sequential. The combs are summed and passed through two all-pass filters
# (Seq.tabulate), the wet signal mixes in three early echoes (Seq.tabulate),
# and NewWaveIO.compress scales by the maximum amplitude (a parallel reduce,
# grain 10,000) and compresses logarithmically (Seq.map). Seq's loops have
# grain 5000. Prints main.sml's line, then the size and a hash of the WAV file
# it writes with -output.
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

# combs i: the sum of the four combs, a = A3{c1 + c2 (in a), c3, c4}; the
# four are read through two arrays per side: A2{c1, c2} and A2{c3, c4}
type C4 is Type:
  C4{c1: Array<F32>, c2: Array<F32>, c3: Array<F32>, c4: Array<F32>, out: Array<F32>}

def c4.split(f1: Array<F32> & Array<F32>, f2: Array<F32> & Array<F32>, f3: Array<F32> & Array<F32>, f4: Array<F32> & Array<F32>, fo: Array<F32> & Array<F32>) -> C4 & C4:
  (a0, a1) = f1
  (b0, b1) = f2
  (c0, c1) = f3
  (d0, d1) = f4
  (o0, o1) = fo
  (C4{a0, b0, c0, d0, o0}, C4{a1, b1, c1, d1, o1})

def c4.fork(x: C4) -> C4 & C4:
  C4{a, b, c, d, o} = x
  c4.split(Array.fork(F32, a), Array.fork(F32, b), Array.fork(F32, c), Array.fork(F32, d), Array.fork(F32, o))

def c4.join(x: C4, y: C4) -> C4:
  C4{a0, b0, c0, d0, o0} = x
  C4{a1, b1, c1, d1, o1} = y
  C4{Array.join(F32, a0, a1), Array.join(F32, b0, b1), Array.join(F32, c0, c1), Array.join(F32, d0, d1), Array.join(F32, o0, o1)}

def g4(+i: U32, +x1: F32, +x2: F32, +x3: F32, a: Array<F32>, b: Array<F32>, c: Array<F32>, o: Array<F32>, r: Array<F32> & F32) -> C4:
  (d, +x4) = r
  C4{a, b, c, d, Array.set(F32, o, i, (((x1 + x2 : F32) + x3 : F32) + x4 : F32))}

def g3(+i: U32, +x1: F32, +x2: F32, a: Array<F32>, b: Array<F32>, d: Array<F32>, o: Array<F32>, r: Array<F32> & F32) -> C4:
  (c, +x3) = r
  g4(i, x1, x2, x3, a, b, c, o, Array.get(F32, d, i))

def g2(+i: U32, +x1: F32, a: Array<F32>, c: Array<F32>, d: Array<F32>, o: Array<F32>, r: Array<F32> & F32) -> C4:
  (b, +x2) = r
  g3(i, x1, x2, a, b, d, o, Array.get(F32, c, i))

def g1(+i: U32, b: Array<F32>, c: Array<F32>, d: Array<F32>, o: Array<F32>, r: Array<F32> & F32) -> C4:
  (a, +x) = r
  g2(i, x, a, c, d, o, Array.get(F32, b, i))

def comb.leaf(+k: Nat, +i: U32, s: C4) -> C4:
  match k:
    case 0n:
      s
    case 1n+p:
      C4{a, b, c, d, o} = s
      comb.leaf(p, (i + 1 : U32), g1(i, b, c, d, o, Array.get(F32, a, i)))

# Seq.tabulate combs n (grain 5000)
@unsafe
def combs(+lo: U32, +k: U32, s: C4) -> C4:
  combs.at(U32.is_le(k, 5000), lo, k, s)

@unsafe
def combs.at(small: Bool, +lo: U32, +k: U32, s: C4) -> C4:
  match small:
    case True{}:
      comb.leaf(U32.to_nat(k), lo, s)
    case False{}:
      combs.fork(lo, U32.shr(k), k, c4.fork(s))

@unsafe
def combs.fork(+lo: U32, +hf: U32, +k: U32, f: C4 & C4) -> C4:
  (s0, s1) = f
  x y = combs(lo, hf, s0) combs((lo + hf : U32), (k - hf : U32), s1)
  c4.join(x, y)

# allPass' D a: output j = (1 - a a) combed[j - D] - a data[j], s = A3{data, combed, output}
def ap.get(inside: Bool, +k: U32, c: Array<F32>) -> Array<F32> & F32:
  match inside:
    case True{}:
      Array.get(F32, c, k)
    case False{}:
      (c, 0.0)

def ap.c(+j: U32, +al: F32, +x: F32, d: Array<F32>, o: Array<F32>, r: Array<F32> & F32) -> A3:
  (c, +y) = r
  A3{d, c, Array.set(F32, o, j, (((1.0 - (al * al : F32) : F32) * y : F32) - (al * x : F32) : F32))}

def ap.x(+j: U32, +dd: U32, +al: F32, c: Array<F32>, o: Array<F32>, r: Array<F32> & F32) -> A3:
  (d, +x) = r
  ap.c(j, al, x, d, o, ap.get((j >= dd : U32), (j - dd : U32), c))

def ap.leaf(+k: Nat, +j: U32, +dd: U32, +al: F32, s: A3) -> A3:
  match k:
    case 0n:
      s
    case 1n+p:
      A3{d, c, o} = s
      ap.leaf(p, (j + 1 : U32), dd, al, ap.x(j, dd, al, c, o, Array.get(F32, d, j)))

@unsafe
def aps(+lo: U32, +k: U32, +dd: U32, +al: F32, s: A3) -> A3:
  aps.at(U32.is_le(k, 5000), lo, k, dd, al, s)

@unsafe
def aps.at(small: Bool, +lo: U32, +k: U32, +dd: U32, +al: F32, s: A3) -> A3:
  match small:
    case True{}:
      ap.leaf(U32.to_nat(k), lo, dd, al, s)
    case False{}:
      aps.fork(lo, U32.shr(k), k, dd, al, a3.fork(s))

@unsafe
def aps.fork(+lo: U32, +hf: U32, +k: U32, +dd: U32, +al: F32, f: A3 & A3) -> A3:
  (s0, s1) = f
  x y = aps(lo, hf, dd, al, s0) aps((lo + hf : U32), (k - hf : U32), dd, al, s1)
  a3.join(x, y)

def ap.done(r: A3) -> Array<F32>:
  A3{d, c, o} = r
  o

@unsafe
def ap.combed(+dd: U32, +al: F32, +n: U32, r: A2) -> Array<F32>:
  A2{d, c} = r
  ap.done(aps(0, n, dd, al, A3{d, c, Array.new(F32, depth(n), 0.0)}))

# allPass' D a data
@unsafe
def all_pass(+dd: U32, +al: F32, +n: U32, d: Array<F32>) -> Array<F32>:
  ap.combed(dd, al, n, delay(dd, al, n, d))

# wet i: shiftBy 0 dry i + 0.6 shiftBy 1013 dry i + 0.5 shiftBy 1102 dry i
#   + 0.4 shiftBy 1300 dry i + 0.75 shiftBy 1500 fused i, s = A3{dry, fused, wet}
def shift(+k: U32, +n: U32, +i: U32, a: Array<F32>) -> Array<F32> & F32:
  ap.get(((i >= k : U32) && (i < (n + k : U32) : U32)), (i - k : U32), a)

def wet.s4(+i: U32, +n: U32, +x0: F32, +x1: F32, +x2: F32, +x3: F32, d: Array<F32>, o: Array<F32>, r: Array<F32> & F32) -> A3:
  (f, +y) = r
  A3{d, f, Array.set(F32, o, i, ((((x0 + (0.6 * x1 : F32) : F32) + (0.5 * x2 : F32) : F32) + (0.4 * x3 : F32) : F32) + (0.75 * y : F32) : F32))}

def wet.s3(+i: U32, +n: U32, +x0: F32, +x1: F32, +x2: F32, f: Array<F32>, o: Array<F32>, r: Array<F32> & F32) -> A3:
  (d, +x3) = r
  wet.s4(i, n, x0, x1, x2, x3, d, o, shift(1500, n, i, f))

def wet.s2(+i: U32, +n: U32, +x0: F32, +x1: F32, f: Array<F32>, o: Array<F32>, r: Array<F32> & F32) -> A3:
  (d, +x2) = r
  wet.s3(i, n, x0, x1, x2, f, o, shift(1300, n, i, d))

def wet.s1(+i: U32, +n: U32, +x0: F32, f: Array<F32>, o: Array<F32>, r: Array<F32> & F32) -> A3:
  (d, +x1) = r
  wet.s2(i, n, x0, x1, f, o, shift(1102, n, i, d))

def wet.s0(+i: U32, +n: U32, f: Array<F32>, o: Array<F32>, r: Array<F32> & F32) -> A3:
  (d, +x0) = r
  wet.s1(i, n, x0, f, o, shift(1013, n, i, d))

def wet.leaf(+k: Nat, +i: U32, +n: U32, s: A3) -> A3:
  match k:
    case 0n:
      s
    case 1n+p:
      A3{d, f, o} = s
      wet.leaf(p, (i + 1 : U32), n, wet.s0(i, n, f, o, shift(0, n, i, d)))

@unsafe
def wets(+lo: U32, +k: U32, +n: U32, s: A3) -> A3:
  wets.at(U32.is_le(k, 5000), lo, k, n, s)

@unsafe
def wets.at(small: Bool, +lo: U32, +k: U32, +n: U32, s: A3) -> A3:
  match small:
    case True{}:
      wet.leaf(U32.to_nat(k), lo, n, s)
    case False{}:
      wets.fork(lo, U32.shr(k), k, n, a3.fork(s))

@unsafe
def wets.fork(+lo: U32, +hf: U32, +k: U32, +n: U32, f: A3 & A3) -> A3:
  (s0, s1) = f
  x y = wets(lo, hf, n, s0) wets((lo + hf : U32), (k - hf : U32), n, s1)
  a3.join(x, y)

# NewWaveIO.compress 2.0
# ----------------------

@unsafe
def mx.put(+k: Nat, +i: U32, +m: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +x) = r
  mx(k, (i + 1 : U32), F32.max(m, F32.abs(x)), a)

# foldl Real.max 1.0 over a block
def mx(+k: Nat, +i: U32, +m: F32, a: Array<F32>) -> Array<F32> & F32:
  match k:
    case 0n:
      (a, m)
    case 1n+p:
      mx.put(p, i, m, Array.get(F32, a, i))

def mx.add(a: Array<F32> & F32, b: Array<F32> & F32) -> Array<F32> & F32:
  (a0, +x) = a
  (a1, +y) = b
  (Array.join(F32, a0, a1), F32.max(x, y))

# SeqBasis.reduce 10000 Real.max 1.0 (0, n) of the amplitudes, blocks b0 .. b1 - 1
@unsafe
def maxa(+b0: U32, +b1: U32, +n: U32, a: Array<F32>) -> Array<F32> & F32:
  maxa.at(U32.is_eq((b1 - b0 : U32), 1), b0, b1, n, a)

@unsafe
def maxa.at(one: Bool, +b0: U32, +b1: U32, +n: U32, a: Array<F32>) -> Array<F32> & F32:
  match one:
    case True{}:
      +lo = (b0 * 10000 : U32)
      mx(U32.to_nat((U32.min((lo + 10000 : U32), n) - lo : U32)), lo, 1.0, a)
    case False{}:
      maxa.fork(b0, (b0 + U32.shr((b1 - b0 : U32)) : U32), b1, n, Array.fork(F32, a))

@unsafe
def maxa.fork(+b0: U32, +mid: U32, +b1: U32, +n: U32, f: Array<F32> & Array<F32>) -> Array<F32> & F32:
  (a0, a1) = f
  x y = maxa(b0, mid, n, a0) maxa(mid, b1, n, a1)
  mx.add(x, y)

# transfer x
def transfer(+mx: F32, +sc: F32, +x: F32) -> F32:
  +v = (F32.log((1.0 + (2.0 * F32.abs((x / mx : F32)) : F32) : F32)) / sc : F32)
  fpick((x < 0.0 : F32), F32.neg(v), v)

@unsafe
def tr.leaf(+k: Nat, +i: U32, +mx: F32, +sc: F32, a: Array<F32>) -> Array<F32>:
  match k:
    case 0n:
      a
    case 1n+p:
      tr.leaf.put(p, i, mx, sc, Array.get(F32, a, i))

@unsafe
def tr.leaf.put(+k: Nat, +i: U32, +mx: F32, +sc: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +x) = r
  tr.leaf(k, (i + 1 : U32), mx, sc, Array.set(F32, a, i, transfer(mx, sc, x)))

# Seq.map transfer (grain 5000), in place: each slot is read before it is
# written, by its own lane
@unsafe
def trs(+lo: U32, +k: U32, +mx: F32, +sc: F32, a: Array<F32>) -> Array<F32>:
  trs.at(U32.is_le(k, 5000), lo, k, mx, sc, a)

@unsafe
def trs.at(small: Bool, +lo: U32, +k: U32, +mx: F32, +sc: F32, a: Array<F32>) -> Array<F32>:
  match small:
    case True{}:
      tr.leaf(U32.to_nat(k), lo, mx, sc, a)
    case False{}:
      trs.fork(lo, U32.shr(k), k, mx, sc, Array.fork(F32, a))

@unsafe
def trs.fork(+lo: U32, +hf: U32, +k: U32, +mx: F32, +sc: F32, f: Array<F32> & Array<F32>) -> Array<F32>:
  (a0, a1) = f
  x y = trs(lo, hf, mx, sc, a0) trs((lo + hf : U32), (k - hf : U32), mx, sc, a1)
  Array.join(F32, x, y)

@unsafe
def compress.m(+n: U32, r: Array<F32> & F32) -> Array<F32>:
  (a, +m) = r
  trs(0, n, (1.05 * m : F32), F32.log((1.0 + 2.0 : F32)), a)

# NewWaveIO.compress 2.0 {sr, data}
@unsafe
def compress(+n: U32, a: Array<F32>) -> Array<F32>:
  compress.m(n, maxa(0, cdiv(n, 10000), n, a))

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

# Signal.reverb
# -------------

def out(+n: U32, a: Array<F32>) -> String:
  "use -output file.wav to hear results\nwav " ++ U32.show((44 + 2 * n : U32)) ++ " bytes\ncheck " ++ U32.show(wav(44100, n, a))

@unsafe
def rv.wet(+n: U32, r: A3) -> String:
  A3{d, f, w} = r
  out((n + 1500 : U32), compress((n + 1500 : U32), w))

@unsafe
def rv.fused(+n: U32, d: Array<F32>, r: C4) -> String:
  C4{c1, c2, c3, c4, f} = r
  rv.wet(n, wets(0, (n + 1500 : U32), n, A3{d, all_pass(191, 0.6, n, all_pass(167, 0.6, n, f)), Array.new(F32, depth((n + 1500 : U32)), 0.0)}))

@unsafe
def rv.combs(+n: U32, l: A2 & A2, r: A2 & A2) -> String:
  (A2{d1, c1}, A2{d2, c2}) = l
  (A2{d3, c3}, A2{d4, c4}) = r
  rv.fused(n, Array.join(F32, Array.join(F32, d1, d2), Array.join(F32, d3, d4)), combs(0, n, C4{c1, c2, c3, c4, Array.new(F32, depth(n), 0.0)}))

@unsafe
def par2(+da: U32, +db: U32, +n: U32, f: Array<F32> & Array<F32>) -> A2 & A2:
  (a, b) = f
  x y = delay(da, 0.7, n, a) delay(db, 0.7, n, b)
  (x, y)

@unsafe
def rv.par(+n: U32, f: Array<F32> & Array<F32>) -> String:
  (a, b) = f
  l r = par2(1931, 2213, n, Array.fork(F32, a)) par2(1747, 1559, n, Array.fork(F32, b))
  rv.combs(n, l, r)

# reverb {sr = 44100, data = dry}: par4 of the four combs, then the rest
@unsafe
def reverb(+n: U32, d: Array<F32>) -> String:
  rv.par(n, Array.fork(F32, d))

@unsafe
def run(+s: U32) -> String:
  +n = (32215071 * s : U32)
  reverb(n, dry(0, n, Array.new(F32, depth(n), 0.0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(List.length(&1, String, args))))
