# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, medley/floyd-warshall/floyd-warshall.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# floyd-warshall: all-pairs shortest paths over an n x n integer matrix,
# n = 1500 times the number of command-line words (1 with no arguments):
# for every k, i, j: path[i][j] = min(path[i][j], path[i][k] + path[k][j]).
# The matrix is init_array's: path[i][j] = i * j % 7 + 1, or 999 where i + j
# is a multiple of 13, 7 or 11. Values stay below 2000, so U32 holds them as
# the C int does. Prints what print_array dumps, as one line:
# path <count> <hash>, the hash being h = h * 31 + value over the n * n values
# in row order (see polybench/dump-hash.h).

import Base

# Init
# ----

def init.pick(far: Bool, +v: U32) -> U32:
  match far:
    case True{}:
      999
    case False{}:
      v

def init.val(+i: U32, +j: U32) -> U32:
  +s = (i + j : U32)
  init.pick(U32.is_zero((s % 13 : U32)) || U32.is_zero((s % 7 : U32)) || U32.is_zero((s % 11 : U32)),
    (i * j % 7 + 1 : U32))

def init.row(+c: Nat, +at: U32, +i: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init.row(r, (at + 1 : U32), i, (j + 1 : U32), a[at] <- init.val(i, j))

def init(+c: Nat, +i: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+r:
      init(r, (i + 1 : U32), n, init.row(U32.to_nat(n), (i * n : U32), i, 0, a))

# Kernel
# ------

def cell.y(+ij: U32, +ik: U32, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +y) = r
  a[ij] <- U32.min(x, (ik + y : U32))

def cell.x(+ij: U32, +kj: U32, +ik: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  cell.y(ij, ik, x, a[kj])

# path[i][j] = path[i][j] < path[i][k] + path[k][j] ? path[i][j] : path[i][k] + path[k][j]
def cell(+ij: U32, +kj: U32, +ik: U32, a: Array<U32>) -> Array<U32>:
  cell.x(ij, kj, ik, a[ij])

def row(+c: Nat, +ij: U32, +kj: U32, +ik: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+r:
      row(r, (ij + 1 : U32), (kj + 1 : U32), ik, cell(ij, kj, ik, a))

# row i for this k; path[i][k] is read once: iteration k leaves it unchanged
# (path[k][k] >= 0)
def row.start(+i: U32, +k: U32, +n: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +ik) = r
  row(U32.to_nat(n), (i * n : U32), (k * n : U32), ik, a)

def rows(+c: Nat, +i: U32, +k: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+r:
      rows(r, (i + 1 : U32), k, n, row.start(i, k, n, a[(i * n + k : U32)]))

def kernel(+c: Nat, +k: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+r:
      kernel(r, (k + 1 : U32), n, rows(U32.to_nat(n), 0, k, n, a))

# Output
# ------

def hash.go(+c: Nat, +at: U32, +h: U32, r: Array<U32> & U32) -> U32:
  match c:
    case 0n:
      (a, +x) = r
      (h * 31 + x : U32)
    case 1n+k:
      (a, +x) = r
      hash.go(k, (at + 1 : U32), (h * 31 + x : U32), a[(at + 1 : U32)])

# h = h * 31 + value over the first m > 0 values, in order
def hash(+m: U32, a: Array<U32>) -> U32:
  hash.go(U32.to_nat((m - 1 : U32)), 0, 0, a[0])

def depth(+m: U32) -> Nat:
  1n+U32.log2((m - 1 : U32))

def run(+n: U32) -> String:
  +m = (n * n : U32)
  a = init(U32.to_nat(n), 0, n, Array.new(U32, depth(m), 0))
  "path " ++ U32.show(m) ++ " " ++ U32.show(hash(m, kernel(U32.to_nat(n), 0, n, a)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(1500n, List.length(&1, String, args)))))
