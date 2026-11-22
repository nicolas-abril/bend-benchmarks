# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of smarr/are-we-fast-yet @ f35aed0a61, benchmarks/JavaScript/deltablue.js
# and the parts of benchmarks/JavaScript/som.js it uses (Are We Fast Yet,
# DeltaBlue: John Maloney's incremental constraint solver, by way of Mario
# Wolczko's Smalltalk and AWFY's SOM versions); deviations in awfy/README.md.
# Licence: the reference's (see awfy/ORIGIN.md); not copied here.
#
# innerBenchmarkLoop(n) runs chainTest(n) (n equality constraints in a chain,
# a stay at one end, an edit at the other, the edit's plan run 100 times) and
# projectionTest(n) (n scale constraints dst = src * scale + offset, then four
# Planner.change calls). The reference throws on a failed check; here every
# check is counted and the checked values summed, and the program prints
# both: 100 + 2n checks, and a checksum the JavaScript reference reproduces.
# State: variables and constraints are records in two Arrays indexed by id
# (variables in creation order, constraints by a counter in the planner),
# every pointer an id; a variable's constraint Vector is a list of ids, newest
# first; the planner's work queues are two-list FIFO queues. The planner's
# mutually recursive methods and its while loops are @unsafe. Size: n =
# 12,000 (AWFY's rebench size), 25 x length(IO.args) times.

import Base

# Ids: a Vector of constraint ids. A variable's constraint list is kept newest
# first and walked oldest first (the walk recurses into the tail before it
# looks at the head), so an append is one cons, as the reference's is one store.
type Ids is Data:
  INil{}
  ICons{+h: U32, t: Ids}

# a nullable id: a variable's determinedBy, an overridden constraint
type Ref is Data:
  NoRef{}
  Ref{+id: U32}

# a binary constraint's direction: null, 'forward', 'backward'
type Dir is Data:
  NoDir{}
  Fwd{}
  Bwd{}

# A constraint, one constructor per class. A strength is the index of its
# symbol (0 absoluteStrongest, 1 required, 2 strongPreferred, 3 preferred,
# 4 strongDefault, 5 default, 6 weakDefault, 7 absoluteWeakest): the
# arithmetic values grow with it, so stronger is smaller.
type Con is Data:
  Edit{+str: U32, +out: U32, sat: Bool}
  Stay{+str: U32, +out: U32, sat: Bool}
  Equal{+str: U32, +v1: U32, +v2: U32, dir: Dir}
  Scale{+str: U32, +v1: U32, +v2: U32, +sc: U32, +off: U32, dir: Dir}

type Var is Data:
  Var{+value: U32, cs: Ids, det: Ref, +walk: U32, +stay: Bool, +mark: U32}

# the Planner: every variable and constraint, by id; the current mark; the
# next constraint id; and whether everything held (the reference throws)
type P is Type:
  P{vars: Array<Var>, cons: Array<Con>, +mark: U32, +next: U32, +ok: Bool}

# A FIFO queue (the reference's Vector with removeFirst): front in order, back
# newest first
type Q is Data:
  Q{front: Ids, back: Ids}

type Pop is Data:
  Empty{}
  Got{+x: U32, q: Q}

def Ids.rev(xs: Ids, acc: Ids) -> Ids:
  match xs:
    case INil{}:
      acc
    case ICons{h, t}:
      Ids.rev(t, ICons{h, acc})

def Ids.remove.at(+h: U32, t: Ids, hit: Bool) -> Ids:
  match hit:
    case True{}:
      t
    case False{}:
      ICons{h, t}

# Vector.remove: every occurrence
def Ids.remove(xs: Ids, +c: U32) -> Ids:
  match xs:
    case INil{}:
      INil{}
    case ICons{h, t}:
      Ids.remove.at(h, Ids.remove(t, c), U32.is_eq(h, c))

def Ids.push_if(xs: Ids, +x: U32, b: Bool) -> Ids:
  match b:
    case True{}:
      ICons{x, xs}
    case False{}:
      xs

def Q.one(+x: U32) -> Q:
  Q{ICons{x, INil{}}, INil{}}

def Q.push(q: Q, +x: U32) -> Q:
  match q:
    case Q{f, b}:
      Q{f, ICons{x, b}}

def Q.push_if(q: Q, +x: U32, b: Bool) -> Q:
  match b:
    case True{}:
      Q.push(q, x)
    case False{}:
      q

def Q.pop.back(xs: Ids) -> Pop:
  match xs:
    case INil{}:
      Empty{}
    case ICons{h, t}:
      Got{h, Q{t, INil{}}}

def Q.pop(q: Q) -> Pop:
  match q:
    case Q{ICons{h, t}, b}:
      Got{h, Q{t, b}}
    case Q{INil{}, b}:
      Q.pop.back(Ids.rev(b, INil{}))

def Ref.is(r: Ref, +c: U32) -> Bool:
  match r:
    case NoRef{}:
      False{}
    case Ref{x}:
      U32.is_eq(x, c)

def Ref.none(r: Ref) -> Bool:
  match r:
    case NoRef{}:
      True{}
    case Ref{_}:
      False{}

def Dir.fwd(d: Dir) -> Bool:
  match d:
    case Fwd{}:
      True{}
    case _:
      False{}

def Dir.some(d: Dir) -> Bool:
  match d:
    case NoDir{}:
      False{}
    case _:
      True{}

def Dir.when(b: Bool, d: Dir) -> Dir:
  match b:
    case True{}:
      d
    case False{}:
      NoDir{}

# Constraints, as values
# ----------------------

# isSatisfied
def Con.sat(c: Con) -> Bool:
  match c:
    case Edit{_, _, s}:
      s
    case Stay{_, _, s}:
      s
    case Equal{_, _, _, d}:
      Dir.some(d)
    case Scale{_, _, _, _, _, d}:
      Dir.some(d)

# getOutput
def Con.out(c: Con) -> U32:
  match c:
    case Edit{_, o, _}:
      o
    case Stay{_, o, _}:
      o
    case Equal{_, a, b, d}:
      Bool.pick(U32, Dir.fwd(d), b, a)
    case Scale{_, a, b, _, _, d}:
      Bool.pick(U32, Dir.fwd(d), b, a)

def Con.str(c: Con) -> U32:
  match c:
    case Edit{s, _, _}:
      s
    case Stay{s, _, _}:
      s
    case Equal{s, _, _, _}:
      s
    case Scale{s, _, _, _, _, _}:
      s

def Con.is_input(c: Con) -> Bool:
  match c:
    case Edit{_, _, _}:
      True{}
    case _:
      False{}

# markUnsatisfied
def Con.unsat(c: Con) -> Con:
  match c:
    case Edit{s, o, _}:
      Edit{s, o, False{}}
    case Stay{s, o, _}:
      Stay{s, o, False{}}
    case Equal{s, a, b, _}:
      Equal{s, a, b, NoDir{}}
    case Scale{s, a, b, k, f, _}:
      Scale{s, a, b, k, f, NoDir{}}

def Con.with_sat(c: Con, x: Bool) -> Con:
  match c:
    case Edit{s, o, _}:
      Edit{s, o, x}
    case Stay{s, o, _}:
      Stay{s, o, x}
    case Equal{s, a, b, d}:
      Equal{s, a, b, d}
    case Scale{s, a, b, k, f, d}:
      Scale{s, a, b, k, f, d}

def Con.with_dir(c: Con, d: Dir) -> Con:
  match c:
    case Equal{s, a, b, _}:
      Equal{s, a, b, d}
    case Scale{s, a, b, k, f, _}:
      Scale{s, a, b, k, f, d}
    case c:
      c

def Var.value(v: Var) -> U32:
  match v:
    case Var{x, _, _, _, _, _}:
      x

def Var.set_value(v: Var, x: U32) -> Var:
  match v:
    case Var{_, cs, d, w, s, m}:
      Var{x, cs, d, w, s, m}

def Var.set_mark(v: Var, m: U32) -> Var:
  match v:
    case Var{x, cs, d, w, s, _}:
      Var{x, cs, d, w, s, m}

# addConstraint
def Var.add(v: Var, c: U32) -> Var:
  match v:
    case Var{x, cs, d, w, s, m}:
      Var{x, ICons{c, cs}, d, w, s, m}

# removeConstraint
def Var.remove(v: Var, +c: U32) -> Var:
  match v:
    case Var{x, cs, +d, w, s, m}:
      Var{x, Ids.remove(cs, c), Bool.pick(Ref, Ref.is(d, c), NoRef{}, d), w, s, m}

# The planner's arrays
# --------------------

def cget.at(vars: Array<Var>, +mark: U32, +next: U32, +ok: Bool, r: Array<Con> & Con) -> P & Con:
  (cons, c) = r
  (P{vars, cons, mark, next, ok}, c)

def cget(p: P, +i: U32) -> P & Con:
  match p:
    case P{vars, cons, mark, next, ok}:
      cget.at(vars, mark, next, ok, Array.get(Con, cons, i))

def cset(p: P, +i: U32, c: Con) -> P:
  match p:
    case P{vars, cons, mark, next, ok}:
      P{vars, Array.set(Con, cons, i, c), mark, next, ok}

def vget.at(cons: Array<Con>, +mark: U32, +next: U32, +ok: Bool, r: Array<Var> & Var) -> P & Var:
  (vars, v) = r
  (P{vars, cons, mark, next, ok}, v)

def vget(p: P, +i: U32) -> P & Var:
  match p:
    case P{vars, cons, mark, next, ok}:
      vget.at(cons, mark, next, ok, Array.get(Var, vars, i))

def vset(p: P, +i: U32, v: Var) -> P:
  match p:
    case P{vars, cons, mark, next, ok}:
      P{Array.set(Var, vars, i, v), cons, mark, next, ok}

def vupd.at(~f: Var -> U32 -> Var, +i: U32, x: U32, r: P & Var) -> P:
  (p, v) = r
  vset(p, i, f(v, x))

# vars[i] = f(vars[i], x)
def vupd(~f: Var -> U32 -> Var, p: P, +i: U32, x: U32) -> P:
  vupd.at(~f, i, x, vget(p, i))

def vfield.at(~f: Var -> U32, r: P & Var) -> P & U32:
  (p, v) = r
  (p, f(v))

def vfield(~f: Var -> U32, p: P, +i: U32) -> P & U32:
  vfield.at(~f, vget(p, i))

def vremove.at(+i: U32, +c: U32, r: P & Var) -> P:
  (p, v) = r
  vset(p, i, Var.remove(v, c))

def vremove(p: P, +i: U32, +c: U32) -> P:
  vremove.at(i, c, vget(p, i))

def fail_unless(p: P, b: Bool) -> P:
  match p b:
    case _ True{}:
      p
    case P{vars, cons, mark, next, _} False{}:
      P{vars, cons, mark, next, False{}}

def new_mark(p: P) -> P & U32:
  match p:
    case P{vars, cons, mark, next, ok}:
      +m = U32.inc(mark)
      (P{vars, cons, m, next, ok}, m)

# Constraint methods on the planner
# ---------------------------------

# addToGraph: the constraint is stored, unsatisfied, and added to its variables
def add_to_graph(p: P, +cid: U32, c: Con) -> P:
  match c:
    case Edit{s, o, _}:
      cset(vupd(~Var.add, p, o, cid), cid, Edit{s, o, False{}})
    case Stay{s, o, _}:
      cset(vupd(~Var.add, p, o, cid), cid, Stay{s, o, False{}})
    case Equal{s, a, b, _}:
      cset(vupd(~Var.add, vupd(~Var.add, p, a, cid), b, cid), cid, Equal{s, a, b, NoDir{}})
    case Scale{s, a, b, k, f, _}:
      q = vupd(~Var.add, vupd(~Var.add, vupd(~Var.add, vupd(~Var.add, p, a, cid), b, cid), k, cid), f, cid)
      cset(q, cid, Scale{s, a, b, k, f, NoDir{}})

def rfg.at(+cid: U32, r: P & Con) -> P:
  match r:
    case (p, Edit{s, o, _}):
      cset(vremove(p, o, cid), cid, Edit{s, o, False{}})
    case (p, Stay{s, o, _}):
      cset(vremove(p, o, cid), cid, Stay{s, o, False{}})
    case (p, Equal{s, a, b, _}):
      cset(vremove(vremove(p, a, cid), b, cid), cid, Equal{s, a, b, NoDir{}})
    case (p, Scale{s, a, b, k, f, _}):
      cset(vremove(vremove(vremove(vremove(p, a, cid), b, cid), k, cid), f, cid), cid, Scale{s, a, b, k, f, NoDir{}})

# removeFromGraph
def remove_from_graph(p: P, +cid: U32) -> P:
  rfg.at(cid, cget(p, cid))

# chooseMethod, binary: v1 and v2's marks and walk strengths
def choose.free(+s: U32, +w1: U32, +w2: U32, weaker1: Bool) -> Dir:
  match weaker1:
    case True{}:
      Dir.when(U32.is_lt(s, w1), Bwd{})
    case False{}:
      Dir.when(U32.is_lt(s, w2), Fwd{})

def choose.dir(+s: U32, +w1: U32, +w2: U32, m1: Bool, m2: Bool) -> Dir:
  match m1 m2:
    case True{} True{}:
      NoDir{}
    case True{} False{}:
      Dir.when(U32.is_lt(s, w2), Fwd{})
    case False{} True{}:
      Dir.when(U32.is_lt(s, w1), Bwd{})
    case False{} False{}:
      choose.free(s, w1, w2, U32.is_gt(w1, w2))

def choose.bin2(+cid: U32, +mark: U32, +c: Con, +m1: U32, +w1: U32, r: P & Var) -> P & Con:
  match r:
    case (p, Var{_, _, _, w2, _, m2}):
      +c2 = Con.with_dir(c, choose.dir(Con.str(c), w1, w2, U32.is_eq(m1, mark), U32.is_eq(m2, mark)))
      (cset(p, cid, c2), c2)

def choose.bin(+cid: U32, +mark: U32, +c: Con, +b: U32, r: P & Var) -> P & Con:
  match r:
    case (p, Var{_, _, _, w1, _, m1}):
      choose.bin2(cid, mark, c, m1, w1, vget(p, b))

# chooseMethod, unary
def choose.unary(+cid: U32, +mark: U32, +c: Con, r: P & Var) -> P & Con:
  match r:
    case (p, Var{_, _, _, w, _, m}):
      +c2 = Con.with_sat(c, U32.is_ne(m, mark) && U32.is_lt(Con.str(c), w))
      (cset(p, cid, c2), c2)

# chooseMethod: answers the constraint with its method chosen, also stored
def choose(p: P, +cid: U32, +mark: U32, c: Con) -> P & Con:
  match c:
    case Edit{s, o, x}:
      choose.unary(cid, mark, Edit{s, o, x}, vget(p, o))
    case Stay{s, o, x}:
      choose.unary(cid, mark, Stay{s, o, x}, vget(p, o))
    case Equal{s, a, b, d}:
      choose.bin(cid, mark, Equal{s, a, b, d}, b, vget(p, a))
    case Scale{s, a, b, k, f, d}:
      choose.bin(cid, mark, Scale{s, a, b, k, f, d}, b, vget(p, a))

# inputsDo(i => i.mark = mark)
def inputs_mark(p: P, c: Con, +mark: U32) -> P:
  match c:
    case Edit{_, _, _}:
      p
    case Stay{_, _, _}:
      p
    case Equal{_, a, b, d}:
      vupd(~Var.set_mark, p, Bool.pick(U32, Dir.fwd(d), a, b), mark)
    case Scale{_, a, b, k, f, d}:
      vupd(~Var.set_mark, vupd(~Var.set_mark, vupd(~Var.set_mark, p, Bool.pick(U32, Dir.fwd(d), a, b), mark), k, mark), f, mark)

def inputs_known.at(+mark: U32, r: P & Var) -> P & Bool:
  match r:
    case (p, Var{_, _, d, _, st, m}):
      (p, U32.is_eq(m, mark) || st || Ref.none(d))

# inputsKnown: the input (v1 or v2 by the direction; a unary constraint has
# none) is marked, a stay, or determined by nothing
def inputs_known(p: P, c: Con, +mark: U32) -> P & Bool:
  match c:
    case Equal{_, a, b, d}:
      inputs_known.at(mark, vget(p, Bool.pick(U32, Dir.fwd(d), a, b)))
    case Scale{_, a, b, _, _, d}:
      inputs_known.at(mark, vget(p, Bool.pick(U32, Dir.fwd(d), a, b)))
    case _:
      (p, True{})

# execute
def exec.copy.at(+to: U32, r: P & U32) -> P:
  (p, x) = r
  vupd(~Var.set_value, p, to, x)

def exec.fwd3(+b: U32, +x: U32, +y: U32, r: P & U32) -> P:
  (p, z) = r
  vupd(~Var.set_value, p, b, U32.add(U32.mul(x, y), z))

def exec.fwd2(+b: U32, +f: U32, +x: U32, r: P & U32) -> P:
  (p, y) = r
  exec.fwd3(b, x, y, vfield(~Var.value, p, f))

def exec.fwd1(+b: U32, +k: U32, +f: U32, r: P & U32) -> P:
  (p, x) = r
  exec.fwd2(b, f, x, vfield(~Var.value, p, k))

# backward: every division of the run is exact and on non-negative values
def exec.bwd3(+a: U32, +x: U32, +y: U32, r: P & U32) -> P:
  (p, z) = r
  vupd(~Var.set_value, p, a, U32.div(U32.sub(x, y), z))

def exec.bwd2(+a: U32, +k: U32, +x: U32, r: P & U32) -> P:
  (p, y) = r
  exec.bwd3(a, x, y, vfield(~Var.value, p, k))

def exec.bwd1(+a: U32, +k: U32, +f: U32, r: P & U32) -> P:
  (p, x) = r
  exec.bwd2(a, k, x, vfield(~Var.value, p, f))

def execute(p: P, c: Con) -> P:
  match c:
    case Edit{_, _, _}:
      p
    case Stay{_, _, _}:
      p
    case Equal{_, a, b, Fwd{}}:
      exec.copy.at(b, vfield(~Var.value, p, a))
    case Equal{_, a, b, _}:
      exec.copy.at(a, vfield(~Var.value, p, b))
    case Scale{_, a, b, k, f, Fwd{}}:
      exec.fwd1(b, k, f, vfield(~Var.value, p, a))
    case Scale{_, a, b, k, f, _}:
      exec.bwd1(a, k, f, vfield(~Var.value, p, b))

def exec.id.at(r: P & Con) -> P:
  (p, c) = r
  execute(p, c)

# Plan.execute
def plan_exec(plan: Ids, p: P) -> P:
  match plan:
    case INil{}:
      p
    case ICons{c, t}:
      plan_exec(t, exec.id.at(cget(p, c)))

# recalculate: the output's walk strength is the weaker of the constraint's
# and the input's; its stay flag the input's (and, for a scale, the scale's
# and the offset's); a stay output is executed at once
def recalc.out(+o: U32, +w: U32, +st: Bool, r: P & Var) -> P & Bool:
  match r:
    case (p, Var{x, cs, d, _, _, m}):
      (vset(p, o, Var{x, cs, d, w, st, m}), st)

def recalc.exec(+c: Con, r: P & Bool) -> P:
  match r:
    case (p, True{}):
      execute(p, c)
    case (p, False{}):
      p

def recalc.set(+o: U32, +w: U32, st: Bool, p: P) -> P & Bool:
  recalc.out(o, w, st, vget(p, o))

def recalc.and.at(r: P & Var) -> P & Bool:
  match r:
    case (p, Var{_, _, _, _, st, _}):
      (p, st)

# scale.stay && offset.stay, read only while the conjunction is still true
def recalc.and(+i: U32, r: P & Bool) -> P & Bool:
  match r:
    case (p, True{}):
      recalc.and.at(vget(p, i))
    case (p, False{}):
      (p, False{})

def recalc.bin(+c: Con, +s: U32, +o: U32, r: P & Var) -> P:
  match r:
    case (p, Var{_, _, _, w, st, _}):
      recalc.exec(c, recalc.set(o, U32.max(s, w), st, p))

def recalc.scale.fin(+c: Con, +o: U32, +w: U32, r: P & Bool) -> P:
  (p, st) = r
  recalc.exec(c, recalc.set(o, w, st, p))

def recalc.scale(+c: Con, +s: U32, +o: U32, +k: U32, +f: U32, r: P & Var) -> P:
  match r:
    case (p, Var{_, _, _, w, st, _}):
      recalc.scale.fin(c, o, U32.max(s, w), recalc.and(f, recalc.and(k, (p, st))))

def recalculate(p: P, c: Con) -> P:
  match c:
    case Edit{s, o, _}:
      recalc.exec(Edit{s, o, True{}}, recalc.set(o, s, False{}, p))
    case Stay{s, o, x}:
      recalc.exec(Stay{s, o, x}, recalc.set(o, s, True{}, p))
    case Equal{s, a, b, Fwd{}}:
      recalc.bin(Equal{s, a, b, Fwd{}}, s, b, vget(p, a))
    case Equal{s, a, b, d}:
      recalc.bin(Equal{s, a, b, d}, s, a, vget(p, b))
    case Scale{s, a, b, k, f, Fwd{}}:
      recalc.scale(Scale{s, a, b, k, f, Fwd{}}, s, b, k, f, vget(p, a))
    case Scale{s, a, b, k, f, d}:
      recalc.scale(Scale{s, a, b, k, f, d}, s, a, k, f, vget(p, b))

# addConstraintsConsumingTo(v, coll): every satisfied constraint of v but the
# one that determines it, in the order v got them
def consuming.chk(+c: U32, q: Q, r: P & Con) -> P & Q:
  (p, x) = r
  (p, Q.push_if(q, c, Con.sat(x)))

def consuming.one(+c: U32, skip: Bool, r: P & Q) -> P & Q:
  match skip:
    case True{}:
      r
    case False{}:
      (p, q) = r
      consuming.chk(c, q, cget(p, c))

def consuming.go(cs: Ids, +det: Ref, r: P & Q) -> P & Q:
  match cs:
    case INil{}:
      r
    case ICons{h, t}:
      consuming.one(h, Ref.is(det, h), consuming.go(t, det, r))

def consuming.at(q: Q, r: P & Var) -> P & Q:
  match r:
    case (p, Var{_, cs, det, _, _, _}):
      consuming.go(cs, det, (p, q))

def consuming(p: P, +v: U32, q: Q) -> P & Q:
  consuming.at(q, vget(p, v))

# removePropagateFrom, its two walks over a variable's constraints:
# the unsatisfied ones are collected (newest first), and every satisfied
# one but the determining one is recalculated and its output queued
def rpf.unsat.chk(+c: U32, us: Ids, r: P & Con) -> P & Ids:
  (p, x) = r
  (p, Ids.push_if(us, c, Bool.not(Con.sat(x))))

def rpf.unsat.one(+c: U32, r: P & Ids) -> P & Ids:
  (p, us) = r
  rpf.unsat.chk(c, us, cget(p, c))

def rpf.unsat(cs: Ids, r: P & Ids) -> P & Ids:
  match cs:
    case INil{}:
      r
    case ICons{h, t}:
      rpf.unsat.one(h, rpf.unsat(t, r))

def rpf.cons.sat(q: Q, +x: Con, p: P, s: Bool) -> P & Q:
  match s:
    case True{}:
      (recalculate(p, x), Q.push(q, Con.out(x)))
    case False{}:
      (p, q)

def rpf.cons.chk(q: Q, r: P & Con) -> P & Q:
  match r:
    case (p, +x):
      rpf.cons.sat(q, x, p, Con.sat(x))

def rpf.cons.one(+c: U32, skip: Bool, r: P & Q) -> P & Q:
  match skip:
    case True{}:
      r
    case False{}:
      (p, q) = r
      rpf.cons.chk(q, cget(p, c))

def rpf.cons(cs: Ids, +det: Ref, r: P & Q) -> P & Q:
  match cs:
    case INil{}:
      r
    case ICons{h, t}:
      rpf.cons.one(h, Ref.is(det, h), rpf.cons(t, det, r))

# Vector.sort of the unsatisfied constraints: the reference's swap throws
# 'Not Implemented', so a list that needs one fails the run; a list of at most
# one constraint (all this run sees) is left as it is
def rpf.done(p: P, us: Ids) -> P & Ids:
  match us:
    case ICons{a, ICons{b, t}}:
      (fail_unless(p, False{}), Ids.rev(ICons{a, ICons{b, t}}, INil{}))
    case us:
      (p, us)

def rpf.reset.at(+o: U32, r: P & Var) -> P:
  match r:
    case (p, Var{x, cs, _, _, _, m}):
      vset(p, o, Var{x, cs, NoRef{}, 7, True{}, m})

# Planner algorithms
# ------------------
# incrementalAdd, satisfy, addPropagate, incrementalRemove and
# removePropagateFrom call one another, and their loops are the reference's
# while loops: @unsafe.

@unsafe def rpf.next(us: Ids, r: P & Q) -> P & Ids:
  (p, q) = r
  rpf.loop(us, p, Q.pop(q))

@unsafe def rpf.pass2(+cs: Ids, +det: Ref, q: Q, r: P & Ids) -> P & Ids:
  (p, us) = r
  rpf.next(us, rpf.cons(cs, det, (p, q)))

@unsafe def rpf.var(us: Ids, q: Q, r: P & Var) -> P & Ids:
  match r:
    case (p, Var{_, +cs, +det, _, _, _}):
      rpf.pass2(cs, det, q, rpf.unsat(cs, (p, us)))

@unsafe def rpf.loop(us: Ids, p: P, o: Pop) -> P & Ids:
  match o:
    case Empty{}:
      rpf.done(p, us)
    case Got{v, q}:
      rpf.var(us, q, vget(p, v))

# removePropagateFrom
@unsafe def remove_propagate_from(p: P, +out: U32) -> P & Ids:
  rpf.loop(INil{}, rpf.reset.at(out, vget(p, out)), Got{out, Q{INil{}, INil{}}})

@unsafe def inc_add.all(us: Ids, p: P) -> P:
  match us:
    case INil{}:
      p
    case ICons{u, t}:
      inc_add.all(t, inc_add(p, u))

@unsafe def inc_remove.go(r: P & Ids) -> P:
  (p, us) = r
  inc_add.all(us, p)

@unsafe def inc_remove.at(+cid: U32, r: P & Con) -> P:
  (p, +c) = r
  inc_remove.go(remove_propagate_from(remove_from_graph(cset(p, cid, Con.unsat(c)), cid), Con.out(c)))

# incrementalRemove
@unsafe def inc_remove(p: P, +cid: U32) -> P:
  inc_remove.at(cid, cget(p, cid))

@unsafe def add_propagate.go(+c: U32, +mark: U32, +con: Con, +out: U32, q: Q, p: P, hit: Bool) -> P & Bool:
  match hit:
    case True{}:
      (inc_remove(p, c), False{})
    case False{}:
      add_propagate.loop(c, mark, consuming(recalculate(p, con), out, q))

@unsafe def add_propagate.chk(+c: U32, +mark: U32, +con: Con, +out: U32, q: Q, r: P & Var) -> P & Bool:
  match r:
    case (p, Var{_, _, _, _, _, m}):
      add_propagate.go(c, mark, con, out, q, p, U32.is_eq(m, mark))

@unsafe def add_propagate.d(+c: U32, +mark: U32, q: Q, r: P & Con) -> P & Bool:
  (p, +con) = r
  +out = Con.out(con)
  add_propagate.chk(c, mark, con, out, q, vget(p, out))

@unsafe def add_propagate.pop(+c: U32, +mark: U32, p: P, o: Pop) -> P & Bool:
  match o:
    case Empty{}:
      (p, True{})
    case Got{d, q}:
      add_propagate.d(c, mark, q, cget(p, d))

@unsafe def add_propagate.loop(+c: U32, +mark: U32, r: P & Q) -> P & Bool:
  (p, q) = r
  add_propagate.pop(c, mark, p, Q.pop(q))

# addPropagate
@unsafe def add_propagate(p: P, +cid: U32, +mark: U32) -> P & Bool:
  add_propagate.loop(cid, mark, (p, Q.one(cid)))

def unsat_ref.at(+o: U32, r: P & Con) -> P:
  (p, c) = r
  cset(p, o, Con.unsat(c))

# overridden.markUnsatisfied(), if there is one
def unsat_ref(p: P, r: Ref) -> P:
  match r:
    case NoRef{}:
      p
    case Ref{o}:
      unsat_ref.at(o, cget(p, o))

def satisfy.fin(+out: U32, +mark: U32, det: Ref, r: P & Bool) -> P & Ref:
  (p, ok) = r
  (vupd(~Var.set_mark, fail_unless(p, ok), out, mark), det)

@unsafe def satisfy.over(+cid: U32, +mark: U32, +out: U32, r: P & Var) -> P & Ref:
  match r:
    case (p, Var{x, cs, +det, w, st, m}):
      p2 = unsat_ref(vset(p, out, Var{x, cs, Ref{cid}, w, st, m}), det)
      satisfy.fin(out, mark, det, add_propagate(p2, cid, mark))

@unsafe def satisfy.go(p: P, +cid: U32, +mark: U32, +c: Con, s: Bool) -> P & Ref:
  match s:
    case True{}:
      +out = Con.out(c)
      satisfy.over(cid, mark, out, vget(inputs_mark(p, c, mark), out))
    case False{}:
      (fail_unless(p, U32.is_ne(Con.str(c), 1)), NoRef{})

@unsafe def satisfy.chosen(+cid: U32, +mark: U32, r: P & Con) -> P & Ref:
  (p, +c) = r
  satisfy.go(p, cid, mark, c, Con.sat(c))

def satisfy.choose(+cid: U32, +mark: U32, r: P & Con) -> P & Con:
  (p, c) = r
  choose(p, cid, mark, c)

# satisfy: answers the constraint it overrode, if any
@unsafe def satisfy(p: P, +cid: U32, +mark: U32) -> P & Ref:
  satisfy.chosen(cid, mark, satisfy.choose(cid, mark, cget(p, cid)))

@unsafe def inc_add.loop(+m: U32, r: P & Ref) -> P:
  match r:
    case (p, NoRef{}):
      p
    case (p, Ref{o}):
      inc_add.loop(m, satisfy(p, o, m))

# incrementalAdd
@unsafe def inc_add(p: P, +cid: U32) -> P:
  inc_add.start(cid, new_mark(p))

@unsafe def inc_add.start(+cid: U32, r: P & U32) -> P:
  (p, +m) = r
  inc_add.loop(m, satisfy(p, cid, m))

# Constraint life cycle
# ---------------------

# addConstraint: addToGraph, then incrementalAdd
@unsafe def add_constraint(p: P, +cid: U32, c: Con) -> P:
  inc_add(add_to_graph(p, cid, c), cid)

# a constraint's constructor: the next id, then addConstraint
@unsafe def construct(p: P, c: Con) -> P & U32:
  match p:
    case P{vars, cons, mark, +next, ok}:
      (add_constraint(P{vars, cons, mark, U32.inc(next), ok}, next, c), next)

@unsafe def destroy.go(p: P, +cid: U32, s: Bool) -> P:
  match s:
    case True{}:
      inc_remove(p, cid)
    case False{}:
      p

@unsafe def destroy.at(+cid: U32, r: P & Con) -> P:
  (p, x) = r
  remove_from_graph(destroy.go(p, cid, Con.sat(x)), cid)

# destroyConstraint
@unsafe def destroy(p: P, +cid: U32) -> P:
  destroy.at(cid, cget(p, cid))

# makePlan
@unsafe def make_plan.add(+mark: U32, plan: Ids, r: P & Q) -> P & Ids:
  (p, q) = r
  make_plan.loop(mark, plan, p, Q.pop(q))

@unsafe def make_plan.known(+mark: U32, plan: Ids, +c: U32, +out: U32, q: Q, r: P & Bool) -> P & Ids:
  match r:
    case (p, True{}):
      make_plan.add(mark, ICons{c, plan}, consuming(vupd(~Var.set_mark, p, out, mark), out, q))
    case (p, False{}):
      make_plan.loop(mark, plan, p, Q.pop(q))

@unsafe def make_plan.fresh(+mark: U32, plan: Ids, +c: U32, x: Con, +out: U32, q: Q, p: P, fresh: Bool) -> P & Ids:
  match fresh:
    case True{}:
      make_plan.known(mark, plan, c, out, q, inputs_known(p, x, mark))
    case False{}:
      make_plan.loop(mark, plan, p, Q.pop(q))

@unsafe def make_plan.chk(+mark: U32, plan: Ids, +c: U32, x: Con, +out: U32, q: Q, r: P & Var) -> P & Ids:
  match r:
    case (p, Var{_, _, _, _, _, m}):
      make_plan.fresh(mark, plan, c, x, out, q, p, U32.is_ne(m, mark))

@unsafe def make_plan.c(+mark: U32, plan: Ids, +c: U32, q: Q, r: P & Con) -> P & Ids:
  (p, +x) = r
  +out = Con.out(x)
  make_plan.chk(mark, plan, c, x, out, q, vget(p, out))

@unsafe def make_plan.loop(+mark: U32, plan: Ids, p: P, o: Pop) -> P & Ids:
  match o:
    case Empty{}:
      (p, Ids.rev(plan, INil{}))
    case Got{c, q}:
      make_plan.c(mark, plan, c, q, cget(p, c))

def make_plan.start(q: Q, r: P & U32) -> P & Ids:
  (p, +mark) = r
  make_plan.loop(mark, INil{}, p, Q.pop(q))

# makePlan(sources): the plan, in order
def make_plan(p: P, sources: Q) -> P & Ids:
  make_plan.start(sources, new_mark(p))

def extract_plan.at(+cid: U32, r: P & Con) -> P & Ids:
  (p, +x) = r
  make_plan(p, Q.push_if(Q{INil{}, INil{}}, cid, Con.is_input(x) && Con.sat(x)))

# extractPlanFromConstraints, of the one edit constraint
def extract_plan(p: P, +cid: U32) -> P & Ids:
  extract_plan.at(cid, cget(p, cid))

def change.run(n: Nat, +v: U32, +x: U32, +plan: Ids, p: P) -> P:
  match n:
    case 0n:
      p
    case 1n+k:
      change.run(k, v, x, plan, plan_exec(plan, vupd(~Var.set_value, p, v, x)))

def change.plan(+v: U32, +x: U32, +e: U32, r: P & Ids) -> P:
  (p, +plan) = r
  destroy(change.run(10n, v, x, plan, p), e)

def change.edit(+v: U32, +x: U32, r: P & U32) -> P:
  (p, +e) = r
  change.plan(v, x, e, extract_plan(p, e))

# Planner.change: an edit constraint on v, its plan run 10 times with v = x
def change(p: P, +v: U32, +x: U32) -> P:
  change.edit(v, x, construct(p, Edit{3, v, False{}}))

# The tests
# ---------
# A test's result: the planner, the checks passed, and the sum of the values
# checked (the reference throws on the first failed check; here it counts).

def b2u(b: Bool) -> U32:
  match b:
    case True{}:
      1
    case False{}:
      0

def check.at(+want: U32, +n: U32, +sum: U32, r: P & U32) -> P & U32 & U32:
  (p, +x) = r
  (p, U32.add(n, b2u(U32.is_eq(x, want))), U32.add(sum, x))

# check vars[i].value == want
def check(st: P & U32 & U32, +i: U32, +want: U32) -> P & U32 & U32:
  (p, n, sum) = st
  check.at(want, n, sum, vfield(~Var.value, p, i))

def fst(r: P & U32) -> P:
  (p, x) = r
  p

# the smallest depth whose Array holds n slots
def depth(f: Nat, +n: U32, +cap: U32, d: Nat, done: Bool) -> Nat:
  match f done:
    case _ True{}:
      d
    case 0n False{}:
      d
    case 1n+g False{}:
      depth(g, n, U32.shl(cap), 1n+d, U32.is_ge(U32.shl(cap), n))

def planner(+nvars: U32, +ncons: U32) -> P:
  +vd = depth(32n, nvars, 1, 0n, U32.is_ge(1, nvars))
  +cd = depth(32n, ncons, 1, 0n, U32.is_ge(1, ncons))
  P{Array.new(Var, vd, Var{0, INil{}, NoRef{}, 7, True{}, 0}), Array.new(Con, cd, Stay{0, 0, False{}}), 1, 0, True{}}

# chainTest: n equality constraints chain vars[0] .. vars[n]
def chain.build(n: Nat, +i: U32, p: P) -> P:
  match n:
    case 0n:
      p
    case 1n+k:
      chain.build(k, U32.inc(i), fst(construct(p, Equal{1, i, U32.inc(i), NoDir{}})))

def chain.run(k: Nat, +i: U32, +n: U32, +plan: Ids, st: P & U32 & U32) -> P & U32 & U32:
  match k:
    case 0n:
      st
    case 1n+j:
      (p, c, s) = st
      chain.run(j, U32.inc(i), n, plan, check((plan_exec(plan, vupd(~Var.set_value, p, 0, i)), c, s), n, i))

def chain.fin(+e: U32, st: P & U32 & U32) -> P & U32 & U32:
  (p, c, s) = st
  (destroy(p, e), c, s)

def chain.plan(+n: U32, +e: U32, r: P & Ids) -> P & U32 & U32:
  (p, +plan) = r
  chain.fin(e, chain.run(100n, 0, n, plan, (p, 0, 0)))

def chain.edit(+n: U32, r: P & U32) -> P & U32 & U32:
  (p, +e) = r
  chain.plan(n, e, extract_plan(p, e))

def chain_test(+n: Nat) -> P & U32 & U32:
  +nu = U32.from_nat(n)
  p = chain.build(n, 0, planner(U32.inc(nu), U32.add(nu, 2)))
  chain.edit(nu, construct(fst(construct(p, Stay{4, nu, False{}})), Edit{3, 0, False{}}))

# projectionTest: vars 0 and 1 are scale and offset; src i is var 2i, dst i
# var 2i + 1, for i = 1 .. n
def proj.build(n: Nat, +i: U32, p: P) -> P:
  match n:
    case 0n:
      p
    case 1n+k:
      +src = U32.mul(i, 2)
      +dst = U32.inc(src)
      p1 = vupd(~Var.set_value, vupd(~Var.set_value, p, src, i), dst, i)
      p2 = fst(construct(p1, Stay{5, src, False{}}))
      proj.build(k, U32.inc(i), fst(construct(p2, Scale{1, src, dst, 0, 1, NoDir{}})))

# dests.at(i).value == (i + 1) * 5 + base, for i < n - 1
def proj.dests(k: Nat, +i: U32, +base: U32, st: P & U32 & U32) -> P & U32 & U32:
  match k:
    case 0n:
      st
    case 1n+j:
      proj.dests(j, U32.inc(i), base, check(st, U32.add(U32.mul(i, 2), 3), U32.add(U32.mul(U32.inc(i), 5), base)))

def proj.t3(+k: Nat, st: P & U32 & U32) -> P & U32 & U32:
  (p, c, s) = st
  proj.dests(k, 0, 2000, (change(p, 1, 2000), c, s))

def proj.t2(+k: Nat, st: P & U32 & U32) -> P & U32 & U32:
  (p, c, s) = st
  proj.t3(k, proj.dests(k, 0, 1000, (change(p, 0, 5), c, s)))

def proj.t1(+k: Nat, +src: U32, +dst: U32, st: P & U32 & U32) -> P & U32 & U32:
  (p, c, s) = st
  proj.t2(k, check((change(p, dst, 1050), c, s), src, 5))

def proj_test(+n: Nat) -> P & U32 & U32:
  +nu = U32.from_nat(n)
  +src = U32.mul(nu, 2)
  +dst = U32.inc(src)
  p0 = vupd(~Var.set_value, vupd(~Var.set_value, planner(U32.add(dst, 1), U32.add(U32.mul(nu, 2), 4)), 0, 10), 1, 1000)
  p = change(proj.build(n, 1, p0), src, 17)
  proj.t1(Nat.sub(n, 1n), src, dst, check((p, 0, 0), dst, 1170))

# Harness
# -------

def ok(p: P) -> Bool:
  match p:
    case P{_, _, _, _, k}:
      k

# innerBenchmarkLoop(n): chainTest(n), projectionTest(n); the checks passed,
# their checksum, and whether nothing failed
def inner.fin(a: P & U32 & U32, b: P & U32 & U32) -> U32 & U32 & Bool:
  (pa, ca, sa) = a
  (pb, cb, sb) = b
  (U32.add(ca, cb), U32.add(sa, sb), ok(pa) && ok(pb))

def inner(+n: Nat) -> U32 & U32 & Bool:
  inner.fin(chain_test(n), proj_test(n))

def run.at(+want: U32, r: U32 & U32 & Bool, x: U32 & U32 & Bool) -> U32 & U32 & Bool:
  (c0, s0, ok0) = r
  (+c, s, ok1) = x
  (c, s, ok0 && ok1 && U32.is_eq(c, want))

def run(k: Nat, +n: Nat, r: U32 & U32 & Bool) -> U32 & U32 & Bool:
  match k:
    case 0n:
      r
    case 1n+j:
      run(j, n, run.at(U32.add(100, U32.mul(U32.from_nat(n), 2)), r, inner(n)))

def report(+n: Nat, r: U32 & U32 & Bool) -> String:
  (c, s, ok) = r
  Bool.pick(String, ok, "", "incorrect result: ") ++ "chainTest and projectionTest(" ++ Nat.show(n) ++ "): " ++ U32.show(c) ++ " checks passed, checksum " ++ U32.show(s)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    k : Nat = Nat.mul(25n, List.length(&1, String, args))
    IO.print(report(12000n, run(k, 12000n, (0, 0, True{}))))
