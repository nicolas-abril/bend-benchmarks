# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, stencils/fdtd-2d/fdtd-2d.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# fdtd-2d: the 2-D finite-difference time-domain kernel over three nx x ny
# fields ex, ey and hz for tmax steps; nx, ny, tmax = 1000, 1200, 500
# (PolyBench's LARGE), each times the number of command-line words (1 with no
# arguments). Each step: ey's row 0 is _fict_[t] = t; ey[i][j] -= 0.5 *
# (hz[i][j] - hz[i-1][j]) for i >= 1; ex[i][j] -= 0.5 * (hz[i][j] -
# hz[i][j-1]) for j >= 1; hz[i][j] -= 0.7 * (ex[i][j+1] - ex[i][j] +
# ey[i+1][j] - ey[i][j]) for i < nx - 1, j < ny - 1, as fdtd-2d.c does. The
# data is init_array's. Prints what print_array dumps, as three lines,
# ex, ey and hz: <name> <count> <hash>, the hash being h = h * 31 + bits over
# the values in row order (see polybench/dump-hash.h). Values are F32
# (PolyBench: double; the expected output is PolyBench's own fdtd-2d.c built
# with DATA_TYPE float).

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

type F is Type:
  F{ex: Array<F32>, ey: Array<F32>, hz: Array<F32>}

# Init
# ----

# ex[i][j] = ((DATA_TYPE) i*(j+1)) / nx
def init.ex(+i: U32, +j: U32, +nx: U32) -> F32:
  (U32.to_f32(i) * U32.to_f32((j + 1 : U32)) / U32.to_f32(nx) : F32)

# ey[i][j] = ((DATA_TYPE) i*(j+2)) / ny
def init.ey(+i: U32, +j: U32, +ny: U32) -> F32:
  (U32.to_f32(i) * U32.to_f32((j + 2 : U32)) / U32.to_f32(ny) : F32)

# hz[i][j] = ((DATA_TYPE) i*(j+3)) / nx
def init.hz(+i: U32, +j: U32, +nx: U32) -> F32:
  (U32.to_f32(i) * U32.to_f32((j + 3 : U32)) / U32.to_f32(nx) : F32)

# Kernel
# ------

# ey[0][j] = _fict_[t] for c points from at
def fict(+c: Nat, +at: U32, +v: F32, ey: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      ey
    case 1n+k:
      fict(k, (at + 1 : U32), v, Array.set(F32, ey, at, v))

def ey.h1(+at: U32, +e: F32, +h0: F32, ex: Array<F32>, ey: Array<F32>, r: Array<F32> & F32) -> F:
  (hz, +h1) = r
  F{ex, Array.set(F32, ey, at, (e - 0.5 * (h0 - h1) : F32)), hz}

def ey.h0(+at: U32, +ny: U32, +e: F32, ex: Array<F32>, ey: Array<F32>, r: Array<F32> & F32) -> F:
  (hz, +h0) = r
  ey.h1(at, e, h0, ex, ey, Array.get(F32, hz, (at - ny : U32)))

def ey.e(+at: U32, +ny: U32, ex: Array<F32>, hz: Array<F32>, r: Array<F32> & F32) -> F:
  (ey, +e) = r
  ey.h0(at, ny, e, ex, ey, Array.get(F32, hz, at))

# ey[i][j] = ey[i][j] - 0.5 * (hz[i][j] - hz[i-1][j]) for c points from at
def eys(+c: Nat, +at: U32, +ny: U32, f: F) -> F:
  match c:
    case 0n:
      f
    case 1n+k:
      F{ex, ey, hz} = f
      eys(k, (at + 1 : U32), ny, ey.e(at, ny, ex, hz, Array.get(F32, ey, at)))

def ex.h1(+at: U32, +e: F32, +h0: F32, ex: Array<F32>, ey: Array<F32>, r: Array<F32> & F32) -> F:
  (hz, +h1) = r
  F{Array.set(F32, ex, at, (e - 0.5 * (h0 - h1) : F32)), ey, hz}

def ex.h0(+at: U32, +e: F32, ex: Array<F32>, ey: Array<F32>, r: Array<F32> & F32) -> F:
  (hz, +h0) = r
  ex.h1(at, e, h0, ex, ey, Array.get(F32, hz, (at - 1 : U32)))

def ex.e(+at: U32, ey: Array<F32>, hz: Array<F32>, r: Array<F32> & F32) -> F:
  (ex, +e) = r
  ex.h0(at, e, ex, ey, Array.get(F32, hz, at))

# ex[i][j] = ex[i][j] - 0.5 * (hz[i][j] - hz[i][j-1]) for c points from at
def ex.pass(+c: Nat, +at: U32, f: F) -> F:
  match c:
    case 0n:
      f
    case 1n+k:
      F{ex, ey, hz} = f
      ex.pass(k, (at + 1 : U32), ex.e(at, ey, hz, Array.get(F32, ex, at)))

def ex.rows(+c: Nat, +at: U32, +ny: U32, f: F) -> F:
  match c:
    case 0n:
      f
    case 1n+k:
      ex.rows(k, (at + ny : U32), ny, ex.pass(U32.to_nat((ny - 1 : U32)), (at + 1 : U32), f))

def hz.y0(+at: U32, +h: F32, +x1: F32, +x0: F32, +y1: F32, ex: Array<F32>, hz: Array<F32>, r: Array<F32> & F32) -> F:
  (ey, +y0) = r
  F{ex, ey, Array.set(F32, hz, at, (h - 0.7 * (x1 - x0 + y1 - y0) : F32))}

def hz.y1(+at: U32, +h: F32, +x1: F32, +x0: F32, ex: Array<F32>, hz: Array<F32>, r: Array<F32> & F32) -> F:
  (ey, +y1) = r
  hz.y0(at, h, x1, x0, y1, ex, hz, Array.get(F32, ey, at))

def hz.x0(+at: U32, +ny: U32, +h: F32, +x1: F32, ey: Array<F32>, hz: Array<F32>, r: Array<F32> & F32) -> F:
  (ex, +x0) = r
  hz.y1(at, h, x1, x0, ex, hz, Array.get(F32, ey, (at + ny : U32)))

def hz.x1(+at: U32, +ny: U32, +h: F32, ey: Array<F32>, hz: Array<F32>, r: Array<F32> & F32) -> F:
  (ex, +x1) = r
  hz.x0(at, ny, h, x1, ey, hz, Array.get(F32, ex, at))

def hz.h(+at: U32, +ny: U32, ex: Array<F32>, ey: Array<F32>, r: Array<F32> & F32) -> F:
  (hz, +h) = r
  hz.x1(at, ny, h, ey, hz, Array.get(F32, ex, (at + 1 : U32)))

# hz[i][j] = hz[i][j] - 0.7 * (ex[i][j+1] - ex[i][j] + ey[i+1][j] - ey[i][j])
# for c points from at
def hzs(+c: Nat, +at: U32, +ny: U32, f: F) -> F:
  match c:
    case 0n:
      f
    case 1n+k:
      F{ex, ey, hz} = f
      hzs(k, (at + 1 : U32), ny, hz.h(at, ny, ex, ey, Array.get(F32, hz, at)))

def hzs.rows(+c: Nat, +at: U32, +ny: U32, f: F) -> F:
  match c:
    case 0n:
      f
    case 1n+k:
      hzs.rows(k, (at + ny : U32), ny, hzs(U32.to_nat((ny - 1 : U32)), at, ny, f))

def step(+t: U32, +nx: U32, +ny: U32, f: F) -> F:
  F{ex, ey, hz} = f
  a = eys(U32.to_nat(((nx - 1) * ny : U32)), ny, ny, F{ex, fict(U32.to_nat(ny), 0, U32.to_f32(t), ey), hz})
  hzs.rows(U32.to_nat((nx - 1 : U32)), 0, ny, ex.rows(U32.to_nat(nx), 0, ny, a))

def steps(+c: Nat, +t: U32, +nx: U32, +ny: U32, f: F) -> F:
  match c:
    case 0n:
      f
    case 1n+k:
      steps(k, (t + 1 : U32), nx, ny, step(t, nx, ny, f))

def out(+m: U32, f: F) -> String:
  F{ex, ey, hz} = f
  dump("ex", m, ex) ++ "\n" ++ dump("ey", m, ey) ++ "\n" ++ dump("hz", m, hz)

def run(+k: Nat) -> String:
  +nx = U32.from_nat(Nat.mul(1000n, k))
  +ny = U32.from_nat(Nat.mul(1200n, k))
  +m = (nx * ny : U32)
  ex = fill(~init.ex, U32.to_nat(nx), 0, ny, nx, Array.new(F32, depth(m), 0.0))
  ey = fill(~init.ey, U32.to_nat(nx), 0, ny, ny, Array.new(F32, depth(m), 0.0))
  hz = fill(~init.hz, U32.to_nat(nx), 0, ny, nx, Array.new(F32, depth(m), 0.0))
  out(m, steps(Nat.mul(500n, k), 0, nx, ny, F{ex, ey, hz}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
