# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/fip/src/ftree/ftree-std.kk
# (the FP^2 paper's "std" finger tree, after Claessen's "Finger Trees
# Explained Anew"); deviations in koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# finger-tree: 10,000,000 / n times, build a finger tree by snoc-ing n down
# to 1, then 3n times take the front element off (uncons) and snoc it to the
# back; print the sum of the heads. n = 100,000 times the length of
# IO.args, the paper's size.

import Base

# Koka's afew ("some"), tuple and seq; a seq of a holds a seq of tuples of
# a in its middle (a nested datatype)
type Afew<-A: Data> is Data:
  One{a: A}
  Two{a: A, b: A}
  Three{a: A, b: A, c: A}

type Tuple<-A: Data> is Data:
  Pair{a: A, b: A}
  Triple{a: A, b: A, c: A}

type Seq<-A: Data> is Data:
  Nought{}
  Single{a: A}
  More{l: Afew<A>, s: Seq<Tuple<A>>, r: Afew<A>}

def head(-A: Data, d: A, s: Seq<A>) -> A:
  match s:
    case Nought{}:
      d
    case Single{x}:
      x
    case More{One{x}, _, _}:
      x
    case More{Two{x, _}, _, _}:
      x
    case More{Three{x, _, _}, _, _}:
      x

def snoc(-A: Data, s: Seq<A>, x: A) -> Seq<A>:
  match s:
    case Nought{}:
      Single{x}
    case Single{y}:
      More{One{y}, Nought{}, One{x}}
    case More{u, q, One{y}}:
      More{u, q, Two{y, x}}
    case More{u, q, Two{y, z}}:
      More{u, q, Three{y, z, x}}
    case More{u, q, Three{y, z, w}}:
      More{u, snoc(Tuple<A>, q, Pair{y, z}), Two{w, x}}

# uncons' rebuild after the front Afew is used up (chop and map1 inlined)
def more0(-A: Data, q: Seq<Tuple<A>>, u: Afew<A>) -> Seq<A>:
  match q:
    case Nought{}:
      match u:
        case One{y}:
          Single{y}
        case Two{y, z}:
          More{One{y}, Nought{}, One{z}}
        case Three{y, z, w}:
          More{One{y}, Nought{}, Two{z, w}}
    case Single{Pair{x, y}}:
      More{Two{x, y}, Nought{}, u}
    case Single{Triple{x, y, z}}:
      More{One{x}, Single{Pair{y, z}}, u}
    case More{One{Pair{x, y}}, q1, u1}:
      More{Two{x, y}, more0(Tuple<A>, q1, u1), u}
    case More{One{Triple{x, y, z}}, q1, u1}:
      More{One{x}, More{One{Pair{y, z}}, q1, u1}, u}
    case More{Two{Pair{x, y}, y1}, q1, u1}:
      More{Two{x, y}, More{One{y1}, q1, u1}, u}
    case More{Two{Triple{x, y, z}, y1}, q1, u1}:
      More{One{x}, More{Two{Pair{y, z}, y1}, q1, u1}, u}
    case More{Three{Pair{x, y}, y1, z1}, q1, u1}:
      More{Two{x, y}, More{Two{y1, z1}, q1, u1}, u}
    case More{Three{Triple{x, y, z}, y1, z1}, q1, u1}:
      More{One{x}, More{Three{Pair{y, z}, y1, z1}, q1, u1}, u}

# uncons, with the first element at the front of the pair; an empty seq
# (Koka raises) gives the default
def uncons(-A: Data, d: A, s: Seq<A>) -> A & Seq<A>:
  match s:
    case Nought{}:
      (d, Nought{})
    case Single{x}:
      (x, Nought{})
    case More{Three{x, y, z}, q, u}:
      (x, More{Two{y, z}, q, u})
    case More{Two{x, y}, q, u}:
      (x, More{One{y}, q, u})
    case More{One{x}, q, u}:
      (x, more0(A, q, u))

def rotate.fin(r: U32 & Seq<U32>) -> Seq<U32>:
  (x, s) = r
  snoc(U32, s, x)

# iterate: n times, uncons the front and snoc it to the back
def iterate(n: Nat, s: Seq<U32>) -> Seq<U32>:
  match n:
    case 0n:
      s
    case 1n+p:
      iterate(p, rotate.fin(uncons(U32, 0, s)))

# snoc n, n-1, ..., 1
def build(+n: Nat, s: Seq<U32>) -> Seq<U32>:
  match n:
    case 0n:
      s
    case 1n+p:
      build(p, snoc(U32, s, U32.from_nat(1n+p)))

def test(k: Nat, +n: Nat, +acc: U32) -> U32:
  match k:
    case 0n:
      acc
    case 1n+p:
      +s = build(n, Nought{})
      test(p, n, U32.add(acc, head(U32, 0, iterate(Nat.mul(n, 3n), s))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(100000n, List.length(&1, String, args))
    IO.print("total: " ++ U32.show(test(Nat.div(10000000n, Nat.max(n, 1n)), n, 0)))
