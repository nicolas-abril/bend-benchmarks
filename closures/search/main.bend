# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
#
# search: 400,000 rows of 48 hashed words (times the number of command-line
# words); per row, Base's List.any, List.all and List.find with closed lambda
# predicates. Base goes on to the rest of the list through a lambda passed to
# List.any.if (and the others), a closure per element. Prints the three counts.
# helpers.bend: the same searches as plain recursions.

import Base

# mpllib's Util.hash32
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

# row r: k words hash(r * 64 + j) mod 1000
def row(k: Nat, +r: U32, +j: U32) -> List<&2, U32>:
  match k:
    case 0n:
      []
    case 1n+p:
      (hash((r * 64 + j : U32)) % 1000 : U32) <> row(p, r, (j + 1 : U32))

def has7(x: U32) -> Bool:
  U32.is_eq(U32.mod(x, 100), 7)

def small(x: U32) -> Bool:
  U32.is_lt(x, 990)

def found(m: Maybe<&2, U32>) -> U32:
  match m:
    case None{}:
      0
    case Some{+v}:
      (v + 1 : U32)

# per row: does a word end in 07, are all words below 990, the first word
# over 900. Base's List.any, List.all and List.find go on to the rest of the
# list through a lambda (List.any.if and the others)
def scan(n: Nat, +r: U32, +hits: U32, +alls: U32, +sum: U32) -> String:
  match n:
    case 0n:
      "any " ++ U32.show(hits) ++ "\nall " ++ U32.show(alls) ++ "\nfind " ++ U32.show(sum)
    case 1n+p:
      +xs = row(48n, r, 0)
      scan(p, (r + 1 : U32), (hits + Bool.to_u32(List.any(~&2, ~U32, ~has7, xs)) : U32), (alls + Bool.to_u32(List.all(~&2, ~U32, ~small, xs)) : U32), (sum + found(List.find(~U32, ~(x => U32.is_gt(x, 900)), xs)) : U32))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(scan(Nat.mul(400000n, List.length(&1, String, args)), 0, 0, 0, 0))
