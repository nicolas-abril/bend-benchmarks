# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/solvers/trisolv/trisolv.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# trisolv: forward substitution with a lower triangular n x n matrix L,
# n = 8000 times the number of command-line words (1 with no arguments):
# x[i] = (b[i] - sum over j < i of L[i][j] x[j]) / L[i][i], the running value
# in a local, as trisolv.c does. The data is init_array's: b[i] = i and
# L[i][j] = (i + n - j + 1) * 2 / n. Prints what print_array dumps, as one
# line: x <count> <hash>, the hash being h = h * 31 + bits over the values
# (see polybench/dump-hash.h). Values are F32 (PolyBench: double; the expected
# output is PolyBench's own trisolv.c built with DATA_TYPE float).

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

type LX is Type:
  LX{l: Array<F32>, x: Array<F32>}

# Init
# ----

# L[i][j] = (DATA_TYPE) (i+n-j+1)*2/n for j <= i; the C leaves the upper
# triangle unset (it is never read), Bend's array holds 0 there
def init.l.row(+c: Nat, +at: U32, +i: U32, +j: U32, +n: U32, l: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      l
    case 1n+r:
      init.l.row(r, (at + 1 : U32), i, (j + 1 : U32), n,
        Array.set(F32, l, at, (U32.to_f32((i + n - j + 1 : U32)) * 2.0 / U32.to_f32(n) : F32)))

def init.l(+c: Nat, +i: U32, +n: U32, l: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      l
    case 1n+r:
      init.l(r, (i + 1 : U32), n, init.l.row(U32.to_nat((i + 1 : U32)), (i * n : U32), i, 0, n, l))

# Kernel
# ------

def sub.x(+lij: F32, l: Array<F32>, acc: F32, r: Array<F32> & F32) -> LX & F32:
  (x, +xj) = r
  (LX{l, x}, (acc - lij * xj : F32))

def sub.l(+j: U32, x: Array<F32>, acc: F32, r: Array<F32> & F32) -> LX & F32:
  (l, +lij) = r
  sub.x(lij, l, acc, Array.get(F32, x, j))

# x[i] -= L[i][j] * x[j] for j < c
def sub(+c: Nat, +at: U32, +j: U32, s: LX & F32) -> LX & F32:
  match c:
    case 0n:
      s
    case 1n+r:
      (lx, acc) = s
      LX{l, x} = lx
      sub(r, (at + 1 : U32), (j + 1 : U32), sub.l(j, x, acc, Array.get(F32, l, at)))

def row.div(+i: U32, +acc: F32, x: Array<F32>, r: Array<F32> & F32) -> LX:
  (l, +d) = r
  LX{l, Array.set(F32, x, i, (acc / d : F32))}

def row.fin(+i: U32, +ii: U32, s: LX & F32) -> LX:
  (lx, +acc) = s
  LX{l, x} = lx
  row.div(i, acc, x, Array.get(F32, l, ii))

# x[i] = b[i] = i; x[i] -= L[i][j] * x[j] (j < i); x[i] = x[i] / L[i][i]
def rows(+c: Nat, +i: U32, +n: U32, s: LX) -> LX:
  match c:
    case 0n:
      s
    case 1n+r:
      rows(r, (i + 1 : U32), n, row.fin(i, (i * n + i : U32), sub(U32.to_nat(i), (i * n : U32), 0, (s, U32.to_f32(i)))))

def out(+n: U32, s: LX) -> String:
  LX{l, x} = s
  dump("x", n, x)

def run(+k: Nat) -> String:
  +n = U32.from_nat(Nat.mul(8000n, k))
  l = init.l(U32.to_nat(n), 0, n, Array.new(F32, depth((n * n : U32)), 0.0))
  out(n, rows(U32.to_nat(n), 0, n, LX{l, Array.new(F32, depth(n), 0.0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
