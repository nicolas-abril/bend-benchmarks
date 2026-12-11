# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of NIST SciMark 2.0, ANSI C version (scimark2_1c.zip from
# math.nist.gov/scimark2): SOR.c, Random.c, and the set-up of
# kernel_measureSOR in kernel.c; deviations in scimark/README.md.
# Licence: MIT; the program it ports is in the public domain
# (LICENSES/scimark-public-domain).
#
# sor: SciMark's successive over-relaxation kernel at its default size, a
# 100 x 100 grid G of SciMark's random numbers (the generator seeded with
# 101010, after the 2048 draws scimark2 makes for the FFT first), with
# omega = 1.25. A sweep updates every inner cell in place, rows then columns:
# G[i][j] = omega / 4 * (G[i-1][j] + G[i+1][j] + G[i][j-1] + G[i][j+1])
# + (1 - omega) * G[i][j], the cells above and to the left already swept.
# 64,000 sweeps times the number of command-line words (1 with no arguments;
# SciMark doubles its count until 2 s have passed). Prints G <count> <hash>,
# the hash being h = h * 31 + bits over the 10000 values in row order. Values
# are F32 (SciMark: double; the expected output is SciMark's C with every
# double a float, scimark/reference/float).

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

# SOR.c
# -----

# The cells above, below and to the right of p, with the array they were read
# from.
type Nb is Type:
  Nb{a: Array<F32>, u: F32, d: F32, r: F32}

def nb.r(+u: F32, +d: F32, r: Array<F32> & F32) -> Nb:
  (a, +x) = r
  Nb{a, u, d, x}

def nb.d(+u: F32, +p: U32, r: Array<F32> & F32) -> Nb:
  (a, +d) = r
  nb.r(u, d, Array.get(F32, a, (p + 1 : U32)))

def nb.u(+p: U32, +n: U32, r: Array<F32> & F32) -> Nb:
  (a, +u) = r
  nb.d(u, p, Array.get(F32, a, (p + n : U32)))

def nb(+p: U32, +n: U32, a: Array<F32>) -> Nb:
  nb.u(p, n, Array.get(F32, a, (p - n : U32)))

# omega_over_four * (Gim1[j] + Gip1[j] + Gi[j-1] + Gi[j+1]) + one_minus_omega * Gi[j]
def cell(+oof: F32, +omo: F32, +l: F32, +x: F32, +u: F32, +d: F32, +r: F32) -> F32:
  (oof * (u + d + l + r) + omo * x : F32)

# c + 1 cells of a row from at: l = G[i][j-1], already swept, x = G[i][j],
# w the cells around it; G[i][j+1] is the next cell's x
def row(+c: Nat, +at: U32, +n: U32, +oof: F32, +omo: F32, +l: F32, +x: F32,
        w: Nb) -> Array<F32>:
  match c:
    case 0n:
      Nb{a, +u, +d, +r} = w
      Array.set(F32, a, at, cell(oof, omo, l, x, u, d, r))
    case 1n+k:
      Nb{a, +u, +d, +r} = w
      +v = cell(oof, omo, l, x, u, d, r)
      row(k, (at + 1 : U32), n, oof, omo, v, r,
        nb((at + 1 : U32), n, Array.set(F32, a, at, v)))

def row.x(+at: U32, +n: U32, +oof: F32, +omo: F32, +l: F32,
          r: Array<F32> & F32) -> Array<F32>:
  (a, +x) = r
  row(U32.to_nat((n - 3 : U32)), at, n, oof, omo, l, x, nb(at, n, a))

def row.l(+at: U32, +n: U32, +oof: F32, +omo: F32, r: Array<F32> & F32) ->
  Array<F32>:
  (a, +l) = r
  row.x(at, n, oof, omo, l, Array.get(F32, a, at))

# rows i to i + c - 1, cells 1 to n - 2 of each
def rows(+c: Nat, +i: U32, +n: U32, +oof: F32, +omo: F32, a: Array<F32>) ->
  Array<F32>:
  match c:
    case 0n:
      a
    case 1n+k:
      rows(k, (i + 1 : U32), n, oof, omo,
        row.l((i * n + 1 : U32), n, oof, omo, Array.get(F32, a, (i * n : U32))))

def sweeps(+t: Nat, +n: U32, +oof: F32, +omo: F32, a: Array<F32>) -> Array<F32>:
  match t:
    case 0n:
      a
    case 1n+k:
      sweeps(k, n, oof, omo, rows(U32.to_nat((n - 2 : U32)), 1, n, oof, omo, a))

# SOR_execute(n, n, omega, G, t)
def execute(+t: Nat, +n: U32, +omega: F32, a: Array<F32>) -> Array<F32>:
  +oof = (omega * 0.25 : F32)
  +omo = (1.0 - omega : F32)
  sweeps(t, n, oof, omo, a)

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

def run.go(t: Nat, s: Array<F32> & Rng) -> String:
  (g, r) = s
  "G 10000 " ++ U32.show(hash(10000, execute(t, 100, 1.25, g)))

# RandomMatrix(100, 100): the rows one after the other, stride 100
def run(t: Nat) -> String:
  run.go(t, fill(10000n, 0, (Array.new(F32, 14n, 0.0), skip(2048n, Rng.new(101010)))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(64000n, List.length(&1, String, args))))
