# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of NIST SciMark 2.0, ANSI C version (scimark2_1c.zip from
# math.nist.gov/scimark2): SparseCompRow.c, Random.c, and the set-up of
# kernel_measureSparseMatMult in kernel.c; deviations in scimark/README.md.
# Licence: MIT; the program it ports is in the public domain
# (LICENSES/scimark-public-domain).
#
# sparse-matmult: SciMark's sparse matrix-vector multiply at its default
# size, y = A x with A a 1000 x 1000 matrix of 5000 nonzeros in compressed
# row form (row r holds 5 values, in columns 0, s, 2s, 3s, 4s with
# s = max(r / 5, 1)). x and then the values of A are drawn from SciMark's
# generator seeded with 101010, after the 12048 draws scimark2 makes for the
# FFT and SOR first. The product is computed 600,000 times times the number of
# command-line words (1 with no arguments; SciMark doubles the count until
# 2 s have passed), each time overwriting y. Prints y <count> <hash>, the hash
# being h = h * 31 + bits over the 1000 values in order. Values are F32
# (SciMark: double; the expected output is SciMark's C with every double a
# float, scimark/reference/float).

import Base

# Random.c
# --------

# SciMark's generator (Random.c, with MDIG = 32): 17 seeds m, and the two
# indices i and j, counted down mod 17
type Rng is Type:
  Rng{m: Array<U32>, i: U32, j: U32}

# m1 = 2^31 - 1
def M1() -> U32:
  2147483647

# dm1 = 1.0 / (float) m1
def DM1() -> F32:
  (1.0 / U32.to_f32(M1()) : F32)

# initialize: m[it] = j0 + m2 * j1 for each of the 17 seeds
def seed.go(c: Nat, +it: U32, +k0: U32, +k1: U32, +j0: U32, +j1: U32,
            m: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      m
    case 1n+r:
      +js = (j0 * k0 : U32)
      +n1 = ((js / 65536 + j0 * k1 + j1 * k0) % 32768 : U32)
      +n0 = (js % 65536 : U32)
      seed.go(r, (it + 1 : U32), k0, k1, n0, n1,
        Array.set(U32, m, it, (n0 + 65536 * n1 : U32)))

# new_Random_seed for a seed in 0 .. m1: jseed = seed, made odd by
# subtracting 1; i = 4, j = 16
def Rng.new(+seed: U32) -> Rng:
  +js = (seed - Bool.pick(U32, U32.is_zero((seed % 2 : U32)), 1, 0) : U32)
  Rng{seed.go(17n, 0, (9069 % 65536 : U32), (9069 / 65536 : U32),
    (js % 65536 : U32), (js / 65536 : U32), Array.new(U32, 5n, 0)), 4, 16}

# x - 1 mod 17
def dec17(+x: U32) -> U32:
  Bool.pick(U32, U32.is_zero(x), 16, (x - 1 : U32))

def next.j(+i: U32, +j: U32, +mi: U32, r: Array<U32> & U32) -> Rng & F32:
  (m, +mj) = r
  +k = Bool.pick(U32, (mi < mj : U32), (mi - mj + M1() : U32), (mi - mj : U32))
  (Rng{Array.set(U32, m, j, k), dec17(i), dec17(j)}, (DM1() * U32.to_f32(k) : F32))

def next.i(+i: U32, +j: U32, r: Array<U32> & U32) -> Rng & F32:
  (m, +mi) = r
  next.j(i, j, mi, Array.get(U32, m, j))

# Random_nextDouble: k = m[i] - m[j] (plus m1 if negative), m[j] = k,
# i and j step down; returns dm1 * k
def next(r: Rng) -> Rng & F32:
  Rng{m, +i, +j} = r
  next.i(i, j, Array.get(U32, m, i))

def fill.put(+at: U32, a: Array<F32>, p: Rng & F32) -> Array<F32> & Rng:
  (r, +x) = p
  (Array.set(F32, a, at, x), r)

# RandomVector: a[at ..] = the next c draws
def fill(c: Nat, +at: U32, s: Array<F32> & Rng) -> Array<F32> & Rng:
  match c:
    case 0n:
      s
    case 1n+k:
      (a, r) = s
      fill(k, (at + 1 : U32), fill.put(at, a, next(r)))

def skip.one(p: Rng & F32) -> Rng:
  (r, x) = p
  r

# c draws, thrown away
def skip(c: Nat, r: Rng) -> Rng:
  match c:
    case 0n:
      r
    case 1n+k:
      skip(k, skip.one(next(r)))

# Set-up (kernel.c)
# -----------------

# for i < nr: col[rowr + i] = i * step
def cols(c: Nat, +at: U32, +v: U32, +step: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+k:
      cols(k, (at + 1 : U32), (v + step : U32), step, Array.set(U32, a, at, v))

type Pat is Type:
  Pat{row: Array<U32>, col: Array<U32>}

# for each row r: row[r+1] = rowr + nr; step = r / nr, at least 1; the
# columns of row r. rowr = row[r] is carried in a local.
def pattern(c: Nat, +r: U32, +rowr: U32, +nr: U32, p: Pat) -> Pat:
  match c:
    case 0n:
      p
    case 1n+k:
      Pat{row, col} = p
      +step = U32.max((r / nr : U32), 1)
      pattern(k, (r + 1 : U32), (rowr + nr : U32), nr,
        Pat{Array.set(U32, row, (r + 1 : U32), (rowr + nr : U32)),
          cols(U32.to_nat(nr), rowr, 0, step, col)})

# SparseCompRow.c
# ---------------

# The arrays of the product, and the running sum of a row
type Sp is Type:
  Sp{x: Array<F32>, val: Array<F32>, col: Array<U32>, row: Array<U32>, y: Array<F32>, s: F32}

def mac.v(x: Array<F32>, col: Array<U32>, row: Array<U32>, y: Array<F32>,
          +s: F32, +xv: F32, r: Array<F32> & F32) -> Sp:
  (val, +v) = r
  Sp{x, val, col, row, y, (s + xv * v : F32)}

def mac.x(+i: U32, val: Array<F32>, col: Array<U32>, row: Array<U32>,
          y: Array<F32>, +s: F32, r: Array<F32> & F32) -> Sp:
  (x, +xv) = r
  mac.v(x, col, row, y, s, xv, Array.get(F32, val, i))

def mac.c(+i: U32, x: Array<F32>, val: Array<F32>, row: Array<U32>,
          y: Array<F32>, +s: F32, r: Array<U32> & U32) -> Sp:
  (col, +ci) = r
  mac.x(i, val, col, row, y, s, Array.get(F32, x, ci))

# sum += x[col[i]] * val[i]
def mac(+i: U32, p: Sp) -> Sp:
  Sp{x, val, col, row, y, +s} = p
  mac.c(i, x, val, row, y, s, Array.get(U32, col, i))

# for i in rowR .. rowRp1 - 1
def dot(c: Nat, +i: U32, p: Sp) -> Sp:
  match c:
    case 0n:
      p
    case 1n+k:
      dot(k, (i + 1 : U32), mac(i, p))

# y[r] = sum
def put(+r: U32, p: Sp) -> Sp:
  Sp{x, val, col, row, y, +s} = p
  Sp{x, val, col, row, Array.set(F32, y, r, s), 0.0}

def row.b(+r: U32, +lo: U32, x: Array<F32>, val: Array<F32>, col: Array<U32>,
          y: Array<F32>, q: Array<U32> & U32) -> Sp:
  (row, +hi) = q
  put(r, dot(U32.to_nat((hi - lo : U32)), lo, Sp{x, val, col, row, y, 0.0}))

def row.a(+r: U32, x: Array<F32>, val: Array<F32>, col: Array<U32>,
          y: Array<F32>, q: Array<U32> & U32) -> Sp:
  (row, +lo) = q
  row.b(r, lo, x, val, col, y, Array.get(U32, row, (r + 1 : U32)))

# row r: sum = 0; rowR = row[r]; rowRp1 = row[r+1]; the dot product; y[r] = sum
def one(+r: U32, p: Sp) -> Sp:
  Sp{x, val, col, row, y, s} = p
  row.a(r, x, val, col, y, Array.get(U32, row, r))

def rows(c: Nat, +r: U32, p: Sp) -> Sp:
  match c:
    case 0n:
      p
    case 1n+k:
      rows(k, (r + 1 : U32), one(r, p))

# SparseCompRow_matmult(M, ...): reps times, the M rows
def matmult(reps: Nat, +m: Nat, p: Sp) -> Sp:
  match reps:
    case 0n:
      p
    case 1n+k:
      matmult(k, m, rows(m, 0, p))

# Output
# ------

def hash.go(+c: Nat, +at: U32, +h: U32, r: Array<F32> & F32) -> U32:
  match c:
    case 0n:
      (a, +x) = r
      (h * 31 + F32.bits(x) : U32)
    case 1n+k:
      (a, +x) = r
      hash.go(k, (at + 1 : U32), (h * 31 + F32.bits(x) : U32), Array.get(F32, a, (at + 1 : U32)))

# h = h * 31 + bits over the first m > 0 values, in order
def hash(+m: U32, a: Array<F32>) -> U32:
  hash.go(U32.to_nat((m - 1 : U32)), 0, 0, Array.get(F32, a, 0))

def result(p: Sp) -> String:
  Sp{x, val, col, row, y, s} = p
  "y 1000 " ++ U32.show(hash(1000, y))

def run.p(reps: Nat, x: Array<F32>, val: Array<F32>, p: Pat) -> String:
  Pat{row, col} = p
  result(matmult(reps, 1000n, Sp{x, val, col, row, Array.new(F32, 10n, 0.0), 0.0}))

# N = 1000, nz = 5000: nr = nz / N = 5 per row, anz = nr * N = 5000 values
def run.v(reps: Nat, x: Array<F32>, s: Array<F32> & Rng) -> String:
  (val, r) = s
  run.p(reps, x, val,
    pattern(1000n, 0, 0, 5, Pat{Array.set(U32, Array.new(U32, 10n, 0), 0, 0), Array.new(U32, 13n, 0)}))

def run.x(reps: Nat, s: Array<F32> & Rng) -> String:
  (x, r) = s
  run.v(reps, x, fill(5000n, 0, (Array.new(F32, 13n, 0.0), r)))

def run(reps: Nat) -> String:
  run.x(reps, fill(1000n, 0, (Array.new(F32, 10n, 0.0), skip(12048n, Rng.new(101010)))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(600000n, List.length(&1, String, args))))
