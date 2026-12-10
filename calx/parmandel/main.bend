# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/parmandel/parmandel.c;
# deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# parmandel: the Benchmarks Game's mandelbrot bitmap, n by n: pixel (x, y) is
# c = (2x / n - 1.5) + (2y / n - 1) i, iterated up to 50 times while
# |z|^2 <= 4, one bit (1: inside) a pixel, eight to a byte, each row padded
# to whole bytes. The rows are cut into 256 blocks down a balanced binary tree
# whose two sides are parallel calls (calx's C: an OpenMP dynamic schedule);
# the bitmap is one array (a byte a slot) shared between the two sides of
# every fork with Base's @unsafe Array.fork and Array.join, each side writing
# only its own rows. Then the bitmap's 64-bit FNV-1a hash is taken in order.
# n = 6,000 times the number of command-line words (calx runs 6,000). Prints
# the P4 header line and the hash. F32 (calx: double); the expected output is
# reference/parmandel-f32.c's.

import Base

def depth(+n: U32) -> Nat:
  1n+U32.log2((U32.max(n, 2) - 1 : U32))

# One pixel
# ---------

# 1 when z stays within |z|^2 <= 4 for the k steps left; inside: it is
# within now (tr + ti <= 4, with tr = zr^2 and ti = zi^2)
def pixel(k: Nat, inside: Bool, +cr: F32, +ci: F32, +zr: F32, +zi: F32,
          +tr: F32, +ti: F32) -> U32:
  match k inside:
    case _ False{}:
      0
    case 0n True{}:
      1
    case 1n+p True{}:
      +zi2 = (2.0 * zr * zi + ci : F32)
      +zr2 = (tr - ti + cr : F32)
      +tr2 = (zr2 * zr2 : F32)
      +ti2 = (zi2 * zi2 : F32)
      pixel(p, (tr2 + ti2 <= 4.0 : F32), cr, ci, zr2, zi2, tr2, ti2)

def bit(+x: U32, +size: F32, +ci: F32) -> U32:
  pixel(50n, True{}, (2.0 * U32.to_f32(x) / size - 1.5 : F32), ci, 0.0, 0.0, 0.0, 0.0)

def last(+x: U32) -> Bool:
  U32.is_eq((x % 8 : U32), 7)

# One row
# -------

# the last byte of a row whose width is not a multiple of 8, shifted up
def row.end(full: Bool, +n: U32, +acc: U32, +at: U32, a: Array<U32>) -> Array<U32>:
  match full:
    case True{}:
      a
    case False{}:
      a[at] <- (acc << U32.to_nat((8 - n % 8 : U32)) : U32)

# the pixels x .. n - 1 (k of them) of the row whose bytes go from at; acc
# holds the bits of the byte so far; full: x is a byte's last pixel (x % 8 = 7)
def row(k: Nat, full: Bool, +x: U32, +n: U32, +size: F32, +ci: F32,
        +acc: U32, +at: U32, a: Array<U32>) -> Array<U32>:
  match k full:
    case 0n _:
      row.end(U32.is_zero((n % 8 : U32)), n, acc, at, a)
    case 1n+p True{}:
      +b = ((acc << 1n) .|. bit(x, size, ci) : U32)
      row(p, last((x + 1 : U32)), (x + 1 : U32), n, size, ci, 0, (at + 1 : U32),
        a[at] <- b)
    case 1n+p False{}:
      +b = ((acc << 1n) .|. bit(x, size, ci) : U32)
      row(p, last((x + 1 : U32)), (x + 1 : U32), n, size, ci, b, at, a)

# Rows in parallel
# ----------------

# the k rows from y; a row's bytes start at y * rb
def rows(k: Nat, +y: U32, +n: U32, +rb: U32, +size: F32, a: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+p:
      +ci = (2.0 * U32.to_f32(y) / size - 1.0 : F32)
      rows(p, (y + 1 : U32), n, rb, size,
        row(U32.to_nat(n), False{}, 0, n, size, ci, 0, (y * rb : U32), a))

@unsafe
def par.fork(+d: Nat, +lo: U32, +mid: U32, +hi: U32, +n: U32, +rb: U32,
             +size: F32, f: Array<U32> & Array<U32>) -> Array<U32>:
  (a0, a1) = f
  x y = par(d, lo, mid, n, rb, size, a0) par(d, mid, hi, n, rb, size, a1)
  Array.join(U32, x, y)

# the rows lo .. hi - 1, cut in two d times
@unsafe
def par(d: Nat, +lo: U32, +hi: U32, +n: U32, +rb: U32, +size: F32,
        a: Array<U32>) -> Array<U32>:
  match d:
    case 0n:
      rows(U32.to_nat((hi - lo : U32)), lo, n, rb, size, a)
    case 1n+p:
      par.fork(p, lo, ((lo + hi) / 2 : U32), hi, n, rb, size, Array.fork(U32, a))

# FNV-1a, 64-bit
# --------------

type H is Type:
  H{a: Array<U32>, hi: U32, lo: U32}

# h = (h ^ b) * 0x100000001b3 (= 2^40 + 435), mod 2^64, on the halves
def fnv.mix(+hi: U32, +lo: U32, r: Array<U32> & U32) -> H:
  (a, +b) = r
  +l = (lo .^. b : U32)
  +carry = (((l >> 16n) * 435 + (((l .&. 65535) * 435) >> 16n)) >> 16n : U32)
  H{a, (hi * 435 + carry + (l << 8n) : U32), (l * 435 : U32)}

# the k bytes from i, in order
def fnv(k: Nat, +i: U32, s: H) -> H:
  match k:
    case 0n:
      s
    case 1n+p:
      H{a, +hi, +lo} = s
      fnv(p, (i + 1 : U32), fnv.mix(hi, lo, a[i]))

# %08x
def hex8(+x: U32) -> String:
  +h = U32.hex(x)
  String.repeat("0", (8n - String.length(h) : Nat)) ++ h

def show(+n: U32, h: H) -> String:
  H{a, +hi, +lo} = h
  "P4 " ++ U32.show(n) ++ " " ++ U32.show(n) ++ "\nfnv1a " ++ hex8(hi) ++ hex8(lo) ++ "\n"

@unsafe
def run(+n: U32) -> String:
  +rb = ((n + 7) / 8 : U32)
  +size = U32.to_f32(n)
  +bytes = (rb * n : U32)
  a = par(8n, 0, n, n, rb, size, Array.new(U32, depth(bytes), 0))
  show(n, fnv(U32.to_nat(bytes), 0, H{a, 3421674724, 2216829733}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.write(run(U32.from_nat((6000n * List.length(&1, String, args) : Nat))))
