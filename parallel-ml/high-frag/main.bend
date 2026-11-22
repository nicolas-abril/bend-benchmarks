# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/high-frag/main.sml,
# with MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/Util.sml
# (hash32); deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# high-frag: builds t trees of 1,000,000 leaves each, one after the other, with
# t = 100 times the number of command-line words. Tree k covers the indices
# [k * 1000000, (k + 1) * 1000000): a range of one index i is a leaf holding
# hash(i), a longer one a node of its two halves, built in parallel (grain 1).
# Every tree is kept. Then each tree's largest leaf is found by a reduce that
# is parallel down to depth 10, and the smallest of those is printed (foo).

import Base

type Tree is Type:
  Leaf{x: U32}
  Node{a: Tree, b: Tree}

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

@unsafe
def go.at(one: Bool, +i: U32, +j: U32) -> Tree:
  match one:
    case True{}:
      Leaf{hash(i)}
    case False{}:
      +mid = (i + (j - i) / 2 : U32)
      a b = go(i, mid) go(mid, j)
      Node{a, b}

# go (i, j), j > i; grain 1: every split is parallel
@unsafe
def go(+i: U32, +j: U32) -> Tree:
  go.at(U32.is_eq((j - i : U32), 1), i, j)

# List.tabulate (numTrees, fn i => go (i * nodes, (i + 1) * nodes))
def trees(k: Nat, +i: U32, +t: U32, +nodes: U32) -> List<Tree>:
  match k:
    case 0n:
      Nil{}
    case 1n+p:
      go((i * nodes : U32), ((i + 1) * nodes : U32)) <> trees(p, (i + 1 : U32), t, nodes)

# reduce Int.max: parallel while depth <= 10
@unsafe
def reduce(+d: Nat, t: Tree) -> U32:
  match t:
    case Leaf{x}:
      x
    case Node{a, b}:
      reduce.at(U32.is_gt(U32.from_nat(d), 10), d, a, b)

def reduce.at(seq: Bool, +d: Nat, a: Tree, b: Tree) -> U32:
  match seq:
    case True{}:
      U32.max(reduce(1n+d, a), reduce(1n+d, b))
    case False{}:
      x y = reduce(1n+d, a) reduce(1n+d, b)
      U32.max(x, y)

# List.foldl Int.min maxInt (List.map (reduce Int.max) results)
def foo(ts: List<Tree>, +acc: U32) -> U32:
  match ts:
    case Nil{}:
      acc
    case Con{t, rest}:
      foo(rest, U32.min(reduce(0n, t), acc))

def run(+t: U32) -> String:
  +nodes = {1000000 : U32}
  "nodes-per-tree " ++ U32.show(nodes) ++ "\nnum-trees " ++ U32.show(t) ++ "\nfoo " ++ U32.show(foo(trees(U32.to_nat(t), 0, t, nodes), 4294967295))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(100n, List.length(&1, String, args)))))
