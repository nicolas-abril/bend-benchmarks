# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8,
# mpl/bench/ocaml-lu-decomp/main.sml (a MaPLe version of the OCaml
# LU_decomposition, ocaml-source.ml); deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# ocaml-lu-decomp: the LU decomposition, without pivoting, of an n x n matrix,
# n = 2048 times the number of command-line words (the harness runs
# -mat_size 1024), entry (i, j) = 1 + 100 (hash (i n + j) mod 1000001) / 10^6.
# lup copies the matrix in parallel (parts of 10,000, parfor 1), then for every
# pivot k eliminates the rows below it in parallel (ForkJoin.parfor 16), each
# row sequentially; L and U are then tabulated in parallel (parfor 10,000).
# Prints mat_size and chunk_size, as main.sml does, then a hash of L and U.
#
# The matrices are flat row-major arrays, shared between the sides of every
# fork with Base's @unsafe Array.fork and Array.join; each side writes only
# its own rows (or slots) and reads the pivot row, which none writes.

import Base

def depth(+n: U32) -> Nat:
  1n+U32.log2((U32.max(n, 2) - 1 : U32))

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

def join2(~T: Type, ~U: Type, l: Array<T> & Array<U>, r: Array<T> & Array<U>) -> Array<T> & Array<U>:
  (la, lb) = l
  (ra, rb) = r
  (Array.join(T, la, ra), Array.join(U, lb, rb))

# The input
# ---------

# randReal bound seed
def rand(+bound: F32, +seed: U32) -> F32:
  (bound * (U32.to_f32((hash(seed) % 1000001 : U32)) / 1000000.0 : F32) : F32)

# create (fn (i, j) => 1.0 + randReal 100.0 (i * mat_size + j)), sequential
def create(+k: Nat, +i: U32, a: Array<F32>) -> Array<F32>:
  match k:
    case 0n:
      a
    case 1n+p:
      create(p, (i + 1 : U32), Array.set(F32, a, i, (1.0 + rand(100.0, i) : F32)))

# parallel_copy
# -------------

@unsafe
def copy.put(+k: Nat, +j: U32, b: Array<F32>, r: Array<F32> & F32) -> Array<F32> & Array<F32>:
  (a, +x) = r
  copy.go(k, (j + 1 : U32), a, Array.set(F32, b, j, x))

def copy.go(+k: Nat, +j: U32, a: Array<F32>, b: Array<F32>) -> Array<F32> & Array<F32>:
  match k:
    case 0n:
      (a, b)
    case 1n+p:
      copy.put(p, j, b, Array.get(F32, a, j))

# copy_part a b i
def copy_part(+i: U32, +n: U32, a: Array<F32>, b: Array<F32>) -> Array<F32> & Array<F32>:
  +s = (i * 10000 : U32)
  copy.go(U32.to_nat((U32.min(n, ((i + 1) * 10000 : U32)) - s : U32)), s, a, b)

# ForkJoin.parfor 1 (lo, lo + k) (copy_part a b)
@unsafe
def copies(+lo: U32, +k: U32, +n: U32, a: Array<F32>, b: Array<F32>) -> Array<F32> & Array<F32>:
  copies.at(U32.is_le(k, 1), lo, k, n, a, b)

@unsafe
def copies.at(small: Bool, +lo: U32, +k: U32, +n: U32, a: Array<F32>, b: Array<F32>) -> Array<F32> & Array<F32>:
  match small:
    case True{}:
      copies.one(U32.is_zero(k), lo, n, a, b)
    case False{}:
      copies.fork(lo, U32.shr(k), k, n, Array.fork(F32, a), Array.fork(F32, b))

def copies.one(none: Bool, +lo: U32, +n: U32, a: Array<F32>, b: Array<F32>) -> Array<F32> & Array<F32>:
  match none:
    case True{}:
      (a, b)
    case False{}:
      copy_part(lo, n, a, b)

@unsafe
def copies.fork(+lo: U32, +hf: U32, +k: U32, +n: U32, fa: Array<F32> & Array<F32>, fb: Array<F32> & Array<F32>) -> Array<F32> & Array<F32>:
  (a0, a1) = fa
  (b0, b1) = fb
  x y = copies(lo, hf, n, a0, b0) copies((lo + hf : U32), (k - hf : U32), n, a1, b1)
  join2(~F32, ~F32, x, y)

def parallel_copy.done(r: Array<F32> & Array<F32>) -> Array<F32>:
  (a, b) = r
  b

@unsafe
def parallel_copy(+n: U32, a: Array<F32>) -> Array<F32>:
  parallel_copy.done(copies(0, ((n + 9999 : U32) / 10000 : U32), n, a, Array.new(F32, depth(n), 0.0)))

# lup
# ---

@unsafe
def col.b(+k: Nat, +o: U32, +ok: U32, +col: U32, +factor: F32, +x: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +y) = r
  cols(k, o, ok, (col + 1 : U32), factor, Array.set(F32, a, (o + col : U32), (x - (factor * y : F32) : F32)))

def col.a(+k: Nat, +o: U32, +ok: U32, +col: U32, +factor: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +x) = r
  col.b(k, o, ok, col, factor, x, Array.get(F32, a, (ok + col : U32)))

# Util.for (col, n): set a row col (get a row col - factor * get a k col);
# o and ok are the offsets of the row and of row k
def cols(+k: Nat, +o: U32, +ok: U32, +col: U32, +factor: F32, a: Array<F32>) -> Array<F32>:
  match k:
    case 0n:
      a
    case 1n+p:
      col.a(p, o, ok, col, factor, Array.get(F32, a, (o + col : U32)))

def row.f(+k: U32, +n: U32, +o: U32, +x: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +p) = r
  +factor = (x / p : F32)
  Array.set(F32, cols(U32.to_nat((n - k - 1 : U32)), o, (k * n : U32), (k + 1 : U32), factor, a), (o + k : U32), factor)

def row.x(+k: U32, +n: U32, +o: U32, r: Array<F32> & F32) -> Array<F32>:
  (a, +x) = r
  row.f(k, n, o, x, Array.get(F32, a, (k * n + k : U32)))

# one row below pivot k
def row(+k: U32, +n: U32, +r: U32, a: Array<F32>) -> Array<F32>:
  row.x(k, n, (r * n : U32), Array.get(F32, a, (r * n + k : U32)))

def rows(+m: Nat, +k: U32, +n: U32, +r: U32, a: Array<F32>) -> Array<F32>:
  match m:
    case 0n:
      a
    case 1n+p:
      rows(p, k, n, (r + 1 : U32), row(k, n, r, a))

# ForkJoin.parfor 16 (lo, lo + m) of the rows below pivot k
@unsafe
def elim(+lo: U32, +m: U32, +k: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  elim.at(U32.is_le(m, 16), lo, m, k, n, a)

@unsafe
def elim.at(small: Bool, +lo: U32, +m: U32, +k: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match small:
    case True{}:
      rows(U32.to_nat(m), k, n, lo, a)
    case False{}:
      elim.fork(lo, U32.shr(m), m, k, n, Array.fork(F32, a))

@unsafe
def elim.fork(+lo: U32, +hf: U32, +m: U32, +k: U32, +n: U32, f: Array<F32> & Array<F32>) -> Array<F32>:
  (a0, a1) = f
  x y = elim(lo, hf, k, n, a0) elim((lo + hf : U32), (m - hf : U32), k, n, a1)
  Array.join(F32, x, y)

# Util.for (k, mat_size - 1)
@unsafe
def pivots(+m: Nat, +k: U32, +n: U32, a: Array<F32>) -> Array<F32>:
  match m:
    case 0n:
      a
    case 1n+p:
      pivots(p, (k + 1 : U32), n, elim((k + 1 : U32), (n - k - 1 : U32), k, n, a))

@unsafe
def lup(+n: U32, a0: Array<F32>) -> Array<F32>:
  pivots(U32.to_nat((n - 1 : U32)), 0, n, parallel_copy((n * n : U32), a0))

# L and U
# -------

def lu.pick(lower: Bool, gt: Bool, eq: Bool, le: Bool, +x: F32) -> F32:
  match lower:
    case True{}:
      Bool.pick(F32, gt, x, Bool.pick(F32, eq, 1.0, 0.0))
    case False{}:
      Bool.pick(F32, le, x, 0.0)

def lu.at(+lower: Bool, +i: U32, +j: U32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +x) = r
  (a, lu.pick(lower, (i > j : U32), U32.is_eq(i, j), (i <= j : U32), x))

@unsafe
def lu.put(+k: Nat, +lower: Bool, +n: U32, +i: U32, out: Array<F32>, r: Array<F32> & F32) -> Array<F32> & Array<F32>:
  (a, +x) = r
  lu.leaf(k, lower, n, (i + 1 : U32), a, Array.set(F32, out, i, x))

def lu.leaf(+k: Nat, +lower: Bool, +n: U32, +i: U32, a: Array<F32>, out: Array<F32>) -> Array<F32> & Array<F32>:
  match k:
    case 0n:
      (a, out)
    case 1n+p:
      lu.put(p, lower, n, i, out, lu.at(lower, (i / n : U32), (i % n : U32), Array.get(F32, a, i)))

# parallel_create (L when lower, else U): ForkJoin.parfor 10000 (lo, lo + m)
@unsafe
def create.par(+lo: U32, +m: U32, +lower: Bool, +n: U32, a: Array<F32>, out: Array<F32>) -> Array<F32> & Array<F32>:
  create.par.at(U32.is_le(m, 10000), lo, m, lower, n, a, out)

@unsafe
def create.par.at(small: Bool, +lo: U32, +m: U32, +lower: Bool, +n: U32, a: Array<F32>, out: Array<F32>) -> Array<F32> & Array<F32>:
  match small:
    case True{}:
      lu.leaf(U32.to_nat(m), lower, n, lo, a, out)
    case False{}:
      create.par.fork(lo, U32.shr(m), m, lower, n, Array.fork(F32, a), Array.fork(F32, out))

@unsafe
def create.par.fork(+lo: U32, +hf: U32, +m: U32, +lower: Bool, +n: U32, fa: Array<F32> & Array<F32>, fo: Array<F32> & Array<F32>) -> Array<F32> & Array<F32>:
  (a0, a1) = fa
  (o0, o1) = fo
  x y = create.par(lo, hf, lower, n, a0, o0) create.par((lo + hf : U32), (m - hf : U32), lower, n, a1, o1)
  join2(~F32, ~F32, x, y)

# Output
# ------

@unsafe
def check.go(+k: Nat, +i: U32, +c: U32, a: Array<F32>) -> U32:
  match k:
    case 0n:
      c
    case 1n+p:
      check.put(p, i, c, Array.get(F32, a, i))

def check.put(+k: Nat, +i: U32, +c: U32, r: Array<F32> & F32) -> U32:
  (a, +x) = r
  check.go(k, (i + 1 : U32), (c * 31 + F32.bits(x) : U32), a)

@unsafe
def check.u(+n: U32, +c: U32, r: Array<F32> & Array<F32>) -> U32:
  (lu, u) = r
  check.go(U32.to_nat((n * n : U32)), 0, c, u)

@unsafe
def extract(+n: U32, r: Array<F32> & Array<F32>) -> U32:
  (lu, l) = r
  check.u(n, check.go(U32.to_nat((n * n : U32)), 0, 0, l), create.par(0, (n * n : U32), False{}, n, lu, Array.new(F32, depth((n * n : U32)), 0.0)))

@unsafe
def run(+n: U32) -> String:
  lu = lup(n, create(U32.to_nat((n * n : U32)), 0, Array.new(F32, depth((n * n : U32)), 0.0)))
  "mat_size " ++ U32.show(n) ++ "\nchunk_size 16\ncheck " ++ U32.show(extract(n, create.par(0, (n * n : U32), True{}, n, lu, Array.new(F32, depth((n * n : U32)), 0.0))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(2048n, List.length(&1, String, args)))))
