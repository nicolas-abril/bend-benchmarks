# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/solvers/cholesky/cholesky.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# cholesky: Cholesky decomposition, in place, of an n x n positive definite
# matrix, n = 1000 times the number of command-line words (1 with no
# arguments). The matrix is init_array's (the one lu.c builds): the lower
# triangle A[i][j] = -j / n + 1 with a unit diagonal, multiplied by its
# transpose (B = A * A^T). The kernel is cholesky.c's loop nest: for each row
# i, A[i][j] -= A[i][k] * A[j][k] (k < j) then /= A[j][j] for j < i, then
# A[i][i] -= A[i][k]^2 (k < i) and A[i][i] = sqrt(A[i][i]); an entry
# accumulates in a local across its k loop. Prints what print_array dumps,
# as one line: A <count> <hash>, the hash being h = h * 31 + bits over the
# lower triangle in row order (see polybench/dump-hash.h). Values are F32
# (PolyBench: double; the expected output is PolyBench's own cholesky.c built
# with DATA_TYPE float).

import Base

# acc - x * a[q]: one step of a dot product, x = a[p] read by mac
def mac.y(+x: F32, acc: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +y) = r
  (a, (acc - x * y : F32))

def mac.x(+q: U32, acc: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +x) = r
  mac.y(x, acc, Array.get(F32, a, q))

def mac(+p: U32, +q: U32, s: Array<F32> & F32) -> Array<F32> & F32:
  (a, acc) = s
  mac.x(q, acc, Array.get(F32, a, p))

# for k < c: acc -= a[p + k] * a[q + k * qs]
def dot(+c: Nat, +p: U32, +q: U32, +qs: U32, s: Array<F32> & F32) -> Array<F32> & F32:
  match c:
    case 0n:
      s
    case 1n+r:
      dot(r, (p + 1 : U32), (q + qs : U32), qs, mac(p, q, s))

# Init
# ----

# for j <= i: A[i][j] = (DATA_TYPE)(-j % n) / n + 1
def init.lo(+c: Nat, +at: U32, +j: U32, +nf: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init.lo(r, (at + 1 : U32), (j + 1 : U32), nf,
        Array.set(F32, a, at, (F32.neg(U32.to_f32(j)) / nf + 1.0 : F32)))

# for j > i: A[i][j] = 0
def init.hi(+c: Nat, +at: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init.hi(r, (at + 1 : U32), Array.set(F32, a, at, 0.0))

def init.rows(+c: Nat, +i: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      +row = (i * n : U32)
      b = init.hi(U32.to_nat((n - i - 1 : U32)), (row + i + 1 : U32),
        init.lo(U32.to_nat((i + 1 : U32)), row, 0, U32.to_f32(n), a))
      init.rows(r, (i + 1 : U32), n, Array.set(F32, b, (row + i : U32), 1.0))

# acc + a[p] * a[q]
def madd.y(+x: F32, acc: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +y) = r
  (a, (acc + x * y : F32))

def madd.x(+q: U32, acc: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +x) = r
  madd.y(x, acc, Array.get(F32, a, q))

def madd(+p: U32, +q: U32, s: Array<F32> & F32) -> Array<F32> & F32:
  (a, acc) = s
  madd.x(q, acc, Array.get(F32, a, p))

# sum over t < c of a[p + t] * a[q + t], from 0, t ascending
def gram(+c: Nat, +p: U32, +q: U32, s: Array<F32> & F32) -> Array<F32> & F32:
  match c:
    case 0n:
      s
    case 1n+r:
      gram(r, (p + 1 : U32), (q + 1 : U32), madd(p, q, s))

type AB is Type:
  AB{a: Array<F32>, b: Array<F32>}

def gram.put(+at: U32, b: Array<F32>, s: Array<F32> & F32) -> AB:
  (a, v) = s
  AB{a, Array.set(F32, b, at, v)}

# B[r][s] for s < c: B[r][s] += A[r][t] * A[s][t] for t = 0 .. n - 1, in
# init_array's order of additions
def gram.row(+c: Nat, +r: U32, +s: U32, +n: U32, st: AB) -> AB:
  match c:
    case 0n:
      st
    case 1n+k:
      AB{a, b} = st
      gram.row(k, r, (s + 1 : U32), n,
        gram.put((r * n + s : U32), b, gram(U32.to_nat(n), (r * n : U32), (s * n : U32), (a, 0.0))))

def gram.rows(+c: Nat, +r: U32, +n: U32, st: AB) -> AB:
  match c:
    case 0n:
      st
    case 1n+k:
      gram.rows(k, (r + 1 : U32), n, gram.row(U32.to_nat(n), r, 0, n, st))

# init_array copies B back into A; the port keeps B as the matrix
def init.fin(st: AB) -> Array<F32>:
  AB{a, b} = st
  b

def init(+n: U32, +d: Nat) -> Array<F32>:
  a = init.rows(U32.to_nat(n), 0, n, Array.new(F32, d, 0.0))
  init.fin(gram.rows(U32.to_nat(n), 0, n, AB{a, Array.new(F32, d, 0.0)}))

# Kernel
# ------

def lo.div(+ij: U32, acc: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +d) = r
  Array.set(F32, a, ij, (acc / d : F32))

def lo.fin(+ij: U32, +jj: U32, s: Array<F32> & F32) -> Array<F32>:
  (a, acc) = s
  lo.div(ij, acc, Array.get(F32, a, jj))

# for j < i: A[i][j] -= A[i][k] * A[j][k] (k < j); A[i][j] /= A[j][j]
def lo.row(+c: Nat, +i: U32, +j: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      +ij = (i * n + j : U32)
      lo.row(r, i, (j + 1 : U32), n,
        lo.fin(ij, (j * n + j : U32), dot(U32.to_nat(j), (i * n : U32), (j * n : U32), 1, Array.get(F32, a, ij))))

def diag.fin(+ii: U32, s: Array<F32> & F32) -> Array<F32>:
  (a, acc) = s
  Array.set(F32, a, ii, F32.sqrt(acc))

# A[i][i] -= A[i][k] * A[i][k] (k < i); A[i][i] = sqrt(A[i][i])
def diag(+i: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  +ii = (i * n + i : U32)
  diag.fin(ii, dot(U32.to_nat(i), (i * n : U32), (i * n : U32), 1, Array.get(F32, a, ii)))

def kernel(+c: Nat, +i: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      kernel(r, (i + 1 : U32), n, diag(i, n, lo.row(U32.to_nat(i), i, 0, n, a)))

# Output
# ------

def hash.row(+c: Nat, +at: U32, +h: U32, r: Array<F32> & F32) -> Array<F32> & U32:
  match c:
    case 0n:
      (a, +x) = r
      (a, (h * 31 + F32.bits(x) : U32))
    case 1n+k:
      (a, +x) = r
      hash.row(k, (at + 1 : U32), (h * 31 + F32.bits(x) : U32), Array.get(F32, a, (at + 1 : U32)))

def hash.next(+c: Nat, +i: U32, +n: U32, r: Array<F32> & U32) -> U32:
  match c:
    case 0n:
      (a, +h) = r
      h
    case 1n+k:
      (a, +h) = r
      +at = (i * n : U32)
      hash.next(k, (i + 1 : U32), n, hash.row(U32.to_nat(i), at, h, Array.get(F32, a, at)))

# h = h * 31 + bits over the lower triangle (j <= i), in row order, as
# print_array dumps it
def hash(+n: U32, a: Array<F32>) -> U32:
  hash.next(U32.to_nat(n), 0, n, (a, 0))

def depth(+m: U32) -> Nat:
  1n+U32.log2((m - 1 : U32))

def run(+n: U32) -> String:
  +m = (n * n : U32)
  "A " ++ U32.show((n * (n + 1) / 2 : U32)) ++ " " ++ U32.show(hash(n, kernel(U32.to_nat(n), 0, n, init(n, depth(m)))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(1000n, List.length(&1, String, args)))))
