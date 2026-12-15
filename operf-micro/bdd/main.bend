# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's bdd benchmark (OCamlPro/operf-micro @ 037f56c493,
# share/operf-micro/benchmarks/bdd/bdd.ml, Xavier Leroy's OCaml translation of
# an SML program), its "build" group with its check, which is the "eval"
# group's work; deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/this-repo-MIT); the program it ports is INRIA's, under
# the Q Public License 1.0 (LICENSES/ocaml-QPL-1.0).
#
# bdd: builds the binary decision diagram of the hidden weighted bit function
# of N variables (hwb N) with hash-consed nodes: a unique table (an array of
# buckets, doubled when it holds more nodes than slots) and the memo caches of
# not and and (xor shares and's cache, as the original does), all Bend Arrays
# threaded through the build. Then evaluates the diagram on the original's
# pseudo-random assignment and checks it against the bit it must select. The
# build runs RUNS times, each from a fresh table and caches, as operf-micro's
# run_build does. Prints N, the node counter, the table's items and slots, and
# the evaluation and its expected value. N is 20; RUNS is 16 times the number
# of command-line words.

import Base

type Bdd is Data:
  BZero{}
  BOne{}
  BNode{l: Bdd, v: U32, id: U32, h: Bdd}

# the unique table: buckets, slots - 1, items, the node counter
type Tab is Type:
  Tab{htab: Array<List<&2, Bdd>>, sz1: U32, items: U32, nodec: U32}

# and's (and xor's) cache: ids and result; not's cache: id and result
type Caches is Type:
  Caches{a1: Array<U32>, a2: Array<U32>, a3: Array<Bdd>, n1: Array<U32>, n2: Array<Bdd>}

type St is Type:
  St{t: Tab, c: Caches}

def get_id(b: Bdd) -> U32:
  match b:
    case BZero{}:
      0
    case BOne{}:
      1
    case BNode{_, _, +id, _}:
      id

def hash_val(+x: U32, +y: U32, +v: U32) -> U32:
  (x * 2 + y + v * 4 : U32)

def cache_hash(+x: U32, +y: U32) -> U32:
  ((x * 2 + y) % 1999 : U32)

# Unique table
# ------------

def resize.cons(+ind: U32, +n: Bdd, r: Array<List<&2, Bdd>> & List<&2, Bdd>) -> Array<List<&2, Bdd>>:
  (na, b) = r
  Array.set(List<&2, Bdd>, na, ind, n <> b)

def resize.put(m: Bdd, +n: Bdd, +mask: U32, na: Array<List<&2, Bdd>>) -> Array<List<&2, Bdd>>:
  match m:
    case BNode{+l, +v, _, +h}:
      +ind = U32.and(hash_val(get_id(l), get_id(h), v), mask)
      resize.cons(ind, n, Array.swap(List<&2, Bdd>, na, ind, []))
    case BZero{}:
      na
    case BOne{}:
      na

# copyBucket: each node of the bucket, in order, to the head of its new bucket
def resize.bucket(b: List<&2, Bdd>, +mask: U32, na: Array<List<&2, Bdd>>) -> Array<List<&2, Bdd>>:
  match b:
    case Nil{}:
      na
    case Con{+n, rest}:
      resize.bucket(rest, mask, resize.put(n, n, mask, na))

@unsafe def resize.go(c: Nat, +i: U32, +mask: U32, old: Array<List<&2, Bdd>>, na: Array<List<&2, Bdd>>) ->
  Array<List<&2, Bdd>>:
  match c:
    case 0n:
      na
    case 1n+p:
      resize.at(p, i, mask, na, Array.swap(List<&2, Bdd>, old, i, []))

@unsafe def resize.at(c: Nat, +i: U32, +mask: U32, na: Array<List<&2, Bdd>>,
  r: Array<List<&2, Bdd>> & List<&2, Bdd>) -> Array<List<&2, Bdd>>:
  (old, b) = r
  resize.go(c, (i + 1 : U32), mask, old, resize.bucket(b, mask, na))

# resize: a table of size slots, the old one's buckets moved over in order
def resize(t: Tab, +size: U32) -> Tab:
  Tab{htab, +sz1, items, nodec} = t
  na = Array.new(List<&2, Bdd>, U32.log2(size), [])
  Tab{resize.go(U32.to_nat((sz1 + 1 : U32)), 0, (size - 1 : U32), htab, na), (size - 1 : U32), items, nodec}

def insert.last(+n: Bdd, +ind2: U32, t: Tab) -> Tab:
  Tab{htab2, +sz2, items2, nodec2} = t
  Tab{resize.cons(ind2, n, Array.swap(List<&2, Bdd>, htab2, ind2, [])), sz2, items2, nodec2}

def insert.go(htab: Array<List<&2, Bdd>>, +sz1: U32, +items: U32, nodec: U32, +idl: U32, +idh: U32,
  +v: U32, +ind: U32, bucket: List<&2, Bdd>, +n: Bdd, room: Bool) -> Tab:
  match room:
    case True{}:
      Tab{Array.set(List<&2, Bdd>, htab, ind, n <> bucket), sz1, (items + 1 : U32), nodec}
    case False{}:
      +size = (sz1 + sz1 + 2 : U32)
      insert.last(n, U32.and(hash_val(idl, idh, v), (size - 1 : U32)), resize(Tab{htab, sz1, items, nodec}, size))

# insert: the new node to the head of its bucket; when the table holds as many
# nodes as slots, double it first (and, as the original, do not count the node)
def insert(t: Tab, +idl: U32, +idh: U32, +v: U32, +ind: U32, bucket: List<&2, Bdd>, +n: Bdd) -> Tab:
  Tab{htab, +sz1, +items, nodec} = t
  insert.go(htab, sz1, items, nodec, idl, idh, v, ind, bucket, n, U32.is_le(items, sz1))

def same_node(n: Bdd, +v: U32, +idl: U32, +idh: U32) -> Bool:
  match n:
    case BNode{l, +v2, _, h}:
      U32.is_eq(v, v2) && U32.is_eq(idl, get_id(l)) && U32.is_eq(idh, get_id(h))
    case BZero{}:
      False{}
    case BOne{}:
      False{}

@unsafe def lookup(b: List<&2, Bdd>, +v: U32, +idl: U32, +idh: U32) -> Maybe<&2, Bdd>:
  match b:
    case Nil{}:
      None{}
    case Con{+n, rest}:
      lookup.at(rest, v, idl, idh, n, same_node(n, v, idl, idh))

@unsafe def lookup.at(rest: List<&2, Bdd>, +v: U32, +idl: U32, +idh: U32, +n: Bdd, hit: Bool) -> Maybe<&2, Bdd>:
  match hit:
    case True{}:
      Some{n}
    case False{}:
      lookup(rest, v, idl, idh)

def mk_node.found(m: Maybe<&2, Bdd>, t: Tab, +low: Bdd, +v: U32, +high: Bdd, +idl: U32, +idh: U32,
  +ind: U32, bucket: List<&2, Bdd>) -> Tab & Bdd:
  match m:
    case Some{n}:
      (t, n)
    case None{}:
      Tab{htab, sz1, items, nodec} = t
      +id = (nodec + 1 : U32)
      +n = {BNode{low, v, id, high} : Bdd}
      (insert(Tab{htab, sz1, items, id}, idl, idh, v, ind, bucket, n), n)

def mk_node.look(+low: Bdd, +v: U32, +high: Bdd, +idl: U32, +idh: U32, +ind: U32, +sz1: U32,
  items: U32, nodec: U32, r: Array<List<&2, Bdd>> & List<&2, Bdd>) -> Tab & Bdd:
  (htab, +bucket) = r
  mk_node.found(lookup(bucket, v, idl, idh), Tab{htab, sz1, items, nodec}, low, v, high, idl, idh, ind, bucket)

def mk_node.go(same: Bool, t: Tab, +low: Bdd, +v: U32, +high: Bdd, +idl: U32, +idh: U32) -> Tab & Bdd:
  match same:
    case True{}:
      (t, low)
    case False{}:
      Tab{htab, +sz1, items, nodec} = t
      +ind = U32.and(hash_val(idl, idh, v), sz1)
      mk_node.look(low, v, high, idl, idh, ind, sz1, items, nodec, Array.get(List<&2, Bdd>, htab, ind))

# mkNode: the node (low, v, high), from the table when it is there
def mk_node(t: Tab, +low: Bdd, +v: U32, +high: Bdd) -> Tab & Bdd:
  +idl = get_id(low)
  +idh = get_id(high)
  mk_node.go(U32.is_eq(idl, idh), t, low, v, high, idl, idh)

def mk_var.fin(c: Caches, r: Tab & Bdd) -> St & Bdd:
  (t2, n) = r
  (St{t2, c}, n)

def mk_var(s: St, +x: U32) -> St & Bdd:
  St{t, c} = s
  mk_var.fin(c, mk_node(t, BZero{}, x, BOne{}))

# Operations
# ----------

def not.hit.fin(t: Tab, a1: Array<U32>, a2: Array<U32>, a3: Array<Bdd>, n1: Array<U32>,
  r: Array<Bdd> & Bdd) -> St & Bdd:
  (n2, f) = r
  (St{t, Caches{a1, a2, a3, n1, n2}}, f)

def not.hit(s: St, +h: U32) -> St & Bdd:
  St{t, c} = s
  Caches{a1, a2, a3, n1, n2} = c
  not.hit.fin(t, a1, a2, a3, n1, Array.get(Bdd, n2, h))

def not.store.fin(+id: U32, +h: U32, c: Caches, r: Tab & Bdd) -> St & Bdd:
  Caches{a1, a2, a3, n1, n2} = c
  (t2, +f) = r
  (St{t2, Caches{a1, a2, a3, Array.set(U32, n1, h, id), Array.set(Bdd, n2, h, f)}}, f)

def not.store(+id: U32, +h: U32, s: St, +l: Bdd, +v: U32, +r: Bdd) -> St & Bdd:
  St{t, c} = s
  not.store.fin(id, h, c, mk_node(t, l, v, r))

# not (l, v, r) = mkNode (not l) v (not r), its arguments evaluated right to
# left as ocamlopt does, so that node ids come out as the reference's
@unsafe def bnot(+n: Bdd, s: St) -> St & Bdd:
  match n:
    case BZero{}:
      (s, BOne{})
    case BOne{}:
      (s, BZero{})
    case BNode{+l, +v, +id, +r}:
      St{t, c} = s
      Caches{a1, a2, a3, n1, n2} = c
      +h = (id % 1999 : U32)
      bnot.look(t, a1, a2, a3, n2, l, v, id, r, h, Array.get(U32, n1, h))

@unsafe def bnot.look(t: Tab, a1: Array<U32>, a2: Array<U32>, a3: Array<Bdd>, n2: Array<Bdd>, +l: Bdd,
  +v: U32, +id: U32, +r: Bdd, +h: U32, got: Array<U32> & U32) -> St & Bdd:
  (n1, +c1) = got
  bnot.go(St{t, Caches{a1, a2, a3, n1, n2}}, l, v, id, r, h, U32.is_eq(id, c1))

@unsafe def bnot.r(+id: U32, +h: U32, +l: Bdd, +v: U32, rr: St & Bdd) -> St & Bdd:
  (s1, +nr) = rr
  bnot.l(id, h, v, nr, bnot(l, s1))

@unsafe def bnot.l(+id: U32, +h: U32, +v: U32, +nr: Bdd, ll: St & Bdd) -> St & Bdd:
  (s2, +nl) = ll
  not.store(id, h, s2, nl, v, nr)

@unsafe def bnot.go(s: St, +l: Bdd, +v: U32, +id: U32, +r: Bdd, +h: U32, hit: Bool) -> St & Bdd:
  match hit:
    case True{}:
      not.hit(s, h)
    case False{}:
      bnot.r(id, h, l, v, bnot(r, s))

def op.hit.fin(t: Tab, a1: Array<U32>, a2: Array<U32>, n1: Array<U32>, n2: Array<Bdd>,
  r: Array<Bdd> & Bdd) -> St & Bdd:
  (a3, f) = r
  (St{t, Caches{a1, a2, a3, n1, n2}}, f)

def op.hit(s: St, +h: U32) -> St & Bdd:
  St{t, c} = s
  Caches{a1, a2, a3, n1, n2} = c
  op.hit.fin(t, a1, a2, n1, n2, Array.get(Bdd, a3, h))

def op.store.fin(+i1: U32, +i2: U32, +h: U32, c: Caches, r: Tab & Bdd) -> St & Bdd:
  Caches{a1, a2, a3, n1, n2} = c
  (t2, +f) = r
  (St{t2, Caches{Array.set(U32, a1, h, i1), Array.set(U32, a2, h, i2), Array.set(Bdd, a3, h, f), n1, n2}}, f)

def op.store(+i1: U32, +i2: U32, +h: U32, s: St, +l: Bdd, +v: U32, +r: Bdd) -> St & Bdd:
  St{t, c} = s
  op.store.fin(i1, i2, h, c, mk_node(t, l, v, r))

# and2 when x is False, xor when True (xor reads and writes and2's cache, as
# the original's does)
@unsafe def bop(s: St, +x: Bool, +n1: Bdd, +n2: Bdd) -> St & Bdd:
  bop.a(n1, n1, n2, x, s)

# (the scrutinee is passed twice: a match consumes the value it opens)
@unsafe def bop.a(m1: Bdd, +n1: Bdd, +n2: Bdd, +x: Bool, s: St) -> St & Bdd:
  match m1:
    case BZero{}:
      bop.zero(s, x, n2)
    case BOne{}:
      bop.one(s, x, n2)
    case BNode{+l1, +v1, +i1, +r1}:
      bop.node(n2, x, n1, l1, v1, i1, r1, n2, s)

@unsafe def bop.zero(s: St, x: Bool, +n: Bdd) -> St & Bdd:
  match x:
    case False{}:
      (s, BZero{})
    case True{}:
      (s, n)

@unsafe def bop.one(s: St, x: Bool, +n: Bdd) -> St & Bdd:
  match x:
    case False{}:
      (s, n)
    case True{}:
      bnot(n, s)

@unsafe def bop.node(m2: Bdd, +x: Bool, +n1: Bdd, +l1: Bdd, +v1: U32, +i1: U32, +r1: Bdd, +n2: Bdd, s: St) ->
  St & Bdd:
  match m2:
    case BZero{}:
      bop.zero(s, x, n1)
    case BOne{}:
      bop.one(s, x, n1)
    case BNode{+l2, +v2, +i2, +r2}:
      St{t, c} = s
      Caches{a1, a2, a3, n1c, n2c} = c
      +h = cache_hash(i1, i2)
      bop.look1(t, a3, n1c, n2c, x, n1, l1, v1, i1, r1, n2, l2, v2, i2, r2, h, a2,
        Array.get(U32, a1, h))

@unsafe def bop.look1(t: Tab, a3: Array<Bdd>, n1c: Array<U32>, n2c: Array<Bdd>, +x: Bool, +n1: Bdd,
  +l1: Bdd, +v1: U32, +i1: U32, +r1: Bdd, +n2: Bdd, +l2: Bdd, +v2: U32, +i2: U32, +r2: Bdd, +h: U32,
  a2: Array<U32>, g1: Array<U32> & U32) -> St & Bdd:
  (a1, +c1) = g1
  bop.look2(t, a1, a3, n1c, n2c, x, n1, l1, v1, i1, r1, n2, l2, v2, i2, r2, h, c1, Array.get(U32, a2, h))

@unsafe def bop.look2(t: Tab, a1: Array<U32>, a3: Array<Bdd>, n1c: Array<U32>, n2c: Array<Bdd>, +x: Bool,
  +n1: Bdd, +l1: Bdd, +v1: U32, +i1: U32, +r1: Bdd, +n2: Bdd, +l2: Bdd, +v2: U32, +i2: U32, +r2: Bdd,
  +h: U32, +c1: U32, g2: Array<U32> & U32) -> St & Bdd:
  (a2, +c2) = g2
  bop.go(St{t, Caches{a1, a2, a3, n1c, n2c}}, x, n1, l1, v1, i1, r1, n2, l2, v2, i2, r2, h,
    U32.is_eq(i1, c1) && U32.is_eq(i2, c2))

@unsafe def bop.r(+x: Bool, +i1: U32, +i2: U32, +h: U32, +ll: Bdd, +lr: Bdd, +v: U32, rr: St & Bdd) -> St & Bdd:
  (s1, +fr) = rr
  bop.l(i1, i2, h, v, fr, bop(s1, x, ll, lr))

@unsafe def bop.l(+i1: U32, +i2: U32, +h: U32, +v: U32, +fr: Bdd, ll: St & Bdd) -> St & Bdd:
  (s2, +fl) = ll
  op.store(i1, i2, h, s2, fl, v, fr)

@unsafe def bop.go(s: St, +x: Bool, +n1: Bdd, +l1: Bdd, +v1: U32, +i1: U32, +r1: Bdd, +n2: Bdd, +l2: Bdd,
  +v2: U32, +i2: U32, +r2: Bdd, +h: U32, hit: Bool) -> St & Bdd:
  match hit:
    case True{}:
      op.hit(s, h)
    case False{}:
      bop.cmp(s, x, n1, l1, v1, i1, r1, n2, l2, v2, i2, r2, h, U32.cmp(v1, v2))

# the three cases of cmpVar v1 v2, the right operand computed first
@unsafe def bop.cmp(s: St, +x: Bool, +n1: Bdd, +l1: Bdd, +v1: U32, +i1: U32, +r1: Bdd, +n2: Bdd, +l2: Bdd,
  +v2: U32, +i2: U32, +r2: Bdd, +h: U32, c: Cmp) -> St & Bdd:
  match c:
    case EQ{}:
      bop.r(x, i1, i2, h, l1, l2, v1, bop(s, x, r1, r2))
    case LT{}:
      bop.r(x, i1, i2, h, l1, n2, v1, bop(s, x, r1, n2))
    case GT{}:
      bop.r(x, i1, i2, h, n1, l2, v2, bop(s, x, n1, r2))

# hwb
# ---

# h i j = xor (and2 (not (mkVar a)) H) (and2 (mkVar a) G), with a = j,
# H = h i (j-1), G = g i (j-1); g i j the same with a = i, H = h (i+1) j,
# G = g (i+1) j. G and its and2 come first, then H (ocamlopt's right-to-left
# order).
@unsafe def hwb.mix(+a: U32, +hi: U32, +hj: U32, +gi: U32, +gj: U32, s: St) -> St & Bdd:
  hwb.g(a, hi, hj, hg(s, True{}, gi, gj))

@unsafe def hwb.g(+a: U32, +hi: U32, +hj: U32, r: St & Bdd) -> St & Bdd:
  (s1, +g) = r
  hwb.va(a, hi, hj, g, mk_var(s1, a))

@unsafe def hwb.va(+a: U32, +hi: U32, +hj: U32, +g: Bdd, r: St & Bdd) -> St & Bdd:
  (s2, +va) = r
  hwb.b(a, hi, hj, bop(s2, False{}, va, g))

@unsafe def hwb.b(+a: U32, +hi: U32, +hj: U32, r: St & Bdd) -> St & Bdd:
  (s3, +b) = r
  hwb.h(a, b, hg(s3, False{}, hi, hj))

@unsafe def hwb.h(+a: U32, +b: Bdd, r: St & Bdd) -> St & Bdd:
  (s4, +hh) = r
  hwb.nv(b, hh, mk_var(s4, a))

@unsafe def hwb.nv(+b: Bdd, +hh: Bdd, r: St & Bdd) -> St & Bdd:
  (s5, +va) = r
  hwb.na(b, hh, bnot(va, s5))

@unsafe def hwb.na(+b: Bdd, +hh: Bdd, r: St & Bdd) -> St & Bdd:
  (s6, +na) = r
  hwb.x(b, bop(s6, False{}, na, hh))

@unsafe def hwb.x(+b: Bdd, r: St & Bdd) -> St & Bdd:
  (s7, +aa) = r
  bop(s7, True{}, aa, b)

# h i j when g is False, g i j when True
@unsafe def hg(s: St, +g: Bool, +i: U32, +j: U32) -> St & Bdd:
  hg.go(s, g, i, j, U32.is_eq(i, j))

@unsafe def hg.go(s: St, +g: Bool, +i: U32, +j: U32, same: Bool) -> St & Bdd:
  match same:
    case True{}:
      mk_var(s, i)
    case False{}:
      hg.step(s, g, i, j)

@unsafe def hg.step(s: St, g: Bool, +i: U32, +j: U32) -> St & Bdd:
  match g:
    case False{}:
      hwb.mix(j, i, (j - 1 : U32), i, (j - 1 : U32), s)
    case True{}:
      hwb.mix(i, (i + 1 : U32), j, (i + 1 : U32), j, s)

# a fresh table (8192 slots) and caches (1999 slots each, in 2048)
def fresh() -> St:
  +z = {BZero{} : Bdd}
  +o = {BOne{} : Bdd}
  St{Tab{Array.new(List<&2, Bdd>, 13n, []), 8191, 0, 1},
    Caches{Array.new(U32, 11n, 0), Array.new(U32, 11n, 0), Array.new(Bdd, 11n, z),
      Array.new(U32, 11n, 0), Array.new(Bdd, 11n, o)}}

# Evaluation
# ----------

@unsafe def eval(b: Bdd, vars: Array<U32>) -> Bool:
  match b:
    case BZero{}:
      False{}
    case BOne{}:
      True{}
    case BNode{l, +v, _, h}:
      eval.at(l, h, Array.get(U32, vars, v))

@unsafe def eval.at(l: Bdd, h: Bdd, r: Array<U32> & U32) -> Bool:
  (vars, +x) = r
  eval.pick(l, h, vars, U32.is_eq(x, 0))

@unsafe def eval.pick(l: Bdd, h: Bdd, vars: Array<U32>, zero: Bool) -> Bool:
  match zero:
    case True{}:
      eval(l, vars)
    case False{}:
      eval(h, vars)

# random_vars: seed := seed * 25173 + 17431, the variable true when the seed
# is odd (only the low bit is read, so U32 arithmetic draws the same)
def vars.go(c: Nat, +i: U32, +seed: U32, +ntrue: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, ntrue)
    case 1n+p:
      +s = (seed * 25173 + 17431 : U32)
      +b = U32.and(s, 1)
      vars.go(p, (i + 1 : U32), s, (ntrue + b : U32), Array.set(U32, a, i, b))

def expect.at(r: Array<U32> & U32) -> Array<U32> & Bool:
  (a, +x) = r
  (a, U32.is_ne(x, 0))

def expect.go(a: Array<U32>, +nt: U32, none: Bool) -> Array<U32> & Bool:
  match none:
    case True{}:
      (a, False{})
    case False{}:
      expect.at(Array.get(U32, a, (nt - 1 : U32)))

# the expected evaluation: vars.(ntrue - 1), or false when none is true
def expect(r: Array<U32> & U32) -> Array<U32> & Bool:
  (a, +nt) = r
  expect.go(a, nt, U32.is_eq(nt, 0))

# Driver
# ------

type Out is Data:
  Out{nodes: U32, items: U32, slots: U32, got: Bool, want: Bool}

def check.go(+nodes: U32, +items: U32, +slots: U32, b: Bdd, r: Array<U32> & Bool) -> Out:
  (vars, want) = r
  Out{nodes, items, slots, eval(b, vars), want}

def check(+n: U32, r: St & Bdd) -> Out:
  (s, b) = r
  St{t, c} = s
  Tab{htab, +sz1, +items, +nodec} = t
  check.go(nodec, items, (sz1 + 1 : U32), b,
    expect(vars.go(U32.to_nat(n), 0, 0, 0, Array.new(U32, 5n, 0))))

@unsafe def run(c: Nat, +n: U32, +total: U32, last: Out) -> U32 & Out:
  match c:
    case 0n:
      (total, last)
    case 1n+p:
      run.at(p, n, total, check(n, hg(fresh(), False{}, 0, (n - 1 : U32))))

@unsafe def run.at(c: Nat, +n: U32, +total: U32, o: Out) -> U32 & Out:
  match o:
    case Out{+nodes, +items, +slots, got, want}:
      run(c, n, (total + nodes : U32), Out{nodes, items, slots, got, want})

def report(+n: U32, r: U32 & Out) -> String:
  (+total, o) = r
  match o:
    case Out{+nodes, +items, +slots, got, want}:
      "hwb " ++ U32.show(n) ++ "\nnodes " ++ U32.show(nodes) ++ "\nitems " ++ U32.show(items)
        ++ "\nslots " ++ U32.show(slots) ++ "\neval " ++ Bool.show(got) ++ "\nexpected "
        ++ Bool.show(want) ++ "\ntotal nodes " ++ U32.show(total)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(16n, List.length(&1, String, args))
    IO.print(report(20, run(r, 20, 0, Out{0, 0, 0, False{}, False{}})))
