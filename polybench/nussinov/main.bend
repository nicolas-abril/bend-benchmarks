# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, medley/nussinov/nussinov.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# nussinov: Nussinov's RNA folding dynamic program over a sequence of n bases,
# n = 2500 (PolyBench's LARGE) times the number of command-line words (1 with no arguments);
# seq[i] = (i + 1) % 4 (bases 0..3, a match is a pair summing to 3). For i
# from n - 1 down and j > i: table[i][j] is the max of table[i][j - 1],
# table[i + 1][j], table[i + 1][j - 1] (plus a match when i < j - 1) and
# table[i][k] + table[k + 1][j] for i < k < j, as nussinov.c does, the running
# max in a local. Values are U32 (PolyBench: int; they stay below n). Prints
# what print_array dumps, as one line: table <count> <hash>, the hash being
# h = h * 31 + value over the upper triangle (j >= i) in row order (see
# polybench/dump-hash.h).

import Base

# Common
# ------

def depth(+m: U32) -> Nat:
  1n+U32.log2((U32.max(m, 2) - 1 : U32))

def umax.pick(ge: Bool, +a: U32, +b: U32) -> U32:
  match ge:
    case True{}:
      a
    case False{}:
      b

# max_score(s1, s2) = (s1 >= s2) ? s1 : s2
def umax(+a: U32, +b: U32) -> U32:
  umax.pick((a >= b : U32), a, b)

# match(b1, b2) = ((b1 + b2) == 3 ? 1 : 0), seq[i] = (i + 1) % 4
def pair(+i: U32, +j: U32) -> U32:
  Bool.to_u32(U32.is_eq(((i + 1) % 4 + (j + 1) % 4 : U32), 3))

# Kernel
# ------

def k.b(+t: U32, +x: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +y) = r
  (a, umax(t, (x + y : U32)))

def k.a(+kj: U32, +t: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  k.b(t, x, a[kj])

# t = max(t, table[i][k] + table[k+1][j]) for c values of k
def ks(+c: Nat, +ik: U32, +kj: U32, +n: U32, s: Array<U32> & U32) -> Array<U32> & U32:
  match c:
    case 0n:
      s
    case 1n+r:
      (a, +t) = s
      ks(r, (ik + 1 : U32), (kj + n : U32), n, k.a(kj, t, a[ik]))

def cell.put(+ij: U32, s: Array<U32> & U32) -> Array<U32>:
  (a, +t) = s
  a[ij] <- t

def cell.d(+i: U32, +j: U32, +n: U32, +t: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +d) = r
  +ij = (i * n + j : U32)
  +i1 = (i + 1 : U32)
  +u = umax(t, (d + Bool.to_u32((i1 < j : U32)) * pair(i, j) : U32))
  cell.put(ij, ks(U32.to_nat((j - i1 : U32)), (ij - j + i1 : U32), (i1 * n + n + j : U32), n, (a, u)))

def cell.down(+i: U32, +j: U32, +n: U32, +t: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  cell.d(i, j, n, umax(t, x), a[((i + 1) * n + j - 1 : U32)])

def cell.left(+i: U32, +j: U32, +n: U32, +t: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  cell.down(i, j, n, umax(t, x), a[((i + 1) * n + j : U32)])

def cell(+i: U32, +j: U32, +n: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +t) = r
  cell.left(i, j, n, t, a[(i * n + j - 1 : U32)])

def cols(+c: Nat, +i: U32, +j: U32, +n: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+r:
      cols(r, i, (j + 1 : U32), n, cell(i, j, n, a[(i * n + j : U32)]))

# rows i from n - 1 down to 0
def rows(+c: Nat, +n: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+r:
      +i = U32.from_nat(r)
      rows(r, n, cols(U32.to_nat((n - i - 1 : U32)), i, (i + 1 : U32), n, a))

# Output
# ------

def hash.row(+c: Nat, +at: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, +x) = r
      (a, (h * 31 + x : U32))
    case 1n+k:
      (a, +x) = r
      hash.row(k, (at + 1 : U32), (h * 31 + x : U32), a[(at + 1 : U32)])

def hash.rows(+c: Nat, +i: U32, +n: U32, r: Array<U32> & U32) -> U32:
  match c:
    case 0n:
      (a, +h) = r
      h
    case 1n+k:
      (a, +h) = r
      +at = (i * n + i : U32)
      hash.rows(k, (i + 1 : U32), n, hash.row(U32.to_nat((n - i - 1 : U32)), at, h, a[at]))

def run(+k: Nat) -> String:
  +n = U32.from_nat(Nat.mul(2500n, k))
  a = rows(U32.to_nat(n), n, Array.new(U32, depth((n * n : U32)), 0))
  "table " ++ U32.show((n * (n + 1) / 2 : U32)) ++ " " ++ U32.show(hash.rows(U32.to_nat(n), 0, n, (a, 0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
