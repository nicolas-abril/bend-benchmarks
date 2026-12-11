# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of NIST SciMark 2.0, ANSI C version (scimark2_1c.zip from
# math.nist.gov/scimark2): LU.c, Random.c, and the set-up of
# kernel_measureLU in kernel.c; deviations in scimark/README.md.
# Licence: MIT; the program it ports is in the public domain
# (LICENSES/scimark-public-domain).
#
# lu: SciMark's dense LU factorisation with partial pivoting at its default
# size, a 100 x 100 matrix A of SciMark's random numbers (the generator seeded
# with 101010, after the 18048 draws scimark2 makes for the FFT, SOR and
# sparse kernels first). A cycle copies A into lu and factors lu in place
# (LU_factor: for each column j, the largest |lu[i][j]| for i >= j is the
# pivot; its row is swapped with row j, the column below the diagonal is
# multiplied by 1 / lu[j][j], and the trailing submatrix gets the rank-1
# update lu[ii][jj] -= lu[ii][j] * lu[j][jj]). 8000 cycles times the number of
# command-line words (1 with no arguments; SciMark doubles the count until
# 2 s have passed). Prints lu <count> <hash> over the factored matrix's rows
# in order and pivot <count> <hash> over the pivot indices, the hash being
# h = h * 31 + bits (a float's IEEE bits, an index's value). Values are F32
# (SciMark: double; the expected output is SciMark's C with every double a
# float, scimark/reference/float).
#
# The rows are swapped as LU.c swaps them, by exchanging two entries of a row
# table: p[i] is the row of the flat array (stride 100) that holds row i.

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

# LU.c
# ----

type LU2 is Type:
  LU2{a: Array<F32>, p: Array<U32>}

# The matrix being factored (flat, stride n), its row table, the pivot
# indices, and whether to go on (LU_factor returns 1 at a zero pivot)
type St is Type:
  St{a: Array<F32>, p: Array<U32>, piv: Array<U32>, ok: Bool}

# The pivot search's state: the best row jp so far and t = |A[jp][j]|
type Srch is Type:
  Srch{a: Array<F32>, p: Array<U32>, jp: U32, t: F32}

def srch.v(+i: U32, +jp: U32, +t: F32, p: Array<U32>, r: Array<F32> & F32) -> Srch:
  (a, +v) = r
  +ab = F32.abs(v)
  +gt = (ab > t : F32)
  Srch{a, p, Bool.pick(U32, gt, i, jp), Bool.pick(F32, gt, ab, t)}

def srch.p(+i: U32, +j: U32, +n: U32, +jp: U32, +t: F32, a: Array<F32>,
           r: Array<U32> & U32) -> Srch:
  (p, +pi) = r
  srch.v(i, jp, t, p, Array.get(F32, a, (pi * n + j : U32)))

# for i = j+1 .. M-1: ab = |A[i][j]|; if (ab > t) { jp = i; t = ab; }
def srch(c: Nat, +i: U32, +j: U32, +n: U32, s: Srch) -> Srch:
  match c:
    case 0n:
      s
    case 1n+k:
      Srch{a, p, +jp, +t} = s
      srch(k, (i + 1 : U32), j, n, srch.p(i, j, n, jp, t, a, Array.get(U32, p, i)))

def srch0.v(+j: U32, p: Array<U32>, r: Array<F32> & F32) -> Srch:
  (a, +v) = r
  Srch{a, p, j, F32.abs(v)}

# jp = j; t = |A[j][j]|
def srch0(+j: U32, +n: U32, a: Array<F32>, r: Array<U32> & U32) -> Srch:
  (p, +pj) = r
  srch0.v(j, p, Array.get(F32, a, (pj * n + j : U32)))

def scale.v(+at: U32, +recp: F32, p: Array<U32>, r: Array<F32> & F32) -> LU2:
  (a, +v) = r
  LU2{Array.set(F32, a, at, (v * recp : F32)), p}

def scale.p(+j: U32, +n: U32, +recp: F32, a: Array<F32>, r: Array<U32> & U32) -> LU2:
  (p, +pk) = r
  +at = (pk * n + j : U32)
  scale.v(at, recp, p, Array.get(F32, a, at))

# A[k][j] *= recp for k = k .. k + c - 1
def scale(c: Nat, +k: U32, +j: U32, +n: U32, +recp: F32, s: LU2) -> LU2:
  match c:
    case 0n:
      s
    case 1n+r:
      LU2{a, p} = s
      scale(r, (k + 1 : U32), j, n, recp, scale.p(j, n, recp, a, Array.get(U32, p, k)))

def upd.x(+at: U32, +m: F32, +y: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +x) = r
  Array.set(F32, a, at, (x - m * y : F32))

def upd.y(+at: U32, +m: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +y) = r
  upd.x(at, m, y, Array.get(F32, a, at))

# Aii[jj] -= AiiJ * Aj[jj] for c values of jj; bi and bj index Aii[jj] and
# Aj[jj] in the flat array
def upd(c: Nat, +bi: U32, +bj: U32, +m: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+k:
      upd(k, (bi + 1 : U32), (bj + 1 : U32), m, upd.y(bi, m, Array.get(F32, a, bj)))

def urow.m(c: Nat, +bi: U32, +bj: U32, p: Array<U32>, r: Array<F32> & F32) -> LU2:
  (a, +m) = r
  LU2{upd(c, bi, bj, m, a), p}

def urow.p(+j: U32, +n: U32, +bj: U32, a: Array<F32>, r: Array<U32> & U32) -> LU2:
  (p, +pi) = r
  +bi = (pi * n : U32)
  urow.m(U32.to_nat((n - j - 1 : U32)), (bi + j + 1 : U32), (bj + j + 1 : U32), p,
    Array.get(F32, a, (bi + j : U32)))

# the rank-1 update, rows ii = ii .. ii + c - 1: AiiJ = A[ii][j], then the
# row's columns j+1 .. N-1; bj = the start of row j in the flat array
def urows(c: Nat, +ii: U32, +j: U32, +n: U32, +bj: U32, s: LU2) -> LU2:
  match c:
    case 0n:
      s
    case 1n+k:
      LU2{a, p} = s
      urows(k, (ii + 1 : U32), j, n, bj, urow.p(j, n, bj, a, Array.get(U32, p, ii)))

def elim.fin(piv: Array<U32>, s: LU2) -> St:
  LU2{a, p} = s
  St{a, p, piv, True{}}

# recp = 1.0 / A[j][j]; the column below j times recp; the rank-1 update
def elim.d(+j: U32, +n: U32, +bj: U32, piv: Array<U32>, p: Array<U32>,
           r: Array<F32> & F32) -> St:
  (a, +d) = r
  +c = U32.to_nat((n - j - 1 : U32))
  elim.fin(piv, urows(c, (j + 1 : U32), j, n, bj,
    scale(c, (j + 1 : U32), j, n, (1.0 / d : F32), LU2{a, p})))

def elim(+j: U32, +n: U32, a: Array<F32>, piv: Array<U32>, r: Array<U32> & U32) -> St:
  (p, +pj) = r
  +bj = (pj * n : U32)
  elim.d(j, n, bj, piv, p, Array.get(F32, a, (bj + j : U32)))

def swap.b(+j: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (p, +pjp) = r
  (Array.set(U32, p, j, pjp), pjp)

def swap.a(+j: U32, +jp: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (p, +pj) = r
  swap.b(j, Array.swap(U32, p, jp, pj))

# swap rows j and jp: exchange their entries of the row table (the C's if
# (jp != j) is left out: exchanging an entry with itself changes nothing);
# returns the table and its new entry j
def swap(+j: U32, +jp: U32, p: Array<U32>) -> Array<U32> & U32:
  swap.a(j, jp, Array.get(U32, p, j))

# if (A[jp][j] == 0) return 1: A[jp][j] is zero exactly when t = |A[jp][j]| is
def step.z(z: Bool, +j: U32, +jp: U32, +n: U32, a: Array<F32>, p: Array<U32>,
           piv: Array<U32>) -> St:
  match z:
    case True{}:
      St{a, p, piv, False{}}
    case False{}:
      elim(j, n, a, piv, swap(j, jp, p))

# pivot[j] = jp
def step.s(+j: U32, +n: U32, piv: Array<U32>, s: Srch) -> St:
  Srch{a, p, +jp, +t} = s
  step.z(F32.is_eq(t, 0.0), j, jp, n, a, p, Array.set(U32, piv, j, jp))

# column j of LU_factor
def step(+j: U32, +n: U32, a: Array<F32>, p: Array<U32>, piv: Array<U32>) -> St:
  step.s(j, n, piv, srch(U32.to_nat((n - j - 1 : U32)), (j + 1 : U32), j, n,
    srch0(j, n, a, Array.get(U32, p, j))))

# LU_factor(n, n, A, pivot): columns j = j .. j + c - 1, until a zero pivot
def factor(c: Nat, +j: U32, +n: U32, s: St) -> St:
  match c s:
    case 0n _:
      s
    case 1n+k St{a, p, piv, False{}}:
      St{a, p, piv, False{}}
    case 1n+k St{a, p, piv, True{}}:
      factor(k, (j + 1 : U32), n, step(j, n, a, p, piv))

# p[i] = i: row i in row i of the flat array
def ident(c: Nat, +i: U32, p: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      p
    case 1n+k:
      ident(k, (i + 1 : U32), Array.set(U32, p, i, i))

def cycle(c: Nat, p: Array<U32>, piv: Array<U32>, r: Array<F32> & Array<F32>) -> Array<F32> & St:
  (b, lu) = r
  (b, factor(c, 0, 100, St{lu, ident(100n, 0, p), piv, True{}}))

# kernel_measureLU's loop, for a fixed count: lu = a copy of A (Array.clone,
# with the row table reset), then LU_factor(lu)
def cycles(c: Nat, s: Array<F32> & St) -> Array<F32> & St:
  match c:
    case 0n:
      s
    case 1n+k:
      (a0, st) = s
      St{a, p, piv, ok} = st
      cycles(k, cycle(100n, p, piv, Array.clone(F32, a0)))

# Output
# ------

type HS is Type:
  HS{a: Array<F32>, p: Array<U32>, h: U32}

# h = h * 31 + bits over c + 1 values from at, the first read in r
def hrow(c: Nat, +at: U32, +h: U32, r: Array<F32> & F32) -> Array<F32> & U32:
  match c:
    case 0n:
      (a, +x) = r
      (a, (h * 31 + F32.bits(x) : U32))
    case 1n+k:
      (a, +x) = r
      hrow(k, (at + 1 : U32), (h * 31 + F32.bits(x) : U32), Array.get(F32, a, (at + 1 : U32)))

def hrows.fin(p: Array<U32>, r: Array<F32> & U32) -> HS:
  (a, +h) = r
  HS{a, p, h}

def hrows.p(+n: U32, +h: U32, a: Array<F32>, r: Array<U32> & U32) -> HS:
  (p, +pi) = r
  +b = (pi * n : U32)
  hrows.fin(p, hrow(U32.to_nat((n - 1 : U32)), b, h, Array.get(F32, a, b)))

# rows i .. i + c - 1 of the matrix, each read through the row table
def hrows(c: Nat, +i: U32, +n: U32, s: HS) -> HS:
  match c:
    case 0n:
      s
    case 1n+k:
      HS{a, p, +h} = s
      hrows(k, (i + 1 : U32), n, hrows.p(n, h, a, Array.get(U32, p, i)))

# h = h * 31 + v over c + 1 values from at
def hpiv(c: Nat, +at: U32, +h: U32, r: Array<U32> & U32) -> U32:
  match c:
    case 0n:
      (a, +x) = r
      (h * 31 + x : U32)
    case 1n+k:
      (a, +x) = r
      hpiv(k, (at + 1 : U32), (h * 31 + x : U32), Array.get(U32, a, (at + 1 : U32)))

def report(piv: Array<U32>, s: HS) -> String:
  HS{a, p, +h} = s
  "lu 10000 " ++ U32.show(h) ++ "\npivot 100 " ++ U32.show(hpiv(99n, 0, 0, Array.get(U32, piv, 0)))

def result(s: Array<F32> & St) -> String:
  (a0, st) = s
  St{a, p, piv, ok} = st
  report(piv, hrows(100n, 0, 100, HS{a, p, 0}))

def run.go(c: Nat, s: Array<F32> & Rng) -> String:
  (a0, r) = s
  result(cycles(c, (a0, St{Array.new(F32, 14n, 0.0), Array.new(U32, 7n, 0), Array.new(U32, 7n, 0), True{}})))

# RandomMatrix(100, 100): the rows one after the other, stride 100
def run(c: Nat) -> String:
  run.go(c, fill(10000n, 0, (Array.new(F32, 14n, 0.0), skip(18048n, Rng.new(101010)))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(8000n, List.length(&1, String, args))))
