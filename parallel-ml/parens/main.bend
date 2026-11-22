# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/parens/main.sml
# and MkParens.sml, with MPLLang/mpllib @ 06b8a55d60,
# lib/github.com/mpllang/mpllib/ArraySequence.sml (tabulate), DelayedSeq.sml and
# SeqBasis.sml (reduce); deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# parens: checks that a sequence of n parentheses is balanced, n = 100,000,000
# times the number of command-line words. The input is `()()()...`, tabulated in
# parallel (grain 5000). Each paren maps to the pair (unmatched rights,
# unmatched lefts) and the pairs combine associatively in one parallel reduce:
# the range is cut into blocks of 5000, each folded left from (0, 0), and the
# blocks combine up a balanced fork tree (split at the middle block). The
# sequence is balanced when the result is (0, 0). Prints the result and the
# line main.sml's --check prints.
#
# The input array is shared, read only, by every lane through Base's @unsafe
# Array.fork; the tabulate's lanes each write only their own slots.

import Base

# (l, r): l unmatched Rights, then r unmatched Lefts
type LR is Data:
  LR{l: U32, r: U32}

def combine.at(gt: Bool, +l1: U32, +r1: U32, +l2: U32, +r2: U32) -> LR:
  match gt:
    case True{}:
      LR{l1, (r1 + r2 - l2 : U32)}
    case False{}:
      LR{(l1 + l2 - r1 : U32), r2}

def combine(x: LR, y: LR) -> LR:
  match x y:
    case LR{+l1, +r1} LR{+l2, +r2}:
      combine.at(U32.is_gt(r1, l2), l1, r1, l2, r2)

# Left is 0, Right is 1: Left => (0, 1), Right => (1, 0)
def singleton(+v: U32) -> LR:
  LR{v, (1 - v : U32)}

# gen i: Left when i is even
def gen(+i: U32) -> U32:
  U32.and(i, 1)

# Input: ArraySequence.tabulate (SeqBasis.tabulate 5000)
# -----------------------------------------------------

def tab.leaf(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      tab.leaf(p, (i + 1 : U32), a[i] <- gen(i))

@unsafe
def tab(+lo: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  tab.at(U32.is_le(k, 5000), lo, k, a)

@unsafe
def tab.at(small: Bool, +lo: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      tab.leaf(U32.to_nat(k), lo, a)
    case False{}:
      tab.fork(lo, U32.shr(k), k, Array.fork(U32, a))

@unsafe
def tab.fork(+lo: U32, +h: U32, +k: U32, f: Array<U32> & Array<U32>) -> Array<U32>:
  (a0, a1) = f
  l r = tab(lo, h, a0) tab((lo + h : U32), (k - h : U32), a1)
  Array.join(U32, l, r)

# The reduce: SeqBasis.reduce 5000 combine (0, 0) (0, n) (singleton o nth)
# ------------------------------------------------------------------------

@unsafe
def fold.put(+k: Nat, +i: U32, acc: LR, r: Array<U32> & U32) -> LR:
  (a, +x) = r
  fold(k, (i + 1 : U32), combine(acc, singleton(x)), a)

# foldl combine acc (i, i + k)
@unsafe
def fold(+k: Nat, +i: U32, acc: LR, a: Array<U32>) -> LR:
  match k:
    case 0n:
      acc
    case 1n+p:
      fold.put(p, i, acc, a[i])

@unsafe
def red.leaf(+i: U32, +n: U32, a: Array<U32>) -> LR:
  +lo = (i * 5000 : U32)
  fold(U32.to_nat((U32.min((lo + 5000 : U32), n) - lo : U32)), lo, LR{0, 0}, a)

# red i j: the blocks [i, j), j - i >= 1
@unsafe
def red(+i: U32, +j: U32, +n: U32, a: Array<U32>) -> LR:
  red.at(U32.is_eq((j - i : U32), 1), i, j, n, a)

@unsafe
def red.at(one: Bool, +i: U32, +j: U32, +n: U32, a: Array<U32>) -> LR:
  match one:
    case True{}:
      red.leaf(i, n, a)
    case False{}:
      red.fork(i, (i + U32.shr((j - i : U32)) : U32), j, n, Array.fork(U32, a))

@unsafe
def red.fork(+i: U32, +mid: U32, +j: U32, +n: U32, f: Array<U32> & Array<U32>) -> LR:
  (a0, a1) = f
  x y = red(i, mid, n, a0) red(mid, j, n, a1)
  combine(x, y)

# Driver
# ------

def depth(+n: U32) -> Nat:
  1n+U32.log2((n - 1 : U32))

# Bool.toString, and the words main.sml's check prints
def bool.show(b: Bool) -> String:
  match b:
    case True{}:
      "true"
    case False{}:
      "false"

def yes.show(b: Bool) -> String:
  match b:
    case True{}:
      "yes"
    case False{}:
      "no"

def report(+n: U32, s: LR) -> String:
  match s:
    case LR{+l, +r}:
      +ok = U32.is_zero(l) && U32.is_zero(r)
      +even = U32.is_zero(U32.and(n, 1))
      +correct = (even && ok) || (Bool.not(even) && Bool.not(ok))
      "result " ++ bool.show(ok) ++ " (" ++ U32.show(l) ++ ", " ++ U32.show(r) ++ ")\ncorrect? " ++ yes.show(correct)

def run(+n: U32) -> String:
  +m = (1 + (n - 1) / 5000 : U32)
  report(n, red(0, m, n, tab(0, n, Array.new(U32, depth(n), 0))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(100000000n, List.length(&1, String, args)))))
