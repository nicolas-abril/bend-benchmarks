# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/blas/gemver/gemver.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# gemver: vector multiplication and matrix addition over an n x n matrix,
# n = 11000 (PolyBench's EXTRALARGE is 4000) times the number of command-line words
# (1 with no arguments); alpha = 1.5, beta = 1.2. A += u1 v1^T + u2 v2^T;
# x += beta A^T y; x += z; w += alpha A x, each in gemver.c's loop order. The
# data is init_array's. The eight vectors live in one array, n apart (u1, v1,
# u2, v2, w, x, y, z). A sum that the C accumulates in x[i] or w[i]
# accumulates in a local, in the same order. Prints what print_array dumps,
# as one line: w <count> <hash>, the hash being h = h * 31 + bits over the
# values (see polybench/dump-hash.h). Values are F32 (PolyBench: double; the
# expected output is PolyBench's own gemver.c built with DATA_TYPE float).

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

# The matrix and the vectors: v holds u1, v1, u2, v2, w, x, y, z, n apart.
type AV is Type:
  AV{a: Array<F32>, v: Array<F32>}

# Init
# ----

# A[i][j] = (DATA_TYPE) (i*j % n) / n
def init.a(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32((i * j % n : U32)) / U32.to_f32(n) : F32)

# u1[i] = i; u2[i], v1[i], v2[i], y[i], z[i] = ((i+1)/fn) / 2.0, 4.0, 6.0,
# 8.0, 9.0 (j is i here: fill passes the segment as i); x and w stay 0
def init.u1(+s: U32, +i: U32, +n: U32) -> F32:
  U32.to_f32(i)

def init.u2(+s: U32, +i: U32, +n: U32) -> F32:
  (U32.to_f32((i + 1 : U32)) / U32.to_f32(n) / 2.0 : F32)

def init.v1(+s: U32, +i: U32, +n: U32) -> F32:
  (U32.to_f32((i + 1 : U32)) / U32.to_f32(n) / 4.0 : F32)

def init.v2(+s: U32, +i: U32, +n: U32) -> F32:
  (U32.to_f32((i + 1 : U32)) / U32.to_f32(n) / 6.0 : F32)

def init.y(+s: U32, +i: U32, +n: U32) -> F32:
  (U32.to_f32((i + 1 : U32)) / U32.to_f32(n) / 8.0 : F32)

def init.z(+s: U32, +i: U32, +n: U32) -> F32:
  (U32.to_f32((i + 1 : U32)) / U32.to_f32(n) / 9.0 : F32)

def init.vs(+n: U32, v: Array<F32>) -> Array<F32>:
  v1 = fill(~init.v1, 1n, 1, n, n, fill(~init.u1, 1n, 0, n, n, v))
  v2 = fill(~init.v2, 1n, 3, n, n, fill(~init.u2, 1n, 2, n, n, v1))
  fill(~init.z, 1n, 7, n, n, fill(~init.y, 1n, 6, n, n, v2))

# Kernel
# ------

# a[at] + x * v[p] + y * v[q]
def k1.v2(+at: U32, +x: F32, +y: F32, +s: F32, a: Array<F32>, r: Array<F32> & F32) -> AV:
  (v, +v2) = r
  AV{Array.set(F32, a, at, (s + y * v2 : F32)), v}

def k1.v1(+at: U32, +q: U32, +x: F32, +y: F32, +aij: F32, a: Array<F32>, r: Array<F32> & F32) -> AV:
  (v, +v1) = r
  k1.v2(at, x, y, (aij + x * v1 : F32), a, Array.get(F32, v, q))

def k1.a(+at: U32, +p: U32, +q: U32, +x: F32, +y: F32, v: Array<F32>, r: Array<F32> & F32) -> AV:
  (a, +aij) = r
  k1.v1(at, q, x, y, aij, a, Array.get(F32, v, p))

# A[i][j] = A[i][j] + u1[i] * v1[j] + u2[i] * v2[j] along row i
def k1.row(+c: Nat, +at: U32, +p: U32, +q: U32, +x: F32, +y: F32, st: AV) -> AV:
  match c:
    case 0n:
      st
    case 1n+r:
      AV{a, v} = st
      k1.row(r, (at + 1 : U32), (p + 1 : U32), (q + 1 : U32), x, y, k1.a(at, p, q, x, y, v, Array.get(F32, a, at)))

def k1.u2(+i: U32, +n: U32, +x: F32, a: Array<F32>, r: Array<F32> & F32) -> AV:
  (v, +y) = r
  k1.row(U32.to_nat(n), (i * n : U32), n, (n * 3 : U32), x, y, AV{a, v})

def k1.u1(+i: U32, +n: U32, a: Array<F32>, r: Array<F32> & F32) -> AV:
  (v, +x) = r
  k1.u2(i, n, x, a, Array.get(F32, v, (n * 2 + i : U32)))

def k1(+c: Nat, +i: U32, +n: U32, st: AV) -> AV:
  match c:
    case 0n:
      st
    case 1n+r:
      AV{a, v} = st
      k1(r, (i + 1 : U32), n, k1.u1(i, n, a, Array.get(F32, v, i)))

type AVF is Type:
  AVF{a: Array<F32>, v: Array<F32>, acc: F32}

def mv.v(+c: F32, +x: F32, a: Array<F32>, acc: F32, r: Array<F32> & F32) -> AVF:
  (v, +y) = r
  AVF{a, v, (acc + c * x * y : F32)}

def mv.a(+q: U32, +c: F32, v: Array<F32>, acc: F32, r: Array<F32> & F32) -> AVF:
  (a, +x) = r
  mv.v(c, x, a, acc, Array.get(F32, v, q))

# acc + c * a[p] * v[q] for cnt steps, p by ps, q by 1
def mv(+cnt: Nat, +p: U32, +ps: U32, +q: U32, +c: F32, st: AVF) -> AVF:
  match cnt:
    case 0n:
      st
    case 1n+r:
      AVF{a, v, acc} = st
      mv(r, (p + ps : U32), ps, (q + 1 : U32), c, mv.a(q, c, v, acc, Array.get(F32, a, p)))

def mv.put(+at: U32, st: AVF) -> AV:
  AVF{a, v, acc} = st
  AV{a, Array.set(F32, v, at, acc)}

def mv.start(+cnt: Nat, +at: U32, +p: U32, +ps: U32, +q: U32, +c: F32, a: Array<F32>, r: Array<F32> & F32) -> AV:
  (v, acc) = r
  mv.put(at, mv(cnt, p, ps, q, c, AVF{a, v, acc}))

# x[i] = x[i] + beta * A[j][i] * y[j] over j
def k2(+c: Nat, +i: U32, +n: U32, st: AV) -> AV:
  match c:
    case 0n:
      st
    case 1n+r:
      AV{a, v} = st
      +at = (n * 5 + i : U32)
      k2(r, (i + 1 : U32), n, mv.start(U32.to_nat(n), at, i, n, (n * 6 : U32), 1.2, a, Array.get(F32, v, at)))

def k3.z(+at: U32, +x: F32, r: Array<F32> & F32) -> Array<F32>:
  (v, +z) = r
  Array.set(F32, v, at, (x + z : F32))

def k3.x(+at: U32, +n: U32, r: Array<F32> & F32) -> Array<F32>:
  (v, +x) = r
  k3.z(at, x, Array.get(F32, v, (at + n * 2 : U32)))

# x[i] = x[i] + z[i]
def k3(+c: Nat, +at: U32, +n: U32, v: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      v
    case 1n+r:
      k3(r, (at + 1 : U32), n, k3.x(at, n, Array.get(F32, v, at)))

# w[i] = w[i] + alpha * A[i][j] * x[j] over j
def k4(+c: Nat, +i: U32, +n: U32, st: AV) -> AV:
  match c:
    case 0n:
      st
    case 1n+r:
      AV{a, v} = st
      +at = (n * 4 + i : U32)
      k4(r, (i + 1 : U32), n, mv.start(U32.to_nat(n), at, (i * n : U32), 1, (n * 5 : U32), 1.5, a, Array.get(F32, v, at)))

def k34(+n: U32, st: AV) -> AV:
  AV{a, v} = st
  k4(U32.to_nat(n), 0, n, AV{a, k3(U32.to_nat(n), (n * 5 : U32), n, v)})

def kernel(+n: U32, st: AV) -> AV:
  k34(n, k2(U32.to_nat(n), 0, n, k1(U32.to_nat(n), 0, n, st)))

def out(+n: U32, st: AV) -> String:
  AV{a, v} = st
  dump.at("w", (n * 4 : U32), n, v)

def run(+k: Nat) -> String:
  +n = U32.from_nat(Nat.mul(11000n, k))
  a = fill(~init.a, U32.to_nat(n), 0, n, n, Array.new(F32, depth((n * n : U32)), 0.0))
  v = init.vs(n, Array.new(F32, depth((n * 8 : U32)), 0.0))
  out(n, kernel(n, AV{a, v}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
