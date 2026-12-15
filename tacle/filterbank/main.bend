# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's filterbank (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/filterbank/filterbank.c, from StreamIt's filterbank);
# deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports is under the MIT licence
# (LICENSES/tacle-filterbank-MIT, kept in tacle/reference/filterbank/).
#
# filterbank: a multirate filter bank of 8 branches over 256 float samples:
# each branch convolves the input with its 32-tap filter H, downsamples by 8,
# upsamples by 8 (zeros between), convolves with its 32-tap filter F and adds
# the result to the output y. A run builds the input r[i] = i + 1 + (k mod 256)
# in run k (i + 1 in run 0, as TACLeBench) and the filters, then runs the bank
# twice (filterbank_numiters = 2), as filterbank_main does. The C's arrays (r,
# y, H and F as 8 x 32, and the branch's Vect_H, Vect_Dn, Vect_Up, Vect_F) are
# Array<F32>s, allocated once and threaded through every run. Prints the run
# count and a hash of every run's 256 outputs, h = h * 31 + their IEEE bits.
# RUNS is 3,000 times the number of command-line words (1 with no arguments).

import Base

def I32.is_neg(+a: U32) -> Bool:
  U32.is_ne(U32.and(a, 2147483648), 0)

# two and three arrays handed back together
type Two is Type:
  Two{a: Array<F32>, b: Array<F32>}

type Three is Type:
  Three{a: Array<F32>, b: Array<F32>, c: Array<F32>}

# The bank's arrays (filterbank_main's r, y, H, F; filterbank_core's Vect_H,
# Vect_Dn, Vect_Up, Vect_F)
type FB is Type:
  FB{r: Array<F32>, y: Array<F32>, h: Array<F32>, f: Array<F32>, vh: Array<F32>, vd: Array<F32>, vu: Array<F32>, vf: Array<F32>}

# for (j = 0; j < c; j++) a[at + j] = v
def fill(c: Nat, +at: U32, +v: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      fill(p, (at + 1 : U32), v, Array.set(F32, a, at, v))

# for (j = 0; j < c; j++) dst[j * ds] = src[j * ss]
@unsafe def copy(c: Nat, +j: U32, +ss: U32, +ds: U32, src: Array<F32>, dst: Array<F32>) -> Two:
  match c:
    case 0n:
      Two{src, dst}
    case 1n+p:
      copy.at(p, j, ss, ds, dst, Array.get(F32, src, (j * ss : U32)))

@unsafe def copy.at(p: Nat, +j: U32, +ss: U32, +ds: U32, dst: Array<F32>, r: Array<F32> & F32) -> Two:
  (src, +x) = r
  copy(p, (j + 1 : U32), ss, ds, src, Array.set(F32, dst, (j * ds : U32), x))

# for (j = 0; j < c; j++) y[j] += v[j]
@unsafe def add(c: Nat, +j: U32, y: Array<F32>, v: Array<F32>) -> Two:
  match c:
    case 0n:
      Two{y, v}
    case 1n+p:
      add.v(p, j, y, Array.get(F32, v, j))

@unsafe def add.v(p: Nat, +j: U32, y: Array<F32>, r: Array<F32> & F32) -> Two:
  (v, +x) = r
  add.y(p, j, x, v, Array.get(F32, y, j))

@unsafe def add.y(p: Nat, +j: U32, +x: F32, v: Array<F32>, r: Array<F32> & F32) -> Two:
  (y, +s) = r
  add(p, (j + 1 : U32), Array.set(F32, y, j, (s + x : F32)), v)

# Convolution
# -----------

# for (k = 0; (k < 32) & ((j - k) >= 0); k++) acc += t[tb + k] * x[j - k];
# go is the loop test for k; c is fuel past the 32 taps
@unsafe def conv(c: Nat, +k: U32, +j: U32, +tb: U32, acc: F32, t: Array<F32>, x: Array<F32>, go: Bool) -> Two & F32:
  match c go:
    case 0n _:
      (Two{t, x}, acc)
    case 1n+p False{}:
      (Two{t, x}, acc)
    case 1n+p True{}:
      conv.t(p, k, j, tb, acc, x, Array.get(F32, t, (tb + k : U32)))

@unsafe def conv.t(p: Nat, +k: U32, +j: U32, +tb: U32, acc: F32, x: Array<F32>, r: Array<F32> & F32) -> Two & F32:
  (t, +a) = r
  conv.x(p, k, j, tb, acc, a, t, Array.get(F32, x, (j - k : U32)))

@unsafe def conv.x(p: Nat, +k: U32, +j: U32, +tb: U32, acc: F32, +a: F32, t: Array<F32>, r: Array<F32> & F32) -> Two & F32:
  (x, +b) = r
  +nk = (k + 1 : U32)
  conv(p, nk, j, tb, (acc + a * b : F32), t, x, Bool.and(U32.is_lt(nk, 32), Bool.not(I32.is_neg((j - nk : U32)))))

# for (j = 0; j < c; j++) { o[j] = 0; for k ...: o[j] += t[tb + k] * x[j - k]; }
@unsafe def convolve(c: Nat, +j: U32, +tb: U32, t: Array<F32>, x: Array<F32>, o: Array<F32>) -> Three:
  match c:
    case 0n:
      Three{t, x, o}
    case 1n+p:
      convolve.put(p, j, tb, o, conv(33n, 0, j, tb, 0.0, t, x, Bool.and(U32.is_lt(0, 32), Bool.not(I32.is_neg(j)))))

@unsafe def convolve.put(p: Nat, +j: U32, +tb: U32, o: Array<F32>, r: Two & F32) -> Three:
  (tx, acc) = r
  Two{t, x} = tx
  convolve(p, (j + 1 : U32), tb, t, x, Array.set(F32, o, j, acc))

# The core
# --------

# branch i, step by step: each step gets back the arrays it worked on
@unsafe def branch.h(+i: U32, st: FB) -> FB:
  FB{r, y, h, f, vh, vd, vu, vf} = st
  branch.down(i, y, f, vd, vu, vf, convolve(256n, 0, (i * 32 : U32), h, r, vh))

# Vect_Dn[j] = Vect_H[j * 8]
@unsafe def branch.down(+i: U32, y: Array<F32>, f: Array<F32>, vd: Array<F32>, vu: Array<F32>, vf: Array<F32>, s: Three) -> FB:
  Three{h, r, vh} = s
  branch.up(i, r, y, h, f, vu, vf, copy(32n, 0, 8, 1, vh, vd))

# Vect_Up[j] = 0, then Vect_Up[j * 8] = Vect_Dn[j]
@unsafe def branch.up(+i: U32, r: Array<F32>, y: Array<F32>, h: Array<F32>, f: Array<F32>, vu: Array<F32>, vf: Array<F32>, s: Two) -> FB:
  Two{vh, vd} = s
  branch.f(i, r, y, h, f, vh, vf, copy(32n, 0, 1, 8, vd, fill(256n, 0, 0.0, vu)))

@unsafe def branch.f(+i: U32, r: Array<F32>, y: Array<F32>, h: Array<F32>, f: Array<F32>, vh: Array<F32>, vf: Array<F32>, s: Two) -> FB:
  Two{vd, vu} = s
  branch.y(r, y, h, vh, vd, convolve(256n, 0, (i * 32 : U32), f, vu, vf))

# y[j] += Vect_F[j]
@unsafe def branch.y(r: Array<F32>, y: Array<F32>, h: Array<F32>, vh: Array<F32>, vd: Array<F32>, s: Three) -> FB:
  Three{f, vu, vf} = s
  branch.fin(r, h, f, vh, vd, vu, add(256n, 0, y, vf))

def branch.fin(r: Array<F32>, h: Array<F32>, f: Array<F32>, vh: Array<F32>, vd: Array<F32>, vu: Array<F32>, s: Two) -> FB:
  Two{y, vf} = s
  FB{r, y, h, f, vh, vd, vu, vf}

@unsafe def branches(c: Nat, +i: U32, st: FB) -> FB:
  match c:
    case 0n:
      st
    case 1n+p:
      branches(p, (i + 1 : U32), branch.h(i, st))

# filterbank_core: y = 0, then the 8 branches
@unsafe def core(st: FB) -> FB:
  FB{r, y, h, f, vh, vd, vu, vf} = st
  branches(8n, 0, FB{r, fill(256n, 0, 0.0, y), h, f, vh, vd, vu, vf})

# while (filterbank_numiters-- > 0) filterbank_core(r, y, H, F)
@unsafe def iters(c: Nat, st: FB) -> FB:
  match c:
    case 0n:
      st
    case 1n+p:
      iters(p, core(st))

# Setup (filterbank_main)
# -----------------------

# r[i] = i + 1 + (k mod 256)
def init.r(c: Nat, +i: U32, +k: U32, r: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      r
    case 1n+p:
      init.r(p, (i + 1 : U32), k, Array.set(F32, r, i, U32.to_f32((i + 1 + (k .&. 255) : U32))))

# for j < 8: H[j][i] = i * 32 + j * 8 + j + i + j + 1; F[j][i] = i * j + j * j + j + i
def init.j(c: Nat, +i: U32, +j: U32, h: Array<F32>, f: Array<F32>) -> Two:
  match c:
    case 0n:
      Two{h, f}
    case 1n+p:
      +at = (j * 32 + i : U32)
      init.j(p, i, (j + 1 : U32),
        Array.set(F32, h, at, U32.to_f32((i * 32 + j * 8 + j + i + j + 1 : U32))),
        Array.set(F32, f, at, U32.to_f32((i * j + j * j + j + i : U32))))

@unsafe def init.i(c: Nat, +i: U32, s: Two) -> Two:
  match c:
    case 0n:
      s
    case 1n+p:
      Two{h, f} = s
      init.i(p, (i + 1 : U32), init.j(8n, i, 0, h, f))

@unsafe def setup(+k: U32, st: FB) -> FB:
  FB{r, y, h, f, vh, vd, vu, vf} = st
  setup.fin(init.r(256n, 0, k, r), y, vh, vd, vu, vf, init.i(32n, 0, Two{h, f}))

def setup.fin(r: Array<F32>, y: Array<F32>, vh: Array<F32>, vd: Array<F32>, vu: Array<F32>, vf: Array<F32>, s: Two) -> FB:
  Two{h, f} = s
  FB{r, y, h, f, vh, vd, vu, vf}

# Runs
# ----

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

@unsafe def runs(n: Nat, +k: U32, +h: U32, st: FB) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.hash(p, k, h, iters(2n, setup(k, st)))

@unsafe def runs.hash(p: Nat, +k: U32, +h: U32, st: FB) -> U32:
  FB{r, y, hh, f, vh, vd, vu, vf} = st
  runs.next(p, k, r, hh, f, vh, vd, vu, vf, hash(256n, 0, h, y))

@unsafe def runs.next(p: Nat, +k: U32, r: Array<F32>, hh: Array<F32>, f: Array<F32>, vh: Array<F32>, vd: Array<F32>, vu: Array<F32>, vf: Array<F32>, s: Array<F32> & U32) -> U32:
  (y, +h) = s
  runs(p, (k + 1 : U32), h, FB{r, y, hh, f, vh, vd, vu, vf})

def new() -> Array<F32>:
  Array.new(F32, 8n, 0.0)

def run(+n: Nat) -> String:
  +h = runs(n, 0, 0, FB{new(), new(), new(), new(), new(), Array.new(F32, 5n, 0.0), new(), new()})
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(3000n, List.length(&1, String, args))))
