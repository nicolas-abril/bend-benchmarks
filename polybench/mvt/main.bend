# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/kernels/mvt/mvt.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# mvt: matrix-vector products and transpose, x1 = x1 + A y1 and x2 = x2 + A^T y2,
# A n x n; n = 8000 (twice PolyBench's EXTRALARGE) times the number of
# command-line words (1 with no arguments). x1[i] accumulates A[i][j] * y1[j]
# and x2[i] accumulates A[j][i] * y2[j] over j, in locals, in mvt.c's order.
# The data is init_array's. Prints what print_array dumps, as two lines:
# x1 <count> <hash> and x2 <count> <hash>, the hash being h = h * 31 + bits
# over the values (see polybench/dump-hash.h). Values are F32 (PolyBench:
# double; the expected output is PolyBench's own mvt.c built with DATA_TYPE
# float).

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
  St{a: Array<F32>, x1: Array<F32>, x2: Array<F32>, y1: Array<F32>, y2: Array<F32>}

# Init
# ----

# A[i][j] = (DATA_TYPE) (i*j % n) / n
def init.a(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32((i * j % n : U32)) / U32.to_f32(n) : F32)

# x1[i], x2[i], y_1[i], y_2[i] = (DATA_TYPE) ((i + 0, 1, 3, 4) % n) / n; fill
# passes the index as j
def init.v(+o: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32(((j + o) % n : U32)) / U32.to_f32(n) : F32)

def init.x1(+i: U32, +j: U32, +n: U32) -> F32:
  init.v(0, j, n)

def init.x2(+i: U32, +j: U32, +n: U32) -> F32:
  init.v(1, j, n)

def init.y1(+i: U32, +j: U32, +n: U32) -> F32:
  init.v(3, j, n)

def init.y2(+i: U32, +j: U32, +n: U32) -> F32:
  init.v(4, j, n)

# Kernel
# ------

def x1.put(+i: U32, x1: Array<F32>, x2: Array<F32>, y2: Array<F32>, s: XY & F32) -> St:
  (xy, +v) = s
  XY{a, y1} = xy
  St{a, Array.set(F32, x1, i, v), x2, y1, y2}

def x1.at(+i: U32, +n: U32, a: Array<F32>, x2: Array<F32>, y1: Array<F32>, y2: Array<F32>, r: Array<F32> & F32) -> St:
  (x1, +acc) = r
  x1.put(i, x1, x2, y2, pdot(~acc.xy, U32.to_nat(n), (i * n : U32), 0, 1, (XY{a, y1}, acc)))

# x1[i] = x1[i] + A[i][j] * y_1[j] over j
def x1s(+c: Nat, +i: U32, +n: U32, s: St) -> St:
  match c:
    case 0n:
      s
    case 1n+r:
      St{a, x1, x2, y1, y2} = s
      x1s(r, (i + 1 : U32), n, x1.at(i, n, a, x2, y1, y2, Array.get(F32, x1, i)))

def x2.put(+i: U32, x1: Array<F32>, x2: Array<F32>, y1: Array<F32>, s: XY & F32) -> St:
  (xy, +v) = s
  XY{y2, a} = xy
  St{a, x1, Array.set(F32, x2, i, v), y1, y2}

def x2.at(+i: U32, +n: U32, a: Array<F32>, x1: Array<F32>, y1: Array<F32>, y2: Array<F32>, r: Array<F32> & F32) -> St:
  (x2, +acc) = r
  x2.put(i, x1, x2, y1, pdot(~acc.xy, U32.to_nat(n), 0, i, n, (XY{y2, a}, acc)))

# x2[i] = x2[i] + A[j][i] * y_2[j] over j (the product as y_2[j] * A[j][i]:
# the same value)
def x2s(+c: Nat, +i: U32, +n: U32, s: St) -> St:
  match c:
    case 0n:
      s
    case 1n+r:
      St{a, x1, x2, y1, y2} = s
      x2s(r, (i + 1 : U32), n, x2.at(i, n, a, x1, y1, y2, Array.get(F32, x2, i)))

def out(+n: U32, s: St) -> String:
  St{a, x1, x2, y1, y2} = s
  dump("x1", n, x1) ++ "\n" ++ dump("x2", n, x2)

def run(+k: Nat) -> String:
  +n = U32.from_nat(Nat.mul(8000n, k))
  a = fill(~init.a, U32.to_nat(n), 0, n, n, Array.new(F32, depth((n * n : U32)), 0.0))
  x1 = fill(~init.x1, 1n, 0, n, n, Array.new(F32, depth(n), 0.0))
  x2 = fill(~init.x2, 1n, 0, n, n, Array.new(F32, depth(n), 0.0))
  y1 = fill(~init.y1, 1n, 0, n, n, Array.new(F32, depth(n), 0.0))
  y2 = fill(~init.y2, 1n, 0, n, n, Array.new(F32, depth(n), 0.0))
  out(n, x2s(U32.to_nat(n), 0, n, x1s(U32.to_nat(n), 0, n, St{a, x1, x2, y1, y2})))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
