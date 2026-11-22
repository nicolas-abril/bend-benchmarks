# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of koka-lang/koka @ b66091b2a5, test/bench/koka/lookup-owned.kk
# and lookup-borrow.kk (the same program but for Koka's borrow mark);
# deviations in koka-extra/README.md.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports).
#
# lookup: 1000 times, search the shared list [1 .. n] for an element equal
# to 0 (there is none: every search walks the whole list); print how many
# searches found one. n = 1,000,000 times the length of IO.args, Koka's
# size.

import Base

def is_zero(+x: U32) -> Bool:
  U32.is_eq(x, 0)

# lookup(xs, pred): the first element that satisfies pred; hit is pred of
# the head, computed one step ahead
def lookup.go(~pred: @+x:U32 -> Bool, xs: List<&2, U32>, hit: Bool, +x: U32) -> Maybe<&2, U32>:
  match xs hit:
    case _ True{}:
      Some{x}
    case Nil{} False{}:
      None{}
    case Con{+y, t} False{}:
      lookup.go(~pred, t, pred(y), y)

def lookup(~pred: @+x:U32 -> Bool, xs: List<&2, U32>) -> Maybe<&2, U32>:
  lookup.go(~pred, xs, False{}, 0)

# list(1, n)
def list(n: Nat, +i: U32) -> List<&2, U32>:
  match n:
    case 0n:
      Nil{}
    case 1n+p:
      i <> list(p, U32.inc(i))

def found(m: Maybe<&2, U32>) -> U32:
  match m:
    case None{}:
      0
    case Some{x}:
      1

def repeat(k: Nat, +xs: List<&2, U32>, +c: U32) -> U32:
  match k:
    case 0n:
      c
    case 1n+p:
      repeat(p, xs, U32.add(c, found(lookup(~is_zero, xs))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(1000000n, List.length(&1, String, args))
    IO.print(U32.show(repeat(1000n, list(n, 1), 0)))
