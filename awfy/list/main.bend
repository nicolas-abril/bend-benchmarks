# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of smarr/are-we-fast-yet @ f35aed0a61, benchmarks/JavaScript/list.js
# (Are We Fast Yet, List); deviations in awfy/README.md.
# Licence: MIT (LICENSES/awfy-MIT, for the program it ports).
#
# List: the Takeuchi-style `tail` recursion on linked lists: tail(x, y, z) is
# z unless y is shorter than x, in which case it recurses three times on the
# lists without their heads and once on the three answers. benchmark() runs it
# on lists of 15, 10 and 6 elements and answers the length of the result,
# which AWFY verifies as 10. The lists are never modified, so a list is a Base
# List<&2, U32> (shared, as the reference's elements are). tail's recursion is
# not structural, so it is @unsafe. The harness loop runs benchmark()
# 16,000 x length(IO.args) times.

import Base

# makeList: [n, n - 1, ..., 1]
def make_list(+n: Nat) -> List<&2, U32>:
  match n:
    case 0n:
      []
    case 1n+p:
      U32.from_nat(n) <> make_list(p)

# Element.length: 1 + the length of the rest
def length(xs: List<&2, U32>) -> U32:
  match xs:
    case []:
      0
    case x <> t:
      U32.inc(length(t))

# isShorterThan(x, y): walk both until y ends (false) or x ends first (true)
def is_shorter(x: List<&2, U32>, y: List<&2, U32>) -> Bool:
  match x y:
    case _ Nil{}:
      False{}
    case Nil{} yh <> yt:
      True{}
    case xh <> xt yh <> yt:
      is_shorter(xt, yt)

@unsafe def tail(+x: List<&2, U32>, +y: List<&2, U32>, +z: List<&2, U32>) -> List<&2, U32>:
  tail.go(x, y, z, is_shorter(y, x))

@unsafe def tail.go(+x: List<&2, U32>, +y: List<&2, U32>, +z: List<&2, U32>, s: Bool) -> List<&2, U32>:
  match x y z s:
    case xh <> xt yh <> yt zh <> zt True{}:
      tail(tail(xt, y, z), tail(yt, z, x), tail(zt, x, y))
    case x y z _:
      z

def benchmark(+a: Nat, +b: Nat, +c: Nat) -> U32:
  length(tail(make_list(a), make_list(b), make_list(c)))

def run(n: Nat, r: U32 & Bool) -> U32 & Bool:
  match n:
    case 0n:
      r
    case 1n+p:
      (last, ok) = r
      +x = benchmark(15n, 10n, 6n)
      run(p, (x, ok && U32.is_eq(x, 10)))

def report(r: U32 & Bool) -> String:
  (+x, ok) = r
  Bool.pick(String, ok, U32.show(x), "incorrect result: " ++ U32.show(x))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(16000n, List.length(&1, String, args))
    IO.print(report(run(n, (0, True{}))))
