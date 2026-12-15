# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's num_analysis rnd-access benchmark
# (OCamlPro/operf-micro @ 037f56c493, share/operf-micro/benchmarks/
# num_analysis/rnd_access.ml); deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT, for the program it ports).
#
# rnd_access: Rnd_access.main len: arr = an array of len random booleans, then
# for every slot in order, if it is true read a.(0) (a = [|1|]) else read
# b.(0) (b = [|1.0|]): a branch on a random bit. len = 1,000,000 (the lower
# end of operf-micro's range), RUNS times (RUNS = 200 times the number of
# command-line words, 1 with none), each run drawing a new array from the same
# generator (an LCG seeded with len, for OCaml's Random.self_init). The
# booleans are an Array<Bool>. OCaml ignores the values it
# reads; the port adds them up (the reads of a in a U32, those of b in an
# F32), so that they are not dead, and prints the last run's two sums and
# their totals over all runs (the F32 total rounded as it goes).

import Base

# the LCG: s' = s * 1664525 + 1013904223 mod 2^32; a random boolean is its
# top bit (the LCG's low bits repeat with short periods: bit 8 every 512
# draws)
def lcg(+s: U32) -> U32:
  (s * 1664525 + 1013904223 : U32)

# init_arr: Array.init len (fun _ -> Random.bool ())
def init(c: Nat, +i: U32, +s: U32, arr: Array<Bool>) -> Array<Bool> & U32:
  match c:
    case 0n:
      (arr, s)
    case 1n+p:
      +s2 = lcg(s)
      init(p, (i + 1 : U32), s2, Array.set(Bool, arr, i, U32.is_eq(U32.shrn(s2, 31n), 1)))

type L is Type:
  L{arr: Array<Bool>, a: Array<U32>, b: Array<F32>, cu: U32, cf: F32}

def take.a(arr: Array<Bool>, b: Array<F32>, +cu: U32, +cf: F32, r: Array<U32> & U32) -> L:
  (a, +x) = r
  L{arr, a, b, (cu + x : U32), cf}

def take.b(arr: Array<Bool>, a: Array<U32>, +cu: U32, +cf: F32, r: Array<F32> & F32) -> L:
  (b, +x) = r
  L{arr, a, b, cu, (cf + x : F32)}

# if get arr i then (get a 1) else (get b 1)
def branch(hit: Bool, arr: Array<Bool>, a: Array<U32>, b: Array<F32>, +cu: U32, +cf: F32) -> L:
  match hit:
    case True{}:
      take.a(arr, b, cu, cf, Array.get(U32, a, 0))
    case False{}:
      take.b(arr, a, cu, cf, Array.get(F32, b, 0))

def branch.at(a: Array<U32>, b: Array<F32>, +cu: U32, +cf: F32, r: Array<Bool> & Bool) -> L:
  (arr, hit) = r
  branch(hit, arr, a, b, cu, cf)

def step(+i: U32, s: L) -> L:
  L{arr, a, b, +cu, +cf} = s
  branch.at(a, b, cu, cf, Array.get(Bool, arr, i))

def loop(c: Nat, +i: U32, s: L) -> L:
  match c:
    case 0n:
      s
    case 1n+p:
      loop(p, (i + 1 : U32), step(i, s))

def LEN() -> U32:
  1000000

type R is Data:
  R{seed: U32, cu: U32, cf: F32, tu: U32, tf: F32}

def once.fin(+seed: U32, +tu: U32, +tf: F32, s: L) -> R:
  L{arr, a, b, +cu, +cf} = s
  R{seed, cu, cf, (tu + cu : U32), (tf + cf : F32)}

def once.go(+tu: U32, +tf: F32, r: Array<Bool> & U32) -> R:
  (arr, +seed) = r
  once.fin(seed, tu, tf, loop(U32.to_nat(LEN()), 0, L{arr, Array.new(U32, 0n, 1), Array.new(F32, 0n, 1.0), 0, 0.0}))

def runs(c: Nat, r: R) -> R:
  match c:
    case 0n:
      r
    case 1n+p:
      R{+seed, +cu, +cf, +tu, +tf} = r
      runs(p, once.go(tu, tf, init(U32.to_nat(LEN()), 0, seed, Array.new(Bool, 20n, False{}))))

def report(r: R) -> String:
  R{+seed, +cu, +cf, +tu, +tf} = r
  "len " ++ U32.show(LEN()) ++ "\nsum of a " ++ U32.show(cu) ++ "\nsum of b " ++ F32.show(cf)
    ++ "\ntotal of a " ++ U32.show(tu) ++ "\ntotal of b " ++ F32.show(tf)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(200n, List.length(&1, String, args))
    IO.print(report(runs(n, R{LEN(), 0, 0.0, 0, 0.0})))
