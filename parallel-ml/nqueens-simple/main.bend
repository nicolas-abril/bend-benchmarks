# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/nqueens-simple/main.sml;
# deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# nqueens-simple: counts the placements of n queens on an n x n board, n = 13
# times the number of command-line words, by main.sml's version 1 (the one it
# runs without -do-gran-control): no granularity control. The board is the
# list of queens placed so far, (row, column) pairs; search i queens sums
# do_column j over the columns of row i with sum (lo, hi, f), which splits the
# range at its middle and runs both halves in parallel down to single columns,
# at every row. A column no queen threatens (same row, column or diagonal)
# recurses on the next row. Prints N, the do-gran-control flag and the count.
# The board list is shared, read only, by the lanes.

import Base

type Q is Data:
  Q{x: U32, y: U32}

# queen_is_threatened (i, j) b: List.exists; hit: whether the queen before the head threatens
def thr(b: List<&2, Q>, hit: Bool, +i: U32, +j: U32) -> Bool:
  match b hit:
    case Nil{} h:
      h
    case Con{_, _} True{}:
      True{}
    case Con{Q{+x, +y}, q} False{}:
      thr(q, U32.is_eq(i, x) || U32.is_eq(j, y) || U32.is_eq((i - j : U32), (x - y : U32)) || U32.is_eq((i + j : U32), (x + y : U32)), i, j)

# search i queens, d = n - i rows left
@unsafe
def search(+d: Nat, +n: U32, +i: U32, +b: List<&2, Q>) -> U32:
  match d:
    case 0n:
      1
    case 1n+p:
      sum(0, n, p, n, i, b)

# do_column j = if queen_is_threatened (i, j) b then 0 else search (i+1) ((i,j)::b)
@unsafe
def col(+p: Nat, +n: U32, +i: U32, +j: U32, +b: List<&2, Q>) -> U32:
  col.at(thr(b, False{}, i, j), p, n, i, j, b)

@unsafe
def col.at(t: Bool, +p: Nat, +n: U32, +i: U32, +j: U32, +b: List<&2, Q>) -> U32:
  match t:
    case True{}:
      0
    case False{}:
      search(p, n, (i + 1 : U32), Q{i, j} <> b)

# sum (lo, hi, do_column)
@unsafe
def sum(+lo: U32, +hi: U32, +p: Nat, +n: U32, +i: U32, +b: List<&2, Q>) -> U32:
  sum.at(U32.cmp((hi - lo : U32), 1), lo, hi, p, n, i, b)

@unsafe
def sum.at(c: Cmp, +lo: U32, +hi: U32, +p: Nat, +n: U32, +i: U32, +b: List<&2, Q>) -> U32:
  match c:
    case LT{}:
      0
    case EQ{}:
      col(p, n, i, lo, b)
    case GT{}:
      +mid = (lo + (hi - lo) / 2 : U32)
      l r = sum(lo, mid, p, n, i, b) sum(mid, hi, p, n, i, b)
      (l + r : U32)

def run(+n: Nat) -> String:
  "N " ++ Nat.show(n) ++ "\ndo-gran-control? no\nresult " ++ U32.show(search(n, U32.from_nat(n), 0, []))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(13n, List.length(&1, String, args))))
