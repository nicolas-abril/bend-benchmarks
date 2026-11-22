# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/bench/koka/pyth.kk;
# deviations in koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# pyth: count the Pythagorean triples x < y < z with x <= n/3, y and z <=
# n/2 and x + y + z <= n, by three nested loops, the innermost stopping at
# the first z with z^2 > x^2 + y^2 or x + y + z > n. n = 8000 times the
# length of IO.args (Koka: 4000, 0.08 s here).

import Base

def is_eq(+xx: U32, +yy: U32, +z: U32) -> Bool:
  U32.is_eq(U32.add(xx, yy), U32.mul(z, z))

def is_go(+xx: U32, +yy: U32, +xy: U32, +z: U32, +n: U32) -> Bool:
  Bool.and(U32.is_ge(U32.add(xx, yy), U32.mul(z, z)), U32.is_le(U32.add(xy, z), n))

# the z loop, fold-while over z = y+1 .. n/2 (k values left): eq and go
# are the tests at z (Just(c + 1), Just(c), or Nothing, which stops)
def zs(k: Nat, +z: U32, +n: U32, +xx: U32, +yy: U32, +xy: U32, +c: U32,
       eq: Bool, go: Bool) -> U32:
  match k eq go:
    case 0n _ _:
      c
    case 1n+p True{} _:
      +z1 = U32.inc(z)
      zs(p, z1, n, xx, yy, xy, U32.inc(c), is_eq(xx, yy, z1), is_go(xx, yy, xy, z1, n))
    case 1n+p False{} True{}:
      +z1 = U32.inc(z)
      zs(p, z1, n, xx, yy, xy, c, is_eq(xx, yy, z1), is_go(xx, yy, xy, z1, n))
    case 1n+p False{} False{}:
      c

def span(+lo: U32, +hi: U32) -> Nat:
  U32.to_nat(U32.mul(U32.sub(U32.inc(hi), lo), Bool.to_u32(U32.is_le(lo, hi))))

# the y loop over y = x+1 .. n/2
def ys(k: Nat, +y: U32, +n: U32, +x: U32, +xx: U32, +c: U32) -> U32:
  match k:
    case 0n:
      c
    case 1n+p:
      +yy = U32.mul(y, y)
      +xy = U32.add(x, y)
      +z = U32.inc(y)
      +h = U32.div(n, 2)
      ys(p, U32.inc(y), n, x, xx,
        zs(span(z, h), z, n, xx, yy, xy, c, is_eq(xx, yy, z), is_go(xx, yy, xy, z, n)))

# the x loop over x = 1 .. n/3
def xs(k: Nat, +x: U32, +n: U32, +c: U32) -> U32:
  match k:
    case 0n:
      c
    case 1n+p:
      +y = U32.inc(x)
      xs(p, U32.inc(x), n, ys(span(y, U32.div(n, 2)), y, n, x, U32.mul(x, x), c))

def pyth(+n: U32) -> U32:
  xs(span(1, U32.div(n, 3)), 1, n, 0)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : U32 = U32.from_nat(Nat.mul(8000n, List.length(&1, String, args)))
    IO.print(U32.show(pyth(n)))
