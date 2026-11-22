# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/perf/sets/splay-trees-fbip.kk
# (count-splay-trees-fbip), its input from test/perf/sets/testsuite.kk
# (rand-list); deviations in koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# splay: insert n pseudo-random integers in [0, 10 n) into a splay tree
# (top-down by a zipper, then splayed to the root), then look up each of 1..n,
# splaying the node found (or the last node visited) to the root; print how
# many were found. n = 1,000,000 times the length of IO.args, the smallest
# of testsuite.kk's three sizes.

import Base

type Tree is Data:
  Leaf{}
  Node{left: Tree, here: U32, right: Tree}

# the path back up from a subtree, Koka's zipper
type Zipper is Data:
  Root{}
  LeftChild{parent: U32, up: Zipper, right: Tree}
  RightChild{parent: U32, up: Zipper, left: Tree}

# a node to splay to the root, Koka's container
type Top is Data:
  Top{left: Tree, here: U32, right: Tree}

# splay the node c, at the place z, to the root (z first: it shrinks)
def splay(z: Zipper, c: Top) -> Tree:
  match z:
    case Root{}:
      Top{e, f, g} = c
      Node{e, f, g}
    case LeftChild{h, Root{}, i}:
      Top{e, f, g} = c
      Node{e, f, Node{g, h, i}}
    case LeftChild{h, RightChild{d, z, c2}, i}:
      Top{e, f, g} = c
      splay(z, Top{Node{c2, d, e}, f, Node{g, h, i}})
    case LeftChild{h, LeftChild{j, z, k}, i}:
      Top{e, f, g} = c
      splay(z, Top{e, f, Node{g, h, Node{i, j, k}}})
    case RightChild{d, Root{}, c2}:
      Top{e, f, g} = c
      Node{Node{c2, d, e}, f, g}
    case RightChild{d, RightChild{b, z, a}, c2}:
      Top{e, f, g} = c
      splay(z, Top{Node{Node{a, b, c2}, d, e}, f, g})
    case RightChild{d, LeftChild{h, z, i}, c2}:
      Top{e, f, g} = c
      splay(z, Top{Node{c2, d, e}, f, Node{g, h, i}})

def splay_(z: Zipper) -> Tree:
  match z:
    case Root{}:
      Leaf{}
    case LeftChild{b, z, c}:
      splay(z, Top{Leaf{}, b, c})
    case RightChild{b, z, a}:
      splay(z, Top{a, b, Leaf{}})

def ins.leaf(+v: U32, z: Zipper, eq: Bool) -> Tree:
  match eq:
    case True{}:
      splay_(z)
    case False{}:
      splay(z, Top{Leaf{}, v, Leaf{}})

# insert's go2: k is the key of the last node it went left at; le is
# v <= the key of t (unused at a Leaf)
def ins.go2(t: Tree, le: Bool, z: Zipper, +k: U32, +v: U32) -> Tree:
  match t le:
    case Leaf{} _:
      ins.leaf(v, z, U32.is_eq(v, k))
    case Node{Leaf{}, +b, c} True{}:
      ins.go2(Leaf{}, False{}, LeftChild{b, z, c}, b, v)
    case Node{Node{aa, +ab, ac}, +b, c} True{}:
      ins.go2(Node{aa, ab, ac}, U32.is_le(v, ab), LeftChild{b, z, c}, b, v)
    case Node{a, b, Leaf{}} False{}:
      ins.go2(Leaf{}, False{}, RightChild{b, z, a}, k, v)
    case Node{a, b, Node{ca, +cb, cc}} False{}:
      ins.go2(Node{ca, cb, cc}, U32.is_le(v, cb), RightChild{b, z, a}, k, v)

# insert's go: no left turn yet
def ins.go(t: Tree, le: Bool, z: Zipper, +v: U32) -> Tree:
  match t le:
    case Leaf{} _:
      splay(z, Top{Leaf{}, v, Leaf{}})
    case Node{Leaf{}, +b, c} True{}:
      ins.go2(Leaf{}, False{}, LeftChild{b, z, c}, b, v)
    case Node{Node{aa, +ab, ac}, +b, c} True{}:
      ins.go2(Node{aa, ab, ac}, U32.is_le(v, ab), LeftChild{b, z, c}, b, v)
    case Node{a, b, Leaf{}} False{}:
      ins.go(Leaf{}, False{}, RightChild{b, z, a}, v)
    case Node{a, b, Node{ca, +cb, cc}} False{}:
      ins.go(Node{ca, cb, cc}, U32.is_le(v, cb), RightChild{b, z, a}, v)

def insert(+v: U32, t: Tree) -> Tree:
  match t:
    case Leaf{}:
      ins.go(Leaf{}, False{}, Root{}, v)
    case Node{a, +b, c}:
      ins.go(Node{a, b, c}, U32.is_le(v, b), Root{}, v)

# member's go; o is the comparison of v with t's key
def mem.go(t: Tree, o: Cmp, z: Zipper, +v: U32) -> Bool & Tree:
  match t o:
    case Leaf{} _:
      (False{}, splay_(z))
    case Node{a, b, c} EQ{}:
      (True{}, splay(z, Top{a, b, c}))
    case Node{Leaf{}, b, c} LT{}:
      mem.go(Leaf{}, EQ{}, LeftChild{b, z, c}, v)
    case Node{Node{aa, +ab, ac}, b, c} LT{}:
      mem.go(Node{aa, ab, ac}, U32.cmp(v, ab), LeftChild{b, z, c}, v)
    case Node{a, b, Leaf{}} GT{}:
      mem.go(Leaf{}, EQ{}, RightChild{b, z, a}, v)
    case Node{a, b, Node{ca, +cb, cc}} GT{}:
      mem.go(Node{ca, cb, cc}, U32.cmp(v, cb), RightChild{b, z, a}, v)

def member(+v: U32, t: Tree) -> Bool & Tree:
  match t:
    case Leaf{}:
      (False{}, Leaf{})
    case Node{a, +b, c}:
      mem.go(Node{a, b, c}, U32.cmp(v, b), Root{}, v)

def from_list(xs: List<U32>, t: Tree) -> Tree:
  match xs:
    case Nil{}:
      t
    case Con{+x, xx}:
      from_list(xx, insert(x, t))

def count.at(n: Nat, +i: U32, +acc: U32, r: Bool & Tree) -> U32:
  match n:
    case 0n:
      acc
    case 1n+p:
      (found, t) = r
      +i1 = U32.inc(i)
      count.at(p, i1, U32.add(acc, Bool.to_u32(found)), member(i1, t))

# count-splay-trees-fbip(1, n, xs)
def count(+n: Nat, xs: List<U32>) -> U32:
  count.at(n, 1, 0, member(1, from_list(xs, Leaf{})))

# The input: testsuite.kk's rand-list, Wichmann-Hill. Koka computes
# r = (s1/30269 + s2/30307 + s3/30323) mod 1 and floor(max * r) in float64;
# here r is the exact fraction F / D (D = 30269 * 30307 * 30323, below
# 2^45) and the draw floor(F * max / D), with max = 10^7 * m by long
# division (each step below 10 D < 2^48).
def D() -> Nat:
  Nat.mul(Nat.mul(30269n, 30307n), 30323n)

def ldiv(k: Nat, +r: Nat, +q: Nat) -> Nat & Nat:
  match k:
    case 0n:
      (q, r)
    case 1n+p:
      +r10 = Nat.mul(r, 10n)
      ldiv(p, Nat.mod(r10, D()), Nat.add(Nat.mul(q, 10n), Nat.div(r10, D())))

def draw.fin(+m: Nat, qr: Nat & Nat) -> U32:
  (+q, +r) = qr
  U32.from_nat(Nat.add(Nat.mul(q, m), Nat.div(Nat.mul(r, m), D())))

def draw(+m: Nat, +s1: U32, +s2: U32, +s3: U32) -> U32:
  +f = Nat.add(Nat.add(
    Nat.mul(U32.to_nat(s1), Nat.mul(30307n, 30323n)),
    Nat.mul(U32.to_nat(s2), Nat.mul(30269n, 30323n))),
    Nat.mul(U32.to_nat(s3), Nat.mul(30269n, 30307n)))
  draw.fin(m, ldiv(7n, Nat.mod(f, D()), 0n))

# n draws of [0, 10^7 m), each consed onto the list
def rand_list(n: Nat, +m: Nat, +s1: U32, +s2: U32, +s3: U32, l: List<U32>) ->
  List<U32>:
  match n:
    case 0n:
      l
    case 1n+p:
      +t1 = U32.mod(U32.mul(171, s1), 30269)
      +t2 = U32.mod(U32.mul(172, s2), 30307)
      +t3 = U32.mod(U32.mul(170, s3), 30323)
      rand_list(p, m, t1, t2, t3, draw(m, t1, t2, t3) <> l)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +m : Nat = List.length(&1, String, args)
    +n : Nat = Nat.mul(1000000n, m)
    IO.print(U32.show(count(n, rand_list(n, m, 19379, 17844, 5912, Nil{}))))
