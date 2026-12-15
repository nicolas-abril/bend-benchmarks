# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's boyer benchmark (OCamlPro/operf-micro @ 037f56c493,
# share/operf-micro/benchmarks/boyer/boyer.ml, the OCaml testsuite's version of
# the Boyer-Moore theorem-prover benchmark); deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/this-repo-MIT); the program it ports is INRIA's, under
# the Q Public License 1.0 (LICENSES/ocaml-QPL-1.0).
#
# boyer: rewrites a term with 106 lemmas (each head's lemmas tried in turn,
# the first whose left side unifies with the term rewriting it, innermost
# arguments first) and checks that the result is a tautology by case analysis
# on its ifs. The term is the original's implication chain with its
# substitution applied. A head is an integer id (the original's head records
# are unique per name and compared by address); its lemmas are a slot of an
# Array of lists (the original's mutable props field); the original's Unify
# and Failure exceptions are Maybe results. Runs the proof RUNS times; prints
# the size of the rewritten term (its nodes), the verdict and the number of
# proofs found. RUNS is 320 times the number of command-line words.

import Base

type Term is Data:
  TVar{v: U32}
  TProp{h: U32, args: List<&2, Term>}

type Lemma is Data:
  Lemma{l: Term, r: Term}

type Bind is Data:
  Bind{v: U32, t: Term}

# The data: generated from boyer.ml by reference/boyer/boyer_gen.py
# --------

# 91 heads, 106 lemmas; head ids:
# 0=true 1=false 2=if 3=equal 4=compile 5=reverse 6=codegen 7=optimize 8=nil 9=eqp 10=fix 11=gt
# 12=lt 13=le 14=ge 15=boolean 16=or 17=iff 18=and 19=implies 20=even1 21=zerop 22=odd 23=sub1
# 24=countps_ 25=countps_loop 26=zero 27=fact_ 28=fact_loop 29=one 30=reverse_ 31=reverse_loop
# 32=divides 33=remainder 34=assume_true 35=cons 36=assume_false 37=tautology_checker 38=tautologyp
# 39=normalize 40=falsify 41=falsify1 42=prime 43=not 44=add1 45=prime1 46=numberp 47=plus
# 48=difference 49=meaning 50=plus_tree 51=append 52=plus_fringe 53=times 54=exec 55=mc_flatten
# 56=flatten 57=member 58=length 59=intersect 60=nth 61=exp 62=count_list 63=sort_lp 64=quotient
# 65=power_eval 66=big_plus 67=power_rep 68=gcd 69=value 70=nlistp 71=listp 72=gother 73=samefringe
# 74=greatest_factor 75=times_list 76=prime_list 77=delete 78=sort2 79=dsort 80=six 81=two 82=sigma
# 83=last 84=car 85=assignment 86=assignedp 87=cdr 88=get 89=set 90=f

# if: 1 lemma(s), last added first
def lemmas.h2() -> List<&2, Lemma>:
  [Lemma{TProp{2, [TProp{2, [TVar{0}, TVar{1}, TVar{2}]}, TVar{3}, TVar{4}]},
      TProp{2, [TVar{0}, TProp{2, [TVar{1}, TVar{3}, TVar{4}]}, TProp{2, [TVar{2}, TVar{3}, TVar{4}]}]}}]

# equal: 14 lemma(s), last added first
def lemmas.h3() -> List<&2, Lemma>:
  [Lemma{TProp{3, [TProp{12, [TVar{23}, TVar{24}]}, TVar{25}]},
      TProp{2, [TProp{12, [TVar{23}, TVar{24}]}, TProp{3, [TProp{0, []}, TVar{25}]}, TProp{3, [TProp{1, []}, TVar{25}]}]}},
    Lemma{TProp{3, [TProp{48, [TVar{23}, TVar{24}]}, TProp{48, [TVar{25}, TVar{24}]}]},
      TProp{2, [TProp{12, [TVar{23}, TVar{24}]}, TProp{43, [TProp{12, [TVar{24}, TVar{25}]}]}, TProp{2, [TProp{12, [TVar{25}, TVar{24}]}, TProp{43, [TProp{12, [TVar{24}, TVar{23}]}]}, TProp{3, [TProp{10, [TVar{23}]}, TProp{10, [TVar{25}]}]}]}]}},
    Lemma{TProp{3, [TProp{53, [TVar{0}, TVar{1}]}, TProp{29, []}]},
      TProp{18, [TProp{43, [TProp{3, [TVar{0}, TProp{26, []}]}]}, TProp{43, [TProp{3, [TVar{1}, TProp{26, []}]}]}, TProp{46, [TVar{0}]}, TProp{46, [TVar{1}]}, TProp{3, [TProp{23, [TVar{0}]}, TProp{26, []}]}, TProp{3, [TProp{23, [TVar{1}]}, TProp{26, []}]}]}},
    Lemma{TProp{3, [TVar{23}, TProp{53, [TVar{23}, TVar{24}]}]},
      TProp{16, [TProp{3, [TVar{23}, TProp{26, []}]}, TProp{18, [TProp{46, [TVar{23}]}, TProp{3, [TVar{24}, TProp{29, []}]}]}]}},
    Lemma{TProp{3, [TVar{25}, TProp{53, [TVar{22}, TVar{25}]}]},
      TProp{18, [TProp{46, [TVar{25}]}, TProp{16, [TProp{3, [TVar{25}, TProp{26, []}]}, TProp{3, [TVar{22}, TProp{29, []}]}]}]}},
    Lemma{TProp{3, [TProp{74, [TVar{23}, TVar{24}]}, TProp{29, []}]},
      TProp{3, [TVar{23}, TProp{29, []}]}},
    Lemma{TProp{3, [TProp{74, [TVar{23}, TVar{24}]}, TProp{26, []}]},
      TProp{18, [TProp{16, [TProp{21, [TVar{24}]}, TProp{3, [TVar{24}, TProp{29, []}]}]}, TProp{3, [TVar{23}, TProp{26, []}]}]}},
    Lemma{TProp{3, [TProp{56, [TVar{23}]}, TProp{35, [TVar{24}, TProp{8, []}]}]},
      TProp{18, [TProp{70, [TVar{23}]}, TProp{3, [TVar{23}, TVar{24}]}]}},
    Lemma{TProp{3, [TProp{51, [TVar{0}, TVar{1}]}, TProp{51, [TVar{0}, TVar{2}]}]},
      TProp{3, [TVar{1}, TVar{2}]}},
    Lemma{TProp{3, [TProp{53, [TVar{23}, TVar{24}]}, TProp{26, []}]},
      TProp{16, [TProp{21, [TVar{23}]}, TProp{21, [TVar{24}]}]}},
    Lemma{TProp{3, [TVar{23}, TProp{48, [TVar{23}, TVar{24}]}]},
      TProp{18, [TProp{46, [TVar{23}]}, TProp{16, [TProp{3, [TVar{23}, TProp{26, []}]}, TProp{21, [TVar{24}]}]}]}},
    Lemma{TProp{3, [TProp{26, []}, TProp{48, [TVar{23}, TVar{24}]}]},
      TProp{43, [TProp{11, [TVar{24}, TVar{23}]}]}},
    Lemma{TProp{3, [TProp{47, [TVar{0}, TVar{1}]}, TProp{47, [TVar{0}, TVar{2}]}]},
      TProp{3, [TProp{10, [TVar{1}]}, TProp{10, [TVar{2}]}]}},
    Lemma{TProp{3, [TProp{47, [TVar{0}, TVar{1}]}, TProp{26, []}]},
      TProp{18, [TProp{21, [TVar{0}]}, TProp{21, [TVar{1}]}]}}]

# compile: 1 lemma(s), last added first
def lemmas.h4() -> List<&2, Lemma>:
  [Lemma{TProp{4, [TVar{5}]},
      TProp{5, [TProp{6, [TProp{7, [TVar{5}]}, TProp{8, []}]}]}}]

# reverse: 1 lemma(s), last added first
def lemmas.h5() -> List<&2, Lemma>:
  [Lemma{TProp{5, [TProp{51, [TVar{0}, TVar{1}]}]},
      TProp{51, [TProp{5, [TVar{1}]}, TProp{5, [TVar{0}]}]}}]

# eqp: 1 lemma(s), last added first
def lemmas.h9() -> List<&2, Lemma>:
  [Lemma{TProp{9, [TVar{23}, TVar{24}]},
      TProp{3, [TProp{10, [TVar{23}]}, TProp{10, [TVar{24}]}]}}]

# fix: 1 lemma(s), last added first
def lemmas.h10() -> List<&2, Lemma>:
  [Lemma{TProp{10, [TVar{23}]},
      TProp{2, [TProp{46, [TVar{23}]}, TVar{23}, TProp{26, []}]}}]

# gt: 1 lemma(s), last added first
def lemmas.h11() -> List<&2, Lemma>:
  [Lemma{TProp{11, [TVar{23}, TVar{24}]},
      TProp{12, [TVar{24}, TVar{23}]}}]

# lt: 7 lemma(s), last added first
def lemmas.h12() -> List<&2, Lemma>:
  [Lemma{TProp{12, [TProp{58, [TProp{77, [TVar{23}, TVar{11}]}]}, TProp{58, [TVar{11}]}]},
      TProp{57, [TVar{23}, TVar{11}]}},
    Lemma{TProp{12, [TVar{24}, TProp{47, [TVar{23}, TVar{24}]}]},
      TProp{43, [TProp{21, [TVar{23}]}]}},
    Lemma{TProp{12, [TProp{53, [TVar{23}, TVar{25}]}, TProp{53, [TVar{24}, TVar{25}]}]},
      TProp{18, [TProp{43, [TProp{21, [TVar{25}]}]}, TProp{12, [TVar{23}, TVar{24}]}]}},
    Lemma{TProp{12, [TProp{47, [TVar{23}, TVar{24}]}, TProp{47, [TVar{23}, TVar{25}]}]},
      TProp{12, [TVar{24}, TVar{25}]}},
    Lemma{TProp{12, [TProp{33, [TVar{23}, TVar{24}]}, TVar{23}]},
      TProp{18, [TProp{43, [TProp{21, [TVar{24}]}]}, TProp{43, [TProp{21, [TVar{23}]}]}, TProp{43, [TProp{12, [TVar{23}, TVar{24}]}]}]}},
    Lemma{TProp{12, [TProp{64, [TVar{8}, TVar{9}]}, TVar{8}]},
      TProp{18, [TProp{43, [TProp{21, [TVar{8}]}]}, TProp{16, [TProp{21, [TVar{9}]}, TProp{43, [TProp{3, [TVar{9}, TProp{29, []}]}]}]}]}},
    Lemma{TProp{12, [TProp{33, [TVar{23}, TVar{24}]}, TVar{24}]},
      TProp{43, [TProp{21, [TVar{24}]}]}}]

# le: 1 lemma(s), last added first
def lemmas.h13() -> List<&2, Lemma>:
  [Lemma{TProp{13, [TVar{23}, TVar{24}]},
      TProp{14, [TVar{24}, TVar{23}]}}]

# ge: 2 lemma(s), last added first
def lemmas.h14() -> List<&2, Lemma>:
  [Lemma{TProp{14, [TVar{23}, TVar{24}]},
      TProp{43, [TProp{12, [TVar{23}, TVar{24}]}]}},
    Lemma{TProp{14, [TVar{23}, TVar{24}]},
      TProp{13, [TVar{24}, TVar{23}]}}]

# boolean: 1 lemma(s), last added first
def lemmas.h15() -> List<&2, Lemma>:
  [Lemma{TProp{15, [TVar{23}]},
      TProp{16, [TProp{3, [TVar{23}, TProp{0, []}]}, TProp{3, [TVar{23}, TProp{1, []}]}]}}]

# or: 1 lemma(s), last added first
def lemmas.h16() -> List<&2, Lemma>:
  [Lemma{TProp{16, [TVar{15}, TVar{16}]},
      TProp{2, [TVar{15}, TProp{0, []}, TProp{2, [TVar{16}, TProp{0, []}, TProp{1, []}]}, TProp{1, []}]}}]

# iff: 1 lemma(s), last added first
def lemmas.h17() -> List<&2, Lemma>:
  [Lemma{TProp{17, [TVar{23}, TVar{24}]},
      TProp{18, [TProp{19, [TVar{23}, TVar{24}]}, TProp{19, [TVar{24}, TVar{23}]}]}}]

# and: 1 lemma(s), last added first
def lemmas.h18() -> List<&2, Lemma>:
  [Lemma{TProp{18, [TVar{15}, TVar{16}]},
      TProp{2, [TVar{15}, TProp{2, [TVar{16}, TProp{0, []}, TProp{1, []}]}, TProp{1, []}]}}]

# implies: 1 lemma(s), last added first
def lemmas.h19() -> List<&2, Lemma>:
  [Lemma{TProp{19, [TVar{15}, TVar{16}]},
      TProp{2, [TVar{15}, TProp{2, [TVar{16}, TProp{0, []}, TProp{1, []}]}, TProp{0, []}]}}]

# even1: 1 lemma(s), last added first
def lemmas.h20() -> List<&2, Lemma>:
  [Lemma{TProp{20, [TVar{23}]},
      TProp{2, [TProp{21, [TVar{23}]}, TProp{0, []}, TProp{22, [TProp{23, [TVar{23}]}]}]}}]

# zerop: 1 lemma(s), last added first
def lemmas.h21() -> List<&2, Lemma>:
  [Lemma{TProp{21, [TVar{23}]},
      TProp{16, [TProp{3, [TVar{23}, TProp{26, []}]}, TProp{43, [TProp{46, [TVar{23}]}]}]}}]

# countps_: 1 lemma(s), last added first
def lemmas.h24() -> List<&2, Lemma>:
  [Lemma{TProp{24, [TVar{11}, TVar{15}]},
      TProp{25, [TVar{11}, TVar{15}, TProp{26, []}]}}]

# fact_: 1 lemma(s), last added first
def lemmas.h27() -> List<&2, Lemma>:
  [Lemma{TProp{27, [TVar{8}]},
      TProp{28, [TVar{8}, TProp{29, []}]}}]

# reverse_: 1 lemma(s), last added first
def lemmas.h30() -> List<&2, Lemma>:
  [Lemma{TProp{30, [TVar{23}]},
      TProp{31, [TVar{23}, TProp{8, []}]}}]

# reverse_loop: 2 lemma(s), last added first
def lemmas.h31() -> List<&2, Lemma>:
  [Lemma{TProp{31, [TVar{23}, TProp{8, []}]},
      TProp{5, [TVar{23}]}},
    Lemma{TProp{31, [TVar{23}, TVar{24}]},
      TProp{51, [TProp{5, [TVar{23}]}, TVar{24}]}}]

# divides: 1 lemma(s), last added first
def lemmas.h32() -> List<&2, Lemma>:
  [Lemma{TProp{32, [TVar{23}, TVar{24}]},
      TProp{21, [TProp{33, [TVar{24}, TVar{23}]}]}}]

# remainder: 4 lemma(s), last added first
def lemmas.h33() -> List<&2, Lemma>:
  [Lemma{TProp{33, [TProp{53, [TVar{24}, TVar{23}]}, TVar{24}]},
      TProp{26, []}},
    Lemma{TProp{33, [TProp{53, [TVar{23}, TVar{25}]}, TVar{25}]},
      TProp{26, []}},
    Lemma{TProp{33, [TVar{23}, TVar{23}]},
      TProp{26, []}},
    Lemma{TProp{33, [TVar{24}, TProp{29, []}]},
      TProp{26, []}}]

# assume_true: 1 lemma(s), last added first
def lemmas.h34() -> List<&2, Lemma>:
  [Lemma{TProp{34, [TVar{21}, TVar{0}]},
      TProp{35, [TProp{35, [TVar{21}, TProp{0, []}]}, TVar{0}]}}]

# assume_false: 1 lemma(s), last added first
def lemmas.h36() -> List<&2, Lemma>:
  [Lemma{TProp{36, [TVar{21}, TVar{0}]},
      TProp{35, [TProp{35, [TVar{21}, TProp{1, []}]}, TVar{0}]}}]

# tautology_checker: 1 lemma(s), last added first
def lemmas.h37() -> List<&2, Lemma>:
  [Lemma{TProp{37, [TVar{23}]},
      TProp{38, [TProp{39, [TVar{23}]}, TProp{8, []}]}}]

# falsify: 1 lemma(s), last added first
def lemmas.h40() -> List<&2, Lemma>:
  [Lemma{TProp{40, [TVar{23}]},
      TProp{41, [TProp{39, [TVar{23}]}, TProp{8, []}]}}]

# prime: 1 lemma(s), last added first
def lemmas.h42() -> List<&2, Lemma>:
  [Lemma{TProp{42, [TVar{23}]},
      TProp{18, [TProp{43, [TProp{21, [TVar{23}]}]}, TProp{43, [TProp{3, [TVar{23}, TProp{44, [TProp{26, []}]}]}]}, TProp{45, [TVar{23}, TProp{23, [TVar{23}]}]}]}}]

# not: 1 lemma(s), last added first
def lemmas.h43() -> List<&2, Lemma>:
  [Lemma{TProp{43, [TVar{15}]},
      TProp{2, [TVar{15}, TProp{1, []}, TProp{0, []}]}}]

# numberp: 1 lemma(s), last added first
def lemmas.h46() -> List<&2, Lemma>:
  [Lemma{TProp{46, [TProp{74, [TVar{23}, TVar{24}]}]},
      TProp{43, [TProp{18, [TProp{16, [TProp{21, [TVar{24}]}, TProp{3, [TVar{24}, TProp{29, []}]}]}, TProp{43, [TProp{46, [TVar{23}]}]}]}]}}]

# plus: 3 lemma(s), last added first
def lemmas.h47() -> List<&2, Lemma>:
  [Lemma{TProp{47, [TVar{23}, TProp{44, [TVar{24}]}]},
      TProp{2, [TProp{46, [TVar{24}]}, TProp{44, [TProp{47, [TVar{23}, TVar{24}]}]}, TProp{44, [TVar{23}]}]}},
    Lemma{TProp{47, [TProp{33, [TVar{23}, TVar{24}]}, TProp{53, [TVar{24}, TProp{64, [TVar{23}, TVar{24}]}]}]},
      TProp{10, [TVar{23}]}},
    Lemma{TProp{47, [TProp{47, [TVar{23}, TVar{24}]}, TVar{25}]},
      TProp{47, [TVar{23}, TProp{47, [TVar{24}, TVar{25}]}]}}]

# difference: 7 lemma(s), last added first
def lemmas.h48() -> List<&2, Lemma>:
  [Lemma{TProp{48, [TProp{44, [TProp{44, [TVar{23}]}]}, TProp{81, []}]},
      TProp{10, [TVar{23}]}},
    Lemma{TProp{48, [TProp{44, [TProp{47, [TVar{24}, TVar{25}]}]}, TVar{25}]},
      TProp{44, [TVar{24}]}},
    Lemma{TProp{48, [TProp{47, [TVar{1}, TProp{47, [TVar{0}, TVar{2}]}]}, TVar{0}]},
      TProp{47, [TVar{1}, TVar{2}]}},
    Lemma{TProp{48, [TProp{47, [TVar{23}, TVar{24}]}, TProp{47, [TVar{23}, TVar{25}]}]},
      TProp{48, [TVar{24}, TVar{25}]}},
    Lemma{TProp{48, [TProp{47, [TVar{24}, TVar{23}]}, TVar{23}]},
      TProp{10, [TVar{24}]}},
    Lemma{TProp{48, [TProp{47, [TVar{23}, TVar{24}]}, TVar{23}]},
      TProp{10, [TVar{24}]}},
    Lemma{TProp{48, [TVar{23}, TVar{23}]},
      TProp{26, []}}]

# meaning: 3 lemma(s), last added first
def lemmas.h49() -> List<&2, Lemma>:
  [Lemma{TProp{49, [TProp{50, [TProp{77, [TVar{23}, TVar{24}]}]}, TVar{0}]},
      TProp{2, [TProp{57, [TVar{23}, TVar{24}]}, TProp{48, [TProp{49, [TProp{50, [TVar{24}]}, TVar{0}]}, TProp{49, [TVar{23}, TVar{0}]}]}, TProp{49, [TProp{50, [TVar{24}]}, TVar{0}]}]}},
    Lemma{TProp{49, [TProp{50, [TProp{52, [TVar{23}]}]}, TVar{0}]},
      TProp{10, [TProp{49, [TVar{23}, TVar{0}]}]}},
    Lemma{TProp{49, [TProp{50, [TProp{51, [TVar{23}, TVar{24}]}]}, TVar{0}]},
      TProp{47, [TProp{49, [TProp{50, [TVar{23}]}, TVar{0}]}, TProp{49, [TProp{50, [TVar{24}]}, TVar{0}]}]}}]

# append: 1 lemma(s), last added first
def lemmas.h51() -> List<&2, Lemma>:
  [Lemma{TProp{51, [TProp{51, [TVar{23}, TVar{24}]}, TVar{25}]},
      TProp{51, [TVar{23}, TProp{51, [TVar{24}, TVar{25}]}]}}]

# times: 4 lemma(s), last added first
def lemmas.h53() -> List<&2, Lemma>:
  [Lemma{TProp{53, [TVar{23}, TProp{44, [TVar{24}]}]},
      TProp{2, [TProp{46, [TVar{24}]}, TProp{47, [TVar{23}, TProp{53, [TVar{23}, TVar{24}]}, TProp{10, [TVar{23}]}]}]}},
    Lemma{TProp{53, [TVar{23}, TProp{48, [TVar{2}, TVar{22}]}]},
      TProp{48, [TProp{53, [TVar{2}, TVar{23}]}, TProp{53, [TVar{22}, TVar{23}]}]}},
    Lemma{TProp{53, [TProp{53, [TVar{23}, TVar{24}]}, TVar{25}]},
      TProp{53, [TVar{23}, TProp{53, [TVar{24}, TVar{25}]}]}},
    Lemma{TProp{53, [TVar{23}, TProp{47, [TVar{24}, TVar{25}]}]},
      TProp{47, [TProp{53, [TVar{23}, TVar{24}]}, TProp{53, [TVar{23}, TVar{25}]}]}}]

# exec: 1 lemma(s), last added first
def lemmas.h54() -> List<&2, Lemma>:
  [Lemma{TProp{54, [TProp{51, [TVar{23}, TVar{24}]}, TVar{15}, TVar{4}]},
      TProp{54, [TVar{24}, TProp{54, [TVar{23}, TVar{15}, TVar{4}]}, TVar{4}]}}]

# mc_flatten: 1 lemma(s), last added first
def lemmas.h55() -> List<&2, Lemma>:
  [Lemma{TProp{55, [TVar{23}, TVar{24}]},
      TProp{51, [TProp{56, [TVar{23}]}, TVar{24}]}}]

# flatten: 1 lemma(s), last added first
def lemmas.h56() -> List<&2, Lemma>:
  [Lemma{TProp{56, [TProp{87, [TProp{72, [TVar{23}]}]}]},
      TProp{2, [TProp{71, [TVar{23}]}, TProp{87, [TProp{56, [TVar{23}]}]}, TProp{35, [TProp{26, []}, TProp{8, []}]}]}}]

# member: 3 lemma(s), last added first
def lemmas.h57() -> List<&2, Lemma>:
  [Lemma{TProp{57, [TVar{0}, TProp{59, [TVar{1}, TVar{2}]}]},
      TProp{18, [TProp{57, [TVar{0}, TVar{1}]}, TProp{57, [TVar{0}, TVar{2}]}]}},
    Lemma{TProp{57, [TVar{23}, TProp{5, [TVar{24}]}]},
      TProp{57, [TVar{23}, TVar{24}]}},
    Lemma{TProp{57, [TVar{23}, TProp{51, [TVar{0}, TVar{1}]}]},
      TProp{16, [TProp{57, [TVar{23}, TVar{0}]}, TProp{57, [TVar{23}, TVar{1}]}]}}]

# length: 2 lemma(s), last added first
def lemmas.h58() -> List<&2, Lemma>:
  [Lemma{TProp{58, [TProp{35, [TVar{0}, TProp{35, [TVar{1}, TProp{35, [TVar{2}, TProp{35, [TVar{3}, TProp{35, [TVar{4}, TProp{35, [TVar{5}, TVar{6}]}]}]}]}]}]}]},
      TProp{47, [TProp{80, []}, TProp{58, [TVar{6}]}]}},
    Lemma{TProp{58, [TProp{5, [TVar{23}]}]},
      TProp{58, [TVar{23}]}}]

# nth: 3 lemma(s), last added first
def lemmas.h60() -> List<&2, Lemma>:
  [Lemma{TProp{60, [TProp{8, []}, TVar{8}]},
      TProp{2, [TProp{21, [TVar{8}]}, TProp{8, []}, TProp{26, []}]}},
    Lemma{TProp{60, [TProp{51, [TVar{0}, TVar{1}]}, TVar{8}]},
      TProp{51, [TProp{60, [TVar{0}, TVar{8}]}, TProp{60, [TVar{1}, TProp{48, [TVar{8}, TProp{58, [TVar{0}]}]}]}]}},
    Lemma{TProp{60, [TProp{26, []}, TVar{8}]},
      TProp{26, []}}]

# exp: 2 lemma(s), last added first
def lemmas.h61() -> List<&2, Lemma>:
  [Lemma{TProp{61, [TVar{8}, TProp{53, [TVar{9}, TVar{10}]}]},
      TProp{61, [TProp{61, [TVar{8}, TVar{9}]}, TVar{10}]}},
    Lemma{TProp{61, [TVar{8}, TProp{47, [TVar{9}, TVar{10}]}]},
      TProp{53, [TProp{61, [TVar{8}, TVar{9}]}, TProp{61, [TVar{8}, TVar{10}]}]}}]

# count_list: 1 lemma(s), last added first
def lemmas.h62() -> List<&2, Lemma>:
  [Lemma{TProp{62, [TVar{25}, TProp{63, [TVar{23}, TVar{24}]}]},
      TProp{47, [TProp{62, [TVar{25}, TVar{23}]}, TProp{62, [TVar{25}, TVar{24}]}]}}]

# quotient: 2 lemma(s), last added first
def lemmas.h64() -> List<&2, Lemma>:
  [Lemma{TProp{64, [TProp{53, [TVar{24}, TVar{23}]}, TVar{24}]},
      TProp{2, [TProp{21, [TVar{24}]}, TProp{26, []}, TProp{10, [TVar{23}]}]}},
    Lemma{TProp{64, [TProp{47, [TVar{23}, TProp{47, [TVar{23}, TVar{24}]}]}, TProp{81, []}]},
      TProp{47, [TVar{23}, TProp{64, [TVar{24}, TProp{81, []}]}]}}]

# power_eval: 4 lemma(s), last added first
def lemmas.h65() -> List<&2, Lemma>:
  [Lemma{TProp{65, [TProp{66, [TProp{67, [TVar{8}, TVar{1}]}, TProp{67, [TVar{9}, TVar{1}]}, TProp{26, []}, TVar{1}]}, TVar{1}]},
      TProp{47, [TVar{8}, TVar{9}]}},
    Lemma{TProp{65, [TProp{67, [TVar{8}, TVar{1}]}, TVar{1}]},
      TProp{10, [TVar{8}]}},
    Lemma{TProp{65, [TProp{66, [TVar{23}, TVar{24}, TVar{8}, TVar{1}]}, TVar{1}]},
      TProp{47, [TVar{8}, TProp{47, [TProp{65, [TVar{23}, TVar{1}]}, TProp{65, [TVar{24}, TVar{1}]}]}]}},
    Lemma{TProp{65, [TProp{66, [TVar{11}, TVar{8}, TVar{1}]}, TVar{1}]},
      TProp{47, [TProp{65, [TVar{11}, TVar{1}]}, TVar{8}]}}]

# gcd: 2 lemma(s), last added first
def lemmas.h68() -> List<&2, Lemma>:
  [Lemma{TProp{68, [TProp{53, [TVar{23}, TVar{25}]}, TProp{53, [TVar{24}, TVar{25}]}]},
      TProp{53, [TVar{25}, TProp{68, [TVar{23}, TVar{24}]}]}},
    Lemma{TProp{68, [TVar{23}, TVar{24}]},
      TProp{68, [TVar{24}, TVar{23}]}}]

# value: 1 lemma(s), last added first
def lemmas.h69() -> List<&2, Lemma>:
  [Lemma{TProp{69, [TProp{39, [TVar{23}]}, TVar{0}]},
      TProp{69, [TVar{23}, TVar{0}]}}]

# listp: 1 lemma(s), last added first
def lemmas.h71() -> List<&2, Lemma>:
  [Lemma{TProp{71, [TProp{72, [TVar{23}]}]},
      TProp{71, [TVar{23}]}}]

# samefringe: 1 lemma(s), last added first
def lemmas.h73() -> List<&2, Lemma>:
  [Lemma{TProp{73, [TVar{23}, TVar{24}]},
      TProp{3, [TProp{56, [TVar{23}]}, TProp{56, [TVar{24}]}]}}]

# times_list: 1 lemma(s), last added first
def lemmas.h75() -> List<&2, Lemma>:
  [Lemma{TProp{75, [TProp{51, [TVar{23}, TVar{24}]}]},
      TProp{53, [TProp{75, [TVar{23}]}, TProp{75, [TVar{24}]}]}}]

# prime_list: 1 lemma(s), last added first
def lemmas.h76() -> List<&2, Lemma>:
  [Lemma{TProp{76, [TProp{51, [TVar{23}, TVar{24}]}]},
      TProp{18, [TProp{76, [TVar{23}]}, TProp{76, [TVar{24}]}]}}]

# sort2: 1 lemma(s), last added first
def lemmas.h78() -> List<&2, Lemma>:
  [Lemma{TProp{78, [TProp{77, [TVar{23}, TVar{11}]}]},
      TProp{77, [TVar{23}, TProp{78, [TVar{11}]}]}}]

# dsort: 1 lemma(s), last added first
def lemmas.h79() -> List<&2, Lemma>:
  [Lemma{TProp{79, [TVar{23}]},
      TProp{78, [TVar{23}]}}]

# sigma: 1 lemma(s), last added first
def lemmas.h82() -> List<&2, Lemma>:
  [Lemma{TProp{82, [TProp{26, []}, TVar{8}]},
      TProp{64, [TProp{53, [TVar{8}, TProp{44, [TVar{8}]}]}, TProp{81, []}]}}]

# last: 1 lemma(s), last added first
def lemmas.h83() -> List<&2, Lemma>:
  [Lemma{TProp{83, [TProp{51, [TVar{0}, TVar{1}]}]},
      TProp{2, [TProp{71, [TVar{1}]}, TProp{83, [TVar{1}]}, TProp{2, [TProp{71, [TVar{0}]}, TProp{35, [TProp{84, [TProp{83, [TVar{0}]}]}, TVar{1}]}, TVar{1}]}]}}]

# car: 1 lemma(s), last added first
def lemmas.h84() -> List<&2, Lemma>:
  [Lemma{TProp{84, [TProp{72, [TVar{23}]}]},
      TProp{2, [TProp{71, [TVar{23}]}, TProp{84, [TProp{56, [TVar{23}]}]}, TProp{26, []}]}}]

# assignment: 1 lemma(s), last added first
def lemmas.h85() -> List<&2, Lemma>:
  [Lemma{TProp{85, [TVar{23}, TProp{51, [TVar{0}, TVar{1}]}]},
      TProp{2, [TProp{86, [TVar{23}, TVar{0}]}, TProp{85, [TVar{23}, TVar{0}]}, TProp{85, [TVar{23}, TVar{1}]}]}}]

# get: 1 lemma(s), last added first
def lemmas.h88() -> List<&2, Lemma>:
  [Lemma{TProp{88, [TVar{9}, TProp{89, [TVar{8}, TVar{21}, TVar{12}]}]},
      TProp{2, [TProp{9, [TVar{9}, TVar{8}]}, TVar{21}, TProp{88, [TVar{9}, TVar{12}]}]}}]

def lemma_table() -> Array<List<&2, Lemma>>:
  t = Array.new(List<&2, Lemma>, 7n, [])
  t = Array.set(List<&2, Lemma>, t, 2, lemmas.h2())
  t = Array.set(List<&2, Lemma>, t, 3, lemmas.h3())
  t = Array.set(List<&2, Lemma>, t, 4, lemmas.h4())
  t = Array.set(List<&2, Lemma>, t, 5, lemmas.h5())
  t = Array.set(List<&2, Lemma>, t, 9, lemmas.h9())
  t = Array.set(List<&2, Lemma>, t, 10, lemmas.h10())
  t = Array.set(List<&2, Lemma>, t, 11, lemmas.h11())
  t = Array.set(List<&2, Lemma>, t, 12, lemmas.h12())
  t = Array.set(List<&2, Lemma>, t, 13, lemmas.h13())
  t = Array.set(List<&2, Lemma>, t, 14, lemmas.h14())
  t = Array.set(List<&2, Lemma>, t, 15, lemmas.h15())
  t = Array.set(List<&2, Lemma>, t, 16, lemmas.h16())
  t = Array.set(List<&2, Lemma>, t, 17, lemmas.h17())
  t = Array.set(List<&2, Lemma>, t, 18, lemmas.h18())
  t = Array.set(List<&2, Lemma>, t, 19, lemmas.h19())
  t = Array.set(List<&2, Lemma>, t, 20, lemmas.h20())
  t = Array.set(List<&2, Lemma>, t, 21, lemmas.h21())
  t = Array.set(List<&2, Lemma>, t, 24, lemmas.h24())
  t = Array.set(List<&2, Lemma>, t, 27, lemmas.h27())
  t = Array.set(List<&2, Lemma>, t, 30, lemmas.h30())
  t = Array.set(List<&2, Lemma>, t, 31, lemmas.h31())
  t = Array.set(List<&2, Lemma>, t, 32, lemmas.h32())
  t = Array.set(List<&2, Lemma>, t, 33, lemmas.h33())
  t = Array.set(List<&2, Lemma>, t, 34, lemmas.h34())
  t = Array.set(List<&2, Lemma>, t, 36, lemmas.h36())
  t = Array.set(List<&2, Lemma>, t, 37, lemmas.h37())
  t = Array.set(List<&2, Lemma>, t, 40, lemmas.h40())
  t = Array.set(List<&2, Lemma>, t, 42, lemmas.h42())
  t = Array.set(List<&2, Lemma>, t, 43, lemmas.h43())
  t = Array.set(List<&2, Lemma>, t, 46, lemmas.h46())
  t = Array.set(List<&2, Lemma>, t, 47, lemmas.h47())
  t = Array.set(List<&2, Lemma>, t, 48, lemmas.h48())
  t = Array.set(List<&2, Lemma>, t, 49, lemmas.h49())
  t = Array.set(List<&2, Lemma>, t, 51, lemmas.h51())
  t = Array.set(List<&2, Lemma>, t, 53, lemmas.h53())
  t = Array.set(List<&2, Lemma>, t, 54, lemmas.h54())
  t = Array.set(List<&2, Lemma>, t, 55, lemmas.h55())
  t = Array.set(List<&2, Lemma>, t, 56, lemmas.h56())
  t = Array.set(List<&2, Lemma>, t, 57, lemmas.h57())
  t = Array.set(List<&2, Lemma>, t, 58, lemmas.h58())
  t = Array.set(List<&2, Lemma>, t, 60, lemmas.h60())
  t = Array.set(List<&2, Lemma>, t, 61, lemmas.h61())
  t = Array.set(List<&2, Lemma>, t, 62, lemmas.h62())
  t = Array.set(List<&2, Lemma>, t, 64, lemmas.h64())
  t = Array.set(List<&2, Lemma>, t, 65, lemmas.h65())
  t = Array.set(List<&2, Lemma>, t, 68, lemmas.h68())
  t = Array.set(List<&2, Lemma>, t, 69, lemmas.h69())
  t = Array.set(List<&2, Lemma>, t, 71, lemmas.h71())
  t = Array.set(List<&2, Lemma>, t, 73, lemmas.h73())
  t = Array.set(List<&2, Lemma>, t, 75, lemmas.h75())
  t = Array.set(List<&2, Lemma>, t, 76, lemmas.h76())
  t = Array.set(List<&2, Lemma>, t, 78, lemmas.h78())
  t = Array.set(List<&2, Lemma>, t, 79, lemmas.h79())
  t = Array.set(List<&2, Lemma>, t, 82, lemmas.h82())
  t = Array.set(List<&2, Lemma>, t, 83, lemmas.h83())
  t = Array.set(List<&2, Lemma>, t, 84, lemmas.h84())
  t = Array.set(List<&2, Lemma>, t, 85, lemmas.h85())
  t = Array.set(List<&2, Lemma>, t, 88, lemmas.h88())
  t

def subst() -> List<&2, Bind>:
  [Bind{23, TProp{90, [TProp{47, [TProp{47, [TVar{0}, TVar{1}]}, TProp{47, [TVar{2}, TProp{26, []}]}]}]}},
    Bind{24, TProp{90, [TProp{53, [TProp{53, [TVar{0}, TVar{1}]}, TProp{47, [TVar{2}, TVar{3}]}]}]}},
    Bind{25, TProp{90, [TProp{5, [TProp{51, [TProp{51, [TVar{0}, TVar{1}]}, TProp{8, []}]}]}]}},
    Bind{20, TProp{3, [TProp{47, [TVar{0}, TVar{1}]}, TProp{48, [TVar{23}, TVar{24}]}]}},
    Bind{22, TProp{12, [TProp{33, [TVar{0}, TVar{1}]}, TProp{57, [TVar{0}, TProp{58, [TVar{1}]}]}]}}]

def term() -> Term:
  TProp{19, [TProp{18, [TProp{19, [TVar{23}, TVar{24}]}, TProp{18, [TProp{19, [TVar{24}, TVar{25}]}, TProp{18, [TProp{19, [TVar{25}, TVar{20}]}, TProp{19, [TVar{20}, TVar{22}]}]}]}]}, TProp{19, [TVar{23}, TVar{22}]}]}

# Terms
# -----

def TRUE() -> U32:
  0

def FALSE() -> U32:
  1

def IF() -> U32:
  2

@unsafe def get_binding(s: List<&2, Bind>, +v: U32) -> Maybe<&2, Term>:
  match s:
    case Nil{}:
      None{}
    case Con{Bind{+w, +t}, rest}:
      get_binding.at(rest, v, t, U32.is_eq(v, w))

@unsafe def get_binding.at(rest: List<&2, Bind>, +v: U32, +t: Term, hit: Bool) -> Maybe<&2, Term>:
  match hit:
    case True{}:
      Some{t}
    case False{}:
      get_binding(rest, v)

def subst.var(+orig: Term, m: Maybe<&2, Term>) -> Term:
  match m:
    case Some{t}:
      t
    case None{}:
      orig

# apply_subst: an unbound variable becomes the whole term being substituted,
# as the original's as_rec answers `term` (its outer argument), not the variable
@unsafe def subst.rec(+alist: List<&2, Bind>, +orig: Term, t: Term) -> Term:
  match t:
    case TVar{+v}:
      subst.var(orig, get_binding(alist, v))
    case TProp{+h, args}:
      TProp{h, subst.list(alist, orig, args)}

@unsafe def subst.list(+alist: List<&2, Bind>, +orig: Term, l: List<&2, Term>) -> List<&2, Term>:
  match l:
    case Nil{}:
      []
    case Con{t, rest}:
      subst.rec(alist, orig, t) <> subst.list(alist, orig, rest)

def apply_subst(+alist: List<&2, Bind>, +t: Term) -> Term:
  subst.rec(alist, t, t)

# structural equality (heads by id), stopping at the first difference as
# OCaml's = does
@unsafe def term_eq(a: Term, b: Term) -> Bool:
  match a b:
    case TVar{+x} TVar{+y}:
      U32.is_eq(x, y)
    case TVar{_} TProp{_, _}:
      False{}
    case TProp{_, _} TVar{_}:
      False{}
    case TProp{+h1, a1} TProp{+h2, a2}:
      term_eq.args(a1, a2, U32.is_eq(h1, h2))

@unsafe def term_eq.args(a1: List<&2, Term>, a2: List<&2, Term>, same: Bool) -> Bool:
  match same:
    case False{}:
      False{}
    case True{}:
      list_eq(a1, a2)

@unsafe def list_eq(a: List<&2, Term>, b: List<&2, Term>) -> Bool:
  match a b:
    case Nil{} Nil{}:
      True{}
    case Nil{} Con{_, _}:
      False{}
    case Con{_, _} Nil{}:
      False{}
    case Con{x, xs} Con{y, ys}:
      list_eq.rest(xs, ys, term_eq(x, y))

@unsafe def list_eq.rest(xs: List<&2, Term>, ys: List<&2, Term>, same: Bool) -> Bool:
  match same:
    case False{}:
      False{}
    case True{}:
      list_eq(xs, ys)

# Unification
# -----------

def unify.same(s: List<&2, Bind>, same: Bool) -> Maybe<&2, List<&2, Bind>>:
  match same:
    case True{}:
      Some{s}
    case False{}:
      None{}

def unify.var(+t1: Term, +v: U32, +s: List<&2, Bind>, m: Maybe<&2, Term>) -> Maybe<&2, List<&2, Bind>>:
  match m:
    case Some{b}:
      unify.same(s, term_eq(b, t1))
    case None{}:
      Some{Bind{v, t1} <> s}

# unify1 term1 term2 subst: term2 is the lemma's side, whose variables bind
@unsafe def unify1(+t1: Term, t2: Term, +s: List<&2, Bind>) -> Maybe<&2, List<&2, Bind>>:
  match t2:
    case TVar{+v}:
      unify.var(t1, v, s, get_binding(s, v))
    case TProp{+h2, a2}:
      unify.prop(t1, h2, a2, s)

@unsafe def unify.prop(t1: Term, +h2: U32, a2: List<&2, Term>, s: List<&2, Bind>) -> Maybe<&2, List<&2, Bind>>:
  match t1:
    case TVar{_}:
      None{}
    case TProp{+h1, a1}:
      unify.heads(a1, a2, s, U32.is_eq(h1, h2))

@unsafe def unify.heads(a1: List<&2, Term>, a2: List<&2, Term>, s: List<&2, Bind>, same: Bool) ->
  Maybe<&2, List<&2, Bind>>:
  match same:
    case True{}:
      unify.lst(a1, a2, s)
    case False{}:
      None{}

@unsafe def unify.lst(l1: List<&2, Term>, l2: List<&2, Term>, s: List<&2, Bind>) -> Maybe<&2, List<&2, Bind>>:
  match l1 l2:
    case Nil{} Nil{}:
      Some{s}
    case Nil{} Con{_, _}:
      None{}
    case Con{_, _} Nil{}:
      None{}
    case Con{h1, r1} Con{h2, r2}:
      unify.next(r1, r2, unify1(h1, h2, s))

@unsafe def unify.next(r1: List<&2, Term>, r2: List<&2, Term>, m: Maybe<&2, List<&2, Bind>>) ->
  Maybe<&2, List<&2, Bind>>:
  match m:
    case Some{s}:
      unify.lst(r1, r2, s)
    case None{}:
      None{}

def unify(+t1: Term, t2: Term) -> Maybe<&2, List<&2, Bind>>:
  unify1(t1, t2, [])

# Rewriting
# ---------

# rewrite: the arguments first, then the head's lemmas in turn
@unsafe def rewrite(t: Term, tab: Array<List<&2, Lemma>>) -> Array<List<&2, Lemma>> & Term:
  match t:
    case TVar{+v}:
      (tab, TVar{v})
    case TProp{+h, args}:
      rewrite.args(h, rewrite.list(args, tab))

@unsafe def rewrite.list(l: List<&2, Term>, tab: Array<List<&2, Lemma>>) ->
  Array<List<&2, Lemma>> & List<&2, Term>:
  match l:
    case Nil{}:
      (tab, [])
    case Con{t, rest}:
      rewrite.cons(rest, rewrite(t, tab))

@unsafe def rewrite.cons(rest: List<&2, Term>, r: Array<List<&2, Lemma>> & Term) ->
  Array<List<&2, Lemma>> & List<&2, Term>:
  (tab, +t) = r
  rewrite.cons2(t, rewrite.list(rest, tab))

@unsafe def rewrite.cons2(+t: Term, r: Array<List<&2, Lemma>> & List<&2, Term>) ->
  Array<List<&2, Lemma>> & List<&2, Term>:
  (tab, rest) = r
  (tab, t <> rest)

@unsafe def rewrite.args(+h: U32, r: Array<List<&2, Lemma>> & List<&2, Term>) -> Array<List<&2, Lemma>> & Term:
  (tab, +args) = r
  rewrite.props(TProp{h, args}, Array.get(List<&2, Lemma>, tab, h))

@unsafe def rewrite.props(+t: Term, r: Array<List<&2, Lemma>> & List<&2, Lemma>) -> Array<List<&2, Lemma>> & Term:
  (tab, lemmas) = r
  rewrite.with(lemmas, t, tab)

# rewrite_with_lemmas
@unsafe def rewrite.with(lemmas: List<&2, Lemma>, +t: Term, tab: Array<List<&2, Lemma>>) ->
  Array<List<&2, Lemma>> & Term:
  match lemmas:
    case Nil{}:
      (tab, t)
    case Con{Lemma{+t1, +t2}, rest}:
      rewrite.try(unify(t, t1), t2, rest, t, tab)

@unsafe def rewrite.try(m: Maybe<&2, List<&2, Bind>>, +t2: Term, rest: List<&2, Lemma>, +t: Term,
  tab: Array<List<&2, Lemma>>) -> Array<List<&2, Lemma>> & Term:
  match m:
    case Some{s}:
      rewrite(apply_subst(s, t2), tab)
    case None{}:
      rewrite.with(rest, t, tab)

# Tautology checker
# -----------------

@unsafe def mem(+x: Term, l: List<&2, Term>) -> Bool:
  match l:
    case Nil{}:
      False{}
    case Con{y, rest}:
      mem.at(x, rest, term_eq(x, y))

@unsafe def mem.at(+x: Term, rest: List<&2, Term>, hit: Bool) -> Bool:
  match hit:
    case True{}:
      True{}
    case False{}:
      mem(x, rest)

def or_mem(+x: Term, +lst: List<&2, Term>, named: Bool) -> Bool:
  match named:
    case True{}:
      True{}
    case False{}:
      mem(x, lst)

# truep x lst (falsep with the id of false): its head is true, or it is in lst
def truep(+name: U32, m: Term, +x: Term, +lst: List<&2, Term>) -> Bool:
  match m:
    case TProp{+h, _}:
      or_mem(x, lst, U32.is_eq(h, name))
    case TVar{_}:
      mem(x, lst)

@unsafe def taut(+x: Term, +tl: List<&2, Term>, +fl: List<&2, Term>) -> Bool:
  taut.t(x, tl, fl, truep(TRUE(), x, x, tl))

@unsafe def taut.t(+x: Term, +tl: List<&2, Term>, +fl: List<&2, Term>, t: Bool) -> Bool:
  match t:
    case True{}:
      True{}
    case False{}:
      taut.f(x, tl, fl, truep(FALSE(), x, x, fl))

@unsafe def taut.f(x: Term, +tl: List<&2, Term>, +fl: List<&2, Term>, f: Bool) -> Bool:
  match f:
    case True{}:
      False{}
    case False{}:
      taut.x(x, tl, fl)

@unsafe def taut.x(x: Term, +tl: List<&2, Term>, +fl: List<&2, Term>) -> Bool:
  match x:
    case TVar{_}:
      False{}
    case TProp{+h, args}:
      taut.args(args, h, tl, fl)

# an if with three arguments; any other head is not a tautology (the
# original's assert false on other arities is never reached)
@unsafe def taut.args(args: List<&2, Term>, +h: U32, +tl: List<&2, Term>, +fl: List<&2, Term>) -> Bool:
  match args:
    case Con{+test, Con{+yes, Con{+no, Nil{}}}}:
      taut.if(test, yes, no, tl, fl, U32.is_eq(h, IF()))
    case _:
      False{}

@unsafe def taut.if(+test: Term, +yes: Term, +no: Term, +tl: List<&2, Term>, +fl: List<&2, Term>, is_if: Bool) -> Bool:
  match is_if:
    case False{}:
      False{}
    case True{}:
      taut.case(test, yes, no, tl, fl, truep(TRUE(), test, test, tl))

@unsafe def taut.case(+test: Term, +yes: Term, +no: Term, +tl: List<&2, Term>, +fl: List<&2, Term>, t: Bool) -> Bool:
  match t:
    case True{}:
      taut(yes, tl, fl)
    case False{}:
      taut.case2(test, yes, no, tl, fl, truep(FALSE(), test, test, fl))

@unsafe def taut.case2(+test: Term, +yes: Term, +no: Term, +tl: List<&2, Term>, +fl: List<&2, Term>, f: Bool) -> Bool:
  match f:
    case True{}:
      taut(no, tl, fl)
    case False{}:
      taut.both(test, no, tl, fl, taut(yes, test <> tl, fl))

@unsafe def taut.both(+test: Term, +no: Term, +tl: List<&2, Term>, +fl: List<&2, Term>, ok: Bool) -> Bool:
  match ok:
    case False{}:
      False{}
    case True{}:
      taut(no, tl, test <> fl)

# Driver
# ------

@unsafe def size(t: Term) -> U32:
  match t:
    case TVar{_}:
      1
    case TProp{_, args}:
      (1 + size.list(args) : U32)

@unsafe def size.list(l: List<&2, Term>) -> U32:
  match l:
    case Nil{}:
      0
    case Con{t, rest}:
      (size(t) + size.list(rest) : U32)

type Res is Data:
  Res{size: U32, ok: Bool}

def proof(r: Array<List<&2, Lemma>> & Term) -> Array<List<&2, Lemma>> & Res:
  (tab, +y) = r
  (tab, Res{size(y), taut(y, [], [])})

def run.add(+proved: U32, ok: Bool) -> U32:
  match ok:
    case True{}:
      (proved + 1 : U32)
    case False{}:
      proved

@unsafe def run(c: Nat, +proved: U32, last: Res, tab: Array<List<&2, Lemma>>) -> U32 & Res:
  match c:
    case 0n:
      (proved, last)
    case 1n+p:
      run.at(p, proved, proof(rewrite(apply_subst(subst(), term()), tab)))

@unsafe def run.at(c: Nat, +proved: U32, r: Array<List<&2, Lemma>> & Res) -> U32 & Res:
  (tab, res) = r
  Res{+n, +ok} = res
  run(c, run.add(proved, ok), Res{n, ok}, tab)

def report(r: U32 & Res) -> String:
  (+proved, last) = r
  Res{+n, ok} = last
  "rewritten term size " ++ U32.show(n) ++ "\ntautology " ++ Bool.show(ok) ++ "\nproved "
    ++ U32.show(proved)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(320n, List.length(&1, String, args))
    IO.print(report(run(r, 0, Res{0, False{}}, lemma_table())))
