# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of benchmarksgame-team/benchmarksgame @ 40296663ed,
# public/download/benchmarksgame-sourcecode.zip, fannkuchredux/fannkuchredux.gcc
# (Oleg Mazurov's and Isaac Gouy's Java program, converted to C by Joseph
# Piche); deviations in clbg/README.md.
# Licence: BSD-3-Clause (LICENSES/benchmarksgame-BSD-3-Clause, for the program it ports).
#
# fannkuch-redux: for every permutation of 0..n-1, in the order of the
# reference's count-array walk, count the prefix reversals ("flips") until
# 0 is in front; print the checksum (flips summed with alternating signs)
# and the largest count. n = 10 + the length of IO.args: 11 with no
# arguments, 12 (the Benchmarks Game's size) with one.

import Base

# The state of the permutation walk after one permutation: the next
# permutation to visit (perm1, count, r) and the flips of the one just
# visited, or the flips of the last one.
type Step is Type:
  Last{flips: U32}
  More{perm1: Array<U32>, count: Array<U32>, r: U32, flips: U32}

# One step of the C program's inner `while (1)` at r: stop at r == n,
# else rotate perm1[0..r], decrement count[r], and break if it is > 0.
type Next is Type:
  NDone{}
  NBreak{perm1: Array<U32>, count: Array<U32>}
  NGo{perm1: Array<U32>, count: Array<U32>}

# perm[0] read for the flip loop: zero ends it
type Peek is Type:
  PZero{}
  PHead{perm: Array<U32>, k: U32}

# reverse perm[i..j]: n swaps
def rev.put(+i: U32, +j: U32, x: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, y) = r
  a[i] <- y
  a[j] <- x

def rev.get(+i: U32, +j: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, x) = r
  rev.put(i, j, x, a[j])

def rev(n: Nat, +i: U32, +j: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      rev(p, U32.inc(i), U32.sub(j, 1), rev.get(i, j, a[i]))

def peek.at(a: Array<U32>, +k: U32, z: Bool) -> Peek:
  match z:
    case True{}:
      PZero{}
    case False{}:
      PHead{a, k}

def peek(r: Array<U32> & U32) -> Peek:
  (a, +k) = r
  peek.at(a, k, U32.is_zero(k))

# count the flips until perm[0] is 0; the fuel (2^n) bounds them
def flips(fuel: Nat, +f: U32, p: Peek) -> U32:
  match fuel p:
    case _ PZero{}:
      f
    case 0n _:
      f
    case 1n+q PHead{a, +k}:
      a = rev(U32.to_nat(U32.shr(U32.inc(k))), 0, k, a)
      flips(q, U32.inc(f), peek(a[0]))

# rotate perm1[0..r] left by one: a[i] = a[i+1] for i < r, a[r] = perm0
def shift(n: Nat, +i: U32, +p0: U32, r: Array<U32> & U32) -> Array<U32>:
  match n:
    case 0n:
      (a, v) = r
      a[i] <- p0
    case 1n+p:
      (a, v) = r
      a[i] <- v
      +j = U32.inc(i)
      shift(p, j, p0, a[U32.inc(j)])

def rot(+r: U32, rp: Array<U32> & U32) -> Array<U32>:
  (a, +p0) = rp
  shift(U32.to_nat(r), 0, p0, a[1])

def step.brk(perm1: Array<U32>, count: Array<U32>, z: Bool) -> Next:
  match z:
    case True{}:
      NGo{perm1, count}
    case False{}:
      NBreak{perm1, count}

def step.dec(perm1: Array<U32>, +r: U32, rc: Array<U32> & U32) -> Next:
  (count, +c) = rc
  +c1 = U32.sub(c, 1)
  step.brk(perm1, count[r] <- c1, U32.is_zero(c1))

def step.at(+r: U32, perm1: Array<U32>, count: Array<U32>, end: Bool) -> Next:
  match end:
    case True{}:
      NDone{}
    case False{}:
      step.dec(rot(r, perm1[0]), r, count[r])

def step(+n: U32, +r: U32, perm1: Array<U32>, count: Array<U32>) -> Next:
  step.at(r, perm1, count, U32.is_eq(r, n))

# the C program's `while (1)` after a visit, from r = 1; the fuel (n)
# bounds r
def next(fuel: Nat, +n: U32, +r: U32, +f: U32, s: Next) -> Step:
  match fuel s:
    case _ NDone{}:
      Last{f}
    case _ NBreak{perm1, count}:
      More{perm1, count, r, f}
    case 0n _:
      Last{f}
    case 1n+p NGo{perm1, count}:
      +r1 = U32.inc(r)
      next(p, n, r1, f, step(n, r1, perm1, count))

# count[i] = i + 1 for i from r - 1 down to 1
def fill(n: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      fill(p, U32.sub(i, 1), a[i] <- U32.inc(i))

def visit(+n: U32, count: Array<U32>, pp: Array<U32> & Array<U32>) -> Step:
  (perm1, perm) = pp
  f = flips(Nat.pow(2n, U32.to_nat(n)), 0, peek(perm[0]))
  next(U32.to_nat(n), n, 1, f, step(n, 1, perm1, count))

# one turn of the C program's outer loop: fill count, flip a copy of
# perm1, then advance to the next permutation
def iter(+n: U32, perm1: Array<U32>, count: Array<U32>, +r: U32) -> Step:
  +k = U32.sub(r, 1)
  visit(n, fill(U32.to_nat(k), k, count), Array.clone(U32, perm1))

# checksum += permCount even ? flips : -flips; maxFlips = max(maxFlips, flips)
def acc(+pc: U32, +cs: U32, +f: U32) -> U32:
  U32.add(cs, U32.mul(f, U32.sub(1, U32.shl(U32.and(pc, 1)))))

def run(fuel: Nat, +n: U32, +pc: U32, +cs: U32, +mx: U32, s: Step) -> U32 & U32:
  match fuel s:
    case _ Last{+f}:
      (acc(pc, cs, f), U32.max(mx, f))
    case 0n _:
      (cs, mx)
    case 1n+p More{perm1, count, +r, +f}:
      run(p, n, U32.inc(pc), acc(pc, cs, f), U32.max(mx, f),
        iter(n, perm1, count, r))

def init(n: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      init(p, U32.inc(i), a[i] <- i)

def fact(+n: Nat) -> Nat:
  match n:
    case 0n:
      1n
    case 1n+p:
      Nat.mul(1n+p, fact(p))

# a two's complement U32 as a signed decimal
def show.i32.at(+x: U32, neg: Bool) -> String:
  match neg:
    case True{}:
      "-" ++ U32.show(U32.sub(0, x))
    case False{}:
      U32.show(x)

def show.i32(+x: U32) -> String:
  show.i32.at(x, U32.is_ge(x, 2147483648))

def report(+n: U32, r: U32 & U32) -> String:
  (+cs, +mx) = r
  show.i32(cs) ++ "\nPfannkuchen(" ++ U32.show(n) ++ ") = " ++ U32.show(mx)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +nn : Nat = Nat.add(10n, List.length(&1, String, args))
    +n : U32 = U32.from_nat(nn)
    perm1 : Array<U32> = init(nn, 0, [0 : U32*16n])
    IO.print(report(n, run(fact(nn), n, 0, 0, 0,
      iter(n, perm1, [0 : U32*16n], n))))
