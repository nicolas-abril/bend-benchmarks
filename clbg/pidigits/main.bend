# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of benchmarksgame-team/benchmarksgame @ 40296663ed,
# public/download/benchmarksgame-sourcecode.zip, pidigits/pidigits.gcc (Mr
# Ledrug's C program on GMP), with the bignums written here in Bend;
# deviations in clbg/README.md.
# Licence: BSD-3-Clause (LICENSES/benchmarksgame-BSD-3-Clause, for the program it ports).
#
# pidigits: the first N digits of pi by Gibbons' unbounded spigot (the
# reference's acc / den / num form), ten to a line, each line followed by a
# tab, a colon and the count so far. Bend has no bignums: the integers are
# lists of 16-bit limbs, with the few operations the spigot needs (times a
# small number, add, subtract, compare, a quotient below 16 by repeated
# subtraction, and a sign for acc). N = 1000 times the length of IO.args
# (the Benchmarks Game prints 10,000).

import Base

# Bignums
# -------
# A natural number is a list of 16-bit limbs in U32s, least significant
# first, with no zero limb at the end (0 is BNil). A limb times a
# multiplier below 2^16, plus a carry below 2^16, fits a U32.

type Big is Data:
  BNil{}
  BCon{x: U32, t: Big}

def MASK() -> U32:
  65535

def lone(+x: U32, z: Bool) -> Big:
  match z:
    case True{}:
      BNil{}
    case False{}:
      BCon{x, BNil{}}

# a one-limb number (x below 2^16)
def small(+x: U32) -> Big:
  lone(x, U32.is_zero(x))

# BCon{x, t}, but 0 when both are 0: keeps a difference normalized
def cons0(+x: U32, t: Big) -> Big:
  match t:
    case BNil{}:
      lone(x, U32.is_zero(x))
    case BCon{y, r}:
      BCon{x, BCon{y, r}}

# a * k + c, for k and c below 2^16 (k at least 1)
def mul(a: Big, +k: U32, +c: U32) -> Big:
  match a:
    case BNil{}:
      small(c)
    case BCon{x, t}:
      +p = U32.add(U32.mul(x, k), c)
      BCon{U32.and(p, MASK()), mul(t, k, U32.shrn(p, 16n))}

def muld.at(a: Big, +d: U32, z: Bool) -> Big:
  match z:
    case True{}:
      BNil{}
    case False{}:
      mul(a, d, 0)

# a * d for a digit d, 0 included
def muld(a: Big, +d: U32) -> Big:
  muld.at(a, d, U32.is_zero(d))

# a + c, c at most 1
def carry(a: Big, +c: U32) -> Big:
  match a:
    case BNil{}:
      small(c)
    case BCon{x, t}:
      +s = U32.add(x, c)
      BCon{U32.and(s, MASK()), carry(t, U32.shrn(s, 16n))}

# a + b + c
def add(a: Big, b: Big, +c: U32) -> Big:
  match a b:
    case BCon{x, t} BCon{y, u}:
      +s = U32.add(U32.add(x, y), c)
      BCon{U32.and(s, MASK()), add(t, u, U32.shrn(s, 16n))}
    case BNil{} b:
      carry(b, c)
    case a BNil{}:
      carry(a, c)

# a - c, c at most 1, a >= c
def borrow(a: Big, +c: U32) -> Big:
  match a:
    case BNil{}:
      BNil{}
    case BCon{x, t}:
      +s = U32.sub(U32.add(x, 65536), c)
      cons0(U32.and(s, MASK()), borrow(t, U32.sub(1, U32.shrn(s, 16n))))

# a - b - c, a >= b + c
def sub(a: Big, b: Big, +c: U32) -> Big:
  match a b:
    case BCon{x, t} BCon{y, u}:
      +s = U32.sub(U32.sub(U32.add(x, 65536), y), c)
      cons0(U32.and(s, MASK()), sub(t, u, U32.sub(1, U32.shrn(s, 16n))))
    case a BNil{}:
      borrow(a, c)
    case BNil{} b:
      BNil{}

def cmp.limb(c: Cmp, acc: Cmp) -> Cmp:
  match c:
    case EQ{}:
      acc
    case LT{}:
      LT{}
    case GT{}:
      GT{}

# compare a and b; acc is the comparison of their lower limbs
def cmp(a: Big, b: Big, acc: Cmp) -> Cmp:
  match a b:
    case BCon{+x, t} BCon{+y, u}:
      cmp(t, u, cmp.limb(U32.cmp(x, y), acc))
    case BNil{} BNil{}:
      acc
    case BNil{} b:
      LT{}
    case a BNil{}:
      GT{}

# An integer: a sign and a magnitude (0 is Pos{BNil})
type Int is Data:
  Pos{m: Big}
  Neg{m: Big}

def subs.at(a: Big, b: Big, c: Cmp) -> Int:
  match c:
    case LT{}:
      Neg{sub(b, a, 0)}
    case EQ{}:
      Pos{sub(a, b, 0)}
    case GT{}:
      Pos{sub(a, b, 0)}

# a - b, signed
def subs(+a: Big, +b: Big) -> Int:
  subs.at(a, b, cmp(a, b, EQ{}))

# x + b, b >= 0
def iadd(x: Int, +b: Big) -> Int:
  match x:
    case Pos{m}:
      Pos{add(m, b, 0)}
    case Neg{+m}:
      subs(b, m)

def imul(x: Int, +k: U32) -> Int:
  match x:
    case Pos{m}:
      Pos{mul(m, k, 0)}
    case Neg{m}:
      Neg{mul(m, k, 0)}

# q = a / b for a quotient below 16, by subtraction: ge is a >= b
def divq(fuel: Nat, +a: Big, +b: Big, +q: U32, ge: Bool) -> U32:
  match fuel ge:
    case _ False{}:
      q
    case 0n True{}:
      q
    case 1n+p True{}:
      +r = sub(a, b, 0)
      divq(p, r, b, U32.inc(q), Cmp.is_ge(cmp(r, b, EQ{})))

def div(+a: Big, +b: Big) -> U32:
  divq(16n, a, b, 0, Cmp.is_ge(cmp(a, b, EQ{})))

# The spigot
# ----------
# acc, den, num as in the reference; k the term; i the digits printed;
# out the output so far, last character first
type St is Data:
  St{acc: Int, den: Big, num: Big, k: U32, i: U32, out: String}

# what a turn of the reference's loop found: a term with no digit, a
# digit, or the end
type Turn is Data:
  Skip{s: St}
  Digit{s: St, d: U32}
  End{out: String}

# extract_digit(nth) = (num * nth + acc) / den, acc >= num > 0
def extract(+nth: U32, +m: Big, +den: Big, +num: Big) -> U32:
  div(add(mul(num, nth, 0), m, 0), den)

def turn.digit(s: St, +d: U32, same: Bool) -> Turn:
  match same:
    case True{}:
      Digit{s, d}
    case False{}:
      Skip{s}

def turn.check(+n: U32, s: St, c: Cmp) -> Turn:
  match s c:
    case St{acc, den, num, k, i, out} GT{}:
      Skip{St{acc, den, num, k, i, out}}
    case St{Neg{m}, den, num, k, i, out} _:
      Skip{St{Neg{m}, den, num, k, i, out}}
    case St{Pos{+m}, +den, +num, k, i, out} _:
      +d = extract(3, m, den, num)
      turn.digit(St{Pos{m}, den, num, k, i, out}, d,
        U32.is_eq(d, extract(4, m, den, num)))

def sign.cmp(+num: Big, acc: Int) -> Cmp:
  match acc:
    case Neg{m}:
      GT{}
    case Pos{m}:
      cmp(num, m, EQ{})

# next_term(++k), then the reference's two tests
def turn(+n: U32, s: St) -> Turn:
  St{acc, +den, +num, +k, i, out} = s
  +k1 = U32.inc(k)
  +k2 = U32.inc(U32.shl(k1))
  +acc1 = imul(iadd(acc, mul(num, 2, 0)), k2)
  +num1 = mul(num, k1, 0)
  turn.check(n, St{acc1, mul(den, k2, 0), num1, k1, i, out}, sign.cmp(num1, acc1))

def digits(n: Nat, +x: U32, acc: String) -> String:
  match n:
    case 0n:
      acc
    case 1n+p:
      digits(p, U32.div(x, 10), SCon{Chr{U32.add(48, U32.mod(x, 10))}, acc})

def rev.onto(s: String, acc: String) -> String:
  match s:
    case SNil{}:
      acc
    case SCon{c, t}:
      rev.onto(t, SCon{c, acc})

# putchar('0' + d), and "\t:i\n" after every tenth digit
def emit.tab(+i: U32, out: String, tenth: Bool) -> String:
  match tenth:
    case False{}:
      out
    case True{}:
      SCon{Chr{10}, rev.onto("\t:" ++ U32.show(i), out)}

def emit(+i: U32, +d: U32, out: String) -> String:
  emit.tab(i, SCon{Chr{U32.add(48, d)}, out}, U32.is_zero(U32.mod(i, 10)))

# eliminate_digit(d): acc = (acc - den * d) * 10, num = num * 10
def eliminate(+d: U32, s: St) -> St:
  match s:
    case St{Pos{+m}, +den, num, k, +i, out}:
      +i1 = U32.inc(i)
      St{imul(subs(m, muld(den, d)), 10), den, mul(num, 10, 0), k, i1,
        emit(i1, d, out)}
    case St{Neg{m}, den, num, k, i, out}:
      St{Neg{m}, den, num, k, i, out}

def end.at(+n: U32, last: Bool, s: St) -> Turn:
  match last:
    case True{}:
      St{acc, den, num, k, i, out} = s
      End{out}
    case False{}:
      turn(n, s)

def after(+n: U32, s: St) -> Turn:
  match s:
    case St{acc, den, num, k, +i, out}:
      end.at(n, U32.is_eq(i, n), St{acc, den, num, k, i, out})

# the reference's loop: the fuel (10 n + 100) bounds the terms; the k-th
# term is reached at about 3.3 times the digits printed
def loop(fuel: Nat, +n: U32, t: Turn) -> String:
  match fuel t:
    case _ End{out}:
      rev.onto(out, "")
    case 0n Skip{s}:
      ""
    case 0n Digit{s, d}:
      ""
    case 1n+p Skip{s}:
      loop(p, n, turn(n, s))
    case 1n+p Digit{s, +d}:
      loop(p, n, after(n, eliminate(d, s)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : U32 = U32.from_nat(Nat.mul(1000n, List.length(&1, String, args)))
    +fuel : Nat = Nat.add(Nat.mul(U32.to_nat(n), 10n), 100n)
    IO.write(loop(fuel, n,
      turn(n, St{Pos{BNil{}}, small(1), small(1), 0, 0, ""})))
