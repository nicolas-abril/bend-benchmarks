# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/mcss/main.sml
# and MkMapReduceMCSS.sml, with the reduce of MPLLang/mpllib @ 06b8a55d60,
# lib/github.com/mpllang/mpllib/DelayedSeq.sml and SeqBasis.sml; deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# mcss: the maximum contiguous subsequence sum of n reals, n = 100,000,000
# times the number of command-line words. Element i is (hash(i) mod 1000 -
# 500) / 500. The sum is one parallel reduce: each element maps to a summary
# (best prefix, best suffix, best segment, total), and summaries combine
# associatively. As in SeqBasis.reduce, the range is cut into blocks of 5000,
# each folded left from the identity, and the blocks combine up a balanced
# fork tree (split at the middle block). Prints the best segment's sum.
#
# The input array is shared, read only, by every lane through Base's @unsafe
# Array.fork; each lane drops its handle when its block is read.

import Base

type Sum is Data:
  Sum{l: F32, r: F32, b: F32, t: F32}

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

def gen(+i: U32) -> F32:
  ((U32.to_f32((hash(i) % 1000 : U32)) - 500.0) / 500.0 : F32)

# Real.max
def max.at(lt: Bool, a: F32, b: F32) -> F32:
  match lt:
    case True{}:
      b
    case False{}:
      a

def max(+a: F32, +b: F32) -> F32:
  max.at(F32.is_lt(a, b), a, b)

def combine(x: Sum, y: Sum) -> Sum:
  match x y:
    case Sum{+l1, +r1, +b1, +t1} Sum{+l2, +r2, +b2, +t2}:
      Sum{max(l1, (t1 + l2 : F32)), max(r2, (r1 + t2 : F32)), max((r1 + l2 : F32), max(b1, b2)), (t1 + t2 : F32)}

def singleton(+v: F32) -> Sum:
  +vp = max(v, 0.0)
  Sum{vp, vp, vp, v}

# Input: SeqBasis.tabulate, grain 10000
# --------------------------------------

def tab.leaf(+k: Nat, +i: U32, a: Array<F32>) -> Array<F32>:
  match k:
    case 0n:
      a
    case 1n+p:
      tab.leaf(p, (i + 1 : U32), Array.set(F32, a, i, gen(i)))

@unsafe
def tab(+lo: U32, +k: U32, a: Array<F32>) -> Array<F32>:
  tab.at(U32.is_le(k, 10000), lo, k, a)

@unsafe
def tab.at(small: Bool, +lo: U32, +k: U32, a: Array<F32>) -> Array<F32>:
  match small:
    case True{}:
      tab.leaf(U32.to_nat(k), lo, a)
    case False{}:
      tab.fork(lo, U32.shr(k), k, Array.fork(F32, a))

@unsafe
def tab.fork(+lo: U32, +h: U32, +k: U32, f: Array<F32> & Array<F32>) -> Array<F32>:
  (a0, a1) = f
  l r = tab(lo, h, a0) tab((lo + h : U32), (k - h : U32), a1)
  Array.join(F32, l, r)

# The reduce: SeqBasis.reduce 5000 combine id (0, n) (singleton o nth)
# ---------------------------------------------------------------------

@unsafe
def fold.put(+k: Nat, +i: U32, acc: Sum, r: Array<F32> & F32) -> Sum:
  (a, +x) = r
  fold(k, (i + 1 : U32), combine(acc, singleton(x)), a)

# foldl combine acc (i, i + k)
@unsafe
def fold(+k: Nat, +i: U32, acc: Sum, a: Array<F32>) -> Sum:
  match k:
    case 0n:
      acc
    case 1n+p:
      fold.put(p, i, acc, Array.get(F32, a, i))

def id() -> Sum:
  Sum{0.0, 0.0, 0.0, 0.0}

@unsafe
def red.leaf(+i: U32, +n: U32, a: Array<F32>) -> Sum:
  +lo = (i * 5000 : U32)
  fold(U32.to_nat((U32.min((lo + 5000 : U32), n) - lo : U32)), lo, id(), a)

# red i j: the blocks [i, j), j - i >= 1
@unsafe
def red(+i: U32, +j: U32, +n: U32, a: Array<F32>) -> Sum:
  red.at(U32.is_eq((j - i : U32), 1), i, j, n, a)

@unsafe
def red.at(one: Bool, +i: U32, +j: U32, +n: U32, a: Array<F32>) -> Sum:
  match one:
    case True{}:
      red.leaf(i, n, a)
    case False{}:
      red.fork(i, (i + U32.shr((j - i : U32)) : U32), j, n, Array.fork(F32, a))

@unsafe
def red.fork(+i: U32, +mid: U32, +j: U32, +n: U32, f: Array<F32> & Array<F32>) -> Sum:
  (a0, a1) = f
  x y = red(i, mid, n, a0) red(mid, j, n, a1)
  combine(x, y)

def best(s: Sum) -> F32:
  match s:
    case Sum{l, r, b, t}:
      b

def depth(+n: U32) -> Nat:
  1n+U32.log2((n - 1 : U32))

def run(+n: U32) -> String:
  +m = (1 + (n - 1) / 5000 : U32)
  "result " ++ F32.show(best(red(0, m, n, tab(0, n, Array.new(F32, depth(n), 0.0)))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(100000000n, List.length(&1, String, args)))))
