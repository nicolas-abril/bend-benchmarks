# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/kernels/atax/atax.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# atax: y = A^T (A x), A m x n; m = 7600 and n = 8400 (four times PolyBench's
# LARGE in each dimension), each times the number of command-line words (1 with
# no arguments). For each row i: tmp = sum over j of A[i][j] * x[j] from 0,
# then y[j] = y[j] + A[i][j] * tmp along the row, as atax.c does. The data is
# init_array's. Prints what print_array dumps, as one line: y <count> <hash>,
# the hash being h = h * 31 + bits over the values (see polybench/dump-hash.h).
# Values are F32 (PolyBench: double; the expected output is PolyBench's own
# atax.c built with DATA_TYPE float).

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
  M{a: Array<F32>, x: Array<F32>, y: Array<F32>}

# Init
# ----

# A[i][j] = (DATA_TYPE) ((i+j) % n) / (5*m): fill passes n, and 5 m rides as f5m
def init.a.row(+c: Nat, +at: U32, +i: U32, +j: U32, +n: U32, +f5m: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init.a.row(r, (at + 1 : U32), i, (j + 1 : U32), n, f5m,
        Array.set(F32, a, at, (U32.to_f32(((i + j) % n : U32)) / f5m : F32)))

def init.a(+c: Nat, +i: U32, +n: U32, +f5m: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init.a(r, (i + 1 : U32), n, f5m, init.a.row(U32.to_nat(n), (i * n : U32), i, 0, n, f5m, a))

# x[i] = 1 + (i / fn) (fill passes the index as j)
def init.x(+i: U32, +j: U32, +n: U32) -> F32:
  (1.0 + U32.to_f32(j) / U32.to_f32(n) : F32)

# Kernel
# ------

def dot.x(+aij: F32, a: Array<F32>, y: Array<F32>, acc: F32, r: Array<F32> & F32) -> M & F32:
  (x, +xj) = r
  (M{a, x, y}, (acc + aij * xj : F32))

def dot.a(+j: U32, x: Array<F32>, y: Array<F32>, acc: F32, r: Array<F32> & F32) -> M & F32:
  (a, +aij) = r
  dot.x(aij, a, y, acc, Array.get(F32, x, j))

# tmp = tmp + A[i][j] * x[j] along row i
def dot(+c: Nat, +at: U32, +j: U32, s: M & F32) -> M & F32:
  match c:
    case 0n:
      s
    case 1n+r:
      (m, acc) = s
      M{a, x, y} = m
      dot(r, (at + 1 : U32), (j + 1 : U32), dot.a(j, x, y, acc, Array.get(F32, a, at)))

def axpy.y(+j: U32, +aij: F32, +t: F32, a: Array<F32>, x: Array<F32>, r: Array<F32> & F32) -> M:
  (y, +yj) = r
  M{a, x, Array.set(F32, y, j, (yj + aij * t : F32))}

def axpy.a(+j: U32, +t: F32, x: Array<F32>, y: Array<F32>, r: Array<F32> & F32) -> M:
  (a, +aij) = r
  axpy.y(j, aij, t, a, x, Array.get(F32, y, j))

# y[j] = y[j] + A[i][j] * tmp along row i
def axpy(+c: Nat, +at: U32, +j: U32, +t: F32, m: M) -> M:
  match c:
    case 0n:
      m
    case 1n+r:
      M{a, x, y} = m
      axpy(r, (at + 1 : U32), (j + 1 : U32), t, axpy.a(j, t, x, y, Array.get(F32, a, at)))

def row(+at: U32, +n: U32, s: M & F32) -> M:
  (m, +t) = s
  axpy(U32.to_nat(n), at, 0, t, m)

def rows(+c: Nat, +i: U32, +n: U32, m: M) -> M:
  match c:
    case 0n:
      m
    case 1n+r:
      +at = (i * n : U32)
      rows(r, (i + 1 : U32), n, row(at, n, dot(U32.to_nat(n), at, 0, (m, 0.0))))

def out(+n: U32, m: M) -> String:
  M{a, x, y} = m
  dump("y", n, y)

def run(+k: Nat) -> String:
  +m = U32.from_nat(Nat.mul(7600n, k))
  +n = U32.from_nat(Nat.mul(8400n, k))
  a = init.a(U32.to_nat(m), 0, n, U32.to_f32((5 * m : U32)), Array.new(F32, depth((m * n : U32)), 0.0))
  x = fill(~init.x, 1n, 0, n, n, Array.new(F32, depth(n), 0.0))
  out(n, rows(U32.to_nat(m), 0, n, M{a, x, Array.new(F32, depth(n), 0.0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
