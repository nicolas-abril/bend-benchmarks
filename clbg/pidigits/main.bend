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
# GMP-style limb arrays (Array<U32>, 15-bit limbs, least significant first,
# a size beside each), updated in place by the few mpn-style loops the
# spigot needs: times a word, add or subtract a word times another number
# (GMP's addmul_1 / submul_1, with acc's sign), and a quotient below 16
# estimated from the top limbs and corrected by one multiply-and-compare
# pass. N = 10,000 times the length of IO.args (the Benchmarks Game's
# size).

import Base

# Limbs
# -----
# A number is an Array<U32> of 15-bit limbs, least significant first, and
# its size n (no zero limb at n - 1; 0 has size 0). Every limb from n up is
# 0, so a loop over more limbs than a number has reads zeros there. With
# 15-bit limbs a limb times a multiplier below 2^17, plus a limb, plus a
# carry below 2^17, fits a U32, so 2k + 1 may reach 131,071 (k = 65,535,
# about 19,700 digits).

# an array and whether the limb read was 0
type AZ is Type:
  AZ{a: Array<U32>, z: Bool}

def rdz(r: Array<U32> & U32) -> AZ:
  (a, +x) = r
  AZ{a, U32.is_zero(x)}

# the size of a number whose limbs from n on are 0: n less its top zero
# limbs; r says whether limb n - 1 is 0 (the fuel is n)
def norm.go(f: Nat, +n: U32, r: AZ) -> Array<U32> & U32:
  match f r:
    case 1n+q AZ{a, True{}}:
      norm.go(q, (n - 1 : U32), rdz(Array.get(U32, a, (n - 2 : U32))))
    case _ AZ{a, z}:
      (a, n)

def norm(a: Array<U32>, +n: U32) -> Array<U32> & U32:
  norm.go(U32.to_nat(n), n, rdz(Array.get(U32, a, (n - 1 : U32))))

# limb i of a with i below n, else 0 (i - 2 wraps past n)
def limb.at(a: Array<U32>, +i: U32, ok: Bool) -> Array<U32> & U32:
  match ok:
    case True{}:
      Array.get(U32, a, i)
    case False{}:
      (a, 0)

def limb(a: Array<U32>, +i: U32, +n: U32) -> Array<U32> & U32:
  limb.at(a, i, (i < n : U32))

# the carry c (below 2^30) written as limbs n and n + 1, and the size
def carry_out(a: Array<U32>, +n: U32, +c: U32) -> Array<U32> & U32:
  a1 = Array.set(U32, a, n, (c .&. 32767 : U32))
  norm(Array.set(U32, a1, (n + 1 : U32), (c >> 15n : U32)), (n + 2 : U32))

# a *= k in place (mpn_mul_1): the limbs from i, carry c; r holds a and a[i]
def mul1.go(f: Nat, +i: U32, +k: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match f:
    case 0n:
      (a, x) = r
      (a, c)
    case 1n+q:
      (a, +x) = r
      +p = (x * k + c : U32)
      +j = (i + 1 : U32)
      mul1.go(q, j, k, (p >> 15n : U32),
        Array.get(U32, Array.set(U32, a, i, (p .&. 32767 : U32)), j))

def mul1.fin(+n: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +c) = r
  carry_out(a, n, c)

# a, of size n, times k (below 2^17): the array and its new size
def mul1(a: Array<U32>, +n: U32, +k: U32) -> Array<U32> & U32:
  mul1.fin(n, mul1.go(U32.to_nat(n), 0, k, 0, Array.get(U32, a, 0)))

# Two numbers, a updated from x, and their limbs u = a[i], v = x[i]
type AX is Type:
  AX{a: Array<U32>, x: Array<U32>, v: U32}

type R2 is Type:
  R2{a: Array<U32>, x: Array<U32>, u: U32, v: U32}

def rd2.x(+u: U32, a: Array<U32>, r: Array<U32> & U32) -> R2:
  (x, +v) = r
  R2{a, x, u, v}

def rd2.a(x: Array<U32>, +i: U32, r: Array<U32> & U32) -> R2:
  (a, +u) = r
  rd2.x(u, a, Array.get(U32, x, i))

def rd2(a: Array<U32>, x: Array<U32>, +i: U32) -> R2:
  rd2.a(x, i, Array.get(U32, a, i))

# a += k * x over n limbs (mpn_addmul_1); the carry out
def addm.go(f: Nat, +i: U32, +k: U32, +c: U32, r: R2) -> AX:
  match f:
    case 0n:
      R2{a, x, u, v} = r
      AX{a, x, c}
    case 1n+q:
      R2{a, x, +u, +v} = r
      +p = (v * k + u + c : U32)
      +j = (i + 1 : U32)
      addm.go(q, j, k, (p >> 15n : U32),
        rd2(Array.set(U32, a, i, (p .&. 32767 : U32)), x, j))

def addm(a: Array<U32>, x: Array<U32>, +n: U32, +k: U32) -> AX:
  addm.go(U32.to_nat(n), 0, k, 0, rd2(a, x, 0))

# a -= k * x over n limbs (mpn_submul_1); the borrow out (at most 2^17):
# a limb's part of k x is taken from it plus 2^15, whose bit 15 says
# whether the borrow grows by one
def subm.go(f: Nat, +i: U32, +k: U32, +b: U32, r: R2) -> AX:
  match f:
    case 0n:
      R2{a, x, u, v} = r
      AX{a, x, b}
    case 1n+q:
      R2{a, x, +u, +v} = r
      +p = (v * k + b : U32)
      +s = (u + 32768 - (p .&. 32767) : U32)
      +j = (i + 1 : U32)
      subm.go(q, j, k, ((p >> 15n) + 1 - (s >> 15n) : U32),
        rd2(Array.set(U32, a, i, (s .&. 32767 : U32)), x, j))

def subm(a: Array<U32>, x: Array<U32>, +n: U32, +k: U32) -> AX:
  subm.go(U32.to_nat(n), 0, k, 0, rd2(a, x, 0))

# a = 2^(15 n) - a over n limbs, in place (mpn_neg); the carry out is 1
# only when a was 0
def neg.go(f: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match f:
    case 0n:
      (a, x) = r
      (a, c)
    case 1n+q:
      (a, +x) = r
      +t = (32767 - x + c : U32)
      +j = (i + 1 : U32)
      neg.go(q, j, (t >> 15n : U32),
        Array.get(U32, Array.set(U32, a, i, (t .&. 32767 : U32)), j))

def neg(a: Array<U32>, +n: U32) -> Array<U32> & U32:
  neg.go(U32.to_nat(n), 0, 1, Array.get(U32, a, 0))

# Signed acc
# ----------
# acc is a magnitude and a sign (ng: negative; 0 is never negative), as an
# mpz is. aors adds or subtracts k x to or from it in place, as GMP's
# mpz_addmul_ui / mpz_submul_ui do: the magnitudes add when the signs
# agree; otherwise k x is subtracted from the magnitude over n limbs, and a
# borrow out means the result changed sign, its magnitude then the limbs
# negated plus the borrow less one above them.

type Acc is Type:
  Acc{a: Array<U32>, an: U32, ng: Bool, x: Array<U32>}

def acc.mk(r: Array<U32> & U32, ng: Bool, x: Array<U32>) -> Acc:
  (a, +an) = r
  Acc{a, an, ng && U32.is_ne(an, 0), x}

def aors.neg(+n: U32, +b: U32, ng: Bool, x: Array<U32>, r: Array<U32> & U32) -> Acc:
  (a, +c) = r
  acc.mk(carry_out(a, n, (b - 1 + c : U32)), Bool.not(ng), x)

def aors.b(+n: U32, +b: U32, ng: Bool, x: Array<U32>, a: Array<U32>, nob: Bool) -> Acc:
  match nob:
    case True{}:
      acc.mk(norm(a, n), ng, x)
    case False{}:
      aors.neg(n, b, ng, x, neg(a, n))

def aors.sub(+n: U32, ng: Bool, r: AX) -> Acc:
  AX{a, x, +b} = r
  aors.b(n, b, ng, x, a, U32.is_zero(b))

def aors.add(+n: U32, ng: Bool, r: AX) -> Acc:
  AX{a, x, +c} = r
  acc.mk(carry_out(a, n, c), ng, x)

def aors.at(a: Array<U32>, +n: U32, ng: Bool, x: Array<U32>, +k: U32, same: Bool) -> Acc:
  match same:
    case True{}:
      aors.add(n, ng, addm(a, x, n, k))
    case False{}:
      aors.sub(n, ng, subm(a, x, n, k))

def same(p: Bool, q: Bool) -> Bool:
  match p q:
    case True{} True{}:
      True{}
    case False{} False{}:
      True{}
    case _ _:
      False{}

# acc + k x (sub False) or acc - k x (sub True); x of size xn comes back
def aors(a: Array<U32>, +an: U32, +ng: Bool, x: Array<U32>, +xn: U32, +k: U32, sub: Bool) -> Acc:
  aors.at(a, U32.max(an, xn), ng, x, k, same(ng, sub))

# Comparison
# ----------

type XYB is Type:
  XYB{x: Array<U32>, y: Array<U32>, b: Bool}

type R2C is Type:
  R2C{x: Array<U32>, y: Array<U32>, c: Cmp}

def rd2c(r: R2) -> R2C:
  R2{x, y, +u, +v} = r
  R2C{x, y, U32.cmp(u, v)}

# from limb i down, whether x > y at the highest limb where they differ;
# r compares limb i (the fuel is i + 1)
def cmpd.go(f: Nat, +i: U32, r: R2C) -> XYB:
  match f r:
    case 0n R2C{x, y, c}:
      XYB{x, y, False{}}
    case 1n+q R2C{x, y, EQ{}}:
      cmpd.go(q, (i - 1 : U32), rd2c(rd2(x, y, (i - 1 : U32))))
    case _ R2C{x, y, GT{}}:
      XYB{x, y, True{}}
    case _ R2C{x, y, LT{}}:
      XYB{x, y, False{}}

def gt.at(x: Array<U32>, +xn: U32, y: Array<U32>, +yn: U32, eq: Bool) -> XYB:
  match eq:
    case True{}:
      cmpd.go(U32.to_nat(xn), (xn - 1 : U32), rd2c(rd2(x, y, (xn - 1 : U32))))
    case False{}:
      XYB{x, y, (xn > yn : U32)}

# mpz_cmp(num, acc) > 0, num m positive, acc a with its sign
def gt.ng(m: Array<U32>, +mn: U32, a: Array<U32>, +an: U32, ng: Bool) -> XYB:
  match ng:
    case True{}:
      XYB{m, a, True{}}
    case False{}:
      gt.at(m, mn, a, an, U32.is_eq(mn, an))

# The quotient
# ------------
# t = num * nth + acc (acc >= num > 0 here) over w limbs into the scratch
# array t, the carry at w and w + 1 (mpz_mul_ui, mpz_add), then q = t / den
# (mpz_tdiv_q), q below 16: N / (D + 1), with D den's top two limbs and N
# t's three limbs from den's top one down, is q or q - 1 (D is at least
# 2^15 once den has two limbs; a one-limb den gives a lower bound), and
# passes of t - k den for k = q + 1, q + 2, ..., done for the borrow alone,
# correct it.

type TMA is Type:
  TMA{t: Array<U32>, m: Array<U32>, a: Array<U32>, c: U32}

def tb.a(t: Array<U32>, +k: U32, +c: U32, +i: U32, r: R2) -> TMA:
  R2{m, a, +y, +z} = r
  +p = (y * k + z + c : U32)
  TMA{Array.set(U32, t, i, (p .&. 32767 : U32)), m, a, (p >> 15n : U32)}

# t = m * k + a over the limbs from i, carry in r
def tb.go(f: Nat, +i: U32, +k: U32, r: TMA) -> TMA:
  match f:
    case 0n:
      r
    case 1n+q:
      TMA{t, m, a, +c} = r
      tb.go(q, (i + 1 : U32), k, tb.a(t, k, c, i, rd2(m, a, i)))

type TD is Type:
  TD{t: Array<U32>, d: Array<U32>, b: U32}

# the borrow of t - k d over the limbs from i (read only)
def ck.go(f: Nat, +i: U32, +k: U32, +b: U32, r: R2) -> TD:
  match f:
    case 0n:
      R2{t, d, z, y} = r
      TD{t, d, b}
    case 1n+q:
      R2{t, d, +z, +y} = r
      +p = (y * k + b : U32)
      +s = (z + 32768 - (p .&. 32767) : U32)
      +j = (i + 1 : U32)
      ck.go(q, j, k, ((p >> 15n) + 1 - (s >> 15n) : U32), rd2(t, d, j))

type TDB is Type:
  TDB{t: Array<U32>, d: Array<U32>, up: Bool}

def ck.fin(r: TD) -> TDB:
  TD{t, d, +b} = r
  TDB{t, d, U32.is_zero(b)}

# whether t >= k d, over w limbs
def ck(t: Array<U32>, d: Array<U32>, +w: U32, +k: U32) -> TDB:
  ck.fin(ck.go(U32.to_nat(w), 0, k, 0, rd2(t, d, 0)))

type TDQ is Type:
  TDQ{t: Array<U32>, d: Array<U32>, q: U32}

# q is the quotient so far; r says whether t >= (q + 1) den
def quo.go(f: Nat, +w: U32, +q: U32, r: TDB) -> TDQ:
  match f r:
    case _ TDB{t, d, False{}}:
      TDQ{t, d, q}
    case 0n TDB{t, d, True{}}:
      TDQ{t, d, (q + 1 : U32)}
    case 1n+p TDB{t, d, True{}}:
      quo.go(p, w, (q + 1 : U32), ck(t, d, w, (q + 2 : U32)))

def nat3(+h: U32, +m: U32, +l: U32) -> Nat:
  (U32.to_nat(h) * 1073741824n + U32.to_nat(m) * 32768n + U32.to_nat(l) : Nat)

# the estimate from den's top limbs (dh, dl) and t's three
def est.t0(+w: U32, +dh: U32, +dl: U32, +t2: U32, +t1: U32, d: Array<U32>,
           r: Array<U32> & U32) -> TDQ:
  (t, +t0) = r
  +q = U32.from_nat(Nat.div(nat3(t2, t1, t0), (U32.to_nat(dh) * 32768n + U32.to_nat(dl) + 1n : Nat)))
  quo.go(16n, w, q, ck(t, d, w, (q + 1 : U32)))

def est.t1(+w: U32, +dn: U32, +dh: U32, +dl: U32, +t2: U32, d: Array<U32>,
           r: Array<U32> & U32) -> TDQ:
  (t, +t1) = r
  est.t0(w, dh, dl, t2, t1, d, limb(t, (dn - 2 : U32), w))

def est.t2(+w: U32, +dn: U32, +dh: U32, +dl: U32, d: Array<U32>, r: Array<U32> & U32) -> TDQ:
  (t, +t2) = r
  est.t1(w, dn, dh, dl, t2, d, Array.get(U32, t, (dn - 1 : U32)))

def est.dl(+w: U32, +dn: U32, +dh: U32, t: Array<U32>, r: Array<U32> & U32) -> TDQ:
  (d, +dl) = r
  est.t2(w, dn, dh, dl, d, Array.get(U32, t, dn))

def est.dh(+w: U32, +dn: U32, t: Array<U32>, r: Array<U32> & U32) -> TDQ:
  (d, +dh) = r
  est.dl(w, dn, dh, t, limb(d, (dn - 2 : U32), dn))

# t (its w limbs written) / den (size dn)
def quot(t: Array<U32>, +w: U32, d: Array<U32>, +dn: U32) -> TDQ:
  est.dh(w, dn, t, Array.get(U32, d, (dn - 1 : U32)))

# The spigot
# ----------
# acc (a, an, ng), den (d, dn), num (m, mn) and the scratch t

type Num is Type:
  Num{a: Array<U32>, an: U32, ng: Bool, d: Array<U32>, dn: U32, m: Array<U32>, mn: U32,
      t: Array<U32>}

type NQ is Type:
  NQ{s: Num, q: U32}

def extract.q(a: Array<U32>, +an: U32, ng: Bool, +dn: U32, +mn: U32, r: TDQ, m: Array<U32>) -> NQ:
  TDQ{t, d, +q} = r
  NQ{Num{a, an, ng, d, dn, m, mn, t}, q}

def extract.t(+w: U32, d: Array<U32>, +an: U32, ng: Bool, +dn: U32, +mn: U32, r: TMA) -> NQ:
  TMA{t, m, a, +c} = r
  t1 = Array.set(U32, t, w, (c .&. 32767 : U32))
  extract.q(a, an, ng, dn, mn,
    quot(Array.set(U32, t1, (w + 1 : U32), (c >> 15n : U32)), (w + 2 : U32), d, dn), m)

# extract_digit(nth) = (num * nth + acc) / den
def extract(s: Num, +nth: U32) -> NQ:
  Num{a, +an, ng, d, +dn, m, +mn, t} = s
  +w = U32.max(U32.max(an, mn), dn)
  extract.t(w, d, an, ng, dn, mn, tb.go(U32.to_nat(w), 0, nth, TMA{t, m, a, 0}))

def next.m(a: Array<U32>, +an: U32, ng: Bool, d: Array<U32>, +dn: U32, t: Array<U32>,
           r: Array<U32> & U32) -> Num:
  (m, +mn) = r
  Num{a, an, ng, d, dn, m, mn, t}

def next.d(+k: U32, a: Array<U32>, +an: U32, ng: Bool, m: Array<U32>, +mn: U32, t: Array<U32>,
           r: Array<U32> & U32) -> Num:
  (d, +dn) = r
  next.m(a, an, ng, d, dn, t, mul1(m, mn, k))

def next.a(+k: U32, +k2: U32, d: Array<U32>, +dn: U32, ng: Bool, m: Array<U32>, +mn: U32,
           t: Array<U32>, r: Array<U32> & U32) -> Num:
  (a, +an) = r
  next.d(k, a, an, ng, m, mn, t, mul1(d, dn, k2))

def next.fin(+k: U32, +k2: U32, d: Array<U32>, +dn: U32, +mn: U32, t: Array<U32>, r: Acc) -> Num:
  Acc{a, +an, ng, m} = r
  next.a(k, k2, d, dn, ng, m, mn, t, mul1(a, an, k2))

# next_term(k): acc += 2 num; acc *= 2k + 1; den *= 2k + 1; num *= k
def next(s: Num, +k: U32) -> Num:
  Num{a, +an, ng, d, +dn, m, +mn, t} = s
  next.fin(k, (k * 2 + 1 : U32), d, dn, mn, t, aors(a, an, ng, m, mn, 2, False{}))

def elim.m(a: Array<U32>, +an: U32, ng: Bool, d: Array<U32>, +dn: U32, t: Array<U32>,
           r: Array<U32> & U32) -> Num:
  (m, +mn) = r
  Num{a, an, ng, d, dn, m, mn, t}

def elim.a(ng: Bool, d: Array<U32>, +dn: U32, m: Array<U32>, +mn: U32, t: Array<U32>,
           r: Array<U32> & U32) -> Num:
  (a, +an) = r
  elim.m(a, an, ng, d, dn, t, mul1(m, mn, 10))

def elim.fin(m: Array<U32>, +mn: U32, t: Array<U32>, +dn: U32, r: Acc) -> Num:
  Acc{a, +an, ng, d} = r
  elim.a(ng, d, dn, m, mn, t, mul1(a, an, 10))

# eliminate_digit(q): acc -= den * q; acc *= 10; num *= 10
def elim(s: Num, +q: U32) -> Num:
  Num{a, +an, ng, d, +dn, m, +mn, t} = s
  elim.fin(m, mn, t, dn, aors(a, an, ng, d, dn, q, True{}))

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
  Skip{s: Num}
  Digit{s: Num, d: U32}
  End{}

def turn.dig(s: Num, +q3: U32, same: Bool) -> Turn:
  match same:
    case True{}:
      Digit{s, q3}
    case False{}:
      Skip{s}

def turn.q4(+q3: U32, r: NQ) -> Turn:
  NQ{s, +q4} = r
  turn.dig(s, q3, U32.is_eq(q3, q4))

def turn.q3(r: NQ) -> Turn:
  NQ{s, +q3} = r
  turn.q4(q3, extract(s, 4))

def turn.gt(+an: U32, ng: Bool, d: Array<U32>, +dn: U32, +mn: U32, t: Array<U32>, r: XYB) -> Turn:
  XYB{m, a, g} = r
  match g:
    case True{}:
      Skip{Num{a, an, ng, d, dn, m, mn, t}}
    case False{}:
      turn.q3(extract(Num{a, an, ng, d, dn, m, mn, t}, 3))

def turn.test(s: Num) -> Turn:
  Num{a, +an, +ng, d, +dn, m, +mn, t} = s
  turn.gt(an, ng, d, dn, mn, t, gt.ng(m, mn, a, an, ng))

# next_term(k), then the reference's two tests
def turn(+k: U32, s: Num) -> Turn:
  turn.test(next(s, k))

def after.at(+k: U32, s: Num, done: Bool) -> Turn:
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
  # room for the largest number: a term multiplies by less than 2^17
  +dep = Nat.add(U32.log2(((n * 10 + 100) * 17 / 15 + 8 : U32)), 1n)
  a = Array.new(U32, dep, 0)
  d = Array.set(U32, Array.new(U32, dep, 0), 0, 1)
  m = Array.set(U32, Array.new(U32, dep, 0), 0, 1)
  t = Array.new(U32, dep, 0)
  loop(Nat.add(Nat.mul(U32.to_nat(n), 10n), 100n), n, 1, 0, "",
    turn(1, Num{a, 0, False{}, d, 1, m, 1, t}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.write(start(U32.from_nat(Nat.mul(10000n, List.length(&1, String, args)))))
