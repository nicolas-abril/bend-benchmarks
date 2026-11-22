# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/dense-matmul/main.sml,
# with MPLLang/mpllib @ 06b8a55d60, lib/github.com/mpllang/mpllib/TreeMatrix.sml
# and SeqBasis.sml (reduce); deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, LICENSES/mpllib-MIT, for the programs it ports).
#
# dense-matmul: multiplies an n x n matrix of ones by itself, n = 1024 times
# the number of command-line words (a power of two), with mpllib's TreeMatrix:
# a matrix is a quadtree whose leaves are 64 x 64 (or smaller) row-major
# arrays. Matrices are tabulated with par4 above 64. multiply' recurses on the
# four quadrants of the output in parallel (par4); each quadrant adds two
# products, one after the other (C11 += A11 B11, then C11 += A12 B21); leaves
# multiply with a dot-product loop per cell. Then, as main.sml does with
# --check, the result is flattened (writeFlatten, par4) and checked to be n
# everywhere by a parallel reduce (grain 1000). Prints the sidelength line and
# "correct? yes".
#
# A and B are the same matrix in MaPLe; here they are two equal matrices, since
# a Bend array has one owner. The quadrants of A and B that two lanes read are
# shared read only through Base's @unsafe Array.fork (every leaf forked once
# per level), and each lane drops its handles when done. The flattened result
# is shared the same way, each lane writing its own quadrant.

import Base

type Mat is Type:
  Leaf{n: U32, a: Array<F32>}
  Node{n: U32, m11: Mat, m12: Mat, m21: Mat, m22: Mat}

def depth(+n: U32) -> Nat:
  U32.log2(n)

# tabulate n (fn _ => v), par4 above 64
# --------------------------------------

@unsafe
def tab(+n: Nat, +k: U32, +v: F32) -> Mat:
  match n:
    case 0n:
      Leaf{k, Array.new(F32, depth((k * k : U32)), v)}
    case 1n+p:
      +h = U32.shr(k)
      ab cd = tab.two(p, h, v) tab.two(p, h, v)
      tab.node(k, ab, cd)

def tab.two(+n: Nat, +h: U32, +v: F32) -> Mat & Mat:
  x y = tab(n, h, v) tab(n, h, v)
  (x, y)

def tab.node(+k: U32, ab: Mat & Mat, cd: Mat & Mat) -> Mat:
  (a, b) = ab
  (c, d) = cd
  Node{k, a, b, c, d}

# the number of halvings from k down to 64
def levels(+k: U32) -> Nat:
  Nat.sub(depth(k), 6n)

def tabulate(+k: U32, +v: F32) -> Mat:
  tab(levels(k), k, v)

# Forking a matrix: two handles to every leaf
# -------------------------------------------

def dup.leaf(+n: U32, f: Array<F32> & Array<F32>) -> Mat & Mat:
  (a, b) = f
  (Leaf{n, a}, Leaf{n, b})

def dup.node(+n: U32, p: Mat & Mat, q: Mat & Mat, r: Mat & Mat, s: Mat & Mat) -> Mat & Mat:
  (p0, p1) = p
  (q0, q1) = q
  (r0, r1) = r
  (s0, s1) = s
  (Node{n, p0, q0, r0, s0}, Node{n, p1, q1, r1, s1})

@unsafe
def dup(m: Mat) -> Mat & Mat:
  match m:
    case Leaf{+n, a}:
      dup.leaf(n, Array.fork(F32, a))
    case Node{+n, a, b, c, d}:
      dup.node(n, dup(a), dup(b), dup(c), dup(d))

# flatmultiply n (s, t, output): output[i] += row (i div n) of s . column (i mod n) of t
# ------------------------------------------------------------------------------------

type Dot is Type:
  Dot{s: Array<F32>, t: Array<F32>, acc: F32}

@unsafe
def dot.b(+k: Nat, +n: U32, +r: U32, +c: U32, +acc: F32, +x: F32, s: Array<F32>, q: Array<F32> & F32) -> Dot:
  (t, +y) = q
  dot(k, n, (r + 1 : U32), (c + n : U32), (acc + x * y : F32), s, t)

@unsafe
def dot.a(+k: Nat, +n: U32, +r: U32, +c: U32, +acc: F32, t: Array<F32>, q: Array<F32> & F32) -> Dot:
  (s, +x) = q
  dot.b(k, n, r, c, acc, x, s, Array.get(F32, t, c))

# loop rowStop acc r c, k = rowStop - r steps left
@unsafe
def dot(+k: Nat, +n: U32, +r: U32, +c: U32, +acc: F32, s: Array<F32>, t: Array<F32>) -> Dot:
  match k:
    case 0n:
      Dot{s, t, acc}
    case 1n+p:
      dot.a(p, n, r, c, acc, t, Array.get(F32, s, r))

@unsafe
def flat.upd(+k: Nat, +n: U32, +i: U32, +v: F32, s: Array<F32>, t: Array<F32>, q: Array<F32> & F32) -> Mat:
  (o, +old) = q
  flat.go(k, n, (i + 1 : U32), s, t, Array.set(F32, o, i, (v + old : F32)))

def flat.cell(+k: Nat, +n: U32, +i: U32, o: Array<F32>, d: Dot) -> Mat:
  Dot{s, t, +v} = d
  flat.upd(k, n, i, v, s, t, Array.get(F32, o, i))

# loopi i (n * n), k cells left; the output leaf comes back
@unsafe
def flat.go(+k: Nat, +n: U32, +i: U32, s: Array<F32>, t: Array<F32>, o: Array<F32>) -> Mat:
  match k:
    case 0n:
      Leaf{n, o}
    case 1n+p:
      flat.cell(p, n, i, o, dot(U32.to_nat(n), n, (i / n * n : U32), (i % n : U32), 0.0, s, t))

# multiply' (a, b, c): c += a b; the output comes back
# ----------------------------------------------------

type Blk is Type:
  Blk{m1: Mat, m2: Mat, m3: Mat, m4: Mat, c: Mat}

@unsafe
def block(x: Blk) -> Mat:
  Blk{m1, m2, m3, m4, c} = x
  mul(m3, m4, mul(m1, m2, c))

@unsafe
def par4(w: Blk, x: Blk, y: Blk, z: Blk, +n: U32) -> Mat:
  ab cd = par2(w, x) par2(y, z)
  tab.node(n, ab, cd)

@unsafe
def par2(x: Blk, y: Blk) -> Mat & Mat:
  a b = block(x) block(y)
  (a, b)

@unsafe
def mul.node(+n: U32, a11: Mat & Mat, a12: Mat & Mat, a21: Mat & Mat, a22: Mat & Mat, b11: Mat & Mat, b12: Mat & Mat, b21: Mat & Mat, b22: Mat & Mat, c11: Mat, c12: Mat, c21: Mat, c22: Mat) -> Mat:
  (a11x, a11y) = a11
  (a12x, a12y) = a12
  (a21x, a21y) = a21
  (a22x, a22y) = a22
  (b11x, b11y) = b11
  (b12x, b12y) = b12
  (b21x, b21y) = b21
  (b22x, b22y) = b22
  par4(Blk{a11x, b11x, a12x, b21x, c11}, Blk{a11y, b12x, a12y, b22x, c12}, Blk{a21x, b11y, a22x, b21y, c21}, Blk{a21y, b12y, a22y, b22y, c22}, n)

@unsafe
def mul(a: Mat, b: Mat, c: Mat) -> Mat:
  match a b c:
    case Leaf{+n, s} Leaf{_, t} Leaf{_, o}:
      flat.go(U32.to_nat((n * n : U32)), n, 0, s, t, o)
    case Node{+n, a11, a12, a21, a22} Node{_, b11, b12, b21, b22} Node{_, c11, c12, c21, c22}:
      mul.node(n, dup(a11), dup(a12), dup(a21), dup(a22), dup(b11), dup(b12), dup(b21), dup(b22), c11, c12, c21, c22)
    case _ _ c:
      c

# flatten: writeFlatten (result, start, rowskip), par4 over the quadrants
# ----------------------------------------------------------------------

@unsafe
def wleaf.put(+k: Nat, +n: U32, +i: U32, +st: U32, +rs: U32, r: Array<F32>, q: Array<F32> & F32) -> Array<F32>:
  (s, +x) = q
  wleaf(k, n, (i + 1 : U32), st, rs, s, Array.set(F32, r, (st + i / n * rs + i % n : U32), x))

# Array.appi (fn (i, x) => result[start + (i div n) rowskip + i mod n] = x) s
@unsafe
def wleaf(+k: Nat, +n: U32, +i: U32, +st: U32, +rs: U32, s: Array<F32>, r: Array<F32>) -> Array<F32>:
  match k:
    case 0n:
      r
    case 1n+p:
      wleaf.put(p, n, i, st, rs, r, Array.get(F32, s, i))

@unsafe
def wf.two(+s1: U32, +s2: U32, +rs: U32, x: Mat, y: Mat, f: Array<F32> & Array<F32>) -> Array<F32>:
  (r0, r1) = f
  a b = wf(s1, rs, x, r0) wf(s2, rs, y, r1)
  Array.join(F32, a, b)

@unsafe
def wf.four(+st: U32, +h: U32, +rs: U32, a: Mat, b: Mat, c: Mat, d: Mat, f: Array<F32> & Array<F32>) -> Array<F32>:
  (r0, r1) = f
  x y = wf.two(st, (st + h : U32), rs, a, b, Array.fork(F32, r0)) wf.two((st + h * rs : U32), (st + h * (rs + 1) : U32), rs, c, d, Array.fork(F32, r1))
  Array.join(F32, x, y)

@unsafe
def wf(+st: U32, +rs: U32, m: Mat, r: Array<F32>) -> Array<F32>:
  match m:
    case Leaf{+n, s}:
      wleaf(U32.to_nat((n * n : U32)), n, 0, st, rs, s, r)
    case Node{+n, a, b, c, d}:
      wf.four(st, U32.shr(n), rs, a, b, c, d, Array.fork(F32, r))

def sidelength(m: Mat) -> U32:
  match m:
    case Leaf{+n, _}:
      n
    case Node{+n, _, _, _, _}:
      n

# The check: SeqBasis.reduce 1000 andalso true (0, n * n) (closeEnough (r[i], n))
# -------------------------------------------------------------------------------

def close(+x: F32, +y: F32) -> Bool:
  F32.is_le(F32.abs((x - y : F32)), 0.000001)

@unsafe
def chk.put(+k: Nat, +i: U32, +v: F32, +acc: Bool, q: Array<F32> & F32) -> Bool:
  (r, +x) = q
  chk.fold(k, (i + 1 : U32), v, (acc && close(x, v)), r)

# foldl andalso acc (i, i + k)
@unsafe
def chk.fold(+k: Nat, +i: U32, +v: F32, +acc: Bool, r: Array<F32>) -> Bool:
  match k:
    case 0n:
      acc
    case 1n+p:
      chk.put(p, i, v, acc, Array.get(F32, r, i))

@unsafe
def chk.fork(+i: U32, +mid: U32, +j: U32, +m: U32, +v: F32, f: Array<F32> & Array<F32>) -> Bool:
  (r0, r1) = f
  x y = chk(i, mid, m, v, r0) chk(mid, j, m, v, r1)
  x && y

# red over the blocks [i, j) of 1000 of the m cells
@unsafe
def chk.at(one: Bool, +i: U32, +j: U32, +m: U32, +v: F32, r: Array<F32>) -> Bool:
  match one:
    case True{}:
      chk.fold(U32.to_nat((U32.min(((i + 1) * 1000 : U32), m) - i * 1000 : U32)), (i * 1000 : U32), v, True{}, r)
    case False{}:
      chk.fork(i, (i + (j - i) / 2 : U32), j, m, v, Array.fork(F32, r))

@unsafe
def chk(+i: U32, +j: U32, +m: U32, +v: F32, r: Array<F32>) -> Bool:
  chk.at(U32.is_eq((j - i : U32), 1), i, j, m, v, r)

@unsafe
def check.at(small: Bool, +m: U32, +v: F32, r: Array<F32>) -> Bool:
  match small:
    case True{}:
      chk.fold(U32.to_nat(m), 0, v, True{}, r)
    case False{}:
      chk(0, (1 + (m - 1) / 1000 : U32), m, v, r)

def yes(b: Bool) -> String:
  match b:
    case True{}:
      "yes"
    case False{}:
      "no"

@unsafe
def run(+n: U32) -> String:
  +m = (n * n : U32)
  c = mul(tabulate(n, 1.0), tabulate(n, 1.0), tabulate(n, 0.0))
  "generating matrices of sidelength " ++ U32.show(n) ++ "\ncorrect? " ++ yes(check.at(U32.is_le(m, 1000), m, U32.to_f32(n), wf(0, n, c, Array.new(F32, depth(m), 0.0))))

@unsafe
def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(1024n, List.length(&1, String, args)))))
