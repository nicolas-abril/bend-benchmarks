# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's lms (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/lms/lms.c, Joerg Mische's rewrite of lms.c from Embree's
# "C Algorithms for Real-Time DSP"); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports is Copyright (c) 2016
# Joerg Mische, under the ISC licence, whose notice (LICENSES/tacle-lms-ISC,
# and the header kept in tacle/reference/lms/lms.c) goes with this port.
#
# lms: LMS adaptive signal enhancement in float. lms_init builds, once, 202
# input samples: a sine wave from a 6-entry table plus noise from an LCG
# (pairs of uniforms in the unit disc, by rejection). Each run is lms_main:
# a 21-tap adaptive filter, from zero weights and history, over the 201
# samples: shift the history, update the power estimate sigma, filter, and
# move each weight by the scaled error, predicting each sample's successor.
# Run k reads the input rotated by k mod 202 (as TACLeBench in run 0). The
# input, output, weights and history are Array<F32>s. Prints the run count
# and a hash of every run's 201 outputs, h = h * 31 + their IEEE bits. RUNS
# is 180,000 times the number of command-line words (1 with no arguments).

import Base

def F32.of_bits(u: U32) -> F32:
  U32{w} = u
  F32{w}

type Two is Type:
  Two{a: Array<F32>, b: Array<F32>}

# Input (lms_init)
# ----------------

# lms_sintab: sqrt(2) * sin(PI * i / 10), i = 0 .. 5
def sintab() -> Array<F32>:
  a = Array.new(F32, 3n, 0.0)
  a = Array.set(F32, a, 0, 0.00000000000000000)
  a = Array.set(F32, a, 1, 0.43701603620715901)
  a = Array.set(F32, a, 2, 0.83125389555938600)
  a = Array.set(F32, a, 3, 1.14412282743652560)
  a = Array.set(F32, a, 4, 1.34499703920997637)
  Array.set(F32, a, 5, 1.41421356237309381)

def neg(r: Array<F32> & F32) -> Array<F32> & F32:
  (t, +x) = r
  (t, F32.neg(x))

# lms_sinus(i), i >= 0
def sinus.at(+s: U32, t: Array<F32>, hi: Bool) -> Array<F32> & F32:
  match hi:
    case True{}:
      neg(Array.get(F32, t, Bool.pick(U32, U32.is_gt(s, 15), (20 - s : U32), (s - 10 : U32))))
    case False{}:
      Array.get(F32, t, Bool.pick(U32, U32.is_gt(s, 5), (10 - s : U32), s))

def sinus(+i: U32, t: Array<F32>) -> Array<F32> & F32:
  +s = (i % 20 : U32)
  sinus.at(s, t, U32.is_ge(s, 10))

def lcg(+s: U32) -> U32:
  (s * 1103515245 + 12345 : U32)

# (seed & 0x7fffffff) * scaleFactor - 1.0
def uniform(+s: U32) -> F32:
  (U32.to_f32((s .&. 2147483647 : U32)) * 0.000000000931322574615478515625 - 1.0 : F32)

# The seed after a draw, v1, v2 and r = v1 * v1 + v2 * v2
type Draw is Data:
  Draw{seed: U32, v1: F32, v2: F32, r: F32}

# do { two uniforms v1, v2 } while (v1 * v1 + v2 * v2 > 1.0)
@unsafe def draw(c: Nat, +seed: U32) -> Draw:
  match c:
    case 0n:
      Draw{seed, 0.0, 0.0, 2.0}
    case 1n+p:
      +s1 = lcg(seed)
      +s2 = lcg(s1)
      +v1 = uniform(s1)
      +v2 = uniform(s2)
      +r = (v1 * v1 + v2 * v2 : F32)
      draw.at(p, s2, v1, v2, r, F32.is_gt(r, 1.0))

@unsafe def draw.at(p: Nat, +s: U32, +v1: F32, +v2: F32, +r: F32, again: Bool) -> Draw:
  match again:
    case True{}:
      draw(p, s)
    case False{}:
      Draw{s, v1, v2, r}

# input[at] = sinus(i) + noise * v
def put.at(+at: U32, +nv: F32, inp: Array<F32>, r: Array<F32> & F32) -> Two:
  (t, +s) = r
  Two{t, Array.set(F32, inp, at, (s + nv : F32))}

def put(+i: U32, +nv: F32, t: Array<F32>, inp: Array<F32>) -> Two:
  put.at(i, nv, inp, sinus(i, t))

# lms_init's first draw sets input[1]; then for k = 2, 4, .., 200 a draw sets
# input[k] and input[k + 1]
@unsafe def init.k(c: Nat, +k: U32, +seed: U32, s: Two) -> Two:
  match c:
    case 0n:
      s
    case 1n+p:
      init.k.lo(p, k, s, draw(1000n, seed))

@unsafe def init.k.lo(p: Nat, +k: U32, s: Two, d: Draw) -> Two:
  Two{t, inp} = s
  Draw{+ns, +v1, +v2, +r} = d
  +noise = (1.0 / r : F32)
  init.k.hi(p, k, ns, (noise * v1 : F32), put(k, (noise * v2 : F32), t, inp))

@unsafe def init.k.hi(p: Nat, +k: U32, +seed: U32, +nv1: F32, s: Two) -> Two:
  Two{t, inp} = s
  init.k(p, (k + 2 : U32), seed, put((k + 1 : U32), nv1, t, inp))

@unsafe def init(t: Array<F32>, inp: Array<F32>) -> Two:
  init.first(t, inp, draw(1000n, 1))

@unsafe def init.first(t: Array<F32>, inp: Array<F32>, d: Draw) -> Two:
  Draw{+ns, +v1, +v2, +r} = d
  +noise = (1.0 / r : F32)
  init.k(100n, 2, ns, put(1, (noise * v2 : F32), t, Array.set(F32, inp, 0, 0.0)))

# The filter (lms_calc)
# ---------------------

# for (i = l; i >= 1; i--) history[i] = history[i - 1]
@unsafe def shift(c: Nat, +i: U32, hi: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      hi
    case 1n+p:
      shift.at(p, i, Array.get(F32, hi, (i - 1 : U32)))

@unsafe def shift.at(p: Nat, +i: U32, r: Array<F32> & F32) -> Array<F32>:
  (hi, +x) = r
  shift(p, (i - 1 : U32), Array.set(F32, hi, i, x))

# for (i = 0; i <= l; i++) y += b[i] * history[i]
@unsafe def dot(c: Nat, +i: U32, y: F32, b: Array<F32>, hi: Array<F32>) -> Two & F32:
  match c:
    case 0n:
      (Two{b, hi}, y)
    case 1n+p:
      dot.b(p, i, y, hi, Array.get(F32, b, i))

@unsafe def dot.b(p: Nat, +i: U32, y: F32, hi: Array<F32>, r: Array<F32> & F32) -> Two & F32:
  (b, +x) = r
  dot.h(p, i, y, x, b, Array.get(F32, hi, i))

@unsafe def dot.h(p: Nat, +i: U32, y: F32, +x: F32, b: Array<F32>, r: Array<F32> & F32) -> Two & F32:
  (hi, +z) = r
  dot(p, (i + 1 : U32), (y + x * z : F32), b, hi)

# for (i = 0; i <= l; i++) b[i] += e * history[i]
@unsafe def update(c: Nat, +i: U32, +e: F32, b: Array<F32>, hi: Array<F32>) -> Two:
  match c:
    case 0n:
      Two{b, hi}
    case 1n+p:
      update.h(p, i, e, b, Array.get(F32, hi, i))

@unsafe def update.h(p: Nat, +i: U32, +e: F32, b: Array<F32>, r: Array<F32> & F32) -> Two:
  (hi, +z) = r
  update.b(p, i, e, z, hi, Array.get(F32, b, i))

@unsafe def update.b(p: Nat, +i: U32, +e: F32, +z: F32, hi: Array<F32>, r: Array<F32> & F32) -> Two:
  (b, +w) = r
  update(p, (i + 1 : U32), e, Array.set(F32, b, i, (w + e * z : F32)), hi)

# The filter's state: weights b, history, sigma
type St is Type:
  St{b: Array<F32>, hi: Array<F32>, sigma: F32}

# lms_calc(x, d, b, L = 20, mu, alpha, history, &sigma) -> (state, y)
@unsafe def calc.e(+d: F32, +mu: F32, +sigma: F32, s: Two & F32) -> St & F32:
  (t, +y) = s
  Two{b, hi} = t
  +e = (mu * (d - y) / sigma : F32)
  calc.fin(sigma, y, update(21n, 0, e, b, hi))

def calc.fin(+sigma: F32, +y: F32, t: Two) -> St & F32:
  Two{b, hi} = t
  (St{b, hi, sigma}, y)

@unsafe def calc(+x: F32, +d: F32, +mu: F32, +alpha: F32, st: St) -> St & F32:
  St{b, hi, sigma} = st
  +hi2 = Array.set(F32, shift(20n, 20, hi), 0, x)
  +ns = (alpha * x * x + (1.0 - alpha) * sigma : F32)
  calc.e(d, mu, ns, dot(21n, 0, 0.0, b, hi2))

# Runs (lms_main)
# ---------------

# The run's arrays: input, output, and the filter state
type Run is Type:
  Run{inp: Array<F32>, out: Array<F32>, st: St}

# for (i = 0; i < N; i++) output[i] = lms_calc(input[i], input[i + 1], ..)
@unsafe def samples(c: Nat, +i: U32, +mu: F32, +alpha: F32, ru: Run) -> Run:
  match c:
    case 0n:
      ru
    case 1n+p:
      Run{inp, out, st} = ru
      samples.x(p, i, mu, alpha, out, st, Array.get(F32, inp, i))

@unsafe def samples.x(p: Nat, +i: U32, +mu: F32, +alpha: F32, out: Array<F32>, st: St, r: Array<F32> & F32) -> Run:
  (inp, +x) = r
  samples.d(p, i, mu, alpha, x, out, st, Array.get(F32, inp, (i + 1 : U32)))

@unsafe def samples.d(p: Nat, +i: U32, +mu: F32, +alpha: F32, +x: F32, out: Array<F32>, st: St, r: Array<F32> & F32) -> Run:
  (inp, +d) = r
  samples.y(p, i, mu, alpha, inp, out, calc(x, d, mu, alpha, st))

@unsafe def samples.y(p: Nat, +i: U32, +mu: F32, +alpha: F32, inp: Array<F32>, out: Array<F32>, s: St & F32) -> Run:
  (st, +y) = s
  samples(p, (i + 1 : U32), mu, alpha, Run{inp, Array.set(F32, out, i, y), st})

# for (i = 0; i <= L; i++) b[i] = history[i] = 0
def zero(c: Nat, +i: U32, b: Array<F32>, hi: Array<F32>) -> Two:
  match c:
    case 0n:
      Two{b, hi}
    case 1n+p:
      zero(p, (i + 1 : U32), Array.set(F32, b, i, 0.0), Array.set(F32, hi, i, 0.0))

# lms_main: zero weights and history, sigma = 2, then the samples; mu is
# 0.02 / (L + 1) (a double, rounded to the float parameter), alpha 0.01
@unsafe def lms_main(inp: Array<F32>, out: Array<F32>, s: Two) -> Run:
  Two{b, hi} = s
  samples(201n, 0, F32.of_bits(981051700), 0.01, Run{inp, out, St{b, hi, 2.0}})

# input[i] = table[(i + k) % (N + 1)]
@unsafe def rotate(c: Nat, +i: U32, +k: U32, tab: Array<F32>, inp: Array<F32>) -> Two:
  match c:
    case 0n:
      Two{tab, inp}
    case 1n+p:
      rotate.at(p, i, k, inp, Array.get(F32, tab, ((i + k) % 202 : U32)))

@unsafe def rotate.at(p: Nat, +i: U32, +k: U32, inp: Array<F32>, r: Array<F32> & F32) -> Two:
  (tab, +x) = r
  rotate(p, (i + 1 : U32), k, tab, Array.set(F32, inp, i, x))

# h = h * 31 + bits over c values from a[at]
@unsafe def hash(c: Nat, +at: U32, +h: U32, a: Array<F32>) -> Array<F32> & U32:
  match c:
    case 0n:
      (a, h)
    case 1n+p:
      hash.at(p, at, h, Array.get(F32, a, at))

@unsafe def hash.at(p: Nat, +at: U32, +h: U32, r: Array<F32> & F32) -> Array<F32> & U32:
  (a, +x) = r
  hash(p, (at + 1 : U32), (h * 31 + F32.bits(x) : U32), a)

# the run's arrays between runs: the table, input, output, weights, history
type Arrs is Type:
  Arrs{tab: Array<F32>, inp: Array<F32>, out: Array<F32>, b: Array<F32>, hi: Array<F32>}

@unsafe def runs(n: Nat, +k: U32, +h: U32, ar: Arrs) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      Arrs{tab, inp, out, b, hi} = ar
      runs.main(p, k, h, out, b, hi, rotate(202n, 0, k, tab, inp))

@unsafe def runs.main(p: Nat, +k: U32, +h: U32, out: Array<F32>, b: Array<F32>, hi: Array<F32>, s: Two) -> U32:
  Two{tab, inp} = s
  runs.hash(p, k, h, tab, lms_main(inp, out, zero(21n, 0, b, hi)))

@unsafe def runs.hash(p: Nat, +k: U32, +h: U32, tab: Array<F32>, ru: Run) -> U32:
  Run{inp, out, st} = ru
  St{b, hi, sigma} = st
  runs.next(p, k, tab, inp, b, hi, hash(201n, 0, h, out))

@unsafe def runs.next(p: Nat, +k: U32, tab: Array<F32>, inp: Array<F32>, b: Array<F32>, hi: Array<F32>, s: Array<F32> & U32) -> U32:
  (out, +h) = s
  runs(p, (k + 1 : U32), h, Arrs{tab, inp, out, b, hi})

@unsafe def start(+n: Nat, s: Two) -> U32:
  Two{sin, tab} = s
  runs(n, 0, 0, Arrs{tab, Array.new(F32, 8n, 0.0), Array.new(F32, 8n, 0.0), Array.new(F32, 5n, 0.0), Array.new(F32, 5n, 0.0)})

def run(+n: Nat) -> String:
  +h = start(n, init(sintab(), Array.new(F32, 8n, 0.0)))
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(180000n, List.length(&1, String, args))))
