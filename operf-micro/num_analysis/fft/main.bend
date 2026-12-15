# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's num_analysis fft benchmark (OCamlPro/operf-micro
# @ 037f56c493, share/operf-micro/benchmarks/num_analysis/fft.ml, a Cooley-Tukey
# FFT that came with Akinori ABE's programs); deviations in operf-micro/README.md.
# Licence: MIT (LICENSES/this-repo-MIT); the program it ports has no licence
# header: operf-micro's MIT (LICENSES/operf-micro-MIT).
#
# fft: fft.ml's main: x = [| {re = i; im = 0} |] of 2^20 complex numbers, then
# ifft (fft x), the radix-2 decimation-in-time transform with a table of
# twiddle factors and a bit-reversed copy of its input, the butterflies in
# place; ifft scales by 1/len and negates the imaginary parts before its fft
# (as fft.ml does). Runs it RUNS times (RUNS = 50 times the number of
# command-line words, 1 with none); prints the length, five of the last
# result's values, its hash h = h * 31 + bits over its re, im pairs in order,
# and the sum of every run's hash (mod 2^32).
# Complex numbers are a Cx{re, im} of F32 in an Array<Cx> (fft.ml: a
# Complex.t array of boxed double records); expected.txt is fft.ml computed
# in single precision (reference/num_analysis/fft_f32.ml).

import Base

type Cx is Data:
  Cx{re: F32, im: F32}

def cadd(a: Cx, b: Cx) -> Cx:
  match a b:
    case Cx{+ar, +ai} Cx{+br, +bi}:
      Cx{(ar + br : F32), (ai + bi : F32)}

def csub(a: Cx, b: Cx) -> Cx:
  match a b:
    case Cx{+ar, +ai} Cx{+br, +bi}:
      Cx{(ar - br : F32), (ai - bi : F32)}

def cmul(a: Cx, b: Cx) -> Cx:
  match a b:
    case Cx{+ar, +ai} Cx{+br, +bi}:
      Cx{(ar * br - ai * bi : F32), (ar * bi + ai * br : F32)}

# Complex.exp {re = 0; im = t}: e = exp 0, {e cos t, e sin t}
def cexp(+re: F32, +t: F32) -> Cx:
  +e = F32.exp(re)
  Cx{(e * F32.cos(t) : F32), (e * F32.sin(t) : F32)}

# the n-bit reversal of i
def bitrev(c: Nat, +acc: U32, +i: U32) -> U32:
  match c:
    case 0n:
      acc
    case 1n+p:
      bitrev(p, U32.or(U32.shl(acc), U32.and(i, 1)), U32.shr(i))

# w.(i) = exp {re = 0; im = c * i}, c = -2 pi / len
def twiddle(c: Nat, +i: U32, +k: F32, w: Array<Cx>) -> Array<Cx>:
  match c:
    case 0n:
      w
    case 1n+p:
      twiddle(p, (i + 1 : U32), k, Array.set(Cx, w, i, cexp(0.0, (k * U32.to_f32(i) : F32))))

type FS is Type:
  FS{y: Array<Cx>, w: Array<Cx>}

def perm.put(+i: U32, y: Array<Cx>, r: Array<Cx> & Cx) -> FS.tmp:
  (x, +v) = r
  FS.tmp{x, Array.set(Cx, y, i, v)}

type FS.tmp is Type:
  FS.tmp{x: Array<Cx>, y: Array<Cx>}

# y.(i) = x.(bitrev n_bits i)
def perm(c: Nat, +i: U32, +bits: Nat, s: FS.tmp) -> FS.tmp:
  match c:
    case 0n:
      s
    case 1n+p:
      FS.tmp{x, y} = s
      perm(p, (i + 1 : U32), bits, perm.put(i, y, Array.get(Cx, x, bitrev(bits, 0, i))))

def bfly.w(+j: U32, +k: U32, +a: Cx, +b: Cx, y: Array<Cx>, rw: Array<Cx> & Cx) -> FS:
  (w, +t) = rw
  FS{Array.set(Cx, Array.set(Cx, y, j, cadd(a, cmul(t, b))), k, csub(a, cmul(t, b))), w}

def bfly.b(+j: U32, +k: U32, +im: U32, +a: Cx, w: Array<Cx>, ry: Array<Cx> & Cx) -> FS:
  (y, +b) = ry
  bfly.w(j, k, a, b, y, Array.get(Cx, w, im))

def bfly.a(+j: U32, +k: U32, +im: U32, w: Array<Cx>, ry: Array<Cx> & Cx) -> FS:
  (y, +a) = ry
  bfly.b(j, k, im, a, w, Array.get(Cx, y, k))

# butterfly m n ofs: for i < n / 2, j = ofs + i, k = j + n / 2:
# y.(j) <- a + w.(i m) b; y.(k) <- a - w.(i m) b
def bfly(c: Nat, +i: U32, +m: U32, +half: U32, +ofs: U32, s: FS) -> FS:
  match c:
    case 0n:
      s
    case 1n+p:
      FS{y, w} = s
      +j = (ofs + i : U32)
      bfly(p, (i + 1 : U32), m, half, ofs,
        bfly.a(j, (j + half : U32), (i * m : U32), w, Array.get(Cx, y, j)))

# for i < m: butterfly m n (n i)
def blocks(c: Nat, +i: U32, +m: U32, +n: U32, s: FS) -> FS:
  match c:
    case 0n:
      s
    case 1n+p:
      +half = U32.shr(n)
      blocks(p, (i + 1 : U32), m, n, bfly(U32.to_nat(half), 0, m, half, (n * i : U32), s))

# for nb = 1 to n_bits: n = 2^nb, m = 2^(n_bits - nb)
def stages(c: Nat, +nb: Nat, +bits: Nat, s: FS) -> FS:
  match c:
    case 0n:
      s
    case 1n+p:
      +m = U32.shln(1, Nat.sub(bits, nb))
      stages(p, 1n+nb, bits, blocks(U32.to_nat(m), 0, m, U32.shln(1, nb), s))

def fft.fin(s: FS) -> Array<Cx>:
  FS{y, w} = s
  y

def fft.go(+bits: Nat, w: Array<Cx>, s: FS.tmp) -> Array<Cx>:
  FS.tmp{x, y} = s
  fft.fin(stages(bits, 1n, bits, FS{y, w}))

def fft(+bits: Nat, x: Array<Cx>) -> Array<Cx>:
  +len = U32.shln(1, bits)
  +k = (F32.neg(2.0) * 3.14159265358979 / U32.to_f32(len) : F32)
  w = twiddle(U32.to_nat(U32.shr(len)), 0, k, Array.new(Cx, Nat.sub(bits, 1n), Cx{0.0, 0.0}))
  fft.go(bits, w, perm(U32.to_nat(len), 0, bits, FS.tmp{x, Array.new(Cx, bits, Cx{0.0, 0.0})}))

def normalize(+c: F32, z: Cx) -> Cx:
  match z:
    case Cx{+re, +im}:
      Cx{(c * re : F32), (F32.neg(c) * im : F32)}

def norm.put(+i: U32, +k: F32, r: Array<Cx> & Cx) -> Array<Cx>:
  (x, z) = r
  Array.set(Cx, x, i, normalize(k, z))

def norm(c: Nat, +i: U32, +k: F32, x: Array<Cx>) -> Array<Cx>:
  match c:
    case 0n:
      x
    case 1n+p:
      norm(p, (i + 1 : U32), k, norm.put(i, k, Array.get(Cx, x, i)))

# ifft x = fft (Array.map normalize x), c = 1 / len
def ifft(+bits: Nat, x: Array<Cx>) -> Array<Cx>:
  +len = U32.shln(1, bits)
  fft(bits, norm(U32.to_nat(len), 0, (1.0 / U32.to_f32(len) : F32), x))

def init(c: Nat, +i: U32, x: Array<Cx>) -> Array<Cx>:
  match c:
    case 0n:
      x
    case 1n+p:
      init(p, (i + 1 : U32), Array.set(Cx, x, i, Cx{U32.to_f32(i), 0.0}))

def once(+bits: Nat) -> Array<Cx>:
  ifft(bits, fft(bits, init(U32.to_nat(U32.shln(1, bits)), 0, Array.new(Cx, bits, Cx{0.0, 0.0}))))

# Output
# ------

def show.at(+i: U32, r: Array<Cx> & Cx) -> Array<Cx> & String:
  (y, z) = r
  match z:
    case Cx{+re, +im}:
      (y, "y[" ++ U32.show(i) ++ "] " ++ F32.show(re) ++ " " ++ F32.show(im) ++ "\n")

def show.cat(s: String, r: Array<Cx> & String) -> Array<Cx> & String:
  (y, t) = r
  (y, s ++ t)

def show.go(c: Nat, +i: U32, r: Array<Cx> & String) -> Array<Cx> & String:
  match c:
    case 0n:
      r
    case 1n+p:
      (y, s) = r
      show.go(p, (i + 1 : U32), show.cat(s, show.at(i, Array.get(Cx, y, i))))

def hash.z(+h: U32, z: Cx) -> U32:
  match z:
    case Cx{+re, +im}:
      ((h * 31 + F32.bits(re)) * 31 + F32.bits(im) : U32)

def hash.at(+h: U32, r: Array<Cx> & Cx) -> Array<Cx> & U32:
  (y, z) = r
  (y, hash.z(h, z))

def hash(c: Nat, +i: U32, s: Array<Cx> & U32) -> Array<Cx> & U32:
  match c:
    case 0n:
      s
    case 1n+p:
      (y, +h) = s
      hash(p, (i + 1 : U32), hash.at(h, Array.get(Cx, y, i)))

def hash.out(r: Array<Cx> & U32) -> U32:
  (y, +h) = r
  h

def report.hash(+len: U32, r: Array<Cx> & String) -> String:
  (y, s) = r
  "len " ++ U32.show(len) ++ "\n" ++ s ++ "hash " ++ U32.show(hash.out(hash(U32.to_nat(len), 0, (y, 0))))

def report.fin(+len: U32, r: Array<Cx> & String) -> String:
  (y, s) = r
  s2 = show.cat(s, show.at((len - 1 : U32), Array.get(Cx, y, (len - 1 : U32))))
  report.hash(len, s2)

def report(+bits: Nat, y: Array<Cx>) -> String:
  report.fin(U32.shln(1, bits), show.go(4n, 0, (y, "")))

def runs.add(+t: U32, r: Array<Cx> & U32) -> Array<Cx> & U32:
  (y, +h) = r
  (y, (t + h : U32))

# run ifft (fft x) c times; returns the last result and the sum of every
# result's hash
def runs(c: Nat, +bits: Nat, s: Array<Cx> & U32) -> Array<Cx> & U32:
  match c:
    case 0n:
      s
    case 1n+p:
      (y, +t) = s
      runs(p, bits, runs.add(t, hash(U32.to_nat(U32.shln(1, bits)), 0, (once(bits), 0))))

def report.all(+bits: Nat, r: Array<Cx> & U32) -> String:
  (y, +t) = r
  report(bits, y) ++ "\nsum of hashes " ++ U32.show(t)

def BITS() -> Nat:
  20n

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(50n, List.length(&1, String, args))
    IO.print(report.all(BITS(), runs(r, BITS(), (Array.new(Cx, 0n, Cx{0.0, 0.0}), 0))))
