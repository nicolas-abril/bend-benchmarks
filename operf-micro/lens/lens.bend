# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's lens benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/lens: benchmark.ml and lens.ml),
# its "rect_area" group, the lens spelling; deviations in
# operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports; lens.ml is Alessandro Strada's, MIT,
# LICENSES/operf-micro-lens-MIT).
#
# lens rect_area, lens: for i = 0 .. N - 1, N = 16,000,000 times the number of
# command-line words (1 with no arguments), prepare i (a rect of two points,
# x = 1111 + i, 2222 + i, ..; benchmark.ml's prepare) and computes lens_rect_area r, which reads the four
# coordinates through composed lenses (records of closures); adds the
# areas. Values are U32 (OCaml's int): differences wrap, abs reads the top bit
# as the sign. Prints the count and the total of the areas (mod 2^32).

import Base

type Point is Data:
  Point{x: U32, y: U32}

type Rect is Data:
  Rect{p1: Point, p2: Point}

def prepare(+i: U32) -> Rect:
  Rect{Point{(1111 + i : U32), (2222 + i : U32)}, Point{(3333 + i : U32), (4444 + i : U32)}}

# abs on OCaml's int, the U32 read as signed
def abs.if(+v: U32, neg: Bool) -> U32:
  match neg:
    case True{}:
      (0 - v : U32)
    case False{}:
      v

def abs(+v: U32) -> U32:
  abs.if(v, (v >= 2147483648 : U32))

# lens.ml's t: a getter and a setter (closures, used once each)
type Lens<-A: Data, -B: Data> is Type:
  Lens{get: A -> B, set: B -> A -> A}

# modify l f a = l.set (f (l.get a)) a
def modify(-A: Data, -B: Data, l: Lens<A, B>, f: B -> B, +a: A) -> A:
  Lens{get, set} = l
  set(f(get(a)), a)

# compose l1 l2 = { get = l2.get |- l1.get; set = l1.set |- modify l2 };
# a closure is called at most once, so l2 comes twice (two lenses made by
# the same def): m2 is the one modify gets
def compose(-A: Data, -B: Data, -C: Data, l1: Lens<B, C>, l2: Lens<A, B>, m2: Lens<A, B>) -> Lens<A, C>:
  Lens{g1, s1} = l1
  Lens{g2, s2} = l2
  Lens{a => g1(g2(a)), v => +a => modify(A, B, m2, s1(v), a)}

# l1 |-- l2 = compose l2 l1
def path(-A: Data, -B: Data, -C: Data, l1: Lens<A, B>, m1: Lens<A, B>, l2: Lens<B, C>) -> Lens<A, C>:
  compose(A, B, C, l2, l1, m1)

# r |. l = l.get r
def get(-A: Data, -B: Data, r: A, l: Lens<A, B>) -> B:
  Lens{g, s} = l
  g(r)

def x.get(p: Point) -> U32:
  Point{+x, +y} = p
  x

def x.set(+v: U32, p: Point) -> Point:
  Point{+x, +y} = p
  Point{v, y}

def y.get(p: Point) -> U32:
  Point{+x, +y} = p
  y

def y.set(+v: U32, p: Point) -> Point:
  Point{+x, +y} = p
  Point{x, v}

def p1.get(r: Rect) -> Point:
  Rect{+p1, +p2} = r
  p1

def p1.set(v: Point, r: Rect) -> Rect:
  Rect{+p1, +p2} = r
  Rect{v, p2}

def p2.get(r: Rect) -> Point:
  Rect{+p1, +p2} = r
  p2

def p2.set(v: Point, r: Rect) -> Rect:
  Rect{+p1, +p2} = r
  Rect{p1, v}

# benchmark.ml's x, y, p1 and p2: { get = (fun {x} -> x); set = ... }
def x() -> Lens<Point, U32>:
  Lens{p => x.get(p), v => p => x.set(v, p)}

def y() -> Lens<Point, U32>:
  Lens{p => y.get(p), v => p => y.set(v, p)}

def p1() -> Lens<Rect, Point>:
  Lens{r => p1.get(r), v => r => p1.set(v, r)}

def p2() -> Lens<Rect, Point>:
  Lens{r => p2.get(r), v => r => p2.set(v, r)}

# lens_rect_area r = abs (((r |. (p1 |-- x)) - (r |. (p2 |-- x)))
#   * ((r |. (p1 |-- y)) - (r |. (p2 |-- y))))
def area(+r: Rect) -> U32:
  +x1 = get(Rect, U32, r, path(Rect, Point, U32, p1(), p1(), x()))
  +x2 = get(Rect, U32, r, path(Rect, Point, U32, p2(), p2(), x()))
  +y1 = get(Rect, U32, r, path(Rect, Point, U32, p1(), p1(), y()))
  +y2 = get(Rect, U32, r, path(Rect, Point, U32, p2(), p2(), y()))
  abs(((x1 - x2) * (y1 - y2) : U32))

def N() -> U32:
  16000000

def runs(c: Nat, +i: U32, +total: U32) -> U32:
  match c:
    case 0n:
      total
    case 1n+p:
      runs(p, (i + 1 : U32), (total + area(prepare(i)) : U32))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(U32.to_nat(N()), List.length(&1, String, args))
    IO.print("rects " ++ Nat.show(n) ++ "\ntotal " ++ U32.show(runs(n, 0, 0)))
