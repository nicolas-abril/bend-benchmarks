# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's matrix1 (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/matrix1/matrix1.c, DSP-Stone's matrix1); deviations in
# tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified, and
# re-distributed freely" (its header, kept in tacle/reference/matrix1/matrix1.c).
#
# matrix1: C = A B for 10 x 10 matrices of C ints, RUNS times, with matrix1.c's
# pointer walk: for each column k of C (B is stored by columns, C too), for each
# row i of A, C's entry is zeroed and then accumulated in memory over the 10
# products, A walked row by row and B down its column k. Run k sets every entry
# of A and B to 1 + k % 1024 and C to 0, as matrix1_pin_down does with 1
# (TACLeBench's input is the run 0 one; the bound keeps C's ints from
# overflowing). The matrices are three Array<U32>s, the ints in two's
# complement. Prints the run count and a hash of every run's C,
# h = h * 31 + value. RUNS is 2,000,000 times the number of command-line words
# (1 with no arguments).

import Base

type M is Type:
  M{a: Array<U32>, b: Array<U32>, c: Array<U32>}

# matrix1_pin_down(x): A[i] = x, B[i] = x, C[i] = 0, 100 entries each
def pin_down(c: Nat, +i: U32, +x: U32, m: M) -> M:
  match c:
    case 0n:
      m
    case 1n+p:
      M{a, b, cm} = m
      a[i] <- x
      b[i] <- x
      cm[i] <- 0
      pin_down(p, (i + 1 : U32), x, M{a, b, cm})

# *p_c += *p_a++ * *p_b++, 10 times (Y)
@unsafe def dot(c: Nat, +pa: U32, +pb: U32, +pc: U32, m: M) -> M:
  match c:
    case 0n:
      m
    case 1n+p:
      M{a, b, cm} = m
      dot.a(p, pa, pb, pc, b, cm, a[pa])

@unsafe def dot.a(p: Nat, +pa: U32, +pb: U32, +pc: U32, b: Array<U32>, cm: Array<U32>, r: Array<U32> & U32) -> M:
  (a, +x) = r
  dot.b(p, pa, pb, pc, a, cm, x, b[pb])

@unsafe def dot.b(p: Nat, +pa: U32, +pb: U32, +pc: U32, a: Array<U32>, cm: Array<U32>, +x: U32, r: Array<U32> & U32) -> M:
  (b, +y) = r
  dot.c(p, pa, pb, pc, a, b, (x * y : U32), cm[pc])

@unsafe def dot.c(p: Nat, +pa: U32, +pb: U32, +pc: U32, a: Array<U32>, b: Array<U32>, +xy: U32, r: Array<U32> & U32) -> M:
  (cm, +z) = r
  cm[pc] <- (z + xy : U32)
  dot(p, (pa + 1 : U32), (pb + 1 : U32), pc, M{a, b, cm})

# for (i = 0; i < X; i++) { p_b = &B[k * Y]; *p_c = 0; the dot product; p_c++; }
# (p_a goes on from where the last row left it)
@unsafe def rows(c: Nat, +pa: U32, +pb: U32, +pc: U32, m: M) -> M:
  match c:
    case 0n:
      m
    case 1n+p:
      M{a, b, cm} = m
      cm[pc] <- 0
      rows(p, (pa + 10 : U32), pb, (pc + 1 : U32), dot(10n, pa, pb, pc, M{a, b, cm}))

# for (k = 0; k < Z; k++) { p_a = &A[0]; the rows }
@unsafe def cols(c: Nat, +k: U32, +pc: U32, m: M) -> M:
  match c:
    case 0n:
      m
    case 1n+p:
      cols(p, (k + 1 : U32), (pc + 10 : U32), rows(10n, 0, (k * 10 : U32), pc, m))

# h = h * 31 + value over C's 100 values, in order
@unsafe def hash(c: Nat, +i: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, h)
    case 1n+p:
      hash.at(p, i, h, a[i])

@unsafe def hash.at(p: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  hash(p, (i + 1 : U32), (h * 31 + x : U32), a)

@unsafe def runs(n: Nat, +k: U32, +h: U32, m: M) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.hash(p, k, h, cols(10n, 0, 0, pin_down(100n, 0, (U32.and(k, 1023) + 1 : U32), m)))

@unsafe def runs.hash(n: Nat, +k: U32, +h: U32, m: M) -> U32:
  M{a, b, cm} = m
  runs.at(n, k, a, b, hash(100n, 0, h, cm))

@unsafe def runs.at(n: Nat, +k: U32, a: Array<U32>, b: Array<U32>, r: Array<U32> & U32) -> U32:
  (cm, +h) = r
  runs(n, (k + 1 : U32), h, M{a, b, cm})

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, M{Array.new(U32, 7n, 0), Array.new(U32, 7n, 0), Array.new(U32, 7n, 0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(2000000n, List.length(&1, String, args))))
