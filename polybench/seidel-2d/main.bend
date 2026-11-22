# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, stencils/seidel-2d/seidel-2d.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# seidel-2d: a Gauss-Seidel 9-point stencil, in place, over an n x n grid for
# tsteps sweeps; n = 1000 and tsteps = 200, each times the number of
# command-line words (1 with no arguments). Every inner cell becomes the mean
# of its 3 x 3 neighbourhood, summed in seidel-2d.c's order and divided by 9:
# the cells above and to the left already hold this sweep's values. The grid
# is init_array's: A[i][j] = (i * (j + 2) + 2) / n. A sweep carries the 3 x 3
# window along a row in locals and reads one new column of three per cell; the
# cell to the left is the value it just wrote. Prints what print_array dumps,
# as one line: A <count> <hash>, the hash being h = h * 31 + bits over the
# n * n values in row order (see polybench/dump-hash.h). Values are F32
# (PolyBench: double; the expected output is PolyBench's own seidel-2d.c built
# with DATA_TYPE float).

import Base

# A column of three cells, with the array it was read from.
type Col is Type:
  Col{a: Array<F32>, x: F32, y: F32, z: F32}

def read3.z(+x: F32, +y: F32, r: Array<F32> & F32) -> Col:
  (a, +z) = r
  Col{a, x, y, z}

def read3.y(+x: F32, +p: U32, +n: U32, r: Array<F32> & F32) -> Col:
  (a, +y) = r
  read3.z(x, y, Array.get(F32, a, (p + n : U32)))

def read3.x(+p: U32, +n: U32, r: Array<F32> & F32) -> Col:
  (a, +x) = r
  read3.y(x, p, n, Array.get(F32, a, p))

# a[p - n], a[p], a[p + n]: the cells above, at and below p
def read3(+p: U32, +n: U32, a: Array<F32>) -> Col:
  read3.x(p, n, Array.get(F32, a, (p - n : U32)))

def mean9(+a00: F32, +a01: F32, +a02: F32, +a10: F32, +a11: F32, +a12: F32,
          +a20: F32, +a21: F32, +a22: F32) -> F32:
  ((a00 + a01 + a02 + a10 + a11 + a12 + a20 + a21 + a22) / 9.0 : F32)

# c + 1 cells of a row from at; columns j - 1 and j in locals, column j + 1 in w
def row(+c: Nat, +at: U32, +n: U32, +a00: F32, +a01: F32, +a10: F32, +a11: F32,
        +a20: F32, +a21: F32, w: Col) -> Array<F32>:
  match c:
    case 0n:
      Col{a, +a02, +a12, +a22} = w
      Array.set(F32, a, at, mean9(a00, a01, a02, a10, a11, a12, a20, a21, a22))
    case 1n+r:
      Col{a, +a02, +a12, +a22} = w
      +v = mean9(a00, a01, a02, a10, a11, a12, a20, a21, a22)
      row(r, (at + 1 : U32), n, a01, a02, v, a12, a21, a22,
        read3((at + 2 : U32), n, Array.set(F32, a, at, v)))

def row.c1(+at: U32, +n: U32, +a00: F32, +a10: F32, +a20: F32, w: Col) -> Array<F32>:
  Col{a, +a01, +a11, +a21} = w
  row(U32.to_nat((n - 3 : U32)), at, n, a00, a01, a10, a11, a20, a21,
    read3((at + 1 : U32), n, a))

def row.c0(+at: U32, +n: U32, w: Col) -> Array<F32>:
  Col{a, +a00, +a10, +a20} = w
  row.c1(at, n, a00, a10, a20, read3(at, n, a))

# rows i to i + c - 1, cells 1 to n - 2 of each
def rows(+c: Nat, +i: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      rows(r, (i + 1 : U32), n, row.c0((i * n + 1 : U32), n, read3((i * n : U32), n, a)))

def kernel(+t: Nat, +n: U32, a: Array<F32>) -> Array<F32>:
  match t:
    case 0n:
      a
    case 1n+r:
      kernel(r, n, rows(U32.to_nat((n - 2 : U32)), 1, n, a))

# Init
# ----

# A[i][j] = ((DATA_TYPE) i * (j + 2) + 2) / n
def init.row(+c: Nat, +at: U32, +fi: F32, +j: U32, +fn: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init.row(r, (at + 1 : U32), fi, (j + 1 : U32), fn,
        Array.set(F32, a, at, ((fi * U32.to_f32((j + 2 : U32)) + 2.0) / fn : F32)))

def init(+c: Nat, +i: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init(r, (i + 1 : U32), n, init.row(U32.to_nat(n), (i * n : U32), U32.to_f32(i), 0, U32.to_f32(n), a))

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

def depth(+m: U32) -> Nat:
  1n+U32.log2((m - 1 : U32))

def run(+k: Nat) -> String:
  +n = U32.from_nat(Nat.mul(1000n, k))
  +m = (n * n : U32)
  a = init(U32.to_nat(n), 0, n, Array.new(F32, depth(m), 0.0))
  "A " ++ U32.show(m) ++ " " ++ U32.show(hash(m, kernel(Nat.mul(200n, k), n, a)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
