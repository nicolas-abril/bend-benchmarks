# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of smarr/are-we-fast-yet @ f35aed0a61, benchmarks/JavaScript/permute.js
# (Are We Fast Yet, Permute); deviations in awfy/README.md.
# Licence: MIT (LICENSES/awfy-MIT, for the program it ports).
#
# Permute: generate the permutations of a 6-element array by swapping in
# place, counting the calls of permute(); benchmark() answers the count, which
# AWFY verifies as 8660. The array is an Array<U32> threaded with the count in
# a record; permute() and its loop over i call each other, so both are
# @unsafe (the loop itself counts down a Nat). The harness loop runs
# benchmark() 50,000 x length(IO.args) times.

import Base

type P is Type:
  P{v: Array<U32>, count: U32}

def swap.b(+i: U32, +j: U32, +ti: U32, c: U32, r: Array<U32> & U32) -> P:
  (v, tj) = r
  P{(v[i] <- tj)[j] <- ti, c}

def swap.a(+i: U32, +j: U32, c: U32, r: Array<U32> & U32) -> P:
  (v, ti) = r
  swap.b(i, j, ti, c, Array.get(U32, v, j))

# swap(i, j): tmp = v[i]; v[i] = v[j]; v[j] = tmp
def swap(+i: U32, +j: U32, st: P) -> P:
  P{v, c} = st
  swap.a(i, j, c, Array.get(U32, v, i))

@unsafe def permute(+n: Nat, st: P) -> P:
  match n st:
    case 0n P{v, c}:
      P{v, U32.inc(c)}
    case 1n+n1 P{v, c}:
      permute.loop(n1, n, U32.from_nat(n1), permute(n1, P{v, U32.inc(c)}))

# for (i = n1; i >= 0; i -= 1) { swap(n1, i); permute(n1); swap(n1, i); }
# k counts the iterations left
@unsafe def permute.loop(+n1: Nat, k: Nat, +i: U32, st: P) -> P:
  match k:
    case 0n:
      st
    case 1n+q:
      +a = U32.from_nat(n1)
      permute.loop(n1, q, U32.sub(i, 1), swap(a, i, permute(n1, swap(a, i, st))))

def count(st: P) -> U32:
  P{v, c} = st
  c

def benchmark(+size: Nat) -> U32:
  count(permute(size, P{[0 : U32*8n], 0}))

def run(n: Nat, +size: Nat, r: U32 & Bool) -> U32 & Bool:
  match n:
    case 0n:
      r
    case 1n+p:
      (last, ok) = r
      +x = benchmark(size)
      run(p, size, (x, ok && U32.is_eq(x, 8660)))

def report(r: U32 & Bool) -> String:
  (+x, ok) = r
  Bool.pick(String, ok, U32.show(x), "incorrect result: " ++ U32.show(x))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(50000n, List.length(&1, String, args))
    IO.print(report(run(n, 6n, (0, True{}))))
