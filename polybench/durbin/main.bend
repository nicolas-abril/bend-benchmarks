# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/solvers/durbin/durbin.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# durbin: the Levinson-Durbin recursion for a Toeplitz system, n = 40000 times
# the number of command-line words (1 with no arguments); r[i] = n + 1 - i.
# For k = 1 .. n - 1: beta = (1 - alpha^2) beta; sum = sum over i < k of
# r[k - i - 1] y[i]; alpha = -(r[k] + sum) / beta; z[i] = y[i] +
# alpha y[k - i - 1] for i < k; y[i] = z[i]; y[k] = alpha, as durbin.c does.
# Prints what print_array dumps, as one line: y <count> <hash>, the hash being
# h = h * 31 + bits over the values (see polybench/dump-hash.h). Values are F32
# (PolyBench: double; the expected output is PolyBench's own durbin.c built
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

type D is Type:
  D{r: Array<F32>, y: Array<F32>, z: Array<F32>}

# Init
# ----

# r[i] = (n+1-i)
def init.r(+i: U32, +j: U32, +n: U32) -> F32:
  U32.to_f32((n + 1 - j : U32))

# Kernel
# ------

def sum.y(+ri: F32, r: Array<F32>, z: Array<F32>, acc: F32, q: Array<F32> & F32) -> D & F32:
  (y, +yi) = q
  (D{r, y, z}, (acc + ri * yi : F32))

def sum.r(+i: U32, y: Array<F32>, z: Array<F32>, acc: F32, q: Array<F32> & F32) -> D & F32:
  (r, +ri) = q
  sum.y(ri, r, z, acc, Array.get(F32, y, i))

# sum += r[k-i-1] * y[i] for i < c (p = k - i - 1)
def sum(+c: Nat, +p: U32, +i: U32, s: D & F32) -> D & F32:
  match c:
    case 0n:
      s
    case 1n+n:
      (d, acc) = s
      D{r, y, z} = d
      sum(n, (p - 1 : U32), (i + 1 : U32), sum.r(i, y, z, acc, Array.get(F32, r, p)))

def zs.b(+i: U32, +alpha: F32, +yi: F32, r: Array<F32>, z: Array<F32>, q: Array<F32> & F32) -> D:
  (y, +yp) = q
  D{r, y, Array.set(F32, z, i, (yi + alpha * yp : F32))}

def zs.a(+i: U32, +p: U32, +alpha: F32, r: Array<F32>, z: Array<F32>, q: Array<F32> & F32) -> D:
  (y, +yi) = q
  zs.b(i, alpha, yi, r, z, Array.get(F32, y, p))

# z[i] = y[i] + alpha * y[k-i-1] for i < c
def zs(+c: Nat, +p: U32, +i: U32, +alpha: F32, d: D) -> D:
  match c:
    case 0n:
      d
    case 1n+n:
      D{r, y, z} = d
      zs(n, (p - 1 : U32), (i + 1 : U32), alpha, zs.a(i, p, alpha, r, z, Array.get(F32, y, i)))

def copy.at(+i: U32, r: Array<F32>, y: Array<F32>, q: Array<F32> & F32) -> D:
  (z, +zi) = q
  D{r, Array.set(F32, y, i, zi), z}

# y[i] = z[i] for i < c
def copy(+c: Nat, +i: U32, d: D) -> D:
  match c:
    case 0n:
      d
    case 1n+n:
      D{r, y, z} = d
      copy(n, (i + 1 : U32), copy.at(i, r, y, Array.get(F32, z, i)))

type St is Type:
  St{d: D, alpha: F32, beta: F32}

def step.fin(+k: U32, +alpha: F32, +beta: F32, d: D) -> St:
  D{r, y, z} = d
  St{D{r, Array.set(F32, y, k, alpha), z}, alpha, beta}

def step.alpha(+k: U32, +beta: F32, +sum: F32, y: Array<F32>, z: Array<F32>, q: Array<F32> & F32) -> St:
  (r, +rk) = q
  +alpha = (F32.neg((rk + sum : F32)) / beta : F32)
  +c = U32.to_nat(k)
  step.fin(k, alpha, beta, copy(c, 0, zs(c, (k - 1 : U32), 0, alpha, D{r, y, z})))

def step.sum(+k: U32, +beta: F32, s: D & F32) -> St:
  (d, +acc) = s
  D{r, y, z} = d
  step.alpha(k, beta, acc, y, z, Array.get(F32, r, k))

def steps(+c: Nat, +k: U32, st: St) -> St:
  match c:
    case 0n:
      st
    case 1n+n:
      St{d, +alpha, +beta} = st
      +b = ((1.0 - alpha * alpha) * beta : F32)
      steps(n, (k + 1 : U32), step.sum(k, b, sum(U32.to_nat(k), (k - 1 : U32), 0, (d, 0.0))))

# y[0] = -r[0]; beta = 1; alpha = -r[0]
def start(+n: U32, z: Array<F32>, y: Array<F32>, q: Array<F32> & F32) -> St:
  (r, +r0) = q
  steps(U32.to_nat((n - 1 : U32)), 1, St{D{r, Array.set(F32, y, 0, F32.neg(r0)), z}, F32.neg(r0), 1.0})

def out(+n: U32, st: St) -> String:
  St{d, alpha, beta} = st
  D{r, y, z} = d
  dump("y", n, y)

def run(+k: Nat) -> String:
  +n = U32.from_nat(Nat.mul(40000n, k))
  r = fill(~init.r, 1n, 0, n, n, Array.new(F32, depth(n), 0.0))
  out(n, start(n, Array.new(F32, depth(n), 0.0), Array.new(F32, depth(n), 0.0), Array.get(F32, r, 0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
