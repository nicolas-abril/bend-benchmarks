# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's complex_updates (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/complex_updates/complex_updates.c, DSP-Stone's
# n_complex_updates_float); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified, and
# re-distributed freely" (its header, kept in
# tacle/reference/complex_updates/complex_updates.c).
#
# complex_updates: D(i) = C(i) + A(i) B(i) for 16 complex numbers in F32,
# RUNS times, with complex_updates.c's pointer walk and operation order (real
# parts at even slots, imaginary at odd): Dr = Cr + Ar Br, then Dr -= Ai Bi;
# Di = Ci + Ai Br, then Di += Ar Bi, each update read back from D. Run k
# pins the arrays down to TACLeBench's values (A = 2 + 1j, B = 2 + 5j,
# C = 3 + 4j, D = 0) and adds x = (k % 64) / 8 to the first 16 slots of each,
# as complex_updates_init does with its volatile x = 0 (run 0 is
# TACLeBench's). The arrays are four Array<F32>s. Prints the run count and a
# hash of every run's D, h = h * 31 + F32 bits. RUNS is 16,000,000 times the
# number of command-line words (1 with no arguments).

import Base

type Q is Type:
  Q{a: Array<F32>, b: Array<F32>, c: Array<F32>, d: Array<F32>}

# complex_updates_pin_down: 16 times, two slots of each array
def pin_down(n: Nat, +i: U32, q: Q) -> Q:
  match n:
    case 0n:
      q
    case 1n+p:
      Q{a, b, c, d} = q
      +j = (2 * i : U32)
      +j1 = (2 * i + 1 : U32)
      a = Array.set(F32, a, j, 2.0)
      a = Array.set(F32, a, j1, 1.0)
      b = Array.set(F32, b, j, 2.0)
      b = Array.set(F32, b, j1, 5.0)
      c = Array.set(F32, c, j, 3.0)
      c = Array.set(F32, c, j1, 4.0)
      d = Array.set(F32, d, j, 0.0)
      d = Array.set(F32, d, j1, 0.0)
      pin_down(p, (i + 1 : U32), Q{a, b, c, d})

# a[i] += x
def add.at(+i: U32, +x: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +v) = r
  Array.set(F32, a, i, (v + x : F32))

def add(+i: U32, +x: F32, a: Array<F32>) -> Array<F32>:
  add.at(i, x, Array.get(F32, a, i))

# for (i = 0; i < N; i++) A[i] += x; B[i] += x; C[i] += x; D[i] += x
def offset(n: Nat, +i: U32, +x: F32, q: Q) -> Q:
  match n:
    case 0n:
      q
    case 1n+p:
      Q{a, b, c, d} = q
      offset(p, (i + 1 : U32), x, Q{add(i, x, a), add(i, x, b), add(i, x, c), add(i, x, d)})

# complex_updates_main's loop body, at j = 2i, one read at a time (written
# last line first, as each def calls the one above it)

# *p_d++ += *p_a++ * *p_b++: D[j + 1] += A[j] * B[j + 1]
def l4.b(+j: U32, a: Array<F32>, c: Array<F32>, d: Array<F32>, +di: F32, +ar: F32, r: Array<F32> & F32) -> Q:
  (b, +bi) = r
  Q{a, b, c, Array.set(F32, d, (j + 1 : U32), (di + ar * bi : F32))}

def l4.a(+j: U32, b: Array<F32>, c: Array<F32>, d: Array<F32>, +di: F32, r: Array<F32> & F32) -> Q:
  (a, +ar) = r
  l4.b(j, a, c, d, di, ar, Array.get(F32, b, (j + 1 : U32)))

def l4(+j: U32, a: Array<F32>, b: Array<F32>, c: Array<F32>, r: Array<F32> & F32) -> Q:
  (d, +di) = r
  l4.a(j, b, c, d, di, Array.get(F32, a, j))

# *p_d = *p_c++ + *p_a-- * *p_b++: D[j + 1] = C[j + 1] + A[j + 1] * B[j]
def l3.b(+j: U32, a: Array<F32>, c: Array<F32>, d: Array<F32>, +ci: F32, +ai: F32, r: Array<F32> & F32) -> Q:
  (b, +br) = r
  l4(j, a, b, c, Array.get(F32, Array.set(F32, d, (j + 1 : U32), (ci + ai * br : F32)), (j + 1 : U32)))

def l3.a(+j: U32, b: Array<F32>, c: Array<F32>, d: Array<F32>, +ci: F32, r: Array<F32> & F32) -> Q:
  (a, +ai) = r
  l3.b(j, a, c, d, ci, ai, Array.get(F32, b, j))

def l3(+j: U32, a: Array<F32>, b: Array<F32>, d: Array<F32>, r: Array<F32> & F32) -> Q:
  (c, +ci) = r
  l3.a(j, b, c, d, ci, Array.get(F32, a, (j + 1 : U32)))

# *p_d++ -= *p_a * *p_b--: D[j] -= A[j + 1] * B[j + 1]
def l2.b(+j: U32, a: Array<F32>, c: Array<F32>, d: Array<F32>, +dr: F32, +ai: F32, r: Array<F32> & F32) -> Q:
  (b, +bi) = r
  l3(j, a, b, Array.set(F32, d, j, (dr - ai * bi : F32)), Array.get(F32, c, (j + 1 : U32)))

def l2.a(+j: U32, b: Array<F32>, c: Array<F32>, d: Array<F32>, +dr: F32, r: Array<F32> & F32) -> Q:
  (a, +ai) = r
  l2.b(j, a, c, d, dr, ai, Array.get(F32, b, (j + 1 : U32)))

def l2(+j: U32, a: Array<F32>, b: Array<F32>, c: Array<F32>, r: Array<F32> & F32) -> Q:
  (d, +dr) = r
  l2.a(j, b, c, d, dr, Array.get(F32, a, (j + 1 : U32)))

# *p_d = *p_c++ + *p_a++ * *p_b++: D[j] = C[j] + A[j] * B[j]
def l1.b(+j: U32, a: Array<F32>, c: Array<F32>, d: Array<F32>, +cr: F32, +ar: F32, r: Array<F32> & F32) -> Q:
  (b, +br) = r
  l2(j, a, b, c, Array.get(F32, Array.set(F32, d, j, (cr + ar * br : F32)), j))

def l1.a(+j: U32, b: Array<F32>, c: Array<F32>, d: Array<F32>, +cr: F32, r: Array<F32> & F32) -> Q:
  (a, +ar) = r
  l1.b(j, a, c, d, cr, ar, Array.get(F32, b, j))

def l1(+j: U32, a: Array<F32>, b: Array<F32>, d: Array<F32>, r: Array<F32> & F32) -> Q:
  (c, +cr) = r
  l1.a(j, b, c, d, cr, Array.get(F32, a, j))

def update(+j: U32, q: Q) -> Q:
  Q{a, b, c, d} = q
  l1(j, a, b, d, Array.get(F32, c, j))

# for (i = 0; i < N; i++, p_a++): 16 times
def main_loop(n: Nat, +i: U32, q: Q) -> Q:
  match n:
    case 0n:
      q
    case 1n+p:
      main_loop(p, (i + 1 : U32), update((2 * i : U32), q))

# h = h * 31 + bits over D's 32 values, in order
@unsafe def hash(n: Nat, +i: U32, +h: U32, d: Array<F32>) -> Array<F32> & U32:
  match n:
    case 0n:
      (d, h)
    case 1n+p:
      hash.at(p, i, h, Array.get(F32, d, i))

@unsafe def hash.at(p: Nat, +i: U32, +h: U32, r: Array<F32> & F32) -> Array<F32> & U32:
  (d, +x) = r
  hash(p, (i + 1 : U32), (h * 31 + F32.bits(x) : U32), d)

@unsafe def runs.fin(a: Array<F32>, b: Array<F32>, c: Array<F32>, r: Array<F32> & U32) -> Q & U32:
  (d, +h) = r
  (Q{a, b, c, d}, h)

@unsafe def runs.at(+h: U32, q: Q) -> Q & U32:
  Q{a, b, c, d} = q
  runs.fin(a, b, c, hash(32n, 0, h, d))

@unsafe def runs(n: Nat, +k: U32, +h: U32, q: Q) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      +x = (U32.to_f32(U32.and(k, 63)) * 0.125 : F32)
      runs.next(p, k, runs.at(h, main_loop(16n, 0, offset(16n, 0, x, pin_down(16n, 0, q)))))

@unsafe def runs.next(n: Nat, +k: U32, r: Q & U32) -> U32:
  (q, +h) = r
  runs(n, (k + 1 : U32), h, q)

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, Q{Array.new(F32, 5n, 0.0), Array.new(F32, 5n, 0.0), Array.new(F32, 5n, 0.0), Array.new(F32, 5n, 0.0)}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(16000000n, List.length(&1, String, args))))
