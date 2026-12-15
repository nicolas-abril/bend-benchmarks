# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's st (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/st/st.c, MRTC's st); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified,
# and re-distributed freely" (its header, kept in tacle/reference/st/st.c).
#
# st: statistics of two arrays of 1000 floats, RUNS times: fill both with
# i + a pseudo-random integer (seed = (seed * 133 + 81) % 8095), then each
# array's sum, mean, variance and standard deviation, and the two arrays'
# linear correlation coefficient, with st.c's own square root (19 Newton
# steps, stopping to update once the residual is within 0.00001). Run k
# starts the generator at k mod 8095 (0 in run 0, as TACLeBench). The arrays
# are Array<F32>s. Prints the run count and a hash of every run's nine
# results, h = h * 31 + their IEEE bits. RUNS is 110,000 times the number of
# command-line words (1 with no arguments).

import Base

type Two is Type:
  Two{a: Array<F32>, b: Array<F32>}

# Init
# ----

# st_initialize: for (i = 0; i < 1000; i++) array[i] = i + st_randomInteger()
def init(c: Nat, +i: U32, +seed: U32, a: Array<F32>) -> Array<F32> & U32:
  match c:
    case 0n:
      (a, seed)
    case 1n+p:
      +s = ((seed * 133 + 81) % 8095 : U32)
      init(p, (i + 1 : U32), s, Array.set(F32, a, i, U32.to_f32((i + s : U32))))

def init.fin(a: Array<F32>, r: Array<F32> & U32) -> Two:
  (b, +seed) = r
  Two{a, b}

def init.b(b: Array<F32>, r: Array<F32> & U32) -> Two:
  (a, +seed) = r
  init.fin(a, init(1000n, 0, seed, b))

# Math
# ----

def fabs(+n: F32) -> F32:
  Bool.pick(F32, F32.is_ge(n, 0.0), n, F32.neg(n))

def square(+x: F32) -> F32:
  (x * x : F32)

# for (i = 1; i < 20; i++) if (!flag) { a Newton step; flag = |val - x * x| <= min_tol }
def sqrt.it(c: Nat, +val: F32, +x: F32, flag: Bool) -> F32:
  match c flag:
    case 0n _:
      x
    case 1n+p True{}:
      sqrt.it(p, val, x, True{})
    case 1n+p False{}:
      +dx = ((val - x * x) / (2.0 * x) : F32)
      +nx = (x + dx : F32)
      +diff = (val - nx * nx : F32)
      sqrt.it(p, val, nx, F32.is_le(fabs(diff), 0.00001))

# st_sqrtf
def sqrtf(+val: F32) -> F32:
  Bool.pick(F32, F32.is_eq(val, 0.0), 0.0, sqrt.it(19n, val, (val / 10.0 : F32), False{}))

# Statistics
# ----------

# sum += array[i]
@unsafe def sum(c: Nat, +i: U32, s: F32, a: Array<F32>) -> Array<F32> & F32:
  match c:
    case 0n:
      (a, s)
    case 1n+p:
      sum.at(p, i, s, Array.get(F32, a, i))

@unsafe def sum.at(p: Nat, +i: U32, s: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +x) = r
  sum(p, (i + 1 : U32), (s + x : F32), a)

# diffs += st_square(array[i] - mean)
@unsafe def diffs(c: Nat, +i: U32, +mean: F32, s: F32, a: Array<F32>) -> Array<F32> & F32:
  match c:
    case 0n:
      (a, s)
    case 1n+p:
      diffs.at(p, i, mean, s, Array.get(F32, a, i))

@unsafe def diffs.at(p: Nat, +i: U32, +mean: F32, s: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +x) = r
  diffs(p, (i + 1 : U32), mean, (s + square((x - mean : F32)) : F32), a)

# The three sums of st_calc_LinCorrCoef
type Corr is Data:
  Corr{num: F32, at: F32, bt: F32}

# numerator += (A[i] - meanA) * (B[i] - meanB); Aterm += st_square(A[i] - meanA); Bterm += st_square(B[i] - meanB)
@unsafe def corr(c: Nat, +i: U32, +ma: F32, +mb: F32, +s: Corr, a: Array<F32>, b: Array<F32>) -> Two & Corr:
  match c:
    case 0n:
      (Two{a, b}, s)
    case 1n+p:
      corr.a(p, i, ma, mb, s, b, Array.get(F32, a, i))

@unsafe def corr.a(p: Nat, +i: U32, +ma: F32, +mb: F32, +s: Corr, b: Array<F32>, r: Array<F32> & F32) -> Two & Corr:
  (a, +x) = r
  corr.b(p, i, ma, mb, s, (x - ma : F32), a, Array.get(F32, b, i))

@unsafe def corr.b(p: Nat, +i: U32, +ma: F32, +mb: F32, +s: Corr, +da: F32, a: Array<F32>, r: Array<F32> & F32) -> Two & Corr:
  Corr{+num, +at, +bt} = s
  (b, +y) = r
  +db = (y - mb : F32)
  corr(p, (i + 1 : U32), ma, mb, Corr{(num + da * db : F32), (at + square(da) : F32), (bt + square(db) : F32)}, a, b)

# The nine results
type Res is Data:
  Res{suma: F32, meana: F32, vara: F32, sda: F32, sumb: F32, meanb: F32, varb: F32, sdb: F32, coef: F32}

# st_main: sum and mean of A, variance and deviation of A, the same for B,
# then the correlation
@unsafe def stats(s: Two) -> Two & Res:
  Two{a, b} = s
  stats.ma(b, sum(1000n, 0, 0.0, a))

@unsafe def stats.ma(b: Array<F32>, r: Array<F32> & F32) -> Two & Res:
  (a, +sa) = r
  +ma = (sa / 1000.0 : F32)
  stats.va(sa, ma, b, diffs(1000n, 0, ma, 0.0, a))

@unsafe def stats.va(+sa: F32, +ma: F32, b: Array<F32>, r: Array<F32> & F32) -> Two & Res:
  (a, +da) = r
  +va = (da / 1000.0 : F32)
  stats.mb(sa, ma, va, sqrtf(va), a, sum(1000n, 0, 0.0, b))

@unsafe def stats.mb(+sa: F32, +ma: F32, +va: F32, +sda: F32, a: Array<F32>, r: Array<F32> & F32) -> Two & Res:
  (b, +sb) = r
  +mb = (sb / 1000.0 : F32)
  stats.vb(sa, ma, va, sda, sb, mb, a, diffs(1000n, 0, mb, 0.0, b))

@unsafe def stats.vb(+sa: F32, +ma: F32, +va: F32, +sda: F32, +sb: F32, +mb: F32, a: Array<F32>, r: Array<F32> & F32) -> Two & Res:
  (b, +db) = r
  +vb = (db / 1000.0 : F32)
  stats.co(sa, ma, va, sda, sb, mb, vb, sqrtf(vb), corr(1000n, 0, ma, mb, Corr{0.0, 0.0, 0.0}, a, b))

@unsafe def stats.co(+sa: F32, +ma: F32, +va: F32, +sda: F32, +sb: F32, +mb: F32, +vb: F32, +sdb: F32, r: Two & Corr) -> Two & Res:
  (t, +c) = r
  Corr{+num, +at, +bt} = c
  (t, Res{sa, ma, va, sda, sb, mb, vb, sdb, (num / (sqrtf(at) * sqrtf(bt)) : F32)})

# Runs
# ----

def mix(+h: U32, +x: F32) -> U32:
  (h * 31 + F32.bits(x) : U32)

def hash(+h: U32, +r: Res) -> U32:
  Res{+sa, +ma, +va, +sda, +sb, +mb, +vb, +sdb, +co} = r
  mix(mix(mix(mix(mix(mix(mix(mix(mix(h, sa), ma), va), sda), sb), mb), vb), sdb), co)

@unsafe def runs(n: Nat, +k: U32, +h: U32, s: Two) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      Two{a, b} = s
      runs.next(p, k, h, stats(init.b(b, init(1000n, 0, (k % 8095 : U32), a))))

@unsafe def runs.next(p: Nat, +k: U32, +h: U32, r: Two & Res) -> U32:
  (s, +res) = r
  runs(p, (k + 1 : U32), hash(h, res), s)

def run(+n: Nat) -> String:
  +h = runs(n, 0, 0, Two{Array.new(F32, 10n, 0.0), Array.new(F32, 10n, 0.0)})
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(110000n, List.length(&1, String, args))))
