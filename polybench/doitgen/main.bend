# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/kernels/doitgen/doitgen.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# doitgen: the multiresolution analysis kernel, for each (r, q):
# sum[p] = sum over s of A[r][q][s] * C4[s][p], then A[r][q][p] = sum[p], with
# A nr x nq x np and C4 np x np; nr, nq, np = 250, 220, 270 (PolyBench's EXTRALARGE),
# each times the number of command-line words (1 with no arguments). Each
# sum[p] accumulates from 0 in a local, in doitgen.c's order. The data is
# init_array's. Prints what print_array dumps, as one line: A <count> <hash>,
# the hash being h = h * 31 + bits over the values in order (see
# polybench/dump-hash.h). Values are F32 (PolyBench: double; the expected
# output is PolyBench's own doitgen.c built with DATA_TYPE float).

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

# Products
# --------

type XY is Type:
  XY{x: Array<F32>, y: Array<F32>}

def pdot.y(~f: @acc:F32 -> @+u:F32 -> @+v:F32 -> F32, +u: F32, x: Array<F32>, acc: F32, r: Array<F32> & F32) -> XY & F32:
  (y, +v) = r
  (XY{x, y}, f(acc, u, v))

def pdot.x(~f: @acc:F32 -> @+u:F32 -> @+v:F32 -> F32, +q: U32, y: Array<F32>, acc: F32, r: Array<F32> & F32) -> XY & F32:
  (x, +u) = r
  pdot.y(~f, u, x, acc, Array.get(F32, y, q))

# acc = f(acc, x[p + k], y[q + k * sy]) for k < c
def pdot(~f: @acc:F32 -> @+u:F32 -> @+v:F32 -> F32, +c: Nat, +p: U32, +q: U32, +sy: U32, s: XY & F32) -> XY & F32:
  match c:
    case 0n:
      s
    case 1n+r:
      (xy, acc) = s
      XY{x, y} = xy
      pdot(~f, r, (p + 1 : U32), (q + sy : U32), sy, pdot.x(~f, q, y, acc, Array.get(F32, x, p)))


# acc += x * y
def acc.xy(acc: F32, +u: F32, +v: F32) -> F32:
  (acc + u * v : F32)

type St is Type:
  St{a: Array<F32>, c4: Array<F32>, sum: Array<F32>}

# Init
# ----

# A[i][j][k] = (DATA_TYPE) ((i*j + k)%np) / np, row (i, j) of a nq-wide plane
def init.a.row(+c: Nat, +at: U32, +ij: U32, +k: U32, +np: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init.a.row(r, (at + 1 : U32), ij, (k + 1 : U32), np,
        Array.set(F32, a, at, (U32.to_f32(((ij + k) % np : U32)) / U32.to_f32(np) : F32)))

def init.a.plane(+c: Nat, +i: U32, +j: U32, +nq: U32, +np: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init.a.plane(r, i, (j + 1 : U32), nq, np, init.a.row(U32.to_nat(np), ((i * nq + j) * np : U32), (i * j : U32), 0, np, a))

def init.a(+c: Nat, +i: U32, +nq: U32, +np: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init.a(r, (i + 1 : U32), nq, np, init.a.plane(U32.to_nat(nq), i, 0, nq, np, a))

# C4[i][j] = (DATA_TYPE) (i*j % np) / np
def init.c4(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32((i * j % n : U32)) / U32.to_f32(n) : F32)

# Kernel
# ------

def sum.put(+p: U32, sum: Array<F32>, s: XY & F32) -> St:
  (xy, +v) = s
  XY{a, c4} = xy
  St{a, c4, Array.set(F32, sum, p, v)}

# sum[p] = sum over s of A[r][q][s] * C4[s][p], for p < c
def sums(+c: Nat, +at: U32, +p: U32, +np: U32, st: St) -> St:
  match c:
    case 0n:
      st
    case 1n+k:
      St{a, c4, sum} = st
      sums(k, at, (p + 1 : U32), np, sum.put(p, sum, pdot(~acc.xy, U32.to_nat(np), at, p, np, (XY{a, c4}, 0.0))))

def back.put(+at: U32, a: Array<F32>, c4: Array<F32>, r: Array<F32> & F32) -> St:
  (sum, +v) = r
  St{Array.set(F32, a, at, v), c4, sum}

# A[r][q][p] = sum[p], for p < c
def back(+c: Nat, +at: U32, +p: U32, st: St) -> St:
  match c:
    case 0n:
      st
    case 1n+k:
      St{a, c4, sum} = st
      back(k, (at + 1 : U32), (p + 1 : U32), back.put(at, a, c4, Array.get(F32, sum, p)))

def qs(+c: Nat, +at: U32, +np: U32, st: St) -> St:
  match c:
    case 0n:
      st
    case 1n+k:
      qs(k, (at + np : U32), np, back(U32.to_nat(np), at, 0, sums(U32.to_nat(np), at, 0, np, st)))

def out(+m: U32, st: St) -> String:
  St{a, c4, sum} = st
  dump("A", m, a)

def run(+k: Nat) -> String:
  +nr = U32.from_nat(Nat.mul(250n, k))
  +nq = U32.from_nat(Nat.mul(220n, k))
  +np = U32.from_nat(Nat.mul(270n, k))
  +m = (nr * nq * np : U32)
  a = init.a(U32.to_nat(nr), 0, nq, np, Array.new(F32, depth(m), 0.0))
  c4 = fill(~init.c4, U32.to_nat(np), 0, np, np, Array.new(F32, depth((np * np : U32)), 0.0))
  out(m, qs(U32.to_nat((nr * nq : U32)), 0, np, St{a, c4, Array.new(F32, depth(np), 0.0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
