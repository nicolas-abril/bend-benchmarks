# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's isqrt (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/isqrt/isqrt.c, from MiBench's basicmath_small); deviations in
# tacle/README.md.
# Licence: MIT for this port; the program it ports is "FREE with no
# restrictions" (its header, kept in tacle/reference/isqrt/isqrt.c).
#
# isqrt: integer square roots, bit by bit (usqrt: 32 steps, each bringing
# down two bits of x into the remainder and trying one bit of the root, with
# no multiply or divide; the root comes out times 2^16). One run roots
# 1 + k .. 1000 + k and 0x3fed0169 + k (TACLeBench's inputs, shifted by the
# run number k) and sums the integer parts, as isqrt_main's checksum. Values
# are U32, as the 32-bit unsigned long of TACLeBench's targets. Prints the run
# count and a hash of every run's checksum, h = h * 31 + checksum. RUNS is
# 40,000 times the number of command-line words (1 with no arguments).

import Base

# struct int_sqrt: two unsigned shorts, each in a U32
type IntSqrt is Data:
  IntSqrt{sqrt: U32, frac: U32}

# basicmath_memcpy(q, &a, 4): a's four bytes, low first, into the struct's two
# shorts (so sqrt gets a's low half and frac its high half)
def memcpy(+a: U32) -> IntSqrt:
  +b0 = (a .&. 255 : U32)
  +b1 = (U32.shrn(a, 8n) .&. 255 : U32)
  +b2 = (U32.shrn(a, 16n) .&. 255 : U32)
  +b3 = (U32.shrn(a, 24n) .&. 255 : U32)
  IntSqrt{(b0 .|. U32.shln(b1, 8n) : U32), (b2 .|. U32.shln(b3, 8n) : U32)}

# usqrt's loop, i from 0 to BITSPERLONG
@unsafe def usqrt.go(c: Nat, +x: U32, +a: U32, +r: U32) -> U32:
  match c:
    case 0n:
      a
    case 1n+p:
      +r1 = (U32.shln(r, 2n) + U32.shrn((x .&. 3221225472 : U32), 30n) : U32)
      +a1 = U32.shln(a, 1n)
      +e = (U32.shln(a1, 1n) + 1 : U32)
      usqrt.at(p, U32.shln(x, 2n), a1, r1, e, U32.is_ge(r1, e))

# if (r >= e) { r -= e; a++; }
@unsafe def usqrt.at(p: Nat, +x: U32, +a: U32, +r: U32, +e: U32, ge: Bool) -> U32:
  match ge:
    case True{}:
      usqrt.go(p, x, (a + 1 : U32), (r - e : U32))
    case False{}:
      usqrt.go(p, x, a, r)

def usqrt(+x: U32) -> IntSqrt:
  memcpy(usqrt.go(32n, x, 0, 0))

def frac(q: IntSqrt) -> U32:
  IntSqrt{_, +f} = q
  f

# isqrt_main's loop: checksum += usqrt(i + k).frac for i = 1 .. 1000
def roots(c: Nat, +i: U32, +k: U32, +s: U32) -> U32:
  match c:
    case 0n:
      s
    case 1n+p:
      roots(p, (i + 1 : U32), k, (s + frac(usqrt((i + k : U32))) : U32))

# one isqrt_main, inputs shifted by k: its checksum
def run(+k: U32) -> U32:
  +s = roots(1000n, 1, k, 0)
  (s + frac(usqrt((1072497001 + k : U32))) : U32)

def runs(n: Nat, +k: U32, +h: U32) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs(p, (k + 1 : U32), (h * 31 + run(k) : U32))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(40000n, List.length(&1, String, args))
    IO.print("runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0)))
