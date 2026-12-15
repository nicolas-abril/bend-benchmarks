# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's fir2dim (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/fir2dim/fir2dim.c, DSPstone's fir2dim_float); deviations in
# tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified,
# and re-distributed freely" (its header, kept in
# tacle/reference/fir2dim/fir2dim.c).
#
# fir2dim: a 3 x 3 FIR filter over a 4 x 4 float image, RUNS times. A run
# (fir2dim_main) pins down its data (fir2dim_pin_down: the image filled with
# v, the 9 coefficients with 1, the image copied into a 6 x 6 array with a
# border of zeros, the output cleared), computes each of the 16 outputs as the
# sum of the coefficients times the 3 x 3 window of the array (three rows of
# three taps), takes fir2dim_result = (int)(out[0] + out[5] + array[9]) and
# pins its data down again. v is 1 + (k mod 1024) / 1024 in run k (1 in run 0,
# as TACLeBench). The image, coefficients, array and output are Array<F32>s,
# walked by index as the C walks its pointers. Prints the run count and a
# hash of every run's 16 outputs and result, h = h * 31 + their IEEE bits
# (the result as an int). RUNS is 5,000,000 times the number of command-line
# words (1 with no arguments).

import Base

type Two is Type:
  Two{a: Array<F32>, b: Array<F32>}

# fir2dim's arrays: image (4 x 4), coefficients (3 x 3), array (6 x 6), output
# (4 x 4)
type Fir is Type:
  Fir{img: Array<F32>, co: Array<F32>, arr: Array<F32>, out: Array<F32>}

# for (j = 0; j < c; j++) a[at + j] = v
def fill(c: Nat, +at: U32, +v: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      fill(p, (at + 1 : U32), v, Array.set(F32, a, at, v))

# Pin down
# --------

# for (i = 0; i < c; i++) *parray++ = *pimage++
@unsafe def pin.copy(c: Nat, +pi: U32, +pa: U32, img: Array<F32>, arr: Array<F32>) -> Two:
  match c:
    case 0n:
      Two{img, arr}
    case 1n+p:
      pin.copy.at(p, pi, pa, arr, Array.get(F32, img, pi))

@unsafe def pin.copy.at(p: Nat, +pi: U32, +pa: U32, arr: Array<F32>, r: Array<F32> & F32) -> Two:
  (img, +x) = r
  pin.copy(p, (pi + 1 : U32), (pa + 1 : U32), img, Array.set(F32, arr, pa, x))

# for (f = 0; f < 4; f++) { *parray++ = 0; 4 x *parray++ = *pimage++; *parray++ = 0; }
@unsafe def pin.rows(c: Nat, +pi: U32, +pa: U32, s: Two) -> Two:
  match c:
    case 0n:
      s
    case 1n+p:
      Two{img, arr} = s
      pin.rows.end(p, pi, pa, pin.copy(4n, pi, (pa + 1 : U32), img, Array.set(F32, arr, pa, 0.0)))

@unsafe def pin.rows.end(p: Nat, +pi: U32, +pa: U32, s: Two) -> Two:
  Two{img, arr} = s
  pin.rows(p, (pi + 4 : U32), (pa + 6 : U32), Two{img, Array.set(F32, arr, (pa + 5 : U32), 0.0)})

def pin.fin(co: Array<F32>, out: Array<F32>, s: Two) -> Fir:
  Two{img, arr} = s
  Fir{img, co, fill(6n, 30, 0.0, arr), fill(16n, 0, 0.0, out)}

# fir2dim_pin_down: image = v, coefficients = 1, array = the image in a
# border of zeros, output = 0
def pin(+v: F32, st: Fir) -> Fir:
  Fir{img, co, arr, out} = st
  pin.fin(fill(9n, 0, 1.0, co), out, pin.rows(4n, 0, 6, Two{fill(16n, 0, v, img), fill(6n, 0, 0.0, arr)}))

# The filter
# ----------

# for (i = 0; i < c; i++) acc += *pcoeff++ * *parray++
@unsafe def taps(c: Nat, +pc: U32, +pa: U32, acc: F32, co: Array<F32>, arr: Array<F32>) -> Two & F32:
  match c:
    case 0n:
      (Two{co, arr}, acc)
    case 1n+p:
      taps.c(p, pc, pa, acc, arr, Array.get(F32, co, pc))

@unsafe def taps.c(p: Nat, +pc: U32, +pa: U32, acc: F32, arr: Array<F32>, r: Array<F32> & F32) -> Two & F32:
  (co, +a) = r
  taps.a(p, pc, pa, acc, a, co, Array.get(F32, arr, pa))

@unsafe def taps.a(p: Nat, +pc: U32, +pa: U32, acc: F32, +a: F32, co: Array<F32>, r: Array<F32> & F32) -> Two & F32:
  (arr, +b) = r
  taps(p, (pc + 1 : U32), (pa + 1 : U32), (acc + a * b : F32), co, arr)

# the three tap loops of one output: parray, parray2 = parray + 6, parray3 =
# parray + 12, pcoeff running on through all nine
@unsafe def window(c: Nat, +pc: U32, +pa: U32, s: Two & F32) -> Two & F32:
  match c:
    case 0n:
      s
    case 1n+p:
      (t, acc) = s
      Two{co, arr} = t
      window(p, (pc + 3 : U32), (pa + 6 : U32), taps(3n, pc, pa, acc, co, arr))

# *poutput = 0; the three tap loops; poutput++ (for f < 4, then k < 4)
@unsafe def pixels(c: Nat, +k: U32, +f: U32, +po: U32, out: Array<F32>, s: Two) -> Two & Array<F32>:
  match c:
    case 0n:
      (s, out)
    case 1n+p:
      Two{co, arr} = s
      pixels.put(p, k, f, po, out, window(3n, 0, (k * 6 + f : U32), (Two{co, arr}, 0.0)))

@unsafe def pixels.put(p: Nat, +k: U32, +f: U32, +po: U32, out: Array<F32>, s: Two & F32) -> Two & Array<F32>:
  (t, acc) = s
  pixels(p, k, (f + 1 : U32), (po + 1 : U32), Array.set(F32, out, po, acc), t)

@unsafe def rows(c: Nat, +k: U32, s: Two & Array<F32>) -> Two & Array<F32>:
  match c:
    case 0n:
      s
    case 1n+p:
      (t, out) = s
      rows(p, (k + 1 : U32), pixels(4n, k, 0, (k * 4 : U32), out, t))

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

# fir2dim_result = out[0] + out[5] + array[9] (int)
def result.a9(+s: F32, out: Array<F32>, r: Array<F32> & F32) -> Two & U32:
  (arr, +x) = r
  (Two{arr, out}, F32.to_u32((s + x : F32)))

def result.o5(+o0: F32, arr: Array<F32>, r: Array<F32> & F32) -> Two & U32:
  (out, +o5) = r
  result.a9((o0 + o5 : F32), out, Array.get(F32, arr, 9))

def result.o0(arr: Array<F32>, r: Array<F32> & F32) -> Two & U32:
  (out, +o0) = r
  result.o5(o0, arr, Array.get(F32, out, 5))

def result(arr: Array<F32>, out: Array<F32>) -> Two & U32:
  result.o0(arr, Array.get(F32, out, 0))

# fir2dim_main: pin down, filter, the result (hashed with the outputs), pin
# down again
@unsafe def main.filter(+v: F32, +h: U32, st: Fir) -> Fir & U32:
  Fir{img, co, arr, out} = st
  main.result(v, h, img, rows(4n, 0, (Two{co, arr}, out)))

@unsafe def main.result(+v: F32, +h: U32, img: Array<F32>, s: Two & Array<F32>) -> Fir & U32:
  (t, out) = s
  Two{co, arr} = t
  main.hash(v, h, img, co, result(arr, out))

@unsafe def main.hash(+v: F32, +h: U32, img: Array<F32>, co: Array<F32>, s: Two & U32) -> Fir & U32:
  (t, +res) = s
  Two{arr, out} = t
  main.pin(v, res, img, co, arr, hash(16n, 0, h, out))

@unsafe def main.pin(+v: F32, +res: U32, img: Array<F32>, co: Array<F32>, arr: Array<F32>, s: Array<F32> & U32) -> Fir & U32:
  (out, +h) = s
  (pin(v, Fir{img, co, arr, out}), (h * 31 + res : U32))

@unsafe def runs(n: Nat, +k: U32, +h: U32, st: Fir) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      +v = (1.0 + U32.to_f32((k .&. 1023 : U32)) / 1024.0 : F32)
      runs.next(p, k, main.filter(v, h, pin(v, st)))

@unsafe def runs.next(p: Nat, +k: U32, s: Fir & U32) -> U32:
  (st, +h) = s
  runs(p, (k + 1 : U32), h, st)

def run(+n: Nat) -> String:
  +h = runs(n, 0, 0, Fir{Array.new(F32, 4n, 0.0), Array.new(F32, 4n, 0.0), Array.new(F32, 6n, 0.0), Array.new(F32, 4n, 0.0)})
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(5000000n, List.length(&1, String, args))))
