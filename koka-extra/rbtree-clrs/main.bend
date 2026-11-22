# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/fip/src/rbtree/rbtree-fip-clrs.kk
# (the FP^2 paper's fully-in-place red-black tree, CLRS's insertion fix-up
# over a zipper); deviations in koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# rbtree-clrs: 10,000,000 / n times, insert the keys n-1 down to 0 into an
# empty red-black tree, walking down with a zipper and then going back up
# with Cormen et al.'s cases (recolor when the uncle is red, rotate when it
# is black), and count the keys whose value is true (divisible by 10); print
# the sum of the counts. n = 100,000 times the length of IO.args, the
# paper's size.

import Base

type Color is Data:
  Red{}
  Black{}

type Tree is Data:
  Node{color: Color, lchild: Tree, key: U32, value: Bool, rchild: Tree}
  Leaf{}

# the path back up: the parent of a right child keeps its left subtree,
# the parent of a left child its right one
type Accum is Data:
  Top{}
  NodeL{color: Color, lchild: Accum, key: U32, value: Bool, rchild: Tree}
  NodeR{color: Color, lchild: Tree, key: U32, value: Bool, rchild: Accum}

def set_black(t: Tree) -> Tree:
  match t:
    case Node{_, l, k, v, r}:
      Node{Black{}, l, k, v, r}
    case Leaf{}:
      Leaf{}

# turn the zipper into a tree without rotating
def rebuild(z: Accum, t: Tree) -> Tree:
  match z:
    case NodeR{c, l, k, v, z1}:
      rebuild(z1, Node{c, l, k, v, t})
    case NodeL{c, z1, k, v, r}:
      rebuild(z1, Node{c, t, k, v, r})
    case Top{}:
      t

# the black-uncle rotations whose new top is t's root (Koka: `match t`;
# t is never a Leaf here, and a Leaf raises in Koka)
def rot.rl(z2: Accum, l1: Tree, k1: U32, v1: Bool, k2: U32, v2: Bool, r2: Tree,
           t: Tree) -> Tree:
  match t:
    case Node{_, l, k, v, r}:
      rebuild(z2, Node{Black{}, Node{Red{}, l1, k1, v1, l}, k, v, Node{Red{}, r, k2, v2, r2}})
    case Leaf{}:
      rebuild(z2, Node{Black{}, l1, k1, v1, Node{Red{}, Leaf{}, k2, v2, r2}})

def rot.lr(z2: Accum, l2: Tree, k2: U32, v2: Bool, k1: U32, v1: Bool, r1: Tree,
           t: Tree) -> Tree:
  match t:
    case Node{_, l, k, v, r}:
      rebuild(z2, Node{Black{}, Node{Red{}, l2, k2, v2, l}, k, v, Node{Red{}, r, k1, v1, r1}})
    case Leaf{}:
      rebuild(z2, Node{Black{}, Node{Red{}, l2, k2, v2, Leaf{}}, k1, v1, r1})

# t is red; z its path. A red parent with a red uncle: recolor and go up;
# with a black uncle: rotate and stop. Koka's is-red tests on the uncle
# are patterns here.
def balance(z: Accum, t: Tree) -> Tree:
  match z:
    case NodeR{Red{}, l1, k1, v1, NodeR{_, Node{Red{}, a, ka, va, b}, k2, v2, z2}}:
      balance(z2, Node{Red{}, Node{Black{}, a, ka, va, b}, k2, v2, Node{Black{}, l1, k1, v1, t}})
    case NodeR{Red{}, l1, k1, v1, NodeR{_, l2, k2, v2, z2}}:
      rebuild(z2, Node{Black{}, Node{Red{}, l2, k2, v2, l1}, k1, v1, t})
    case NodeR{Red{}, l1, k1, v1, NodeL{_, z2, k2, v2, Node{Red{}, a, ka, va, b}}}:
      balance(z2, Node{Red{}, Node{Black{}, l1, k1, v1, t}, k2, v2, Node{Black{}, a, ka, va, b}})
    case NodeR{Red{}, l1, k1, v1, NodeL{_, z2, k2, v2, r2}}:
      rot.rl(z2, l1, k1, v1, k2, v2, r2, t)
    case NodeR{Red{}, l1, k1, v1, Top{}}:
      Node{Black{}, l1, k1, v1, t}
    case NodeL{Red{}, NodeL{_, z2, k2, v2, Node{Red{}, a, ka, va, b}}, k1, v1, r1}:
      balance(z2, Node{Red{}, Node{Black{}, t, k1, v1, r1}, k2, v2, Node{Black{}, a, ka, va, b}})
    case NodeL{Red{}, NodeL{_, z2, k2, v2, r2}, k1, v1, r1}:
      rebuild(z2, Node{Black{}, t, k1, v1, Node{Red{}, r1, k2, v2, r2}})
    case NodeL{Red{}, NodeR{_, Node{Red{}, a, ka, va, b}, k2, v2, z2}, k1, v1, r1}:
      balance(z2, Node{Red{}, Node{Black{}, a, ka, va, b}, k2, v2, Node{Black{}, t, k1, v1, r1}})
    case NodeL{Red{}, NodeR{_, l2, k2, v2, z2}, k1, v1, r1}:
      rot.lr(z2, l2, k2, v2, k1, v1, r1, t)
    case NodeL{Red{}, Top{}, k1, v1, r1}:
      Node{Black{}, t, k1, v1, r1}
    case z:
      rebuild(z, t)

def ins(t: Tree, o: Cmp, +k: U32, v: Bool, z: Accum) -> Tree:
  match t o:
    case Leaf{} _:
      balance(z, Node{Red{}, Leaf{}, k, v, Leaf{}})
    case Node{c, l, kx, vx, r} EQ{}:
      balance(z, Node{c, l, k, v, r})
    case Node{c, Leaf{}, kx, vx, r} LT{}:
      ins(Leaf{}, EQ{}, k, v, NodeL{c, z, kx, vx, r})
    case Node{c, Node{cy, a, +ky, vy, b}, kx, vx, r} LT{}:
      ins(Node{cy, a, ky, vy, b}, U32.cmp(k, ky), k, v, NodeL{c, z, kx, vx, r})
    case Node{c, l, kx, vx, Leaf{}} GT{}:
      ins(Leaf{}, EQ{}, k, v, NodeR{c, l, kx, vx, z})
    case Node{c, l, kx, vx, Node{cy, a, +ky, vy, b}} GT{}:
      ins(Node{cy, a, ky, vy, b}, U32.cmp(k, ky), k, v, NodeR{c, l, kx, vx, z})

def insert(t: Tree, +k: U32, v: Bool) -> Tree:
  match t:
    case Leaf{}:
      ins(Leaf{}, EQ{}, k, v, Top{})
    case Node{c, l, +kx, vx, r}:
      ins(Node{c, l, kx, vx, r}, U32.cmp(k, kx), k, v, Top{})

def count(t: Tree, +b: U32) -> U32:
  match t:
    case Node{_, l, k, True{}, r}:
      count(r, U32.inc(count(l, b)))
    case Node{_, l, k, False{}, r}:
      count(r, count(l, b))
    case Leaf{}:
      b

def make_tree_aux(+n: Nat, t: Tree) -> Tree:
  match n:
    case 0n:
      t
    case 1n+p:
      +n1 = U32.from_nat(p)
      make_tree_aux(p, insert(t, n1, U32.is_eq(U32.mod(n1, 10), 0)))

def test(k: Nat, +n: Nat, +acc: U32) -> U32:
  match k:
    case 0n:
      acc
    case 1n+p:
      test(p, n, U32.add(acc, count(make_tree_aux(n, Leaf{}), 0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(100000n, List.length(&1, String, args))
    IO.print("total: " ++ U32.show(test(Nat.div(10000000n, Nat.max(n, 1n)), n, 0)))
