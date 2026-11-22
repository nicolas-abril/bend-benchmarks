# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/blas/symm/symm.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# symm: symmetric matrix multiply, C = alpha A B + beta C with A symmetric
# (only its lower triangle is read), A m x m, B and C m x n; m = 1000 and
# n = 1200 (PolyBench's LARGE), each times the number of command-line words
# (1 with no arguments); alpha = 1.5, beta = 1.2. For each i and j, the k < i
# loop adds alpha * B[i][j] * A[i][k] to C[k][j] and accumulates
# B[k][j] * A[i][k] in temp2, then C[i][j] = beta * C[i][j] +
# alpha * B[i][j] * A[i][i] + alpha * temp2, as symm.c does. The data is
# init_array's. Prints what print_array dumps, as one line: C <count> <hash>,
# the hash being h = h * 31 + bits over the values in row order (see
# polybench/dump-hash.h). Values are F32 (PolyBench: double; the expected
# output is PolyBench's own symm.c built with DATA_TYPE float).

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
  M{a: Array<F32>, b: Array<F32>, c: Array<F32>}

# Init
# ----

# C[i][j] = (DATA_TYPE) ((i+j) % 100) / m
def init.c(+i: U32, +j: U32, +m: U32) -> F32:
  (U32.to_f32(((i + j) % 100 : U32)) / U32.to_f32(m) : F32)

# A[i][j] = (DATA_TYPE) ((i+j) % 100) / m for j <= i, -999 above
def init.a.pick(lo: Bool, +i: U32, +j: U32, +m: U32) -> F32:
  match lo:
    case True{}:
      (U32.to_f32(((i + j) % 100 : U32)) / U32.to_f32(m) : F32)
    case False{}:
      F32.neg(999.0)

def init.a(+i: U32, +j: U32, +m: U32) -> F32:
  init.a.pick((j <= i : U32), i, j, m)

# B[i][j] = (DATA_TYPE) ((n+i-j) % 100) / m (fill gives m; n rides in front)
def init.b.row(+c: Nat, +at: U32, +i: U32, +j: U32, +n: U32, +fm: F32, b: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      b
    case 1n+r:
      init.b.row(r, (at + 1 : U32), i, (j + 1 : U32), n, fm,
        Array.set(F32, b, at, (U32.to_f32(((n + i - j) % 100 : U32)) / fm : F32)))

def init.b(+c: Nat, +i: U32, +n: U32, +fm: F32, b: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      b
    case 1n+r:
      init.b(r, (i + 1 : U32), n, fm, init.b.row(U32.to_nat(n), (i * n : U32), i, 0, n, fm, b))

# Kernel
# ------

type St is Type:
  St{m: M, t: F32}

def k.c(+kj: U32, +x: F32, +bkj: F32, +aik: F32, a: Array<F32>, b: Array<F32>, t: F32, r: Array<F32> & F32) -> St:
  (c, +ckj) = r
  St{M{a, b, Array.set(F32, c, kj, (ckj + x * aik : F32))}, (t + bkj * aik : F32)}

def k.b(+kj: U32, +x: F32, +aik: F32, a: Array<F32>, c: Array<F32>, t: F32, r: Array<F32> & F32) -> St:
  (b, +bkj) = r
  k.c(kj, x, bkj, aik, a, b, t, Array.get(F32, c, kj))

def k.a(+kj: U32, +x: F32, b: Array<F32>, c: Array<F32>, t: F32, r: Array<F32> & F32) -> St:
  (a, +aik) = r
  k.b(kj, x, aik, a, c, t, Array.get(F32, b, kj))

# for k < i: C[k][j] += alpha * B[i][j] * A[i][k]; temp2 += B[k][j] * A[i][k]
# (x = alpha * B[i][j])
def ks(+cnt: Nat, +ik: U32, +kj: U32, +n: U32, +x: F32, s: St) -> St:
  match cnt:
    case 0n:
      s
    case 1n+r:
      St{mm, t} = s
      M{a, b, c} = mm
      ks(r, (ik + 1 : U32), (kj + n : U32), n, x, k.a(kj, x, b, c, t, Array.get(F32, a, ik)))

def fin.c(+ij: U32, +x: F32, +aii: F32, +t: F32, a: Array<F32>, b: Array<F32>, r: Array<F32> & F32) -> M:
  (c, +cij) = r
  M{a, b, Array.set(F32, c, ij, (1.2 * cij + x * aii + 1.5 * t : F32))}

def fin.a(+ij: U32, +x: F32, +t: F32, b: Array<F32>, c: Array<F32>, r: Array<F32> & F32) -> M:
  (a, +aii) = r
  fin.c(ij, x, aii, t, a, b, Array.get(F32, c, ij))

# C[i][j] = beta * C[i][j] + alpha * B[i][j] * A[i][i] + alpha * temp2
def fin(+ij: U32, +ii: U32, +x: F32, s: St) -> M:
  St{mm, +t} = s
  M{a, b, c} = mm
  fin.a(ij, x, t, b, c, Array.get(F32, a, ii))

def cell.b(+i: U32, +j: U32, +m: U32, +n: U32, a: Array<F32>, c: Array<F32>, r: Array<F32> & F32) -> M:
  (b, +bij) = r
  +x = (1.5 * bij : F32)
  fin((i * n + j : U32), (i * m + i : U32), x, ks(U32.to_nat(i), (i * m : U32), j, n, x, St{M{a, b, c}, 0.0}))

def cols(+cnt: Nat, +i: U32, +j: U32, +m: U32, +n: U32, mm: M) -> M:
  match cnt:
    case 0n:
      mm
    case 1n+r:
      M{a, b, c} = mm
      cols(r, i, (j + 1 : U32), m, n, cell.b(i, j, m, n, a, c, Array.get(F32, b, (i * n + j : U32))))

def rows(+cnt: Nat, +i: U32, +m: U32, +n: U32, mm: M) -> M:
  match cnt:
    case 0n:
      mm
    case 1n+r:
      rows(r, (i + 1 : U32), m, n, cols(U32.to_nat(n), i, 0, m, n, mm))

def out(+mn: U32, mm: M) -> String:
  M{a, b, c} = mm
  dump("C", mn, c)

def run(+k: Nat) -> String:
  +m = U32.from_nat(Nat.mul(1000n, k))
  +n = U32.from_nat(Nat.mul(1200n, k))
  +mn = (m * n : U32)
  c = fill(~init.c, U32.to_nat(m), 0, n, m, Array.new(F32, depth(mn), 0.0))
  b = init.b(U32.to_nat(m), 0, n, U32.to_f32(m), Array.new(F32, depth(mn), 0.0))
  a = fill(~init.a, U32.to_nat(m), 0, m, m, Array.new(F32, depth((m * m : U32)), 0.0))
  out(mn, rows(U32.to_nat(m), 0, m, n, M{a, b, c}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
