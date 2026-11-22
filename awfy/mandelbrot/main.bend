# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of smarr/are-we-fast-yet @ f35aed0a61, benchmarks/JavaScript/mandelbrot.js
# (Are We Fast Yet, Mandelbrot, from the Computer Language Benchmarks Game);
# deviations in awfy/README.md.
# Licence: BSD-3-Clause (LICENSES/awfy-clbg-BSD-3-Clause, for the program it ports).
#
# Mandelbrot: for each point of a 500 x 500 grid over [-1.5, 0.5] x [-1, 1],
# iterate z = z^2 + c at most 50 times and record whether |z|^2 passed 4; the
# escape bits are packed eight to a byte (a row's last byte padded with zero
# bits) and the bytes xor-ed into a checksum, which mandelbrot(size) answers.
# All arithmetic is F32, where the reference's is double: the checksum at
# size 500 is 18 (single precision, what a Math.fround copy of the reference
# also answers), not AWFY's 191; see awfy/README.md. The loops are
# structural: rows and columns count down a Nat, the escape loop a fuel of 50
# with the last escape test carried in. The harness loop runs mandelbrot(500)
# 50 x length(IO.args) times and prints the last checksum.

import Base

# the escape loop: at most n more steps; done is the last step's test
def escape(n: Nat, +zrzr: F32, +zi: F32, +zizi: F32, +cr: F32, +ci: F32, done: Bool) -> U32:
  match n done:
    case _ True{}:
      1
    case 0n False{}:
      0
    case 1n+p False{}:
      +zr = F32.add(F32.sub(zrzr, zizi), cr)
      +zi2 = F32.add(F32.mul(F32.mul(2.0, zr), zi), ci)
      +zrzr2 = F32.mul(zr, zr)
      +zizi2 = F32.mul(zi2, zi2)
      escape(p, zrzr2, zi2, zizi2, cr, ci, F32.is_gt(F32.add(zrzr2, zizi2), 4.0))

# the accumulator (sum, byteAcc, bitNum) after one more bit
def push.go(+sum: U32, +b: U32, +n: U32, full: Bool, last: Bool) -> U32 & U32 & U32:
  match full last:
    case True{} _:
      (U32.xor(sum, b), 0, 0)
    case False{} True{}:
      (U32.xor(sum, U32.shln(b, U32.to_nat(U32.sub(8, n)))), 0, 0)
    case False{} False{}:
      (sum, b, n)

def push(acc: U32 & U32 & U32, +e: U32, last: Bool) -> U32 & U32 & U32:
  (sum, b, n) = acc
  +n2 = U32.inc(n)
  push.go(sum, U32.add(U32.shl(b), e), n2, U32.is_eq(n2, 8), last)

# one row: the pixels x .. size - 1
def row(n: Nat, +x: U32, +size: U32, +fsize: F32, +ci: F32, acc: U32 & U32 & U32) -> U32 & U32 & U32:
  match n:
    case 0n:
      acc
    case 1n+p:
      +cr = F32.sub(F32.div(F32.mul(2.0, U32.to_f32(x)), fsize), 1.5)
      row(p, U32.inc(x), size, fsize, ci,
        push(acc, escape(50n, 0.0, 0.0, 0.0, cr, ci, False{}), U32.is_eq(x, U32.sub(size, 1))))

def rows(n: Nat, +y: U32, +size: U32, +fsize: F32, acc: U32 & U32 & U32) -> U32 & U32 & U32:
  match n:
    case 0n:
      acc
    case 1n+p:
      +ci = F32.sub(F32.div(F32.mul(2.0, U32.to_f32(y)), fsize), 1.0)
      rows(p, U32.inc(y), size, fsize, row(U32.to_nat(size), 0, size, fsize, ci, acc))

def sum(acc: U32 & U32 & U32) -> U32:
  (s, b, n) = acc
  s

def mandelbrot(+size: U32) -> U32:
  sum(rows(U32.to_nat(size), 0, size, U32.to_f32(size), (0, 0, 0)))

def run(n: Nat, +size: U32, last: U32) -> U32:
  match n:
    case 0n:
      last
    case 1n+p:
      run(p, size, mandelbrot(size))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(50n, List.length(&1, String, args))
    IO.print(U32.show(run(n, 500, 0)))
