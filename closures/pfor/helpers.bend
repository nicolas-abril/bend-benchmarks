# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
#
# pfor: n = 40,000,000 hashed words (times the number of command-line words)
# tabulated by the parallel-ml ports' parfor (grain 5000) with a lambda body,
# then reduced in blocks of 5000 by their parallel reduce; each block's fold
# reads the words at i and n - 1 - i in lambdas through pair.go. Prints the sum.
# The fork-join kit is parallel-ml/wc's. Checked at 1 and 10 threads.
# helpers.bend: the same with the reads as helper defs.

import Base

# Fork-join kit
# -------------

def depth(+n: U32) -> Nat:
  1n+U32.log2((n - 1 : U32))

# k(a, b) of a pair (a, b)
def pair.go(-A: Type, -B: Type, -R: Type, p: A & B, k: A -> B -> R) -> R:
  (a, b) = p
  k(a, b)

# ForkJoin.parfor g (i, j): halves down to ranges of at most g; body(e, lo, hi)
# runs one range; small says whether (i, j) is one
@unsafe
def pfor.go(~T: Type, ~E: Data, ~split: T -> T & T, ~join: T -> T -> T, ~body: @+e:E -> @+lo:U32 -> @+hi:U32 -> T -> T, small: Bool, +e: E, +g: U32, +i: U32, +j: U32, s: T) -> T:
  match small:
    case True{}:
      body(e, i, j, s)
    case False{}:
      +mid = (i + U32.shr((j - i : U32)) : U32)
      +sl = U32.is_le((mid - i : U32), g)
      +sr = U32.is_le((j - mid : U32), g)
      pair.go(T, T, T, split(s), a => b => (
        l r = pfor.go(T, E, split, join, body, sl, e, g, i, mid, a) pfor.go(T, E, split, join, body, sr, e, g, mid, j, b)
        join(l, r)))

# SeqBasis.reduce's block tree over blocks [i, j), j > i: leaf(e, b) folds block
# b; one says whether j - i is 1
@unsafe
def pred.go(~T: Type, ~E: Data, ~R: Type, ~split: T -> T & T, ~leaf: @+e:E -> @+b:U32 -> T -> R, ~comb: R -> R -> R, one: Bool, +e: E, +i: U32, +j: U32, s: T) -> R:
  match one:
    case True{}:
      leaf(e, i, s)
    case False{}:
      +mid = (i + U32.shr((j - i : U32)) : U32)
      +ol = U32.is_eq((mid - i : U32), 1)
      +or = U32.is_eq((j - mid : U32), 1)
      pair.go(T, T, R, split(s), a => b => (
        l r = pred.go(T, E, R, split, leaf, comb, ol, e, i, mid, a) pred.go(T, E, R, split, leaf, comb, or, e, mid, j, b)
        comb(l, r)))

@unsafe
def pfor(~T: Type, ~E: Data, ~split: T -> T & T, ~join: T -> T -> T, ~body: @+e:E -> @+lo:U32 -> @+hi:U32 -> T -> T, +e: E, +g: U32, +i: U32, +j: U32, s: T) -> T:
  pfor.go(~T, ~E, ~split, ~join, ~body, U32.is_le((j - i : U32), g), e, g, i, j, s)

@unsafe
def pred(~T: Type, ~E: Data, ~R: Type, ~split: T -> T & T, ~leaf: @+e:E -> @+b:U32 -> T -> R, ~comb: R -> R -> R, +e: E, +i: U32, +j: U32, s: T) -> R:
  pred.go(~T, ~E, ~R, ~split, ~leaf, ~comb, U32.is_eq((j - i : U32), 1), e, i, j, s)

# Shared arrays
# -------------

def a.split(a: Array<U32>) -> Array<U32> & Array<U32>:
  Array.fork(U32, a)

def a.join(a: Array<U32>, b: Array<U32>) -> Array<U32>:
  Array.join(U32, a, b)

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

def gen.loop(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      gen.loop(p, (i + 1 : U32), a[i] <- hash(i))

# over [i, i + k): the words at i and at n - 1 - i, read through helper defs,
# folded into acc
@unsafe
def fold.y(+k: Nat, +n: U32, +i: U32, acc: U32, +x: U32, r: Array<U32> & U32) -> U32:
  (s, +y) = r
  fold(k, n, (i + 1 : U32), (acc + Bool.to_u32(U32.is_eq(U32.and(x, 255), U32.and(y, 255))) * 1000 + (x .^. y) % 7 : U32), s)

@unsafe
def fold.x(+k: Nat, +n: U32, +i: U32, acc: U32, r: Array<U32> & U32) -> U32:
  (s, +x) = r
  fold.y(k, n, i, acc, x, s[(n - 1 - i : U32)])

@unsafe
def fold(+k: Nat, +n: U32, +i: U32, acc: U32, s: Array<U32>) -> U32:
  match k:
    case 0n:
      acc
    case 1n+p:
      fold.x(p, n, i, acc, s[i])

def leaf(+n: U32, +b: U32, s: Array<U32>) -> U32:
  +lo = (b * 5000 : U32)
  fold(U32.to_nat((U32.min((lo + 5000 : U32), n) - lo : U32)), n, lo, 0, s)

# the array tabulated in parallel by a lambda body, then folded in blocks of
# 5000 by a parallel reduce
def run(+n: U32) -> U32:
  pred(~Array<U32>, ~U32, ~U32, ~a.split, ~leaf, ~(a => b => (a + b : U32)), n, 0, (1 + (n - 1) / 5000 : U32), pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~(+e => +lo => +hi => a => gen.loop(U32.to_nat((hi - lo : U32)), lo, a)), 0, 5000, 0, n, Array.new(U32, depth(n), 0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(U32.show(run(U32.from_nat(Nat.mul(40000000n, List.length(&1, String, args))))))
