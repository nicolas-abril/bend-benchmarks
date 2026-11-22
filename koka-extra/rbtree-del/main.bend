# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/bench/koka/rbtree-del.kk;
# balance_left, balance_right and ins are perceus/rbtree's; deviations in
# koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# rbtree-del: insert the keys n-1 down to 0 into a red-black tree (Okasaki's
# insertion), and after every fourth insert delete the key a fifth of the
# way from it to n (llrbtree's deletion, after Kahrs); count the keys whose
# value is true (key divisible by 10). n = 4,200,000 times the length of
# IO.args, Koka's size.

import Base

type Color is Data:
  Red{}
  Black{}

type Tree is Data:
  Leaf{}
  Node{color: Color, lchild: Tree, key: U32, value: Bool, rchild: Tree}

def balance_left(l: Tree, k: U32, v: Bool, r: Tree) -> Tree:
  match l:
    case Node{_, Node{Red{}, lx, kx, vx, rx}, ky, vy, ry}:
      Node{Red{}, Node{Black{}, lx, kx, vx, rx}, ky, vy, Node{Black{}, ry, k, v, r}}
    case Node{_, ly, ky, vy, Node{Red{}, lx, kx, vx, rx}}:
      Node{Red{}, Node{Black{}, ly, ky, vy, lx}, kx, vx, Node{Black{}, rx, k, v, r}}
    case Node{_, lx, kx, vx, rx}:
      Node{Black{}, Node{Red{}, lx, kx, vx, rx}, k, v, r}
    case Leaf{}:
      Leaf{}

def balance_right(l: Tree, k: U32, v: Bool, r: Tree) -> Tree:
  match r:
    case Node{_, Node{Red{}, lx, kx, vx, rx}, ky, vy, ry}:
      Node{Red{}, Node{Black{}, l, k, v, lx}, kx, vx, Node{Black{}, rx, ky, vy, ry}}
    case Node{_, lx, kx, vx, Node{Red{}, ly, ky, vy, ry}}:
      Node{Red{}, Node{Black{}, l, k, v, lx}, kx, vx, Node{Black{}, ly, ky, vy, ry}}
    case Node{_, lx, kx, vx, rx}:
      Node{Black{}, l, k, v, Node{Red{}, lx, kx, vx, rx}}
    case Leaf{}:
      Leaf{}

def ins(t: Tree, o: Cmp, +k: U32, +v: Bool) -> Tree:
  match t o:
    case Leaf{} _:
      Node{Red{}, Leaf{}, k, v, Leaf{}}
    case Node{Red{}, Leaf{}, kx, vx, r} LT{}:
      Node{Red{}, Node{Red{}, Leaf{}, k, v, Leaf{}}, kx, vx, r}
    case Node{Red{}, Node{c, a, +ky, vy, b}, kx, vx, r} LT{}:
      Node{Red{}, ins(Node{c, a, ky, vy, b}, U32.cmp(k, ky), k, v), kx, vx, r}
    case Node{Red{}, l, kx, vx, Leaf{}} GT{}:
      Node{Red{}, l, kx, vx, Node{Red{}, Leaf{}, k, v, Leaf{}}}
    case Node{Red{}, l, kx, vx, Node{c, a, +ky, vy, b}} GT{}:
      Node{Red{}, l, kx, vx, ins(Node{c, a, ky, vy, b}, U32.cmp(k, ky), k, v)}
    case Node{Red{}, l, kx, vx, r} EQ{}:
      Node{Red{}, l, k, v, r}
    case Node{Black{}, Leaf{}, kx, vx, r} LT{}:
      Node{Black{}, Node{Red{}, Leaf{}, k, v, Leaf{}}, kx, vx, r}
    case Node{Black{}, Node{Red{}, a, +ky, vy, b}, kx, vx, r} LT{}:
      balance_left(ins(Node{Red{}, a, ky, vy, b}, U32.cmp(k, ky), k, v), kx, vx, r)
    case Node{Black{}, Node{Black{}, a, +ky, vy, b}, kx, vx, r} LT{}:
      Node{Black{}, ins(Node{Black{}, a, ky, vy, b}, U32.cmp(k, ky), k, v), kx, vx, r}
    case Node{Black{}, l, kx, vx, Leaf{}} GT{}:
      Node{Black{}, l, kx, vx, Node{Red{}, Leaf{}, k, v, Leaf{}}}
    case Node{Black{}, l, kx, vx, Node{Red{}, a, +ky, vy, b}} GT{}:
      balance_right(l, kx, vx, ins(Node{Red{}, a, ky, vy, b}, U32.cmp(k, ky), k, v))
    case Node{Black{}, l, kx, vx, Node{Black{}, a, +ky, vy, b}} GT{}:
      Node{Black{}, l, kx, vx, ins(Node{Black{}, a, ky, vy, b}, U32.cmp(k, ky), k, v)}
    case Node{Black{}, l, kx, vx, r} EQ{}:
      Node{Black{}, l, k, v, r}

def set_black(t: Tree) -> Tree:
  match t:
    case Node{_, l, k, v, r}:
      Node{Black{}, l, k, v, r}
    case Leaf{}:
      Leaf{}

def is_black(c: Color) -> Bool:
  match c:
    case Red{}:
      False{}
    case Black{}:
      True{}

# insert: set-black only when the root was red
def insert(t: Tree, +k: U32, v: Bool) -> Tree:
  match t:
    case Leaf{}:
      ins(Leaf{}, EQ{}, k, v)
    case Node{Red{}, l, +kx, vx, r}:
      set_black(ins(Node{Red{}, l, kx, vx, r}, U32.cmp(k, kx), k, v))
    case Node{Black{}, l, +kx, vx, r}:
      ins(Node{Black{}, l, kx, vx, r}, U32.cmp(k, kx), k, v)

# Deletion, after llrbtree's Data.Set.RBTree.delete: a tree and whether
# its black height dropped (Koka's is-balanced)
type Del is Data:
  Del{tree: Tree, bal: Bool}

def set_red(t: Tree) -> Tree:
  match t:
    case Node{_, l, k, v, r}:
      Node{Red{}, l, k, v, r}
    case Leaf{}:
      Leaf{}

def make_black(t: Tree) -> Del:
  match t:
    case Node{Red{}, l, k, v, r}:
      Del{Node{Black{}, l, k, v, r}, False{}}
    case Node{Black{}, l, k, v, r}:
      Del{Node{Black{}, l, k, v, r}, True{}}
    case Leaf{}:
      Del{Leaf{}, True{}}

def rebalance_left(c: Color, l: Tree, k: U32, v: Bool, r: Tree) -> Del:
  match l:
    case Node{Black{}, lx, kx, vx, rx}:
      Del{balance_left(set_red(Node{Black{}, lx, kx, vx, rx}), k, v, r), is_black(c)}
    case Node{Red{}, lx, kx, vx, rx}:
      Del{Node{Black{}, lx, kx, vx, balance_left(set_red(rx), k, v, r)}, False{}}
    case Leaf{}:
      Del{Node{Black{}, Leaf{}, k, v, r}, False{}}

def rebalance_right(c: Color, l: Tree, k: U32, v: Bool, r: Tree) -> Del:
  match r:
    case Node{Black{}, lx, kx, vx, rx}:
      Del{balance_right(l, k, v, set_red(Node{Black{}, lx, kx, vx, rx})), is_black(c)}
    case Node{Red{}, lx, kx, vx, rx}:
      Del{Node{Black{}, balance_right(l, k, v, set_red(lx)), kx, vx, rx}, False{}}
    case Leaf{}:
      Del{Node{Black{}, l, k, v, Leaf{}}, False{}}

type Delmin is Data:
  Delmin{del: Del, k: U32, v: Bool}

def del_min.up(c: Color, k: U32, v: Bool, r: Tree, m: Delmin) -> Delmin:
  match m:
    case Delmin{Del{lx, True{}}, kx, vx}:
      Delmin{rebalance_right(c, lx, k, v, r), kx, vx}
    case Delmin{Del{lx, False{}}, kx, vx}:
      Delmin{Del{Node{c, lx, k, v, r}, False{}}, kx, vx}

def del_min(t: Tree) -> Delmin:
  match t:
    case Node{Black{}, Leaf{}, k, v, Leaf{}}:
      Delmin{Del{Leaf{}, True{}}, k, v}
    case Node{Black{}, Leaf{}, k, v, r}:
      Delmin{Del{set_black(r), False{}}, k, v}
    case Node{Red{}, Leaf{}, k, v, r}:
      Delmin{Del{r, False{}}, k, v}
    case Node{c, l, k, v, r}:
      del_min.up(c, k, v, r, del_min(l))
    case Leaf{}:
      Delmin{Del{Leaf{}, False{}}, 0, False{}}

# del's three ways back up: from the left, from the right, from the
# minimum of the right that replaces the deleted node
def del.left(c: Color, k: U32, v: Bool, r: Tree, d: Del) -> Del:
  match d:
    case Del{l, True{}}:
      rebalance_right(c, l, k, v, r)
    case Del{l, False{}}:
      Del{Node{c, l, k, v, r}, False{}}

def del.right(c: Color, l: Tree, k: U32, v: Bool, d: Del) -> Del:
  match d:
    case Del{r, True{}}:
      rebalance_left(c, l, k, v, r)
    case Del{r, False{}}:
      Del{Node{c, l, k, v, r}, False{}}

def del.min(c: Color, l: Tree, m: Delmin) -> Del:
  match m:
    case Delmin{Del{r, True{}}, k, v}:
      rebalance_left(c, l, k, v, r)
    case Delmin{Del{r, False{}}, k, v}:
      Del{Node{c, l, k, v, r}, False{}}

# o is the comparison of k with t's key, as in ins
def del(t: Tree, o: Cmp, +k: U32) -> Del:
  match t o:
    case Leaf{} _:
      Del{Leaf{}, False{}}
    case Node{c, Leaf{}, kx, vx, r} LT{}:
      del.left(c, kx, vx, r, Del{Leaf{}, False{}})
    case Node{c, Node{cy, a, +ky, vy, b}, kx, vx, r} LT{}:
      del.left(c, kx, vx, r, del(Node{cy, a, ky, vy, b}, U32.cmp(k, ky), k))
    case Node{c, l, kx, vx, Leaf{}} GT{}:
      del.right(c, l, kx, vx, Del{Leaf{}, False{}})
    case Node{c, l, kx, vx, Node{cy, a, +ky, vy, b}} GT{}:
      del.right(c, l, kx, vx, del(Node{cy, a, ky, vy, b}, U32.cmp(k, ky), k))
    case Node{Black{}, l, kx, vx, Leaf{}} EQ{}:
      make_black(l)
    case Node{Red{}, l, kx, vx, Leaf{}} EQ{}:
      Del{l, False{}}
    case Node{c, l, kx, vx, Node{cy, a, ky, vy, b}} EQ{}:
      del.min(c, l, del_min(Node{cy, a, ky, vy, b}))

def del.tree(d: Del) -> Tree:
  match d:
    case Del{t, b}:
      set_black(t)

def delete(t: Tree, +k: U32) -> Tree:
  match t:
    case Leaf{}:
      Leaf{}
    case Node{c, l, +kx, vx, r}:
      del.tree(del(Node{c, l, kx, vx, r}, U32.cmp(k, kx), k))

def fold(~f: U32 -> Bool -> U32 -> U32, t: Tree, b: U32) -> U32:
  match t:
    case Leaf{}:
      b
    case Node{_, l, k, v, r}:
      fold(~f, r, f(k, v, fold(~f, l, b)))

# every fourth key, delete the key a fifth of the way up from it
def del.every4(+total: U32, +n1: U32, t: Tree, four: Bool) -> Tree:
  match four:
    case True{}:
      delete(t, U32.add(n1, U32.div(U32.sub(total, n1), 5)))
    case False{}:
      t

def make_tree_aux(+total: U32, +n: Nat, t: Tree) -> Tree:
  match n:
    case 0n:
      t
    case 1n+p:
      +n1 = U32.from_nat(p)
      make_tree_aux(total, p,
        del.every4(total, n1, insert(t, n1, U32.is_eq(U32.mod(n1, 10), 0)),
          U32.is_eq(U32.mod(n1, 4), 0)))

def make_tree(+n: Nat) -> Tree:
  make_tree_aux(U32.from_nat(n), n, Leaf{})

def count_true(k: U32, v: Bool, r: U32) -> U32:
  match v:
    case True{}:
      U32.inc(r)
    case False{}:
      r

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(4200000n, List.length(&1, String, args))
    IO.print(U32.show(fold(~count_true, make_tree(n), 0)))
