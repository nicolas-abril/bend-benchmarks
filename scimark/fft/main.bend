# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of NIST SciMark 2.0, ANSI C version (scimark2_1c.zip from
# math.nist.gov/scimark2): FFT.c, Random.c, and the set-up of
# kernel_measureFFT in kernel.c; deviations in scimark/README.md.
# Licence: MIT; the program it ports is in the public domain
# (LICENSES/scimark-public-domain).
#
# fft: SciMark's FFT kernel at its default size, N = 1024 complex numbers
# (2048 F32, real and imaginary interleaved), drawn from SciMark's generator
# seeded with 101010. A cycle is a forward transform and an inverse one
# (radix-2, decimation in time: Goldrader's bit reversal, then log2 N rounds
# of butterflies with the twiddle factor advanced by a trigonometric
# recurrence; the inverse divides by N). 80,000 cycles times the number of
# command-line words (1 with no arguments; SciMark doubles its count until
# 2 s have passed). Prints x <count> <hash>, the hash being h = h * 31 + bits
# over the 2048 values in order. Values are F32 (SciMark: double; the
# expected output is SciMark's C with every double a float,
# scimark/reference/float).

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

# FFT.c
# -----

def PI() -> F32:
  3.1415926535897932

def sw.put(+i: U32, r: Array<F32> & F32) -> Array<F32>:
  (a, +x) = r
  Array.set(F32, a, i, x)

def sw.mid(+i: U32, +j: U32, r: Array<F32> & F32) -> Array<F32>:
  (a, +x) = r
  sw.put(i, Array.swap(F32, a, j, x))

# exchange a[i] and a[j]
def sw(+i: U32, +j: U32, a: Array<F32>) -> Array<F32>:
  sw.mid(i, j, Array.get(F32, a, i))

# if (i < j): exchange the complex numbers at ii = 2i and jj = 2j
def br.swap(+ii: U32, +jj: U32, lt: Bool, a: Array<F32>) -> Array<F32>:
  match lt:
    case False{}:
      a
    case True{}:
      sw((ii + 1 : U32), (jj + 1 : U32), sw(ii, jj, a))

# while (k <= j) { j -= k; k >>= 1; } j += k; c bounds the rounds (log2 n
# suffice: k reaches 1 first)
def br.next(c: Nat, le: Bool, +k: U32, +j: U32) -> U32:
  match c le:
    case 0n _:
      (j + k : U32)
    case 1n+r False{}:
      (j + k : U32)
    case 1n+r True{}:
      +k2 = U32.shr(k)
      +j2 = (j - k : U32)
      br.next(r, (k2 <= j2 : U32), k2, j2)

# FFT_bitreverse, for i < nm1 = n - 1 (c steps from i); h = n >> 1
def br(c: Nat, +i: U32, +j: U32, +h: U32, +lg: Nat, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      br(r, (i + 1 : U32), br.next(lg, (h <= j : U32), h, j), h, lg,
        br.swap(U32.shl(i), U32.shl(j), (i < j : U32), a))

# A butterfly on the pair at i and j, with wd = z1 (the C's a = 0 loop) or
# wd = w * z1
def fly.fin(+i: U32, +j: U32, +wr: F32, +wi: F32, +xr: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +xi) = r
  Array.set(F32, Array.set(F32, Array.set(F32, Array.set(F32, a,
    j, (xr - wr : F32)), (j + 1 : U32), (xi - wi : F32)),
    i, (xr + wr : F32)), (i + 1 : U32), (xi + wi : F32))

def fly.x(+i: U32, +j: U32, +wr: F32, +wi: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +xr) = r
  fly.fin(i, j, wr, wi, xr, Array.get(F32, a, (i + 1 : U32)))

# a = 0: wd = data[j]
def fly0.z(+i: U32, +j: U32, +zr: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +zi) = r
  fly.x(i, j, zr, zi, Array.get(F32, a, i))

def fly0.r(+i: U32, +j: U32, r: Array<F32> & F32) -> Array<F32>:
  (a, +zr) = r
  fly0.z(i, j, zr, Array.get(F32, a, (j + 1 : U32)))

def fly0(+i: U32, +j: U32, a: Array<F32>) -> Array<F32>:
  fly0.r(i, j, Array.get(F32, a, j))

# a > 0: wd = w * data[j]
def fly.z(+i: U32, +j: U32, +wr: F32, +wi: F32, +zr: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +zi) = r
  fly.x(i, j, (wr * zr - wi * zi : F32), (wr * zi + wi * zr : F32), Array.get(F32, a, i))

def fly.r(+i: U32, +j: U32, +wr: F32, +wi: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +zr) = r
  fly.z(i, j, wr, wi, zr, Array.get(F32, a, (j + 1 : U32)))

def fly(+i: U32, +j: U32, +wr: F32, +wi: F32, a: Array<F32>) -> Array<F32>:
  fly.r(i, j, wr, wi, Array.get(F32, a, j))

# for (b = 0; b < n; b += 2 * dual): i = 2 b, j = 2 (b + dual); c = n / (2 dual)
def grp0(c: Nat, +b: U32, +dual: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      grp0(r, (b + 2 * dual : U32), dual,
        fly0(U32.shl(b), U32.shl((b + dual : U32)), a))

# the same with w: i = 2 (b + k), j = 2 (b + k + dual)
def grp(c: Nat, +b: U32, +k: U32, +dual: U32, +wr: F32, +wi: F32,
        a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      grp(r, (b + 2 * dual : U32), k, dual, wr, wi,
        fly(U32.shl((b + k : U32)), U32.shl((b + k + dual : U32)), wr, wi, a))

# for k = 1 .. dual - 1: w = exp(i theta) w by the recurrence, then the
# butterflies of k
def rot(c: Nat, +k: U32, +wr: F32, +wi: F32, +s: F32, +s2: F32, +dual: U32,
        +g: Nat, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      +tr = (wr - s * wi - s2 * wr : F32)
      +ti = (wi + s * wr - s2 * wi : F32)
      rot(r, (k + 1 : U32), tr, ti, s, s2, dual, g,
        grp(g, 0, k, dual, tr, ti, a))

# the log2 n rounds, dual = 1, 2, 4, ...
def rounds(c: Nat, +dual: U32, +n: U32, +dir: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      +theta = (2.0 * dir * PI() / (2.0 * U32.to_f32(dual)) : F32)
      +s = F32.sin(theta)
      +t = F32.sin((theta / 2.0 : F32))
      +s2 = (2.0 * t * t : F32)
      +g = U32.to_nat((n / (2 * dual) : U32))
      rounds(r, (dual * 2 : U32), n, dir,
        rot(U32.to_nat((dual - 1 : U32)), 1, 1.0, 0.0, s, s2, dual, g,
          grp0(g, 0, dual, a)))

# FFT_transform_internal for N = 2048 (n = 1024 complex numbers)
def transform(+dir: F32, a: Array<F32>) -> Array<F32>:
  rounds(10n, 1, 1024, dir, br(1023n, 0, 0, 512, 10n, a))

def scale.put(+at: U32, +norm: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +x) = r
  Array.set(F32, a, at, (x * norm : F32))

# data[i] *= norm for the 2048 values
def scale(c: Nat, +at: U32, +norm: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      scale(r, (at + 1 : U32), norm, scale.put(at, norm, Array.get(F32, a, at)))

# FFT_inverse: the transform with direction +1, then 1 / n times
def inverse(a: Array<F32>) -> Array<F32>:
  scale(2048n, 0, (1.0 / U32.to_f32(1024) : F32), transform(1.0, a))

# kernel_measureFFT's loop, for a fixed count
def cycles(c: Nat, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      cycles(r, inverse(transform(F32.neg(1.0), a)))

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

def run.go(c: Nat, s: Array<F32> & Rng) -> String:
  (x, r) = s
  "x 2048 " ++ U32.show(hash(2048, cycles(c, x)))

def run(c: Nat) -> String:
  run.go(c, fill(2048n, 0, (Array.new(F32, 11n, 0.0), Rng.new(101010))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(80000n, List.length(&1, String, args))))
