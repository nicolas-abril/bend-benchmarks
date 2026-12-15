# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's iir (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/iir/iir.c, DSPstone's iir_N_sections_float); deviations in
# tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified,
# and re-distributed freely" (its header, kept in tacle/reference/iir/iir.c).
#
# iir: one sample through a cascade of 4 biquad IIR sections in float, each
#   w = x - a1 * w(n-1) - a2 * w(n-2);  y = b0 * w + b1 * w(n-1) + b2 * w(n-2)
# with its two delay slots shifted after, RUNS times. Each run first sets the
# 20 coefficients to 7 and the 8 delay slots to 0 (iir_init), with input
# sample x = 1 + (k mod 1024) / 1024 in run k (1 in run 0, as TACLeBench).
# The coefficients and delay slots are Array<F32>s, walked by index as the C
# walks its pointers. Prints the run count and a hash of every run's 8 delay
# slots, h = h * 31 + their IEEE bits. RUNS is 100,000,000 times the number of
# command-line words (1 with no arguments).

import Base

# for (i = 0; i < c; i++) a[at + i] = v
def fill(c: Nat, +at: U32, +v: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      fill(p, (at + 1 : U32), v, Array.set(F32, a, at, v))

# two and three coefficients or delay slots
type F2 is Data:
  F2{x: F32, y: F32}

type F3 is Data:
  F3{x: F32, y: F32, z: F32}

# (a, a[i], a[j])
def get2.b(+x: F32, r: Array<F32> & F32) -> Array<F32> & F2:
  (a, +y) = r
  (a, F2{x, y})

def get2.a(+j: U32, r: Array<F32> & F32) -> Array<F32> & F2:
  (a, +x) = r
  get2.b(x, Array.get(F32, a, j))

def get2(a: Array<F32>, +i: U32, +j: U32) -> Array<F32> & F2:
  get2.a(j, Array.get(F32, a, i))

# (a, a[i], a[i + 1], a[i + 2])
def get3.c(+x: F32, +y: F32, r: Array<F32> & F32) -> Array<F32> & F3:
  (a, +z) = r
  (a, F3{x, y, z})

def get3.b(+i: U32, +x: F32, r: Array<F32> & F32) -> Array<F32> & F3:
  (a, +y) = r
  get3.c(x, y, Array.get(F32, a, (i + 2 : U32)))

def get3.a(+i: U32, r: Array<F32> & F32) -> Array<F32> & F3:
  (a, +x) = r
  get3.b(i, x, Array.get(F32, a, (i + 1 : U32)))

def get3(a: Array<F32>, +i: U32) -> Array<F32> & F3:
  get3.a(i, Array.get(F32, a, i))

# section f, past its reads: w1, w2 the delay slots, a1 .. b2 its coefficients
@unsafe def sec.run(p: Nat, +f: U32, +y: F32, +w1: F32, +w2: F32, +a1: F32, +a2: F32, wi: Array<F32>, r: Array<F32> & F3) -> Array<F32> & Array<F32>:
  (co, b) = r
  F3{+b0, +b1, +b2} = b
  +w = (y - a1 * w1 - a2 * w2 : F32)
  +ny = (b0 * w + b1 * w1 + b2 * w2 : F32)
  +i1 = (f * 2 : U32)
  sections(p, (f + 1 : U32), ny, co, Array.set(F32, Array.set(F32, wi, (i1 + 1 : U32), w1), i1, w))

@unsafe def sec.b(p: Nat, +f: U32, +y: F32, +w1: F32, +w2: F32, wi: Array<F32>, r: Array<F32> & F2) -> Array<F32> & Array<F32>:
  (co, c) = r
  F2{+a1, +a2} = c
  sec.run(p, f, y, w1, w2, a1, a2, wi, get3(co, (f * 5 + 2 : U32)))

@unsafe def sec.a(p: Nat, +f: U32, +y: F32, co: Array<F32>, r: Array<F32> & F2) -> Array<F32> & Array<F32>:
  (wi, d) = r
  F2{+w1, +w2} = d
  +q = (f * 5 : U32)
  sec.b(p, f, y, w1, w2, wi, get2(co, q, (q + 1 : U32)))

# iir_main's loop: section f reads coefficients 5f .. 5f + 4 and delay slots
# wi1 = 2f, wi2 = 2f + 1; y is the sample going into it
@unsafe def sections(c: Nat, +f: U32, +y: F32, co: Array<F32>, wi: Array<F32>) -> Array<F32> & Array<F32>:
  match c:
    case 0n:
      (co, wi)
    case 1n+p:
      +i1 = (f * 2 : U32)
      sec.a(p, f, y, co, get2(wi, i1, (i1 + 1 : U32)))

# h = h * 31 + bits over c values from a[at]
@unsafe def hash(c: Nat, +at: U32, +h: U32, a: Array<F32>) -> Array<F32> & U32:
  match c:
    case 0n:
      (a, h)
    case 1n+p:
      hash.at(p, at, h, Array.get(F32, a, at))

@unsafe def hash.at(p: Nat, +at: U32, +h: U32, r: Array<F32> & F32) -> Array<F32> & U32:
  (a, +x) = r
  hash(p, (at + 1 : U32), (h * 31 + F32.bits(x) : U32), a)

@unsafe def runs(n: Nat, +k: U32, +h: U32, co: Array<F32>, wi: Array<F32>) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      +x = (1.0 + U32.to_f32((k .&. 1023 : U32)) / 1024.0 : F32)
      runs.hash(p, k, h, sections(4n, 0, x, fill(20n, 0, 7.0, co), fill(8n, 0, 0.0, wi)))

@unsafe def runs.hash(p: Nat, +k: U32, +h: U32, r: Array<F32> & Array<F32>) -> U32:
  (co, wi) = r
  runs.next(p, k, co, hash(8n, 0, h, wi))

@unsafe def runs.next(p: Nat, +k: U32, co: Array<F32>, r: Array<F32> & U32) -> U32:
  (wi, +h) = r
  runs(p, (k + 1 : U32), h, co, wi)

def run(+n: Nat) -> String:
  +h = runs(n, 0, 0, Array.new(F32, 5n, 0.0), Array.new(F32, 3n, 0.0))
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(100000000n, List.length(&1, String, args))))
