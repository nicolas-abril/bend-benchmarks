# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's minver (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/minver/minver.c); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified,
# and re-distributed freely, but the SNU-RT Benchmark Suite must be
# acknowledged" (its header, kept in tacle/reference/minver/minver.c). It is
# derived from the SNU-RT Benchmark Suite for Worst Case Timing Analysis by
# Sung-Soo Lim (original source: Turbo C Programming for Engineering by Hyun
# Soo Ahn).
#
# minver: invert a 3 x 3 float matrix in place by Gauss-Jordan elimination
# with partial pivoting (minver_minver: pick the largest pivot in the column,
# swap rows, normalise, eliminate, then undo the row permutation; with the
# C's quirks kept: the determinant's sign flip reads the last |a[i][k]| seen,
# and the unscrambling swaps a[k][i] and a[k][k] once for every j < 3), then
# multiply the inverse by minver_b (never set, so zero), RUNS times. Run k
# inverts TACLeBench's matrix plus (k mod 64) / 64 in every entry (TACLeBench's
# own in run 0). The matrices are Array<F32>s, rows 3 apart, and the
# permutation an Array<U32>. Prints the run count and a hash of every run's
# inverse, product and determinant, h = h * 31 + their IEEE bits. RUNS is
# 7,000,000 times the number of command-line words (1 with no arguments).

import Base

def I32.is_lt(+a: U32, +b: U32) -> Bool:
  U32.is_lt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

def I32.is_gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

def fabs(+n: F32) -> F32:
  Bool.pick(F32, F32.is_ge(n, 0.0), n, F32.neg(n))

# for (c times) dst[at] = src[at], at = 0, 1, ..
@unsafe def copy(c: Nat, +at: U32, src: Array<F32>, dst: Array<F32>) -> Array<F32> & Array<F32>:
  match c:
    case 0n:
      (src, dst)
    case 1n+p:
      copy.at(p, at, dst, Array.get(F32, src, at))

@unsafe def copy.at(p: Nat, +at: U32, dst: Array<F32>, r: Array<F32> & F32) -> Array<F32> & Array<F32>:
  (src, +x) = r
  copy(p, (at + 1 : U32), src, Array.set(F32, dst, at, x))

# a[p] <-> a[q]
def swap.q(+p: U32, r: Array<F32> & F32) -> Array<F32>:
  (a, +y) = r
  Array.set(F32, a, p, y)

def swap.p(+p: U32, +q: U32, r: Array<F32> & F32) -> Array<F32>:
  (a, +x) = r
  swap.q(p, Array.swap(F32, a, q, x))

def swap(+p: U32, +q: U32, a: Array<F32>) -> Array<F32>:
  swap.p(p, q, Array.get(F32, a, p))

# work[p] <-> work[q], as iw = work[p]; work[p] = work[q]; work[q] = iw
def swapu.q(+p: U32, +q: U32, +iw: U32, r: Array<U32> & U32) -> Array<U32>:
  (wk, +y) = r
  wk[p] <- y
  wk[q] <- iw

def swapu.p(+p: U32, +q: U32, r: Array<U32> & U32) -> Array<U32>:
  (wk, +iw) = r
  swapu.q(p, q, iw, wk[q])

def swapu(+p: U32, +q: U32, wk: Array<U32>) -> Array<U32>:
  swapu.p(p, q, wk[p])

# The matrix being inverted and the permutation (minver_a, work)
type AW is Type:
  AW{a: Array<F32>, wk: Array<U32>}

# Elimination
# -----------

# the last |a[i][k]| seen, the largest, and its row (minver_minver's w, wmax, r)
type Srch is Data:
  Srch{w: F32, wmax: F32, r: U32}

# for (i = k; i < side; i++) { w = fabs(a[i][k]); if (w > wmax) { wmax = w; r = i; } }
@unsafe def search(c: Nat, +i: U32, +k: U32, +s: Srch, a: Array<F32>) -> Array<F32> & Srch:
  match c:
    case 0n:
      (a, s)
    case 1n+p:
      search.at(p, i, k, s, Array.get(F32, a, (i * 3 + k : U32)))

@unsafe def search.at(p: Nat, +i: U32, +k: U32, +s: Srch, r: Array<F32> & F32) -> Array<F32> & Srch:
  Srch{+w0, +wmax, +r0} = s
  (a, +v) = r
  +w = fabs(v)
  +up = F32.is_gt(w, wmax)
  search(p, (i + 1 : U32), k, Srch{w, Bool.pick(F32, up, w, wmax), Bool.pick(U32, up, i, r0)}, a)

# for (j = 0; j < side; j++) { w = a[k][j]; a[k][j] = a[r][j]; a[r][j] = w; }
def rows(c: Nat, +j: U32, +k: U32, +r: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      rows(p, (j + 1 : U32), k, r, swap((k * 3 + j : U32), (r * 3 + j : U32), a))

# for (i = 0; i < side; i++) a[k][i] /= pivot
def norm.at(+i: U32, +k: U32, +pivot: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +x) = r
  Array.set(F32, a, (k * 3 + i : U32), (x / pivot : F32))

@unsafe def norm(c: Nat, +i: U32, +k: U32, +pivot: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      norm(p, (i + 1 : U32), k, pivot, norm.at(i, k, pivot, Array.get(F32, a, (k * 3 + i : U32))))

# for (j = 0; j < side; j++) if (j != k) a[i][j] -= w * a[k][j]
@unsafe def elim.j(c: Nat, +j: U32, +i: U32, +k: U32, +w: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      elim.j.ne(p, j, i, k, w, a, U32.is_ne(j, k))

@unsafe def elim.j.ne(p: Nat, +j: U32, +i: U32, +k: U32, +w: F32, a: Array<F32>, ne: Bool) -> Array<F32>:
  match ne:
    case True{}:
      elim.j.k(p, j, i, k, w, Array.get(F32, a, (k * 3 + j : U32)))
    case False{}:
      elim.j(p, (j + 1 : U32), i, k, w, a)

@unsafe def elim.j.k(p: Nat, +j: U32, +i: U32, +k: U32, +w: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +akj) = r
  elim.j.i(p, j, i, k, w, akj, Array.get(F32, a, (i * 3 + j : U32)))

@unsafe def elim.j.i(p: Nat, +j: U32, +i: U32, +k: U32, +w: F32, +akj: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +aij) = r
  elim.j(p, (j + 1 : U32), i, k, w, Array.set(F32, a, (i * 3 + j : U32), (aij - w * akj : F32)))

# for (i = 0; i < side; i++) if (i != k) { w = a[i][k]; if (w != 0.0) { the
# j loop; a[i][k] = -w / pivot; } }
@unsafe def elim(c: Nat, +i: U32, +k: U32, +pivot: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      elim.ne(p, i, k, pivot, a, U32.is_ne(i, k))

@unsafe def elim.ne(p: Nat, +i: U32, +k: U32, +pivot: F32, a: Array<F32>, ne: Bool) -> Array<F32>:
  match ne:
    case True{}:
      elim.w(p, i, k, pivot, Array.get(F32, a, (i * 3 + k : U32)))
    case False{}:
      elim(p, (i + 1 : U32), k, pivot, a)

@unsafe def elim.w(p: Nat, +i: U32, +k: U32, +pivot: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +w) = r
  elim.nz(p, i, k, pivot, w, a, F32.is_ne(w, 0.0))

@unsafe def elim.nz(p: Nat, +i: U32, +k: U32, +pivot: F32, +w: F32, a: Array<F32>, nz: Bool) -> Array<F32>:
  match nz:
    case True{}:
      +b = elim.j(3n, 0, i, k, w, a)
      elim(p, (i + 1 : U32), k, pivot, Array.set(F32, b, (i * 3 + k : U32), (F32.neg(w) / pivot : F32)))
    case False{}:
      elim(p, (i + 1 : U32), k, pivot, a)

# Unscrambling
# ------------

# for (j = 0; j < side; j++) { w = a[k][i]; a[k][i] = a[k][k]; a[k][k] = w; }
def cols(c: Nat, +i: U32, +k: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      cols(p, i, k, swap((k * 3 + i : U32), (k * 3 + k : U32), a))

# while (1) { k = work[i]; if (k == i) break; swap work[k], work[i]; the j loop; }
@unsafe def unloop(c: Nat, +i: U32, s: AW) -> AW:
  match c:
    case 0n:
      s
    case 1n+p:
      AW{a, wk} = s
      unloop.k(p, i, a, wk[i])

@unsafe def unloop.k(p: Nat, +i: U32, a: Array<F32>, r: Array<U32> & U32) -> AW:
  (wk, +k) = r
  unloop.go(p, i, k, a, wk, U32.is_eq(k, i))

@unsafe def unloop.go(p: Nat, +i: U32, +k: U32, a: Array<F32>, wk: Array<U32>, stop: Bool) -> AW:
  match stop:
    case True{}:
      AW{a, wk}
    case False{}:
      unloop(p, i, AW{cols(3n, i, k, a), swapu(k, i, wk)})

@unsafe def unscramble(c: Nat, +i: U32, s: AW) -> AW:
  match c:
    case 0n:
      s
    case 1n+p:
      unscramble(p, (i + 1 : U32), unloop(10n, i, s))

# minver_minver
# -------------

# The inverted matrix, the permutation, the status and minver_det
type Inv is Type:
  Inv{a: Array<F32>, wk: Array<U32>, st: U32, det: F32}

def kloop.fin(+w1: F32, s: AW) -> Inv:
  AW{a, wk} = s
  Inv{a, wk, 0, w1}

# for (k = 0; k < side; k++): the pivot search, the small-pivot exit, the
# swap, normalisation and elimination; w1 is the determinant so far, r the
# pivot row (kept across columns, as in the C)
@unsafe def kloop(c: Nat, +k: U32, +eps: F32, +w1: F32, +r: U32, s: AW) -> Inv:
  match c:
    case 0n:
      AW{a, wk} = s
      kloop.fin(w1, unscramble(3n, 0, AW{a, wk}))
    case 1n+p:
      AW{a, wk} = s
      kloop.piv(p, k, eps, w1, wk, search(U32.to_nat((3 - k : U32)), k, k, Srch{0.0, 0.0, r}, a))

@unsafe def kloop.piv(p: Nat, +k: U32, +eps: F32, +w1: F32, wk: Array<U32>, r: Array<F32> & Srch) -> Inv:
  (a, s) = r
  Srch{+w, +wmax, +rr} = s
  kloop.at(p, k, eps, w1, w, rr, wk, Array.get(F32, a, (rr * 3 + k : U32)))

@unsafe def kloop.at(p: Nat, +k: U32, +eps: F32, +w1: F32, +w: F32, +rr: U32, wk: Array<U32>, r: Array<F32> & F32) -> Inv:
  (a, +pivot) = r
  kloop.go(p, k, eps, w1, w, rr, pivot, a, wk, F32.is_le(fabs(pivot), eps))

# api <= eps: minver_det = w1, return 1
@unsafe def kloop.go(p: Nat, +k: U32, +eps: F32, +w1: F32, +w: F32, +rr: U32, +pivot: F32, a: Array<F32>, wk: Array<U32>, stop: Bool) -> Inv:
  match stop:
    case True{}:
      Inv{a, wk, 1, w1}
    case False{}:
      kloop.swap(p, k, eps, (w1 * pivot : F32), w, rr, pivot, a, wk, U32.is_ne(rr, k))

# w1 *= pivot; if (r != k) { w1 = -w; swap work[k], work[r]; swap rows k and r }
@unsafe def kloop.swap(p: Nat, +k: U32, +eps: F32, +w1: F32, +w: F32, +rr: U32, +pivot: F32, a: Array<F32>, wk: Array<U32>, sw: Bool) -> Inv:
  match sw:
    case True{}:
      kloop.elim(p, k, eps, F32.neg(w), rr, pivot, rows(3n, 0, k, rr, a), swapu(k, rr, wk))
    case False{}:
      kloop.elim(p, k, eps, w1, rr, pivot, a, wk)

# normalise row k, eliminate column k, a[k][k] = 1.0 / pivot
@unsafe def kloop.elim(p: Nat, +k: U32, +eps: F32, +w1: F32, +rr: U32, +pivot: F32, a: Array<F32>, wk: Array<U32>) -> Inv:
  +b = elim(3n, 0, k, pivot, norm(3n, 0, k, pivot, a))
  kloop(p, (k + 1 : U32), eps, w1, rr, AW{Array.set(F32, b, (k * 3 + k : U32), (1.0 / pivot : F32)), wk})

# for (i = 0; i < side; i++) work[i] = i
def iota(c: Nat, +i: U32, wk: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      wk
    case 1n+p:
      iota(p, (i + 1 : U32), wk[i] <- i)

# minver_minver(side, eps): 999 on bad arguments
@unsafe def minver.go(+side: U32, +eps: F32, bad: Bool, s: AW) -> Inv:
  match bad:
    case True{}:
      AW{a, wk} = s
      Inv{a, wk, 999, 0.0}
    case False{}:
      AW{a, wk} = s
      kloop(U32.to_nat(side), 0, eps, 1.0, 0, AW{a, iota(U32.to_nat(side), 0, wk)})

@unsafe def minver(+side: U32, +eps: F32, s: AW) -> Inv:
  minver.go(side, eps, Bool.or(Bool.or(I32.is_lt(side, 2), I32.is_gt(side, 500)), F32.is_le(eps, 0.0)), s)

# minver_mmul
# -----------

# The three matrices of minver_mmul: c = a * b
type ABC is Type:
  ABC{a: Array<F32>, b: Array<F32>, c: Array<F32>}

# for (k = 0; k < row_b; k++) w += a[i][k] * b[k][j]
@unsafe def mdot(n: Nat, +ia: U32, +jb: U32, w: F32, a: Array<F32>, b: Array<F32>) -> ABC & F32:
  match n:
    case 0n:
      (ABC{a, b, Array.new(F32, 0n, 0.0)}, w)
    case 1n+p:
      mdot.a(p, ia, jb, w, b, Array.get(F32, a, ia))

@unsafe def mdot.a(p: Nat, +ia: U32, +jb: U32, w: F32, b: Array<F32>, r: Array<F32> & F32) -> ABC & F32:
  (a, +x) = r
  mdot.b(p, ia, jb, w, x, a, Array.get(F32, b, jb))

@unsafe def mdot.b(p: Nat, +ia: U32, +jb: U32, w: F32, +x: F32, a: Array<F32>, r: Array<F32> & F32) -> ABC & F32:
  (b, +y) = r
  mdot(p, (ia + 1 : U32), (jb + 3 : U32), (w + x * y : F32), a, b)

def mmul.put(+at: U32, c: Array<F32>, r: ABC & F32) -> ABC:
  (t, +w) = r
  ABC{a, b, z} = t
  ABC{a, b, Array.set(F32, c, at, w)}

# for (i = 0; i < row_c; i++) for (j = 0; j < col_c; j++) { w = 0.0; the k loop; c[i][j] = w; }
@unsafe def mmul.j(n: Nat, +i: U32, +j: U32, s: ABC) -> ABC:
  match n:
    case 0n:
      s
    case 1n+p:
      ABC{a, b, c} = s
      mmul.j(p, i, (j + 1 : U32), mmul.put((i * 3 + j : U32), c, mdot(3n, (i * 3 : U32), j, 0.0, a, b)))

@unsafe def mmul.i(n: Nat, +i: U32, s: ABC) -> ABC:
  match n:
    case 0n:
      s
    case 1n+p:
      mmul.i(p, (i + 1 : U32), mmul.j(3n, i, 0, s))

# Runs (minver_init, minver_main)
# -------------------------------

# Every matrix: a0 (minver_a's initial value), a, aa, a_i, b, c, and work
type MV is Type:
  MV{a0: Array<F32>, a: Array<F32>, aa: Array<F32>, ai: Array<F32>, b: Array<F32>, c: Array<F32>, wk: Array<U32>}

# minver_a[i][j] += x
@unsafe def addx(c: Nat, +at: U32, +x: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      addx.at(p, at, x, Array.get(F32, a, at))

@unsafe def addx.at(p: Nat, +at: U32, +x: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +v) = r
  addx(p, (at + 1 : U32), x, Array.set(F32, a, at, (v + x : F32)))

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

# minver_init: a = a0 (a fresh copy), then a += x
@unsafe def runs(n: Nat, +k: U32, +h: U32, s: MV) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      MV{a0, a, aa, ai, b, c, wk} = s
      runs.init(p, k, h, aa, ai, b, c, wk, copy(9n, 0, a0, a))

@unsafe def runs.init(p: Nat, +k: U32, +h: U32, aa: Array<F32>, ai: Array<F32>, b: Array<F32>, c: Array<F32>, wk: Array<U32>, r: Array<F32> & Array<F32>) -> U32:
  (a0, a) = r
  +x = (U32.to_f32((k .&. 63 : U32)) / 64.0 : F32)
  runs.inv(p, k, h, a0, ai, b, c, wk, copy(9n, 0, addx(9n, 0, x, a), aa))

# minver_main: aa = a; minver_minver(3, 1.0e-6); a_i = a; minver_mmul(3, 3, 3, 3)
@unsafe def runs.inv(p: Nat, +k: U32, +h: U32, a0: Array<F32>, ai: Array<F32>, b: Array<F32>, c: Array<F32>, wk: Array<U32>, r: Array<F32> & Array<F32>) -> U32:
  (a, aa) = r
  runs.ai(p, k, h, a0, aa, ai, b, c, minver(3, 0.000001, AW{a, wk}))

@unsafe def runs.ai(p: Nat, +k: U32, +h: U32, a0: Array<F32>, aa: Array<F32>, ai: Array<F32>, b: Array<F32>, c: Array<F32>, s: Inv) -> U32:
  Inv{a, wk, st, +det} = s
  runs.mmul(p, k, h, det, a0, aa, b, c, wk, copy(9n, 0, a, ai))

@unsafe def runs.mmul(p: Nat, +k: U32, +h: U32, +det: F32, a0: Array<F32>, aa: Array<F32>, b: Array<F32>, c: Array<F32>, wk: Array<U32>, r: Array<F32> & Array<F32>) -> U32:
  (a, ai) = r
  runs.hai(p, k, h, det, a0, aa, wk, ai, mmul.i(3n, 0, ABC{a, b, c}))

# hash a_i, c, det
@unsafe def runs.hai(p: Nat, +k: U32, +h: U32, +det: F32, a0: Array<F32>, aa: Array<F32>, wk: Array<U32>, ai: Array<F32>, s: ABC) -> U32:
  ABC{a, b, c} = s
  runs.hc(p, k, det, a0, a, aa, b, c, wk, hash(9n, 0, h, ai))

@unsafe def runs.hc(p: Nat, +k: U32, +det: F32, a0: Array<F32>, a: Array<F32>, aa: Array<F32>, b: Array<F32>, c: Array<F32>, wk: Array<U32>, r: Array<F32> & U32) -> U32:
  (ai, +h) = r
  runs.next(p, k, det, a0, a, aa, ai, b, wk, hash(9n, 0, h, c))

@unsafe def runs.next(p: Nat, +k: U32, +det: F32, a0: Array<F32>, a: Array<F32>, aa: Array<F32>, ai: Array<F32>, b: Array<F32>, wk: Array<U32>, r: Array<F32> & U32) -> U32:
  (c, +h) = r
  runs(p, (k + 1 : U32), (h * 31 + F32.bits(det) : U32), MV{a0, a, aa, ai, b, c, wk})

# minver_a's initial value
def a0() -> Array<F32>:
  a = Array.new(F32, 4n, 0.0)
  a = Array.set(F32, a, 0, 3.0)
  a = Array.set(F32, a, 1, F32.neg(6.0))
  a = Array.set(F32, a, 2, 7.0)
  a = Array.set(F32, a, 3, 9.0)
  a = Array.set(F32, a, 4, 0.0)
  a = Array.set(F32, a, 5, F32.neg(5.0))
  a = Array.set(F32, a, 6, 5.0)
  a = Array.set(F32, a, 7, F32.neg(8.0))
  Array.set(F32, a, 8, 6.0)

def new() -> Array<F32>:
  Array.new(F32, 4n, 0.0)

def run(+n: Nat) -> String:
  +h = runs(n, 0, 0, MV{a0(), new(), new(), new(), new(), new(), Array.new(U32, 2n, 0)})
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(7000000n, List.length(&1, String, args))))
