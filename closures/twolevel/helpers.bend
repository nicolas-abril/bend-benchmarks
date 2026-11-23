# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
#
# twolevel: n = 30,000,000 hashed points (times the number of command-line
# words), each located in a grid by locate, which hands a lambda on to cell,
# which calls it once with the cell and the offsets; the lambda captures the
# accumulator, a seed and the index. Prints the folded checksum.
# helpers.bend: the same with the fold's state passed down as parameters.

import Base

# mpllib's Util.hash32
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

# A 2D point and a grid cell
type P is Data:
  P{x: U32, y: U32}

# the cell of a point and its offset inside the cell, folded into acc
def cell(p: P, +size: U32, +seed: U32, +i: U32, acc: U32) -> U32:
  match p:
    case P{+x, +y}:
      +c = (x / size * 1024 + y / size : U32)
      +dx = (x % size : U32)
      +dy = (y % size : U32)
      ((acc * 33 : U32) .^. (c * seed + dx * dy + i : U32) : U32)

# point i, scaled into the world box, handed on to cell
def locate(+i: U32, +w: U32, +size: U32, +seed: U32, acc: U32) -> U32:
  +h = hash(i)
  cell(P{(U32.and(h, 65535) % w : U32), (U32.shrn(h, 16n) % w : U32)}, size, seed, i, acc)

# folds every point's weighted cell into acc, the fold's state passed down
# through the two defs as parameters
def run(n: Nat, +i: U32, +w: U32, +size: U32, +seed: U32, acc: U32) -> U32:
  match n:
    case 0n:
      acc
    case 1n+p:
      run(p, (i + 1 : U32), w, size, seed, locate(i, w, size, seed, acc))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(U32.show(run(Nat.mul(30000000n, List.length(&1, String, args)), 0, 60000, 37, 2654435761, 7)))
