# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's ludcmp (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/ludcmp/ludcmp.c); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified,
# and re-distributed freely, but the SNU-RT Benchmark Suite must be
# acknowledged" (its header, kept in tacle/reference/ludcmp/ludcmp.c). It is
# derived from the SNU-RT Benchmark Suite for Worst Case Timing Analysis by
# Sung-Soo Lim (III-4. ludcmp.c, from the book C Programming for EEs by Hyun
# Soon Ahn).
#
# ludcmp: solve a 6 x 6 linear system A x = b by LU decomposition (no
# pivoting, giving up with 1 on a diagonal entry of magnitude <= eps = 1),
# forward and back substitution, in float, RUNS times. A run builds A and b
# (ludcmp_init: A[i][j] = i + j + 2, ten times that on the diagonal, b[i] the
# row's sum, then x added to every entry of both, x = (k mod 64) / 64 in run k,
# 0 in run 0 as TACLeBench) and solves (ludcmp_test). A, b, x and the
# substitution's y are Array<F32>s, A row by row with rows 6 apart. Prints the
# run count and a hash of every run's status and solution, h = h * 31 +
# value (the solution as IEEE bits). RUNS is 6,000,000 times the number of
# command-line words (1 with no arguments).

import Base

type Two is Type:
  Two{a: Array<F32>, b: Array<F32>}

# The system: A (6 x 6, rows 6 apart), b, x, y
type LU is Type:
  LU{a: Array<F32>, b: Array<F32>, x: Array<F32>, y: Array<F32>}

def I32.is_gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

def fabs(+n: F32) -> F32:
  Bool.pick(F32, F32.is_ge(n, 0.0), n, F32.neg(n))

# Init (ludcmp_init)
# ------------------

# A[i][j] = (i + 1) + (j + 1), times 10 if i == j; w += A[i][j]; if (x) A[i][j] += x
def init.j(c: Nat, +i: U32, +j: U32, +x: F32, w: F32, a: Array<F32>) -> Array<F32> & F32:
  match c:
    case 0n:
      (a, w)
    case 1n+p:
      +v0 = U32.to_f32((i + 1 + (j + 1) : U32))
      +v = Bool.pick(F32, U32.is_eq(i, j), (v0 * 10.0 : F32), v0)
      +nw = (w + v : F32)
      init.j(p, i, (j + 1 : U32), x, nw, Array.set(F32, a, (i * 6 + j : U32), Bool.pick(F32, F32.is_ne(x, 0.0), (v + x : F32), v)))

# b[i] = w; if (x) b[i] += x
def init.b(+i: U32, +x: F32, b: Array<F32>, r: Array<F32> & F32) -> Two:
  (a, +w) = r
  Two{a, Array.set(F32, b, i, Bool.pick(F32, F32.is_ne(x, 0.0), (w + x : F32), w))}

def init.i(c: Nat, +i: U32, +x: F32, s: Two) -> Two:
  match c:
    case 0n:
      s
    case 1n+p:
      Two{a, b} = s
      init.i(p, (i + 1 : U32), x, init.b(i, x, b, init.j(6n, i, 0, x, 0.0, a)))

# Decomposition
# -------------

# for (k = 0; k < c; k++) w -= a[p + k * ps] * a[q + k * qs]
@unsafe def msub(c: Nat, +p: U32, +ps: U32, +q: U32, +qs: U32, w: F32, a: Array<F32>) -> Array<F32> & F32:
  match c:
    case 0n:
      (a, w)
    case 1n+n:
      msub.p(n, p, ps, q, qs, w, Array.get(F32, a, p))

@unsafe def msub.p(n: Nat, +p: U32, +ps: U32, +q: U32, +qs: U32, w: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +u) = r
  msub.q(n, p, ps, q, qs, w, u, Array.get(F32, a, q))

@unsafe def msub.q(n: Nat, +p: U32, +ps: U32, +q: U32, +qs: U32, w: F32, +u: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +v) = r
  msub(n, (p + ps : U32), ps, (q + qs : U32), qs, (w - u * v : F32), a)

# A[j][i] = w / A[i][i]
def col.div(+at: U32, +w: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +d) = r
  Array.set(F32, a, at, (w / d : F32))

def col.put(+i: U32, +j: U32, r: Array<F32> & F32) -> Array<F32>:
  (a, +w) = r
  col.div((j * 6 + i : U32), w, Array.get(F32, a, (i * 6 + i : U32)))

def col.w(+i: U32, +j: U32, r: Array<F32> & F32) -> Array<F32>:
  (a, +w) = r
  col.put(i, j, msub(U32.to_nat(i), (j * 6 : U32), 1, i, 6, w, a))

# for (j = i + 1; j <= n; j++) { w = A[j][i]; for (k = 0; k < i; k++) w -= A[j][k] * A[k][i]; A[j][i] = w / A[i][i]; }
def col(c: Nat, +i: U32, +j: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      col(p, i, (j + 1 : U32), col.w(i, j, Array.get(F32, a, (j * 6 + i : U32))))

def row.put(+at: U32, r: Array<F32> & F32) -> Array<F32>:
  (a, +w) = r
  Array.set(F32, a, at, w)

def row.w(+i: U32, +j: U32, r: Array<F32> & F32) -> Array<F32>:
  (a, +w) = r
  +r1 = ((i + 1) * 6 : U32)
  row.put((r1 + j : U32), msub(U32.to_nat((i + 1 : U32)), r1, 1, j, 6, w, a))

# for (j = i + 1; j <= n; j++) { w = A[i + 1][j]; for (k = 0; k <= i; k++) w -= A[i + 1][k] * A[k][j]; A[i + 1][j] = w; }
def row(c: Nat, +i: U32, +j: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      row(p, i, (j + 1 : U32), row.w(i, j, Array.get(F32, a, ((i + 1) * 6 + j : U32))))

# for (i = 0; i < n; i++): give up with 1 if fabs(A[i][i]) <= eps, else the
# column and the row steps
@unsafe def dec(c: Nat, +i: U32, +n: U32, +eps: F32, a: Array<F32>) -> Array<F32> & U32:
  match c:
    case 0n:
      (a, 0)
    case 1n+p:
      dec.at(p, i, n, eps, Array.get(F32, a, (i * 6 + i : U32)))

@unsafe def dec.at(p: Nat, +i: U32, +n: U32, +eps: F32, r: Array<F32> & F32) -> Array<F32> & U32:
  (a, +d) = r
  dec.go(p, i, n, eps, a, F32.is_le(fabs(d), eps))

@unsafe def dec.go(p: Nat, +i: U32, +n: U32, +eps: F32, a: Array<F32>, stop: Bool) -> Array<F32> & U32:
  match stop:
    case True{}:
      (a, 1)
    case False{}:
      +m = U32.to_nat((n - i : U32))
      dec(p, (i + 1 : U32), n, eps, row(m, i, (i + 1 : U32), col(m, i, (i + 1 : U32), a)))

# Substitution
# ------------

# for (j = 0; j < c; j++) w -= A[p + j] * v[q + j]
@unsafe def vsub(c: Nat, +p: U32, +q: U32, w: F32, a: Array<F32>, v: Array<F32>) -> Two & F32:
  match c:
    case 0n:
      (Two{a, v}, w)
    case 1n+n:
      vsub.a(n, p, q, w, v, Array.get(F32, a, p))

@unsafe def vsub.a(n: Nat, +p: U32, +q: U32, w: F32, v: Array<F32>, r: Array<F32> & F32) -> Two & F32:
  (a, +u) = r
  vsub.v(n, p, q, w, u, a, Array.get(F32, v, q))

@unsafe def vsub.v(n: Nat, +p: U32, +q: U32, w: F32, +u: F32, a: Array<F32>, r: Array<F32> & F32) -> Two & F32:
  (v, +z) = r
  vsub(n, (p + 1 : U32), (q + 1 : U32), (w - u * z : F32), a, v)

# y[i] = w
def fwd.put(+i: U32, b: Array<F32>, x: Array<F32>, s: Two & F32) -> LU:
  (t, +w) = s
  Two{a, y} = t
  LU{a, b, x, Array.set(F32, y, i, w)}

def fwd.w(+i: U32, a: Array<F32>, x: Array<F32>, y: Array<F32>, r: Array<F32> & F32) -> LU:
  (b, +w) = r
  fwd.put(i, b, x, vsub(U32.to_nat(i), (i * 6 : U32), 0, w, a, y))

# for (i = 1; i <= n; i++) { w = b[i]; for (j = 0; j < i; j++) w -= A[i][j] * y[j]; y[i] = w; }
def fwd(c: Nat, +i: U32, s: LU) -> LU:
  match c:
    case 0n:
      s
    case 1n+p:
      LU{a, b, x, y} = s
      fwd(p, (i + 1 : U32), fwd.w(i, a, x, y, Array.get(F32, b, i)))

# x[i] = w / A[i][i]
def back.div(+i: U32, +w: F32, b: Array<F32>, y: Array<F32>, x: Array<F32>, r: Array<F32> & F32) -> LU:
  (a, +d) = r
  LU{a, b, Array.set(F32, x, i, (w / d : F32)), y}

def back.put(+i: U32, b: Array<F32>, y: Array<F32>, s: Two & F32) -> LU:
  (t, +w) = s
  Two{a, x} = t
  back.div(i, w, b, y, x, Array.get(F32, a, (i * 6 + i : U32)))

def back.w(+i: U32, +n: U32, a: Array<F32>, b: Array<F32>, x: Array<F32>, r: Array<F32> & F32) -> LU:
  (y, +w) = r
  back.put(i, b, y, vsub(U32.to_nat((n - i : U32)), (i * 6 + i + 1 : U32), (i + 1 : U32), w, a, x))

# for (i = n - 1; i >= 0; i--) { w = y[i]; for (j = i + 1; j <= n; j++) w -= A[i][j] * x[j]; x[i] = w / A[i][i]; }
def back(+c: Nat, +n: U32, s: LU) -> LU:
  match c:
    case 0n:
      s
    case 1n+p:
      LU{a, b, x, y} = s
      back(p, n, back.w(U32.from_nat(p), n, a, b, x, Array.get(F32, y, U32.from_nat(p))))

# x[n] = y[n] / A[n][n]
def last.div(+n: U32, +w: F32, b: Array<F32>, x: Array<F32>, y: Array<F32>, r: Array<F32> & F32) -> LU:
  (a, +d) = r
  LU{a, b, Array.set(F32, x, n, (w / d : F32)), y}

def last(+n: U32, a: Array<F32>, b: Array<F32>, x: Array<F32>, r: Array<F32> & F32) -> LU:
  (y, +w) = r
  last.div(n, w, b, x, y, Array.get(F32, a, (n * 6 + n : U32)))

# y[0] = b[0]
def first(+n: U32, a: Array<F32>, x: Array<F32>, y: Array<F32>, r: Array<F32> & F32) -> LU:
  (b, +w) = r
  fwd(U32.to_nat(n), 1, LU{a, b, x, Array.set(F32, y, 0, w)})

def subst.last(+n: U32, s: LU) -> LU:
  LU{a, b, x, y} = s
  back(U32.to_nat(n), n, last(n, a, b, x, Array.get(F32, y, n)))

def subst(+n: U32, b: Array<F32>, x: Array<F32>, y: Array<F32>, a: Array<F32>) -> LU & U32:
  (subst.last(n, first(n, a, x, y, Array.get(F32, b, 0))), 0)

def test.go(+n: U32, b: Array<F32>, x: Array<F32>, y: Array<F32>, a: Array<F32>, +st: U32, ok: Bool) -> LU & U32:
  match ok:
    case True{}:
      subst(n, b, x, y, a)
    case False{}:
      (LU{a, b, x, y}, st)

def test.dec(+n: U32, b: Array<F32>, x: Array<F32>, y: Array<F32>, r: Array<F32> & U32) -> LU & U32:
  (a, +st) = r
  test.go(n, b, x, y, a, st, U32.is_eq(st, 0))

# ludcmp_test(n, eps): 999 on bad arguments, 1 on a small pivot, else 0
@unsafe def test.args(+n: U32, +eps: F32, bad: Bool, s: LU) -> LU & U32:
  match bad:
    case True{}:
      (s, 999)
    case False{}:
      LU{a, b, x, y} = s
      test.dec(n, b, x, y, dec(U32.to_nat(n), 0, n, eps, a))

@unsafe def test(+n: U32, +eps: F32, s: LU) -> LU & U32:
  test.args(n, eps, Bool.or(I32.is_gt(n, 99), F32.is_le(eps, 0.0)), s)

# Runs
# ----

# h = h * 31 + bits over c values from a[at]
@unsafe def hash(c: Nat, +at: U32, +h: U32, a: Array<F32>) -> Array<F32> & U32:
  match c:
    case 0n:
      (a, h)
    case 1n+p:
      hash.at(p, at, h, Array.get(F32, a, at))

@unsafe def hash.at(p: Nat, +at: U32, +h: U32, r: Array<F32> & F32) -> Array<F32> & U32:
  (a, +x) = r
  hash(p, (at + 1 : U32), (h * 31 + F32.bits(x) : U32), a)

@unsafe def runs(n: Nat, +k: U32, +h: U32, s: LU) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      LU{a, b, x, y} = s
      runs.test(p, k, h, x, y, init.i(6n, 0, (U32.to_f32((k .&. 63 : U32)) / 64.0 : F32), Two{a, b}))

@unsafe def runs.test(p: Nat, +k: U32, +h: U32, x: Array<F32>, y: Array<F32>, s: Two) -> U32:
  Two{a, b} = s
  runs.hash(p, k, h, test(5, 1.0, LU{a, b, x, y}))

@unsafe def runs.hash(p: Nat, +k: U32, +h: U32, r: LU & U32) -> U32:
  (s, +st) = r
  LU{a, b, x, y} = s
  runs.next(p, k, a, b, y, hash(6n, 0, (h * 31 + st : U32), x))

@unsafe def runs.next(p: Nat, +k: U32, a: Array<F32>, b: Array<F32>, y: Array<F32>, r: Array<F32> & U32) -> U32:
  (x, +h) = r
  runs(p, (k + 1 : U32), h, LU{a, b, x, y})

def run(+n: Nat) -> String:
  +h = runs(n, 0, 0, LU{Array.new(F32, 6n, 0.0), Array.new(F32, 3n, 0.0), Array.new(F32, 3n, 0.0), Array.new(F32, 3n, 0.0)})
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(6000000n, List.length(&1, String, args))))
