# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/fip/src/tmap/tmap-std.kk
# (the FP^2 paper's "std" tree map, the plain recursion); deviations in
# koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# tmap-std: build the balanced binary tree of 1..n, then 100,000,000 / n
# times map +1 over it by plain recursion and sum the new tree; print the
# sum of the sums (int32). The tree is shared by every round, so each map
# builds a new tree. n = 100,000 times the length of IO.args, the paper's
# size.

import Base

type Tree is Data:
  Leaf{}
  Bin{l: Tree, a: U32, r: Tree}

def tree32.at(+d: Nat, +lo: U32, +hi: U32, empty: Bool) -> Tree:
  match d empty:
    case _ True{}:
      Leaf{}
    case 0n False{}:
      Leaf{}
    case 1n+p False{}:
      +mi = U32.add(lo, U32.div(U32.sub(hi, lo), 2))
      Bin{tree32.at(p, lo, U32.sub(mi, 1), U32.is_gt(lo, U32.sub(mi, 1))), mi,
        tree32.at(p, U32.inc(mi), hi, U32.is_gt(U32.inc(mi), hi))}

# the balanced tree of lo..hi; the depth d (32) bounds the halvings
def tree32(+lo: U32, +hi: U32) -> Tree:
  tree32.at(32n, lo, hi, U32.is_gt(lo, hi))

def tsum32_go(t: Tree, acc: U32) -> U32:
  match t:
    case Leaf{}:
      acc
    case Bin{l, a, r}:
      tsum32_go(r, tsum32_go(l, U32.add(acc, a)))

def tsum32(t: Tree) -> U32:
  tsum32_go(t, 0)

def tmap_std(t: Tree) -> Tree:
  match t:
    case Bin{l, x, r}:
      Bin{tmap_std(l), U32.inc(x), tmap_std(r)}
    case Leaf{}:
      Leaf{}

def test(k: Nat, +xs: Tree, +acc: U32) -> U32:
  match k:
    case 0n:
      acc
    case 1n+p:
      test(p, xs, U32.add(acc, tsum32(tmap_std(xs))))

def show.i32.at(+x: U32, neg: Bool) -> String:
  match neg:
    case True{}:
      "-" ++ U32.show(U32.sub(0, x))
    case False{}:
      U32.show(x)

def show.i32(+x: U32) -> String:
  show.i32.at(x, U32.is_ge(x, 2147483648))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(100000n, List.length(&1, String, args))
    +xs : Tree = tree32(1, U32.from_nat(n))
    IO.print("total: " ++ show.i32(test(Nat.div(100000000n, Nat.max(n, 1n)), xs, 0)))
