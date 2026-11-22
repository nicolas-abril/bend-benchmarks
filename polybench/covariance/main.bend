# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, datamining/covariance/covariance.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# covariance: the m x m covariance matrix of n observations of m variables
# (an n x m data matrix), m = 1200 and n = 1400 (PolyBench's LARGE), each
# times the number of command-line words (1 with no arguments). The column
# means, the data centred, then cov[i][j] = sum over k of data[k][i] *
# data[k][j] / (n - 1) for i <= j, mirrored. The data is init_array's:
# data[i][j] = i * j / m. A sum that the C accumulates in an array element
# accumulates in a local, from 0, in the same order. Prints what print_array
# dumps, as one line: cov <count> <hash>, the hash being h = h * 31 + bits over
# the m * m values in row order (see polybench/dump-hash.h). Values are F32
# (PolyBench: double; the expected output is PolyBench's own covariance.c
# built with DATA_TYPE float).

import Base

type S is Type:
  S{data: Array<F32>, cov: Array<F32>, mean: Array<F32>}

# Column loops over the data
# --------------------------

def sum.at(acc: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +x) = r
  (a, (acc + x : F32))

# acc + a[p] + a[p + step] + ... (c terms)
def sum(+c: Nat, +p: U32, +step: U32, s: Array<F32> & F32) -> Array<F32> & F32:
  match c:
    case 0n:
      s
    case 1n+r:
      (a, acc) = s
      sum(r, (p + step : U32), step, sum.at(acc, Array.get(F32, a, p)))

def dot.y(+x: F32, acc: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +y) = r
  (a, (acc + x * y : F32))

def dot.x(+q: U32, acc: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +x) = r
  dot.y(x, acc, Array.get(F32, a, q))

# acc + a[p] * a[q] + a[p + step] * a[q + step] + ... (c terms)
def dot(+c: Nat, +p: U32, +q: U32, +step: U32, s: Array<F32> & F32) -> Array<F32> & F32:
  match c:
    case 0n:
      s
    case 1n+r:
      (a, acc) = s
      dot(r, (p + step : U32), (q + step : U32), step, dot.x(q, acc, Array.get(F32, a, p)))

# Means and standard deviations
# -----------------------------

def mean.put(+j: U32, +fn: F32, c: Array<F32>, mean: Array<F32>, s: Array<F32> & F32) -> S:
  (data, acc) = s
  S{data, c, Array.set(F32, mean, j, (acc / fn : F32))}

# mean[j] = sum over i of data[i][j], / float_n
def means(+c: Nat, +j: U32, +n: U32, +m: U32, +fn: F32, st: S) -> S:
  match c:
    case 0n:
      st
    case 1n+r:
      S{data, cov, mean} = st
      means(r, (j + 1 : U32), n, m, fn, mean.put(j, fn, cov, mean, sum(U32.to_nat(n), j, m, (data, 0.0))))

# Centre and reduce
# -----------------

def cell.mu(+at: U32, +x: F32, data: Array<F32>, c: Array<F32>, r: Array<F32> & F32) -> S:
  (mean, +mu) = r
  S{Array.set(F32, data, at, (x - mu : F32)), c, mean}

def cell.x(+at: U32, +j: U32, c: Array<F32>, mean: Array<F32>, r: Array<F32> & F32) -> S:
  (data, +x) = r
  cell.mu(at, x, data, c, Array.get(F32, mean, j))

# data[i][j] -= mean[j]
def cell(+at: U32, +j: U32, st: S) -> S:
  S{data, cov, mean} = st
  cell.x(at, j, cov, mean, Array.get(F32, data, at))

def centre.row(+c: Nat, +at: U32, +j: U32, st: S) -> S:
  match c:
    case 0n:
      st
    case 1n+r:
      centre.row(r, (at + 1 : U32), (j + 1 : U32), cell(at, j, st))

def centre(+c: Nat, +i: U32, +m: U32, st: S) -> S:
  match c:
    case 0n:
      st
    case 1n+r:
      centre(r, (i + 1 : U32), m, centre.row(U32.to_nat(m), (i * m : U32), 0, st))

# Covariance matrix
# -----------------

def cov.put(+ij: U32, +ji: U32, +d: F32, c: Array<F32>, mean: Array<F32>, s: Array<F32> & F32) -> S:
  (data, acc) = s
  +v = (acc / d : F32)
  S{data, Array.set(F32, Array.set(F32, c, ij, v), ji, v), mean}

# cov[i][j] = sum over k of data[k][i] * data[k][j], / (float_n - 1);
# cov[j][i] = cov[i][j]
def cov.row(+c: Nat, +i: U32, +j: U32, +n: U32, +m: U32, +d: F32, st: S) -> S:
  match c:
    case 0n:
      st
    case 1n+r:
      S{data, cov, mean} = st
      cov.row(r, i, (j + 1 : U32), n, m, d,
        cov.put((i * m + j : U32), (j * m + i : U32), d, cov, mean, dot(U32.to_nat(n), i, j, m, (data, 0.0))))

def covs(+c: Nat, +i: U32, +n: U32, +m: U32, +d: F32, st: S) -> S:
  match c:
    case 0n:
      st
    case 1n+r:
      covs(r, (i + 1 : U32), n, m, d, cov.row(U32.to_nat((m - i : U32)), i, i, n, m, d, st))

def kernel(+n: U32, +m: U32, +fn: F32, st: S) -> S:
  covs(U32.to_nat(m), 0, n, m, (fn - 1.0 : F32), centre(U32.to_nat(n), 0, m, means(U32.to_nat(m), 0, n, m, fn, st)))

# Init
# ----

# data[i][j] = ((DATA_TYPE) i * j) / M
def init.row(+c: Nat, +at: U32, +i: U32, +j: U32, +fm: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init.row(r, (at + 1 : U32), i, (j + 1 : U32), fm,
        Array.set(F32, a, at, (U32.to_f32(i) * U32.to_f32(j) / fm : F32)))

def init(+c: Nat, +i: U32, +m: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init(r, (i + 1 : U32), m, init.row(U32.to_nat(m), (i * m : U32), i, 0, U32.to_f32(m), a))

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

# h = h * 31 + bits over the first m > 0 values, in order
def hash(+m: U32, a: Array<F32>) -> U32:
  hash.go(U32.to_nat((m - 1 : U32)), 0, 0, Array.get(F32, a, 0))

def depth(+m: U32) -> Nat:
  1n+U32.log2((m - 1 : U32))

def out(+mm: U32, st: S) -> String:
  S{data, cov, mean} = st
  "cov " ++ U32.show(mm) ++ " " ++ U32.show(hash(mm, cov))

def run(+k: Nat) -> String:
  +m = U32.from_nat(Nat.mul(1200n, k))
  +n = U32.from_nat(Nat.mul(1400n, k))
  +mm = (m * m : U32)
  data = init(U32.to_nat(n), 0, m, Array.new(F32, depth((n * m : U32)), 0.0))
  out(mm, kernel(n, m, U32.to_f32(n),
    S{data, Array.new(F32, depth(mm), 0.0), Array.new(F32, depth(m), 0.0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
