# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of smarr/are-we-fast-yet @ f35aed0a61, benchmarks/JavaScript/havlak.js
# (Are We Fast Yet, Havlak: Havlak's loop recognition, after Robert Hundt's
# "Loop Recognition in C++/Java/Go/Scala" benchmark, with the collections of
# AWFY's som.js); deviations in awfy/README.md.
# Licence: Apache-2.0 (LICENSES/awfy-havlak-Apache-2.0, for the program it ports).
#
# LoopTesterApp.main(1500, 50, 10, 10, 5): build a small control-flow graph and
# find its loops 1500 times into one loop structure graph, grow the graph to
# 5213 basic blocks (10 x 10 x 5 nested loops of two diamonds each), find its
# loops once into that graph and 50 more times into fresh ones, then compute
# the loop nesting levels. It answers [numLoops, numNodes], which AWFY
# verifies as [6102, 5213] for 1500 dummy loops.
#
# State: the graph's basic blocks are BB records (in and out edges as lists
# of block names) in an Array indexed by block name, grown by doubling like
# AWFY's Vector; a loop structure graph is its SimpleLoop records in an Array
# indexed by loop counter, grown the same way. The loop finder's
# UnionFindNodes are three U32 Arrays indexed by DFS number (parent, block,
# loop), beside last, header, type, nonBackPreds and backPreds, also indexed
# by DFS number, and number (an IdentityDictionary in the reference)
# indexed by block name; all of it rides in one record F, read and written
# through the accessors below. Sets and Vectors of ids are lists in insertion
# order, searched linearly as som.js's are. The reference's while loops
# (findSet, the work list, the DFS and the nesting recursion over ids) are
# @unsafe. The harness runs main 15 x length(IO.args) times.

import Base

# Ids: AWFY's Vector and IdentitySet of ids, a list in insertion order
type Ids is Data:
  INil{}
  ICons{head: U32, tail: Ids}

# a Set (nonBackPreds): its size beside its items, as som.js keeps lastIdx
type PSet is Data:
  PSet{size: U32, items: Ids}

# a BasicBlock: its in and out edges, as block names; NoBB is an empty slot
# of the basicBlockMap Vector
type BB is Data:
  NoBB{}
  BB{ins: Ids, outs: Ids}

# a BasicBlockEdge
type Edges is Data:
  ENil{}
  ECons{from: U32, to: U32, rest: Edges}

# a SimpleLoop; parent and header are ids, NONE when null
type SLoop is Data:
  SLoop{reducible: Bool, parent: U32, is_root: Bool, nesting: U32, depth: U32,
        blocks: Ids, children: Ids, header: U32, counter: U32}

# a LoopStructureGraph: its loops Vector (an Array of 2^depth slots, of which
# count are used, doubled when full) is indexed by the loop's counter
type Lsg is Type:
  Lsg{loops: Array<SLoop>, depth: Nat, cap: U32, count: U32}

# a ControlFlowGraph: the basicBlockMap Vector indexed by block name, as Lsg;
# start is the start node's name
type Cfg is Type:
  Cfg{blocks: Array<BB>, depth: Nat, cap: U32, size: U32, start: U32, edges: Edges}

def NONE() -> U32:
  4294967295

def UNVISITED() -> U32:
  2147483647

# the block types of HavlakLoopFinder (strings in the reference)
def BB_NONHEADER() -> U32:
  0

def BB_REDUCIBLE() -> U32:
  1

def BB_SELF() -> U32:
  2

def BB_IRREDUCIBLE() -> U32:
  3

def BB_DEAD() -> U32:
  4

# Ids
# ---

# Vector.append: a walk to the end
def Ids.append(xs: Ids, +x: U32) -> Ids:
  match xs:
    case INil{}:
      ICons{x, INil{}}
    case ICons{h, t}:
      ICons{h, Ids.append(t, x)}

def Ids.add.cons(+h: U32, r: Ids & Bool) -> Ids & Bool:
  (t, added) = r
  (ICons{h, t}, added)

# the walk of Ids.add: eq says whether the head of xs is x
def Ids.add.go(xs: Ids, eq: Bool, +x: U32) -> Ids & Bool:
  match xs eq:
    case INil{} _:
      (ICons{x, INil{}}, True{})
    case ICons{h, t} True{}:
      (ICons{h, t}, False{})
    case ICons{+h, INil{}} False{}:
      (ICons{h, ICons{x, INil{}}}, True{})
    case ICons{+h, ICons{+h2, t2}} False{}:
      Ids.add.cons(h, Ids.add.go(ICons{h2, t2}, U32.is_eq(h2, x), x))

# IdentitySet.add (and Vector.hasSome then append): a linear search for x,
# then x appended if absent; answers whether it was added
def Ids.add(xs: Ids, +x: U32) -> Ids & Bool:
  match xs:
    case INil{}:
      (ICons{x, INil{}}, True{})
    case ICons{+h, t}:
      Ids.add.go(ICons{h, t}, U32.is_eq(h, x), x)

def Ids.added(r: Ids & Bool) -> Ids:
  (xs, b) = r
  xs

def Ids.copy.cons(+h: U32, r: Ids & Ids) -> Ids & Ids:
  (a, b) = r
  (ICons{h, a}, ICons{h, b})

# Vector.forEach(append): a copy
def Ids.copy(xs: Ids) -> Ids & Ids:
  match xs:
    case INil{}:
      (INil{}, INil{})
    case ICons{+h, t}:
      Ids.copy.cons(h, Ids.copy(t))

def Ids.reverse(xs: Ids, acc: Ids) -> Ids:
  match xs:
    case INil{}:
      acc
    case ICons{h, t}:
      Ids.reverse(t, ICons{h, acc})

def PSet.add.k(+n: U32, r: Ids & Bool) -> PSet:
  (xs, added) = r
  PSet{U32.add(n, Bool.to_u32(added)), xs}

# Set.add
def PSet.add(s: PSet, +x: U32) -> PSet:
  match s:
    case PSet{+n, xs}:
      PSet.add.k(n, Ids.add(xs, x))

# Vectors of records
# ------------------
# Vector.append on a full Vector copies its storage into one twice as long;
# here an Array of one more level, the elements moved over one by one.

def NO_LOOP() -> SLoop:
  SLoop{False{}, NONE(), False{}, 0, 0, INil{}, INil{}, NONE(), 0}

def loops.move.one(+i: U32, new: Array<SLoop>, r: Array<SLoop> & SLoop) -> Array<SLoop> & Array<SLoop>:
  (old, x) = r
  (old, Array.set(SLoop, new, i, x))

def loops.move(n: Nat, +i: U32, r: Array<SLoop> & Array<SLoop>) -> Array<SLoop>:
  match n:
    case 0n:
      (old, new) = r
      new
    case 1n+p:
      (old, new) = r
      loops.move(p, U32.inc(i), loops.move.one(i, new, Array.swap(SLoop, old, i, NO_LOOP())))

def blocks.move.one(+i: U32, new: Array<BB>, r: Array<BB> & BB) -> Array<BB> & Array<BB>:
  (old, x) = r
  (old, Array.set(BB, new, i, x))

def blocks.move(n: Nat, +i: U32, r: Array<BB> & Array<BB>) -> Array<BB>:
  match n:
    case 0n:
      (old, new) = r
      new
    case 1n+p:
      (old, new) = r
      blocks.move(p, U32.inc(i), blocks.move.one(i, new, Array.swap(BB, old, i, NoBB{})))

# LoopStructureGraph
# ------------------

# new LoopStructureGraph(): the root loop, counter 0, nesting level 0 (so isRoot)
def Lsg.new() -> Lsg:
  Lsg{Array.set(SLoop, Array.new(SLoop, 4n, NO_LOOP()), 0,
    SLoop{True{}, NONE(), True{}, 0, 0, INil{}, INil{}, NONE(), 0}), 4n, 16, 1}

def Lsg.append.k(x: SLoop, +count: U32, loops: Array<SLoop>, d: Nat, +cap: U32) -> Lsg & U32:
  (Lsg{Array.set(SLoop, loops, count, x), d, cap, U32.inc(count)}, count)

def Lsg.append.fit(x: SLoop, loops: Array<SLoop>, +d: Nat, +cap: U32, +count: U32, full: Bool) -> Lsg & U32:
  match full:
    case True{}:
      Lsg.append.k(x, count, loops.move(U32.to_nat(count), 0, (loops, Array.new(SLoop, 1n+d, NO_LOOP()))),
        1n+d, U32.shl(cap))
    case False{}:
      Lsg.append.k(x, count, loops, d, cap)

# loops.append, answering the new loop's index
def Lsg.append(l: Lsg, x: SLoop) -> Lsg & U32:
  match l:
    case Lsg{loops, d, +cap, +count}:
      Lsg.append.fit(x, loops, d, cap, count, U32.is_eq(count, cap))

# createNewLoop(bb, isReducible): counter = loopCounter = the loop's index
def Lsg.create(l: Lsg, +bb: U32, reducible: Bool) -> Lsg & U32:
  match l:
    case Lsg{loops, d, cap, +count}:
      Lsg.append(Lsg{loops, d, cap, count},
        SLoop{reducible, NONE(), False{}, 0, 0, ICons{bb, INil{}}, INil{}, bb, count})

def loops.set_parent.k(+c: U32, +p: U32, r: Array<SLoop> & SLoop) -> Array<SLoop>:
  match r:
    case (loops, SLoop{rd, par, ir, ne, de, bl, ch, he, co}):
      Array.set(SLoop, loops, p, SLoop{rd, par, ir, ne, de, bl, Ids.added(Ids.add(ch, c)), he, co})

def loops.set_parent.p(+c: U32, +p: U32, r: Array<SLoop> & SLoop) -> Array<SLoop>:
  match r:
    case (loops, SLoop{rd, _, ir, ne, de, bl, ch, he, co}):
      loops.set_parent.k(c, p, Array.swap(SLoop, Array.set(SLoop, loops, c, SLoop{rd, p, ir, ne, de, bl, ch, he, co}), p, NO_LOOP()))

# SimpleLoop.setParent: child.parent = parent; parent.children.add(child)
def loops.set_parent(loops: Array<SLoop>, +c: U32, +p: U32) -> Array<SLoop>:
  loops.set_parent.p(c, p, Array.swap(SLoop, loops, c, NO_LOOP()))

def loops.add_node.k(+l: U32, +bb: U32, r: Array<SLoop> & SLoop) -> Array<SLoop>:
  match r:
    case (loops, SLoop{rd, par, ir, ne, de, bl, ch, he, co}):
      Array.set(SLoop, loops, l, SLoop{rd, par, ir, ne, de, Ids.added(Ids.add(bl, bb)), ch, he, co})

# SimpleLoop.addNode: basicBlocks.add(bb)
def loops.add_node(loops: Array<SLoop>, +l: U32, +bb: U32) -> Array<SLoop>:
  loops.add_node.k(l, bb, Array.swap(SLoop, loops, l, NO_LOOP()))

def Lsg.set_parent(l: Lsg, +c: U32, +p: U32) -> Lsg:
  match l:
    case Lsg{loops, d, cap, count}:
      Lsg{loops.set_parent(loops, c, p), d, cap, count}

def Lsg.add_node(l: Lsg, +lp: U32, +bb: U32) -> Lsg:
  match l:
    case Lsg{loops, d, cap, count}:
      Lsg{loops.add_node(loops, lp, bb), d, cap, count}

# calculateNestingLevel, first half: link every loop that is not the root and
# has no parent to the root
def nest.link.if(loops: Array<SLoop>, +i: U32, link: Bool) -> Array<SLoop>:
  match link:
    case True{}:
      loops.set_parent(loops, i, 0)
    case False{}:
      loops

def nest.link.one(+i: U32, r: Array<SLoop> & SLoop) -> Array<SLoop>:
  match r:
    case (loops, SLoop{rd, +par, +ir, ne, de, bl, ch, he, co}):
      nest.link.if(Array.set(SLoop, loops, i, SLoop{rd, par, ir, ne, de, bl, ch, he, co}), i,
        Bool.not(ir) && U32.is_eq(par, NONE()))

def nest.link(n: Nat, +i: U32, loops: Array<SLoop>) -> Array<SLoop>:
  match n:
    case 0n:
      loops
    case 1n+p:
      nest.link(p, U32.inc(i), nest.link.one(i, Array.swap(SLoop, loops, i, NO_LOOP())))

# nestingLevel = max(nestingLevel, 1 + child's); setNestingLevel(0) sets isRoot
def nest.level.set(+l: U32, +nc: U32, r: Array<SLoop> & SLoop) -> Array<SLoop>:
  match r:
    case (loops, SLoop{rd, par, ir, +ne, de, bl, ch, he, co}):
      +m = U32.max(ne, U32.inc(nc))
      Array.set(SLoop, loops, l, SLoop{rd, par, ir || U32.is_zero(m), m, de, bl, ch, he, co})

def nest.level.k(+l: U32, r: Array<SLoop> & SLoop) -> Array<SLoop>:
  match r:
    case (loops, SLoop{_, _, _, +nc, _, _, _, _, _}):
      nest.level.set(l, nc, Array.swap(SLoop, loops, l, NO_LOOP()))

def nest.level(loops: Array<SLoop>, +l: U32, +c: U32) -> Array<SLoop>:
  nest.level.k(l, Array.get(SLoop, loops, c))

def nest.rec.k(+l: U32, +d: U32, r: Array<SLoop> & SLoop) -> Array<SLoop> & Ids:
  match r:
    case (loops, SLoop{rd, par, ir, ne, _, bl, +ch, he, co}):
      (Array.set(SLoop, loops, l, SLoop{rd, par, ir, ne, d, bl, ch, he, co}), ch)

# calculateNestingLevelRec: a recursion down the loop tree, which the
# checker cannot see shrink (children are ids)
@unsafe def nest.kids(r: Array<SLoop> & Ids, +l: U32, +d: U32) -> Array<SLoop>:
  match r:
    case (loops, INil{}):
      loops
    case (loops, ICons{+c, rest}):
      nest.kids((nest.level(nest.rec(loops, c, U32.inc(d)), l, c), rest), l, d)

@unsafe def nest.rec(loops: Array<SLoop>, +l: U32, +d: U32) -> Array<SLoop>:
  nest.kids(nest.rec.k(l, d, Array.swap(SLoop, loops, l, NO_LOOP())), l, d)

def Lsg.nesting(l: Lsg) -> Lsg:
  match l:
    case Lsg{loops, d, cap, +count}:
      Lsg{nest.rec(nest.link(U32.to_nat(count), 0, loops), 0, 0), d, cap, count}

def Lsg.count(l: Lsg) -> U32:
  match l:
    case Lsg{loops, d, cap, count}:
      count

# ControlFlowGraph
# ----------------

def Cfg.new() -> Cfg:
  Cfg{Array.new(BB, 4n, NoBB{}), 4n, 16, 0, NONE(), ENil{}}

def Cfg.node.start(blocks: Array<BB>, d: Nat, +cap: U32, +size: U32, +start: U32, edges: Edges, +name: U32) -> Cfg:
  Cfg{blocks, d, cap, size, Bool.pick(U32, U32.is_eq(size, 1), name, start), edges}

def Cfg.node.k(d: Nat, +cap: U32, +size: U32, start: U32, edges: Edges, +name: U32, r: Array<BB> & BB) -> Cfg:
  match r:
    case (blocks, NoBB{}):
      Cfg.node.start(Array.set(BB, blocks, name, BB{INil{}, INil{}}), d, cap, U32.max(size, U32.inc(name)), start, edges, name)
    case (blocks, BB{i, o}):
      Cfg.node.start(Array.set(BB, blocks, name, BB{i, o}), d, cap, size, start, edges, name)

# basicBlockMap.atPut grows the storage by doubling until it holds name
def Cfg.node.fit(fuel: Nat, blocks: Array<BB>, +d: Nat, +cap: U32, size: U32, start: U32, edges: Edges, +name: U32,
                 fits: Bool) -> Cfg:
  match fuel fits:
    case 1n+p False{}:
      Cfg.node.fit(p, blocks.move(U32.to_nat(cap), 0, (blocks, Array.new(BB, 1n+d, NoBB{}))), 1n+d, U32.shl(cap),
        size, start, edges, name, U32.is_lt(name, U32.shl(cap)))
    case _ _:
      Cfg.node.k(d, cap, size, start, edges, name, Array.get(BB, blocks, name))

# createNode(name): the block named name, made if absent; the start node is
# the one made or found while the map holds one block
def Cfg.node(g: Cfg, +name: U32) -> Cfg:
  match g:
    case Cfg{blocks, d, +cap, size, start, edges}:
      Cfg.node.fit(32n, blocks, d, cap, size, start, edges, name, U32.is_lt(name, cap))

def BB.add_out(r: Array<BB> & BB, +from: U32, +to: U32) -> Array<BB>:
  match r:
    case (blocks, BB{i, o}):
      Array.set(BB, blocks, from, BB{i, Ids.append(o, to)})
    case (blocks, NoBB{}):
      blocks

def BB.add_in(r: Array<BB> & BB, +from: U32, +to: U32) -> Array<BB>:
  match r:
    case (blocks, BB{i, o}):
      Array.set(BB, blocks, to, BB{Ids.append(i, from), o})
    case (blocks, NoBB{}):
      blocks

def Cfg.edge.k(+from: U32, +to: U32, g: Cfg) -> Cfg:
  match g:
    case Cfg{blocks, d, cap, size, start, edges}:
      b1 = BB.add_out(Array.swap(BB, blocks, from, NoBB{}), from, to)
      b2 = BB.add_in(Array.swap(BB, b1, to, NoBB{}), from, to)
      Cfg{b2, d, cap, size, start, ECons{from, to, edges}}

# new BasicBlockEdge(cfg, from, to): both blocks made if absent, the edge
# added to from's out edges, to's in edges and the graph's edge list
def Cfg.edge(g: Cfg, +from: U32, +to: U32) -> Cfg:
  Cfg.edge.k(from, to, Cfg.node(Cfg.node(g, from), to))

def Cfg.size(g: Cfg) -> Cfg & U32:
  match g:
    case Cfg{blocks, d, cap, +size, start, edges}:
      (Cfg{blocks, d, cap, size, start, edges}, size)

# The loop finder's state
# -----------------------
# HavlakLoopFinder's arrays, indexed by DFS number: the UnionFindNodes as
# three arrays (parent, bb, loop: lp), last, header, type (ty), nonBackPreds
# (nbp) and backPreds (bp); number (an IdentityDictionary from block to DFS
# number in the reference) indexed by block name; the graph's blocks and the
# LoopStructureGraph being filled ride along.
type F is Type:
  F{blocks: Array<BB>, number: Array<U32>, parent: Array<U32>, bb: Array<U32>, lp: Array<U32>,
    last: Array<U32>, header: Array<U32>, ty: Array<U32>, nbp: Array<PSet>, bp: Array<Ids>, lsg: Lsg}

def F.number.k(blocks: Array<BB>, parent: Array<U32>, bb: Array<U32>, lp: Array<U32>, last: Array<U32>, header: Array<U32>, ty: Array<U32>, nbp: Array<PSet>, bp: Array<Ids>, lsg: Lsg,
    r: Array<U32> & U32) -> F & U32:
  (number, v) = r
  (F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}, v)

# number[i]
def F.number(f: F, +i: U32) -> F & U32:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F.number.k(blocks, parent, bb, lp, last, header, ty, nbp, bp, lsg, number[i])

# number[i] <- v
def F.set_number(f: F, +i: U32, v: U32) -> F:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F{blocks, number[i] <- v, parent, bb, lp, last, header, ty, nbp, bp, lsg}

def F.parent.k(blocks: Array<BB>, number: Array<U32>, bb: Array<U32>, lp: Array<U32>, last: Array<U32>, header: Array<U32>, ty: Array<U32>, nbp: Array<PSet>, bp: Array<Ids>, lsg: Lsg,
    r: Array<U32> & U32) -> F & U32:
  (parent, v) = r
  (F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}, v)

# parent[i]
def F.parent(f: F, +i: U32) -> F & U32:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F.parent.k(blocks, number, bb, lp, last, header, ty, nbp, bp, lsg, parent[i])

# parent[i] <- v
def F.set_parent(f: F, +i: U32, v: U32) -> F:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F{blocks, number, parent[i] <- v, bb, lp, last, header, ty, nbp, bp, lsg}

def F.bb.k(blocks: Array<BB>, number: Array<U32>, parent: Array<U32>, lp: Array<U32>, last: Array<U32>, header: Array<U32>, ty: Array<U32>, nbp: Array<PSet>, bp: Array<Ids>, lsg: Lsg,
    r: Array<U32> & U32) -> F & U32:
  (bb, v) = r
  (F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}, v)

# bb[i]
def F.bb(f: F, +i: U32) -> F & U32:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F.bb.k(blocks, number, parent, lp, last, header, ty, nbp, bp, lsg, bb[i])

def F.lp.k(blocks: Array<BB>, number: Array<U32>, parent: Array<U32>, bb: Array<U32>, last: Array<U32>, header: Array<U32>, ty: Array<U32>, nbp: Array<PSet>, bp: Array<Ids>, lsg: Lsg,
    r: Array<U32> & U32) -> F & U32:
  (lp, v) = r
  (F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}, v)

# lp[i]
def F.lp(f: F, +i: U32) -> F & U32:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F.lp.k(blocks, number, parent, bb, last, header, ty, nbp, bp, lsg, lp[i])

# lp[i] <- v
def F.set_lp(f: F, +i: U32, v: U32) -> F:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F{blocks, number, parent, bb, lp[i] <- v, last, header, ty, nbp, bp, lsg}

def F.last.k(blocks: Array<BB>, number: Array<U32>, parent: Array<U32>, bb: Array<U32>, lp: Array<U32>, header: Array<U32>, ty: Array<U32>, nbp: Array<PSet>, bp: Array<Ids>, lsg: Lsg,
    r: Array<U32> & U32) -> F & U32:
  (last, v) = r
  (F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}, v)

# last[i]
def F.last(f: F, +i: U32) -> F & U32:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F.last.k(blocks, number, parent, bb, lp, header, ty, nbp, bp, lsg, last[i])

# last[i] <- v
def F.set_last(f: F, +i: U32, v: U32) -> F:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F{blocks, number, parent, bb, lp, last[i] <- v, header, ty, nbp, bp, lsg}

# header[i] <- v
def F.set_header(f: F, +i: U32, v: U32) -> F:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F{blocks, number, parent, bb, lp, last, header[i] <- v, ty, nbp, bp, lsg}

def F.ty.k(blocks: Array<BB>, number: Array<U32>, parent: Array<U32>, bb: Array<U32>, lp: Array<U32>, last: Array<U32>, header: Array<U32>, nbp: Array<PSet>, bp: Array<Ids>, lsg: Lsg,
    r: Array<U32> & U32) -> F & U32:
  (ty, v) = r
  (F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}, v)

# ty[i]
def F.ty(f: F, +i: U32) -> F & U32:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F.ty.k(blocks, number, parent, bb, lp, last, header, nbp, bp, lsg, ty[i])

# ty[i] <- v
def F.set_ty(f: F, +i: U32, v: U32) -> F:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F{blocks, number, parent, bb, lp, last, header, ty[i] <- v, nbp, bp, lsg}


# UnionFindNode.initNode(bb, dfsNumber): parent = itself, bb, loop = null
def F.init_node(f: F, +i: U32, +b: U32) -> F:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F{blocks, number, parent[i] <- i, bb[i] <- b, lp[i] <- NONE(), last, header, ty, nbp, bp, lsg}

def F.block.k(number: Array<U32>, parent: Array<U32>, bb: Array<U32>, lp: Array<U32>, last: Array<U32>,
              header: Array<U32>, ty: Array<U32>, nbp: Array<PSet>, bp: Array<Ids>, lsg: Lsg,
              r: Array<BB> & BB) -> F & BB:
  (blocks, x) = r
  (F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}, x)

# the BasicBlock named b
def F.block(f: F, +b: U32) -> F & BB:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F.block.k(number, parent, bb, lp, last, header, ty, nbp, bp, lsg, Array.get(BB, blocks, b))

def F.outs.k(r: F & BB) -> F & Ids:
  match r:
    case (f, BB{i, o}):
      (f, o)
    case (f, NoBB{}):
      (f, INil{})

# getOutEdges
def F.outs(f: F, +b: U32) -> F & Ids:
  F.outs.k(F.block(f, b))

def F.ins.k(r: F & BB) -> F & Ids:
  match r:
    case (f, BB{i, o}):
      (f, i)
    case (f, NoBB{}):
      (f, INil{})

# getInEdges
def F.ins(f: F, +b: U32) -> F & Ids:
  F.ins.k(F.block(f, b))

def F.bp.k(blocks: Array<BB>, number: Array<U32>, parent: Array<U32>, bb: Array<U32>, lp: Array<U32>,
           last: Array<U32>, header: Array<U32>, ty: Array<U32>, nbp: Array<PSet>, lsg: Lsg,
           r: Array<Ids> & Ids) -> F & Ids:
  (bp, xs) = r
  (F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}, xs)

# backPreds[w], taken out (stepD is its only reader)
def F.take_bp(f: F, +w: U32) -> F & Ids:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F.bp.k(blocks, number, parent, bb, lp, last, header, ty, nbp, lsg, Array.swap(Ids, bp, w, INil{}))

def bp.append(+w: U32, +v: U32, r: Array<Ids> & Ids) -> Array<Ids>:
  (bp, xs) = r
  Array.set(Ids, bp, w, Ids.append(xs, v))

# backPreds.at(w).append(v)
def F.bp_append(f: F, +w: U32, +v: U32) -> F:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp.append(w, v, Array.swap(Ids, bp, w, INil{})), lsg}

def F.nbp.k(blocks: Array<BB>, number: Array<U32>, parent: Array<U32>, bb: Array<U32>, lp: Array<U32>,
            last: Array<U32>, header: Array<U32>, ty: Array<U32>, bp: Array<Ids>, lsg: Lsg,
            r: Array<PSet> & PSet) -> F & PSet:
  (nbp, s) = r
  (F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}, s)

# nonBackPreds.at(x)
def F.nbp(f: F, +x: U32) -> F & PSet:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F.nbp.k(blocks, number, parent, bb, lp, last, header, ty, bp, lsg, Array.get(PSet, nbp, x))

def nbp.add(+w: U32, +v: U32, r: Array<PSet> & PSet) -> Array<PSet>:
  (nbp, s) = r
  Array.set(PSet, nbp, w, PSet.add(s, v))

# nonBackPreds.at(w).add(v)
def F.nbp_add(f: F, +w: U32, +v: U32) -> F:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F{blocks, number, parent, bb, lp, last, header, ty, nbp.add(w, v, Array.swap(PSet, nbp, w, PSet{0, INil{}})), bp, lsg}

def F.lsg.k(blocks: Array<BB>, number: Array<U32>, parent: Array<U32>, bb: Array<U32>, lp: Array<U32>,
            last: Array<U32>, header: Array<U32>, ty: Array<U32>, nbp: Array<PSet>, bp: Array<Ids>,
            r: Lsg & U32) -> F & U32:
  (lsg, l) = r
  (F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}, l)

# lsg.createNewLoop(bb, reducible)
def F.new_loop(f: F, +b: U32, reducible: Bool) -> F & U32:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F.lsg.k(blocks, number, parent, bb, lp, last, header, ty, nbp, bp, Lsg.create(lsg, b, reducible))

# loop c's setParent(p)
def F.set_parent_loop(f: F, +c: U32, +p: U32) -> F:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, Lsg.set_parent(lsg, c, p)}

# loop l's addNode(b)
def F.add_node(f: F, +l: U32, +b: U32) -> F:
  match f:
    case F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}:
      F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, Lsg.add_node(lsg, l, b)}

# HavlakLoopFinder
# ----------------

def anc.k(+v: U32, r: F & U32) -> F & Bool:
  (f, +lw) = r
  (f, U32.is_le(v, lw))

def anc.if(f: F, +w: U32, +v: U32, le: Bool) -> F & Bool:
  match le:
    case True{}:
      anc.k(v, F.last(f, w))
    case False{}:
      (f, False{})

# isAncestor(w, v): w <= v && v <= last[w]
def anc(f: F, +w: U32, +v: U32) -> F & Bool:
  anc.if(f, w, v, U32.is_le(w, v))

# UnionFindNode.findSet: walk up the parents; every node passed whose parent
# is not a root is then pointed at the start node's own parent (the
# reference's path compression: `iter.union(this.parent)`)
def find.compress(xs: Ids, +p0: U32, f: F) -> F:
  match xs:
    case INil{}:
      f
    case ICons{+x, rest}:
      find.compress(rest, p0, F.set_parent(f, x, p0))

@unsafe def find.push(f: F, +node: U32, +pn: U32, +p0: U32, xs: Ids, push: Bool) -> F & U32:
  match push:
    case True{}:
      find.walk(f, pn, p0, ICons{node, xs})
    case False{}:
      find.walk(f, pn, p0, xs)

@unsafe def find.gp(+node: U32, +pn: U32, +p0: U32, xs: Ids, r: F & U32) -> F & U32:
  (f, +ppn) = r
  find.push(f, node, pn, p0, xs, U32.is_ne(pn, ppn))

@unsafe def find.root(f: F, +node: U32, +pn: U32, +p0: U32, xs: Ids, root: Bool) -> F & U32:
  match root:
    case True{}:
      (find.compress(xs, p0, f), node)
    case False{}:
      find.gp(node, pn, p0, xs, F.parent(f, pn))

@unsafe def find.walk.k(+node: U32, +p0: U32, xs: Ids, r: F & U32) -> F & U32:
  (f, +pn) = r
  find.root(f, node, pn, p0, xs, U32.is_eq(node, pn))

@unsafe def find.walk(f: F, +node: U32, +p0: U32, xs: Ids) -> F & U32:
  find.walk.k(node, p0, xs, F.parent(f, node))

@unsafe def find.start(+x: U32, r: F & U32) -> F & U32:
  (f, +p0) = r
  find.walk(f, x, p0, INil{})

@unsafe def find_set(f: F, +x: U32) -> F & U32:
  find.start(x, F.parent(f, x))

# doDFS
@unsafe def dfs.after(+cur: U32, rest: Ids, r: F & U32) -> F & U32:
  (f, +l) = r
  dfs.outs(f, rest, l, cur)

@unsafe def dfs.visit(f: F, +t: U32, rest: Ids, +last_id: U32, +cur: U32, unvisited: Bool) -> F & U32:
  match unvisited:
    case True{}:
      dfs.after(cur, rest, dfs(f, t, U32.inc(last_id)))
    case False{}:
      dfs.outs(f, rest, last_id, cur)

@unsafe def dfs.num(+t: U32, rest: Ids, +last_id: U32, +cur: U32, r: F & U32) -> F & U32:
  (f, +n) = r
  dfs.visit(f, t, rest, last_id, cur, U32.is_eq(n, UNVISITED()))

@unsafe def dfs.outs(f: F, xs: Ids, +last_id: U32, +cur: U32) -> F & U32:
  match xs:
    case INil{}:
      (F.set_last(f, cur, last_id), last_id)
    case ICons{+t, rest}:
      dfs.num(t, rest, last_id, cur, F.number(f, t))

@unsafe def dfs.start(+cur: U32, r: F & Ids) -> F & U32:
  (f, xs) = r
  dfs.outs(f, xs, cur, cur)

@unsafe def dfs(f: F, +b: U32, +cur: U32) -> F & U32:
  dfs.start(cur, F.outs(F.set_number(F.init_node(f, cur, b), b, cur), b))

# identifyEdges / processEdges
def edge.anc(+w: U32, +v: U32, r: F & Bool) -> F:
  match r:
    case (f, True{}):
      F.bp_append(f, w, v)
    case (f, False{}):
      F.nbp_add(f, w, v)

def edge.if(f: F, +w: U32, +v: U32, unvisited: Bool) -> F:
  match unvisited:
    case True{}:
      f
    case False{}:
      edge.anc(w, v, anc(f, w, v))

def edge(+w: U32, r: F & U32) -> F:
  (f, +v) = r
  edge.if(f, w, v, U32.is_eq(v, UNVISITED()))

def edges(xs: Ids, +w: U32, f: F) -> F:
  match xs:
    case INil{}:
      f
    case ICons{+b, rest}:
      edges(rest, w, edge(w, F.number(f, b)))

def edges.start(+w: U32, r: F & Ids) -> F:
  (f, xs) = r
  edges(xs, w, f)

def identify.if(f: F, +w: U32, +b: U32, dead: Bool) -> F:
  match dead:
    case True{}:
      F.set_ty(f, w, BB_DEAD())
    case False{}:
      edges.start(w, F.ins(f, b))

def identify.one(+w: U32, r: F & U32) -> F:
  (f, +b) = r
  identify.if(f, w, b, U32.is_eq(b, NONE()))

def identify(n: Nat, +w: U32, f: F) -> F:
  match n:
    case 0n:
      f
    case 1n+p:
      identify(p, U32.inc(w), identify.one(w, F.bb(F.set_ty(F.set_header(f, w, 0), w, BB_NONHEADER()), w)))

# stepD: the sources of w's back edges, by their sets, form the pool; a back
# edge from w itself makes w BB_SELF
def stepd.app(pool: Ids, r: F & U32) -> F & Ids:
  (f, +y) = r
  (f, Ids.append(pool, y))

def stepd.if(f: F, pool: Ids, +w: U32, +v: U32, self: Bool) -> F & Ids:
  match self:
    case True{}:
      (F.set_ty(f, w, BB_SELF()), pool)
    case False{}:
      stepd.app(pool, find_set(f, v))

def stepd.one(+w: U32, +v: U32, r: F & Ids) -> F & Ids:
  (f, pool) = r
  stepd.if(f, pool, w, v, U32.is_eq(v, w))

def stepd(vs: Ids, +w: U32, r: F & Ids) -> F & Ids:
  match vs:
    case INil{}:
      r
    case ICons{+v, rest}:
      stepd(rest, w, stepd.one(w, v, r))

# stepEProcessNonBackPreds, for one non-back predecessor of x; the state is
# the finder, the pool and the work list's appended tail (reversed)
def stepe.push(f: F, +y: U32, back: Ids, r: Ids & Bool) -> F & Ids & Ids:
  match r:
    case (pool, True{}):
      (f, pool, ICons{y, back})
    case (pool, False{}):
      (f, pool, back)

def stepe.ne(f: F, +y: U32, pool: Ids, back: Ids, same: Bool) -> F & Ids & Ids:
  match same:
    case True{}:
      (f, pool, back)
    case False{}:
      stepe.push(f, y, back, Ids.add(pool, y))

def stepe.anc(+w: U32, +y: U32, pool: Ids, back: Ids, r: F & Bool) -> F & Ids & Ids:
  match r:
    case (f, False{}):
      (F.nbp_add(F.set_ty(f, w, BB_IRREDUCIBLE()), w, y), pool, back)
    case (f, True{}):
      stepe.ne(f, y, pool, back, U32.is_eq(y, w))

def stepe.y(+w: U32, pool: Ids, back: Ids, r: F & U32) -> F & Ids & Ids:
  (f, +y) = r
  stepe.anc(w, y, pool, back, anc(f, w, y))

def stepe.one(+w: U32, +it: U32, r: F & Ids & Ids) -> F & Ids & Ids:
  (f, pool, back) = r
  stepe.y(w, pool, back, find_set(f, it))

def stepe(xs: Ids, +w: U32, r: F & Ids & Ids) -> F & Ids & Ids:
  match xs:
    case INil{}:
      r
    case ICons{+it, rest}:
      stepe(rest, w, stepe.one(w, it, r))

# setLoopAttributes, for one node of the pool
def attrs.bb(+l: U32, r: F & U32) -> F:
  (f, +b) = r
  F.add_node(f, l, b)

def attrs.if(f: F, +node: U32, +l: U32, +nl: U32, none: Bool) -> F:
  match none:
    case True{}:
      attrs.bb(l, F.bb(f, node))
    case False{}:
      F.set_parent_loop(f, nl, l)

def attrs.lp(+node: U32, +l: U32, r: F & U32) -> F:
  (f, +nl) = r
  attrs.if(f, node, l, nl, U32.is_eq(nl, NONE()))

def attrs.nodes(pool: Ids, +w: U32, +l: U32, f: F) -> F:
  match pool:
    case INil{}:
      f
    case ICons{+node, rest}:
      attrs.nodes(rest, w, l, attrs.lp(node, l, F.lp(F.set_parent(F.set_header(f, node, w), node, w), node)))

def attrs.k(+w: U32, pool: Ids, r: F & U32) -> F:
  (f, +l) = r
  attrs.nodes(pool, w, l, F.set_lp(f, w, l))

# a loop for header w: createNewLoop, then setLoopAttributes
def attrs(f: F, +w: U32, +b: U32, +t: U32, pool: Ids) -> F:
  attrs.k(w, pool, F.new_loop(f, b, U32.is_ne(t, BB_IRREDUCIBLE())))

def finish.self(f: F, +w: U32, +b: U32, +t: U32, self: Bool) -> F & Bool:
  match self:
    case True{}:
      (attrs(f, w, b, t, INil{}), False{})
    case False{}:
      (f, False{})

def finish.if(f: F, +w: U32, +b: U32, +t: U32, pool: Ids) -> F & Bool:
  match pool:
    case INil{}:
      finish.self(f, w, b, t, U32.is_eq(t, BB_SELF()))
    case ICons{h, tl}:
      (attrs(f, w, b, t, ICons{h, tl}), False{})

def finish.k(+w: U32, +b: U32, pool: Ids, r: F & U32) -> F & Bool:
  (f, +t) = r
  finish.if(f, w, b, t, pool)

# the work list: front, and the appended tail reversed
@unsafe def work.after(+w: U32, +b: U32, front: Ids, r: F & Ids & Ids) -> F & Bool:
  (f, pool, back) = r
  work(f, w, b, pool, front, back)

@unsafe def work.x(+w: U32, +b: U32, pool: Ids, +x: U32, rest: Ids, back: Ids, r: F & PSet) -> F & Bool:
  match r:
    case (f, PSet{+n, items}):
      work.size(f, w, b, pool, items, rest, back, U32.is_gt(n, 32768))

# a node with more than MAXNONBACKPREDS non-back predecessors ends findLoops
@unsafe def work.size(f: F, +w: U32, +b: U32, pool: Ids, items: Ids, rest: Ids, back: Ids, over: Bool) -> F & Bool:
  match over:
    case True{}:
      (f, True{})
    case False{}:
      work.after(w, b, rest, stepe(items, w, (f, pool, back)))

@unsafe def work.back(f: F, +w: U32, +b: U32, pool: Ids, back: Ids) -> F & Bool:
  match back:
    case INil{}:
      finish.k(w, b, pool, F.ty(f, w))
    case ICons{h, t}:
      work(f, w, b, pool, Ids.reverse(ICons{h, t}, INil{}), INil{})

@unsafe def work(f: F, +w: U32, +b: U32, pool: Ids, front: Ids, back: Ids) -> F & Bool:
  match front:
    case INil{}:
      work.back(f, w, b, pool, back)
    case ICons{+x, rest}:
      work.x(w, b, pool, x, rest, back, F.nbp(f, x))

@unsafe def step.red(f: F, +w: U32, +b: U32, r: Ids & Ids) -> F & Bool:
  match r:
    case (INil{}, wl):
      work(f, w, b, INil{}, wl, INil{})
    case (ICons{h, t}, wl):
      work(F.set_ty(f, w, BB_REDUCIBLE()), w, b, ICons{h, t}, wl, INil{})

@unsafe def step.pool(+w: U32, +b: U32, r: F & Ids) -> F & Bool:
  (f, pool) = r
  step.red(f, w, b, Ids.copy(pool))

@unsafe def step.bp(+w: U32, +b: U32, r: F & Ids) -> F & Bool:
  (f, vs) = r
  step.pool(w, b, stepd(vs, w, (f, INil{})))

@unsafe def step.if(f: F, +w: U32, +b: U32, dead: Bool) -> F & Bool:
  match dead:
    case True{}:
      (f, False{})
    case False{}:
      step.bp(w, b, F.take_bp(f, w))

@unsafe def step.bb(+w: U32, r: F & U32) -> F & Bool:
  (f, +b) = r
  step.if(f, w, b, U32.is_eq(b, NONE()))

# step c for one w; once the work list has given up, the remaining w do nothing
@unsafe def step(+w: U32, r: F & Bool) -> F & Bool:
  match r:
    case (f, False{}):
      step.bb(w, F.bb(f, w))
    case (f, True{}):
      (f, True{})

# step c: w from size - 1 down to 0
@unsafe def steps(n: Nat, +w: U32, r: F & Bool) -> F & Bool:
  match n:
    case 0n:
      r
    case 1n+p:
      steps(p, U32.sub(w, 1), step(U32.sub(w, 1), r))

# the depth of an Array that holds n slots
def depth.go(fuel: Nat, ok: Bool, +d: Nat, +c: U32, +n: U32) -> Nat:
  match fuel ok:
    case _ True{}:
      d
    case 0n False{}:
      d
    case 1n+p False{}:
      depth.go(p, U32.is_ge(U32.shl(c), n), 1n+d, U32.shl(c), n)

def depth(+n: U32) -> Nat:
  depth.go(32n, U32.is_ge(1, n), 0n, 1, n)

def found.k(d: Nat, +cap: U32, +size: U32, +start: U32, edges: Edges, r: F & Bool) -> Cfg & Lsg:
  match r:
    case (F{blocks, number, parent, bb, lp, last, header, ty, nbp, bp, lsg}, _):
      (Cfg{blocks, d, cap, size, start, edges}, lsg)

@unsafe def found.dfs(+size: U32, r: F & U32) -> F & Bool:
  (f, l) = r
  steps(U32.to_nat(size), size, (F.set_header(identify(U32.to_nat(size), 0, f), 0, 0), False{}))

@unsafe def found.start(g: Cfg, lsg: Lsg, none: Bool) -> Cfg & Lsg:
  match g none:
    case _ True{}:
      (g, lsg)
    case Cfg{blocks, d, cap, +size, +start, edges} False{}:
      +dn = depth(size)
      found.k(d, cap, size, start, edges, found.dfs(size, dfs(
        F{blocks, [UNVISITED() : U32^dn], [0 : U32^dn], [NONE() : U32^dn], [NONE() : U32^dn], [0 : U32^dn],
          [0 : U32^dn], [0 : U32^dn], Array.new(PSet, dn, PSet{0, INil{}}), Array.new(Ids, dn, INil{}), lsg},
        start, 0)))

# new HavlakLoopFinder(cfg, lsg).findLoops()
@unsafe def find_loops(g: Cfg, lsg: Lsg) -> Cfg & Lsg:
  match g:
    case Cfg{blocks, d, cap, size, +start, edges}:
      found.start(Cfg{blocks, d, cap, size, start, edges}, lsg, U32.is_eq(start, NONE()))

# LoopTesterApp
# -------------

# buildStraight(start, n); answers start + n, computed by the caller
def straight(n: Nat, +s: U32, g: Cfg) -> Cfg:
  match n:
    case 0n:
      g
    case 1n+p:
      straight(p, U32.inc(s), Cfg.edge(g, s, U32.inc(s)))

# buildDiamond(start): answers start + 3
def diamond(g: Cfg, +s: U32) -> Cfg:
  Cfg.edge(Cfg.edge(Cfg.edge(Cfg.edge(g, s, U32.add(s, 1)), s, U32.add(s, 2)), U32.add(s, 1), U32.add(s, 3)),
    U32.add(s, 2), U32.add(s, 3))

# buildBaseLoop(from): header = from + 1, diamond1 = from + 4, d11 = from + 5,
# diamond2 = from + 8, footer = from + 9; answers from + 10
def base_loop(g: Cfg, +from: U32) -> Cfg:
  +header = U32.add(from, 1)
  +d1 = U32.add(from, 4)
  +d11 = U32.add(from, 5)
  +d2 = U32.add(from, 8)
  +footer = U32.add(from, 9)
  g1 = straight(1n, d2, diamond(straight(1n, d1, diamond(straight(1n, from, g), header)), d11))
  straight(1n, footer, Cfg.edge(Cfg.edge(Cfg.edge(g1, d2, d11), d1, header), footer, from))

def base_loops(n: Nat, +s: U32, g: Cfg) -> Cfg:
  match n:
    case 0n:
      g
    case 1n+p:
      base_loops(p, U32.add(s, 10), base_loop(g, s))

# constructCFG's inner loop over pparLoops: a straight block, ppparLoops base
# loops, a straight block, and an edge back to the top; n advances by
# 2 + 10 * ppparLoops
def ppar(i: Nat, +pppar: Nat, +n: U32, g: Cfg) -> Cfg & U32:
  match i:
    case 0n:
      (g, n)
    case 1n+p:
      +k = U32.add(U32.inc(n), U32.mul(10, U32.from_nat(pppar)))
      ppar(p, pppar, U32.inc(k), Cfg.edge(straight(1n, k, base_loops(pppar, U32.inc(n), straight(1n, n, g))), k, n))

def par.close(r: Cfg & U32) -> Cfg & U32:
  (g, +n) = r
  (Cfg.edge(g, n, 1), n)

# constructCFG(parLoops, pparLoops, ppparLoops); n rides beside the graph
def par(i: Nat, +ppar_n: Nat, +pppar: Nat, r: Cfg & U32) -> Cfg:
  match i:
    case 0n:
      (g, n) = r
      g
    case 1n+p:
      (g, +n) = r
      par(p, ppar_n, pppar, par.close(ppar(ppar_n, pppar, U32.inc(n), Cfg.edge(Cfg.node(g, U32.inc(n)), 2, U32.inc(n)))))

# constructSimpleCFG
def simple(g: Cfg) -> Cfg:
  Cfg.edge(Cfg.node(base_loop(Cfg.node(g, 0), 0), 1), 0, 2)

@unsafe def dummy(n: Nat, r: Cfg & Lsg) -> Cfg & Lsg:
  match n:
    case 0n:
      r
    case 1n+p:
      (g, lsg) = r
      dummy(p, find_loops(g, lsg))

@unsafe def fresh.k(r: Cfg & Lsg) -> Cfg:
  (g, lsg) = r
  g

# findLoopIterations runs, each on a new LoopStructureGraph
@unsafe def fresh(n: Nat, g: Cfg) -> Cfg:
  match n:
    case 0n:
      g
    case 1n+p:
      fresh(p, fresh.k(find_loops(g, Lsg.new())))

def result(lsg: Lsg, r: Cfg & U32) -> U32 & U32:
  (g, +nodes) = r
  (Lsg.count(Lsg.nesting(lsg)), nodes)

@unsafe def app.k(+iters: Nat, r: Cfg & Lsg) -> U32 & U32:
  (g, lsg) = r
  result(lsg, Cfg.size(fresh(iters, g)))

@unsafe def app.big(+iters: Nat, r: Cfg & Lsg) -> U32 & U32:
  (g, lsg) = r
  app.k(iters, find_loops(par(10n, 10n, 5n, (g, 2)), lsg))

# LoopTesterApp.main(numDummyLoops, findLoopIterations, 10, 10, 5): answers
# [numLoops, numNodes]
@unsafe def app(+dummies: Nat, +iters: Nat) -> U32 & U32:
  app.big(iters, dummy(dummies, (simple(Cfg.node(Cfg.new(), 0)), Lsg.new())))

# Havlak.verifyResult for innerIterations = 1500
def verify(r: U32 & U32 & Bool, x: U32 & U32) -> U32 & U32 & Bool:
  (l0, n0, ok) = r
  (+l, +n) = x
  (l, n, ok && U32.is_eq(l, 6102) && U32.is_eq(n, 5213))

@unsafe def run(n: Nat, +dummies: Nat, r: U32 & U32 & Bool) -> U32 & U32 & Bool:
  match n:
    case 0n:
      r
    case 1n+p:
      run(p, dummies, verify(r, app(dummies, 50n)))

def report(r: U32 & U32 & Bool) -> String:
  (l, n, ok) = r
  Bool.pick(String, ok, "", "incorrect result: ") ++ "loops " ++ U32.show(l) ++ ", basic blocks " ++ U32.show(n)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(15n, List.length(&1, String, args))
    IO.print(report(run(n, 1500n, (0, 0, True{}))))
