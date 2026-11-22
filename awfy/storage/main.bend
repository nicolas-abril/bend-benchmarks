# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of smarr/are-we-fast-yet @ f35aed0a61, benchmarks/JavaScript/storage.js
# (Are We Fast Yet, Storage); deviations in awfy/README.md.
# Licence: MIT (LICENSES/awfy-MIT, for the program it ports).
#
# Storage: build a tree of depth 7 in which every inner node is an array of
# four subtrees and every leaf an array of 1 to 10 cells, the size drawn from
# AWFY's Random; count the arrays built. benchmark() answers the count, which
# AWFY verifies as 5461; the tree itself is dropped (an allocation benchmark).
# An inner node is a Node record of its four subtrees; a leaf is an
# Array<U32> of the smallest power of two of cells that holds the drawn size.
# The count and the seed are threaded in a pair. buildTreeDepth's four
# sequential calls hand their state along through helper defs, so it is
# @unsafe. The harness loop runs benchmark() 15,000 x length(IO.args) times.

import Base

type Tree is Type:
  Leaf{cells: Array<U32>}
  Node{a: Tree, b: Tree, c: Tree, d: Tree}

def Random.next(+s: U32) -> U32:
  U32.and(U32.add(U32.mul(s, 1309), 13849), 65535)

# log2 of the smallest power of two >= n, for n in 1..10
def depth_for(+n: U32) -> Nat:
  Bool.pick(Nat, U32.is_le(n, 1), 0n,
  Bool.pick(Nat, U32.is_le(n, 2), 1n,
  Bool.pick(Nat, U32.is_le(n, 4), 2n,
  Bool.pick(Nat, U32.is_le(n, 8), 3n, 4n))))

# the state: (count, seed)
@unsafe def build(+depth: Nat, s: U32 & U32) -> Tree & U32 & U32:
  match depth:
    case 0n:
      (Leaf{[0 : U32*1n]}, s)
    case 1n+p:
      (+count, +seed) = s
      build.at(p, (U32.inc(count), seed))

@unsafe def build.at(+p: Nat, s: U32 & U32) -> Tree & U32 & U32:
  match p:
    case 0n:
      (count, +seed) = s
      +r = Random.next(seed)
      (Leaf{Array.new(U32, depth_for(U32.inc(U32.mod(r, 10))), 0)}, count, r)
    case 1n+q:
      build.b(p, build(p, s))

@unsafe def build.b(+p: Nat, r: Tree & U32 & U32) -> Tree & U32 & U32:
  (a, count, seed) = r
  build.c(p, a, build(p, (count, seed)))

@unsafe def build.c(+p: Nat, a: Tree, r: Tree & U32 & U32) -> Tree & U32 & U32:
  (b, count, seed) = r
  build.d(p, a, b, build(p, (count, seed)))

@unsafe def build.d(+p: Nat, a: Tree, b: Tree, r: Tree & U32 & U32) -> Tree & U32 & U32:
  (c, count, seed) = r
  build.e(a, b, c, build(p, (count, seed)))

def build.e(a: Tree, b: Tree, c: Tree, r: Tree & U32 & U32) -> Tree & U32 & U32:
  (d, count, seed) = r
  (Node{a, b, c, d}, count, seed)

def count(r: Tree & U32 & U32) -> U32:
  (t, count, seed) = r
  count

def benchmark(+depth: Nat) -> U32:
  count(build(depth, (0, 74755)))

def run(n: Nat, +depth: Nat, r: U32 & Bool) -> U32 & Bool:
  match n:
    case 0n:
      r
    case 1n+p:
      (last, ok) = r
      +x = benchmark(depth)
      run(p, depth, (x, ok && U32.is_eq(x, 5461)))

def report(r: U32 & Bool) -> String:
  (+x, ok) = r
  Bool.pick(String, ok, U32.show(x), "incorrect result: " ++ U32.show(x))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(15000n, List.length(&1, String, args))
    IO.print(report(run(n, 7n, (0, True{}))))
