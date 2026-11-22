# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, stencils/jacobi-1d/jacobi-1d.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# jacobi-1d: the 1-D Jacobi stencil over two vectors of n points for tsteps
# steps, n = 40000 and tsteps = 40000, each times the number of command-line
# words (1 with no arguments): B[i] = 0.33333 * (A[i-1] + A[i] + A[i+1]) for
# the inner points, then A from B the same way, as jacobi-1d.c does. A sweep
# carries the three-point window in locals and reads one new point per cell.
# The data is init_array's: A[i] = (i + 2) / n, B[i] = (i + 3) / n. Prints what
# print_array dumps, as one line: A <count> <hash>, the hash being
# h = h * 31 + bits over the values (see polybench/dump-hash.h). Values are F32
# and so is the constant 0.33333, which jacobi-1d.c writes as a double (see
# polybench/README.md).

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

# A[i] = ((DATA_TYPE) i + 2) / n, B[i] = ((DATA_TYPE) i + 3) / n (fill passes
# the index as j)
def init.a(+i: U32, +j: U32, +n: U32) -> F32:
  ((U32.to_f32(j) + 2.0) / U32.to_f32(n) : F32)

def init.b(+i: U32, +j: U32, +n: U32) -> F32:
  ((U32.to_f32(j) + 3.0) / U32.to_f32(n) : F32)

# Kernel
# ------

# the source, the destination and the window: src[i-1] and src[i]
type W is Type:
  W{src: Array<F32>, dst: Array<F32>, x0: F32, x1: F32}

def cell(+i: U32, +x0: F32, +x1: F32, dst: Array<F32>, r: Array<F32> & F32) -> W:
  (src, +x2) = r
  W{src, Array.set(F32, dst, i, (0.33333 * (x0 + x1 + x2) : F32)), x1, x2}

# dst[i] = 0.33333 * (src[i-1] + src[i] + src[i+1]) for c points from i
def sweep(+c: Nat, +i: U32, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+k:
      W{src, dst, +x0, +x1} = w
      sweep(k, (i + 1 : U32), cell(i, x0, x1, dst, Array.get(F32, src, (i + 1 : U32))))

def pass.x1(+n: U32, +x0: F32, dst: Array<F32>, r: Array<F32> & F32) -> W:
  (src, +x1) = r
  sweep(U32.to_nat((n - 2 : U32)), 1, W{src, dst, x0, x1})

def pass(+n: U32, dst: Array<F32>, r: Array<F32> & F32) -> W:
  (src, +x0) = r
  pass.x1(n, x0, dst, Array.get(F32, src, 1))

# pass hands back (src, dst): after A from B, that is (B, A)
def swap(w: W) -> W:
  W{b, a, x0, x1} = w
  W{a, b, x0, x1}

# a step: B from A, then A from B (w holds A, B)
def step.ba(+n: U32, w: W) -> W:
  W{a, b, x0, x1} = w
  swap(pass(n, a, Array.get(F32, b, 0)))

def steps(+c: Nat, +n: U32, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+k:
      W{a, b, x0, x1} = w
      steps(k, n, step.ba(n, pass(n, b, Array.get(F32, a, 0))))

def out(+n: U32, w: W) -> String:
  W{a, b, x0, x1} = w
  dump("A", n, a)

def run(+k: Nat) -> String:
  +n = U32.from_nat(Nat.mul(40000n, k))
  a = fill(~init.a, 1n, 0, n, n, Array.new(F32, depth(n), 0.0))
  b = fill(~init.b, 1n, 0, n, n, Array.new(F32, depth(n), 0.0))
  out(n, steps(Nat.mul(40000n, k), n, W{a, b, 0.0, 0.0}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
