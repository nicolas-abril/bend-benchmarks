# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's hamming benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/hamming/hamming.ml, from OCaml's
# test suite); deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/this-repo-MIT); the program it ports is INRIA's,
# under the Q Public License 1.0 (LICENSES/ocaml-QPL-1.0).
#
# hamming: the Hamming numbers (2^i 3^j 5^k) in order, as hamming.ml's lazy
# streams make them: hamming = 1 :: merge ham2 (merge ham3 ham5), ham_k =
# map (k *) hamming, merge dropping equal heads. Bend has no lazy values, so
# the streams are the strict structure they evaluate to: the numbers made so
# far in an array, ham2, ham3 and ham5 as positions in it with their mapped
# heads, and the inner merge's head; each step makes the next number with
# the same comparisons and multiplications, in the same order. A number is
# five base-10^8 limbs (hamming.ml rolls its own 37-digit numbers from two
# Int64s). A run makes the first 20,001 numbers (hamming.ml's run 20000 and
# the head it hands back) and adds the low 8 digits of the last; RUNS = 4,000
# times the number of command-line words (1 with no arguments). Prints the
# runs, that total, and the 100 numbers after the first 20,000 (hamming.ml's
# check string).

import Base

# a number: five base-10^8 limbs, a the lowest
type Num is Data:
  Num{a: U32, b: U32, c: U32, d: U32, e: U32}

def B() -> U32:
  100000000

# mul n p = n * p, carrying limb to limb
def Num.mul(+k: U32, x: Num) -> Num:
  Num{+a, +b, +c, +d, +e} = x
  +ra = (k * a : U32)
  +rb = (k * b + ra / B() : U32)
  +rc = (k * c + rb / B() : U32)
  +rd = (k * d + rc / B() : U32)
  Num{(ra % B() : U32), (rb % B() : U32), (rc % B() : U32), (rd % B() : U32), (k * e + rd / B() : U32)}

def Cmp.then(o: Cmp, next: Cmp) -> Cmp:
  match o:
    case EQ{}:
      next
    case LT{}:
      LT{}
    case GT{}:
      GT{}

# cmp: the higher limbs first
def Num.cmp(x: Num, y: Num) -> Cmp:
  Num{+a, +b, +c, +d, +e} = x
  Num{+p, +q, +r, +s, +t} = y
  Cmp.then(U32.cmp(e, t), Cmp.then(U32.cmp(d, s), Cmp.then(U32.cmp(c, r),
    Cmp.then(U32.cmp(b, q), U32.cmp(a, p)))))

# the made numbers: number i at a[8 i .. 8 i + 4]
def store(a: Array<U32>, +i: U32, x: Num) -> Array<U32>:
  Num{+p, +q, +r, +s, +t} = x
  +j = (i * 8 : U32)
  Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, Array.set(U32, a,
    j, p), (j + 1 : U32), q), (j + 2 : U32), r), (j + 3 : U32), s), (j + 4 : U32), t)

def load.e(+j: U32, +p: U32, +q: U32, +r: U32, +s: U32, x: Array<U32> & U32) -> Array<U32> & Num:
  (a, +t) = x
  (a, Num{p, q, r, s, t})

def load.d(+j: U32, +p: U32, +q: U32, +r: U32, x: Array<U32> & U32) -> Array<U32> & Num:
  (a, +s) = x
  load.e(j, p, q, r, s, Array.get(U32, a, (j + 4 : U32)))

def load.c(+j: U32, +p: U32, +q: U32, x: Array<U32> & U32) -> Array<U32> & Num:
  (a, +r) = x
  load.d(j, p, q, r, Array.get(U32, a, (j + 3 : U32)))

def load.b(+j: U32, +p: U32, x: Array<U32> & U32) -> Array<U32> & Num:
  (a, +q) = x
  load.c(j, p, q, Array.get(U32, a, (j + 2 : U32)))

def load.a(+j: U32, x: Array<U32> & U32) -> Array<U32> & Num:
  (a, +p) = x
  load.b(j, p, Array.get(U32, a, (j + 1 : U32)))

def load(a: Array<U32>, +i: U32) -> Array<U32> & Num:
  load.a((i * 8 : U32), Array.get(U32, a, (i * 8 : U32)))

# which input streams the inner merge's head came from
type Which is Data:
  W3{}
  W5{}
  WB{}

# the streams: the made numbers h (n of them); ham2, ham3, ham5 at positions
# i2, i3, i5 of hamming with their heads c2, c3, c5; the inner merge
# (merge ham3 ham5) with its head m, taken from w
type St is Type:
  St{h: Array<U32>, n: U32, i2: U32, i3: U32, i5: U32, c2: Num, c3: Num, c5: Num, m: Num, w: Which}

# the inner merge's head: merge cmp ham3 ham5
def head.of(h: Array<U32>, +n: U32, +i2: U32, +i3: U32, +i5: U32, +c2: Num, +c3: Num, +c5: Num, o: Cmp) -> St:
  match o:
    case EQ{}:
      St{h, n, i2, i3, i5, c2, c3, c5, c3, WB{}}
    case LT{}:
      St{h, n, i2, i3, i5, c2, c3, c5, c3, W3{}}
    case GT{}:
      St{h, n, i2, i3, i5, c2, c3, c5, c5, W5{}}

def head(st: St) -> St:
  St{h, +n, +i2, +i3, +i5, +c2, +c3, +c5, +m, +w} = st
  head.of(h, n, i2, i3, i5, c2, c3, c5, Num.cmp(c3, c5))

# ham_k moves on: its next head is k times the next number of hamming
def got3(+n: U32, +i2: U32, +i3: U32, +i5: U32, +c2: Num, +c5: Num, +m: Num, +w: Which, r: Array<U32> & Num) -> St:
  (h, +x) = r
  St{h, n, i2, i3, i5, c2, Num.mul(3, x), c5, m, w}

def adv3(st: St) -> St:
  St{h, +n, +i2, +i3, +i5, +c2, +c3, +c5, +m, +w} = st
  got3(n, i2, (i3 + 1 : U32), i5, c2, c5, m, w, load(h, (i3 + 1 : U32)))

def got5(+n: U32, +i2: U32, +i3: U32, +i5: U32, +c2: Num, +c3: Num, +m: Num, +w: Which, r: Array<U32> & Num) -> St:
  (h, +x) = r
  St{h, n, i2, i3, i5, c2, c3, Num.mul(5, x), m, w}

def adv5(st: St) -> St:
  St{h, +n, +i2, +i3, +i5, +c2, +c3, +c5, +m, +w} = st
  got5(n, i2, i3, (i5 + 1 : U32), c2, c3, m, w, load(h, (i5 + 1 : U32)))

def got2(+n: U32, +i2: U32, +i3: U32, +i5: U32, +c3: Num, +c5: Num, +m: Num, +w: Which, r: Array<U32> & Num) -> St:
  (h, +x) = r
  St{h, n, i2, i3, i5, Num.mul(2, x), c3, c5, m, w}

def adv2(st: St) -> St:
  St{h, +n, +i2, +i3, +i5, +c2, +c3, +c5, +m, +w} = st
  got2(n, (i2 + 1 : U32), i3, i5, c3, c5, m, w, load(h, (i2 + 1 : U32)))

# the inner merge moves on: the streams its head came from, then its new head
def inner.of(st: St, w: Which) -> St:
  match w:
    case W3{}:
      head(adv3(st))
    case W5{}:
      head(adv5(st))
    case WB{}:
      head(adv5(adv3(st)))

def inner(st: St) -> St:
  St{h, +n, +i2, +i3, +i5, +c2, +c3, +c5, +m, +w} = st
  inner.of(St{h, n, i2, i3, i5, c2, c3, c5, m, w}, w)

# put x as number n
def emit(st: St, x: Num) -> St:
  St{h, +n, +i2, +i3, +i5, +c2, +c3, +c5, +m, +w} = st
  St{store(h, n, x), (n + 1 : U32), i2, i3, i5, c2, c3, c5, m, w}

# merge cmp ham2 (inner merge), one step
def step.of(st: St, +c2: Num, +m: Num, o: Cmp) -> St:
  match o:
    case EQ{}:
      inner(adv2(emit(st, c2)))
    case LT{}:
      adv2(emit(st, c2))
    case GT{}:
      inner(emit(st, m))

def step(st: St) -> St:
  St{h, +n, +i2, +i3, +i5, +c2, +c3, +c5, +m, +w} = st
  step.of(St{h, n, i2, i3, i5, c2, c3, c5, m, w}, c2, m, Num.cmp(c2, m))

def steps(c: Nat, st: St) -> St:
  match c:
    case 0n:
      st
    case 1n+p:
      steps(p, step(st))

def one() -> Num:
  Num{1, 0, 0, 0, 0}

# make_hamming, then the first c + 1 numbers
def make(c: Nat, h: Array<U32>) -> St:
  steps(c, head(St{store(h, 0, one()), 1, 0, 0, 0, Num.mul(2, one()), Num.mul(3, one()),
    Num.mul(5, one()), one(), W3{}}))

def low(r: Array<U32> & Num) -> Array<U32> & U32:
  (h, x) = r
  Num{+a, +b, +c, +d, +e} = x
  (h, a)

def run.got(+total: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (h, +a) = r
  (h, (total + a : U32))

# a run's result: the low limb of number 20,000, added to the total
def run(+total: U32, st: St) -> Array<U32> & U32:
  St{h, +n, +i2, +i3, +i5, +c2, +c3, +c5, +m, +w} = st
  run.got(total, low(load(h, 20000)))

def runs(c: Nat, r: Array<U32> & U32) -> Array<U32> & U32:
  match c:
    case 0n:
      r
    case 1n+p:
      (h, +t) = r
      runs(p, run(t, make(20000n, h)))

# 8 digits, with leading zeros
def d8(k: Nat, +x: U32, acc: String) -> String:
  match k:
    case 0n:
      acc
    case 1n+p:
      d8(p, (x / 10 : U32), SCon{Char.from_u32((48 + x % 10 : U32)), acc})

def digits8(+x: U32) -> String:
  d8(8n, x, "")

# hamming.ml's pr: the top nonzero limb with no leading zeros, then the
# lower ones with them
def show1(+b: U32, +a: U32, z: Bool) -> String:
  match z:
    case True{}:
      U32.show(a)
    case False{}:
      U32.show(b) ++ digits8(a)

def show2(+c: U32, +b: U32, +a: U32, z: Bool) -> String:
  match z:
    case True{}:
      show1(b, a, U32.is_zero(b))
    case False{}:
      U32.show(c) ++ digits8(b) ++ digits8(a)

def show3(+d: U32, +c: U32, +b: U32, +a: U32, z: Bool) -> String:
  match z:
    case True{}:
      show2(c, b, a, U32.is_zero(c))
    case False{}:
      U32.show(d) ++ digits8(c) ++ digits8(b) ++ digits8(a)

def show4(+e: U32, +d: U32, +c: U32, +b: U32, +a: U32, z: Bool) -> String:
  match z:
    case True{}:
      show3(d, c, b, a, U32.is_zero(d))
    case False{}:
      U32.show(e) ++ digits8(d) ++ digits8(c) ++ digits8(b) ++ digits8(a)

def Num.show(x: Num) -> String:
  Num{+a, +b, +c, +d, +e} = x
  show4(e, d, c, b, a, U32.is_zero(e))

# the c numbers from i, one a line
def out(c: Nat, +i: U32, r: Array<U32> & Num) -> String:
  match c:
    case 0n:
      ""
    case 1n+p:
      (h, x) = r
      Num.show(x) ++ "\n" ++ out(p, (i + 1 : U32), load(h, (i + 1 : U32)))

def last(st: St) -> String:
  St{h, +n, +i2, +i3, +i5, +c2, +c3, +c5, +m, +w} = st
  out(100n, 20000, load(h, 20000))

def report(+r: Nat, x: Array<U32> & U32) -> String:
  (h, +total) = x
  "runs " ++ Nat.show(r) ++ "\ntotal " ++ U32.show(total) ++ "\n" ++ last(make(20099n, h))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(4000n, List.length(&1, String, args))
    IO.print(report(r, runs(r, (Array.new(U32, 18n, 0), 0))))
