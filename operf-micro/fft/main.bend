# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's fft benchmark (OCamlPro/operf-micro @
# 037f56c493, share/operf-micro/benchmarks/fft/fft.ml: fft and test);
# deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/this-repo-MIT); the program it ports is INRIA's,
# under the Q Public License 1.0 (LICENSES/ocaml-QPL-1.0).
#
# fft: the OCaml test suite's FFT test (a split-radix FFT on two arrays,
# real and imaginary parts, 1-based: radix-4 stages with their twiddle
# factors computed by cos and sin, a last radix-2 stage, then a bit-reversal
# counter). test(np) fills the arrays with the input whose transform is
# 0, 1, .., np - 1 (real) and 0 (imaginary), transforms it, and measures the
# largest error of each part. RUNS tests at np = 2^20 (operf-micro: 2^4 ..
# 2^22), RUNS being 3 times the number of command-line words. Prints np, the
# runs, the last test's errors with their indices and the sum of all errors.
# F32 throughout (OCaml: float, a double); the expected output is the
# reference with every operation rounded to F32
# (operf-micro/reference/fft/fft_f32.ml).

import Base

def PI() -> F32:
  3.14159265358979323846

def TPI() -> F32:
  (2.0 * PI() : F32)

# the two arrays: real and imaginary parts
type P is Type:
  P{x: Array<F32>, y: Array<F32>}

type Q4 is Data:
  Q4{a: F32, b: F32, c: F32, d: F32}

# a[i], a[j], a[k], a[l]
def get4.d(+u: F32, +v: F32, +w: F32, r: Array<F32> & F32) -> Array<F32> & Q4:
  (a, +x) = r
  (a, Q4{u, v, w, x})

def get4.c(+l: U32, +u: F32, +v: F32, r: Array<F32> & F32) -> Array<F32> & Q4:
  (a, +x) = r
  get4.d(u, v, x, Array.get(F32, a, l))

def get4.b(+k: U32, +l: U32, +u: F32, r: Array<F32> & F32) -> Array<F32> & Q4:
  (a, +x) = r
  get4.c(l, u, x, Array.get(F32, a, k))

def get4.a(+j: U32, +k: U32, +l: U32, r: Array<F32> & F32) -> Array<F32> & Q4:
  (a, +x) = r
  get4.b(k, l, x, Array.get(F32, a, j))

def get4(+i: U32, +j: U32, +k: U32, +l: U32, a: Array<F32>) -> Array<F32> & Q4:
  get4.a(j, k, l, Array.get(F32, a, i))

def set4(+i: U32, +j: U32, +k: U32, +l: U32, q: Q4, a: Array<F32>) -> Array<F32>:
  Q4{+u, +v, +w, +x} = q
  Array.set(F32, Array.set(F32, Array.set(F32, Array.set(F32, a, i, u), j, v), k, w), l, x)

# The radix-4 butterfly at i0 (i1 = i0 + n4, i2 = i1 + n4, i3 = i2 + n4):
# px = (x0, x1, x2, x3) at (i0, i1, i2, i3), py likewise
def bf.y(+i0: U32, +i1: U32, +i2: U32, +i3: U32, +cc1: F32, +ss1: F32, +cc3: F32,
         +ss3: F32, px: Array<F32>, +qx: Q4, r: Array<F32> & Q4) -> P:
  Q4{+x0, +x1, +x2, +x3} = qx
  (py, +qy) = r
  Q4{+y0, +y1, +y2, +y3} = qy
  +r1 = (x0 - x2 : F32)
  +r2 = (x1 - x3 : F32)
  +s1 = (y0 - y2 : F32)
  +s2 = (y1 - y3 : F32)
  +s3 = (r1 - s2 : F32)
  +r1b = (r1 + s2 : F32)
  +s2b = (r2 - s1 : F32)
  +r2b = (r2 + s1 : F32)
  P{set4(i0, i1, i2, i3, Q4{(x0 + x2 : F32), (x1 + x3 : F32),
      (r1b * cc1 - s2b * ss1 : F32), (s3 * cc3 + r2b * ss3 : F32)}, px),
    set4(i0, i1, i2, i3, Q4{(y0 + y2 : F32), (y1 + y3 : F32),
      (F32.neg(s2b) * cc1 - r1b * ss1 : F32), (r2b * cc3 - s3 * ss3 : F32)}, py)}

def bf.x(+i0: U32, +i1: U32, +i2: U32, +i3: U32, +cc1: F32, +ss1: F32, +cc3: F32,
         +ss3: F32, py: Array<F32>, r: Array<F32> & Q4) -> P:
  (px, +qx) = r
  bf.y(i0, i1, i2, i3, cc1, ss1, cc3, ss3, px, qx, get4(i0, i1, i2, i3, py))

def bf(+i0: U32, +n4: U32, +cc1: F32, +ss1: F32, +cc3: F32, +ss3: F32, p: P) -> P:
  P{px, py} = p
  +i1 = (i0 + n4 : U32)
  +i2 = (i1 + n4 : U32)
  +i3 = (i2 + n4 : U32)
  bf.x(i0, i1, i2, i3, cc1, ss1, cc3, ss3, py, get4(i0, i1, i2, i3, px))

# while i0 < n: the butterfly at i0; i0 += id
def inner(c: Nat, lt: Bool, +i0: U32, +id: U32, +n: U32, +n4: U32, +cc1: F32,
          +ss1: F32, +cc3: F32, +ss3: F32, p: P) -> P:
  match c lt:
    case 0n _:
      p
    case 1n+r False{}:
      p
    case 1n+r True{}:
      +i = (i0 + id : U32)
      inner(r, (i < n : U32), i, id, n, n4, cc1, ss1, cc3, ss3,
        bf(i0, n4, cc1, ss1, cc3, ss3, p))

# while is < n: the butterflies from is; is = 2 id - n2 + j; id = 4 id
def rows(c: Nat, lt: Bool, +s0: U32, +id: U32, +j: U32, +n2: U32, +n: U32, +n4: U32,
         +cc1: F32, +ss1: F32, +cc3: F32, +ss3: F32, p: P) -> P:
  match c lt:
    case 0n _:
      p
    case 1n+r False{}:
      p
    case 1n+r True{}:
      +s2x = (2 * id - n2 + j : U32)
      rows(r, (s2x < n : U32), s2x, (4 * id : U32), j, n2, n, n4, cc1, ss1, cc3, ss3,
        inner(U32.to_nat(n), True{}, s0, id, n, n4, cc1, ss1, cc3, ss3, p))

# for j = 1 to n4: the twiddle factors of j, then its butterflies
def cols(c: Nat, +j: U32, +e: F32, +n2: U32, +n: U32, +n4: U32, p: P) -> P:
  match c:
    case 0n:
      p
    case 1n+r:
      +a = (e * U32.to_f32((j - 1 : U32)) : F32)
      +a3 = (3.0 * a : F32)
      cols(r, (j + 1 : U32), e, n2, n, n4,
        rows(32n, (j < n : U32), j, (2 * n2 : U32), j, n2, n, n4,
          F32.cos(a), F32.sin(a), F32.cos(a3), F32.sin(a3), p))

# for k = 1 to m - 1: n2 = n2 / 2; n4 = n2 / 4; e = tpi / n2
def stages(c: Nat, +n2: U32, +n: U32, p: P) -> P:
  match c:
    case 0n:
      p
    case 1n+r:
      +h = U32.shr(n2)
      +n4 = U32.shr(U32.shr(h))
      stages(r, h, n, cols(U32.to_nat(n4), 1, (TPI() / U32.to_f32(h) : F32), h, n, n4, p))

# the length-2 butterfly at i0 and i0 + 1, on one array
def two.b(+i0: U32, +u: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +v) = r
  Array.set(F32, Array.set(F32, a, i0, (u + v : F32)), (i0 + 1 : U32), (u - v : F32))

def two.a(+i0: U32, r: Array<F32> & F32) -> Array<F32>:
  (a, +u) = r
  two.b(i0, u, Array.get(F32, a, (i0 + 1 : U32)))

def two(+i0: U32, a: Array<F32>) -> Array<F32>:
  two.a(i0, Array.get(F32, a, i0))

# while i0 <= n: the length-2 butterfly at i0; i0 += id
def last.inner(c: Nat, le: Bool, +i0: U32, +id: U32, +n: U32, p: P) -> P:
  match c le:
    case 0n _:
      p
    case 1n+r False{}:
      p
    case 1n+r True{}:
      P{px, py} = p
      +i = (i0 + id : U32)
      last.inner(r, (i <= n : U32), i, id, n, P{two(i0, px), two(i0, py)})

# is = 1, id = 4; while is < n: ...; is = 2 id - 1; id = 4 id
def last(c: Nat, lt: Bool, +s0: U32, +id: U32, +n: U32, p: P) -> P:
  match c lt:
    case 0n _:
      p
    case 1n+r False{}:
      p
    case 1n+r True{}:
      +s2x = (2 * id - 1 : U32)
      last(r, (s2x < n : U32), s2x, (4 * id : U32), n,
        last.inner(U32.to_nat(n), (s0 <= n : U32), s0, id, n, p))

# exchange a[i] and a[j]
def xch.b(+i: U32, +j: U32, +u: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +v) = r
  Array.set(F32, Array.set(F32, a, i, u), j, v)

def xch.a(+i: U32, +j: U32, r: Array<F32> & F32) -> Array<F32>:
  (a, +u) = r
  xch.b(i, j, u, Array.get(F32, a, i))

def xch(+i: U32, +j: U32, a: Array<F32>) -> Array<F32>:
  xch.a(i, j, Array.get(F32, a, j))

def rev.swap(+i: U32, +j: U32, lt: Bool, p: P) -> P:
  match lt:
    case False{}:
      p
    case True{}:
      P{px, py} = p
      P{xch(i, j, px), xch(i, j, py)}

# while k < j: j -= k; k /= 2; then j + k
def rev.next(c: Nat, lt: Bool, +k: U32, +j: U32) -> U32:
  match c lt:
    case 0n _:
      (j + k : U32)
    case 1n+r False{}:
      (j + k : U32)
    case 1n+r True{}:
      +j2 = (j - k : U32)
      +k2 = U32.shr(k)
      rev.next(r, (k2 < j2 : U32), k2, j2)

# for i = 1 to n - 1: the bit-reverse counter j
def rev(c: Nat, +i: U32, +j: U32, +n: U32, p: P) -> P:
  match c:
    case 0n:
      p
    case 1n+r:
      +h = U32.shr(n)
      rev(r, (i + 1 : U32), rev.next(32n, (h < j : U32), h, j), n,
        rev.swap(i, j, (i < j : U32), p))

# fft px py n, n = 2^m
def fft(+n: U32, +m: Nat, p: P) -> P:
  rev(U32.to_nat((n - 1 : U32)), 1, 1, n,
    last(32n, (1 < n : U32), 1, 4, n, stages(Nat.sub(m, 1n), (2 * n : U32), n, p)))

# test: the input
def init(c: Nat, +i: U32, +np: U32, +t: F32, p: P) -> P:
  match c:
    case 0n:
      p
    case 1n+r:
      P{px, py} = p
      +j = (np - i : U32)
      +z = (t * U32.to_f32(i) : F32)
      +y = (F32.neg(0.5) * (F32.cos(z) / F32.sin(z)) : F32)
      init(r, (i + 1 : U32), np, t,
        P{Array.set(F32, Array.set(F32, px, (i + 1 : U32), F32.neg(0.5)), (j + 1 : U32), F32.neg(0.5)),
          Array.set(F32, Array.set(F32, py, (i + 1 : U32), y), (j + 1 : U32), F32.neg(y))})

# the largest errors: zr = |pxr(i+1) - i| at kr, zi = |pxi(i+1)| at ki
type Err is Data:
  Err{zr: F32, kr: U32, zi: F32, ki: U32}

@unsafe def scan.y(c: Nat, +i: U32, +zr: F32, +kr: U32, +zi: F32, +ki: U32, px: Array<F32>,
                  +x: F32, r: Array<F32> & F32) -> Err:
  (py, +y) = r
  +a = F32.abs((x - U32.to_f32(i) : F32))
  +b = F32.abs(y)
  +ltr = (zr < a : F32)
  +lti = (zi < b : F32)
  scan(c, (i + 1 : U32), Bool.pick(F32, ltr, a, zr), Bool.pick(U32, ltr, i, kr),
    Bool.pick(F32, lti, b, zi), Bool.pick(U32, lti, i, ki), px, py)

@unsafe def scan.x(c: Nat, +i: U32, +zr: F32, +kr: U32, +zi: F32, +ki: U32, py: Array<F32>,
                  r: Array<F32> & F32) -> Err:
  (px, +x) = r
  scan.y(c, i, zr, kr, zi, ki, px, x, Array.get(F32, py, (i + 1 : U32)))

# for i = 0 to np - 1
@unsafe def scan(c: Nat, +i: U32, +zr: F32, +kr: U32, +zi: F32, +ki: U32, px: Array<F32>,
                 py: Array<F32>) -> Err:
  match c:
    case 0n:
      Err{zr, kr, zi, ki}
    case 1n+r:
      scan.x(r, i, zr, kr, zi, ki, py, Array.get(F32, px, (i + 1 : U32)))

def errs(+np: U32, p: P) -> Err:
  P{px, py} = p
  scan(U32.to_nat(np), 0, 0.0, 0, 0.0, 0, px, py)

def test(+k: Nat) -> Err:
  +np = U32.shln(1, k)
  +enp = U32.to_f32(np)
  +n2 = U32.shr(np)
  px = Array.set(F32, Array.set(F32, Array.new(F32, 1n+k, 0.0), 1, ((enp - 1.0) * 0.5 : F32)),
    (n2 + 1 : U32), F32.neg(0.5))
  errs(np, fft(np, k, init(U32.to_nat((n2 - 1 : U32)), 1, np, (PI() / enp : F32),
    P{px, Array.new(F32, 1n+k, 0.0)})))

@unsafe def runs.at(c: Nat, +k: Nat, +sum: F32, e: Err) -> Err & F32:
  Err{+zr, +kr, +zi, +ki} = e
  runs(c, k, (sum + zr + zi : F32), Err{zr, kr, zi, ki})

# RUNS tests; returns the last one's errors and the sum of every test's
@unsafe def runs(c: Nat, +k: Nat, +sum: F32, last: Err) -> Err & F32:
  match c:
    case 0n:
      (last, sum)
    case 1n+r:
      runs.at(r, k, sum, test(k))

def K() -> Nat:
  20n

def report(+r: Nat, res: Err & F32) -> String:
  (e, +sum) = res
  Err{+zr, +kr, +zi, +ki} = e
  "n " ++ U32.show(U32.shln(1, K())) ++ "\nruns " ++ Nat.show(r) ++ "\nzr " ++ F32.show(zr)
    ++ " at " ++ U32.show(kr) ++ "\nzi " ++ F32.show(zi) ++ " at " ++ U32.show(ki)
    ++ "\nsum " ++ F32.show(sum)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(12n, List.length(&1, String, args))
    IO.print(report(r, runs(r, K(), 0.0, Err{0.0, 0, 0.0, 0})))
