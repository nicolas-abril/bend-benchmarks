# Origin: gralha-bignum, bend2-libs (nicolas-abril/bend2-libs) bignum/nat.bend at commit 7a3a63c.
# Licence: MIT (LICENSES/bend2-libs-MIT).
# A trimmed copy: only the definitions clbg/pidigits uses, each as the library
# writes it, so the copy can be refreshed from the library.
#
# gralha-bignum naturals: arbitrary size natural numbers on 32-bit limbs.
#
# A Big holds its limbs in an Array<U32>, least significant first, and
# their count n: the limb at n - 1 is not 0 (n is 0 for zero). Cells at n
# and above hold anything. Operations consume their operands and reuse
# their arrays in place where they can; an operation that only reads an
# operand hands it back beside its result. clone copies one.
import Base
import ./limbs.bend as L

type Big is Type:
  Big{a: Array<U32>, n: U32}

# Sizes
# -----

def nbits.go(f: Nat, +v: U32, +k: Nat, z: Bool) -> Nat:
  match f z:
    case 1n+p False{}:
      nbits.go(p, U32.shr(v), (1n + k : Nat), U32.is_zero(U32.shr(v)))
    case _ _:
      k

# the count of v's significant bits: 0 for 0, 32 for 2^31 and above
def nbits(+v: U32) -> Nat:
  nbits.go(33n, v, 0n, U32.is_zero(v))

# the depth of the smallest array that holds n cells
def depth(+n: U32) -> Nat:
  nbits((U32.max(n, 1) - 1 : U32))

def fresh(+n: U32) -> Array<U32>:
  Array.new(U32, depth(n), 0)

# an array with room for need cells, holding a's first n
def two_a(r: L.Two) -> Array<U32>:
  L.Two{a, x, c} = r
  a

def one_a(r: L.One) -> Array<U32>:
  L.One{a, c} = r
  a

def room.if(a: Array<U32>, +n: U32, +need: U32, small: Bool) -> Array<U32>:
  match small:
    case False{}:
      a
    case True{}:
      two_a(L.copy(fresh(need), 0, a, 0, n))

def room.at(+n: U32, +need: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +cap) = r
  room.if(a, n, need, (cap < need : U32))

def room(a: Array<U32>, +n: U32, +need: U32) -> Array<U32>:
  room.at(n, need, Array.size(U32, a))

def norm.at(r: L.One) -> Big:
  L.One{a, +k} = r
  Big{a, k}

# a's first n limbs as a Big: the zero limbs on top dropped
def norm(a: Array<U32>, +n: U32) -> Big:
  norm.at(L.top(a, 0, n))

def nz(+v: U32) -> U32:
  Bool.to_u32(Bool.not(U32.is_zero(v)))

# Making and reading
# ------------------

def zero() -> Big:
  Big{fresh(2), 0}

def from_u32(+v: U32) -> Big:
  Big{Array.set(U32, fresh(2), 0, v), nz(v)}

def is_zero(x: Big) -> Big & Bool:
  Big{a, +n} = x
  (Big{a, n}, U32.is_zero(n))

# the low limb (0 for zero), x handed back
def low.at(+n: U32, r: Array<U32> & U32) -> Big & U32:
  (a, +v) = r
  (Big{a, n}, (v .&. (0 - nz(n)) : U32))

def low(x: Big) -> Big & U32:
  Big{a, +n} = x
  low.at(n, Array.get(U32, a, 0))

def clone.at(+n: U32, r: Array<U32> & Array<U32>) -> Big & Big:
  (a, b) = r
  (Big{a, n}, Big{b, n})

def clone(x: Big) -> Big & Big:
  Big{a, +n} = x
  clone.at(n, Array.clone(U32, a))

# Comparing
# ---------

def cmp.fin(+n: U32, r: L.TwoC) -> (Big & Big) & Cmp:
  L.TwoC{a, b, o} = r
  ((Big{a, n}, Big{b, n}), o)

def cmp.n(x: Array<U32>, +n: U32, y: Array<U32>, o: Cmp) -> (Big & Big) & Cmp:
  match o:
    case EQ{}:
      cmp.fin(n, L.cmp_n(x, 0, y, 0, n))
    case LT{}:
      ((Big{x, n}, Big{y, n}), LT{})
    case GT{}:
      ((Big{x, n}, Big{y, n}), GT{})

def cmp.sizes(x: Array<U32>, +n: U32, y: Array<U32>, +m: U32, o: Cmp) -> (Big & Big) & Cmp:
  match o:
    case EQ{}:
      cmp.n(x, n, y, EQ{})
    case LT{}:
      ((Big{x, n}, Big{y, m}), LT{})
    case GT{}:
      ((Big{x, n}, Big{y, m}), GT{})

# x against y, both handed back
def cmp(x: Big, y: Big) -> (Big & Big) & Cmp:
  Big{a, +n} = x
  Big{b, +m} = y
  cmp.sizes(a, n, b, m, U32.cmp(n, m))

# One-limb operands
# -----------------

# x + v
def add_u32.fin(+k: U32, r: L.One) -> Big:
  L.One{a, +c} = r
  norm(Array.set(U32, a, k, c), (k + 1 : U32))

def mul_u32.fin(+n: U32, r: L.One) -> Big:
  L.One{a, +c} = r
  norm(Array.set(U32, a, n, c), (n + 1 : U32))

# x * k
def mul_u32(x: Big, +k: U32) -> Big:
  Big{a, +n} = x
  mul_u32.fin(n, L.mul_1(room(a, n, (n + 1 : U32)), 0, n, k, 0))

def addmul.fin(+k: U32, +m: U32, +xn: U32, r: L.Two) -> Big & Big:
  L.Two{a, b, +c} = r
  (add_u32.fin(k, L.add_1(a, xn, (k - xn : U32), c)), Big{b, xn})

# r + x * k; x handed back
def addmul_u32(r: Big, x: Big, +k: U32) -> Big & Big:
  Big{a, +n} = r
  Big{b, +m} = x
  +k2 = U32.max(n, m)
  addmul.fin(k2, n, m, L.addmul_1(L.fill(room(a, n, (k2 + 1 : U32)), n, (k2 - n : U32), 0), 0, b, 0, m, k))

# Dividing
# --------

# Knuth's algorithm D (TAOCP 4.3.1), on 32-bit limbs: the divisor shifted
# so its top bit is set, each quotient limb guessed from the remainder's top
# three limbs and the divisor's top two, and at most once too large.

type Div is Type:
  Div{u: Array<U32>, v: Array<U32>, q: Array<U32>}

def top_word() -> U32:
  (0 - 1 : U32)

# the guess q, its remainder r over v1 (o: r overflowed a word), less one
# while q v2 > r B + u0 (at most twice)
# whether q v2 > r B + u0
def qhat.big(+q: U32, +r: U32, +u0: U32, +v2: U32) -> Bool:
  Nat.is_lt((U32.to_nat(r) * L.base() + U32.to_nat(u0) : Nat), (U32.to_nat(q) * U32.to_nat(v2) : Nat))

def qhat.fix(f: Nat, +q: U32, +r: U32, +u0: U32, +v1: U32, +v2: U32, o: Bool, big: Bool) -> U32:
  match f o big:
    case 1n+p False{} True{}:
      +r2 = (r + v1 : U32)
      qhat.fix(p, (q - 1 : U32), r2, u0, v1, v2, U32.is_lt(r2, v1), qhat.big((q - 1 : U32), r2, u0, v2))
    case _ _ _:
      q

def qhat.if(+u2: U32, +u1: U32, +u0: U32, +v1: U32, +v2: U32, eq: Bool) -> U32:
  match eq:
    case True{}:
      +r = (u1 + v1 : U32)
      qhat.fix(2n, top_word(), r, u0, v1, v2, U32.is_lt(r, v1), qhat.big(top_word(), r, u0, v2))
    case False{}:
      +p = (U32.to_nat(u2) * L.base() + U32.to_nat(u1) : Nat)
      +q = U32.from_nat(Nat.div(p, U32.to_nat(v1)))
      +r = U32.from_nat(Nat.mod(p, U32.to_nat(v1)))
      qhat.fix(2n, q, r, u0, v1, v2, False{}, qhat.big(q, r, u0, v2))

# the quotient limb's guess from the remainder's top u2 u1 u0
def qhat(+u2: U32, +u1: U32, +u0: U32, +v1: U32, +v2: U32) -> U32:
  qhat.if(u2, u1, u0, v1, v2, U32.is_eq(u2, v1))

# u[j..j+m] less v q; added back once if that went below 0
def div.back(+j: U32, +m: U32, +q: U32, qs: Array<U32>, r: L.Two) -> Div:
  L.Two{u, v, c} = r
  Div{u, v, Array.set(U32, qs, j, (q - 1 : U32))}

def div.neg(+j: U32, +m: U32, +q: U32, qs: Array<U32>, u: Array<U32>, v: Array<U32>, neg: Bool) -> Div:
  match neg:
    case False{}:
      Div{u, v, Array.set(U32, qs, j, q)}
    case True{}:
      div.back(j, m, q, qs, L.add_n(u, j, v, 0, m, 0))

def div.sub(+j: U32, +m: U32, +q: U32, +u2: U32, qs: Array<U32>, r: L.Two) -> Div:
  L.Two{u, v, +b} = r
  div.neg(j, m, q, qs, u, v, U32.is_lt(u2, b))

def div.u0(+j: U32, +m: U32, +v1: U32, +v2: U32, +u2: U32, +u1: U32, v: Array<U32>, qs: Array<U32>, r: Array<U32> & U32) -> Div:
  (u, +u0) = r
  +q = qhat(u2, u1, u0, v1, v2)
  div.sub(j, m, q, u2, qs, L.submul_1(u, j, v, 0, m, q))

def div.u1(+j: U32, +m: U32, +v1: U32, +v2: U32, +u2: U32, v: Array<U32>, qs: Array<U32>, r: Array<U32> & U32) -> Div:
  (u, +u1) = r
  div.u0(j, m, v1, v2, u2, u1, v, qs, Array.get(U32, u, (j + m - 2 : U32)))

def div.u2(+j: U32, +m: U32, +v1: U32, +v2: U32, v: Array<U32>, qs: Array<U32>, r: Array<U32> & U32) -> Div:
  (u, +u2) = r
  div.u1(j, m, v1, v2, u2, v, qs, Array.get(U32, u, (j + m - 1 : U32)))

def div.go(n: Nat, +j: U32, +m: U32, +v1: U32, +v2: U32, s: Div) -> Div:
  match n s:
    case 0n _:
      s
    case 1n+p Div{u, v, qs}:
      div.go(p, (j - 1 : U32), m, v1, v2, div.u2(j, m, v1, v2, v, qs, Array.get(U32, u, (j + m : U32))))

type DivMod is Type:
  DivMod{q: Big, r: Big, y: Big}

def div.rem(+s: U32, +m: U32, u: Array<U32>, z: Bool) -> Big:
  match z:
    case True{}:
      norm(u, m)
    case False{}:
      norm(one_a(L.rshift(u, 0, m, s)), m)

def div.fin(+n: U32, +m: U32, +s: U32, b: Array<U32>, r: Div) -> DivMod:
  Div{u, v, qs} = r
  DivMod{norm(qs, (n - m + 1 : U32)), div.rem(s, m, u, U32.is_zero(s)), Big{b, m}}

def div.v2(+n: U32, +m: U32, +s: U32, +v1: U32, b: Array<U32>, u: Array<U32>, r: Array<U32> & U32) -> DivMod:
  (v, +v2) = r
  div.fin(n, m, s, b, div.go(U32.to_nat((n - m + 1 : U32)), (n - m : U32), m, v1, v2, Div{u, v, fresh((n - m + 1 : U32))}))

def div.v1(+n: U32, +m: U32, +s: U32, b: Array<U32>, u: Array<U32>, r: Array<U32> & U32) -> DivMod:
  (v, +v1) = r
  div.v2(n, m, s, v1, b, u, Array.get(U32, v, (m - 2 : U32)))

def set_carry(+n: U32, r: L.One) -> Array<U32>:
  L.One{a, +c} = r
  Array.set(U32, a, n, c)

# a << s, s 0 to 31, its carry limb at n
def shift_in(+n: U32, +s: U32, a: Array<U32>, z: Bool) -> Array<U32>:
  match z:
    case True{}:
      Array.set(U32, a, n, 0)
    case False{}:
      set_carry(n, L.lshift(a, 0, n, s))

def div.cp(+n: U32, +m: U32, +s: U32, u: Array<U32>, r: L.Two) -> DivMod:
  L.Two{v, b, c} = r
  div.v1(n, m, s, b, shift_in(n, s, room(u, n, (n + 1 : U32)), U32.is_zero(s)), Array.get(U32, shift_in(m, s, v, U32.is_zero(s)), (m - 1 : U32)))

def div.top(+n: U32, +m: U32, a: Array<U32>, r: Array<U32> & U32) -> DivMod:
  (b2, +t) = r
  +s = U32.from_nat((32n - nbits(t) : Nat))
  div.cp(n, m, s, a, L.copy(fresh((m + 1 : U32)), 0, b2, 0, m))

def div.one.fin(+n: U32, b: Array<U32>, r: L.One) -> DivMod:
  L.One{a, +c} = r
  DivMod{norm(a, n), from_u32(c), Big{b, 1}}

def div.one.at(+n: U32, a: Array<U32>, r: Array<U32> & U32) -> DivMod:
  (b, +d) = r
  div.one.fin(n, b, L.divrem_1(a, 0, n, d, 0))

# r - x k of either sign
# ----------------------

type SubS is Type:
  SubS{d: Big, x: Big, neg: Bool}

def submul_s.neg(+k: U32, +m: U32, a: Array<U32>, b: Array<U32>, neg: Bool) -> SubS:
  match neg:
    case True{}:
      SubS{norm(one_a(L.neg(a, 0, k)), k), Big{b, m}, True{}}
    case False{}:
      SubS{norm(a, k), Big{b, m}, False{}}

def submul_s.fin(+k: U32, +m: U32, b: Array<U32>, r: L.One) -> SubS:
  L.One{a, +w} = r
  submul_s.neg(k, m, a, b, Bool.not(U32.is_zero(w)))

def submul_s.lo(+k: U32, +m: U32, r: L.Two) -> SubS:
  L.Two{a, b, +c} = r
  submul_s.fin(k, m, b, L.sub_1(a, m, (k - m : U32), c))

# |r - x k|, x handed back, and whether r - x k is negative (mpz_submul_ui's
# magnitude step): the subtraction in two's complement over one limb more
# than either, negated if it borrowed
def submul_s(r: Big, x: Big, +k: U32) -> SubS:
  Big{a, +n} = r
  Big{b, +m} = x
  +k2 = (U32.max(n, m) + 1 : U32)
  submul_s.lo(k2, m, L.submul_1(L.fill(room(a, n, k2), n, (k2 - n : U32), 0), 0, b, 0, m, k))

# One quotient limb
# -----------------

# When x < B y (x one limb longer at most, its top limb below y's), the
# quotient is one limb: guessed from the top words of x and y as the
# shifted numbers have them, x - q y in place, added back once if it went
# below 0. No shifted copies; one pass.

# h's word of h:l shifted left s (1 to 31; h for 0)
def sh(+h: U32, +l: U32, +s: Nat, z: Bool) -> U32:
  match z:
    case True{}:
      h
    case False{}:
      (U32.shln(h, s) .|. U32.shrn(l, (32n - s : Nat)) : U32)

# a[i], or 0 if not ok
def rdg(a: Array<U32>, +i: U32, ok: Bool) -> Array<U32> & U32:
  match ok:
    case True{}:
      Array.get(U32, a, i)
    case False{}:
      (a, 0)

def fast.done(+n: U32, +m: U32, +q: U32, r: L.Two) -> DivMod:
  L.Two{a, b, +c} = r
  DivMod{from_u32((q - 1 : U32)), norm(one_a(L.add_1(a, m, (n - m : U32), c)), n), Big{b, m}}

def fast.neg(+n: U32, +m: U32, +q: U32, a: Array<U32>, b: Array<U32>, neg: Bool) -> DivMod:
  match neg:
    case False{}:
      DivMod{from_u32(q), norm(a, n), Big{b, m}}
    case True{}:
      fast.done(n, m, q, L.add_n(a, 0, b, 0, m, 0))

def fast.back(+n: U32, +m: U32, +q: U32, b: Array<U32>, r: L.One) -> DivMod:
  L.One{a, +w} = r
  fast.neg(n, m, q, a, b, Bool.not(U32.is_zero(w)))

def fast.sub(+n: U32, +m: U32, +q: U32, r: L.Two) -> DivMod:
  L.Two{a, b, +c} = r
  fast.back(n, m, q, b, L.sub_1(a, m, (n - m : U32), c))

def fast.q(+n: U32, +m: U32, +q: U32, a: Array<U32>, b: Array<U32>) -> DivMod:
  fast.sub(n, m, q, L.submul_1(a, 0, b, 0, m, q))

def fast.x3(+n: U32, +m: U32, +s: Nat, +xt: U32, +y1: U32, +y2: U32, +y3: U32, +x1: U32, +x2: U32, b: Array<U32>, r: Array<U32> & U32) -> DivMod:
  (a, +x3) = r
  +z = U32.is_zero(U32.from_nat(s))
  fast.q(n, m, qhat(sh(xt, x1, s, z), sh(x1, x2, s, z), sh(x2, x3, s, z), sh(y1, y2, s, z), sh(y2, y3, s, z)), a, b)

def fast.x2(+n: U32, +m: U32, +s: Nat, +xt: U32, +y1: U32, +y2: U32, +y3: U32, +x1: U32, b: Array<U32>, r: Array<U32> & U32) -> DivMod:
  (a, +x2) = r
  fast.x3(n, m, s, xt, y1, y2, y3, x1, x2, b, rdg(a, (m - 3 : U32), U32.is_lt(2, m)))

def fast.x1(+n: U32, +m: U32, +s: Nat, +xt: U32, +y1: U32, +y2: U32, +y3: U32, b: Array<U32>, r: Array<U32> & U32) -> DivMod:
  (a, +x1) = r
  fast.x2(n, m, s, xt, y1, y2, y3, x1, b, Array.get(U32, a, (m - 2 : U32)))

def fast.y3(+n: U32, +m: U32, +s: Nat, +xt: U32, +y1: U32, +y2: U32, a: Array<U32>, r: Array<U32> & U32) -> DivMod:
  (b, +y3) = r
  fast.x1(n, m, s, xt, y1, y2, y3, b, Array.get(U32, a, (m - 1 : U32)))

def fast.y2(+n: U32, +m: U32, +s: Nat, +xt: U32, +y1: U32, a: Array<U32>, r: Array<U32> & U32) -> DivMod:
  (b, +y2) = r
  fast.y3(n, m, s, xt, y1, y2, a, rdg(b, (m - 3 : U32), U32.is_lt(2, m)))

def div.pick(+n: U32, +m: U32, +yt: U32, +xt: U32, a: Array<U32>, b: Array<U32>, fast: Bool) -> DivMod:
  match fast:
    case True{}:
      fast.y2(n, m, (32n - nbits(yt) : Nat), (xt .&. (0 - Bool.to_u32(U32.is_eq(n, (m + 1 : U32)))) : U32), yt, a, Array.get(U32, b, (m - 2 : U32)))
    case False{}:
      div.top(n, m, a, (b, yt))

def div.xt(+n: U32, +m: U32, +yt: U32, b: Array<U32>, r: Array<U32> & U32) -> DivMod:
  (a, +xt) = r
  div.pick(n, m, yt, xt, a, b, Bool.or(U32.is_eq(n, m), Bool.and(U32.is_eq(n, (m + 1 : U32)), U32.is_lt(xt, yt))))

def div.yt(+n: U32, +m: U32, a: Array<U32>, r: Array<U32> & U32) -> DivMod:
  (b, +yt) = r
  div.xt(n, m, yt, b, Array.get(U32, a, (n - 1 : U32)))

def div.how(a: Array<U32>, +n: U32, b: Array<U32>, +m: U32, small: Bool, one: Bool) -> DivMod:
  match small one:
    case True{} _:
      DivMod{zero(), Big{a, n}, Big{b, m}}
    case False{} True{}:
      div.one.at(n, a, Array.get(U32, b, 0))
    case False{} False{}:
      div.yt(n, m, a, Array.get(U32, b, (m - 1 : U32)))

# x / y and x mod y, y handed back (x / 0 is 0, x mod 0 is x)
def divmod_by(x: Big, y: Big) -> DivMod:
  Big{a, +n} = x
  Big{b, +m} = y
  div.how(a, n, b, m, Bool.or((n < m : U32), U32.is_zero(m)), U32.is_eq(m, 1))
