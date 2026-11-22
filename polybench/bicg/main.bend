# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/kernels/bicg/bicg.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# bicg: the BiCG sub-kernel, s = A^T r and q = A p, A n x m; n = 8400 and
# m = 7600 (four times PolyBench's LARGE in each dimension), each times the
# number of command-line words (1 with no arguments). For each row i, along
# j: s[j] = s[j] + r[i] * A[i][j] and q = q + A[i][j] * p[j] from 0, as
# bicg.c does. The data is init_array's. Prints what print_array dumps, as
# two lines: s <count> <hash> and q <count> <hash>, the hash being
# h = h * 31 + bits over the values (see polybench/dump-hash.h). Values are
# F32 (PolyBench: double; the expected output is PolyBench's own bicg.c built
# with DATA_TYPE float).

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
  M{a: Array<F32>, p: Array<F32>, r: Array<F32>, s: Array<F32>, q: Array<F32>}

# Init
# ----

# A[i][j] = (DATA_TYPE) (i*(j+1) % n)/n
def init.a(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32((i * (j + 1) % n : U32)) / U32.to_f32(n) : F32)

# p[i] = (DATA_TYPE)(i % m) / m, r[i] = (DATA_TYPE)(i % n) / n (fill passes
# the index as j)
def init.v(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32((j % n : U32)) / U32.to_f32(n) : F32)

# Kernel
# ------

def step.p(+aij: F32, a: Array<F32>, r: Array<F32>, s: Array<F32>, q: Array<F32>, acc: F32, rp: Array<F32> & F32) -> M & F32:
  (p, +pj) = rp
  (M{a, p, r, s, q}, (acc + aij * pj : F32))

def step.s(+j: U32, +ri: F32, +aij: F32, a: Array<F32>, p: Array<F32>, r: Array<F32>, q: Array<F32>, acc: F32, rs: Array<F32> & F32) -> M & F32:
  (s, +sj) = rs
  step.p(aij, a, r, Array.set(F32, s, j, (sj + ri * aij : F32)), q, acc, Array.get(F32, p, j))

def step.a(+j: U32, +ri: F32, p: Array<F32>, r: Array<F32>, s: Array<F32>, q: Array<F32>, acc: F32, ra: Array<F32> & F32) -> M & F32:
  (a, +aij) = ra
  step.s(j, ri, aij, a, p, r, q, acc, Array.get(F32, s, j))

# s[j] = s[j] + r[i] * A[i][j]; q[i] = q[i] + A[i][j] * p[j], along row i
def row(+c: Nat, +at: U32, +j: U32, +ri: F32, st: M & F32) -> M & F32:
  match c:
    case 0n:
      st
    case 1n+k:
      (m, acc) = st
      M{a, p, r, s, q} = m
      row(k, (at + 1 : U32), (j + 1 : U32), ri, step.a(j, ri, p, r, s, q, acc, Array.get(F32, a, at)))

def row.fin(+i: U32, st: M & F32) -> M:
  (m, +acc) = st
  M{a, p, r, s, q} = m
  M{a, p, r, s, Array.set(F32, q, i, acc)}

def row.start(+i: U32, +mm: U32, a: Array<F32>, p: Array<F32>, s: Array<F32>, q: Array<F32>, rr: Array<F32> & F32) -> M:
  (r, +ri) = rr
  row.fin(i, row(U32.to_nat(mm), (i * mm : U32), 0, ri, (M{a, p, r, s, q}, 0.0)))

def rows(+c: Nat, +i: U32, +mm: U32, m: M) -> M:
  match c:
    case 0n:
      m
    case 1n+k:
      M{a, p, r, s, q} = m
      rows(k, (i + 1 : U32), mm, row.start(i, mm, a, p, s, q, Array.get(F32, r, i)))

def out(+n: U32, +mm: U32, m: M) -> String:
  M{a, p, r, s, q} = m
  dump("s", mm, s) ++ "\n" ++ dump("q", n, q)

def run(+k: Nat) -> String:
  +n = U32.from_nat(Nat.mul(8400n, k))
  +mm = U32.from_nat(Nat.mul(7600n, k))
  a = fill(~init.a, U32.to_nat(n), 0, mm, n, Array.new(F32, depth((n * mm : U32)), 0.0))
  p = fill(~init.v, 1n, 0, mm, mm, Array.new(F32, depth(mm), 0.0))
  r = fill(~init.v, 1n, 0, n, n, Array.new(F32, depth(n), 0.0))
  out(n, mm, rows(U32.to_nat(n), 0, mm, M{a, p, r, Array.new(F32, depth(mm), 0.0), Array.new(F32, depth(n), 0.0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
