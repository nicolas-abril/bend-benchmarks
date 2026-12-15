# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's petrinet (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/petrinet/petrinet.c, Friedhelm Stappert's generated code
# from the Malardalen WCET benchmarks); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified,
# and re-distributed freely" (its header, kept in
# tacle/reference/petrinet/petrinet.c).
#
# petrinet: simulate an extended Petri net with places P1 (3 tokens), P2 (5)
# and P3 (6 slots): two rounds of 30 guarded firings of transition T1 (P1's
# 3 tokens, in each of their 6 orders, to P3: x, y, x - y when the last two
# are equal and x < y) and T2 (4 of P2's tokens, in 24 orders, to P3: a, b,
# a + b when the last three are equal and b > a), each guarded by the place
# markings first, as the generated C's 30 if-blocks. Each place's token
# values are an Array<U32> (C longs, all small, in two's complement), the
# markings ride beside them in a record. Run k fills P1 and P2 with values in
# -1 .. 2 taken from the bits of k * 2654435761 (TACLeBench leaves them at 0,
# so nothing fires); about a third of the runs fire a transition. Prints the
# run count and a hash, h = h * 31 + x, of every run's checksum (TACLe's sum
# of all token values) and the three markings. RUNS is 20,000,000 times the
# number of command-line words (1 with no arguments).

import Base

# a < b, a >= b, a <= b, a > b as C ints (two's complement in a U32)
def I32.is_lt(+a: U32, +b: U32) -> Bool:
  U32.is_lt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

def I32.is_ge(+a: U32, +b: U32) -> Bool:
  U32.is_ge(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

def I32.is_le(+a: U32, +b: U32) -> Bool:
  U32.is_le(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

def I32.is_gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

# the net: each place's marking (token count) and token values
type Net is Type:
  Net{m1: U32, p1: Array<U32>, m2: U32, p2: Array<U32>, m3: U32, p3: Array<U32>}

def rd2.at2(+x: U32, r: Array<U32> & U32) -> Array<U32> & U32 & U32:
  (a, +y) = r
  (a, x, y)

def rd2.at(+j: U32, r: Array<U32> & U32) -> Array<U32> & U32 & U32:
  (a, +x) = r
  rd2.at2(x, a[j])

# reads of two or three token values: the array is handed back beside them
def rd2(a: Array<U32>, +i: U32, +j: U32) -> Array<U32> & U32 & U32:
  rd2.at(j, a[i])

def rd3.at2(+x: U32, +y: U32, r: Array<U32> & U32) -> Array<U32> & U32 & U32 & U32:
  (a, +z) = r
  (a, x, y, z)

def rd3.at(+l: U32, r: Array<U32> & U32 & U32) -> Array<U32> & U32 & U32 & U32:
  (a, x, y) = r
  rd3.at2(x, y, a[l])

def rd3(a: Array<U32>, +i: U32, +j: U32, +l: U32) -> Array<U32> & U32 & U32 & U32:
  rd3.at(l, rd2(a, i, j))

def P1.put2(+m1: U32, +m2: U32, p2: Array<U32>, +m3: U32, p3: Array<U32>, r: Array<U32> & U32 & U32) -> Net & U32 & U32:
  (p1, x, y) = r
  (Net{m1, p1, m2, p2, m3, p3}, x, y)

# the same on the net's places P1 and P2
def P1.get2(n: Net, +i: U32, +j: U32) -> Net & U32 & U32:
  Net{+m1, p1, +m2, p2, +m3, p3} = n
  P1.put2(m1, m2, p2, m3, p3, rd2(p1, i, j))

def P2.put2(+m1: U32, p1: Array<U32>, +m2: U32, +m3: U32, p3: Array<U32>, r: Array<U32> & U32 & U32) -> Net & U32 & U32:
  (p2, x, y) = r
  (Net{m1, p1, m2, p2, m3, p3}, x, y)

def P2.get2(n: Net, +i: U32, +j: U32) -> Net & U32 & U32:
  Net{+m1, p1, +m2, p2, +m3, p3} = n
  P2.put2(m1, p1, m2, m3, p3, rd2(p2, i, j))

def P2.put3(+m1: U32, p1: Array<U32>, +m2: U32, +m3: U32, p3: Array<U32>, r: Array<U32> & U32 & U32 & U32) -> Net & U32 & U32 & U32:
  (p2, x, y, z) = r
  (Net{m1, p1, m2, p2, m3, p3}, x, y, z)

def P2.get3(n: Net, +i: U32, +j: U32, +l: U32) -> Net & U32 & U32 & U32:
  Net{+m1, p1, +m2, p2, +m3, p3} = n
  P2.put3(m1, p1, m2, m3, p3, rd3(p2, i, j, l))

# marking of the output place P3: u, v, w at slots m3 .. m3 + 2
def mark3(+m3: U32, +u: U32, +v: U32, +w: U32, p3: Array<U32>) -> Array<U32>:
  p3[m3] <- u
  p3[(m3 + 1 : U32)] <- v
  p3[(m3 + 2 : U32)] <- w

# Transition T1, P1's tokens taken in the order a, b, c
# -----------------------------------------------------

# the transition condition x < y: demark P1, z = x - y, mark P3 with x, y, z
def t1.fire(go: Bool, +x: U32, +y: U32, n: Net) -> Net:
  match go:
    case False{}:
      n
    case True{}:
      Net{+m1, p1, +m2, p2, +m3, p3} = n
      Net{(m1 - 3 : U32), p1, m2, p2, (m3 + 3 : U32), mark3(m3, x, y, (x - y : U32), p3)}

def t1.test(+x: U32, +y: U32, n: Net) -> Net:
  t1.fire(I32.is_lt(x, y), x, y, n)

# x = P1[a], y = P1[b]
def t1.cond(r: Net & U32 & U32) -> Net:
  (n, x, y) = r
  t1.test(x, y, n)

def t1.equal(go: Bool, +a: U32, +b: U32, n: Net) -> Net:
  match go:
    case False{}:
      n
    case True{}:
      t1.cond(P1.get2(n, a, b))

# P1[b] == P1[c]
def t1.values(+a: U32, +b: U32, r: Net & U32 & U32) -> Net:
  (n, vb, vc) = r
  t1.equal(U32.is_eq(vb, vc), a, b, n)

def t1.marked(go: Bool, +a: U32, +b: U32, +c: U32, n: Net) -> Net:
  match go:
    case False{}:
      n
    case True{}:
      t1.values(a, b, P1.get2(n, b, c))

# the guard: P1 has 3 tokens and P3 room for 3
def t1(+a: U32, +b: U32, +c: U32, n: Net) -> Net:
  Net{+m1, p1, +m2, p2, +m3, p3} = n
  t1.marked(I32.is_ge(m1, 3) && I32.is_le((m3 + 3 : U32), 6), a, b, c, Net{m1, p1, m2, p2, m3, p3})

# Transition T2, P2's tokens taken in the order a, b, c, d
# --------------------------------------------------------

# the transition condition y > x: demark P2, z = x + y, mark P3 with x, y, z
def t2.fire(go: Bool, +x: U32, +y: U32, n: Net) -> Net:
  match go:
    case False{}:
      n
    case True{}:
      Net{+m1, p1, +m2, p2, +m3, p3} = n
      Net{m1, p1, (m2 - 4 : U32), p2, (m3 + 3 : U32), mark3(m3, x, y, (x + y : U32), p3)}

def t2.test(+x: U32, +y: U32, n: Net) -> Net:
  t2.fire(I32.is_gt(y, x), x, y, n)

# x = P2[a], y = P2[b] (the C's a and b)
def t2.cond(r: Net & U32 & U32) -> Net:
  (n, x, y) = r
  t2.test(x, y, n)

def t2.equal(go: Bool, +a: U32, +b: U32, n: Net) -> Net:
  match go:
    case False{}:
      n
    case True{}:
      t2.cond(P2.get2(n, a, b))

def t2.same(+vb: U32, +vc: U32, +vd: U32) -> Bool:
  U32.is_eq(vb, vc) && U32.is_eq(vb, vd)

# P2[b] == P2[c] && P2[b] == P2[d]
def t2.values(+a: U32, +b: U32, r: Net & U32 & U32 & U32) -> Net:
  (n, vb, vc, vd) = r
  t2.equal(t2.same(vb, vc, vd), a, b, n)

def t2.marked(go: Bool, +a: U32, +b: U32, +c: U32, +d: U32, n: Net) -> Net:
  match go:
    case False{}:
      n
    case True{}:
      t2.values(a, b, P2.get3(n, b, c, d))

# the guard: P2 has 4 tokens and P3 room for 3
def t2(+a: U32, +b: U32, +c: U32, +d: U32, n: Net) -> Net:
  Net{+m1, p1, +m2, p2, +m3, p3} = n
  t2.marked(I32.is_ge(m2, 4) && I32.is_le((m3 + 3 : U32), 6), a, b, c, d, Net{m1, p1, m2, p2, m3, p3})

# petrinet_main: two rounds of the 30 guarded transitions
# -------------------------------------------------------

def round(n: Net) -> Net:
  n = t1(0, 1, 2, n)
  n = t1(0, 2, 1, n)
  n = t1(1, 0, 2, n)
  n = t1(1, 2, 0, n)
  n = t1(2, 0, 1, n)
  n = t1(2, 1, 0, n)
  n = t2(0, 1, 2, 3, n)
  n = t2(0, 1, 3, 2, n)
  n = t2(0, 2, 1, 3, n)
  n = t2(0, 2, 3, 1, n)
  n = t2(0, 3, 1, 2, n)
  n = t2(0, 3, 2, 1, n)
  n = t2(1, 0, 2, 3, n)
  n = t2(1, 0, 3, 2, n)
  n = t2(1, 2, 0, 3, n)
  n = t2(1, 2, 3, 0, n)
  n = t2(1, 3, 0, 2, n)
  n = t2(1, 3, 2, 0, n)
  n = t2(2, 0, 1, 3, n)
  n = t2(2, 0, 3, 1, n)
  n = t2(2, 1, 0, 3, n)
  n = t2(2, 1, 3, 0, n)
  n = t2(2, 3, 0, 1, n)
  n = t2(2, 3, 1, 0, n)
  t2(3, 0, 1, 2, t2(3, 0, 2, 1, n))

def petri(c: Nat, n: Net) -> Net:
  match c:
    case 0n:
      n
    case 1n+p:
      petri(p, round(n))

# petrinet_init(k): run k's token values
# --------------------------------------

# slots i .. i + c - 1 get (x & 3) - 1, x shifted right by 2 after each
def fill(c: Nat, +i: U32, +x: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      fill(p, (i + 1 : U32), (x >> 2n : U32), a[i] <- ((x .&. 3 : U32) - 1 : U32))

def zero(c: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      zero(p, (i + 1 : U32), a[i] <- 0)

# value i (P1's 3 then P2's 5) is bits 16 + 2i, 17 + 2i of k * 2654435761, less 1
def init(+k: U32, n: Net) -> Net:
  Net{_, p1, _, p2, _, p3} = n
  +x = ((k * 2654435761 : U32) >> 16n : U32)
  Net{3, fill(3n, 0, x, p1), 5, fill(5n, 0, (x >> 6n : U32), p2), 0, zero(6n, 0, p3)}

# petrinet_return's checksum: the sum of every token value
# --------------------------------------------------------

@unsafe def sum(c: Nat, +i: U32, +s: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, s)
    case 1n+p:
      sum.at(p, i, s, a[i])

@unsafe def sum.at(c: Nat, +i: U32, +s: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  sum(c, (i + 1 : U32), (s + x : U32), a)

def check.p3(+m1: U32, p1: Array<U32>, +m2: U32, p2: Array<U32>, +m3: U32, r: Array<U32> & U32) -> Net & U32:
  (p3, +s) = r
  (Net{m1, p1, m2, p2, m3, p3}, s)

def check.p2(+m1: U32, p1: Array<U32>, +m2: U32, +m3: U32, p3: Array<U32>, r: Array<U32> & U32) -> Net & U32:
  (p2, +s) = r
  check.p3(m1, p1, m2, p2, m3, sum(6n, 0, s, p3))

def check.p1(+m1: U32, +m2: U32, p2: Array<U32>, +m3: U32, p3: Array<U32>, r: Array<U32> & U32) -> Net & U32:
  (p1, +s) = r
  check.p2(m1, p1, m2, m3, p3, sum(5n, 0, s, p2))

def check(n: Net) -> Net & U32:
  Net{+m1, p1, +m2, p2, +m3, p3} = n
  check.p1(m1, m2, p2, m3, p3, sum(3n, 0, 0, p1))

def hash.at(+h: U32, r: Net & U32) -> Net & U32:
  (n, +s) = r
  Net{+m1, p1, +m2, p2, +m3, p3} = n
  (Net{m1, p1, m2, p2, m3, p3}, ((((h * 31 + s) * 31 + m1) * 31 + m2) * 31 + m3 : U32))

@unsafe def runs(c: Nat, +k: U32, +h: U32, n: Net) -> U32:
  match c:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, hash.at(h, check(petri(2n, init(k, n)))))

@unsafe def runs.at(c: Nat, +k: U32, r: Net & U32) -> U32:
  (n, +h) = r
  runs(c, (k + 1 : U32), h, n)

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, Net{0, [0 : U32*4n], 0, [0 : U32*8n], 0, [0 : U32*8n]}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(20000000n, List.length(&1, String, args))))
