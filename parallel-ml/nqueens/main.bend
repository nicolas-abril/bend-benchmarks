# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/nqueens/nqueens.sml,
# with the reduce of MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/
# FuncSequence.sml; deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# nqueens: counts the placements of n queens on an n x n board, n = 13 times
# the number of command-line words. The board is the list of queens placed so
# far, (row, column) pairs; search i b tries every column j of row i that no
# queen of b threatens (same row, column or diagonal). In the first three rows
# the columns are summed by FuncSequence.reduce, a parallel halving of the
# range [0, n); from row 3 on by a sequential left fold (FuncSequence.iterate).
# Prints N and the count. The board list is shared, read only, by the lanes.

import Base

type Q is Data:
  Q{x: U32, y: U32}

# threatened (i, j) b; hit: whether the queen before the head already threatens
def thr(b: List<&2, Q>, hit: Bool, +i: U32, +j: U32) -> Bool:
  match b hit:
    case Nil{} h:
      h
    case Con{_, _} True{}:
      True{}
    case Con{Q{+x, +y}, q} False{}:
      thr(q, U32.is_eq(i, x) || U32.is_eq(j, y) || U32.is_eq((i - j : U32), (x - y : U32)) || U32.is_eq((i + j : U32), (x + y : U32)), i, j)

# search i b, d = n - i rows left
@unsafe
def search(+d: Nat, +n: U32, +i: U32, +b: List<&2, Q>) -> U32:
  match d:
    case 0n:
      1
    case 1n+p:
      search.at(U32.is_ge(i, 3), p, n, i, b)

@unsafe
def search.at(seq: Bool, +p: Nat, +n: U32, +i: U32, +b: List<&2, Q>) -> U32:
  match seq:
    case True{}:
      iter(U32.to_nat(n), p, n, i, 0, b, 0)
    case False{}:
      red(0, n, p, n, i, b)

# tryCol j = if threatened (i, j) b then 0 else search (i+1) ((i,j)::b)
@unsafe
def try(+p: Nat, +n: U32, +i: U32, +j: U32, +b: List<&2, Q>) -> U32:
  try.at(thr(b, False{}, i, j), p, n, i, j, b)

@unsafe
def try.at(t: Bool, +p: Nat, +n: U32, +i: U32, +j: U32, +b: List<&2, Q>) -> U32:
  match t:
    case True{}:
      0
    case False{}:
      search(p, n, (i + 1 : U32), Q{i, j} <> b)

# Seq.iterate op+ 0 (Seq.tabulate tryCol n): a left fold over j = 0 .. n-1
@unsafe
def iter(+k: Nat, +p: Nat, +n: U32, +i: U32, +j: U32, +b: List<&2, Q>, +acc: U32) -> U32:
  match k:
    case 0n:
      acc
    case 1n+q:
      iter(q, p, n, i, (j + 1 : U32), b, (acc + try(p, n, i, j, b) : U32))

# Seq.reduce op+ 0 (Seq.tabulate tryCol n) over the columns [lo, lo + k)
@unsafe
def red(+lo: U32, +k: U32, +p: Nat, +n: U32, +i: U32, +b: List<&2, Q>) -> U32:
  red.at(U32.cmp(k, 1), lo, k, p, n, i, b)

@unsafe
def red.at(c: Cmp, +lo: U32, +k: U32, +p: Nat, +n: U32, +i: U32, +b: List<&2, Q>) -> U32:
  match c:
    case LT{}:
      0
    case EQ{}:
      try(p, n, i, lo, b)
    case GT{}:
      +h = U32.shr(k)
      l r = red(lo, h, p, n, i, b) red((lo + h : U32), (k - h : U32), p, n, i, b)
      (l + r : U32)

def run(+n: Nat) -> String:
  "N " ++ Nat.show(n) ++ "\nresult " ++ U32.show(search(n, U32.from_nat(n), 0, []))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(13n, List.length(&1, String, args))))
