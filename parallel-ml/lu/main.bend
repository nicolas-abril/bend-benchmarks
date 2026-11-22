# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/lu/main.sml,
# DenseMatColMajor.sml, Lu_kji.sml (the default -impl kji) and Mult.sml, with
# MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/Util.sml (hash32);
# deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# lu: the in-place LU decomposition (no pivoting) of an n x n column-major
# matrix, n = 1024 times the number of command-line words, element (row, col)
# being (hash(n * col + row) mod 1000000) / 1000000.0. The matrix is made and
# copied with DenseMatColMajor.make (a parallel loop over the columns, each a
# loop over the rows); Lu_kji.lu_inplace runs, for k = 0 .. n - 1 in order,
# a parallel loop dividing column k below the diagonal by the pivot and then a
# parallel loop over the columns j > k subtracting the Schur complement from
# rows k + 1 .. n - 1. Then, as main.sml does, L and U are made from the
# result, multiplied back (Mult.mult: a parallel make whose cells are
# reducem + 0.0 over k) and the largest input - L U is found with nested
# reducem max. Prints "max delta" and that number.
#
# MaPLe's ForkJoin.parform and reducem leave the grain to MPL's automatic
# parallelism management; here every parallel loop over columns halves down to
# ranges of about 2048 element operations (at least one column), the scaling
# loop down to ranges of 2048 rows, and the loops inside a column (at most
# 2048 elements at the sizes run here) are sequential. The matrices are one
# array each, shared through Base's @unsafe Array.fork/join, every lane writing
# only its own columns.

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

def f.split(a: Array<F32>) -> Array<F32> & Array<F32>:
  Array.fork(F32, a)

def f.join(a: Array<F32>, b: Array<F32>) -> Array<F32>:
  Array.join(F32, a, b)

# two arrays: a read, b written
type P2 is Type:
  P2{a: Array<F32>, b: Array<F32>}

def p2.mk(x: Array<F32> & Array<F32>, y: Array<F32> & Array<F32>) -> P2 & P2:
  (x0, x1) = x
  (y0, y1) = y
  (P2{x0, y0}, P2{x1, y1})

def p2.split(s: P2) -> P2 & P2:
  P2{a, b} = s
  p2.mk(Array.fork(F32, a), Array.fork(F32, b))

def p2.join(l: P2, r: P2) -> P2:
  P2{a0, b0} = l
  P2{a1, b1} = r
  P2{Array.join(F32, a0, a1), Array.join(F32, b0, b1)}

# three arrays: l and u read, t written
type P3 is Type:
  P3{l: Array<F32>, u: Array<F32>, t: Array<F32>}

def p3.mk(x: Array<F32> & Array<F32>, y: Array<F32> & Array<F32>, z: Array<F32> & Array<F32>) -> P3 & P3:
  (x0, x1) = x
  (y0, y1) = y
  (z0, z1) = z
  (P3{x0, y0, z0}, P3{x1, y1, z1})

def p3.split(s: P3) -> P3 & P3:
  P3{l, u, t} = s
  p3.mk(Array.fork(F32, l), Array.fork(F32, u), Array.fork(F32, t))

def p3.join(l: P3, r: P3) -> P3:
  P3{l0, u0, t0} = l
  P3{l1, u1, t1} = r
  P3{Array.join(F32, l0, l1), Array.join(F32, u0, u1), Array.join(F32, t0, t1)}

# the grain, in columns, of a parallel loop whose columns cost w each
def grain(+w: U32) -> U32:
  U32.max((2048 / U32.max(w, 1) : U32), 1)

# The input: M.make (fn {row, col} => (hash (n * col + row) mod 1000000) / 1000000.0)
# -----------------------------------------------------------------------------------

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

# cells [i, i + k) of the column-major data (cell n * col + row)
def gen.loop(+k: Nat, +i: U32, a: Array<F32>) -> Array<F32>:
  match k:
    case 0n:
      a
    case 1n+p:
      gen.loop(p, (i + 1 : U32), Array.set(F32, a, i, (U32.to_f32((hash(i) % 1000000 : U32)) / 1000000.0 : F32)))

# columns [lo, hi)
def gen.body(+n: U32, +lo: U32, +hi: U32, a: Array<F32>) -> Array<F32>:
  gen.loop(U32.to_nat(((hi - lo) * n : U32)), (lo * n : U32), a)

# M.copy: M.make (M.get input)
# ----------------------------

@unsafe
def cp.put(+k: Nat, +i: U32, b: Array<F32>, q: Array<F32> & F32) -> P2:
  (a, +x) = q
  cp.loop(k, (i + 1 : U32), a, Array.set(F32, b, i, x))

@unsafe
def cp.loop(+k: Nat, +i: U32, a: Array<F32>, b: Array<F32>) -> P2:
  match k:
    case 0n:
      P2{a, b}
    case 1n+p:
      cp.put(p, i, b, Array.get(F32, a, i))

def cp.body(+n: U32, +lo: U32, +hi: U32, s: P2) -> P2:
  P2{a, b} = s
  cp.loop(U32.to_nat(((hi - lo) * n : U32)), (lo * n : U32), a, b)

# Lu_kji.lu_inplace
# -----------------

# step k: the size n, k and the pivot
type Env is Data:
  Env{n: U32, k: U32, p: F32}

# rows [i, i + c) of column k (from cell x) divided by the pivot
@unsafe
def sc.put(+c: Nat, +x: U32, +p: F32, q: Array<F32> & F32) -> Array<F32>:
  (a, +v) = q
  sc.loop(c, (x + 1 : U32), p, Array.set(F32, a, x, (v / p : F32)))

@unsafe
def sc.loop(+c: Nat, +x: U32, +p: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      sc.put(r, x, p, Array.get(F32, a, x))

def sc.body(+e: Env, +lo: U32, +hi: U32, a: Array<F32>) -> Array<F32>:
  match e:
    case Env{+n, +k, +p}:
      sc.loop(U32.to_nat((hi - lo : U32)), (k * n + lo : U32), p, a)

# here - left * above down column j (cell x) beside column k (cell y), c rows
@unsafe
def sh.here(+c: Nat, +x: U32, +y: U32, +ab: F32, +l: F32, q: Array<F32> & F32) -> Array<F32>:
  (a, +h) = q
  sh.loop(c, (x + 1 : U32), (y + 1 : U32), ab, Array.set(F32, a, x, (h - l * ab : F32)))

@unsafe
def sh.left(+c: Nat, +x: U32, +y: U32, +ab: F32, q: Array<F32> & F32) -> Array<F32>:
  (a, +l) = q
  sh.here(c, x, y, ab, l, Array.get(F32, a, x))

@unsafe
def sh.loop(+c: Nat, +x: U32, +y: U32, +ab: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      sh.left(r, x, y, ab, Array.get(F32, a, y))

# columns [j, j + c): above = M[k, j], then the rows k + 1 .. n - 1
@unsafe
def sh.col(+c: Nat, +n: U32, +k: U32, +j: U32, q: Array<F32> & F32) -> Array<F32>:
  (a, +ab) = q
  sh.cols(c, n, k, (j + 1 : U32), sh.loop(U32.to_nat((n - k - 1 : U32)), (j * n + k + 1 : U32), (k * n + k + 1 : U32), ab, a))

@unsafe
def sh.cols(+c: Nat, +n: U32, +k: U32, +j: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      sh.col(r, n, k, j, Array.get(F32, a, (j * n + k : U32)))

def sh.body(+e: Env, +lo: U32, +hi: U32, a: Array<F32>) -> Array<F32>:
  match e:
    case Env{+n, +k, +p}:
      sh.cols(U32.to_nat((hi - lo : U32)), n, k, lo, a)

# step k with the pivot read: scale column k, then the Schur complement
@unsafe
def lu.step(+c: Nat, +n: U32, +k: U32, q: Array<F32> & F32) -> Array<F32>:
  (a, +p) = q
  +e = {Env{n, k, p} : Env}
  lu.loop(c, n, (k + 1 : U32), pfor(~Array<F32>, ~Env, ~f.split, ~f.join, ~sh.body, e, grain((n - k - 1 : U32)), (k + 1 : U32), n, pfor(~Array<F32>, ~Env, ~f.split, ~f.join, ~sc.body, e, 2048, (k + 1 : U32), n, a)))

# Util.for (k, n), c steps left
@unsafe
def lu.loop(+c: Nat, +n: U32, +k: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      lu.step(r, n, k, Array.get(F32, a, (k * n + k : U32)))

# L and U: M.make from the result (a)
# -----------------------------------

def pick(b: Bool, +x: F32, +y: F32) -> F32:
  match b:
    case True{}:
      x
    case False{}:
      y

# l: 1.0 on the diagonal, 0.0 above, the result below; u: 0.0 below, the result on and above
def lu.cell(+isl: Bool, +n: U32, +i: U32, +v: F32) -> F32:
  match isl:
    case True{}:
      pick(U32.is_eq((i % n : U32), (i / n : U32)), 1.0, pick(((i / n : U32) > (i % n : U32) : U32), 0.0, v))
    case False{}:
      pick(((i / n : U32) < (i % n : U32) : U32), 0.0, v)

@unsafe
def lu.put(+isl: Bool, +k: Nat, +n: U32, +i: U32, b: Array<F32>, q: Array<F32> & F32) -> P2:
  (a, +x) = q
  lu.mk(isl, k, n, (i + 1 : U32), a, Array.set(F32, b, i, lu.cell(isl, n, i, x)))

@unsafe
def lu.mk(+isl: Bool, +k: Nat, +n: U32, +i: U32, a: Array<F32>, b: Array<F32>) -> P2:
  match k:
    case 0n:
      P2{a, b}
    case 1n+p:
      lu.put(isl, p, n, i, b, Array.get(F32, a, i))

def l.body(+n: U32, +lo: U32, +hi: U32, s: P2) -> P2:
  P2{a, b} = s
  lu.mk(True{}, U32.to_nat(((hi - lo) * n : U32)), n, (lo * n : U32), a, b)

def u.body(+n: U32, +lo: U32, +hi: U32, s: P2) -> P2:
  P2{a, b} = s
  lu.mk(False{}, U32.to_nat(((hi - lo) * n : U32)), n, (lo * n : U32), a, b)

# Mult.mult (l, u): cell (row, col) = reducem + 0.0 (0, n) (fn k => l[row, k] * u[k, col])
# ---------------------------------------------------------------------------------------

type Dot is Type:
  Dot{l: Array<F32>, u: Array<F32>, acc: F32}

@unsafe
def dot.b(+c: Nat, +n: U32, +x: U32, +y: U32, +acc: F32, +p: F32, l: Array<F32>, q: Array<F32> & F32) -> Dot:
  (u, +v) = q
  dot(c, n, (x + n : U32), (y + 1 : U32), (acc + p * v : F32), l, u)

@unsafe
def dot.a(+c: Nat, +n: U32, +x: U32, +y: U32, +acc: F32, u: Array<F32>, q: Array<F32> & F32) -> Dot:
  (l, +p) = q
  dot.b(c, n, x, y, acc, p, l, Array.get(F32, u, y))

# the fold, c terms left, x the cell of l (row, k), y the cell of u (k, col)
@unsafe
def dot(+c: Nat, +n: U32, +x: U32, +y: U32, +acc: F32, l: Array<F32>, u: Array<F32>) -> Dot:
  match c:
    case 0n:
      Dot{l, u, acc}
    case 1n+r:
      dot.a(r, n, x, y, acc, u, Array.get(F32, l, x))

@unsafe
def mul.put(+k: Nat, +n: U32, +i: U32, t: Array<F32>, d: Dot) -> P3:
  Dot{l, u, +v} = d
  mul.loop(k, n, (i + 1 : U32), l, u, Array.set(F32, t, i, v))

# cells [i, i + k)
@unsafe
def mul.loop(+k: Nat, +n: U32, +i: U32, l: Array<F32>, u: Array<F32>, t: Array<F32>) -> P3:
  match k:
    case 0n:
      P3{l, u, t}
    case 1n+p:
      mul.put(p, n, i, t, dot(U32.to_nat(n), n, (i % n : U32), (i / n * n : U32), 0.0, l, u))

def mul.body(+n: U32, +lo: U32, +hi: U32, s: P3) -> P3:
  P3{l, u, t} = s
  mul.loop(U32.to_nat(((hi - lo) * n : U32)), n, (lo * n : U32), l, u, t)

# max_delta: reducem max over the columns of reducem max over the rows of input - together
# ----------------------------------------------------------------------------------------

@unsafe
def md.b(+k: Nat, +i: U32, +m: F32, +x: F32, a: Array<F32>, q: Array<F32> & F32) -> F32:
  (b, +y) = q
  md.loop(k, (i + 1 : U32), F32.max(m, (x - y : F32)), a, b)

@unsafe
def md.a(+k: Nat, +i: U32, +m: F32, b: Array<F32>, q: Array<F32> & F32) -> F32:
  (a, +x) = q
  md.b(k, i, m, x, a, Array.get(F32, b, i))

@unsafe
def md.loop(+k: Nat, +i: U32, +m: F32, a: Array<F32>, b: Array<F32>) -> F32:
  match k:
    case 0n:
      m
    case 1n+p:
      md.a(p, i, m, b, Array.get(F32, a, i))

def neg_inf() -> F32:
  (0.0 - 1.0 / 0.0 : F32)

# block b: columns [b g, min((b + 1) g, n))
def md.leaf(+e: Env, +b: U32, s: P2) -> F32:
  match e:
    case Env{+n, +g, +z}:
      P2{a, t} = s
      +lo = (b * g : U32)
      md.loop(U32.to_nat(((U32.min((lo + g : U32), n) - lo) * n : U32)), (lo * n : U32), neg_inf(), a, t)

# Main
# ----

def report(d: F32) -> String:
  "max delta " ++ F32.show(d)

def check.t(+n: U32, +g: U32, input: Array<F32>, s: P3) -> String:
  P3{l, u, t} = s
  report(pred(~P2, ~Env, ~F32, ~p2.split, ~md.leaf, ~F32.max, Env{n, g, 0.0}, 0, (1 + (n - 1) / g : U32), P2{input, t}))

def check.u(+n: U32, +g: U32, input: Array<F32>, l: Array<F32>, s: P2) -> String:
  P2{r, u} = s
  check.t(n, g, input, pfor(~P3, ~U32, ~p3.split, ~p3.join, ~mul.body, n, 1, 0, n, P3{l, u, Array.new(F32, depth((n * n : U32)), 0.0)}))

def check.l(+n: U32, +g: U32, input: Array<F32>, s: P2) -> String:
  P2{r, l} = s
  check.u(n, g, input, l, pfor(~P2, ~U32, ~p2.split, ~p2.join, ~u.body, n, g, 0, n, P2{r, Array.new(F32, depth((n * n : U32)), 0.0)}))

def lu.run(+n: U32, +g: U32, s: P2) -> String:
  P2{input, r} = s
  check.l(n, g, input, pfor(~P2, ~U32, ~p2.split, ~p2.join, ~l.body, n, g, 0, n, P2{lu.loop(U32.to_nat(n), n, 0, r), Array.new(F32, depth((n * n : U32)), 0.0)}))

def run(+n: U32) -> String:
  +g = grain(n)
  input = pfor(~Array<F32>, ~U32, ~f.split, ~f.join, ~gen.body, n, g, 0, n, Array.new(F32, depth((n * n : U32)), 0.0))
  lu.run(n, g, pfor(~P2, ~U32, ~p2.split, ~p2.join, ~cp.body, n, g, 0, n, P2{input, Array.new(F32, depth((n * n : U32)), 0.0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(1024n, List.length(&1, String, args)))))
