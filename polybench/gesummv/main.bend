# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/blas/gesummv/gesummv.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# gesummv: scalar, vector and matrix multiplication, y = alpha A x + beta B x,
# over two n x n matrices, n = 8000 (PolyBench's EXTRALARGE is 2800) times the
# number of command-line words (1 with no arguments); alpha = 1.5, beta = 1.2.
# Row i accumulates tmp = A[i][j] * x[j] + tmp and y = B[i][j] * x[j] + y over
# j in locals, then y[i] = alpha * tmp + beta * y, as gesummv.c does. The data
# is init_array's. Prints what print_array dumps, as one line: y <count>
# <hash>, the hash being h = h * 31 + bits over the values (see
# polybench/dump-hash.h). Values are F32 (PolyBench: double; the expected
# output is PolyBench's own gesummv.c built with DATA_TYPE float).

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

type M is Type:
  M{a: Array<F32>, b: Array<F32>, x: Array<F32>, y: Array<F32>}

# Init
# ----

# A[i][j] = (DATA_TYPE) ((i*j+1) % n) / n
def init.a(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32(((i * j + 1) % n : U32)) / U32.to_f32(n) : F32)

# B[i][j] = (DATA_TYPE) ((i*j+2) % n) / n
def init.b(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32(((i * j + 2) % n : U32)) / U32.to_f32(n) : F32)

# x[i] = (DATA_TYPE)( i % n) / n (fill passes the index as j)
def init.x(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32((j % n : U32)) / U32.to_f32(n) : F32)

# Kernel
# ------

type Acc is Type:
  Acc{m: M, tmp: F32, y: F32}

def step.b(+xj: F32, +aij: F32, a: Array<F32>, x: Array<F32>, y: Array<F32>, tmp: F32, yi: F32, r: Array<F32> & F32) -> Acc:
  (b, +bij) = r
  Acc{M{a, b, x, y}, (aij * xj + tmp : F32), (bij * xj + yi : F32)}

def step.a(+at: U32, +xj: F32, b: Array<F32>, x: Array<F32>, y: Array<F32>, tmp: F32, yi: F32, r: Array<F32> & F32) -> Acc:
  (a, +aij) = r
  step.b(xj, aij, a, x, y, tmp, yi, Array.get(F32, b, at))

def step.x(+at: U32, a: Array<F32>, b: Array<F32>, y: Array<F32>, tmp: F32, yi: F32, r: Array<F32> & F32) -> Acc:
  (x, +xj) = r
  step.a(at, xj, b, x, y, tmp, yi, Array.get(F32, a, at))

# tmp = A[i][j] * x[j] + tmp; y = B[i][j] * x[j] + y, for j along row i
def row(+c: Nat, +at: U32, +j: U32, s: Acc) -> Acc:
  match c:
    case 0n:
      s
    case 1n+r:
      Acc{m, tmp, yi} = s
      M{a, b, x, y} = m
      row(r, (at + 1 : U32), (j + 1 : U32), step.x(at, a, b, y, tmp, yi, Array.get(F32, x, j)))

# y[i] = alpha * tmp[i] + beta * y[i]
def row.fin(+i: U32, s: Acc) -> M:
  Acc{m, tmp, yi} = s
  M{a, b, x, y} = m
  M{a, b, x, Array.set(F32, y, i, (1.5 * tmp + 1.2 * yi : F32))}

def rows(+c: Nat, +i: U32, +n: U32, m: M) -> M:
  match c:
    case 0n:
      m
    case 1n+r:
      rows(r, (i + 1 : U32), n, row.fin(i, row(U32.to_nat(n), (i * n : U32), 0, Acc{m, 0.0, 0.0})))

def out(+n: U32, m: M) -> String:
  M{a, b, x, y} = m
  dump("y", n, y)

def run(+k: Nat) -> String:
  +n = U32.from_nat(Nat.mul(8000n, k))
  +d = depth((n * n : U32))
  a = fill(~init.a, U32.to_nat(n), 0, n, n, Array.new(F32, d, 0.0))
  b = fill(~init.b, U32.to_nat(n), 0, n, n, Array.new(F32, d, 0.0))
  x = fill(~init.x, 1n, 0, n, n, Array.new(F32, depth(n), 0.0))
  out(n, rows(U32.to_nat(n), 0, n, M{a, b, x, Array.new(F32, depth(n), 0.0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
