# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, stencils/adi/adi.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# adi: alternating direction implicit solver for the 2-D heat equation on an
# n x n grid for tsteps steps; n = 1000 and tsteps = 100, each times the number
# of command-line words (1 with no arguments). Each step solves a tridiagonal
# system down every column of u into v (forward elimination into p and q, then
# back substitution), then along every row of v into u, with adi.c's
# coefficients and operation order. The grid is init_array's:
# u[i][j] = (i + n - j) / n. Prints what print_array dumps, as one line:
# u <count> <hash>, the hash being h = h * 31 + bits over the values in row
# order (see polybench/dump-hash.h). Values are F32 (PolyBench: double; the
# expected output is PolyBench's own adi.c built with DATA_TYPE float).

import Base

# Common
# ------

def depth(+m: U32) -> Nat:
  1n+U32.log2((U32.max(m, 2) - 1 : U32))

# a[at + j] = f(i, j, n) for j < c
def fill.row(~f: @+i:U32 -> @+j:U32 -> @+n:U32 -> F32, +c: Nat, +at: U32, +i: U32, +j: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      fill.row(~f, r, (at + 1 : U32), i, (j + 1 : U32), n, Array.set(F32, a, at, f(i, j, n)))

# a[i][j] = f(i, j, n) for c rows from i, w columns, row stride w
def fill(~f: @+i:U32 -> @+j:U32 -> @+n:U32 -> F32, +c: Nat, +i: U32, +w: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      fill(~f, r, (i + 1 : U32), w, n, fill.row(~f, U32.to_nat(w), (i * w : U32), i, 0, n, a))

def hash.go(+c: Nat, +at: U32, +h: U32, r: Array<F32> & F32) -> U32:
  match c:
    case 0n:
      (a, +x) = r
      (h * 31 + F32.bits(x) : U32)
    case 1n+k:
      (a, +x) = r
      hash.go(k, (at + 1 : U32), (h * 31 + F32.bits(x) : U32), Array.get(F32, a, (at + 1 : U32)))

# h = h * 31 + bits over the m > 0 values from at, in order
def hash(+at: U32, +m: U32, a: Array<F32>) -> U32:
  hash.go(U32.to_nat((m - 1 : U32)), at, 0, Array.get(F32, a, at))

# what print_array dumps of the m values from at, as name, count and hash
def dump.at(name: String, +at: U32, +m: U32, a: Array<F32>) -> String:
  name ++ " " ++ U32.show(m) ++ " " ++ U32.show(hash(at, m, a))

def dump(name: String, +m: U32, a: Array<F32>) -> String:
  dump.at(name, 0, m, a)

# x: the grid read (u for the column sweep, v for the row sweep); y: the grid
# written (v, then u); p and q: the elimination's coefficients.
type S is Type:
  S{x: Array<F32>, y: Array<F32>, p: Array<F32>, q: Array<F32>}

# A sweep's coefficients: the denominator s1 * p[j-1] + s2, p = -s3 / den,
# q = (-t1 x[-1] + t2 x[0] - t3 x[+1] - s1 q[j-1]) / den.
type K is Data:
  K{s1: F32, s2: F32, s3: F32, t1: F32, t2: F32, t3: F32}

# Init
# ----

# u[i][j] = (DATA_TYPE)(i + n-j) / n
def init.u(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32((i + n - j : U32)) / U32.to_f32(n) : F32)

# Forward elimination
# -------------------

type F is Type:
  F{s: S, p1: F32, q1: F32}

def fwd.xp(+pq: U32, +k: K, +xm: F32, +x0: F32, +p1: F32, +q1: F32, y: Array<F32>, p: Array<F32>, q: Array<F32>, r: Array<F32> & F32) -> F:
  K{s1, s2, s3, t1, t2, t3} = k
  (x, +xp) = r
  +den = (s1 * p1 + s2 : F32)
  +pj = (F32.neg(s3) / den : F32)
  +qj = ((F32.neg(t1) * xm + t2 * x0 - t3 * xp - s1 * q1) / den : F32)
  F{S{x, y, Array.set(F32, p, pq, pj), Array.set(F32, q, pq, qj)}, pj, qj}

def fwd.x0(+pq: U32, +at: U32, +off: U32, +k: K, +xm: F32, +p1: F32, +q1: F32, y: Array<F32>, p: Array<F32>, q: Array<F32>, r: Array<F32> & F32) -> F:
  (x, +x0) = r
  fwd.xp(pq, k, xm, x0, p1, q1, y, p, q, Array.get(F32, x, (at + off : U32)))

def fwd.xm(+pq: U32, +at: U32, +off: U32, +k: K, +p1: F32, +q1: F32, y: Array<F32>, p: Array<F32>, q: Array<F32>, r: Array<F32> & F32) -> F:
  (x, +xm) = r
  fwd.x0(pq, at, off, k, xm, p1, q1, y, p, q, Array.get(F32, x, at))

# p[i][j], q[i][j] for c values of j: x0 at at (stride xs, neighbours off
# away), p and q at pq (stride 1)
def fwd(+c: Nat, +pq: U32, +at: U32, +off: U32, +xs: U32, +k: K, f: F) -> F:
  match c:
    case 0n:
      f
    case 1n+r:
      F{s, +p1, +q1} = f
      S{x, y, p, q} = s
      fwd(r, (pq + 1 : U32), (at + xs : U32), off, xs, k,
        fwd.xm(pq, at, off, k, p1, q1, y, p, q, Array.get(F32, x, (at - off : U32))))

# Back substitution
# -----------------

type B is Type:
  B{s: S, y1: F32}

def back.q(+at: U32, +pj: F32, +y1: F32, x: Array<F32>, y: Array<F32>, p: Array<F32>, r: Array<F32> & F32) -> B:
  (q, +qj) = r
  +yj = (pj * y1 + qj : F32)
  B{S{x, Array.set(F32, y, at, yj), p, q}, yj}

def back.p(+at: U32, +pq: U32, +y1: F32, x: Array<F32>, y: Array<F32>, q: Array<F32>, r: Array<F32> & F32) -> B:
  (p, +pj) = r
  back.q(at, pj, y1, x, y, p, Array.get(F32, q, pq))

# y[j] = p[i][j] * y[j+1] + q[i][j] for c values of j going down: y at at
# (stride ys), p and q at pq
def back(+c: Nat, +pq: U32, +at: U32, +ys: U32, b: B) -> B:
  match c:
    case 0n:
      b
    case 1n+r:
      B{s, +y1} = b
      S{x, y, p, q} = s
      back(r, (pq - 1 : U32), (at - ys : U32), ys, back.p(at, pq, y1, x, y, q, Array.get(F32, p, pq)))

# Sweeps
# ------

def f.s(f: F) -> S:
  F{s, p1, q1} = f
  s

def b.s(b: B) -> S:
  B{s, y1} = b
  s

def line.back(+n: U32, +row: U32, +m: U32, +y0: U32, +ys: U32, s: S) -> S:
  S{x, y, p, q} = s
  b.s(back(U32.to_nat(m), (row + m : U32), (y0 + m * ys : U32), ys,
    B{S{x, Array.set(F32, y, (y0 + (n - 1) * ys : U32), 1.0), p, q}, 1.0}))

# one line i: y at y0 (stride ys), x0 at x1 for j = 1 (stride xs), p and q
# at row i
def line(+i: U32, +n: U32, +y0: U32, +ys: U32, +x1: U32, +off: U32, +xs: U32, +k: K, s: S) -> S:
  S{x, y, p, q} = s
  +row = (i * n : U32)
  +m = (n - 2 : U32)
  line.back(n, row, m, y0, ys, f.s(fwd(U32.to_nat(m), (row + 1 : U32), x1, off, xs, k,
    F{S{x, Array.set(F32, y, y0, 1.0), Array.set(F32, p, row, 0.0), Array.set(F32, q, row, 1.0)}, 0.0, 1.0})))

# column sweep: lines i = 1 .. n - 2, down column i of u into v
def cols(+c: Nat, +i: U32, +n: U32, +k: K, s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+r:
      cols(r, (i + 1 : U32), n, k, line(i, n, i, n, (n + i : U32), 1, n, k, s))

# row sweep: lines i = 1 .. n - 2, along row i of v into u
def rows(+c: Nat, +i: U32, +n: U32, +k: K, s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+r:
      +row = (i * n : U32)
      rows(r, (i + 1 : U32), n, k, line(i, n, row, 1, (row + 1 : U32), n, 1, k, s))

# a step: S holds u as x and v as y; the row sweep reads v and writes u
def flip(s: S) -> S:
  S{x, y, p, q} = s
  S{y, x, p, q}

def steps(+c: Nat, +n: U32, +kc: K, +kr: K, s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+r:
      steps(r, n, kc, kr, flip(rows(U32.to_nat((n - 2 : U32)), 1, n, kr, flip(cols(U32.to_nat((n - 2 : U32)), 1, n, kc, s)))))

# DX = DY = 1 / n, DT = 1 / tsteps, B1 = 2, B2 = 1;
# mul1 = B1 * DT / (DX * DX), mul2 = B2 * DT / (DY * DY);
# a = c = -mul1 / 2, b = 1 + mul1, d = f = -mul2 / 2, e = 1 + mul2
def coefs(+n: U32, +t: U32) -> K & K:
  +dx = (1.0 / U32.to_f32(n) : F32)
  +dt = (1.0 / U32.to_f32(t) : F32)
  +mul1 = (2.0 * dt / (dx * dx) : F32)
  +mul2 = (1.0 * dt / (dx * dx) : F32)
  +a = (F32.neg(mul1) / 2.0 : F32)
  +b = (1.0 + mul1 : F32)
  +d = (F32.neg(mul2) / 2.0 : F32)
  +e = (1.0 + mul2 : F32)
  (K{a, b, a, d, (1.0 + 2.0 * d : F32), d}, K{d, e, d, a, (1.0 + 2.0 * a : F32), a})

def out(+m: U32, s: S) -> String:
  S{u, v, p, q} = s
  dump("u", m, u)

def run.k(+n: U32, +t: Nat, u: Array<F32>, ks: K & K) -> String:
  (+kc, +kr) = ks
  +d = depth((n * n : U32))
  out((n * n : U32), steps(t, n, kc, kr, S{u, Array.new(F32, d, 0.0), Array.new(F32, d, 0.0), Array.new(F32, d, 0.0)}))

def run(+k: Nat) -> String:
  +n = U32.from_nat(Nat.mul(1000n, k))
  +t = Nat.mul(100n, k)
  u = fill(~init.u, U32.to_nat(n), 0, n, n, Array.new(F32, depth((n * n : U32)), 0.0))
  run.k(n, t, u, coefs(n, U32.from_nat(t)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
