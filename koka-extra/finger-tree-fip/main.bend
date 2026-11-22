# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/fip/src/ftree/ftree-fip.kk
# (the FP^2 paper's fully-in-place finger tree, after Claessen's "Finger
# Trees Explained Anew"); deviations in koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# finger-tree-fip: finger-tree's benchmark (10,000,000 / n times: snoc n
# down to 1, then 3n times uncons the front and snoc it to the back; sum the
# heads) on the fip finger tree, whose sequences hold a front of one element
# apart (More0) from a front of a pair or a triple (More). n = 100,000 times
# the length of IO.args, the paper's size.

import Base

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
  More0{l: A, s: Seq<Tuple<A>>, r: Afew<A>}
  More{l: Tuple<A>, s: Seq<Tuple<A>>, r: Afew<A>}

def head(-A: Data, d: A, s: Seq<A>) -> A:
  match s:
    case Nought{}:
      d
    case Single{x}:
      x
    case More0{x, _, _}:
      x
    case More{Pair{x, _}, _, _}:
      x
    case More{Triple{x, _, _}, _, _}:
      x

def more0(-A: Data, q: Seq<Tuple<A>>, u: Afew<A>) -> Seq<A>:
  match q:
    case Nought{}:
      match u:
        case One{x}:
          Single{x}
        case Two{y, z}:
          More0{y, Nought{}, One{z}}
        case Three{y, z, w}:
          More0{y, Nought{}, Two{z, w}}
    case Single{Pair{x, y}}:
      More{Pair{x, y}, Nought{}, u}
    case Single{Triple{x, y, z}}:
      More0{x, Single{Pair{y, z}}, u}
    case More0{Pair{x, y}, q1, u1}:
      More{Pair{x, y}, more0(Tuple<A>, q1, u1), u}
    case More0{Triple{x, y, z}, q1, u1}:
      More0{x, More0{Pair{y, z}, q1, u1}, u}
    case More{Pair{Pair{x, y}, y1}, q1, u1}:
      More{Pair{x, y}, More0{y1, q1, u1}, u}
    case More{Pair{Triple{x, y, z}, y1}, q1, u1}:
      More0{x, More{Pair{Pair{y, z}, y1}, q1, u1}, u}
    case More{Triple{Pair{x, y}, y1, z1}, q1, u1}:
      More{Pair{x, y}, More{Pair{y1, z1}, q1, u1}, u}
    case More{Triple{Triple{x, y, z}, y1, z1}, q1, u1}:
      More0{x, More{Triple{Pair{y, z}, y1, z1}, q1, u1}, u}

# an empty sequence (Koka: a partial match) gives the default
def uncons(-A: Data, d: A, s: Seq<A>) -> A & Seq<A>:
  match s:
    case Nought{}:
      (d, Nought{})
    case Single{x}:
      (x, Nought{})
    case More{Triple{x, y, z}, q, u}:
      (x, More{Pair{y, z}, q, u})
    case More{Pair{x, y}, q, u}:
      (x, More0{y, q, u})
    case More0{x, q, u}:
      (x, more0(A, q, u))

def snoc(-A: Data, s: Seq<A>, x: A) -> Seq<A>:
  match s:
    case Nought{}:
      Single{x}
    case Single{y}:
      More0{y, Nought{}, One{x}}
    case More0{u, q, One{y}}:
      More0{u, q, Two{y, x}}
    case More{u, q, One{y}}:
      More{u, q, Two{y, x}}
    case More0{u, q, Two{y, z}}:
      More0{u, q, Three{y, z, x}}
    case More{u, q, Two{y, z}}:
      More{u, q, Three{y, z, x}}
    case More0{u, q, Three{y, z, w}}:
      More0{u, snoc(Tuple<A>, q, Pair{y, z}), Two{w, x}}
    case More{u, q, Three{y, z, w}}:
      More{u, snoc(Tuple<A>, q, Pair{y, z}), Two{w, x}}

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
