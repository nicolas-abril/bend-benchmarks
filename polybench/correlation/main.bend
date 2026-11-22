# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, datamining/correlation/correlation.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# correlation: the m x m correlation matrix of n observations of m variables
# (an n x m data matrix), m = 1200 and n = 1400 (PolyBench's LARGE), each
# times the number of command-line words (1 with no arguments). The column
# means, the column standard deviations (1 where at most 0.1), the data
# centred and scaled by sqrt(n) * stddev, then corr[i][j] = sum over k of
# data[k][i] * data[k][j] for i < j, mirrored, with a unit diagonal. The data
# is init_array's: data[i][j] = (i * j) / m + i. A sum that the C accumulates
# in an array element accumulates in a local, from 0, in the same order.
# Prints what print_array dumps, as one line: corr <count> <hash>, the hash
# being h = h * 31 + bits over the m * m values in row order (see
# polybench/dump-hash.h). Values are F32 (PolyBench: double; the expected
# output is PolyBench's own correlation.c built with DATA_TYPE float).

import Base

type S is Type:
  S{data: Array<F32>, corr: Array<F32>, mean: Array<F32>, sd: Array<F32>}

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

def var.at(+mu: F32, acc: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +x) = r
  (a, (acc + (x - mu) * (x - mu) : F32))

# acc + (a[p] - mu)^2 + (a[p + step] - mu)^2 + ... (c terms)
def var(+c: Nat, +p: U32, +step: U32, +mu: F32, s: Array<F32> & F32) -> Array<F32> & F32:
  match c:
    case 0n:
      s
    case 1n+r:
      (a, acc) = s
      var(r, (p + step : U32), step, mu, var.at(mu, acc, Array.get(F32, a, p)))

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

def mean.put(+j: U32, +fn: F32, c: Array<F32>, mean: Array<F32>, sd: Array<F32>, s: Array<F32> & F32) -> S:
  (data, acc) = s
  S{data, c, Array.set(F32, mean, j, (acc / fn : F32)), sd}

# mean[j] = sum over i of data[i][j], / float_n
def means(+c: Nat, +j: U32, +n: U32, +m: U32, +fn: F32, st: S) -> S:
  match c:
    case 0n:
      st
    case 1n+r:
      S{data, corr, mean, sd} = st
      means(r, (j + 1 : U32), n, m, fn, mean.put(j, fn, corr, mean, sd, sum(U32.to_nat(n), j, m, (data, 0.0))))

def sd.pick(small: Bool, +v: F32) -> F32:
  match small:
    case True{}:
      1.0
    case False{}:
      v

def sd.val(+v: F32) -> F32:
  sd.pick((v <= 0.1 : F32), v)

def sd.put(+j: U32, +fn: F32, c: Array<F32>, mean: Array<F32>, sd: Array<F32>, s: Array<F32> & F32) -> S:
  (data, acc) = s
  S{data, c, mean, Array.set(F32, sd, j, sd.val(F32.sqrt((acc / fn : F32))))}

def sd.col(+j: U32, +n: U32, +m: U32, +fn: F32, data: Array<F32>, c: Array<F32>, sd: Array<F32>, r: Array<F32> & F32) -> S:
  (mean, +mu) = r
  sd.put(j, fn, c, mean, sd, var(U32.to_nat(n), j, m, mu, (data, 0.0)))

# stddev[j] = sqrt(sum over i of (data[i][j] - mean[j])^2 / float_n), or 1
# where that is at most eps = 0.1
def sds(+c: Nat, +j: U32, +n: U32, +m: U32, +fn: F32, st: S) -> S:
  match c:
    case 0n:
      st
    case 1n+r:
      S{data, corr, mean, sd} = st
      sds(r, (j + 1 : U32), n, m, fn, sd.col(j, n, m, fn, data, corr, sd, Array.get(F32, mean, j)))

# Centre and reduce
# -----------------

def cell.sd(+at: U32, +x: F32, +sn: F32, data: Array<F32>, c: Array<F32>, mean: Array<F32>, r: Array<F32> & F32) -> S:
  (sd, +s) = r
  S{Array.set(F32, data, at, (x / (sn * s) : F32)), c, mean, sd}

def cell.mu(+at: U32, +j: U32, +x: F32, +sn: F32, data: Array<F32>, c: Array<F32>, sd: Array<F32>, r: Array<F32> & F32) -> S:
  (mean, +mu) = r
  cell.sd(at, (x - mu : F32), sn, data, c, mean, Array.get(F32, sd, j))

def cell.x(+at: U32, +j: U32, +sn: F32, c: Array<F32>, mean: Array<F32>, sd: Array<F32>, r: Array<F32> & F32) -> S:
  (data, +x) = r
  cell.mu(at, j, x, sn, data, c, sd, Array.get(F32, mean, j))

# data[i][j] -= mean[j]; data[i][j] /= sqrt(float_n) * stddev[j]
def cell(+at: U32, +j: U32, +sn: F32, st: S) -> S:
  S{data, corr, mean, sd} = st
  cell.x(at, j, sn, corr, mean, sd, Array.get(F32, data, at))

def centre.row(+c: Nat, +at: U32, +j: U32, +sn: F32, st: S) -> S:
  match c:
    case 0n:
      st
    case 1n+r:
      centre.row(r, (at + 1 : U32), (j + 1 : U32), sn, cell(at, j, sn, st))

def centre(+c: Nat, +i: U32, +m: U32, +sn: F32, st: S) -> S:
  match c:
    case 0n:
      st
    case 1n+r:
      centre(r, (i + 1 : U32), m, sn, centre.row(U32.to_nat(m), (i * m : U32), 0, sn, st))

# Correlation matrix
# ------------------

def corr.put(+ij: U32, +ji: U32, c: Array<F32>, mean: Array<F32>, sd: Array<F32>, s: Array<F32> & F32) -> S:
  (data, +v) = s
  S{data, Array.set(F32, Array.set(F32, c, ij, v), ji, v), mean, sd}

# corr[i][j] = sum over k of data[k][i] * data[k][j]; corr[j][i] = corr[i][j]
def corr.row(+c: Nat, +i: U32, +j: U32, +n: U32, +m: U32, st: S) -> S:
  match c:
    case 0n:
      st
    case 1n+r:
      S{data, corr, mean, sd} = st
      corr.row(r, i, (j + 1 : U32), n, m,
        corr.put((i * m + j : U32), (j * m + i : U32), corr, mean, sd, dot(U32.to_nat(n), i, j, m, (data, 0.0))))

def corr.diag(+i: U32, +m: U32, st: S) -> S:
  S{data, corr, mean, sd} = st
  S{data, Array.set(F32, corr, (i * m + i : U32), 1.0), mean, sd}

def corrs(+c: Nat, +i: U32, +n: U32, +m: U32, st: S) -> S:
  match c:
    case 0n:
      st
    case 1n+r:
      corrs(r, (i + 1 : U32), n, m,
        corr.row(U32.to_nat((m - i - 1 : U32)), i, (i + 1 : U32), n, m, corr.diag(i, m, st)))

def kernel(+n: U32, +m: U32, +fn: F32, st: S) -> S:
  a = sds(U32.to_nat(m), 0, n, m, fn, means(U32.to_nat(m), 0, n, m, fn, st))
  b = centre(U32.to_nat(n), 0, m, F32.sqrt(fn), a)
  corr.diag((m - 1 : U32), m, corrs(U32.to_nat((m - 1 : U32)), 0, n, m, b))

# Init
# ----

# data[i][j] = (DATA_TYPE)(i * j) / M + i
def init.row(+c: Nat, +at: U32, +i: U32, +j: U32, +fm: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init.row(r, (at + 1 : U32), i, (j + 1 : U32), fm,
        Array.set(F32, a, at, (U32.to_f32((i * j : U32)) / fm + U32.to_f32(i) : F32)))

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
  S{data, corr, mean, sd} = st
  "corr " ++ U32.show(mm) ++ " " ++ U32.show(hash(mm, corr))

def run(+k: Nat) -> String:
  +m = U32.from_nat(Nat.mul(1200n, k))
  +n = U32.from_nat(Nat.mul(1400n, k))
  +mm = (m * m : U32)
  data = init(U32.to_nat(n), 0, m, Array.new(F32, depth((n * m : U32)), 0.0))
  out(mm, kernel(n, m, U32.to_f32(n),
    S{data, Array.new(F32, depth(mm), 0.0), Array.new(F32, depth(m), 0.0), Array.new(F32, depth(m), 0.0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
