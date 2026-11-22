# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/integrate/main.sml
# and MkIntegrate.sml (with DelayedSeq, its default -impl), with the reduce of
# MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/DelayedSeq.sml and
# SeqBasis.sml; deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# integrate: the integral of sqrt (1 / x) over [1, 1000] by the midpoint rule
# with n = 1,000,000,000 times the number of command-line words intervals:
# delta = 999 / n; X = DelayedSeq.tabulate (fn i => f (s' + i delta)) n, s' =
# 1 + delta / 2, is a delayed sequence, so DelayedSeq.reduce op+ 0.0 X is one
# parallel SeqBasis.reduce 5000 over the indices (blocks of 5000 folded left
# from 0, combined up a fork tree split at the middle block); the sum times
# delta is the result. Prints main.sml's parameter lines, the result and the
# comparison with the exact answer.

import Base

type Par is Data:
  Par{s: F32, d: F32}

# f x = Math.sqrt (1.0 / x), at s' + i delta
def gen(+p: Par, +i: U32) -> F32:
  Par{+s, +d} = p
  F32.sqrt((1.0 / (s + U32.to_f32(i) * d : F32) : F32))

# foldl op+ acc (i, i + k)
def fold(+k: Nat, +p: Par, +i: U32, +acc: F32) -> F32:
  match k:
    case 0n:
      acc
    case 1n+q:
      fold(q, p, (i + 1 : U32), (acc + gen(p, i) : F32))

def leaf(+p: Par, +b: U32, +n: U32) -> F32:
  +lo = (b * 5000 : U32)
  fold(U32.to_nat((U32.min((lo + 5000 : U32), n) - lo : U32)), p, lo, 0.0)

# red i j over the blocks [i, j), j - i >= 1
@unsafe
def red(+p: Par, +i: U32, +j: U32, +n: U32) -> F32:
  red.at(U32.is_eq((j - i : U32), 1), p, i, j, n)

@unsafe
def red.at(one: Bool, +p: Par, +i: U32, +j: U32, +n: U32) -> F32:
  match one:
    case True{}:
      leaf(p, i, n)
    case False{}:
      +mid = (i + (j - i) / 2 : U32)
      x y = red(p, i, mid, n) red(p, mid, j, n)
      (x + y : F32)

# SeqBasis.reduce 5000 op+ 0.0 (0, n) g: one fold at or below the grain
@unsafe
def reduce.at(small: Bool, +p: Par, +n: U32) -> F32:
  match small:
    case True{}:
      fold(U32.to_nat(n), p, 0, 0.0)
    case False{}:
      red(p, 0, (1 + (n - 1) / 5000 : U32), n)

# IntegrateDS.integrate f (1.0, 1000.0) n: (Seq.reduce op+ 0.0 X) * delta
@unsafe
def integrate(+n: U32) -> F32:
  +d = ((1000.0 - 1.0) / U32.to_f32(n) : F32)
  (reduce.at(U32.is_le(n, 5000), Par{(1.0 + d / 2.0 : F32), d}, n) * d : F32)

# the exact answer, 61.245553203367586639977870888654371, as an F32
def answer() -> F32:
  61.245553203367586

def check.at(close: Bool, +err: F32) -> String:
  match close:
    case True{}:
      "correct? yes"
    case False{}:
      "correct? no (error = " ++ F32.show(err) ++ ")"

def check(+r: F32) -> String:
  +err = F32.abs((r - answer() : F32))
  check.at(F32.is_le(err, 0.000001), err)

@unsafe
def run.go(+n: U32, +r: F32) -> String:
  "n      " ++ U32.show(n) ++ "\nimpl   delayed-seq\ncheck? no\nresult " ++ F32.show(r) ++ "\n" ++ check(r)

@unsafe
def run(+n: U32) -> String:
  run.go(n, integrate(n))

@unsafe
def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(1000000000n, List.length(&1, String, args)))))
