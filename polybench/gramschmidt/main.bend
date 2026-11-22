# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/solvers/gramschmidt/gramschmidt.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# gramschmidt: QR decomposition by modified Gram-Schmidt, A m x n into Q m x n
# and R n x n; m = 1000 and n = 1200 (PolyBench's LARGE), each times the number
# of command-line words (1 with no arguments). For each column k: R[k][k] is
# the norm of A's column k, Q's column k is A's divided by it, and for every
# later column j, R[k][j] = Q[:,k] . A[:,j] and A[:,j] -= Q[:,k] R[k][j], as
# gramschmidt.c does; the sums accumulate from 0 in locals. The data is
# init_array's. Prints what print_array dumps, as two lines: R <count> <hash>
# and Q <count> <hash>, the hash being h = h * 31 + bits over the values in row
# order (see polybench/dump-hash.h). Values are F32 (PolyBench: double; the
# expected output is PolyBench's own gramschmidt.c built with DATA_TYPE float).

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

type G is Type:
  G{a: Array<F32>, q: Array<F32>, r: Array<F32>}

type QA is Type:
  QA{q: Array<F32>, a: Array<F32>}

# Init
# ----

# A[i][j] = (((DATA_TYPE) ((i*j) % m) / m )*100) + 10 (fill passes m)
def init.a(+i: U32, +j: U32, +m: U32) -> F32:
  (U32.to_f32((i * j % m : U32)) / U32.to_f32(m) * 100.0 + 10.0 : F32)

# Kernel
# ------

def sq.at(acc: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +x) = r
  (a, (acc + x * x : F32))

# nrm += A[i][k] * A[i][k] down column k
def sq(+c: Nat, +at: U32, +n: U32, s: Array<F32> & F32) -> Array<F32> & F32:
  match c:
    case 0n:
      s
    case 1n+k:
      (a, acc) = s
      sq(k, (at + n : U32), n, sq.at(acc, Array.get(F32, a, at)))

def qcol.put(+at: U32, +d: F32, q: Array<F32>, r: Array<F32> & F32) -> Array<F32> & Array<F32>:
  (a, +x) = r
  (a, Array.set(F32, q, at, (x / d : F32)))

# Q[i][k] = A[i][k] / R[k][k] down column k
def qcol(+c: Nat, +at: U32, +n: U32, +d: F32, s: Array<F32> & Array<F32>) -> Array<F32> & Array<F32>:
  match c:
    case 0n:
      s
    case 1n+k:
      (a, q) = s
      qcol(k, (at + n : U32), n, d, qcol.put(at, d, q, Array.get(F32, a, at)))

def rdot.a(+qv: F32, q: Array<F32>, acc: F32, r: Array<F32> & F32) -> QA & F32:
  (a, +av) = r
  (QA{q, a}, (acc + qv * av : F32))

def rdot.q(+pa: U32, a: Array<F32>, acc: F32, r: Array<F32> & F32) -> QA & F32:
  (q, +qv) = r
  rdot.a(qv, q, acc, Array.get(F32, a, pa))

# R[k][j] += Q[i][k] * A[i][j] down the columns
def rdot(+c: Nat, +pq: U32, +pa: U32, +n: U32, s: QA & F32) -> QA & F32:
  match c:
    case 0n:
      s
    case 1n+k:
      (qa, acc) = s
      QA{q, a} = qa
      rdot(k, (pq + n : U32), (pa + n : U32), n, rdot.q(pa, a, acc, Array.get(F32, q, pq)))

def aupd.a(+pa: U32, +qv: F32, +rkj: F32, q: Array<F32>, r: Array<F32> & F32) -> QA:
  (a, +av) = r
  QA{q, Array.set(F32, a, pa, (av - qv * rkj : F32))}

def aupd.q(+pa: U32, +rkj: F32, a: Array<F32>, r: Array<F32> & F32) -> QA:
  (q, +qv) = r
  aupd.a(pa, qv, rkj, q, Array.get(F32, a, pa))

# A[i][j] = A[i][j] - Q[i][k] * R[k][j] down the columns
def aupd(+c: Nat, +pq: U32, +pa: U32, +n: U32, +rkj: F32, s: QA) -> QA:
  match c:
    case 0n:
      s
    case 1n+k:
      QA{q, a} = s
      aupd(k, (pq + n : U32), (pa + n : U32), n, rkj, aupd.q(pa, rkj, a, Array.get(F32, q, pq)))

def jcol.fin(r: Array<F32>, s: QA) -> G:
  QA{q, a} = s
  G{a, q, r}

def jcol.put(+k: U32, +j: U32, +m: U32, +n: U32, r: Array<F32>, s: QA & F32) -> G:
  (qa, +rkj) = s
  jcol.fin(Array.set(F32, r, (k * n + j : U32), rkj), aupd(U32.to_nat(m), k, j, n, rkj, qa))

# for j > k: R[k][j] = Q[:,k] . A[:,j]; A[:,j] -= Q[:,k] * R[k][j]
def js(+c: Nat, +k: U32, +j: U32, +m: U32, +n: U32, st: G) -> G:
  match c:
    case 0n:
      st
    case 1n+i:
      G{a, q, r} = st
      js(i, k, (j + 1 : U32), m, n, jcol.put(k, j, m, n, r, rdot(U32.to_nat(m), k, j, n, (QA{q, a}, 0.0))))

def kstep.q(+k: U32, +m: U32, +n: U32, r: Array<F32>, s: Array<F32> & Array<F32>) -> G:
  (a, q) = s
  js(U32.to_nat((n - k - 1 : U32)), k, (k + 1 : U32), m, n, G{a, q, r})

def kstep.norm(+k: U32, +m: U32, +n: U32, q: Array<F32>, r: Array<F32>, s: Array<F32> & F32) -> G:
  (a, +nrm) = s
  +d = F32.sqrt(nrm)
  kstep.q(k, m, n, Array.set(F32, r, (k * n + k : U32), d), qcol(U32.to_nat(m), k, n, d, (a, q)))

def ks(+c: Nat, +k: U32, +m: U32, +n: U32, st: G) -> G:
  match c:
    case 0n:
      st
    case 1n+i:
      G{a, q, r} = st
      ks(i, (k + 1 : U32), m, n, kstep.norm(k, m, n, q, r, sq(U32.to_nat(m), k, n, (a, 0.0))))

def out(+m: U32, +n: U32, st: G) -> String:
  G{a, q, r} = st
  dump("R", (n * n : U32), r) ++ "\n" ++ dump("Q", (m * n : U32), q)

def run(+k: Nat) -> String:
  +m = U32.from_nat(Nat.mul(1000n, k))
  +n = U32.from_nat(Nat.mul(1200n, k))
  a = fill(~init.a, U32.to_nat(m), 0, n, m, Array.new(F32, depth((m * n : U32)), 0.0))
  out(m, n, ks(U32.to_nat(n), 0, m, n, G{a, Array.new(F32, depth((m * n : U32)), 0.0), Array.new(F32, depth((n * n : U32)), 0.0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
