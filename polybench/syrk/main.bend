# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/blas/syrk/syrk.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# syrk: symmetric rank-k update, C = alpha A A^T + beta C on the lower
# triangle, A n x m, C n x n; n = 1800 and m = 1500 (between PolyBench's LARGE and EXTRALARGE), each
# times the number of command-line words (1 with no arguments); alpha = 1.5,
# beta = 1.2. Row i: C[i][j] *= beta for j <= i, then for each k,
# C[i][j] += alpha * A[i][k] * A[j][k] for j <= i, in syrk.c's loop order. The
# data is init_array's. Prints what print_array dumps, as one line:
# C <count> <hash>, the hash being h = h * 31 + bits over the n * n values in
# row order (see polybench/dump-hash.h). Values are F32 (PolyBench: double;
# the expected output is PolyBench's own syrk.c built with DATA_TYPE float).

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

type AC is Type:
  AC{a: Array<F32>, c: Array<F32>}

# Init
# ----

# A[i][j] = (DATA_TYPE) ((i*j+1)%n) / n
def init.a(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32(((i * j + 1) % n : U32)) / U32.to_f32(n) : F32)

# C[i][j] = (DATA_TYPE) ((i*j+2)%m) / m
def init.c(+i: U32, +j: U32, +m: U32) -> F32:
  (U32.to_f32(((i * j + 2) % m : U32)) / U32.to_f32(m) : F32)

# Kernel
# ------

def scale.at(+at: U32, r: Array<F32> & F32) -> Array<F32>:
  (c, +x) = r
  Array.set(F32, c, at, (x * 1.2 : F32))

# C[i][j] *= beta for c cells from at
def scale(+cnt: Nat, +at: U32, c: Array<F32>) -> Array<F32>:
  match cnt:
    case 0n:
      c
    case 1n+r:
      scale(r, (at + 1 : U32), scale.at(at, Array.get(F32, c, at)))

def up.c(+ij: U32, +x: F32, +ajk: F32, a: Array<F32>, r: Array<F32> & F32) -> AC:
  (c, +cij) = r
  AC{a, Array.set(F32, c, ij, (cij + x * ajk : F32))}

def up.a(+ij: U32, +x: F32, c: Array<F32>, r: Array<F32> & F32) -> AC:
  (a, +ajk) = r
  up.c(ij, x, ajk, a, Array.get(F32, c, ij))

# C[i][j] += x * A[j][k] for j <= i (x = alpha * A[i][k])
def up(+cnt: Nat, +ij: U32, +jk: U32, +m: U32, +x: F32, s: AC) -> AC:
  match cnt:
    case 0n:
      s
    case 1n+r:
      AC{a, c} = s
      up(r, (ij + 1 : U32), (jk + m : U32), m, x, up.a(ij, x, c, Array.get(F32, a, jk)))

def k.at(+cnt: Nat, +ci: U32, +k: U32, +m: U32, c: Array<F32>, r: Array<F32> & F32) -> AC:
  (a, +aik) = r
  up(cnt, ci, k, m, (1.5 * aik : F32), AC{a, c})

def ks(+cnt: Nat, +i: U32, +k: U32, +n: U32, +m: U32, s: AC) -> AC:
  match cnt:
    case 0n:
      s
    case 1n+r:
      AC{a, c} = s
      ks(r, i, (k + 1 : U32), n, m, k.at(U32.to_nat((i + 1 : U32)), (i * n : U32), k, m, c, Array.get(F32, a, (i * m + k : U32))))

def rows(+cnt: Nat, +i: U32, +n: U32, +m: U32, s: AC) -> AC:
  match cnt:
    case 0n:
      s
    case 1n+r:
      AC{a, c} = s
      rows(r, (i + 1 : U32), n, m, ks(U32.to_nat(m), i, 0, n, m, AC{a, scale(U32.to_nat((i + 1 : U32)), (i * n : U32), c)}))

def out(+nn: U32, s: AC) -> String:
  AC{a, c} = s
  dump("C", nn, c)

def run(+k: Nat) -> String:
  +n = U32.from_nat(Nat.mul(1800n, k))
  +m = U32.from_nat(Nat.mul(1500n, k))
  a = fill(~init.a, U32.to_nat(n), 0, m, n, Array.new(F32, depth((n * m : U32)), 0.0))
  c = fill(~init.c, U32.to_nat(n), 0, n, m, Array.new(F32, depth((n * n : U32)), 0.0))
  out((n * n : U32), rows(U32.to_nat(n), 0, n, m, AC{a, c}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
