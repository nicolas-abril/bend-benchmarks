# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/parsum/parsum.c, with
# the fixed chunks of parsum.calx; deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# parsum: a parallel float sum, pi by the midpoint rule: the sum of
# 4 / (1 + x^2), x = (i + 0.5) / n, over n strips, times 1 / n. As in
# parsum.calx, the strips are cut into 1,024 chunks of c, each summed in
# order; the chunks' sums are added up a balanced binary tree whose two sides
# are parallel calls, so the result is the same at any thread count.
# c = 1,000,000 times the number of command-line words, n = 1,024 c (calx runs
# n = 2,000,000,000). Prints pi to six decimals and its bits. F32 (calx:
# double); the expected output is reference/parsum-f32.c's.

import Base

# Printing an F32
# ---------------

# m / 2^s rounded to nearest, ties to even, as printf rounds
def round.at(+q: Nat, +r: Nat, +h: Nat) -> Nat:
  (q + Bool.pick(Nat, (r > h : Nat) || (Nat.is_eq(r, h) && Nat.is_eq((q % 2n : Nat), 1n)), 1n, 0n) : Nat)

def round.shift(+m: Nat, +s: Nat) -> Nat:
  match s:
    case 0n:
      m
    case 1n+p:
      +w = Nat.pow(2n, s)
      Bool.pick(Nat, (s > 47n : Nat), 0n, round.at((m / w : Nat), (m % w : Nat), Nat.pow(2n, p)))

# the d low decimal digits of v
def digits(d: Nat, +v: Nat, acc: String) -> String:
  match d:
    case 0n:
      acc
    case 1n+p:
      digits(p, (v / 10n : Nat), SCon{Chr{U32.from_nat((48n + v % 10n : Nat))}, acc})

# x >= 0 to d <= 9 decimals, as printf's %.<d>f: x is m 2^(e - 150), so
# x 10^d is m 5^d 2^(e + d - 150), below 2^48 while x < 2^24
def fixed(+x: F32, +d: Nat) -> String:
  +b = F32.bits(x)
  +e = U32.to_nat(((b >> 23n) .&. 255 : U32))
  +m = U32.to_nat(((b .&. 8388607) .|. Bool.pick(U32, Nat.is_eq(e, 0n), 0, 8388608) : U32))
  +k = (m * Nat.pow(5n, d) * Nat.pow(2n, (e + d - 150n : Nat)) : Nat)
  +v = round.shift(k, (150n - e - d : Nat))
  +p = Nat.pow(10n, d)
  Nat.show((v / p : Nat)) ++ "." ++ digits(d, (v % p : Nat), "")

# %08x
def hex8(+x: U32) -> String:
  +h = U32.hex(x)
  String.repeat("0", (8n - String.length(h) : Nat)) ++ h

# The sum
# -------

def term(+i: U32, +step: F32) -> F32:
  +x = ((U32.to_f32(i) + 0.5) * step : F32)
  (4.0 / (1.0 + x * x) : F32)

# the k strips from i, summed in order onto acc
def chunk(k: Nat, +i: U32, +step: F32, +acc: F32) -> F32:
  match k:
    case 0n:
      acc
    case 1n+p:
      chunk(p, (i + 1 : U32), step, (acc + term(i, step) : F32))

# the 2^d chunks of c strips from strip lo
def tree(+d: Nat, +lo: U32, +c: U32, +step: F32) -> F32:
  match d:
    case 0n:
      chunk(U32.to_nat(c), lo, step, 0.0)
    case 1n+p:
      a b = tree(p, lo, c, step) tree(p, (lo + (c << p) : U32), c, step)
      (a + b : F32)

def run(+c: U32) -> String:
  +step = (1.0 / U32.to_f32((c * 1024 : U32)) : F32)
  +pi = (tree(10n, 0, c, step) * step : F32)
  fixed(pi, 6n) ++ "\ninfo bits " ++ hex8(F32.bits(pi)) ++ "\n"

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.write(run(U32.from_nat((1000000n * List.length(&1, String, args) : Nat))))
