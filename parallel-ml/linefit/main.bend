# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/linefit/main.sml
# and MkLineFit.sml (with OldDelayedSeq, the version linefit.mlb builds), with
# MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/OldDelayedSeq.sml,
# ArraySequence.sml and SeqBasis.sml; deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# linefit: the least-squares line through n points, n = 250,000,000 times the
# number of command-line words; point i is (i, i). The points are tabulated in
# parallel (ArraySequence.tabulate, grain 5000). MkLineFit then takes two sums
# over them, each a delayed map reduced by SeqBasis.reduce 5000 (blocks of
# 5000 folded left from (0, 0), combined pairwise up a fork tree split at the
# middle block): first (sum x, sum y), then, with the means xa and ya,
# (sum (x - xa)^2, sum (x - xa) y); b is the ratio of the second pair and
# a = ya - xa b. main.sml prints nothing but its timings; the port prints a and
# b, then what main.sml prints with -check.
#
# The points are two arrays (x and y), shared, read only, by every lane through
# Base's @unsafe Array.fork; each lane drops its handles when its block is read.

import Base

type P is Data:
  P{x: F32, y: F32}

type Two is Type:
  Two{a: Array<F32>, b: Array<F32>}

def depth(+n: U32) -> Nat:
  1n+U32.log2((U32.max(n, 2) - 1 : U32))

def sum_pair(p: P, q: P) -> P:
  match p q:
    case P{+x1, +y1} P{+x2, +y2}:
      P{(x1 + x2 : F32), (y1 + y2 : F32)}

# The input: ArraySequence.tabulate gen n, gen i = (i, i)
# ------------------------------------------------------

def tab.leaf(+k: Nat, +i: U32, t: Two) -> Two:
  match k:
    case 0n:
      t
    case 1n+p:
      Two{xs, ys} = t
      +v = U32.to_f32(i)
      tab.leaf(p, (i + 1 : U32), Two{Array.set(F32, xs, i, v), Array.set(F32, ys, i, v)})

@unsafe
def fork2.go(fa: Array<F32> & Array<F32>, fb: Array<F32> & Array<F32>) -> Two & Two:
  (a0, a1) = fa
  (b0, b1) = fb
  (Two{a0, b0}, Two{a1, b1})

@unsafe
def fork2(t: Two) -> Two & Two:
  Two{a, b} = t
  fork2.go(Array.fork(F32, a), Array.fork(F32, b))

@unsafe
def join2(l: Two, r: Two) -> Two:
  Two{la, lb} = l
  Two{ra, rb} = r
  Two{Array.join(F32, la, ra), Array.join(F32, lb, rb)}

# parfor 5000 (lo, lo + k): halves in parallel above the grain
@unsafe
def tab(+lo: U32, +k: U32, t: Two) -> Two:
  tab.at(U32.is_le(k, 5000), lo, k, t)

@unsafe
def tab.at(small: Bool, +lo: U32, +k: U32, t: Two) -> Two:
  match small:
    case True{}:
      tab.leaf(U32.to_nat(k), lo, t)
    case False{}:
      tab.fork(lo, U32.shr(k), k, fork2(t))

@unsafe
def tab.fork(+lo: U32, +h: U32, +k: U32, f: Two & Two) -> Two:
  (a0, a1) = f
  l r = tab(lo, h, a0) tab((lo + h : U32), (k - h : U32), a1)
  join2(l, r)

# SeqBasis.reduce 5000 sumPair (0.0, 0.0) (0, n) (f o nth points)
# ---------------------------------------------------------------

# f: the first sum's (fn (x, y) => (x, y)), or the second's
# (fn (x, y) => (square (x - xa), (x - xa) * y)), e = (xa, ya)
def f.at(second: Bool, +e: P, +x: F32, +y: F32) -> P:
  match second:
    case False{}:
      P{x, y}
    case True{}:
      P{xa, _} = e
      +d = (x - xa : F32)
      P{(d * d : F32), (d * y : F32)}

type R is Type:
  R{t: Two, p: P}

@unsafe
def fold.y(+k: Nat, +m: Bool, +e: P, +i: U32, +acc: P, +x: F32, xs: Array<F32>, r: Array<F32> & F32) -> R:
  (ys, +y) = r
  fold(k, m, e, (i + 1 : U32), sum_pair(acc, f.at(m, e, x, y)), xs, ys)

@unsafe
def fold.x(+k: Nat, +m: Bool, +e: P, +i: U32, +acc: P, ys: Array<F32>, r: Array<F32> & F32) -> R:
  (xs, +x) = r
  fold.y(k, m, e, i, acc, x, xs, Array.get(F32, ys, i))

# foldl sumPair acc (i, i + k) (f o nth points)
@unsafe
def fold(+k: Nat, +m: Bool, +e: P, +i: U32, +acc: P, xs: Array<F32>, ys: Array<F32>) -> R:
  match k:
    case 0n:
      R{Two{xs, ys}, acc}
    case 1n+q:
      fold.x(q, m, e, i, acc, ys, Array.get(F32, xs, i))

@unsafe
def leaf(+m: Bool, +e: P, +b: U32, +n: U32, t: Two) -> R:
  Two{xs, ys} = t
  +lo = (b * 5000 : U32)
  fold(U32.to_nat((U32.min((lo + 5000 : U32), n) - lo : U32)), m, e, lo, P{0.0, 0.0}, xs, ys)

@unsafe
def red.join(x: R, y: R) -> R:
  R{t0, p0} = x
  R{t1, p1} = y
  R{join2(t0, t1), sum_pair(p0, p1)}

@unsafe
def red.fork(+m: Bool, +e: P, +i: U32, +mid: U32, +j: U32, +n: U32, f: Two & Two) -> R:
  (t0, t1) = f
  x y = red(m, e, i, mid, n, t0) red(m, e, mid, j, n, t1)
  red.join(x, y)

# red i j over the blocks [i, j), j - i >= 1
@unsafe
def red.at(one: Bool, +m: Bool, +e: P, +i: U32, +j: U32, +n: U32, t: Two) -> R:
  match one:
    case True{}:
      leaf(m, e, i, n, t)
    case False{}:
      red.fork(m, e, i, (i + (j - i) / 2 : U32), j, n, fork2(t))

@unsafe
def red(+m: Bool, +e: P, +i: U32, +j: U32, +n: U32, t: Two) -> R:
  red.at(U32.is_eq((j - i : U32), 1), m, e, i, j, n, t)

@unsafe
def sum.at(small: Bool, +m: Bool, +e: P, +n: U32, t: Two) -> R:
  match small:
    case True{}:
      Two{xs, ys} = t
      fold(U32.to_nat(n), m, e, 0, P{0.0, 0.0}, xs, ys)
    case False{}:
      red(m, e, 0, (1 + (n - 1) / 5000 : U32), n, t)

# sum f
@unsafe
def sum(+m: Bool, +e: P, +n: U32, t: Two) -> R:
  sum.at(U32.is_le(n, 5000), m, e, n, t)

# MkLineFit.linefit
# -----------------

@unsafe
def fit.b(+xa: F32, +ya: F32, r: R) -> P:
  R{t, p} = r
  P{+stt, +bb} = p
  +b = (bb / stt : F32)
  P{(ya - xa * b : F32), b}

@unsafe
def fit.mean(+n: U32, r: R) -> P:
  R{t, p} = r
  P{+xsum, +ysum} = p
  +nr = U32.to_f32(n)
  +xa = (xsum / nr : F32)
  +ya = (ysum / nr : F32)
  fit.b(xa, ya, sum(True{}, P{xa, ya}, n, t))

@unsafe
def linefit(+n: U32, t: Two) -> P:
  fit.mean(n, sum(False{}, P{0.0, 0.0}, n, t))

def yes(b: Bool) -> String:
  match b:
    case True{}:
      "yes"
    case False{}:
      "no"

def report(r: P) -> String:
  P{+a, +b} = r
  "result " ++ F32.show(a) ++ " " ++ F32.show(b) ++ "\ncorrect? " ++ yes(F32.is_lt(F32.abs(a), 0.000001) && F32.is_lt(F32.abs((b - 1.0 : F32)), 0.000001))

@unsafe
def run(+n: U32) -> String:
  report(linefit(n, tab(0, n, Two{Array.new(F32, depth(n), 0.0), Array.new(F32, depth(n), 0.0)})))

@unsafe
def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(250000000n, List.length(&1, String, args)))))
