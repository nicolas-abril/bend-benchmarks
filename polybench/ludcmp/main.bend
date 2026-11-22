# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/solvers/ludcmp/ludcmp.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# ludcmp: LU decomposition without pivoting of an n x n matrix, then the
# solution of A x = b by forward and back substitution; n = 1000 times the
# number of command-line words (1 with no arguments). The matrix is
# init_array's (the one lu.c builds: a lower triangle times its transpose),
# and b[i] = (i + 1) / n / 2 + 4. The decomposition is lu.c's loop nest with
# the running value w in a local, as ludcmp.c has it; then y[i] = b[i] -
# sum of A[i][j] y[j] (j < i), and x[i] = (y[i] - sum of A[i][j] x[j]
# (j > i)) / A[i][i] from i = n - 1 down. b, y and x are one array, n apart.
# Prints what print_array dumps, as one line: x <count> <hash>, the hash
# being h = h * 31 + bits over the values (see polybench/dump-hash.h). Values
# are F32 (PolyBench: double; the expected output is PolyBench's own
# ludcmp.c built with DATA_TYPE float).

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

# for k < c: acc -= a[p + k] * a[q + k * n]
def dot(+c: Nat, +p: U32, +q: U32, +n: U32, s: Array<F32> & F32) -> Array<F32> & F32:
  match c:
    case 0n:
      s
    case 1n+r:
      dot(r, (p + 1 : U32), (q + n : U32), n, mac(p, q, s))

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

# for j < i: A[i][j] -= A[i][k] * A[k][j] (k < j); A[i][j] /= A[j][j]
def lo.row(+c: Nat, +i: U32, +j: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      +ij = (i * n + j : U32)
      lo.row(r, i, (j + 1 : U32), n,
        lo.fin(ij, (j * n + j : U32), dot(U32.to_nat(j), (i * n : U32), j, n, Array.get(F32, a, ij))))

def up.fin(+ij: U32, s: Array<F32> & F32) -> Array<F32>:
  (a, acc) = s
  Array.set(F32, a, ij, acc)

# for j >= i: A[i][j] -= A[i][k] * A[k][j] (k < i)
def up.row(+c: Nat, +i: U32, +j: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      +ij = (i * n + j : U32)
      up.row(r, i, (j + 1 : U32), n,
        up.fin(ij, dot(U32.to_nat(i), (i * n : U32), j, n, Array.get(F32, a, ij))))

def kernel(+c: Nat, +i: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      kernel(r, (i + 1 : U32), n,
        up.row(U32.to_nat((n - i : U32)), i, i, n, lo.row(U32.to_nat(i), i, 0, n, a)))

# Substitution
# ------------

type AV is Type:
  AV{a: Array<F32>, v: Array<F32>}

def sub.v(+u: F32, a: Array<F32>, acc: F32, r: Array<F32> & F32) -> AV & F32:
  (v, +w) = r
  (AV{a, v}, (acc - u * w : F32))

def sub.a(+q: U32, v: Array<F32>, acc: F32, r: Array<F32> & F32) -> AV & F32:
  (a, +u) = r
  sub.v(u, a, acc, Array.get(F32, v, q))

# acc -= a[p + j] * v[q + j] for j < c
def sub(+c: Nat, +p: U32, +q: U32, s: AV & F32) -> AV & F32:
  match c:
    case 0n:
      s
    case 1n+r:
      (av, acc) = s
      AV{a, v} = av
      sub(r, (p + 1 : U32), (q + 1 : U32), sub.a(q, v, acc, Array.get(F32, a, p)))

def fwd.put(+at: U32, s: AV & F32) -> AV:
  (av, +w) = s
  AV{a, v} = av
  AV{a, Array.set(F32, v, at, w)}

def fwd.at(+i: U32, +n: U32, a: Array<F32>, r: Array<F32> & F32) -> AV:
  (v, +w) = r
  fwd.put((n + i : U32), sub(U32.to_nat(i), (i * n : U32), n, (AV{a, v}, w)))

# y[i] = b[i] - A[i][j] * y[j] over j < i
def fwd(+c: Nat, +i: U32, +n: U32, s: AV) -> AV:
  match c:
    case 0n:
      s
    case 1n+r:
      AV{a, v} = s
      fwd(r, (i + 1 : U32), n, fwd.at(i, n, a, Array.get(F32, v, i)))

def back.div(+at: U32, +w: F32, v: Array<F32>, r: Array<F32> & F32) -> AV:
  (a, +d) = r
  AV{a, Array.set(F32, v, at, (w / d : F32))}

def back.put(+at: U32, +ii: U32, s: AV & F32) -> AV:
  (av, +w) = s
  AV{a, v} = av
  back.div(at, w, v, Array.get(F32, a, ii))

def back.at(+i: U32, +n: U32, a: Array<F32>, r: Array<F32> & F32) -> AV:
  (v, +w) = r
  +j = (i + 1 : U32)
  back.put((n * 2 + i : U32), (i * n + i : U32), sub(U32.to_nat((n - j : U32)), (i * n + j : U32), (n * 2 + j : U32), (AV{a, v}, w)))

# x[i] = (y[i] - A[i][j] * x[j] over j > i) / A[i][i], i from n - 1 down
def back(+c: Nat, +n: U32, s: AV) -> AV:
  match c:
    case 0n:
      s
    case 1n+r:
      AV{a, v} = s
      +i = U32.from_nat(r)
      back(r, n, back.at(i, n, a, Array.get(F32, v, (n + i : U32))))

# b[i] = (i+1)/fn/2.0 + 4
def init.b(+c: Nat, +i: U32, +fn: F32, v: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      v
    case 1n+r:
      init.b(r, (i + 1 : U32), fn, Array.set(F32, v, i, (U32.to_f32((i + 1 : U32)) / fn / 2.0 + 4.0 : F32)))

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

def out(+n: U32, s: AV) -> String:
  AV{a, v} = s
  "x " ++ U32.show(n) ++ " " ++ U32.show(hash.go(U32.to_nat((n - 1 : U32)), (n * 2 : U32), 0, Array.get(F32, v, (n * 2 : U32))))

def depth(+m: U32) -> Nat:
  1n+U32.log2((m - 1 : U32))

def run(+n: U32) -> String:
  +m = (n * n : U32)
  a = kernel(U32.to_nat(n), 0, n, init(n, depth(m)))
  v = init.b(U32.to_nat(n), 0, U32.to_f32(n), Array.new(F32, depth((n * 3 : U32)), 0.0))
  out(n, back(U32.to_nat(n), n, fwd(U32.to_nat(n), 0, n, AV{a, v})))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(1000n, List.length(&1, String, args)))))
