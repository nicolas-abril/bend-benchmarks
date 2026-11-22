# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of benchmarksgame-team/benchmarksgame @ 40296663ed,
# public/download/benchmarksgame-sourcecode.zip, binarytrees/binarytrees.gcc
# (Kevin Carson's C program); deviations in clbg/README.md.
# Licence: BSD-3-Clause (LICENSES/benchmarksgame-BSD-3-Clause, for the program it ports).
#
# binary-trees: build and check a stretch tree of depth N + 1, keep a tree
# of depth N alive, and for d = 4, 6, ..., N build and check 2^(N - d + 4)
# perfect binary trees of depth d; print each check (the node count).
# N = 20 + the length of IO.args: 21 with no arguments, the Benchmarks
# Game's size.

import Base

type Tree is Data:
  Leaf{}
  Node{l: Tree, r: Tree}

# BottomUpTree: a node with two empty children at depth 0
def make(+d: Nat) -> Tree:
  match d:
    case 0n:
      Node{Leaf{}, Leaf{}}
    case 1n+p:
      Node{make(p), make(p)}

# ItemCheck: the number of nodes
def check(t: Tree) -> U32:
  match t:
    case Leaf{}:
      0
    case Node{l, r}:
      U32.inc(U32.add(check(l), check(r)))

def iterate(i: Nat, +d: Nat, +acc: U32) -> U32:
  match i:
    case 0n:
      acc
    case 1n+p:
      iterate(p, d, U32.add(acc, check(make(d))))

# for depth = 4, 6, ..., N: k depths left
def depths(k: Nat, +n: Nat, +d: Nat) -> String:
  match k:
    case 0n:
      ""
    case 1n+p:
      +iters = Nat.pow(2n, Nat.add(Nat.sub(n, d), 4n))
      Nat.show(iters) ++ "\t trees of depth " ++ Nat.show(d) ++ "\t check: "
        ++ U32.show(iterate(iters, d, 0)) ++ "\n"
        ++ depths(p, n, Nat.add(d, 2n))

def run(+n: Nat, long: Tree) -> String:
  +lines = depths(Nat.add(Nat.div(Nat.sub(n, 4n), 2n), 1n), n, 4n)
  lines ++ "long lived tree of depth " ++ Nat.show(n) ++ "\t check: "
    ++ U32.show(check(long)) ++ "\n"

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.max(6n, Nat.add(20n, List.length(&1, String, args)))
    +s : Nat = Nat.add(n, 1n)
    IO.write("stretch tree of depth " ++ Nat.show(s) ++ "\t check: "
      ++ U32.show(check(make(s))) ++ "\n")
    IO.write(run(n, make(n)))
