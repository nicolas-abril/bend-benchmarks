# Origin: gralha-bignum, bend2-libs (nicolas-abril/bend2-libs) bignum/int.bend at commit 7a3a63c.
# Licence: MIT (LICENSES/bend2-libs-MIT).
# A trimmed copy: only the definitions clbg/pidigits uses, each as the library
# writes it, so the copy can be refreshed from the library.
#
# gralha-bignum integers: a sign and a natural magnitude (nat.bend).
#
# Zero is never negative. Operations consume their operands, as nat.bend's
# do; divisions round toward zero (tdiv, like C and GMP's mpz_tdiv_qr) or
# toward minus infinity (fdiv, like Python's // and %).
import Base
import ./nat.bend as N

type Int is Type:
  Int{neg: Bool, m: N.Big}

def mk.z(neg: Bool, m: N.Big, z: Bool) -> Int:
  match z:
    case True{}:
      Int{False{}, m}
    case False{}:
      Int{neg, m}

def mk.at(neg: Bool, r: N.Big & Bool) -> Int:
  (m, z) = r
  mk.z(neg, m, z)

# the integer of sign neg (True for negative) and magnitude m
def mk(neg: Bool, m: N.Big) -> Int:
  mk.at(neg, N.is_zero(m))

def zero() -> Int:
  Int{False{}, N.zero()}

def neg(x: Int) -> Int:
  Int{s, m} = x
  mk(Bool.not(s), m)

def abs(x: Int) -> N.Big:
  Int{s, m} = x
  m

def clone.at(+s: Bool, r: N.Big & N.Big) -> Int & Int:
  (a, b) = r
  (Int{s, a}, Int{s, b})

def clone(x: Int) -> Int & Int:
  Int{+s, m} = x
  clone.at(s, N.clone(m))

def mul_u32(x: Int, +k: U32) -> Int:
  Int{s, a} = x
  mk(s, N.mul_u32(a, k))

# Multiples of a natural
# ----------------------

def am.pos(r: N.Big & N.Big) -> Int & N.Big:
  (a, x) = r
  (Int{False{}, a}, x)

def am.neg(r: N.SubS) -> Int & N.Big:
  N.SubS{d, x, +f} = r
  (mk(Bool.not(f), d), x)

# r + x k, x handed back (mpz_addmul_ui)
def addmul_u32(r: Int, x: N.Big, +k: U32) -> Int & N.Big:
  match r:
    case Int{False{}, a}:
      am.pos(N.addmul_u32(a, x, k))
    case Int{True{}, a}:
      am.neg(N.submul_s(a, x, k))

def sm.pos(r: N.SubS) -> Int & N.Big:
  N.SubS{d, x, +f} = r
  (mk(f, d), x)

def sm.neg(r: N.Big & N.Big) -> Int & N.Big:
  (a, x) = r
  (mk(True{}, a), x)

# r - x k, x handed back (mpz_submul_ui)
def submul_u32(r: Int, x: N.Big, +k: U32) -> Int & N.Big:
  match r:
    case Int{False{}, a}:
      sm.pos(N.submul_s(a, x, k))
    case Int{True{}, a}:
      sm.neg(N.addmul_u32(a, x, k))

def tdiv_n.at(+s: Bool, r: N.DivMod) -> Int & N.Big:
  N.DivMod{q, r2, y} = r
  (mk(s, q), y)

# x / y rounded toward zero, y a natural handed back (mpz_tdiv_q)
def tdiv_n(x: Int, y: N.Big) -> Int & N.Big:
  Int{+s, a} = x
  tdiv_n.at(s, N.divmod_by(a, y))
