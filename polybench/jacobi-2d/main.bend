# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, stencils/jacobi-2d/jacobi-2d.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# jacobi-2d: the 2-D Jacobi 5-point stencil over two n x n grids for tsteps
# steps, n = 1300 and tsteps = 500 (PolyBench's LARGE), each times the number of command-line
# words (1 with no arguments): B[i][j] = 0.2 * (A[i][j] + A[i][j-1] +
# A[i][j+1] + A[i+1][j] + A[i-1][j]) for the inner points, summed in that
# order, then A from B the same way, as jacobi-2d.c does. A sweep carries the
# centre and left points of a row in locals and reads three new points per
# cell. The data is init_array's: A[i][j] = (i (j + 2) + 2) / n and
# B[i][j] = (i (j + 3) + 3) / n. Prints what print_array dumps, as one line:
# A <count> <hash>, the hash being h = h * 31 + bits over the values in row
# order (see polybench/dump-hash.h). Values are F32 (PolyBench: double; the
# expected output is PolyBench's own jacobi-2d.c built with DATA_TYPE float).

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

# Init
# ----

# A[i][j] = ((DATA_TYPE) i*(j+2) + 2) / n
def init.a(+i: U32, +j: U32, +n: U32) -> F32:
  ((U32.to_f32(i) * U32.to_f32((j + 2 : U32)) + 2.0) / U32.to_f32(n) : F32)

# B[i][j] = ((DATA_TYPE) i*(j+3) + 3) / n
def init.b(+i: U32, +j: U32, +n: U32) -> F32:
  ((U32.to_f32(i) * U32.to_f32((j + 3 : U32)) + 3.0) / U32.to_f32(n) : F32)

# Kernel
# ------

# the source, the destination and the window: src[i][j-1] and src[i][j]
type W is Type:
  W{src: Array<F32>, dst: Array<F32>, x0: F32, x1: F32}

def cell.up(+at: U32, +x0: F32, +x1: F32, +x2: F32, +dn: F32, dst: Array<F32>, r: Array<F32> & F32) -> W:
  (src, +up) = r
  W{src, Array.set(F32, dst, at, (0.2 * (x1 + x0 + x2 + dn + up) : F32)), x1, x2}

def cell.dn(+at: U32, +n: U32, +x0: F32, +x1: F32, +x2: F32, dst: Array<F32>, r: Array<F32> & F32) -> W:
  (src, +dn) = r
  cell.up(at, x0, x1, x2, dn, dst, Array.get(F32, src, (at - n : U32)))

def cell(+at: U32, +n: U32, +x0: F32, +x1: F32, dst: Array<F32>, r: Array<F32> & F32) -> W:
  (src, +x2) = r
  cell.dn(at, n, x0, x1, x2, dst, Array.get(F32, src, (at + n : U32)))

# dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1] + src[i+1][j] +
# src[i-1][j]) for c points of a row from at
def sweep(+c: Nat, +at: U32, +n: U32, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+k:
      W{src, dst, +x0, +x1} = w
      sweep(k, (at + 1 : U32), n, cell(at, n, x0, x1, dst, Array.get(F32, src, (at + 1 : U32))))

def row.x1(+at: U32, +n: U32, +x0: F32, dst: Array<F32>, r: Array<F32> & F32) -> W:
  (src, +x1) = r
  sweep(U32.to_nat((n - 2 : U32)), (at + 1 : U32), n, W{src, dst, x0, x1})

def row(+at: U32, +n: U32, dst: Array<F32>, r: Array<F32> & F32) -> W:
  (src, +x0) = r
  row.x1(at, n, x0, dst, Array.get(F32, src, (at + 1 : U32)))

# rows 1 .. n - 2: dst from src
def rows(+c: Nat, +i: U32, +n: U32, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+k:
      W{src, dst, x0, x1} = w
      +at = (i * n : U32)
      rows(k, (i + 1 : U32), n, row(at, n, dst, Array.get(F32, src, at)))

def pass(+n: U32, w: W) -> W:
  rows(U32.to_nat((n - 2 : U32)), 1, n, w)

# pass hands back (src, dst): after A from B, that is (B, A)
def swap(w: W) -> W:
  W{b, a, x0, x1} = w
  W{a, b, x0, x1}

def steps(+c: Nat, +n: U32, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+k:
      steps(k, n, swap(pass(n, swap(pass(n, w)))))

def out(+m: U32, w: W) -> String:
  W{a, b, x0, x1} = w
  dump("A", m, a)

def run(+k: Nat) -> String:
  +n = U32.from_nat(Nat.mul(1300n, k))
  +m = (n * n : U32)
  a = fill(~init.a, U32.to_nat(n), 0, n, n, Array.new(F32, depth(m), 0.0))
  b = fill(~init.b, U32.to_nat(n), 0, n, n, Array.new(F32, depth(m), 0.0))
  out(m, steps(Nat.mul(500n, k), n, W{a, b, 0.0, 0.0}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
