# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, stencils/heat-3d/heat-3d.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# heat-3d: the 3-D heat equation stencil over two n x n x n grids for tsteps
# steps, n = 120 and tsteps = 500 (PolyBench's LARGE), each times the number
# of command-line words (1 with no arguments): for the inner points,
# B = 0.125 (A[i+1] - 2 A + A[i-1]) + 0.125 (A[j+1] - 2 A + A[j-1]) +
# 0.125 (A[k+1] - 2 A + A[k-1]) + A, in heat-3d.c's order, then A from B the
# same way. A sweep carries A[k-1] and A[k] in locals and reads five new
# points per cell. The data is init_array's: A = B = (i + j + (n - k)) * 10 / n.
# Prints what print_array dumps, as one line: A <count> <hash>, the hash being
# h = h * 31 + bits over the values in order (see polybench/dump-hash.h).
# Values are F32 (PolyBench: double; the expected output is PolyBench's own
# heat-3d.c built with DATA_TYPE float).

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

# Init
# ----

# A[i][j][k] = (DATA_TYPE) (i + j + (n-k))* 10 / (n), over planes i of n x n
def init.row(+c: Nat, +at: U32, +ij: U32, +k: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init.row(r, (at + 1 : U32), ij, (k + 1 : U32), n,
        Array.set(F32, a, at, (U32.to_f32((ij + (n - k) : U32)) * 10.0 / U32.to_f32(n) : F32)))

def init.plane(+c: Nat, +i: U32, +j: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init.plane(r, i, (j + 1 : U32), n, init.row(U32.to_nat(n), ((i * n + j) * n : U32), (i + j : U32), 0, n, a))

def init(+c: Nat, +i: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init(r, (i + 1 : U32), n, init.plane(U32.to_nat(n), i, 0, n, a))

# Kernel
# ------

# the source, the destination and the window: src at k - 1 and at k
type W is Type:
  W{src: Array<F32>, dst: Array<F32>, x0: F32, x1: F32}

def heat(+c: F32, +ip: F32, +im: F32, +jp: F32, +jm: F32, +kp: F32, +km: F32) -> F32:
  (0.125 * (ip - 2.0 * c + im) + 0.125 * (jp - 2.0 * c + jm) + 0.125 * (kp - 2.0 * c + km) + c : F32)

def cell.jm(+at: U32, +x0: F32, +x1: F32, +x2: F32, +ip: F32, +im: F32, +jp: F32, dst: Array<F32>, r: Array<F32> & F32) -> W:
  (src, +jm) = r
  W{src, Array.set(F32, dst, at, heat(x1, ip, im, jp, jm, x2, x0)), x1, x2}

def cell.jp(+at: U32, +n: U32, +x0: F32, +x1: F32, +x2: F32, +ip: F32, +im: F32, dst: Array<F32>, r: Array<F32> & F32) -> W:
  (src, +jp) = r
  cell.jm(at, x0, x1, x2, ip, im, jp, dst, Array.get(F32, src, (at - n : U32)))

def cell.im(+at: U32, +n: U32, +x0: F32, +x1: F32, +x2: F32, +ip: F32, dst: Array<F32>, r: Array<F32> & F32) -> W:
  (src, +im) = r
  cell.jp(at, n, x0, x1, x2, ip, im, dst, Array.get(F32, src, (at + n : U32)))

def cell.ip(+at: U32, +n: U32, +nn: U32, +x0: F32, +x1: F32, +x2: F32, dst: Array<F32>, r: Array<F32> & F32) -> W:
  (src, +ip) = r
  cell.im(at, n, x0, x1, x2, ip, dst, Array.get(F32, src, (at - nn : U32)))

def cell(+at: U32, +n: U32, +nn: U32, +x0: F32, +x1: F32, dst: Array<F32>, r: Array<F32> & F32) -> W:
  (src, +x2) = r
  cell.ip(at, n, nn, x0, x1, x2, dst, Array.get(F32, src, (at + nn : U32)))

# c points of a row from at
def sweep(+c: Nat, +at: U32, +n: U32, +nn: U32, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+k:
      W{src, dst, +x0, +x1} = w
      sweep(k, (at + 1 : U32), n, nn, cell(at, n, nn, x0, x1, dst, Array.get(F32, src, (at + 1 : U32))))

def row.x1(+at: U32, +n: U32, +nn: U32, +x0: F32, dst: Array<F32>, r: Array<F32> & F32) -> W:
  (src, +x1) = r
  sweep(U32.to_nat((n - 2 : U32)), (at + 1 : U32), n, nn, W{src, dst, x0, x1})

def row(+at: U32, +n: U32, +nn: U32, dst: Array<F32>, r: Array<F32> & F32) -> W:
  (src, +x0) = r
  row.x1(at, n, nn, x0, dst, Array.get(F32, src, (at + 1 : U32)))

# rows j = 1 .. n - 2 of plane i
def rows(+c: Nat, +at: U32, +n: U32, +nn: U32, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+k:
      W{src, dst, x0, x1} = w
      rows(k, (at + n : U32), n, nn, row(at, n, nn, dst, Array.get(F32, src, at)))

# planes i = 1 .. n - 2
def planes(+c: Nat, +at: U32, +n: U32, +nn: U32, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+k:
      planes(k, (at + nn : U32), n, nn, rows(U32.to_nat((n - 2 : U32)), (at + n : U32), n, nn, w))

def pass(+n: U32, w: W) -> W:
  +nn = (n * n : U32)
  planes(U32.to_nat((n - 2 : U32)), nn, n, nn, w)

# pass hands back (src, dst): after A from B, that is (B, A)
def swap(w: W) -> W:
  W{b, a, x0, x1} = w
  W{a, b, x0, x1}

def steps(+c: Nat, +n: U32, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+k:
      steps(k, n, swap(pass(n, swap(pass(n, w)))))

def out(+m: U32, w: W) -> String:
  W{a, b, x0, x1} = w
  dump("A", m, a)

def run(+k: Nat) -> String:
  +n = U32.from_nat(Nat.mul(120n, k))
  +m = (n * n * n : U32)
  a = init(U32.to_nat(n), 0, n, Array.new(F32, depth(m), 0.0))
  b = init(U32.to_nat(n), 0, n, Array.new(F32, depth(m), 0.0))
  out(m, steps(Nat.mul(500n, k), n, W{a, b, 0.0, 0.0}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
