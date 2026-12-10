# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/parspectral/parspectral.c;
# deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# parspectral: the Benchmarks Game's spectral-norm power method, ten rounds of
# u -> A u -> A^T A u -> ... with A(i, j) = 1 / ((i + j)(i + j + 1) / 2 + i + 1),
# each of its 40 matrix-vector products split by rows: the rows are cut into
# 256 blocks down a balanced binary tree whose two sides are parallel calls,
# and each element is summed in order by one call, so the result is the same
# at any thread count. The vectors are arrays shared between the two sides of
# every fork with Base's @unsafe Array.fork and Array.join; each side writes
# only its own rows. n = 5,500 times the number of command-line words (calx
# runs n = 5,500). Prints sqrt(u.v / v.v) to nine decimals and its bits. F32
# (calx: double); the expected output is reference/parspectral-f32.c's.

import Base

# Printing an F32
# ---------------

# m / 2^s rounded to nearest, ties to even, as printf rounds
def round.at(+q: Nat, +r: Nat, +h: Nat) -> Nat:
  (q + Bool.pick(Nat, (r > h : Nat) || (Nat.is_eq(r, h) && Nat.is_eq((q % 2n : Nat), 1n)), 1n, 0n) : Nat)

def round.shift(+m: Nat, +s: Nat) -> Nat:
  match s:
    case 0n:
      m
    case 1n+p:
      +w = Nat.pow(2n, s)
      Bool.pick(Nat, (s > 47n : Nat), 0n, round.at((m / w : Nat), (m % w : Nat), Nat.pow(2n, p)))

# the d low decimal digits of v
def digits(d: Nat, +v: Nat, acc: String) -> String:
  match d:
    case 0n:
      acc
    case 1n+p:
      digits(p, (v / 10n : Nat), SCon{Chr{U32.from_nat((48n + v % 10n : Nat))}, acc})

# x >= 0 to d <= 9 decimals, as printf's %.<d>f: x is m 2^(e - 150), so
# x 10^d is m 5^d 2^(e + d - 150), below 2^48 while x < 2^24
def fixed(+x: F32, +d: Nat) -> String:
  +b = F32.bits(x)
  +e = U32.to_nat(((b >> 23n) .&. 255 : U32))
  +m = U32.to_nat(((b .&. 8388607) .|. Bool.pick(U32, Nat.is_eq(e, 0n), 0, 8388608) : U32))
  +k = (m * Nat.pow(5n, d) * Nat.pow(2n, (e + d - 150n : Nat)) : Nat)
  +v = round.shift(k, (150n - e - d : Nat))
  +p = Nat.pow(10n, d)
  Nat.show((v / p : Nat)) ++ "." ++ digits(d, (v % p : Nat), "")

# %08x
def hex8(+x: U32) -> String:
  +h = U32.hex(x)
  String.repeat("0", (8n - String.length(h) : Nat)) ++ h

# The matrix
# ----------

def a(+i: U32, +j: U32) -> F32:
  +ij = (i + j : U32)
  (1.0 / U32.to_f32((ij * (ij + 1) / 2 + i + 1 : U32)) : F32)

def at(+i: U32, +j: U32) -> F32:
  a(j, i)

def dot.step(~f: @+i:U32 -> @+j:U32 -> F32, +i: U32, +j: U32, +acc: F32,
             r: Array<F32> & F32) -> Array<F32> & F32:
  (v, +x) = r
  (v, (acc + f(i, j) * x : F32))

# row i of f times v, its elements j .. j + k - 1 added in order onto acc
def dot(~f: @+i:U32 -> @+j:U32 -> F32, k: Nat, +i: U32, +j: U32,
        s: Array<F32> & F32) -> Array<F32> & F32:
  match k:
    case 0n:
      s
    case 1n+p:
      (v, +acc) = s
      dot(~f, p, i, (j + 1 : U32), dot.step(~f, i, j, acc, Array.get(F32, v, j)))

type Vs is Type:
  Vs{v: Array<F32>, out: Array<F32>}

def row.put(+i: U32, out: Array<F32>, r: Array<F32> & F32) -> Vs:
  (v, +x) = r
  Vs{v, Array.set(F32, out, i, x)}

# row i of A (t: False) or A^T (t: True) times v
def row.dot(t: Bool, +i: U32, +n: U32, v: Array<F32>) -> Array<F32> & F32:
  match t:
    case False{}:
      dot(~a, U32.to_nat(n), i, 0, (v, 0.0))
    case True{}:
      dot(~at, U32.to_nat(n), i, 0, (v, 0.0))

# out[i] = row i of A or A^T times v, for the k rows from i
def rows(k: Nat, +t: Bool, +i: U32, +n: U32, s: Vs) -> Vs:
  match k:
    case 0n:
      s
    case 1n+p:
      Vs{v, out} = s
      rows(p, t, (i + 1 : U32), n, row.put(i, out, row.dot(t, i, n, v)))

@unsafe
def join(x: Vs, y: Vs) -> Vs:
  Vs{v0, o0} = x
  Vs{v1, o1} = y
  Vs{Array.join(F32, v0, v1), Array.join(F32, o0, o1)}

@unsafe
def par.fork(+t: Bool, +d: Nat, +lo: U32, +mid: U32, +hi: U32,
             +n: U32, fv: Array<F32> & Array<F32>,
             fo: Array<F32> & Array<F32>) -> Vs:
  (v0, v1) = fv
  (o0, o1) = fo
  x y = par(d, t, lo, mid, n, Vs{v0, o0}) par(d, t, mid, hi, n, Vs{v1, o1})
  join(x, y)

# the rows lo .. hi - 1, cut in two d times
@unsafe
def par(d: Nat, +t: Bool, +lo: U32, +hi: U32, +n: U32, s: Vs) -> Vs:
  match d:
    case 0n:
      rows(U32.to_nat((hi - lo : U32)), t, lo, n, s)
    case 1n+p:
      Vs{v, out} = s
      par.fork(t, p, lo, ((lo + hi) / 2 : U32), hi, n,
        Array.fork(F32, v), Array.fork(F32, out))

# out = A v (t: False) or A^T v (t: True)
@unsafe
def times(+t: Bool, +n: U32, s: Vs) -> Vs:
  par(8n, t, 0, n, n, s)

type Tri is Type:
  Tri{src: Array<F32>, dst: Array<F32>, tmp: Array<F32>}

def ata.fin(src: Array<F32>, s: Vs) -> Tri:
  Vs{tmp, dst} = s
  Tri{src, dst, tmp}

def ata.two(+n: U32, dst: Array<F32>, s: Vs) -> Tri:
  Vs{src, tmp} = s
  ata.fin(src, times(True{}, n, Vs{tmp, dst}))

# dst = A^T A src, through tmp: tmp = A src, dst = A^T tmp
def ata(+n: U32, src: Array<F32>, dst: Array<F32>, tmp: Array<F32>) -> Tri:
  ata.two(n, dst, times(False{}, n, Vs{src, tmp}))

def ata.swap(t: Tri) -> Tri:
  Tri{v, u, tmp} = t
  Tri{u, v, tmp}

# u = A^T A v, after v = A^T A u
def ata.back(+n: U32, t: Tri) -> Tri:
  Tri{u, v, tmp} = t
  ata.swap(ata(n, v, u, tmp))

# ten rounds of v = A^T A u, u = A^T A v
def power(k: Nat, +n: U32, s: Tri) -> Tri:
  match k:
    case 0n:
      s
    case 1n+p:
      Tri{u, v, tmp} = s
      power(p, n, ata.back(n, ata(n, u, v, tmp)))

# u.v and v.v, summed in order
type Acc is Type:
  Acc{u: Array<F32>, v: Array<F32>, vbv: F32, vv: F32}

def sums.fin(+x: F32, +vbv: F32, +vv: F32, u: Array<F32>, r: Array<F32> & F32) -> Acc:
  (v, +y) = r
  Acc{u, v, (vbv + x * y : F32), (vv + y * y : F32)}

def sums.v(+i: U32, +vbv: F32, +vv: F32, v: Array<F32>, r: Array<F32> & F32) -> Acc:
  (u, +x) = r
  sums.fin(x, vbv, vv, u, Array.get(F32, v, i))

def sums(k: Nat, +i: U32, s: Acc) -> Acc:
  match k:
    case 0n:
      s
    case 1n+p:
      Acc{u, v, +vbv, +vv} = s
      sums(p, (i + 1 : U32), sums.v(i, vbv, vv, v, Array.get(F32, u, i)))

def norm(s: Acc) -> String:
  Acc{u, v, +vbv, +vv} = s
  +r = F32.sqrt((vbv / vv : F32))
  fixed(r, 9n) ++ "\ninfo bits " ++ hex8(F32.bits(r)) ++ "\n"

def result(+n: U32, t: Tri) -> String:
  Tri{u, v, tmp} = t
  norm(sums(U32.to_nat(n), 0, Acc{u, v, 0.0, 0.0}))

def depth(+n: U32) -> Nat:
  1n+U32.log2((U32.max(n, 2) - 1 : U32))

def run(+n: U32) -> String:
  +d = depth(n)
  result(n, power(10n, n, Tri{Array.new(F32, d, 1.0), Array.new(F32, d, 0.0),
    Array.new(F32, d, 0.0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.write(run(U32.from_nat((5500n * List.length(&1, String, args) : Nat))))
