# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of PolyBench/C 4.2.1-beta, linear-algebra/kernels/3mm/3mm.c
# (polybench-c-4.2.1-beta.tar.gz, sourceforge.net/projects/polybench);
# deviations in polybench/README.md.
# Licence: MIT; the program it ports is under the Ohio State University
# licence (LICENSES/polybench-OSU).
#
# 3mm: three matrix products, G = (A B)(C D): E = A B, F = C D, G = E F, with
# A ni x nk, B nk x nj, C nj x nm, D nm x nl; ni, nj, nk, nl, nm = 800, 900,
# 1000, 1100, 1200 (PolyBench's LARGE), each times the number of command-line
# words (1 with no arguments). Each entry accumulates its products over k from
# 0 in a local, in 3mm.c's order. The data is init_array's. Prints what
# print_array dumps, as one line: G <count> <hash>, the hash being
# h = h * 31 + bits over the values in row order (see polybench/dump-hash.h).
# Values are F32 (PolyBench: double; the expected output is PolyBench's own
# 3mm.c built with DATA_TYPE float).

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

# Products
# --------

type XY is Type:
  XY{x: Array<F32>, y: Array<F32>}

type XYP is Type:
  XYP{x: Array<F32>, y: Array<F32>, p: Array<F32>}

def pdot.y(~f: @acc:F32 -> @+u:F32 -> @+v:F32 -> F32, +u: F32, x: Array<F32>, acc: F32, r: Array<F32> & F32) -> XY & F32:
  (y, +v) = r
  (XY{x, y}, f(acc, u, v))

def pdot.x(~f: @acc:F32 -> @+u:F32 -> @+v:F32 -> F32, +q: U32, y: Array<F32>, acc: F32, r: Array<F32> & F32) -> XY & F32:
  (x, +u) = r
  pdot.y(~f, u, x, acc, Array.get(F32, y, q))

# acc = f(acc, x[p + k], y[q + k * sy]) for k < c
def pdot(~f: @acc:F32 -> @+u:F32 -> @+v:F32 -> F32, +c: Nat, +p: U32, +q: U32, +sy: U32, s: XY & F32) -> XY & F32:
  match c:
    case 0n:
      s
    case 1n+r:
      (xy, acc) = s
      XY{x, y} = xy
      pdot(~f, r, (p + 1 : U32), (q + sy : U32), sy, pdot.x(~f, q, y, acc, Array.get(F32, x, p)))

def mm.put(+ij: U32, p: Array<F32>, s: XY & F32) -> XYP:
  (xy, v) = s
  XY{x, y} = xy
  XYP{x, y, Array.set(F32, p, ij, v)}

def mm.cell(~f: @acc:F32 -> @+u:F32 -> @+v:F32 -> F32, ~g: @+w:F32 -> F32, +ij: U32, +nk: Nat, +ik: U32, +j: U32, +nj: U32, x: Array<F32>, y: Array<F32>, r: Array<F32> & F32) -> XYP:
  (p, +w) = r
  mm.put(ij, p, pdot(~f, nk, ik, j, nj, (XY{x, y}, g(w))))

# P[i][j] for j < c along row i: acc from g(P[i][j]), then f over k < nk
# of X[i][k] and Y[k][j] (X is ni x nk, Y nk x nj, P ni x nj)
def mm.row(~f: @acc:F32 -> @+u:F32 -> @+v:F32 -> F32, ~g: @+w:F32 -> F32, +c: Nat, +i: U32, +j: U32, +nk: U32, +nj: U32, s: XYP) -> XYP:
  match c:
    case 0n:
      s
    case 1n+r:
      XYP{x, y, p} = s
      +ij = (i * nj + j : U32)
      mm.row(~f, ~g, r, i, (j + 1 : U32), nk, nj, mm.cell(~f, ~g, ij, U32.to_nat(nk), (i * nk : U32), j, nj, x, y, Array.get(F32, p, ij)))

def mm(~f: @acc:F32 -> @+u:F32 -> @+v:F32 -> F32, ~g: @+w:F32 -> F32, +c: Nat, +i: U32, +nk: U32, +nj: U32, s: XYP) -> XYP:
  match c:
    case 0n:
      s
    case 1n+r:
      mm(~f, ~g, r, (i + 1 : U32), nk, nj, mm.row(~f, ~g, U32.to_nat(nj), i, 0, nk, nj, s))

# a fresh sum: P[i][j] = 0 before the k loop
def zero(+w: F32) -> F32:
  0.0

# acc += x * y
def acc.xy(acc: F32, +u: F32, +v: F32) -> F32:
  (acc + u * v : F32)

# Init
# ----

# A[i][j] = (DATA_TYPE) ((i*j+1) % ni) / (5*ni)
def init.a(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32(((i * j + 1) % n : U32)) / U32.to_f32((5 * n : U32)) : F32)

# B[i][j] = (DATA_TYPE) ((i*(j+1)+2) % nj) / (5*nj)
def init.b(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32(((i * (j + 1) + 2) % n : U32)) / U32.to_f32((5 * n : U32)) : F32)

# C[i][j] = (DATA_TYPE) (i*(j+3) % nl) / (5*nl)
def init.c(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32((i * (j + 3) % n : U32)) / U32.to_f32((5 * n : U32)) : F32)

# D[i][j] = (DATA_TYPE) ((i*(j+2)+2) % nk) / (5*nk)
def init.d(+i: U32, +j: U32, +n: U32) -> F32:
  (U32.to_f32(((i * (j + 2) + 2) % n : U32)) / U32.to_f32((5 * n : U32)) : F32)

# Kernel
# ------

# F := C * D, after E := A * B; then G := E * F
def step2(+nj: U32, +nm: U32, +nl: U32, c: Array<F32>, d: Array<F32>, f: Array<F32>, s: XYP) -> XYP & XYP:
  (s, mm(~acc.xy, ~zero, U32.to_nat(nj), 0, nm, nl, XYP{c, d, f}))

def step3(+ni: U32, +nj: U32, +nl: U32, g: Array<F32>, s: XYP & XYP) -> XYP:
  (ab, cd) = s
  XYP{a, b, e} = ab
  XYP{c, d, f} = cd
  mm(~acc.xy, ~zero, U32.to_nat(ni), 0, nj, nl, XYP{e, f, g})

def out(+m: U32, s: XYP) -> String:
  XYP{e, f, g} = s
  dump("G", m, g)

def run(+k: Nat) -> String:
  +ni = U32.from_nat(Nat.mul(800n, k))
  +nj = U32.from_nat(Nat.mul(900n, k))
  +nk = U32.from_nat(Nat.mul(1000n, k))
  +nl = U32.from_nat(Nat.mul(1100n, k))
  +nm = U32.from_nat(Nat.mul(1200n, k))
  a = fill(~init.a, U32.to_nat(ni), 0, nk, ni, Array.new(F32, depth((ni * nk : U32)), 0.0))
  b = fill(~init.b, U32.to_nat(nk), 0, nj, nj, Array.new(F32, depth((nk * nj : U32)), 0.0))
  c = fill(~init.c, U32.to_nat(nj), 0, nm, nl, Array.new(F32, depth((nj * nm : U32)), 0.0))
  d = fill(~init.d, U32.to_nat(nm), 0, nl, nk, Array.new(F32, depth((nm * nl : U32)), 0.0))
  e = mm(~acc.xy, ~zero, U32.to_nat(ni), 0, nk, nj, XYP{a, b, Array.new(F32, depth((ni * nj : U32)), 0.0)})
  fg = step2(nj, nm, nl, c, d, Array.new(F32, depth((nj * nl : U32)), 0.0), e)
  out((ni * nl : U32), step3(ni, nj, nl, Array.new(F32, depth((ni * nl : U32)), 0.0), fg))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(List.length(&1, String, args)))
