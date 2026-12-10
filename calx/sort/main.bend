# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/sort/sort.c, its
# input generated in the program by bench/inputs.calx's numbers generator;
# deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# sort: N 63-bit integers, N doubles in [0, 1e6) and S strings of 8 to 16
# lowercase letters, drawn as inputs.calx's `numbers` draws them (an
# integer and a double per index, then the strings), each list sorted with
# Base's List.sort, and the elements at k * len / 10 (k = 0 .. 10, the last
# clamped to len - 1) printed as `%lld %.6f %s`, as sort.c prints them.
# N = 400,000 and S = 80,000 times the length of IO.args (calx: 5,000,000
# and 1,000,000). A 64-bit value is a W, its high and low U32 halves. A
# double is kept as m = next >> 11, the 53-bit integer the double is
# m / 2^53 * 1e6 of: the doubles' order is the order of m, and `%.6f` is
# computed exactly from m with 16-bit-limb arithmetic.

import Base

# A 64-bit word: its high and low halves
type W is Data:
  W{hi: U32, lo: U32}

# The generator: xorshift64*
# ---------------------------

# the high half of a 32 x 32-bit product, from 16-bit halves
def mulhi(+a: U32, +b: U32) -> U32:
  +a0 = (a .&. 65535 : U32)
  +a1 = (a >> 16n : U32)
  +b0 = (b .&. 65535 : U32)
  +b1 = (b >> 16n : U32)
  +p01 = (a0 * b1 : U32)
  +p10 = (a1 * b0 : U32)
  +mid = (((a0 * b0 : U32) >> 16n) + (p01 .&. 65535) + (p10 .&. 65535) : U32)
  (a1 * b1 + (p01 >> 16n) + (p10 >> 16n) + (mid >> 16n) : U32)

# the state's three xor-shifts: s ^= s >> 12; s ^= s << 25; s ^= s >> 27
def step(s: W) -> W:
  W{+h0, +l0} = s
  +l1 = (l0 .^. ((l0 >> 12n) .|. (h0 << 20n)) : U32)
  +h1 = (h0 .^. (h0 >> 12n) : U32)
  +h2 = (h1 .^. ((h1 << 25n) .|. (l1 >> 7n)) : U32)
  +l2 = (l1 .^. (l1 << 25n) : U32)
  +l3 = (l2 .^. ((l2 >> 27n) .|. (h2 << 5n)) : U32)
  +h3 = (h2 .^. (h2 >> 27n) : U32)
  W{h3, l3}

# the output for a stepped state: the state times 0x2545F4914F6CDD1D
def out(s: W) -> W:
  W{+h, +l} = s
  W{(mulhi(l, 1332534557) + l * 625341585 + h * 1332534557 : U32),
    (l * 1332534557 : U32)}

# x >> 1 and x >> 11
def shr1(x: W) -> W:
  W{+h, +l} = x
  W{(h >> 1n : U32), ((l >> 1n) .|. (h << 31n) : U32)}

def shr11(x: W) -> W:
  W{+h, +l} = x
  W{(h >> 11n : U32), ((l >> 11n) .|. (h << 21n) : U32)}

# below(n) = (next >> 11) % n, for n < 2^16: the 53-bit value's high part
# times 2^32 mod n, plus its low part, mod n
def below.go(x: W, +n: U32) -> U32:
  W{+h, +l} = x
  (((h % n) * ((0 - n) % n) + l % n) % n : U32)

def below(o: W, +n: U32) -> U32:
  below.go(shr11(o), n)

# The input
# ---------

type G is Type:
  G{s: W, ints: List<&2, W>, fl: List<&2, W>}

# n indices: an integer (next >> 1), then a double (its m, next >> 11)
def gen(n: Nat, s: W, ints: List<&2, W>, fl: List<&2, W>) -> G:
  match n:
    case 0n:
      G{s, ints, fl}
    case 1n+p:
      +t1 = step(s)
      +t2 = step(t1)
      gen(p, t2, shr1(out(t1)) <> ints, shr11(out(t2)) <> fl)

# k letters, each 'a' + below(26), last drawn first in acc
def word(k: Nat, s: W, acc: String) -> W & String:
  match k:
    case 0n:
      (s, acc)
    case 1n+p:
      +t = step(s)
      word(p, t, SCon{Chr{(97 + below(out(t), 26) : U32)}, acc})

type SG is Type:
  SG{s: W, xs: List<&2, String>}

def strs.put(xs: List<&2, String>, r: W & String) -> SG:
  (s, w) = r
  SG{s, String.reverse(w) <> xs}

# a string: its length, 8 + below(9), then its letters
def strs.one(xs: List<&2, String>, +t: W) -> SG:
  strs.put(xs, word(U32.to_nat((8 + below(out(t), 9) : U32)), t, SNil{}))

def strs(n: Nat, g: SG) -> SG:
  match n:
    case 0n:
      g
    case 1n+p:
      SG{s, xs} = g
      strs(p, strs.one(xs, step(s)))

# The sorts' orders
# -----------------

def w.le(a: W, b: W) -> Bool:
  match a b:
    case W{+ah, +al} W{+bh, +bl}:
      Bool.or((ah < bh : U32), Bool.and(U32.is_eq(ah, bh), (al <= bl : U32)))

# The printed elements
# --------------------

# the index printed k-th: k * n / 10, at most n - 1
def target(+k: Nat, +n: Nat) -> Nat:
  +i = (k * n / 10n : Nat)
  Bool.pick(Nat, (i < n : Nat), i, (n - 1n : Nat))

# the elements of xs at the targets k .. 10, onto acc (the last first):
# eq says whether xs's head (index i) is at target k, last whether k is 10
# (the targets are distinct for n >= 11; built in reverse, since a cons
# around the recursive call fails to emit on bend2 opt/integration 0ddff6d2)
def pick(~A: Data, xs: List<&2, A>, +i: Nat, +k: Nat, +n: Nat, eq: Bool,
         last: Bool, acc: List<&2, A>) -> List<&2, A>:
  match xs eq last:
    case Nil{} _ _:
      acc
    case h <> xt True{} True{}:
      h <> acc
    case h <> xt True{} False{}:
      pick(~A, xt, (i + 1n : Nat), (k + 1n : Nat), n,
        Nat.is_eq((i + 1n : Nat), target((k + 1n : Nat), n)), Nat.is_eq(k, 9n),
        h <> acc)
    case h <> xt False{} l:
      pick(~A, xt, (i + 1n : Nat), k, n,
        Nat.is_eq((i + 1n : Nat), target(k, n)), l, acc)

def picks(~A: Data, xs: List<&2, A>, +n: Nat) -> List<&2, A>:
  List.reverse(&2, A, pick(~A, xs, 0n, 0n, n, Nat.is_eq(0n, target(0n, n)),
    False{}, Nil{}))

# Printing
# --------

def pad(k: Nat, +x: Nat) -> String:
  match k:
    case 0n:
      ""
    case 1n+p:
      pad(p, (x / 10n : Nat)) ++ Nat.show((x % 10n : Nat))

# a 63-bit integer: the 16-bit digits, high to low, divided by 10^6
def div6(ds: List<&2, Nat>, +q: Nat, +r: Nat) -> String:
  match ds:
    case Nil{}:
      Bool.pick(String, Nat.is_eq(q, 0n), Nat.show(r),
        Nat.show(q) ++ pad(6n, r))
    case +d <> t:
      +c = (r * 65536n + d : Nat)
      div6(t, (q * 65536n + c / 1000000n : Nat), (c % 1000000n : Nat))

def limb(+x: U32) -> Nat:
  U32.to_nat((x .&. 65535 : U32))

def show.int(x: W) -> String:
  W{+h, +l} = x
  div6([limb((h >> 16n : U32)), limb(h), limb((l >> 16n : U32)), limb(l)], 0n, 0n)

# Numbers as lists of 16-bit limbs (Nat), least significant first

def big.mul(xs: List<&2, Nat>, +c: Nat, +carry: Nat) -> List<&2, Nat>:
  match xs:
    case Nil{}:
      [(carry % 65536n : Nat), (carry / 65536n : Nat)]
    case +x <> t:
      +v = (x * c + carry : Nat)
      (v % 65536n : Nat) <> big.mul(t, c, (v / 65536n : Nat))

# the bit length: j is the bit position of xs's first limb
def big.bits(xs: List<&2, Nat>, +j: Nat, +acc: Nat) -> Nat:
  match xs:
    case Nil{}:
      acc
    case +x <> t:
      +l = (j + 1n + U32.log2(U32.from_nat(x)) : Nat)
      big.bits(t, (j + 16n : Nat), Bool.pick(Nat, Nat.is_eq(x, 0n), acc, l))

def big.drop(xs: List<&2, Nat>, k: Nat) -> List<&2, Nat>:
  match xs k:
    case Nil{} _:
      Nil{}
    case x <> t 0n:
      x <> t
    case x <> t 1n+p:
      big.drop(t, p)

# xs (most significant limb first) shifted right by b < 16 bits, the bits
# carried from above in c, onto acc (least significant first)
def big.shb(xs: List<&2, Nat>, +p: Nat, +c: Nat, acc: List<&2, Nat>) ->
  List<&2, Nat>:
  match xs:
    case Nil{}:
      acc
    case +x <> t:
      big.shb(t, p, (x % p : Nat),
        (x / p + c * (65536n / p) : Nat) <> acc)

def big.shr(xs: List<&2, Nat>, +k: Nat) -> List<&2, Nat>:
  big.shb(List.reverse(&2, Nat, big.drop(xs, (k / 16n : Nat))),
    Nat.pow(2n, (k % 16n : Nat)), 0n, Nil{})

# whether the bits of xs below bit k are all 0; w: k >= 16
def big.low0(xs: List<&2, Nat>, +k: Nat, w: Bool) -> Bool:
  match xs w:
    case Nil{} _:
      True{}
    case +x <> t True{}:
      Bool.and(Nat.is_eq(x, 0n),
        big.low0(t, (k - 16n : Nat), (k >= 32n : Nat)))
    case +x <> t False{}:
      Nat.is_eq((x % Nat.pow(2n, k) : Nat), 0n)

def big.inc(xs: List<&2, Nat>, +c: Nat) -> List<&2, Nat>:
  match xs:
    case Nil{}:
      [c]
    case +x <> t:
      +v = (x + c : Nat)
      (v % 65536n : Nat) <> big.inc(t, (v / 65536n : Nat))

def big.odd(xs: List<&2, Nat>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case +x <> t:
      Nat.is_eq((x % 2n : Nat), 1n)

def big.round.fin(q: List<&2, Nat>, up: Bool) -> List<&2, Nat>:
  match up:
    case True{}:
      big.inc(q, 1n)
    case False{}:
      q

# xs / 2^(k + 1) rounded to nearest, ties to even, from q2 = xs >> k and
# whether the bits below k are 0
def big.round.go(+q2: List<&2, Nat>, z: Bool) -> List<&2, Nat>:
  +q = big.shr(q2, 1n)
  big.round.fin(q, Bool.and(big.odd(q2), Bool.or(Bool.not(z), big.odd(q))))

# xs / 2^k rounded to nearest, ties to even
def big.round(+xs: List<&2, Nat>, +k: Nat) -> List<&2, Nat>:
  match k:
    case 0n:
      xs
    case 1n+p:
      big.round.go(big.shr(xs, p), big.low0(xs, p, (p >= 16n : Nat)))

def big.nat(xs: List<&2, Nat>) -> Nat:
  match xs:
    case Nil{}:
      0n
    case +x <> t:
      (x + 65536n * big.nat(t) : Nat)

# `%.6f` of the double m / 2^53 * 1e6: P = m * 10^6 rounded to 53
# significant bits is Q * 2^s, the double is Q / 2^(53 - s), and printf
# rounds Q * 10^6 / 2^(53 - s) to an integer, ties to even
def show.dbl.q(+q: List<&2, Nat>, +s: Nat) -> String:
  +r = big.nat(big.round(big.mul(q, 1000000n, 0n), (53n - s : Nat)))
  Nat.show((r / 1000000n : Nat)) ++ "." ++ pad(6n, (r % 1000000n : Nat))

def show.dbl.p(+p: List<&2, Nat>, +l: Nat) -> String:
  +s = Bool.pick(Nat, (l > 53n : Nat), (l - 53n : Nat), 0n)
  show.dbl.q(big.round(p, s), s)

def show.dbl(x: W) -> String:
  W{+h, +l} = x
  +p = big.mul([limb(l), limb((l >> 16n : U32)), limb(h), limb((h >> 16n : U32))],
    1000000n, 0n)
  show.dbl.p(p, big.bits(p, 0n, 0n))

def lines(ws: List<&2, W>, fs: List<&2, W>, ss: List<&2, String>) -> String:
  match ws fs ss:
    case w <> wt f <> ft s <> st:
      show.int(w) ++ " " ++ show.dbl(f) ++ " " ++ s ++ "\n" ++ lines(wt, ft, st)
    case _ _ _:
      ""

# The program
# -----------

def run.strs(ints: List<&2, W>, fl: List<&2, W>, +n: Nat, +ns: Nat, g: SG) ->
  String:
  SG{s, xs} = g
  lines(
    picks(~W, List.sort(~W, ~w.le, ints), n),
    picks(~W, List.sort(~W, ~w.le, fl), n),
    picks(~String, List.sort(~String, ~String.is_le, xs), ns))

def run(+n: Nat, +ns: Nat, g: G) -> String:
  G{s, ints, fl} = g
  run.strs(ints, fl, n, ns, strs(ns, SG{s, Nil{}}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +k : Nat = List.length(&1, String, args)
    +n : Nat = Nat.mul(400000n, k)
    +ns : Nat = Nat.mul(80000n, k)
    IO.write(run(n, ns, gen(n, W{0, 5150}, Nil{}, Nil{})))
