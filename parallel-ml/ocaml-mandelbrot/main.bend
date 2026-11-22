# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8,
# mpl/bench/ocaml-mandelbrot/main.sml (a MaPLe version of the OCaml
# benchmarks-game mandelbrot #6, ocaml-source.ml), with mpllib's
# SeqBasis.tabulate; deviations in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# ocaml-mandelbrot: the Mandelbrot set on a w x w grid, w = 8000 times the
# number of command-line words, as a P4 bitmap: up to 50 iterations a pixel,
# eight pixels a byte. The rows are cut into num_domains = min (500, w,
# ceil (w * w / 1000)) contiguous ranges, one worker each, and the workers run
# in parallel (SeqBasis.tabulate 1); a worker fills its rows sequentially.
# Prints the lines main.sml prints, then a hash of the P4 file it writes with
# -output.
#
# The bitmap is one array (a byte per slot) shared between the sides of every
# fork with Base's @unsafe Array.fork and Array.join; each worker writes only
# its own rows.

import Base

def depth(+n: U32) -> Nat:
  1n+U32.log2((U32.max(n, 2) - 1 : U32))

# One pixel
# ---------

@unsafe
def it.chk(esc: Bool, +k: Nat, +cr: F32, +ci: F32, +zr: F32, +zi: F32, +trmti: F32) -> U32:
  match esc:
    case True{}:
      0
    case False{}:
      it.n(k, cr, ci, zr, zi, trmti)

# incr n; !n = niter (k = niter - n)
@unsafe
def it.n(+k: Nat, +cr: F32, +ci: F32, +zr: F32, +zi: F32, +trmti: F32) -> U32:
  match k:
    case 0n:
      1
    case 1n+p:
      it(k, cr, ci, zr, zi, trmti)

# loop (): 1 when the point stays within the limit for niter = 50 steps
@unsafe
def it(+k: Nat, +cr: F32, +ci: F32, +zr: F32, +zi: F32, +trmti: F32) -> U32:
  +zi2 = (((2.0 * zr : F32) * zi : F32) + ci : F32)
  +zr2 = (trmti + cr : F32)
  +tr = (zr2 * zr2 : F32)
  +ti = (zi2 * zi2 : F32)
  it.chk(((tr + ti : F32) > 4.0 : F32), Nat.sub(k, 1n), cr, ci, zr2, zi2, (tr - ti : F32))

# A worker
# --------

def row.end(full: Bool, +rem: U32, +byte: U32, +ptr: U32, a: Array<U32>) -> Array<U32>:
  match full:
    case True{}:
      a
    case False{}:
      a[ptr] <- (byte << U32.to_nat((8 - rem : U32)) : U32)

@unsafe
def row.put(full: Bool, +n: Nat, +x: U32, +w: U32, +fw: F32, +ci: F32, +byte: U32, +ptr: U32, a: Array<U32>) -> Array<U32>:
  match full:
    case True{}:
      row(n, (x + 1 : U32), w, fw, ci, 0, (ptr + 1 : U32), a[ptr] <- byte)
    case False{}:
      row(n, (x + 1 : U32), w, fw, ci, byte, ptr, a)

# the pixels x .. w - 1 of a row, the byte so far, the next byte's slot
@unsafe
def row(+n: Nat, +x: U32, +w: U32, +fw: F32, +ci: F32, +byte: U32, +ptr: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      row.end(U32.is_zero((w % 8 : U32)), (w % 8 : U32), byte, ptr, a)
    case 1n+p:
      +cr = ((U32.to_f32(x) / fw : F32) - 1.5 : F32)
      row.put(U32.is_eq((x % 8 : U32), 7), p, x, w, fw, ci, ((byte << 1n) .|. it(50n, cr, ci, 0.0, 0.0, 0.0) : U32), ptr, a)

# worker w y hi: rows y .. hi - 1; row y's bytes start at y * bw (the byte
# is 0 at every row start: a row's last byte is always flushed)
@unsafe
def worker(+n: Nat, +y: U32, +w: U32, +bw: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      +fw = (U32.to_f32(w) / 2.0 : F32)
      worker(p, (y + 1 : U32), w, bw, row(U32.to_nat(w), 0, w, fw, ((U32.to_f32(y) / fw : F32) - 1.0 : F32), 0, (y * bw : U32), a))

# work i
@unsafe
def work(+i: U32, +w: U32, +bw: U32, +rows: U32, +rem: U32, a: Array<U32>) -> Array<U32>:
  +lo = (i * rows + U32.min(i, rem) : U32)
  +hi = ((i + 1) * rows + U32.min((i + 1 : U32), rem) : U32)
  worker(U32.to_nat((hi - lo : U32)), lo, w, bw, a)

# SeqBasis.tabulate 1 (lo, lo + n) work
@unsafe
def works(+lo: U32, +n: U32, +w: U32, +bw: U32, +rows: U32, +rem: U32, a: Array<U32>) -> Array<U32>:
  works.at(U32.is_le(n, 1), lo, n, w, bw, rows, rem, a)

@unsafe
def works.at(small: Bool, +lo: U32, +n: U32, +w: U32, +bw: U32, +rows: U32, +rem: U32, a: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      works.one(U32.is_zero(n), lo, w, bw, rows, rem, a)
    case False{}:
      works.fork(lo, U32.shr(n), n, w, bw, rows, rem, Array.fork(U32, a))

@unsafe
def works.one(none: Bool, +lo: U32, +w: U32, +bw: U32, +rows: U32, +rem: U32, a: Array<U32>) -> Array<U32>:
  match none:
    case True{}:
      a
    case False{}:
      work(lo, w, bw, rows, rem, a)

@unsafe
def works.fork(+lo: U32, +hf: U32, +n: U32, +w: U32, +bw: U32, +rows: U32, +rem: U32, f: Array<U32> & Array<U32>) -> Array<U32>:
  (a0, a1) = f
  x y = works(lo, hf, w, bw, rows, rem, a0) works((lo + hf : U32), (n - hf : U32), w, bw, rows, rem, a1)
  Array.join(U32, x, y)

# Output
# ------

def str.hash(s: String, +c: U32) -> U32:
  match s:
    case SNil{}:
      c
    case SCon{Chr{x}, t}:
      str.hash(t, (c * 31 + x : U32))

@unsafe
def check.go(+k: Nat, +i: U32, +c: U32, a: Array<U32>) -> U32:
  match k:
    case 0n:
      c
    case 1n+p:
      check.put(p, i, c, a[i])

def check.put(+k: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> U32:
  (a, +x) = r
  check.go(k, (i + 1 : U32), (c * 31 + x : U32), a)

def run(+s: U32) -> String:
  +w = (8000 * s : U32)
  +bw = ((w / 8 : U32) + Bool.to_u32((w % 8 > 0 : U32)) : U32)
  +nd = U32.min(500, U32.min(w, (((w * w : U32) + 999 : U32) / 1000 : U32)))
  +n = (bw * w : U32)
  a = works(0, nd, w, bw, (w / nd : U32), (w % nd : U32), Array.new(U32, depth(n), 0))
  "w " ++ U32.show(w) ++ "\nuse -output XXX to see result\np4 " ++ U32.show(check.go(U32.to_nat(n), 0, str.hash("P4\n" ++ U32.show(w) ++ " " ++ U32.show(w) ++ "\n", 0), a))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(List.length(&1, String, args))))
