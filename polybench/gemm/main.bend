# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/blas/gemm/gemm.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# gemm: C = alpha * A * B + beta * C, with A ni x nk, B nk x nj and C ni x nj;
# ni = 1000, nj = 1100, nk = 1200 (PolyBench's LARGE), each times the number
# of command-line words (1 with no arguments); alpha = 1.5, beta = 1.2. Row i
# of C is scaled by beta, then for each k, C[i][j] += alpha * A[i][k] * B[k][j]
# along the row, in gemm.c's loop order. The matrices are init_array's. Prints
# what print_array dumps, as one line: C <count> <hash>, the hash being
# h = h * 31 + bits over the values in row order (see polybench/dump-hash.h).
# Values are F32 (PolyBench: double; the expected output is PolyBench's own
# gemm.c built with DATA_TYPE float).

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

# h = h * 31 + bits over the first m > 0 values, in order
def hash(+m: U32, a: Array<F32>) -> U32:
  hash.go(U32.to_nat((m - 1 : U32)), 0, 0, Array.get(F32, a, 0))

# what print_array dumps of an array of m values, as name, count and hash
def dump(name: String, +m: U32, a: Array<F32>) -> String:
  name ++ " " ++ U32.show(m) ++ " " ++ U32.show(hash(m, a))

type G is Type:
  G{c: Array<F32>, a: Array<F32>, b: Array<F32>}

# Init
# ----

# C[i][j] = (DATA_TYPE) ((i*j+1) % ni) / ni
def init.c(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32(((i * j + 1) % n : U32)) / U32.to_f32(n) : F32)

# A[i][j] = (DATA_TYPE) (i*(j+1) % nk) / nk
def init.a(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32((i * (j + 1) % n : U32)) / U32.to_f32(n) : F32)

# B[i][j] = (DATA_TYPE) (i*(j+2) % nj) / nj
def init.b(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32((i * (j + 2) % n : U32)) / U32.to_f32(n) : F32)

# Kernel
# ------

def scale.at(+at: U32, +beta: F32, r: Array<F32> & F32) -> Array<F32>:
  (c, +x) = r
  Array.set(F32, c, at, (x * beta : F32))

# C[i][j] *= beta along a row
def scale(+n: Nat, +at: U32, +beta: F32, c: Array<F32>) -> Array<F32>:
  match n:
    case 0n:
      c
    case 1n+r:
      scale(r, (at + 1 : U32), beta, scale.at(at, beta, Array.get(F32, c, at)))

type CB is Type:
  CB{c: Array<F32>, b: Array<F32>}

def axpy.b(+ij: U32, +x: F32, +cij: F32, c: Array<F32>, r: Array<F32> & F32) -> CB:
  (b, +y) = r
  CB{Array.set(F32, c, ij, (cij + x * y : F32)), b}

def axpy.c(+ij: U32, +kj: U32, +x: F32, b: Array<F32>, r: Array<F32> & F32) -> CB:
  (c, +cij) = r
  axpy.b(ij, x, cij, c, Array.get(F32, b, kj))

# C[i][j] += x * B[k][j] along a row, x = alpha * A[i][k]
def axpy(+n: Nat, +ij: U32, +kj: U32, +x: F32, s: CB) -> CB:
  match n:
    case 0n:
      s
    case 1n+r:
      CB{c, b} = s
      axpy(r, (ij + 1 : U32), (kj + 1 : U32), x, axpy.c(ij, kj, x, b, Array.get(F32, c, ij)))

def ks.fin(a: Array<F32>, s: CB) -> G:
  CB{c, b} = s
  G{c, a, b}

def ks.at(+n: Nat, +ci: U32, +k: U32, +nj: U32, c: Array<F32>, b: Array<F32>, r: Array<F32> & F32) -> G:
  (a, +aik) = r
  ks.fin(a, axpy(n, ci, (k * nj : U32), (1.5 * aik : F32), CB{c, b}))

def ks(+c: Nat, +i: U32, +k: U32, +nj: U32, +nk: U32, st: G) -> G:
  match c:
    case 0n:
      st
    case 1n+r:
      G{cm, a, b} = st
      ks(r, i, (k + 1 : U32), nj, nk, ks.at(U32.to_nat(nj), (i * nj : U32), k, nj, cm, b, Array.get(F32, a, (i * nk + k : U32))))

def rows(+c: Nat, +i: U32, +nj: U32, +nk: U32, st: G) -> G:
  match c:
    case 0n:
      st
    case 1n+r:
      G{cm, a, b} = st
      rows(r, (i + 1 : U32), nj, nk, ks(U32.to_nat(nk), i, 0, nj, nk, G{scale(U32.to_nat(nj), (i * nj : U32), 1.2, cm), a, b}))

def out(+m: U32, st: G) -> String:
  G{c, a, b} = st
  dump("C", m, c)

def run(+k: Nat) -> String:
  +ni = U32.from_nat(Nat.mul(1000n, k))
  +nj = U32.from_nat(Nat.mul(1100n, k))
  +nk = U32.from_nat(Nat.mul(1200n, k))
  c = fill(~init.c, U32.to_nat(ni), 0, nj, ni, Array.new(F32, depth((ni * nj : U32)), 0.0))
  a = fill(~init.a, U32.to_nat(ni), 0, nk, nk, Array.new(F32, depth((ni * nk : U32)), 0.0))
  b = fill(~init.b, U32.to_nat(nk), 0, nj, nj, Array.new(F32, depth((nk * nj : U32)), 0.0))
  out((ni * nj : U32), rows(U32.to_nat(ni), 0, nj, nk, G{c, a, b}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
