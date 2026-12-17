# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of benchmarksgame-team/benchmarksgame @ 40296663ed,
# public/download/benchmarksgame-sourcecode.zip, pidigits/pidigits.gcc (Mr
# Ledrug's C program on GMP), on gralha-bignum (a trimmed copy in lib/,
# 32-bit limbs); deviations in clbg/README.md.
# Licence: BSD-3-Clause (LICENSES/benchmarksgame-BSD-3-Clause, for the program it ports).
#
# pidigits: the first N digits of pi by Gibbons' unbounded spigot (the
# reference's acc / den / num form), ten to a line, each line followed by a
# tab, a colon and the count so far. acc is a signed integer, den and num
# naturals; each GMP call of the reference is the library's operation of
# the same name. N = 10,000 times the length of IO.args (the Benchmarks
# Game's size).

import Base
import ./lib/nat.bend as N
import ./lib/int.bend as I

type Sp is Type:
  Sp{acc: I.Int, den: N.Big, num: N.Big}

# next_term(k): acc += 2 num; acc *= 2k + 1; den *= 2k + 1; num *= k
def next.at(+k: U32, +k2: U32, den: N.Big, r: I.Int & N.Big) -> Sp:
  (acc, num) = r
  Sp{I.mul_u32(acc, k2), N.mul_u32(den, k2), N.mul_u32(num, k)}

def next(s: Sp, +k: U32) -> Sp:
  Sp{acc, den, num} = s
  next.at(k, (k * 2 + 1 : U32), den, I.addmul_u32(acc, num, 2))

# eliminate_digit(d): acc -= den * d; acc *= 10; num *= 10
def elim.at(num: N.Big, r: I.Int & N.Big) -> Sp:
  (acc, den) = r
  Sp{I.mul_u32(acc, 10), den, N.mul_u32(num, 10)}

def elim(s: Sp, +d: U32) -> Sp:
  Sp{acc, den, num} = s
  elim.at(num, I.submul_u32(acc, den, d))

type SQ is Type:
  SQ{s: Sp, q: U32}

def extract.low(acc: I.Int, den: N.Big, num: N.Big, r: N.Big & U32) -> SQ:
  (q, +d) = r
  SQ{Sp{acc, den, num}, d}

def extract.q(acc: I.Int, num: N.Big, r: I.Int & N.Big) -> SQ:
  (q, den) = r
  extract.low(acc, den, num, N.low(I.abs(q)))

def extract.t(acc: I.Int, den: N.Big, r: I.Int & N.Big) -> SQ:
  (t, num) = r
  extract.q(acc, num, I.tdiv_n(t, den))

def extract.c(den: N.Big, num: N.Big, +nth: U32, r: I.Int & I.Int) -> SQ:
  (acc, a2) = r
  extract.t(acc, den, I.addmul_u32(a2, num, nth))

# extract_digit(nth) = (num * nth + acc) / den
def extract(s: Sp, +nth: U32) -> SQ:
  Sp{acc, den, num} = s
  extract.c(den, num, nth, I.clone(acc))

# Output
# ------

def rev.onto(s: String, acc: String) -> String:
  match s:
    case SNil{}:
      acc
    case SCon{c, t}:
      rev.onto(t, SCon{c, acc})

# putchar('0' + d), and "\t:i\n" after every tenth digit; out is the
# output so far, last character first
def emit.tab(+i: U32, out: String, tenth: Bool) -> String:
  match tenth:
    case False{}:
      out
    case True{}:
      SCon{Chr{10}, rev.onto("\t:" ++ U32.show(i), out)}

def emit(+i: U32, +d: U32, out: String) -> String:
  emit.tab(i, SCon{Chr{(48 + d : U32)}, out}, U32.is_zero((i % 10 : U32)))

# The loop
# --------
# what a term of the reference's loop found: no digit, a digit, or the end

type Turn is Type:
  Skip{s: Sp}
  Digit{s: Sp, d: U32}
  End{}

def turn.dig(s: Sp, +q3: U32, same: Bool) -> Turn:
  match same:
    case True{}:
      Digit{s, q3}
    case False{}:
      Skip{s}

def turn.q4(+q3: U32, r: SQ) -> Turn:
  SQ{s, +q4} = r
  turn.dig(s, q3, U32.is_eq(q3, q4))

def turn.q3(r: SQ) -> Turn:
  SQ{s, +q3} = r
  turn.q4(q3, extract(s, 4))

def turn.gt(den: N.Big, p: N.Big & N.Big, o: Cmp) -> Turn:
  (num, a) = p
  match o:
    case GT{}:
      Skip{Sp{I.Int{False{}, a}, den, num}}
    case _:
      turn.q3(extract(Sp{I.Int{False{}, a}, den, num}, 3))

def turn.cmp(den: N.Big, r: (N.Big & N.Big) & Cmp) -> Turn:
  (p, o) = r
  turn.gt(den, p, o)

# mpz_cmp(num, acc) > 0: so for any negative acc
def turn.test(s: Sp) -> Turn:
  match s:
    case Sp{I.Int{True{}, a}, den, num}:
      Skip{Sp{I.Int{True{}, a}, den, num}}
    case Sp{I.Int{False{}, a}, den, num}:
      turn.cmp(den, N.cmp(num, a))

# next_term(k), then the reference's two tests
def turn(+k: U32, s: Sp) -> Turn:
  turn.test(next(s, k))

def after.at(+k: U32, s: Sp, done: Bool) -> Turn:
  match done:
    case True{}:
      End{}
    case False{}:
      turn(k, s)

# the reference's for loop: k the term, i the digits printed, out the
# output so far, last character first; the fuel (10 n + 100) bounds the
# terms (the k-th term is reached at about 3.3 times the digits printed)
def loop(f: Nat, +n: U32, +k: U32, +i: U32, out: String, t: Turn) -> String:
  match f t:
    case _ End{}:
      rev.onto(out, "")
    case 0n _:
      ""
    case 1n+p Skip{s}:
      +k1 = (k + 1 : U32)
      loop(p, n, k1, i, out, turn(k1, s))
    case 1n+p Digit{s, +d}:
      +k1 = (k + 1 : U32)
      +i1 = (i + 1 : U32)
      loop(p, n, k1, i1, emit(i1, d, out), after.at(k1, elim(s, d), U32.is_eq(i1, n)))

def start(+n: U32) -> String:
  loop(Nat.add(Nat.mul(U32.to_nat(n), 10n), 100n), n, 1, 0, "",
    turn(1, Sp{I.zero(), N.from_u32(1), N.from_u32(1)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.write(start(U32.from_nat(Nat.mul(10000n, List.length(&1, String, args)))))
