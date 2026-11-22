# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/bench/koka/binarytrees-fbip.kk
# (the Benchmarks Game's binary-trees with trees built and checked
# tail-recursively through explicit stacks); deviations in
# koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# binarytrees-fbip: binary-trees at depth N (a stretch tree, a long-lived
# tree, and for d = 4, 6, ..., N about 2^(N - d + 4) trees of depth d), each
# tree built by make-fbip (a loop over a builder stack) and counted by checkv
# (a loop over a visitor stack); sequential, where Koka runs the counts in
# parallel tasks. N = 20 + the length of IO.args: 21 with no arguments,
# Koka's default.

import Base

type Tree is Data:
  Node{left: Tree, right: Tree}
  Tip{}

# what is left to build: the right subtree of a given depth, or a node
# whose left subtree is built
type Builder is Data:
  Top{}
  BuildRight{depth: Nat, up: Builder}
  BuildNode{left: Tree, up: Builder}

type Direction is Data:
  Down{depth: Nat}
  Up{t: Tree}

# make-fbip loops between going down a left spine and going up the
# builder: Koka marks it `div`, @unsafe here
@unsafe def make_fbip(dir: Direction, builder: Builder) -> Tree:
  match dir:
    case Down{0n}:
      make_fbip(Up{Node{Tip{}, Tip{}}}, builder)
    case Down{1n+(+p)}:
      make_fbip(Down{p}, BuildRight{p, builder})
    case Up{t}:
      match builder:
        case BuildRight{depth, up}:
          make_fbip(Down{depth}, BuildNode{t, up})
        case BuildNode{l, up}:
          make_fbip(Up{Node{l, t}}, up)
        case Top{}:
          t

@unsafe def make(+depth: Nat) -> Tree:
  make_fbip(Down{depth}, Top{})

# the right subtrees still to visit
type Visit is Data:
  Done0{}
  NodeR{right: Tree, v: Visit}

# checkv: the node count, tail-recursively through the visitor (`div`)
@unsafe def checkv(t: Tree, v: Visit, +acc: U32) -> U32:
  match t:
    case Node{l, r}:
      checkv(l, NodeR{r, v}, U32.inc(acc))
    case Tip{}:
      match v:
        case NodeR{r, v1}:
          checkv(r, v1, acc)
        case Done0{}:
          acc

@unsafe def check(t: Tree) -> U32:
  checkv(t, Done0{}, 0)

# sum-count: Koka's fold(count + 1, ...) makes count + 1 trees
@unsafe def sum_count(k: Nat, +depth: Nat, +csum: U32) -> U32:
  match k:
    case 0n:
      U32.add(csum, check(make(depth)))
    case 1n+p:
      sum_count(p, depth, U32.add(csum, check(make(depth))))

@unsafe def parts(k: Nat, +partc: Nat, +depth: Nat, +s: U32) -> U32:
  match k:
    case 0n:
      s
    case 1n+p:
      parts(p, partc, depth, U32.add(s, sum_count(partc, depth, 0)))

# psum-count: eight parts of count / 8 and one of count mod 8, each a
# sum-count (Koka spawns the eight as tasks)
@unsafe def psum_count(+count: Nat, +depth: Nat) -> U32:
  +rest = sum_count(Nat.mod(count, 8n), depth, 0)
  U32.add(rest, parts(8n, Nat.div(count, 8n), depth, 0))

def show(msg: String, +depth: Nat, +check: U32) -> String:
  msg ++ " of depth " ++ Nat.show(depth) ++ "\t check: " ++ U32.show(check) ++ "\n"

# for d = min .. max step 2 (k depths left)
@unsafe def gen_depth(k: Nat, +mx: Nat, +d: Nat) -> String:
  match k:
    case 0n:
      ""
    case 1n+p:
      +count = Nat.pow(2n, Nat.sub(Nat.add(mx, 4n), d))
      show(Nat.show(count) ++ "\t trees", d, psum_count(count, d))
        ++ gen_depth(p, mx, Nat.add(d, 2n))

@unsafe def run(+mx: Nat, long: Tree) -> String:
  +lines = gen_depth(Nat.add(Nat.div(Nat.sub(mx, 4n), 2n), 1n), mx, 4n)
  lines ++ show("long lived tree", mx, check(long))

@unsafe def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +mx : Nat = Nat.max(6n, Nat.add(20n, List.length(&1, String, args)))
    +stretch : Nat = Nat.add(mx, 1n)
    IO.write(show("stretch tree", stretch, check(make(stretch))))
    IO.write(run(mx, make(mx)))
