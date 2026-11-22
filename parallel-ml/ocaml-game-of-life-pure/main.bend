# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8,
# mpl/bench/ocaml-game-of-life-pure/main.sml (ocaml-game-of-life over
# immutable sequences), with mpllib's PureSeq.tabulateG; deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# ocaml-game-of-life-pure: n = 100 steps (times the number of command-line
# words) of a game of life on a 1024 x 1024 board seeded with
# hash (i * 1024 + j) mod 2. A step tabulates a new board from this one, rows
# in parallel (PureSeq.tabulateG 4), each row sequentially (PureSeq.tabulate,
# whose grain of 5000 exceeds a row); a cell's neighbourhood is the sum of its
# eight neighbours (cells off the board count 0). Prints what main.sml
# prints, then a hash of the PPM image it writes with -output.
#
# A board is a flat row-major array; a step's old and new boards are shared
# between the sides of every fork with Base's @unsafe Array.fork and
# Array.join; each side writes only its own rows of the new board and only
# reads the old one.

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

# The rules
# ---------

def get.at(inside: Bool, +k: U32, g: Array<U32>) -> Array<U32> & U32:
  match inside:
    case True{}:
      g[k]
    case False{}:
      (g, 0)

# get g x y: 0 off the board (the SML's handle _ => 0)
def get(+bs: U32, +x: U32, +y: U32, g: Array<U32>) -> Array<U32> & U32:
  get.at((x < bs : U32) && (y < bs : U32), (x * bs + y : U32), g)

@unsafe
def nb.add(+k: Nat, +x: U32, +y: U32, +bs: U32, +s: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (g, +v) = r
  nb(k, x, y, bs, (s + v : U32), g)

@unsafe
def nb.at(centre: Bool, +p: Nat, +x: U32, +y: U32, +bs: U32, +s: U32, g: Array<U32>) -> Array<U32> & U32:
  match centre:
    case True{}:
      nb(p, x, y, bs, s, g)
    case False{}:
      +q = U32.from_nat(p)
      nb.add(p, x, y, bs, s, get(bs, (x + (q / 3 : U32) - 1 : U32), (y + (q % 3 : U32) - 1 : U32), g))

# neighbourhood g x y: the 3 x 3 square at (x - 1, y - 1) but its centre, the
# k cells left
def nb(+k: Nat, +x: U32, +y: U32, +bs: U32, +s: U32, g: Array<U32>) -> Array<U32> & U32:
  match k:
    case 0n:
      (g, s)
    case 1n+p:
      nb.at(Nat.is_eq(p, 4n), p, x, y, bs, s, g)

def rule(+c: U32, +n: U32) -> U32:
  Bool.to_u32(Bool.pick(Bool, U32.is_eq(c, 1), U32.is_eq(n, 2) || U32.is_eq(n, 3), U32.is_eq(n, 3)))

def next_cell.n(+c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (g, +n) = r
  (g, rule(c, n))

def next_cell.c(+x: U32, +y: U32, +bs: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (g, +c) = r
  next_cell.n(c, nb(9n, x, y, bs, 0, g))

def next_cell(+bs: U32, +x: U32, +y: U32, g: Array<U32>) -> Array<U32> & U32:
  next_cell.c(x, y, bs, g[(x * bs + y : U32)])

# A step
# ------

@unsafe
def row.put(+k: Nat, +x: U32, +y: U32, +bs: U32, ng: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (g, +c) = r
  row(k, x, (y + 1 : U32), bs, g, ng[(x * bs + y : U32)] <- c)

# Util.for (y, bs): row x of the new board
def row(+k: Nat, +x: U32, +y: U32, +bs: U32, g: Array<U32>, ng: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (g, ng)
    case 1n+p:
      row.put(p, x, y, bs, ng, next_cell(bs, x, y, g))

@unsafe
def rows.next(+k: Nat, +x: U32, +bs: U32, r: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (g, ng) = r
  rows(k, (x + 1 : U32), bs, g, ng)

def rows(+k: Nat, +x: U32, +bs: U32, g: Array<U32>, ng: Array<U32>) -> Array<U32> & Array<U32>:
  match k:
    case 0n:
      (g, ng)
    case 1n+p:
      rows.next(p, x, bs, row(U32.to_nat(bs), x, 0, bs, g, ng))

# PureSeq.tabulateG chunk (lo, lo + k) over the rows
@unsafe
def par(+lo: U32, +k: U32, +chunk: U32, +bs: U32, g: Array<U32>, ng: Array<U32>) -> Array<U32> & Array<U32>:
  par.at(U32.is_le(k, chunk), lo, k, chunk, bs, g, ng)

@unsafe
def par.at(small: Bool, +lo: U32, +k: U32, +chunk: U32, +bs: U32, g: Array<U32>, ng: Array<U32>) -> Array<U32> & Array<U32>:
  match small:
    case True{}:
      rows(U32.to_nat(k), lo, bs, g, ng)
    case False{}:
      par.fork(lo, U32.shr(k), k, chunk, bs, Array.fork(U32, g), Array.fork(U32, ng))

@unsafe
def par.fork(+lo: U32, +hf: U32, +k: U32, +chunk: U32, +bs: U32, fg: Array<U32> & Array<U32>, fn: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (g0, g1) = fg
  (n0, n1) = fn
  x y = par(lo, hf, chunk, bs, g0, n0) par((lo + hf : U32), (k - hf : U32), chunk, bs, g1, n1)
  join2(~U32, ~U32, x, y)

def next(r: Array<U32> & Array<U32>) -> Array<U32>:
  (g, ng) = r
  ng

# loop curr remaining
@unsafe
def repeat(+n: Nat, +bs: U32, g: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      g
    case 1n+p:
      repeat(p, bs, next(par(0, bs, U32.max(1, (5000 / bs : U32)), bs, g, Array.new(U32, depth((bs * bs : U32)), 0))))

# Setup and output
# ----------------

def init(+k: Nat, +i: U32, +o: U32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      init(p, (i + 1 : U32), o, a[i] <- (hash((o + i : U32)) % 2 : U32))

def str.hash(s: String, +c: U32) -> U32:
  match s:
    case SNil{}:
      c
    case SCon{Chr{x}, t}:
      str.hash(t, (c * 31 + x : U32))

def px(+c: U32, +b: U32) -> U32:
  (((c * 31 + b : U32) * 31 + b : U32) * 31 + b : U32)

@unsafe
def check.go(+k: Nat, +i: U32, +c: U32, a: Array<U32>) -> U32:
  match k:
    case 0n:
      c
    case 1n+p:
      check.put(p, i, c, a[i])

def check.put(+k: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> U32:
  (a, +x) = r
  check.go(k, (i + 1 : U32), px(c, Bool.pick(U32, U32.is_zero(x), 255, 0)), a)

def report(+n: Nat, +bs: U32, g: Array<U32>) -> String:
  "n_times " ++ Nat.show(n) ++ "\nboard_size " ++ U32.show(bs) ++ "\nuse -output XXX.ppm to see result\nppm " ++ U32.show(check.go(U32.to_nat((bs * bs : U32)), 0, str.hash("P6 " ++ U32.show(bs) ++ " " ++ U32.show(bs) ++ " 255 ", 0), g))

@unsafe
def run(+n: Nat) -> String:
  +bs = {1024 : U32}
  +d = depth((bs * bs : U32))
  +k = U32.to_nat((bs * bs : U32))
  report(n, bs, repeat(n, bs, init(k, 0, 0, Array.new(U32, d, 0))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(100n, List.length(&1, String, args))))
