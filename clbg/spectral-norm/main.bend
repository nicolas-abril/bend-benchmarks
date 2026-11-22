# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of benchmarksgame-team/benchmarksgame @ 40296663ed,
# public/download/benchmarksgame-sourcecode.zip, spectralnorm/spectralnorm.gcc-8.gcc
# (Sebastien Loisel's C program); deviations in clbg/README.md.
# Licence: BSD-3-Clause (LICENSES/benchmarksgame-BSD-3-Clause, for the program it ports).
#
# spectral-norm: the spectral norm of the infinite matrix A(i, j) =
# 1 / ((i+j)(i+j+1)/2 + i + 1), cut to N x N, by ten rounds of the power
# method on At A (two matrix-vector products each way per round), in F32.
# N = 5500 (the Benchmarks Game's size) times the length of IO.args.
# Prints the result with five decimals, where F32 still agrees with the
# reference's double.

import Base

type Vecs is Type:
  Vecs{u: Array<F32>, v: Array<F32>, w: Array<F32>}

# A(i, j) = 1 / ((i+j)(i+j+1)/2 + i + 1), the integer part in U32
def eval_A(+i: U32, +j: U32) -> F32:
  +s = U32.add(i, j)
  F32.div(1.0, U32.to_f32(U32.add(U32.shr(U32.mul(s, U32.inc(s))), U32.inc(i))))

def eval_At(+i: U32, +j: U32) -> F32:
  eval_A(j, i)

# s + sum of f(i, j) * u[j] for the next n values of j; r is (u, u[j]),
# read one ahead
def dot(~f: @+i:U32 -> @+j:U32 -> F32, n: Nat, +i: U32, +j: U32, +s: F32,
        r: Array<F32> & F32) -> Array<F32> & F32:
  match n:
    case 0n:
      (u, x) = r
      (u, s)
    case 1n+p:
      (u, +x) = r
      +j1 = U32.inc(j)
      dot(~f, p, i, j1, F32.add(s, F32.mul(f(i, j), x)), Array.get(F32, u, j1))

def times.row(+i: U32, out: Array<F32>, r: Array<F32> & F32) ->
  Array<F32> & Array<F32>:
  (u, s) = r
  (u, Array.set(F32, out, i, s))

# out[i] = sum over j of f(i, j) * u[j], for the next n rows i
def times(~f: @+i:U32 -> @+j:U32 -> F32, n: Nat, +N: Nat, +i: U32,
          uo: Array<F32> & Array<F32>) -> Array<F32> & Array<F32>:
  match n:
    case 0n:
      uo
    case 1n+p:
      (u, out) = uo
      times(~f, p, N, U32.inc(i),
        times.row(i, out, dot(~f, N, i, 0, 0.0, Array.get(F32, u, 0))))

def AtA.fin(u: Array<F32>, r: Array<F32> & Array<F32>) -> Vecs:
  (w, v) = r
  Vecs{u, v, w}

def AtA.mid(+N: Nat, v: Array<F32>, r: Array<F32> & Array<F32>) -> Vecs:
  (u, w) = r
  AtA.fin(u, times(~eval_At, N, N, 0, (w, v)))

# v = At (A u), through w
def AtA(+N: Nat, s: Vecs) -> Vecs:
  Vecs{u, v, w} = s
  AtA.mid(N, v, times(~eval_A, N, N, 0, (u, w)))

def swap(s: Vecs) -> Vecs:
  Vecs{u, v, w} = s
  Vecs{v, u, w}

# ten times: v = AtA u, u = AtA v
def power(n: Nat, +N: Nat, s: Vecs) -> Vecs:
  match n:
    case 0n:
      s
    case 1n+p:
      power(p, N, swap(AtA(N, swap(AtA(N, s)))))

def init(n: Nat, +i: U32, +x: F32, a: Array<F32>) -> Array<F32>:
  match n:
    case 0n:
      a
    case 1n+p:
      init(p, U32.inc(i), x, Array.set(F32, a, i, x))

# vBv += u[i] * v[i]; vv += v[i] * v[i]
type Sums is Type:
  Sums{u: Array<F32>, v: Array<F32>, vBv: F32, vv: F32}

def sums.v(+i: U32, u: Array<F32>, +ui: F32, +vBv: F32, +vv: F32,
           r: Array<F32> & F32) -> Sums:
  (v, +vi) = r
  Sums{u, v, F32.add(vBv, F32.mul(ui, vi)), F32.add(vv, F32.mul(vi, vi))}

def sums.u(+i: U32, v: Array<F32>, +vBv: F32, +vv: F32,
           r: Array<F32> & F32) -> Sums:
  (u, +ui) = r
  sums.v(i, u, ui, vBv, vv, Array.get(F32, v, i))

def sums(n: Nat, +i: U32, s: Sums) -> Sums:
  match n:
    case 0n:
      s
    case 1n+p:
      Sums{u, v, +vBv, +vv} = s
      sums(p, U32.inc(i), sums.u(i, v, vBv, vv, Array.get(F32, u, i)))

def result(s: Vecs) -> Sums:
  Vecs{u, v, w} = s
  Sums{u, v, 0.0, 0.0}

def norm(s: Sums) -> F32:
  Sums{u, v, +vBv, +vv} = s
  F32.sqrt(F32.div(vBv, vv))

# x >= 0 with k decimals, rounded half up from its F32 value
def digits(n: Nat, +x: U32, acc: String) -> String:
  match n:
    case 0n:
      acc
    case 1n+p:
      digits(p, U32.div(x, 10), SCon{Chr{U32.add(48, U32.mod(x, 10))}, acc})

def show.fixed(+k: Nat, +x: F32) -> String:
  +m = U32.pow(10, k)
  +t = F32.to_u32(F32.floor(F32.add(F32.mul(x, U32.to_f32(m)), 0.5)))
  U32.show(U32.div(t, m)) ++ "." ++ digits(k, U32.mod(t, m), "")

def depth(+N: U32) -> Nat:
  Nat.add(U32.log2(U32.sub(N, 1)), 1n)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +N : Nat = Nat.mul(5500n, List.length(&1, String, args))
    +d : Nat = depth(U32.from_nat(N))
    u : Array<F32> = init(N, 0, 1.0, Array.new(F32, d, 0.0))
    s : Vecs = power(10n, N, Vecs{u, Array.new(F32, d, 0.0), Array.new(F32, d, 0.0)})
    IO.print(show.fixed(5n, norm(sums(N, 0, result(s)))))
