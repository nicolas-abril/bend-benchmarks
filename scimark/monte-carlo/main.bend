# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of NIST SciMark 2.0, ANSI C version (scimark2_1c.zip from
# math.nist.gov/scimark2): MonteCarlo.c and Random.c; deviations in
# scimark/README.md.
# Licence: MIT; the program it ports is in the public domain
# (LICENSES/scimark-public-domain).
#
# monte-carlo: SciMark's Monte Carlo kernel, pi estimated as 4 times the
# fraction of random points (x, y) in the unit square with x^2 + y^2 <= 1,
# both coordinates drawn from SciMark's generator seeded with 113 (the
# kernel's own seed). 500,000,000 samples times the number of command-line
# words (1 with no arguments; SciMark doubles the count until 2 s have
# passed). Prints the sample count, the estimate with six decimals (rounded
# half up from its F32 value) and the estimate's F32 bits. Values are F32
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

# MonteCarlo.c
# ------------

def mc.y(+x: F32, +u: U32, p: Rng & F32) -> Rng & U32:
  (r, +y) = p
  (r, (u + Bool.to_u32((x * x + y * y <= 1.0 : F32)) : U32))

def mc.x(+u: U32, p: Rng & F32) -> Rng & U32:
  (r, +x) = p
  mc.y(x, u, next(r))

# c samples: x and y drawn in that order; under_curve counts x*x + y*y <= 1
def mc(c: Nat, s: Rng & U32) -> Rng & U32:
  match c:
    case 0n:
      s
    case 1n+k:
      (r, +u) = s
      mc(k, mc.x(u, next(r)))

# ((float) under_curve / Num_samples) * 4.0
def estimate(+n: U32, s: Rng & U32) -> F32:
  (r, +u) = s
  (U32.to_f32(u) / U32.to_f32(n) * 4.0 : F32)

# MonteCarlo_integrate(n)
def integrate(+n: U32) -> F32:
  estimate(n, mc(U32.to_nat(n), (Rng.new(113), 0)))

# Output
# ------

# x >= 0 with k decimals, rounded half up from its F32 value
def digits(n: Nat, +x: U32, acc: String) -> String:
  match n:
    case 0n:
      acc
    case 1n+p:
      digits(p, U32.div(x, 10), SCon{Chr{U32.add(48, U32.mod(x, 10))}, acc})

def show.fixed(+k: Nat, +x: F32) -> String:
  +m = U32.pow(10, k)
  +t = F32.to_u32(F32.floor(F32.add(F32.mul(x, U32.to_f32(m)), 0.5)))
  U32.show(U32.div(t, m)) ++ "." ++ digits(k, U32.mod(t, m), "")

def report(+n: U32, +pi: F32) -> String:
  "samples " ++ U32.show(n) ++ "\npi " ++ show.fixed(6n, pi) ++ "\nbits " ++ U32.show(F32.bits(pi))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : U32 = U32.from_nat(Nat.mul(500000000n, List.length(&1, String, args)))
    IO.print(report(n, integrate(n)))
