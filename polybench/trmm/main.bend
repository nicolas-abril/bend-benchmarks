# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/blas/trmm/trmm.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# trmm: triangular matrix multiply, B = alpha A^T B with A unit lower
# triangular, A m x m, B m x n; m = 1000 and n = 1200 (PolyBench's LARGE),
# each times the number of command-line words (1 with no arguments);
# alpha = 1.5. For each i and j: B[i][j] += A[k][i] * B[k][j] for k from i + 1
# to m - 1, then B[i][j] = alpha * B[i][j], as trmm.c does; the sum
# accumulates in a local. The data is init_array's. Prints what print_array
# dumps, as one line: B <count> <hash>, the hash being h = h * 31 + bits over
# the values in row order (see polybench/dump-hash.h). Values are F32
# (PolyBench: double; the expected output is PolyBench's own trmm.c built with
# DATA_TYPE float).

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

type AB is Type:
  AB{a: Array<F32>, b: Array<F32>}

# Init
# ----

# A[i][j] = (DATA_TYPE)((i+j) % m)/m for j < i, A[i][i] = 1; the C leaves
# the upper triangle unset (it is never read), Bend's array holds 0 there
def init.a.pick(lo: Bool, eq: Bool, +i: U32, +j: U32, +m: U32) -> F32:
  match lo eq:
    case True{} _:
      (U32.to_f32(((i + j) % m : U32)) / U32.to_f32(m) : F32)
    case False{} True{}:
      1.0
    case False{} False{}:
      0.0

def init.a(+i: U32, +j: U32, +m: U32) -> F32:
  init.a.pick((j < i : U32), U32.is_eq(i, j), i, j, m)

# B[i][j] = (DATA_TYPE)((n+(i-j)) % n)/n
def init.b(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32(((n + (i - j)) % n : U32)) / U32.to_f32(n) : F32)

# Kernel
# ------

def mac.b(+aki: F32, a: Array<F32>, acc: F32, r: Array<F32> & F32) -> AB & F32:
  (b, +bkj) = r
  (AB{a, b}, (acc + aki * bkj : F32))

def mac.a(+kj: U32, b: Array<F32>, acc: F32, r: Array<F32> & F32) -> AB & F32:
  (a, +aki) = r
  mac.b(aki, a, acc, Array.get(F32, b, kj))

# acc + A[k][i] * B[k][j] for k from i + 1, cnt times
def dot(+cnt: Nat, +ki: U32, +kj: U32, +m: U32, +n: U32, s: AB & F32) -> AB & F32:
  match cnt:
    case 0n:
      s
    case 1n+r:
      (ab, acc) = s
      AB{a, b} = ab
      dot(r, (ki + m : U32), (kj + n : U32), m, n, mac.a(kj, b, acc, Array.get(F32, a, ki)))

def cell.put(+ij: U32, s: AB & F32) -> AB:
  (ab, +acc) = s
  AB{a, b} = ab
  AB{a, Array.set(F32, b, ij, (1.5 * acc : F32))}

def cell.at(+cnt: Nat, +i: U32, +ij: U32, +j: U32, +m: U32, +n: U32, a: Array<F32>, r: Array<F32> & F32) -> AB:
  (b, bij) = r
  +k = (i + 1 : U32)
  cell.put(ij, dot(cnt, (k * m + i : U32), (k * n + j : U32), m, n, (AB{a, b}, bij)))

def cols(+cnt: Nat, +i: U32, +j: U32, +m: U32, +n: U32, s: AB) -> AB:
  match cnt:
    case 0n:
      s
    case 1n+r:
      AB{a, b} = s
      +ij = (i * n + j : U32)
      cols(r, i, (j + 1 : U32), m, n, cell.at(U32.to_nat((m - i - 1 : U32)), i, ij, j, m, n, a, Array.get(F32, b, ij)))

def rows(+cnt: Nat, +i: U32, +m: U32, +n: U32, s: AB) -> AB:
  match cnt:
    case 0n:
      s
    case 1n+r:
      rows(r, (i + 1 : U32), m, n, cols(U32.to_nat(n), i, 0, m, n, s))

def out(+mn: U32, s: AB) -> String:
  AB{a, b} = s
  dump("B", mn, b)

def run(+k: Nat) -> String:
  +m = U32.from_nat(Nat.mul(1000n, k))
  +n = U32.from_nat(Nat.mul(1200n, k))
  a = fill(~init.a, U32.to_nat(m), 0, m, m, Array.new(F32, depth((m * m : U32)), 0.0))
  b = fill(~init.b, U32.to_nat(m), 0, n, n, Array.new(F32, depth((m * n : U32)), 0.0))
  out((m * n : U32), rows(U32.to_nat(m), 0, m, n, AB{a, b}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
