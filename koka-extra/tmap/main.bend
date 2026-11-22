# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/fip/src/tmap/tmap-fip.kk
# (the FP^2 paper's fully-in-place tree map); deviations in
# koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# tmap: build the balanced binary tree of 1..n, then 100,000,000 / n times
# map +1 over it with a zipper (down the left spine, accumulating the path;
# back up, mapping each node and descending into its right subtree) and
# sum the new tree; print the sum of the sums (int32). The tree is shared
# by every round, so each map builds a new tree. n = 100,000 times the
# length of IO.args, the paper's size.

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

# the zipper: the path back up, with the nodes still to map (BinR) and
# the ones already mapped (BinL)
type Accum is Data:
  Hole{}
  BinR{k: Accum, x: U32, r: Tree}
  BinL{l: Tree, x: U32, k: Accum}

# tmap-acc goes down the left spine; tmap-app goes back up, mapping each
# node (f, here U32.inc) and turning down its right subtree. They call
# each other, as in Koka: @unsafe.
@unsafe def tmap_acc(t: Tree, k: Accum) -> Tree:
  match t:
    case Leaf{}:
      tmap_app(k, Leaf{})
    case Bin{l, x, r}:
      tmap_acc(l, BinR{k, x, r})

@unsafe def tmap_app(k0: Accum, t: Tree) -> Tree:
  match k0:
    case BinR{k, x, r}:
      tmap_acc(r, BinL{t, U32.inc(x), k})
    case BinL{l, x, k}:
      tmap_app(k, Bin{l, x, t})
    case Hole{}:
      t

def test(k: Nat, +xs: Tree, +acc: U32) -> U32:
  match k:
    case 0n:
      acc
    case 1n+p:
      test(p, xs, U32.add(acc, tsum32(tmap_acc(xs, Hole{}))))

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
