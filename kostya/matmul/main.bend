# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of kostya/benchmarks @ 5bc68b3705, matmul/matmul.c (Attractive
# Chaos's plb matmul: transpose the second matrix, then a dot product per
# cell); deviations in kostya/README.md.
# Licence: MIT (LICENSES/kostya-benchmarks-MIT, for the program it ports).
#
# Matmul: build two n x n matrices, a[i][j] = (seed / n / n) * (i - j) * (i + j)
# with seeds 1 and 2, multiply them (b transposed first, so both factors of a
# dot product are read along a row), and print the centre cell of the
# product. First it checks itself on n = 101 (the centre is -18.67 within
# 0.1), as the reference does. A matrix is a flat Array<F32> of n * n cells,
# row-major (C: an array of row pointers). Numbers are F32 (C: double), so the
# result is printed to three decimals, where single and double precision
# agree; see kostya/README.md. n is 1500 x length(IO.args), as in the suite's
# Makefile.

import Base

# the two arrays a dot product reads
type M is Type:
  M{a: Array<F32>, c: Array<F32>}

# the depth of an array of at least `cells` cells
def depth(n: Nat, +cells: U32, +d: Nat, +cap: U32, done: Bool) -> Nat:
  match n done:
    case 0n _:
      d
    case 1n+p True{}:
      d
    case 1n+p False{}:
      +c2 = U32.shl(cap)
      depth(p, cells, 1n+d, c2, U32.is_ge(c2, cells))

def f32(+i: U32) -> F32:
  U32.to_f32(i)

# mm_gen: m[i][j] = tmp * (i - j) * (i + j), tmp = seed / n / n
def gen.row(k: Nat, +n: U32, +tmp: F32, +i: U32, +j: U32, a: Array<F32>) -> Array<F32>:
  match k:
    case 0n:
      a
    case 1n+p:
      +v = F32.mul(F32.mul(tmp, F32.sub(f32(i), f32(j))), F32.add(f32(i), f32(j)))
      gen.row(p, n, tmp, i, U32.inc(j), Array.set(F32, a, U32.add(U32.mul(i, n), j), v))

def gen.rows(k: Nat, +n: U32, +tmp: F32, +i: U32, a: Array<F32>) -> Array<F32>:
  match k:
    case 0n:
      a
    case 1n+p:
      gen.rows(p, n, tmp, U32.inc(i), gen.row(U32.to_nat(n), n, tmp, i, 0, a))

def gen(+n: U32, +d: Nat, +seed: F32) -> Array<F32>:
  +tmp = F32.div(F32.div(seed, f32(n)), f32(n))
  gen.rows(U32.to_nat(n), n, tmp, 0, [0.0 : F32^d])

# the transpose: c[i][j] = b[j][i]
def tr.put(+n: U32, +i: U32, +j: U32, c: Array<F32>, r: Array<F32> & F32) -> M:
  (b, x) = r
  M{b, Array.set(F32, c, U32.add(U32.mul(i, n), j), x)}

def tr.cell(+n: U32, +i: U32, +j: U32, st: M) -> M:
  M{b, c} = st
  tr.put(n, i, j, c, Array.get(F32, b, U32.add(U32.mul(j, n), i)))

def tr.row(k: Nat, +n: U32, +i: U32, +j: U32, st: M) -> M:
  match k:
    case 0n:
      st
    case 1n+p:
      tr.row(p, n, i, U32.inc(j), tr.cell(n, i, j, st))

def tr.rows(k: Nat, +n: U32, +i: U32, st: M) -> M:
  match k:
    case 0n:
      st
    case 1n+p:
      tr.rows(p, n, U32.inc(i), tr.row(U32.to_nat(n), n, i, 0, st))

# one term of a dot product: t + a[ia] * c[jc]
def dot.c(+t: F32, +x: F32, a: Array<F32>, r: Array<F32> & F32) -> M & F32:
  (c, +y) = r
  (M{a, c}, F32.add(t, F32.mul(x, y)))

def dot.a(+jc: U32, +t: F32, c: Array<F32>, r: Array<F32> & F32) -> M & F32:
  (a, +x) = r
  dot.c(t, x, a, Array.get(F32, c, jc))

def dot.step(+ia: U32, +jc: U32, +t: F32, st: M) -> M & F32:
  M{a, c} = st
  dot.a(jc, t, c, Array.get(F32, a, ia))

def dot(k: Nat, +ia: U32, +jc: U32, r: M & F32) -> M & F32:
  match k:
    case 0n:
      r
    case 1n+p:
      (st, +t) = r
      dot(p, U32.inc(ia), U32.inc(jc), dot.step(ia, jc, t, st))

# the product's cells: m[i][j] = sum over k of a[i][k] * c[j][k]
type P is Type:
  P{st: M, m: Array<F32>}

def mul.put(+o: U32, m: Array<F32>, r: M & F32) -> P:
  (st, +t) = r
  P{st, Array.set(F32, m, o, t)}

def mul.row(k: Nat, +n: U32, +i: U32, +j: U32, p: P) -> P:
  match k:
    case 0n:
      p
    case 1n+q:
      P{st, m} = p
      +o = U32.add(U32.mul(i, n), j)
      mul.row(q, n, i, U32.inc(j), mul.put(o, m, dot(U32.to_nat(n), U32.mul(i, n), U32.mul(j, n), (st, 0.0))))

def mul.rows(k: Nat, +n: U32, +i: U32, p: P) -> P:
  match k:
    case 0n:
      p
    case 1n+q:
      mul.rows(q, n, U32.inc(i), mul.row(U32.to_nat(n), n, i, 0, p))

def centre.at(r: Array<F32> & F32) -> F32:
  (m, x) = r
  x

def centre(+n: U32, p: P) -> F32:
  P{st, m} = p
  +h = U32.div(n, 2)
  centre.at(Array.get(F32, m, U32.add(U32.mul(h, n), h)))

def mm_mul.go(+n: U32, +d: Nat, st: M) -> F32:
  centre(n, mul.rows(U32.to_nat(n), n, 0, P{st, [0.0 : F32^d]}))

def mm_mul.tr(+n: U32, +d: Nat, a: Array<F32>, st: M) -> F32:
  M{b, c} = st
  mm_mul.go(n, d, M{a, c})

def mm_mul(+n: U32, +d: Nat, a: Array<F32>, b: Array<F32>) -> F32:
  mm_mul.tr(n, d, a, tr.rows(U32.to_nat(n), n, 0, M{b, [0.0 : F32^d]}))

# calc: n rounded down to even; the centre of gen(n, 1) * gen(n, 2)
def calc(+n0: U32) -> F32:
  +n = U32.mul(U32.div(n0, 2), 2)
  +d = depth(32n, U32.mul(n, n), 0n, 1, U32.is_ge(1, U32.mul(n, n)))
  mm_mul(n, d, gen(n, d, 1.0), gen(n, d, 2.0))

# x to three decimals, "%.3f"
def digits3(+v: U32) -> String:
  +a = U32.div(v, 100)
  +b = U32.mod(U32.div(v, 10), 10)
  +c = U32.mod(v, 10)
  SCon{Chr{U32.add(48, a)}, SCon{Chr{U32.add(48, b)}, SCon{Chr{U32.add(48, c)}, SNil{}}}}

def show3.go(+neg: Bool, +k: U32) -> String:
  Bool.pick(String, neg, "-", "") ++ U32.show(U32.div(k, 1000)) ++ "." ++ digits3(U32.mod(k, 1000))

def show3(+x: F32) -> String:
  show3.go(F32.is_lt(x, 0.0), F32.to_u32(F32.round(F32.mul(F32.abs(x), 1000.0))))

def verify() -> Bool:
  F32.is_le(F32.abs(F32.add(calc(101), 18.67)), 0.1)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    ok : Bool = verify()
    n : U32 = U32.mul(1500, U32.from_nat(List.length(&1, String, args)))
    IO.print(Bool.pick(String, ok, "", "verify failed\n") ++ show3(calc(n)))
