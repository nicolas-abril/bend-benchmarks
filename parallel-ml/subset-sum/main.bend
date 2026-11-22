# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/subset-sum/main.sml,
# SubsetSumTiled.sml (the default -impl tiled) and BoolTable2D.sml;
# deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# subset-sum: decides whether a sub-bag of main.sml's bag of 30 positive
# integers sums to the goal, and finds one, with a table of (31 x goal + 1)
# booleans: cell (i, j) says whether a sub-bag of bag[i ..] sums to j, from
# row i + 1. The bag and goal are main.sml's defaults, the largest element
# (10,000,000) times the number of command-line words, and the goal that
# element plus 10,021 (10,010,021; the table is 310 million cells). BoolTable2D.new clears the table with a parallel loop (grain 1000).
# SubsetSumTiled's do_tile fills a tile of rows [il, ih) and columns [jl, jh):
# a tile of at most 1000 cells row by row, from the bottom; a one-row tile with
# a parallel loop over its columns; a one-column tile from the bottom; else it
# fills the bottom-left quarter, then the top-left and bottom-right quarters
# in parallel, then the top-right one. reconstruct_path then walks the table
# from (0, goal). Prints main.sml's lines: the bag, the goal, the flag, the
# impl and the result.
#
# The table and the bag are arrays shared through Base's @unsafe
# Array.fork/join, every lane writing only its own tile.

import Base

# Fork-join kit
# -------------

def depth(+n: U32) -> Nat:
  1n+U32.log2((n - 1 : U32))

# k(a, b) of a pair (a, b)
def pair.go(-A: Type, -B: Type, -R: Type, p: A & B, k: A -> B -> R) -> R:
  (a, b) = p
  k(a, b)

# ForkJoin.parfor g (i, j): halves down to ranges of at most g; body(e, lo, hi)
# runs one range; small says whether (i, j) is one
@unsafe
def pfor.go(~T: Type, ~E: Data, ~split: T -> T & T, ~join: T -> T -> T, ~body: @+e:E -> @+lo:U32 -> @+hi:U32 -> T -> T, small: Bool, +e: E, +g: U32, +i: U32, +j: U32, s: T) -> T:
  match small:
    case True{}:
      body(e, i, j, s)
    case False{}:
      +mid = (i + U32.shr((j - i : U32)) : U32)
      +sl = U32.is_le((mid - i : U32), g)
      +sr = U32.is_le((j - mid : U32), g)
      pair.go(T, T, T, split(s), a => b => (
        l r = pfor.go(T, E, split, join, body, sl, e, g, i, mid, a) pfor.go(T, E, split, join, body, sr, e, g, mid, j, b)
        join(l, r)))

@unsafe
def pfor(~T: Type, ~E: Data, ~split: T -> T & T, ~join: T -> T -> T, ~body: @+e:E -> @+lo:U32 -> @+hi:U32 -> T -> T, +e: E, +g: U32, +i: U32, +j: U32, s: T) -> T:
  pfor.go(~T, ~E, ~split, ~join, ~body, U32.is_le((j - i : U32), g), e, g, i, j, s)

# Shared arrays
# -------------

def a.split(a: Array<U32>) -> Array<U32> & Array<U32>:
  Array.fork(U32, a)

def a.join(a: Array<U32>, b: Array<U32>) -> Array<U32>:
  Array.join(U32, a, b)

# the table t and the bag b
type TB is Type:
  TB{t: Array<U32>, b: Array<U32>}

def tb.mk(x: Array<U32> & Array<U32>, y: Array<U32> & Array<U32>) -> TB & TB:
  (x0, x1) = x
  (y0, y1) = y
  (TB{x0, y0}, TB{x1, y1})

def tb.split(s: TB) -> TB & TB:
  TB{t, b} = s
  tb.mk(Array.fork(U32, t), Array.fork(U32, b))

def tb.join(l: TB, r: TB) -> TB:
  TB{t0, b0} = l
  TB{t1, b1} = r
  TB{Array.join(U32, t0, t1), Array.join(U32, b0, b1)}

# The bag: main.sml's default, its largest element scaled
# -------------------------------------------------------

def bag.list(+big: U32) -> List<U32>:
  [1, 5, 1, 3, 3, 10, 1, 5, 1, 3, 9, 1, 100, 5, 2, 3, 10, 1, 8, 8, 8, 8, 1, 3, 2, 1, 5, 10, big, 10000]

def bag.fill(xs: List<U32>, +i: U32, a: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      a
    case Con{+x, rest}:
      bag.fill(rest, (i + 1 : U32), a[i] <- x)

def show.list(xs: List<U32>, sep: String) -> String:
  match xs:
    case Nil{}:
      ""
    case Con{+x, rest}:
      sep ++ U32.show(x) ++ show.list(rest, ",")

# BoolTable2D.new: parfor 1000 (0, rows * cols) (fn i => data[i] := 0)
# ---------------------------------------------------------------------

def clear.loop(+k: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      clear.loop(p, (i + 1 : U32), a[i] <- 0)

def clear.body(+e: U32, +lo: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  clear.loop(U32.to_nat((hi - lo : U32)), lo, a)

# do_node over a stretch of one row
# ---------------------------------

# The table is row-major with w = goal + 1 columns: cell (i, j) at i w + j.
# Row i < n, c cells from column j (cell o + j, the row below from o + w):
# j = 0: true; bag[i] = x > j: (i + 1, j); else (i + 1, j) orelse (i + 1, j - x).

@unsafe
def row.or(+c: Nat, +w: U32, +x: U32, +o: U32, +j: U32, r: Array<U32> & U32) -> Array<U32>:
  (t, +v) = r
  row.put(c, w, x, o, j, U32.is_eq(v, 1), t)

@unsafe
def row.put(+c: Nat, +w: U32, +x: U32, +o: U32, +j: U32, yes: Bool, t: Array<U32>) -> Array<U32>:
  match yes:
    case True{}:
      row.loop(c, w, x, o, (j + 1 : U32), t[(o + j : U32)] <- 1)
    case False{}:
      row.set(c, w, x, o, j, t[(o + w + j - x : U32)])

@unsafe
def row.set(+c: Nat, +w: U32, +x: U32, +o: U32, +j: U32, r: Array<U32> & U32) -> Array<U32>:
  (t, +v) = r
  row.loop(c, w, x, o, (j + 1 : U32), t[(o + j : U32)] <- v)

@unsafe
def row.cell(+c: Nat, z: Bool, lt: Bool, +w: U32, +x: U32, +o: U32, +j: U32, t: Array<U32>) -> Array<U32>:
  match z:
    case True{}:
      row.loop(c, w, x, o, (j + 1 : U32), t[(o + j : U32)] <- 1)
    case False{}:
      match lt:
        case True{}:
          row.set(c, w, x, o, j, t[(o + w + j : U32)])
        case False{}:
          row.or(c, w, x, o, j, t[(o + w + j : U32)])

@unsafe
def row.loop(+c: Nat, +w: U32, +x: U32, +o: U32, +j: U32, t: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      t
    case 1n+p:
      row.cell(p, U32.is_zero(j), U32.is_lt(j, x), w, x, o, j, t)

# Row n (i >= n): true at j = 0, else false
def last.loop(+c: Nat, +o: U32, +j: U32, t: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      t
    case 1n+p:
      last.loop(p, o, (j + 1 : U32), t[(o + j : U32)] <- Bool.to_u32(U32.is_zero(j)))

# row i over columns [jl, jh) with bag[i] read (x)
def row.go(last: Bool, +w: U32, +i: U32, +jl: U32, +jh: U32, t: Array<U32>, +x: U32) -> Array<U32>:
  match last:
    case True{}:
      last.loop(U32.to_nat((jh - jl : U32)), (i * w : U32), jl, t)
    case False{}:
      row.loop(U32.to_nat((jh - jl : U32)), w, x, (i * w : U32), jl, t)

# The problem: the bag size n and the row width w = goal + 1
type P is Data:
  P{n: U32, w: U32}

def row.at(+p: P, +i: U32, +jl: U32, +jh: U32, t: Array<U32>, r: Array<U32> & U32) -> TB:
  match p:
    case P{+n, +w}:
      (b, +x) = r
      TB{row.go(U32.is_ge(i, n), w, i, jl, jh, t, x), b}

# do_node (i, j) for j in [jl, jh)
def row(+p: P, +i: U32, +jl: U32, +jh: U32, s: TB) -> TB:
  TB{t, b} = s
  row.at(p, i, jl, jh, t, b[i])

# rows [il, il + k) from the top row il + k - 1 down (Util.forBackwards)
def rows.back(+k: Nat, +p: P, +il: U32, +jl: U32, +jh: U32, s: TB) -> TB:
  match k:
    case 0n:
      s
    case 1n+q:
      rows.back(q, p, il, jl, jh, row(p, (il + U32.from_nat(q) : U32), jl, jh, s))

# ForkJoin.parform (jl, jh) (fn j => do_node (i, j)): the row i and the problem
type R is Data:
  R{p: P, i: U32}

def row.body(+e: R, +lo: U32, +hi: U32, s: TB) -> TB:
  match e:
    case R{+p, +i}:
      row(p, i, lo, hi, s)

# do_tile
# -------

def tb.go(-A: Type, s: TB & TB, k: TB -> TB -> A) -> A:
  (a, b) = s
  k(a, b)

@unsafe
def tile.quads(+p: P, +il: U32, +im: U32, +ih: U32, +jl: U32, +jm: U32, +jh: U32, s: TB) -> TB:
  tile(p, il, im, jm, jh, tb.go(TB, tb.split(tile(p, im, ih, jl, jm, s)), a => b => (
    x y = tile(p, il, im, jl, jm, a) tile(p, im, ih, jm, jh, b)
    tb.join(x, y))))

@unsafe
def tile.col(one: Bool, +p: P, +il: U32, +ih: U32, +jl: U32, +jh: U32, s: TB) -> TB:
  match one:
    case True{}:
      rows.back(U32.to_nat((ih - il : U32)), p, il, jl, jh, s)
    case False{}:
      tile.quads(p, il, (il + (ih - il) / 2 : U32), ih, jl, (jl + (jh - jl) / 2 : U32), jh, s)

@unsafe
def tile.row(one: Bool, +p: P, +il: U32, +ih: U32, +jl: U32, +jh: U32, s: TB) -> TB:
  match one:
    case True{}:
      pfor(~TB, ~R, ~tb.split, ~tb.join, ~row.body, R{p, il}, 1000, jl, jh, s)
    case False{}:
      tile.col(U32.is_eq((jh - jl : U32), 1), p, il, ih, jl, jh, s)

@unsafe
def tile.small(small: Bool, +p: P, +il: U32, +ih: U32, +jl: U32, +jh: U32, s: TB) -> TB:
  match small:
    case True{}:
      rows.back(U32.to_nat((ih - il : U32)), p, il, jl, jh, s)
    case False{}:
      tile.row(U32.is_eq((ih - il : U32), 1), p, il, ih, jl, jh, s)

@unsafe
def tile(+p: P, +il: U32, +ih: U32, +jl: U32, +jh: U32, s: TB) -> TB:
  tile.small(U32.is_le(((ih - il) * (jh - jl) : U32), 1000), p, il, ih, jl, jh, s)

# reconstruct_path
# ----------------

def path.show(acc: List<U32>) -> String:
  "SOME <" ++ show.list(List.reverse(&1, U32, acc), "") ++ ">"

@unsafe
def path.pick(skip: Bool, +w: U32, +i: U32, +j: U32, +x: U32, acc: List<U32>, t: Array<U32>, b: Array<U32>) -> String:
  match skip:
    case True{}:
      path(w, (i + 1 : U32), j, acc, t, b)
    case False{}:
      path(w, (i + 1 : U32), (j - x : U32), x <> acc, t, b)

@unsafe
def path.get(+w: U32, +i: U32, +j: U32, +x: U32, acc: List<U32>, b: Array<U32>, r: Array<U32> & U32) -> String:
  (t, +v) = r
  path.pick(U32.is_eq(v, 1), w, i, j, x, acc, t, b)

@unsafe
def path.x(+w: U32, +i: U32, +j: U32, acc: List<U32>, t: Array<U32>, r: Array<U32> & U32) -> String:
  (b, +x) = r
  path.get(w, i, j, x, acc, b, t[((i + 1) * w + j : U32)])

@unsafe
def path.at(done: Bool, +w: U32, +i: U32, +j: U32, acc: List<U32>, t: Array<U32>, b: Array<U32>) -> String:
  match done:
    case True{}:
      path.show(acc)
    case False{}:
      path.x(w, i, j, acc, t, b[i])

@unsafe
def path(+w: U32, +i: U32, +j: U32, acc: List<U32>, t: Array<U32>, b: Array<U32>) -> String:
  path.at(U32.is_zero(j), w, i, j, acc, t, b)

@unsafe
def result.at(+w: U32, +goal: U32, b: Array<U32>, r: Array<U32> & U32) -> String:
  (t, +v) = r
  result.pick(U32.is_eq(v, 1), w, goal, t, b)

@unsafe
def result.pick(found: Bool, +w: U32, +goal: U32, t: Array<U32>, b: Array<U32>) -> String:
  match found:
    case True{}:
      path(w, 0, goal, [], t, b)
    case False{}:
      "NONE"

@unsafe
def result(+w: U32, +goal: U32, s: TB) -> String:
  TB{t, b} = s
  result.at(w, goal, b, t[goal])

# Main
# ----

@unsafe
def run(+big: U32) -> String:
  +goal = (big + 10021 : U32)
  +n = {30 : U32}
  +w = (goal + 1 : U32)
  +cells = ((n + 1) * w : U32)
  +p = {P{n, w} : P}
  "bag  " ++ show.list(bag.list(big), "") ++ "\ngoal " ++ U32.show(goal) ++ "\nunsafe_skip_table_set? no\nimpl tiled\nresult " ++ result(w, goal, tile(p, 0, (n + 1 : U32), 0, w, TB{pfor(~Array<U32>, ~U32, ~a.split, ~a.join, ~clear.body, 0, 1000, 0, cells, Array.new(U32, depth(cells), 0)), bag.fill(bag.list(big), 0, Array.new(U32, 5n, 0))}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(Nat.mul(10000000n, List.length(&1, String, args)))))
