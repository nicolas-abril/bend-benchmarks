# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's sequence benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/sequence/benchmark.ml), its
# "flat_map_fold" group, the baseline spelling (flat_map_fold_base);
# deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# flat_map_fold baseline: for i = 1 .. n, for j = i .. n, if j mod 10 <> 0
# then sum := !sum + j; n = 130,000 times the number of command-line words
# (1 with no arguments), on U32 (OCaml's int; printed mod 2^32). Prints n
# and the sum.

import Base

def add.if(+j: U32, +sum: U32, keep: Bool) -> U32:
  match keep:
    case True{}:
      (sum + j : U32)
    case False{}:
      sum

# for j = i to n do if j mod 10 <> 0 then sum := !sum + j done
def inner(c: Nat, +j: U32, +sum: U32) -> U32:
  match c:
    case 0n:
      sum
    case 1n+p:
      inner(p, (j + 1 : U32), add.if(j, sum, U32.is_ne((j % 10 : U32), 0)))

# for i = 1 to n do inner done
def outer(c: Nat, +n: U32, +i: U32, +sum: U32) -> U32:
  match c:
    case 0n:
      sum
    case 1n+p:
      outer(p, n, (i + 1 : U32), inner(U32.to_nat((n - i + 1 : U32)), i, sum))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +k : Nat = Nat.mul(130000n, List.length(&1, String, args))
    +n : U32 = U32.from_nat(k)
    IO.print("n " ++ U32.show(n) ++ "\nsum " ++ U32.show(outer(k, n, 1, 0)))
