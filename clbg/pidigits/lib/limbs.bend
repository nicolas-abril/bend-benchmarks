# Origin: gralha-bignum, bend2-libs (nicolas-abril/bend2-libs) bignum/limbs.bend at commit 7a3a63c.
# Licence: MIT (LICENSES/bend2-libs-MIT).
# A trimmed copy: only the definitions clbg/pidigits uses, each as the library
# writes it, so the copy can be refreshed from the library.
#
# gralha-bignum limbs: GMP's mpn layer on 32-bit limbs. A number is a run of
# limbs in an Array<U32>, least significant first, given by its array, its
# offset and its count; the loops below work on such runs in place. Each
# answers its arrays back with a carry, borrow or remainder word.
#
# A limb product with its addends is a Nat below 2^64: U32.to_nat(v) *
# U32.to_nat(k) + U32.to_nat(u) is at most 2^64 - 2^32, so lo and hi read
# its two words. (A Bend whose compiler keeps such a Nat in one 64-bit word
# runs it as one widening multiply; an older one stops at 2^48.) A loop
# carries the high word h of the last product and an add's carry bit f
# apart: the add of the low word, h and f is the add-with-carry idiom,
# which clang turns into one add-with-carry instruction a limb, off the
# multiply's path.
import Base

# Words
# -----

# 2^32
def base() -> Nat:
  Nat.mul(65536n, 65536n)

# the high word of a Nat below 2^64
def hi(p: Nat) -> U32:
  U32.from_nat(Nat.div(p, base()))

# its low word
def lo(p: Nat) -> U32:
  U32.from_nat(p)

def bit(b: Bool) -> U32:
  Bool.to_u32(b)

# Results
# -------

# an array and a word
type One is Type:
  One{a: Array<U32>, c: U32}

# two arrays and a word
type Two is Type:
  Two{a: Array<U32>, x: Array<U32>, c: U32}

# two arrays and an order
type TwoC is Type:
  TwoC{a: Array<U32>, x: Array<U32>, o: Cmp}

# a multiply loop's state: the high word h and the carry bit f
type Mac is Type:
  Mac{a: Array<U32>, x: Array<U32>, h: U32, f: U32}

type Mac1 is Type:
  Mac1{a: Array<U32>, h: U32, f: U32}

def mac.out(r: Mac) -> Two:
  Mac{a, x, +h, +f} = r
  Two{a, x, (h + f : U32)}

def mac1.out(r: Mac1) -> One:
  Mac1{a, +h, +f} = r
  One{a, (h + f : U32)}

# a[i] = e's low word + h + f; e's high word and the add's carry go on.
# h + f stays a word: e is at most 2^64 - 2^32, so h at most 2^32 - 2.
def mac.put(a: Array<U32>, x: Array<U32>, +i: U32, +e: Nat, +h: U32, +f: U32) -> Mac:
  +l = lo(e)
  +s = (l + h : U32)
  +t = (s + f : U32)
  Mac{Array.set(U32, a, i, t), x, hi(e), (bit((s < l : U32)) .|. bit((t < s : U32)) : U32)}

# the same, the complement stored (submul)
def mac.putn(a: Array<U32>, x: Array<U32>, +i: U32, +e: Nat, +h: U32, +f: U32) -> Mac:
  +l = lo(e)
  +s = (l + h : U32)
  +t = (s + f : U32)
  Mac{Array.set(U32, a, i, U32.not(t)), x, hi(e), (bit((s < l : U32)) .|. bit((t < s : U32)) : U32)}

def mac1.put(a: Array<U32>, +i: U32, +e: Nat, +h: U32, +f: U32) -> Mac1:
  +l = lo(e)
  +s = (l + h : U32)
  +t = (s + f : U32)
  Mac1{Array.set(U32, a, i, t), hi(e), (bit((s < l : U32)) .|. bit((t < s : U32)) : U32)}

# Multiply by a word
# ------------------

# a[i..i+n) = a[i..i+n) * k + c; the carry out (mpn_mul_1)
def mul_1.a(+i: U32, +k: U32, +h: U32, +f: U32, r: Array<U32> & U32) -> Mac1:
  (a, +v) = r
  mac1.put(a, i, (U32.to_nat(v) * U32.to_nat(k) : Nat), h, f)

def mul_1.go(n: Nat, +i: U32, +k: U32, s: Mac1) -> Mac1:
  match n s:
    case 0n _:
      s
    case 1n+p Mac1{a, +h, +f}:
      mul_1.go(p, (i + 1 : U32), k, mul_1.a(i, k, h, f, Array.get(U32, a, i)))

def mul_1(a: Array<U32>, +i: U32, +n: U32, +k: U32, +c: U32) -> One:
  mac1.out(mul_1.go(U32.to_nat(n), i, k, Mac1{a, c, 0}))

# a[i..i+n) += x[j..j+n) * k; the carry out (mpn_addmul_1)
def addmul_1.a(x: Array<U32>, +v: U32, +i: U32, +k: U32, +h: U32, +f: U32, r: Array<U32> & U32) -> Mac:
  (a, +u) = r
  mac.put(a, x, i, (U32.to_nat(v) * U32.to_nat(k) + U32.to_nat(u) : Nat), h, f)

def addmul_1.x(a: Array<U32>, +i: U32, +k: U32, +h: U32, +f: U32, r: Array<U32> & U32) -> Mac:
  (x, +v) = r
  addmul_1.a(x, v, i, k, h, f, Array.get(U32, a, i))

def addmul_1.go(n: Nat, +i: U32, +j: U32, +k: U32, s: Mac) -> Mac:
  match n s:
    case 0n _:
      s
    case 1n+p Mac{a, x, +h, +f}:
      addmul_1.go(p, (i + 1 : U32), (j + 1 : U32), k, addmul_1.x(a, i, k, h, f, Array.get(U32, x, j)))

def addmul_1(a: Array<U32>, +i: U32, x: Array<U32>, +j: U32, +n: U32, +k: U32) -> Two:
  mac.out(addmul_1.go(U32.to_nat(n), i, j, k, Mac{a, x, 0, 0}))

# a[i..i+n) -= x[j..j+n) * k; the borrow out (mpn_submul_1). It is addmul on
# the complement: not(a) + x k, complemented back, carries what a - x k
# borrows.
def submul_1.a(x: Array<U32>, +v: U32, +i: U32, +k: U32, +h: U32, +f: U32, r: Array<U32> & U32) -> Mac:
  (a, +u) = r
  mac.putn(a, x, i, (U32.to_nat(v) * U32.to_nat(k) + U32.to_nat(U32.not(u)) : Nat), h, f)

def submul_1.x(a: Array<U32>, +i: U32, +k: U32, +h: U32, +f: U32, r: Array<U32> & U32) -> Mac:
  (x, +v) = r
  submul_1.a(x, v, i, k, h, f, Array.get(U32, a, i))

def submul_1.go(n: Nat, +i: U32, +j: U32, +k: U32, s: Mac) -> Mac:
  match n s:
    case 0n _:
      s
    case 1n+p Mac{a, x, +h, +f}:
      submul_1.go(p, (i + 1 : U32), (j + 1 : U32), k, submul_1.x(a, i, k, h, f, Array.get(U32, x, j)))

def submul_1(a: Array<U32>, +i: U32, x: Array<U32>, +j: U32, +n: U32, +k: U32) -> Two:
  mac.out(submul_1.go(U32.to_nat(n), i, j, k, Mac{a, x, 0, 0}))

# Add and subtract
# ----------------

# a[i..i+n) += x[j..j+n) + c, c a bit; the carry out (mpn_add_n)
def add_n.a(x: Array<U32>, +v: U32, +i: U32, +c: U32, r: Array<U32> & U32) -> Two:
  (a, +u) = r
  +s = (u + v : U32)
  +t = (s + c : U32)
  Two{Array.set(U32, a, i, t), x, (bit((s < u : U32)) .|. bit((t < s : U32)) : U32)}

def add_n.x(a: Array<U32>, +i: U32, +c: U32, r: Array<U32> & U32) -> Two:
  (x, +v) = r
  add_n.a(x, v, i, c, Array.get(U32, a, i))

def add_n.go(n: Nat, +i: U32, +j: U32, s: Two) -> Two:
  match n s:
    case 0n _:
      s
    case 1n+p Two{a, x, +c}:
      add_n.go(p, (i + 1 : U32), (j + 1 : U32), add_n.x(a, i, c, Array.get(U32, x, j)))

def add_n(a: Array<U32>, +i: U32, x: Array<U32>, +j: U32, +n: U32, +c: U32) -> Two:
  add_n.go(U32.to_nat(n), i, j, Two{a, x, c})

# an array and a flag
type OneB is Type:
  OneB{a: Array<U32>, c: Bool}

def one(r: OneB) -> One:
  OneB{a, c} = r
  One{a, bit(c)}

# a[i..i+n) += c; the carry out, the loop ending where the carry does
# (mpn_add_1)
def add_1.at(+i: U32, r: Array<U32> & U32) -> OneB:
  (a, +u) = r
  +s = (u + 1 : U32)
  OneB{Array.set(U32, a, i, s), U32.is_zero(s)}

def add_1.go(n: Nat, +i: U32, s: OneB) -> OneB:
  match n s:
    case 1n+p OneB{a, True{}}:
      add_1.go(p, (i + 1 : U32), add_1.at(i, Array.get(U32, a, i)))
    case _ r:
      r

def add_1.first(+i: U32, +c: U32, r: Array<U32> & U32) -> OneB:
  (a, +u) = r
  +s = (u + c : U32)
  OneB{Array.set(U32, a, i, s), (s < u : U32)}

def add_1.n(n: Nat, a: Array<U32>, +i: U32, +c: U32) -> One:
  match n:
    case 0n:
      One{a, c}
    case 1n+p:
      one(add_1.go(p, (i + 1 : U32), add_1.first(i, c, Array.get(U32, a, i))))

def add_1(a: Array<U32>, +i: U32, +n: U32, +c: U32) -> One:
  add_1.n(U32.to_nat(n), a, i, c)

# a[i..i+n) -= b; the borrow out (mpn_sub_1)
def sub_1.at(+i: U32, r: Array<U32> & U32) -> OneB:
  (a, +u) = r
  OneB{Array.set(U32, a, i, (u - 1 : U32)), U32.is_zero(u)}

def sub_1.go(n: Nat, +i: U32, s: OneB) -> OneB:
  match n s:
    case 1n+p OneB{a, True{}}:
      sub_1.go(p, (i + 1 : U32), sub_1.at(i, Array.get(U32, a, i)))
    case _ r:
      r

def sub_1.first(+i: U32, +b: U32, r: Array<U32> & U32) -> OneB:
  (a, +u) = r
  OneB{Array.set(U32, a, i, (u - b : U32)), (u < b : U32)}

def sub_1.n(n: Nat, a: Array<U32>, +i: U32, +b: U32) -> One:
  match n:
    case 0n:
      One{a, b}
    case 1n+p:
      one(sub_1.go(p, (i + 1 : U32), sub_1.first(i, b, Array.get(U32, a, i))))

def sub_1(a: Array<U32>, +i: U32, +n: U32, +b: U32) -> One:
  sub_1.n(U32.to_nat(n), a, i, b)

# a[i..i+n) = 2^(32 n) - a[i..i+n) mod 2^(32 n), in place; 1 unless it was 0
# (mpn_neg)
def neg.at(+i: U32, +c: U32, r: Array<U32> & U32) -> One:
  (a, +u) = r
  +t = (U32.not(u) + c : U32)
  One{Array.set(U32, a, i, t), bit((t < c : U32))}

def neg.go(n: Nat, +i: U32, s: One) -> One:
  match n s:
    case 0n _:
      s
    case 1n+p One{a, +c}:
      neg.go(p, (i + 1 : U32), neg.at(i, c, Array.get(U32, a, i)))

def neg.out(r: One) -> One:
  One{a, +c} = r
  One{a, (1 - c : U32)}

def neg(a: Array<U32>, +i: U32, +n: U32) -> One:
  neg.out(neg.go(U32.to_nat(n), i, One{a, 1}))

# Copy, fill, compare
# -------------------

# a[i..i+n) = x[j..j+n) (MPN_COPY)
def copy.put(a: Array<U32>, +i: U32, r: Array<U32> & U32) -> Two:
  (x, +v) = r
  Two{Array.set(U32, a, i, v), x, 0}

def copy.go(n: Nat, +i: U32, +j: U32, s: Two) -> Two:
  match n s:
    case 0n _:
      s
    case 1n+p Two{a, x, c}:
      copy.go(p, (i + 1 : U32), (j + 1 : U32), copy.put(a, i, Array.get(U32, x, j)))

def copy(a: Array<U32>, +i: U32, x: Array<U32>, +j: U32, +n: U32) -> Two:
  copy.go(U32.to_nat(n), i, j, Two{a, x, 0})

# a[i..i+n) = v
def fill.go(n: Nat, +i: U32, +v: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      fill.go(p, (i + 1 : U32), v, Array.set(U32, a, i, v))

def fill(a: Array<U32>, +i: U32, +n: U32, +v: U32) -> Array<U32>:
  fill.go(U32.to_nat(n), i, v, a)

# a[i..i+n) against x[j..j+n), from the top limb down (mpn_cmp)
def cmp_n.v(a: Array<U32>, +u: U32, r: Array<U32> & U32) -> TwoC:
  (x, +v) = r
  TwoC{a, x, U32.cmp(u, v)}

def cmp_n.u(x: Array<U32>, +j: U32, r: Array<U32> & U32) -> TwoC:
  (a, +u) = r
  cmp_n.v(a, u, Array.get(U32, x, j))

def cmp_n.go(n: Nat, +i: U32, +j: U32, s: TwoC) -> TwoC:
  match n s:
    case 1n+p TwoC{a, x, EQ{}}:
      cmp_n.go(p, (i - 1 : U32), (j - 1 : U32), cmp_n.u(x, j, Array.get(U32, a, i)))
    case _ r:
      r

def cmp_n(a: Array<U32>, +i: U32, x: Array<U32>, +j: U32, +n: U32) -> TwoC:
  cmp_n.go(U32.to_nat(n), (i + n - 1 : U32), (j + n - 1 : U32), TwoC{a, x, EQ{}})

# the count of a[i..i+n) less its zero limbs on top
type TopS is Type:
  TopS{a: Array<U32>, k: U32, z: Bool}

def top.at(+k: U32, r: Array<U32> & U32) -> TopS:
  (a, +u) = r
  TopS{a, k, U32.is_zero(u)}

def top.go(n: Nat, +i: U32, s: TopS) -> TopS:
  match n s:
    case 1n+p TopS{a, +k, True{}}:
      top.go(p, i, top.at((k - 1 : U32), Array.get(U32, a, (i + k - 2 : U32))))
    case _ r:
      r

def top.out(r: TopS) -> One:
  TopS{a, +k, z} = r
  One{a, k}

def top(a: Array<U32>, +i: U32, +n: U32) -> One:
  top.out(top.go(U32.to_nat(n), i, top.at(n, Array.get(U32, a, (i + n - 1 : U32)))))

# Shifts
# ------

# a[i..i+n) << s, s below 32, in place; the bits shifted out (mpn_lshift)
def lshift.at(+i: U32, +s: Nat, +t: Nat, +c: U32, r: Array<U32> & U32) -> One:
  (a, +u) = r
  One{Array.set(U32, a, i, (U32.shln(u, s) .|. c : U32)), U32.shrn(u, t)}

def lshift.go(n: Nat, +i: U32, +s: Nat, +t: Nat, r: One) -> One:
  match n r:
    case 0n _:
      r
    case 1n+p One{a, +c}:
      lshift.go(p, (i + 1 : U32), s, t, lshift.at(i, s, t, c, Array.get(U32, a, i)))

# s is 1 to 31
def lshift(a: Array<U32>, +i: U32, +n: U32, +s: U32) -> One:
  lshift.go(U32.to_nat(n), i, U32.to_nat(s), U32.to_nat((32 - s : U32)), One{a, 0})

# a[i..i+n) >> s, s 1 to 31, in place, the limbs from the top down; the bits
# shifted out, at the top of a word (mpn_rshift)
def rshift.at(+i: U32, +s: Nat, +t: Nat, +c: U32, r: Array<U32> & U32) -> One:
  (a, +u) = r
  One{Array.set(U32, a, i, (U32.shrn(u, s) .|. c : U32)), U32.shln(u, t)}

def rshift.go(n: Nat, +i: U32, +s: Nat, +t: Nat, r: One) -> One:
  match n r:
    case 0n _:
      r
    case 1n+p One{a, +c}:
      rshift.go(p, (i - 1 : U32), s, t, rshift.at(i, s, t, c, Array.get(U32, a, i)))

def rshift(a: Array<U32>, +i: U32, +n: U32, +s: U32) -> One:
  rshift.go(U32.to_nat(n), (i + n - 1 : U32), U32.to_nat(s), U32.to_nat((32 - s : U32)), One{a, 0})

# Divide by a word
# ----------------

# a[i..i+n) = (r 2^(32 n) + a[i..i+n)) / d, from the top down, d not 0, r
# below d; the remainder (mpn_divrem_1)
def divrem_1.at(+i: U32, +d: U32, +r: U32, s: Array<U32> & U32) -> One:
  (a, +u) = s
  +p = (U32.to_nat(r) * base() + U32.to_nat(u) : Nat)
  One{Array.set(U32, a, i, U32.from_nat(Nat.div(p, U32.to_nat(d)))), U32.from_nat(Nat.mod(p, U32.to_nat(d)))}

def divrem_1.go(n: Nat, +i: U32, +d: U32, s: One) -> One:
  match n s:
    case 0n _:
      s
    case 1n+p One{a, +r}:
      divrem_1.go(p, (i - 1 : U32), d, divrem_1.at(i, d, r, Array.get(U32, a, i)))

def divrem_1(a: Array<U32>, +i: U32, +n: U32, +d: U32, +r: U32) -> One:
  divrem_1.go(U32.to_nat(n), (i + n - 1 : U32), d, One{a, r})
