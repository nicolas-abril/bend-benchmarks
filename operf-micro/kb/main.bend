# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's kb benchmark (OCamlPro/operf-micro @ 037f56c493,
# share/operf-micro/benchmarks/kb: terms.ml, equations.ml, orderings.ml, kb.ml
# and kbmain.ml, Xavier Leroy's Knuth-Bendix completion from the OCaml
# testsuite); deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/this-repo-MIT); the program it ports is INRIA's, under
# the Q Public License 1.0 (LICENSES/ocaml-QPL-1.0).
#
# kb: Knuth-Bendix completion of the seven equations of kbmain.ml's geom_rules
# (a group with three constants A, B, C) under the recursive path ordering
# with its lexicographic extension and the precedence U < * < I < B < C < A:
# critical pairs by unification, rewriting to normal form leftmost-outermost,
# rules oriented, entered, and the old ones simplified or turned back into
# equations, until no critical pair is left. Terms, rules and substitutions
# are datatypes and lists, as in the original; operator names are numbered by
# their rank (U 0, * 1, I 2, B 3, C 4, A 5); the original's failwith /
# Not_found / try are Maybe results. Runs the completion RUNS times; prints
# the canonical system (24 rules, as kbmain.ml's result.ml) and the number of
# runs. RUNS is 100 times the number of command-line words.

import Base

type Tm is Data:
  KVar{n: U32}
  KTerm{op: U32, sons: List<&2, Tm>}

type Rule is Data:
  Rule{number: U32, numvars: U32, lhs: Tm, rhs: Tm}

# an equation, a term pair
type Eqn is Data:
  Eqn{l: Tm, r: Tm}

# a binding of a substitution, (int * term)
type Sb is Data:
  Sb{v: U32, t: Tm}

# a superposition: a position (a path of argument numbers) and a unifier
type Sup is Data:
  Sup{u: List<&2, U32>, s: List<&2, Sb>}

type Ord is Data:
  OGreater{}
  OEqual{}
  ONotGE{}

# Terms
# -----

@unsafe def mem_u32(+x: U32, l: List<&2, U32>) -> Bool:
  match l:
    case Nil{}:
      False{}
    case Con{+y, rest}:
      mem_u32.at(x, rest, U32.is_eq(x, y))

@unsafe def mem_u32.at(+x: U32, rest: List<&2, U32>, hit: Bool) -> Bool:
  match hit:
    case True{}:
      True{}
    case False{}:
      mem_u32(x, rest)

@unsafe def union(l1: List<&2, U32>, +l2: List<&2, U32>) -> List<&2, U32>:
  match l1:
    case Nil{}:
      l2
    case Con{+a, r}:
      union.at(a, r, l2, mem_u32(a, l2))

@unsafe def union.at(+a: U32, r: List<&2, U32>, +l2: List<&2, U32>, there: Bool) -> List<&2, U32>:
  match there:
    case True{}:
      union(r, l2)
    case False{}:
      a <> union(r, l2)

@unsafe def vars(t: Tm) -> List<&2, U32>:
  match t:
    case KVar{+n}:
      [n]
    case KTerm{_, l}:
      vars.list(l)

@unsafe def vars.list(l: List<&2, Tm>) -> List<&2, U32>:
  match l:
    case Nil{}:
      []
    case Con{t, r}:
      union(vars(t), vars.list(r))

@unsafe def assoc(+v: U32, s: List<&2, Sb>) -> Maybe<&2, Tm>:
  match s:
    case Nil{}:
      None{}
    case Con{Sb{+w, +t}, rest}:
      assoc.at(v, t, rest, U32.is_eq(v, w))

@unsafe def assoc.at(+v: U32, +t: Tm, rest: List<&2, Sb>, hit: Bool) -> Maybe<&2, Tm>:
  match hit:
    case True{}:
      Some{t}
    case False{}:
      assoc(v, rest)

def substitute.var(+t: Tm, m: Maybe<&2, Tm>) -> Tm:
  match m:
    case Some{x}:
      x
    case None{}:
      t

@unsafe def substitute(+s: List<&2, Sb>, t: Tm) -> Tm:
  match t:
    case KTerm{+op, sons}:
      KTerm{op, substitute.list(s, sons)}
    case KVar{+n}:
      substitute.var(KVar{n}, assoc(n, s))

@unsafe def substitute.list(+s: List<&2, Sb>, l: List<&2, Tm>) -> List<&2, Tm>:
  match l:
    case Nil{}:
      []
    case Con{t, r}:
      substitute(s, t) <> substitute.list(s, r)

@unsafe def term_eq(a: Tm, b: Tm) -> Bool:
  match a b:
    case KVar{+x} KVar{+y}:
      U32.is_eq(x, y)
    case KVar{_} KTerm{_, _}:
      False{}
    case KTerm{_, _} KVar{_}:
      False{}
    case KTerm{+o1, s1} KTerm{+o2, s2}:
      term_eq.sons(s1, s2, U32.is_eq(o1, o2))

@unsafe def term_eq.sons(s1: List<&2, Tm>, s2: List<&2, Tm>, same: Bool) -> Bool:
  match same:
    case False{}:
      False{}
    case True{}:
      list_eq(s1, s2)

@unsafe def list_eq(a: List<&2, Tm>, b: List<&2, Tm>) -> Bool:
  match a b:
    case Nil{} Nil{}:
      True{}
    case Nil{} Con{_, _}:
      False{}
    case Con{_, _} Nil{}:
      False{}
    case Con{x, xs} Con{y, ys}:
      list_eq.rest(xs, ys, term_eq(x, y))

@unsafe def list_eq.rest(xs: List<&2, Tm>, ys: List<&2, Tm>, same: Bool) -> Bool:
  match same:
    case False{}:
      False{}
    case True{}:
      list_eq(xs, ys)

# replace m u n: m with its subterm at path u replaced by n (the original's
# failwith cases do not occur: paths come from super)
@unsafe def replace(m: Tm, u: List<&2, U32>, +n: Tm) -> Tm:
  match m u:
    case _ Nil{}:
      n
    case KTerm{+op, sons} Con{+i, u2}:
      KTerm{op, replace.nth(i, sons, u2, n)}
    case KVar{+v} Con{_, _}:
      KVar{v}

@unsafe def replace.nth(+i: U32, sons: List<&2, Tm>, +u: List<&2, U32>, +n: Tm) -> List<&2, Tm>:
  match sons:
    case Nil{}:
      []
    case Con{s, r}:
      replace.nth.at(i, s, r, u, n, U32.is_eq(i, 1))

@unsafe def replace.nth.at(+i: U32, s: Tm, r: List<&2, Tm>, +u: List<&2, U32>, +n: Tm, here: Bool) -> List<&2, Tm>:
  match here:
    case True{}:
      replace(s, u, n) <> r
    case False{}:
      s <> replace.nth((i - 1 : U32), r, u, n)

# matching term1 term2: the substitution making term1 term2, if any
@unsafe def match_rec(+s: List<&2, Sb>, t1: Tm, +t2: Tm) -> Maybe<&2, List<&2, Sb>>:
  match t1:
    case KVar{+v}:
      match_rec.var(v, t2, s, assoc(v, s))
    case KTerm{+op1, sons1}:
      match_rec.term(op1, sons1, s, t2)

@unsafe def match_rec.var(+v: U32, +t2: Tm, +s: List<&2, Sb>, m: Maybe<&2, Tm>) -> Maybe<&2, List<&2, Sb>>:
  match m:
    case Some{b}:
      match_rec.same(s, term_eq(t2, b))
    case None{}:
      Some{Sb{v, t2} <> s}

@unsafe def match_rec.same(s: List<&2, Sb>, same: Bool) -> Maybe<&2, List<&2, Sb>>:
  match same:
    case True{}:
      Some{s}
    case False{}:
      None{}

@unsafe def match_rec.term(+op1: U32, sons1: List<&2, Tm>, s: List<&2, Sb>, t2: Tm) -> Maybe<&2, List<&2, Sb>>:
  match t2:
    case KVar{_}:
      None{}
    case KTerm{+op2, sons2}:
      match_rec.ops(sons1, sons2, s, U32.is_eq(op1, op2))

@unsafe def match_rec.ops(sons1: List<&2, Tm>, sons2: List<&2, Tm>, s: List<&2, Sb>, same: Bool) ->
  Maybe<&2, List<&2, Sb>>:
  match same:
    case True{}:
      match_list(s, sons1, sons2)
    case False{}:
      None{}

# List.fold_left2 match_rec
@unsafe def match_list(s: List<&2, Sb>, l1: List<&2, Tm>, l2: List<&2, Tm>) -> Maybe<&2, List<&2, Sb>>:
  match l1 l2:
    case Nil{} Nil{}:
      Some{s}
    case Con{h1, r1} Con{h2, r2}:
      match_list.next(r1, r2, match_rec(s, h1, h2))
    case Nil{} Con{_, _}:
      None{}
    case Con{_, _} Nil{}:
      None{}

@unsafe def match_list.next(r1: List<&2, Tm>, r2: List<&2, Tm>, m: Maybe<&2, List<&2, Sb>>) ->
  Maybe<&2, List<&2, Sb>>:
  match m:
    case Some{s}:
      match_list(s, r1, r2)
    case None{}:
      None{}

def matching(t1: Tm, t2: Tm) -> Maybe<&2, List<&2, Sb>>:
  match_rec([], t1, t2)

# compsubst subst1 subst2: subst2 with subst1 applied, then subst1
@unsafe def compsubst(+s1: List<&2, Sb>, s2: List<&2, Sb>) -> List<&2, Sb>:
  match s2:
    case Nil{}:
      s1
    case Con{Sb{+v, t}, rest}:
      Sb{v, substitute(s1, t)} <> compsubst(s1, rest)

@unsafe def occurs(+n: U32, t: Tm) -> Bool:
  match t:
    case KVar{+m}:
      U32.is_eq(m, n)
    case KTerm{_, sons}:
      occurs.list(n, sons)

@unsafe def occurs.list(+n: U32, l: List<&2, Tm>) -> Bool:
  match l:
    case Nil{}:
      False{}
    case Con{t, r}:
      occurs.at(n, r, occurs(n, t))

@unsafe def occurs.at(+n: U32, r: List<&2, Tm>, hit: Bool) -> Bool:
  match hit:
    case True{}:
      True{}
    case False{}:
      occurs.list(n, r)

def unify.bind(+n: U32, +t: Tm, occ: Bool) -> Maybe<&2, List<&2, Sb>>:
  match occ:
    case True{}:
      None{}
    case False{}:
      Some{[Sb{n, t}]}

def unify.var(+n1: U32, +t1: Tm, +t2: Tm, same: Bool) -> Maybe<&2, List<&2, Sb>>:
  match same:
    case True{}:
      Some{[]}
    case False{}:
      unify.bind(n1, t2, occurs(n1, t2))

# unify term1 term2: a most general unifier, if any
@unsafe def unify(+t1: Tm, +t2: Tm) -> Maybe<&2, List<&2, Sb>>:
  unify.go(t1, t1, t2)

@unsafe def unify.go(m1: Tm, +t1: Tm, +t2: Tm) -> Maybe<&2, List<&2, Sb>>:
  match m1:
    case KVar{+n1}:
      unify.var(n1, t1, t2, term_eq(t1, t2))
    case KTerm{+op1, sons1}:
      unify.term(t2, op1, sons1, t1)

@unsafe def unify.term(m2: Tm, +op1: U32, sons1: List<&2, Tm>, +t1: Tm) -> Maybe<&2, List<&2, Sb>>:
  match m2:
    case KVar{+n2}:
      unify.bind(n2, t1, occurs(n2, t1))
    case KTerm{+op2, sons2}:
      unify.ops(sons1, sons2, U32.is_eq(op1, op2))

@unsafe def unify.ops(sons1: List<&2, Tm>, sons2: List<&2, Tm>, same: Bool) -> Maybe<&2, List<&2, Sb>>:
  match same:
    case True{}:
      unify.list([], sons1, sons2)
    case False{}:
      None{}

# List.fold_left2 (fun s t1 t2 -> compsubst (unify (substitute s t1)
# (substitute s t2)) s) [] sons1 sons2
@unsafe def unify.list(+s: List<&2, Sb>, l1: List<&2, Tm>, l2: List<&2, Tm>) -> Maybe<&2, List<&2, Sb>>:
  match l1 l2:
    case Nil{} Nil{}:
      Some{s}
    case Con{h1, r1} Con{h2, r2}:
      unify.list.next(s, r1, r2, unify(substitute(s, h1), substitute(s, h2)))
    case Nil{} Con{_, _}:
      None{}
    case Con{_, _} Nil{}:
      None{}

@unsafe def unify.list.next(+s: List<&2, Sb>, r1: List<&2, Tm>, r2: List<&2, Tm>, m: Maybe<&2, List<&2, Sb>>) ->
  Maybe<&2, List<&2, Sb>>:
  match m:
    case Some{u}:
      unify.list(compsubst(u, s), r1, r2)
    case None{}:
      None{}

# Printing
# --------

def op_name.go(n: Nat, l: List<&2, String>) -> String:
  match n l:
    case _ Nil{}:
      "?"
    case 0n Con{h, _}:
      h
    case 1n+p Con{_, t}:
      op_name.go(p, t)

def op_name(+op: U32) -> String:
  op_name.go(U32.to_nat(op), ["U", "*", "I", "B", "C", "A"])

# infix operators: "*" (the original's list also has "+", which no term uses)
def infix(+op: U32) -> Bool:
  U32.is_eq(op, 1)

@unsafe def pretty(t: Tm) -> String:
  match t:
    case KVar{+n}:
      "v" ++ U32.show(n)
    case KTerm{+op, sons}:
      pretty.term(op, sons, infix(op))

@unsafe def pretty.term(+op: U32, sons: List<&2, Tm>, inf: Bool) -> String:
  match inf:
    case True{}:
      pretty.infix(op, sons)
    case False{}:
      pretty.prefix(op, sons)

@unsafe def pretty.infix(+op: U32, sons: List<&2, Tm>) -> String:
  match sons:
    case Con{s1, Con{s2, Nil{}}}:
      pretty.close(s1) ++ op_name(op) ++ pretty.close(s2)
    case _:
      "?"

@unsafe def pretty.prefix(+op: U32, sons: List<&2, Tm>) -> String:
  match sons:
    case Nil{}:
      op_name(op)
    case Con{t, lt}:
      op_name(op) ++ "(" ++ pretty(t) ++ pretty.rest(lt) ++ ")"

@unsafe def pretty.rest(l: List<&2, Tm>) -> String:
  match l:
    case Nil{}:
      ""
    case Con{t, r}:
      "," ++ pretty(t) ++ pretty.rest(r)

@unsafe def pretty.close(t: Tm) -> String:
  match t:
    case KVar{+n}:
      pretty(KVar{n})
    case KTerm{+op, sons}:
      pretty.close.at(op, sons, infix(op))

@unsafe def pretty.close.at(+op: U32, sons: List<&2, Tm>, inf: Bool) -> String:
  match inf:
    case True{}:
      "(" ++ pretty(KTerm{op, sons}) ++ ")"
    case False{}:
      pretty(KTerm{op, sons})

def pretty_rule(r: Rule) -> String:
  match r:
    case Rule{+num, _, lhs, rhs}:
      U32.show(num) ++ " : " ++ pretty(lhs) ++ " = " ++ pretty(rhs) ++ "\n"

def pretty_rules(l: List<&2, Rule>) -> String:
  match l:
    case Nil{}:
      ""
    case Con{r, rest}:
      pretty_rule(r) ++ pretty_rules(rest)

# Equations
# ---------

# the variables of the reversed list numbered 1, 2, ...
def mk_rule.subst(l: List<&2, U32>, +k: U32, acc: List<&2, Sb>) -> List<&2, Sb> & U32:
  match l:
    case Nil{}:
      (List.reverse(&2, Sb, acc), k)
    case Con{+v, rest}:
      mk_rule.subst(rest, (k + 1 : U32), Sb{v, KVar{(k + 1 : U32)}} <> acc)

def mk_rule.fin(+num: U32, +m: Tm, +n: Tm, r: List<&2, Sb> & U32) -> Rule:
  (+s, +count) = r
  Rule{num, count, substitute(s, m), substitute(s, n)}

# mk_rule: standardizes an equation so that its variables are 1, 2, ...
def mk_rule(+num: U32, +m: Tm, +n: Tm) -> Rule:
  mk_rule.fin(num, m, n, mk_rule.subst(List.reverse(&2, U32, union(vars(m), vars(n))), 0, []))

def is_some(m: Maybe<&2, List<&2, Sb>>) -> Bool:
  match m:
    case Some{_}:
      True{}
    case None{}:
      False{}

def can_match(+l: Tm, +m: Tm) -> Bool:
  is_some(matching(l, m))

# reducible l m: m contains an instance of l
@unsafe def reducible(+l: Tm, +m: Tm) -> Bool:
  reducible.at(l, m, can_match(l, m))

@unsafe def reducible.at(+l: Tm, m: Tm, hit: Bool) -> Bool:
  match hit:
    case True{}:
      True{}
    case False{}:
      reducible.in(l, m)

@unsafe def reducible.in(+l: Tm, m: Tm) -> Bool:
  match m:
    case KTerm{_, sons}:
      reducible.sons(l, sons)
    case KVar{_}:
      False{}

@unsafe def reducible.sons(+l: Tm, sons: List<&2, Tm>) -> Bool:
  match sons:
    case Nil{}:
      False{}
    case Con{t, rest}:
      reducible.sons.at(l, rest, reducible(l, t))

@unsafe def reducible.sons.at(+l: Tm, rest: List<&2, Tm>, hit: Bool) -> Bool:
  match hit:
    case True{}:
      True{}
    case False{}:
      reducible.sons(l, rest)

# mreduce: the first rule whose left side matches m, applied at the top
@unsafe def mreduce(rules: List<&2, Rule>, +m: Tm) -> Maybe<&2, Tm>:
  match rules:
    case Nil{}:
      None{}
    case Con{Rule{_, _, +lhs, +rhs}, rest}:
      mreduce.at(rest, m, rhs, matching(lhs, m))

@unsafe def mreduce.at(rest: List<&2, Rule>, +m: Tm, +rhs: Tm, s: Maybe<&2, List<&2, Sb>>) -> Maybe<&2, Tm>:
  match s:
    case Some{sb}:
      Some{substitute(sb, rhs)}
    case None{}:
      mreduce(rest, m)

def mrewrite1.term(+f: U32, r: Maybe<&2, List<&2, Tm>>) -> Maybe<&2, Tm>:
  match r:
    case Some{sons}:
      Some{KTerm{f, sons}}
    case None{}:
      None{}

def mrewrite1.rest(+son: Tm, r: Maybe<&2, List<&2, Tm>>) -> Maybe<&2, List<&2, Tm>>:
  match r:
    case Some{rest}:
      Some{son <> rest}
    case None{}:
      None{}

# mrewrite1: one leftmost-outermost rewriting step, if any
@unsafe def mrewrite1(+rules: List<&2, Rule>, +m: Tm) -> Maybe<&2, Tm>:
  mrewrite1.at(mreduce(rules, m), rules, m)

@unsafe def mrewrite1.at(r: Maybe<&2, Tm>, +rules: List<&2, Rule>, m: Tm) -> Maybe<&2, Tm>:
  match r:
    case Some{x}:
      Some{x}
    case None{}:
      mrewrite1.in(rules, m)

@unsafe def mrewrite1.in(+rules: List<&2, Rule>, m: Tm) -> Maybe<&2, Tm>:
  match m:
    case KVar{_}:
      None{}
    case KTerm{+f, sons}:
      mrewrite1.term(f, mrewrite1.sons(rules, sons))

@unsafe def mrewrite1.sons(+rules: List<&2, Rule>, l: List<&2, Tm>) -> Maybe<&2, List<&2, Tm>>:
  match l:
    case Nil{}:
      None{}
    case Con{+son, rest}:
      mrewrite1.son(rules, son, rest, mrewrite1(rules, son))

@unsafe def mrewrite1.son(+rules: List<&2, Rule>, +son: Tm, rest: List<&2, Tm>, r: Maybe<&2, Tm>) ->
  Maybe<&2, List<&2, Tm>>:
  match r:
    case Some{s}:
      Some{s <> rest}
    case None{}:
      mrewrite1.rest(son, mrewrite1.sons(rules, rest))

# mrewrite_all: rewrite to a normal form
@unsafe def mrewrite_all(+rules: List<&2, Rule>, +m: Tm) -> Tm:
  mrewrite_all.at(rules, m, mrewrite1(rules, m))

@unsafe def mrewrite_all.at(+rules: List<&2, Rule>, +m: Tm, r: Maybe<&2, Tm>) -> Tm:
  match r:
    case Some{m2}:
      mrewrite_all(rules, m2)
    case None{}:
      m

# Orderings
# ---------

def is_gt(o: Ord) -> Bool:
  match o:
    case OGreater{}:
      True{}
    case OEqual{}:
      False{}
    case ONotGE{}:
      False{}

def is_ge(o: Ord) -> Bool:
  match o:
    case OGreater{}:
      True{}
    case OEqual{}:
      True{}
    case ONotGE{}:
      False{}

def to_ord(b: Bool) -> Ord:
  match b:
    case True{}:
      OGreater{}
    case False{}:
      ONotGE{}

def precedence.go(c: Cmp) -> Ord:
  match c:
    case EQ{}:
      OEqual{}
    case GT{}:
      OGreater{}
    case LT{}:
      ONotGE{}

# group_precedence: by rank, which is the operator's number
def precedence(+r1: U32, +r2: U32) -> Ord:
  precedence.go(U32.cmp(r1, r2))

# rpo: the recursive path ordering (orderings.ml's rpo), specialised to the
# instance kbmain.ml uses: group_precedence and the lexicographic extension
@unsafe def rpo(+m: Tm, +n: Tm) -> Ord:
  rpo.at(m, n, term_eq(m, n))

@unsafe def rpo.at(+m: Tm, +n: Tm, same: Bool) -> Ord:
  match same:
    case True{}:
      OEqual{}
    case False{}:
      rpo.m(m, m, n)

@unsafe def rpo.m(mm: Tm, +m: Tm, +n: Tm) -> Ord:
  match mm:
    case KVar{_}:
      ONotGE{}
    case KTerm{+op1, sons1}:
      rpo.n(n, m, op1, sons1, n)

@unsafe def rpo.n(nn: Tm, +m: Tm, +op1: U32, sons1: List<&2, Tm>, +n: Tm) -> Ord:
  match nn:
    case KVar{+vn}:
      to_ord(occurs(vn, m))
    case KTerm{+op2, sons2}:
      rpo.prec(precedence(op1, op2), m, sons1, n, sons2)

@unsafe def rpo.prec(p: Ord, +m: Tm, sons1: List<&2, Tm>, +n: Tm, sons2: List<&2, Tm>) -> Ord:
  match p:
    case OGreater{}:
      to_ord(all_gt(m, sons2))
    case OEqual{}:
      lex(m, n, sons1, sons2)
    case ONotGE{}:
      to_ord(any_ge(sons1, n))

# List.for_all (fun n' -> gt_ord rporec (m, n'))
@unsafe def all_gt(+m: Tm, l: List<&2, Tm>) -> Bool:
  match l:
    case Nil{}:
      True{}
    case Con{n, rest}:
      all_gt.at(m, rest, is_gt(rpo(m, n)))

@unsafe def all_gt.at(+m: Tm, rest: List<&2, Tm>, ok: Bool) -> Bool:
  match ok:
    case True{}:
      all_gt(m, rest)
    case False{}:
      False{}

# List.exists (fun m' -> ge_ord rporec (m', n))
@unsafe def any_ge(l: List<&2, Tm>, +n: Tm) -> Bool:
  match l:
    case Nil{}:
      False{}
    case Con{m, rest}:
      any_ge.at(rest, n, is_ge(rpo(m, n)))

@unsafe def any_ge.at(rest: List<&2, Tm>, +n: Tm, ok: Bool) -> Bool:
  match ok:
    case True{}:
      True{}
    case False{}:
      any_ge(rest, n)

# lex_ext rporec (m, n), its lexrec over the two argument lists
@unsafe def lex(+m: Tm, +n: Tm, l1: List<&2, Tm>, l2: List<&2, Tm>) -> Ord:
  match l1 l2:
    case Nil{} Nil{}:
      OEqual{}
    case Nil{} Con{_, _}:
      ONotGE{}
    case Con{_, _} Nil{}:
      OGreater{}
    case Con{x1, r1} Con{x2, r2}:
      lex.at(m, n, r1, r2, rpo(x1, x2))

@unsafe def lex.at(+m: Tm, +n: Tm, l1: List<&2, Tm>, l2: List<&2, Tm>, o: Ord) -> Ord:
  match o:
    case OGreater{}:
      to_ord(all_gt(m, l2))
    case OEqual{}:
      lex(m, n, l1, l2)
    case ONotGE{}:
      to_ord(any_ge(l1, n))

def greater(+a: Tm, +b: Tm) -> Bool:
  is_gt(rpo(a, b))

# Critical pairs
# --------------

def prefix(+k: U32, l: List<&2, Sup>) -> List<&2, Sup>:
  match l:
    case Nil{}:
      []
    case Con{Sup{u, s}, rest}:
      Sup{k <> u, s} <> prefix(k, rest)

def super.top(insides: List<&2, Sup>, m: Maybe<&2, List<&2, Sb>>) -> List<&2, Sup>:
  match m:
    case Some{s}:
      Sup{[], s} <> insides
    case None{}:
      insides

# super m n: every (u, subst) such that n/u (not a variable) unifies with m
@unsafe def super(+m: Tm, +n: Tm) -> List<&2, Sup>:
  super.go(n, m, n)

@unsafe def super.go(nn: Tm, +m: Tm, +n: Tm) -> List<&2, Sup>:
  match nn:
    case KVar{_}:
      []
    case KTerm{_, sons}:
      super.top(collate(m, 1, sons), unify(m, n))

@unsafe def collate(+m: Tm, +k: U32, sons: List<&2, Tm>) -> List<&2, Sup>:
  match sons:
    case Nil{}:
      []
    case Con{son, rest}:
      List.append(&2, Sup, prefix(k, super(m, son)), collate(m, (k + 1 : U32), rest))

# super_strict m n: the same with u not empty
@unsafe def super_strict(+m: Tm, n: Tm) -> List<&2, Sup>:
  match n:
    case KVar{_}:
      []
    case KTerm{_, sons}:
      collate(m, 1, sons)

# mk_pair: (subst (l2 with r1 at u), subst r2)
@unsafe def pairs(+l2: Tm, +r1: Tm, +r2: Tm, l: List<&2, Sup>) -> List<&2, Eqn>:
  match l:
    case Nil{}:
      []
    case Con{Sup{u, +s}, rest}:
      Eqn{substitute(s, replace(l2, u, r1)), substitute(s, r2)} <> pairs(l2, r1, r2, rest)

@unsafe def critical_pairs(e1: Eqn, e2: Eqn) -> List<&2, Eqn>:
  Eqn{+l1, +r1} = e1
  Eqn{+l2, +r2} = e2
  pairs(l2, r1, r2, super(l1, l2))

@unsafe def strict_critical_pairs(e1: Eqn, e2: Eqn) -> List<&2, Eqn>:
  Eqn{+l1, +r1} = e1
  Eqn{+l2, +r2} = e2
  pairs(l2, r1, r2, super_strict(l1, l2))

@unsafe def mutual_critical_pairs(+e1: Eqn, +e2: Eqn) -> List<&2, Eqn>:
  List.append(&2, Eqn, strict_critical_pairs(e1, e2), critical_pairs(e2, e1))

@unsafe def ren(+n: U32, t: Tm) -> Tm:
  match t:
    case KVar{+k}:
      KVar{(k + n : U32)}
    case KTerm{+op, sons}:
      KTerm{op, ren.list(n, sons)}

@unsafe def ren.list(+n: U32, l: List<&2, Tm>) -> List<&2, Tm>:
  match l:
    case Nil{}:
      []
    case Con{t, r}:
      ren(n, t) <> ren.list(n, r)

def rename(+n: U32, e: Eqn) -> Eqn:
  Eqn{t1, t2} = e
  Eqn{ren(n, t1), ren(n, t2)}

# Completion
# ----------

type Parts is Data:
  Parts{yes: List<&2, Rule>, no: List<&2, Rule>}

def partition.put(+r: Rule, yes: List<&2, Rule>, no: List<&2, Rule>, hit: Bool) -> Parts:
  match hit:
    case True{}:
      Parts{r <> yes, no}
    case False{}:
      Parts{yes, r <> no}

def partition.at(+r: Rule, p: Parts, hit: Bool) -> Parts:
  Parts{yes, no} = p
  partition.put(r, yes, no, hit)

def lhs_of(r: Rule) -> Tm:
  Rule{_, _, lhs, _} = r
  lhs

# partition (fun rule -> reducible left rule.lhs) rules
@unsafe def partition(+left: Tm, l: List<&2, Rule>) -> Parts:
  match l:
    case Nil{}:
      Parts{[], []}
    case Con{+r, rest}:
      partition.at(r, partition(left, rest), reducible(left, lhs_of(r)))

@unsafe def get_rule(+n: U32, l: List<&2, Rule>) -> Maybe<&2, Rule>:
  match l:
    case Nil{}:
      None{}
    case Con{+r, rest}:
      get_rule.at(n, r, rest, U32.is_eq(n, rule_number(r)))

def rule_number(r: Rule) -> U32:
  Rule{+num, _, _, _} = r
  num

@unsafe def get_rule.at(+n: U32, +r: Rule, rest: List<&2, Rule>, hit: Bool) -> Maybe<&2, Rule>:
  match hit:
    case True{}:
      Some{r}
    case False{}:
      get_rule(n, rest)

# right_reduce over the irreducible rules
@unsafe def right_reduce(+all: List<&2, Rule>, l: List<&2, Rule>) -> List<&2, Rule>:
  match l:
    case Nil{}:
      []
    case Con{Rule{+num, _, +lhs, +rhs}, rest}:
      mk_rule(num, lhs, mrewrite_all(all, rhs)) <> right_reduce(all, rest)

def rules_eqs(l: List<&2, Rule>) -> List<&2, Eqn>:
  match l:
    case Nil{}:
      []
    case Con{Rule{_, _, lhs, rhs}, rest}:
      Eqn{lhs, rhs} <> rules_eqs(rest)

# process failures (k, l) eqs, of kbrec j rules
@unsafe def process(+j: U32, +rules: List<&2, Rule>, failures: List<&2, Eqn>, +k: U32, +l: U32,
  eqs: List<&2, Eqn>) -> List<&2, Rule>:
  match eqs:
    case Nil{}:
      process.end(j, rules, failures, k, l, U32.is_lt(k, l))
    case Con{Eqn{m, n}, rest}:
      process.eq(j, rules, failures, k, l, rest, mrewrite_all(rules, m), mrewrite_all(rules, n))

# no equation left: the next critical pairs, or the rules (the original fails
# when non-orientable equations are left; geom_rules has none)
@unsafe def process.end(+j: U32, +rules: List<&2, Rule>, failures: List<&2, Eqn>, +k: U32, +l: U32,
  lt: Bool) -> List<&2, Rule>:
  match lt:
    case True{}:
      next(j, rules, failures, (k + 1 : U32), l)
    case False{}:
      process.end2(j, rules, failures, l, U32.is_lt(l, j))

@unsafe def process.end2(+j: U32, +rules: List<&2, Rule>, failures: List<&2, Eqn>, +l: U32, lt: Bool) ->
  List<&2, Rule>:
  match lt:
    case True{}:
      next(j, rules, failures, 1, (l + 1 : U32))
    case False{}:
      rules

@unsafe def process.eq(+j: U32, +rules: List<&2, Rule>, failures: List<&2, Eqn>, +k: U32, +l: U32,
  rest: List<&2, Eqn>, +m: Tm, +n: Tm) -> List<&2, Rule>:
  process.eq1(j, rules, failures, k, l, rest, m, n, term_eq(m, n))

@unsafe def process.eq1(+j: U32, +rules: List<&2, Rule>, failures: List<&2, Eqn>, +k: U32, +l: U32,
  rest: List<&2, Eqn>, +m: Tm, +n: Tm, same: Bool) -> List<&2, Rule>:
  match same:
    case True{}:
      process(j, rules, failures, k, l, rest)
    case False{}:
      process.eq2(j, rules, failures, k, l, rest, m, n, greater(m, n))

@unsafe def process.eq2(+j: U32, +rules: List<&2, Rule>, failures: List<&2, Eqn>, +k: U32, +l: U32,
  rest: List<&2, Eqn>, +m: Tm, +n: Tm, gt: Bool) -> List<&2, Rule>:
  match gt:
    case True{}:
      enter(j, rules, failures, k, l, rest, m, n)
    case False{}:
      process.eq3(j, rules, failures, k, l, rest, m, n, greater(n, m))

@unsafe def process.eq3(+j: U32, +rules: List<&2, Rule>, failures: List<&2, Eqn>, +k: U32, +l: U32,
  rest: List<&2, Eqn>, +m: Tm, +n: Tm, gt: Bool) -> List<&2, Rule>:
  match gt:
    case True{}:
      enter(j, rules, failures, k, l, rest, n, m)
    case False{}:
      process(j, rules, Eqn{m, n} <> failures, k, l, rest)

# enter_rule (left, right)
@unsafe def enter(+j: U32, +rules: List<&2, Rule>, failures: List<&2, Eqn>, +k: U32, +l: U32,
  eqs: List<&2, Eqn>, +left: Tm, +right: Tm) -> List<&2, Rule>:
  enter.parts(j, rules, failures, k, l, eqs, mk_rule((j + 1 : U32), left, right), partition(left, rules))

@unsafe def enter.parts(+j: U32, +rules: List<&2, Rule>, failures: List<&2, Eqn>, +k: U32, +l: U32,
  eqs: List<&2, Eqn>, +nr: Rule, p: Parts) -> List<&2, Rule>:
  Parts{redl, irredl} = p
  process((j + 1 : U32), nr <> right_reduce(nr <> rules, irredl), [], k, l,
    List.append(&2, Eqn, eqs, List.append(&2, Eqn, rules_eqs(redl), failures)))

# next_criticals failures (k, l)
@unsafe def next(+j: U32, +rules: List<&2, Rule>, failures: List<&2, Eqn>, +k: U32, +l: U32) -> List<&2, Rule>:
  next.l(j, rules, failures, k, l, get_rule(l, rules))

@unsafe def next.l(+j: U32, +rules: List<&2, Rule>, failures: List<&2, Eqn>, +k: U32, +l: U32,
  m: Maybe<&2, Rule>) -> List<&2, Rule>:
  match m:
    case None{}:
      next(j, rules, failures, 1, (l + 1 : U32))
    case Some{Rule{_, +nv, +lhs, +rhs}}:
      next.kl(j, rules, failures, k, l, nv, Eqn{lhs, rhs}, U32.is_eq(k, l))

@unsafe def next.kl(+j: U32, +rules: List<&2, Rule>, failures: List<&2, Eqn>, +k: U32, +l: U32, +nv: U32,
  +el: Eqn, same: Bool) -> List<&2, Rule>:
  match same:
    case True{}:
      process(j, rules, failures, k, l, strict_critical_pairs(el, rename(nv, el)))
    case False{}:
      next.k(j, rules, failures, k, l, nv, el, get_rule(k, rules))

@unsafe def next.k(+j: U32, +rules: List<&2, Rule>, failures: List<&2, Eqn>, +k: U32, +l: U32, +nv: U32,
  +el: Eqn, m: Maybe<&2, Rule>) -> List<&2, Rule>:
  match m:
    case None{}:
      next(j, rules, failures, (k + 1 : U32), l)
    case Some{Rule{_, _, +lk, +rk}}:
      process(j, rules, failures, k, l, mutual_critical_pairs(el, rename(nv, Eqn{lk, rk})))

# kbmain.ml's geom_rules (as equations: complete turns them into (lhs, rhs))
def mul(a: Tm, b: Tm) -> Tm:
  KTerm{1, [a, b]}

def inv(a: Tm) -> Tm:
  KTerm{2, [a]}

def cst(+op: U32) -> Tm:
  KTerm{op, []}

def geom_rules() -> List<&2, Eqn>:
  [Eqn{mul(cst(0), KVar{1}), KVar{1}},
   Eqn{mul(inv(KVar{1}), KVar{1}), cst(0)},
   Eqn{mul(mul(KVar{1}, KVar{2}), KVar{3}), mul(KVar{1}, mul(KVar{2}, KVar{3}))},
   Eqn{mul(cst(5), cst(3)), mul(cst(3), cst(5))},
   Eqn{mul(cst(4), cst(4)), cst(0)},
   Eqn{mul(cst(4), mul(cst(5), inv(cst(4)))), inv(cst(5))},
   Eqn{mul(cst(4), mul(cst(3), inv(cst(4)))), cst(3)}]

# complete greater [] geom_rules
def complete() -> List<&2, Rule>:
  List.reverse(&2, Rule, process(0, [], [], 0, 0, geom_rules()))

# Driver
# ------

@unsafe def run(c: Nat, +total: U32, last: List<&2, Rule>) -> U32 & List<&2, Rule>:
  match c:
    case 0n:
      (total, last)
    case 1n+p:
      run.at(p, total, complete())

@unsafe def run.at(c: Nat, +total: U32, +rs: List<&2, Rule>) -> U32 & List<&2, Rule>:
  run(c, (total + U32.from_nat(List.length(&2, Rule, rs)) : U32), rs)

def report(r: U32 & List<&2, Rule>) -> String:
  (+total, rs) = r
  pretty_rules(rs) ++ "rules in all runs " ++ U32.show(total)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(100n, List.length(&1, String, args))
    IO.print(report(run(r, 0, [])))
