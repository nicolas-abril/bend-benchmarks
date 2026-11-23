# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
#
# mapfold: 300,000 rows of 64 words (times the number of command-line words);
# per row, Base's List.map and List.filter, each folded by List.foldl. Their
# lambdas are ~ template arguments, which must be closed, so no closure is
# built: the control, which closure elimination should leave as it is.

import Base

# row r of k words: (r * 7 + j * 13) mod 1000
def row(k: Nat, +r: U32, +j: U32) -> List<&2, U32>:
  match k:
    case 0n:
      []
    case 1n+p:
      ((r * 7 + j * 13) % 1000 : U32) <> row(p, r, (j + 1 : U32))

# the same row, as a list of Type
def row1(k: Nat, +r: U32, +j: U32) -> List<U32>:
  match k:
    case 0n:
      []
    case 1n+p:
      ((r * 7 + j * 13) % 1000 : U32) <> row1(p, r, (j + 1 : U32))

# per row: the words tripled plus one (List.map) and the words below 600
# (List.filter), each summed with a rolling mix (List.foldl); the lambdas
# are Base's ~ template arguments, closed, so each call is its own copy
# already
def run(n: Nat, +r: U32, acc: U32) -> U32:
  match n:
    case 0n:
      acc
    case 1n+p:
      run(p, (r + 1 : U32), (acc .^. List.foldl(~&1, ~U32, ~U32, ~(s => x => (s * 31 + x : U32)), List.map(~U32, ~U32, ~(x => (3 * x + 1 : U32)), row1(64n, r, 0)), r) .^. List.foldl(~&2, ~U32, ~U32, ~(s => x => (s * 17 + x : U32)), List.filter(~U32, ~(x => U32.is_lt(x, 600)), row(64n, r, 0)), 0) : U32))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(U32.show(run(Nat.mul(300000n, List.length(&1, String, args)), 0, 0)))
