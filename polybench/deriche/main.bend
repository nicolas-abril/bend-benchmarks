# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, medley/deriche/deriche.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# deriche: Deriche's recursive edge-detection filter over a w x h image,
# w = 7680 and h = 4320 (PolyBench's EXTRALARGE), each times the number of
# command-line words (1 with no arguments); alpha = 0.25. A causal and an
# anticausal second-order recursive filter along each row (y1, y2), their sum,
# then the same two filters down each column of that sum, and their sum again,
# as deriche.c does; the coefficients come from expf and powf of alpha. The
# image is init_array's: imgIn[i][j] = ((313 i + 991 j) % 65536) / 65535.
# Prints what print_array dumps, as one line: imgOut <count> <hash>, the hash
# being h = h * 31 + bits over the values in row order (see
# polybench/dump-hash.h). Values are F32 (PolyBench: double; the expected
# output is PolyBench's own deriche.c built with DATA_TYPE float).

import Base

# Common
# ------

def depth(+m: U32) -> Nat:
  1n+U32.log2((U32.max(m, 2) - 1 : U32))

# a[at + j] = f(i, j, n) for j < c
def fill.row(~f: @+i:U32 -> @+j:U32 -> @+n:U32 -> F32, +c: Nat, +at: U32, +i: U32, +j: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      fill.row(~f, r, (at + 1 : U32), i, (j + 1 : U32), n, Array.set(F32, a, at, f(i, j, n)))

# a[i][j] = f(i, j, n) for c rows from i, w columns, row stride w
def fill(~f: @+i:U32 -> @+j:U32 -> @+n:U32 -> F32, +c: Nat, +i: U32, +w: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+r:
      fill(~f, r, (i + 1 : U32), w, n, fill.row(~f, U32.to_nat(w), (i * w : U32), i, 0, n, a))

def hash.go(+c: Nat, +at: U32, +h: U32, r: Array<F32> & F32) -> U32:
  match c:
    case 0n:
      (a, +x) = r
      (h * 31 + F32.bits(x) : U32)
    case 1n+k:
      (a, +x) = r
      hash.go(k, (at + 1 : U32), (h * 31 + F32.bits(x) : U32), Array.get(F32, a, (at + 1 : U32)))

# h = h * 31 + bits over the m > 0 values from at, in order
def hash(+at: U32, +m: U32, a: Array<F32>) -> U32:
  hash.go(U32.to_nat((m - 1 : U32)), at, 0, Array.get(F32, a, at))

# what print_array dumps of the m values from at, as name, count and hash
def dump.at(name: String, +at: U32, +m: U32, a: Array<F32>) -> String:
  name ++ " " ++ U32.show(m) ++ " " ++ U32.show(hash(at, m, a))

def dump(name: String, +m: U32, a: Array<F32>) -> String:
  dump.at(name, 0, m, a)

type W is Type:
  W{src: Array<F32>, dst: Array<F32>}

type Img is Type:
  Img{inp: Array<F32>, out: Array<F32>, y1: Array<F32>, y2: Array<F32>}

# The filter's coefficients, from alpha.
type K is Data:
  K{a1: F32, a2: F32, a3: F32, a4: F32, b1: F32, b2: F32}

def coefs.k(+alpha: F32, +e1: F32, +k: F32) -> K:
  K{k, (k * e1 * (alpha - 1.0) : F32), (k * e1 * (alpha + 1.0) : F32),
    (F32.neg(k) * F32.exp((F32.neg(2.0) * alpha : F32)) : F32), F32.pow(2.0, F32.neg(alpha)),
    F32.neg(F32.exp((F32.neg(2.0) * alpha : F32)))}

# k = (1 - e^-alpha)^2 / (1 + 2 alpha e^-alpha - e^(2 alpha)); a1 = k,
# a2 = k e^-alpha (alpha - 1), a3 = k e^-alpha (alpha + 1), a4 = -k e^(-2 alpha),
# b1 = 2^-alpha, b2 = -e^(-2 alpha)
def coefs.e1(+alpha: F32, +e1: F32) -> K:
  coefs.k(alpha, e1, ((1.0 - e1) * (1.0 - e1) / (1.0 + 2.0 * alpha * e1 - F32.exp((2.0 * alpha : F32))) : F32))

def coefs(+alpha: F32) -> K:
  coefs.e1(alpha, F32.exp(F32.neg(alpha)))

# Init
# ----

# imgIn[i][j] = (DATA_TYPE) ((313*i+991*j)%65536) / 65535.0f
def init.in(+i: U32, +j: U32, +h: U32) -> F32:
  (U32.to_f32(((313 * i + 991 * j) % 65536 : U32)) / 65535.0 : F32)

# Filters
# -------

type C is Type:
  C{w: W, xm1: F32, ym1: F32, ym2: F32}

def causal.at(+at: U32, +q: K, +xm1: F32, +ym1: F32, +ym2: F32, dst: Array<F32>, r: Array<F32> & F32) -> C:
  K{a1, a2, a3, a4, b1, b2} = q
  (src, +x) = r
  +y = (a1 * x + a2 * xm1 + b1 * ym1 + b2 * ym2 : F32)
  C{W{src, Array.set(F32, dst, at, y)}, x, y, ym1}

# y[at] = a1 x[at] + a2 xm1 + b1 ym1 + b2 ym2, c points from at, stride s
def causal(+c: Nat, +at: U32, +s: U32, +q: K, st: C) -> C:
  match c:
    case 0n:
      st
    case 1n+r:
      C{w, +xm1, +ym1, +ym2} = st
      W{src, dst} = w
      causal(r, (at + s : U32), s, q, causal.at(at, q, xm1, ym1, ym2, dst, Array.get(F32, src, at)))

def anti.at(+xp1: F32, +y: F32, +yp1: F32, dst: Array<F32>, r: Array<F32> & F32) -> C:
  (src, +x) = r
  C{W{src, dst}, x, y, yp1}

# y[at] = a3 xp1 + a4 xp2 + b1 yp1 + b2 yp2, c points from at, stride -s;
# the state holds xp1 in place of xm1 and xp2 rides beside it
def anti(+c: Nat, +at: U32, +s: U32, +q: K, +xp2: F32, st: C) -> C:
  match c:
    case 0n:
      st
    case 1n+r:
      K{a1, a2, a3, a4, b1, b2} = q
      C{w, +xp1, +yp1, +yp2} = st
      W{src, dst} = w
      +y = (a3 * xp1 + a4 * xp2 + b1 * yp1 + b2 * yp2 : F32)
      anti(r, (at - s : U32), s, q, xp1, anti.at(xp1, y, yp1, Array.set(F32, dst, at, y), Array.get(F32, src, at)))

def c.w(st: C) -> W:
  C{w, x, y, z} = st
  w

# the causal filter along c lines of len points, line starts ls apart,
# points s apart, from a zero state
def lines.causal(+c: Nat, +at: U32, +ls: U32, +len: U32, +s: U32, +q: K, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+r:
      lines.causal(r, (at + ls : U32), ls, len, s, q, c.w(causal(U32.to_nat(len), at, s, q, C{w, 0.0, 0.0, 0.0})))

# the anticausal filter along c lines, each from its last point back
def lines.anti(+c: Nat, +at: U32, +ls: U32, +len: U32, +s: U32, +q: K, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+r:
      lines.anti(r, (at + ls : U32), ls, len, s, q,
        c.w(anti(U32.to_nat(len), (at + (len - 1) * s : U32), s, q, 0.0, C{w, 0.0, 0.0, 0.0})))

def sum.y2(+at: U32, +a: F32, inp: Array<F32>, out: Array<F32>, y1: Array<F32>, r: Array<F32> & F32) -> Img:
  (y2, +b) = r
  Img{inp, Array.set(F32, out, at, (1.0 * (a + b) : F32)), y1, y2}

def sum.y1(+at: U32, inp: Array<F32>, out: Array<F32>, y2: Array<F32>, r: Array<F32> & F32) -> Img:
  (y1, +a) = r
  sum.y2(at, a, inp, out, y1, Array.get(F32, y2, at))

# imgOut[i][j] = c1 * (y1[i][j] + y2[i][j]) (c1 = c2 = 1), c points from at
def sum(+c: Nat, +at: U32, img: Img) -> Img:
  match c:
    case 0n:
      img
    case 1n+r:
      Img{inp, out, y1, y2} = img
      sum(r, (at + 1 : U32), sum.y1(at, inp, out, y2, Array.get(F32, y1, at)))

# Kernel
# ------

def k6(+wh: U32, inp: Array<F32>, y1: Array<F32>, r: W) -> Img:
  W{out, y2} = r
  sum(U32.to_nat(wh), 0, Img{inp, out, y1, y2})

# down the columns: the causal filter into y1, the anticausal into y2
def k5(+q: K, +w: U32, +h: U32, inp: Array<F32>, y2: Array<F32>, r: W) -> Img:
  W{out, y1} = r
  k6((w * h : U32), inp, y1, lines.anti(U32.to_nat(h), 0, 1, w, h, q, W{out, y2}))

def k4(+q: K, +w: U32, +h: U32, img: Img) -> Img:
  Img{inp, out, y1, y2} = img
  k5(q, w, h, inp, y2, lines.causal(U32.to_nat(h), 0, 1, w, h, q, W{out, y1}))

def k3(+q: K, +w: U32, +h: U32, out: Array<F32>, y1: Array<F32>, r: W) -> Img:
  W{inp, y2} = r
  k4(q, w, h, sum(U32.to_nat((w * h : U32)), 0, Img{inp, out, y1, y2}))

# along the rows: the causal filter into y1, the anticausal into y2
def k2(+q: K, +w: U32, +h: U32, out: Array<F32>, y2: Array<F32>, r: W) -> Img:
  W{inp, y1} = r
  k3(q, w, h, out, y1, lines.anti(U32.to_nat(w), 0, h, h, 1, q, W{inp, y2}))

def kernel(+q: K, +w: U32, +h: U32, img: Img) -> Img:
  Img{inp, out, y1, y2} = img
  k2(q, w, h, out, y2, lines.causal(U32.to_nat(w), 0, h, h, 1, q, W{inp, y1}))

def out(+m: U32, img: Img) -> String:
  Img{inp, out, y1, y2} = img
  dump("imgOut", m, out)

def run(+k: Nat) -> String:
  +w = U32.from_nat(Nat.mul(7680n, k))
  +h = U32.from_nat(Nat.mul(4320n, k))
  +m = (w * h : U32)
  +d = depth(m)
  inp = fill(~init.in, U32.to_nat(w), 0, h, h, Array.new(F32, d, 0.0))
  out(m, kernel(coefs(0.25), w, h, Img{inp, Array.new(F32, d, 0.0), Array.new(F32, d, 0.0), Array.new(F32, d, 0.0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
