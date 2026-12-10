# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/wordcount/wordcount.c,
# its input generated in the program by bench/inputs.calx's words
# generator (its Zipf draw in fixed point); deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# wordcount: make calx's English-like text (50,000 made-up words drawn by
# Zipf's law, some capitalized, with punctuation, twelve words to a line),
# lowercase it, split it into runs of ASCII letters, count them in Base's
# Map, and print the number of words, the number of distinct ones, and the
# 20 most common with their counts, ties by the word. 1,000,000 words times
# the length of IO.args (calx reads 5,000,000).

import Base

# xorshift64*, as bench/inputs.calx's Rng
# -----------------------------------------

# a 64-bit word as two U32 halves
type W is Data:
  W{hi: U32, lo: U32}

# the high half of a 32 x 32 product, from 16-bit halves
def mulhi(+a: U32, +b: U32) -> U32:
  +a0 = (a .&. 65535 : U32)
  +a1 = (a >> 16n : U32)
  +b0 = (b .&. 65535 : U32)
  +b1 = (b >> 16n : U32)
  +p01 = (a0 * b1 : U32)
  +p10 = (a1 * b0 : U32)
  +mid = (((a0 * b0 : U32) >> 16n) + (p01 .&. 65535) + (p10 .&. 65535) : U32)
  (a1 * b1 + (p01 >> 16n) + (p10 >> 16n) + (mid >> 16n) : U32)

# the state's three xorshifts: s ^= s >> 12; s ^= s << 25; s ^= s >> 27
def step(s: W) -> W:
  W{+h0, +l0} = s
  +l1 = (l0 .^. ((l0 >> 12n) .|. (h0 << 20n)) : U32)
  +h1 = (h0 .^. (h0 >> 12n) : U32)
  +h2 = (h1 .^. ((h1 << 25n) .|. (l1 >> 7n)) : U32)
  +l2 = (l1 .^. (l1 << 25n) : U32)
  +l3 = (l2 .^. ((l2 >> 27n) .|. (h2 << 5n)) : U32)
  +h3 = (h2 .^. (h2 >> 27n) : U32)
  W{h3, l3}

# the output of state s: s * 0x2545F4914F6CDD1D, the low 64 bits
def out(s: W) -> W:
  W{+h, +l} = s
  W{(mulhi(l, 1332534557) + l * 625341585 + h * 1332534557 : U32),
    (l * 1332534557 : U32)}

# (o >> 11) % n, for n below 2^17: the 53-bit value's high 21 bits, then
# its low 32 in two 16-bit steps, through Nat
def below.of(+n: Nat, o: W) -> U32:
  W{+h, +l} = o
  +lo = ((l >> 11n) .|. (h << 21n) : U32)
  +r1 = Nat.mod(U32.to_nat((h >> 11n : U32)), n)
  +r2 = Nat.mod(Nat.add(Nat.mul(r1, 65536n), U32.to_nat((lo >> 16n : U32))), n)
  U32.from_nat(Nat.mod(Nat.add(Nat.mul(r2, 65536n),
    U32.to_nat((lo .&. 65535 : U32))), n))

# rng.below(n) for the state s that rng.next() stepped to
def below(+n: Nat, s: W) -> U32:
  below.of(n, out(s))

# The text
# --------

# The vocabulary: 50,000 words, each of 2 + below(9) + below(4) letters,
# each letter the earlier of two drawn from "etaoinshrdlucmfwypvbgkqjxz"

def letter(s: String, n: Nat) -> Char:
  match s n:
    case SNil{} _:
      Chr{32}
    case SCon{c, t} 0n:
      c
    case SCon{c, t} 1n+p:
      letter(t, p)

# A state and a word
type LS is Data:
  LS{s: W, w: String}

# k letters after s, w the ones so far, last first
def letters(k: Nat, +s: W, w: String) -> LS:
  match k:
    case 0n:
      LS{s, String.reverse(w)}
    case 1n+p:
      +s1 = step(s)
      +s2 = step(s1)
      letters(p, s2, SCon{letter("etaoinshrdlucmfwypvbgkqjxz",
        U32.to_nat(U32.min(below(26n, s1), below(26n, s2)))), w})

type VG is Type:
  VG{s: W, k: U32, vocab: Array<String>}

def vword.put(+k: U32, vocab: Array<String>, ls: LS) -> VG:
  LS{s, w} = ls
  VG{s, (k + 1 : U32), Array.set(String, vocab, k, w)}

def vword(g: VG) -> VG:
  VG{+s, +k, vocab} = g
  +s1 = step(s)
  +s2 = step(s1)
  vword.put(k, vocab, letters(U32.to_nat((2 + below(9n, s1) + below(4n, s2) : U32)),
    s2, SNil{}))

def vocab(n: Nat, g: VG) -> VG:
  match n:
    case 0n:
      g
    case 1n+p:
      vocab(p, vword(g))

# Zipf's law in 43-bit fixed point: term r of the harmonic sum is 2^43 /
# (r + 1), rounded to nearest; cum[r] sums terms 0 .. r (calx: f64)

def two44() -> Nat:
  Nat.mul(Nat.mul(65536n, 65536n), 4096n)

def term(+r: Nat) -> Nat:
  Nat.div(Nat.add(Nat.div(two44(), 1n+r), 1n), 2n)

def total(n: Nat, +r: Nat, +tot: Nat) -> Nat:
  match n:
    case 0n:
      tot
    case 1n+p:
      total(p, 1n+r, Nat.add(tot, term(r)))

def cums(n: Nat, +r: Nat, +tot: Nat, a: Array<Nat>) -> Array<Nat>:
  match n:
    case 0n:
      a
    case 1n+p:
      +t = Nat.add(tot, term(r))
      cums(p, 1n+r, t, Array.set(Nat, a, U32.from_nat(r), t))

# The draw: x = floor(u * total / 2^53) for u = o >> 11, total's 16-bit
# digits t0, t1, t2; the product's digits are summed with their carries
def draw(+t0: Nat, +t1: Nat, +t2: Nat, o: W) -> Nat:
  W{+h, +l} = o
  +ul = ((l >> 11n) .|. (h << 21n) : U32)
  +uh = (h >> 11n : U32)
  +u0 = U32.to_nat((ul .&. 65535 : U32))
  +u1 = U32.to_nat((ul >> 16n : U32))
  +u2 = U32.to_nat((uh .&. 65535 : U32))
  +u3 = U32.to_nat((uh >> 16n : U32))
  +c0 = Nat.mul(u0, t0)
  +c1 = Nat.add(Nat.div(c0, 65536n), Nat.add(Nat.mul(u0, t1), Nat.mul(u1, t0)))
  +c2 = Nat.add(Nat.div(c1, 65536n),
    Nat.add(Nat.mul(u0, t2), Nat.add(Nat.mul(u1, t1), Nat.mul(u2, t0))))
  +c3 = Nat.add(Nat.div(c2, 65536n),
    Nat.add(Nat.mul(u1, t2), Nat.add(Nat.mul(u2, t1), Nat.mul(u3, t0))))
  +c4 = Nat.add(Nat.div(c3, 65536n), Nat.add(Nat.mul(u2, t2), Nat.mul(u3, t1)))
  +c5 = Nat.add(Nat.div(c4, 65536n), Nat.mul(u3, t2))
  Nat.add(Nat.mul(c5, 134217728n),
    Nat.add(Nat.mul(Nat.mod(c4, 65536n), 2048n), Nat.div(Nat.mod(c3, 65536n), 32n)))

# The binary search for the first rank whose cum is not below x: lo .. hi
type S is Type:
  S{cum: Array<Nat>, lo: U32, hi: U32, x: Nat}

def probe.fin(+lo: U32, +hi: U32, +mid: U32, +x: Nat, r: Array<Nat> & Nat) -> S:
  (a, +v) = r
  +go = (lo < hi : U32)
  +less = Nat.is_lt(v, x)
  S{a, Bool.pick(U32, go && less, (mid + 1 : U32), lo),
    Bool.pick(U32, go && Bool.not(less), mid, hi), x}

def probe(st: S) -> S:
  S{a, +lo, +hi, +x} = st
  +mid = ((lo + hi) / 2 : U32)
  probe.fin(lo, hi, mid, x, Array.get(Nat, a, mid))

# 17 halvings cover the 50,000 ranks; once lo = hi a probe changes nothing
def search(n: Nat, st: S) -> S:
  match n:
    case 0n:
      st
    case 1n+p:
      search(p, probe(st))

def capital(c: Bool, w: String) -> String:
  match c w:
    case True{} SCon{Chr{+x}, t}:
      SCon{Chr{(x - 32 : U32)}, t}
    case _ v:
      v

def punct(+p: U32) -> String:
  Bool.pick(String, U32.is_eq(p, 0), ".", Bool.pick(String, U32.is_eq(p, 1), ",",
    Bool.pick(String, U32.is_eq(p, 2), "'s", "")))

# The text so far: the state, the word count, total's digits, the
# vocabulary, the cums, and the words, last first
type Gen is Type:
  Gen{s: W, i: U32, t0: Nat, t1: Nat, t2: Nat, vocab: Array<String>,
      cum: Array<Nat>, acc: List<String>}

# the word, capitalized one time in 10, then '.', ',' or "'s" one time in
# 20 each, then ' ', or '\n' after every twelfth
def word.put(+s: W, +i: U32, +t0: Nat, +t1: Nat, +t2: Nat, cum: Array<Nat>,
             acc: List<String>, r: Array<String> & String) -> Gen:
  (voc, w) = r
  +s2 = step(s)
  +s3 = step(s2)
  Gen{s3, (i + 1 : U32), t0, t1, t2, voc, cum,
    (capital(U32.is_zero(below(10n, s2)), w) ++ punct(below(20n, s3))
      ++ Bool.pick(String, U32.is_eq((i % 12 : U32), 11), "\n", " ")) <> acc}

def word.found(+s: W, +i: U32, +t0: Nat, +t1: Nat, +t2: Nat,
               voc: Array<String>, acc: List<String>, st: S) -> Gen:
  S{cum, +lo, hi, x} = st
  word.put(s, i, t0, t1, t2, cum, acc, Array.get(String, voc, lo))

def word(g: Gen) -> Gen:
  Gen{+s, +i, +t0, +t1, +t2, voc, cum, acc} = g
  +s1 = step(s)
  word.found(s1, i, t0, t1, t2, voc, acc,
    search(17n, S{cum, 0, 49999, draw(t0, t1, t2, out(s1))}))

def gen(n: Nat, g: Gen) -> Gen:
  match n:
    case 0n:
      g
    case 1n+p:
      gen(p, word(g))

# the words, last first, joined in text order
def cat(xs: List<String>, acc: String) -> String:
  match xs:
    case Nil{}:
      acc
    case Con{r, t}:
      cat(t, r ++ acc)

def text(g: Gen) -> String:
  Gen{s, i, t0, t1, t2, voc, cum, acc} = g
  cat(acc, "")

def words.go(+n: Nat, g: VG) -> String:
  VG{s, k, voc} = g
  +tot = total(50000n, 0n, 0n)
  text(gen(n, Gen{s, 0, Nat.mod(tot, 65536n), Nat.mod(Nat.div(tot, 65536n), 65536n),
    Nat.div(tot, Nat.mul(65536n, 65536n)), voc,
    cums(50000n, 0n, 0n, Array.new(Nat, 16n, 0n)), Nil{}}))

def words(+n: Nat) -> String:
  words.go(n, vocab(50000n, VG{W{0, 777}, 0, Array.new(String, 16n, "")}))

# The count
# ---------

def lower(+c: U32) -> U32:
  Bool.pick(U32, (c >= 65 : U32) && (c <= 90 : U32), (c + 32 : U32), c)

def is_letter(+c: U32) -> Bool:
  +d = lower(c)
  (d >= 97 : U32) && (d <= 122 : U32)

# The words counted and their counts
type Acc is Data:
  Acc{n: Nat, m: Map<&2, U32>}

def add.fin(+key: String, r: Map<&2, U32> & U32) -> Map<&2, U32>:
  (m, +c) = r
  Map.set(&2, U32, m, key, (c + 1 : U32))

def add(m: Map<&2, U32>, +key: String) -> Map<&2, U32>:
  add.fin(key, Map.get(U32, 0, m, key))

# a word ends: w, its letters last first, is counted unless empty
def flush(w: String, acc: Acc) -> Acc:
  match w:
    case SNil{}:
      acc
    case SCon{h, t}:
      Acc{n, m} = acc
      Acc{1n+n, add(m, String.reverse(SCon{h, t}))}

# the text a char at a time; k: its first char is a letter; w: the letters
# of the word so far, lowercased, last first
def scan(s: String, k: Bool, w: String, acc: Acc) -> Acc:
  match s k:
    case SNil{} _:
      flush(w, acc)
    case SCon{Chr{+c}, SNil{}} True{}:
      flush(SCon{Chr{lower(c)}, w}, acc)
    case SCon{Chr{+c}, SCon{Chr{+d}, t}} True{}:
      scan(SCon{Chr{d}, t}, is_letter(d), SCon{Chr{lower(c)}, w}, acc)
    case SCon{c, SNil{}} False{}:
      flush(w, acc)
    case SCon{c, SCon{Chr{+d}, t}} False{}:
      scan(SCon{Chr{d}, t}, is_letter(d), SNil{}, flush(w, acc))

def count(s: String) -> Acc:
  match s:
    case SNil{}:
      Acc{0n, Map.new(&2, U32)}
    case SCon{Chr{+c}, t}:
      scan(SCon{Chr{c}, t}, is_letter(c), SNil{}, Acc{0n, Map.new(&2, U32)})

# The report
# ----------

type WC is Data:
  WC{w: String, n: U32}

def wcs(xs: List<&2, Sigma<&2, &2, String, _ => U32>>) -> List<&2, WC>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{(k, v), t}:
      WC{k, v} <> wcs(t)

# by count, more first, then by the word
def wc.before(a: WC, b: WC) -> Bool:
  match a b:
    case WC{w1, +n1} WC{w2, +n2}:
      (n1 > n2 : U32) || (U32.is_eq(n1, n2) && String.is_le(w1, w2))

def top(f: Nat, xs: List<&2, WC>) -> String:
  match f xs:
    case 1n+p Con{WC{w, n}, t}:
      U32.show(n) ++ " " ++ w ++ "\n" ++ top(p, t)
    case _ _:
      ""

def report(acc: Acc) -> String:
  Acc{n, m} = acc
  +ys = wcs(Map.to_list(&2, U32, m))
  "words " ++ Nat.show(n) ++ "\ndistinct " ++ Nat.show(List.length(&2, WC, ys))
    ++ "\n" ++ top(20n, List.sort(~WC, ~wc.before, ys))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(1000000n, List.length(&1, String, args))
    IO.write(report(count(words(n))))
