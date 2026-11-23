# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
#
# cps: the Collatz walks from 1 to n = 3,000,000 (times the number of
# command-line words), at most 1000 steps each, by a recursive walk that passes
# its continuation on unchanged and calls it once with the step count; the
# continuation captures the start. Prints the longest walk and a checksum.
# helpers.bend: the same with walk answering the count.

import Base

def step(even: Bool, +x: U32) -> U32:
  match even:
    case True{}:
      U32.shr(x)
    case False{}:
      (3 * x + 1 : U32)

# the Collatz walk from x (one: x is 1), at most fuel steps; k gets the step
# count c. Every step passes k on unchanged.
def walk(fuel: Nat, one: Bool, +x: U32, +c: U32, k: U32 -> U32) -> U32:
  match fuel:
    case 0n:
      k(c)
    case 1n+p:
      match one:
        case True{}:
          k(c)
        case False{}:
          +y = step(U32.is_zero(U32.and(x, 1)), x)
          walk(p, U32.is_eq(y, 1), y, (c + 1 : U32), k)

# the longest walk so far, where it starts, and a checksum of every walk
type Acc is Data:
  Acc{best: U32, at: U32, sum: U32}

def acc.add(a: Acc, +x: U32, +v: U32) -> Acc:
  match a:
    case Acc{+best, +at, +sum}:
      Bool.pick(Acc, U32.is_gt(U32.shrn(v, 8n), best), Acc{U32.shrn(v, 8n), x, (sum + v : U32)}, Acc{best, at, (sum + v : U32)})

# the walks from 1, 2, ...: each continuation packs the count with the low
# byte of the start it captures
def run(n: Nat, +x: U32, a: Acc) -> Acc:
  match n:
    case 0n:
      a
    case 1n+p:
      run(p, (x + 1 : U32), acc.add(a, x, walk(1000n, U32.is_eq(x, 1), x, 0, c => (c * 256 + U32.and(x, 255) : U32))))

def show(a: Acc) -> String:
  match a:
    case Acc{+best, +at, +sum}:
      "longest " ++ U32.show(best) ++ " from " ++ U32.show(at) ++ "\nchecksum " ++ U32.show(sum)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(show(run(Nat.mul(3000000n, List.length(&1, String, args)), 1, Acc{0, 0, 0})))
