# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of benchmarksgame-team/benchmarksgame @ 40296663ed,
# public/download/benchmarksgame-sourcecode.zip, mandelbrot/mandelbrot.gcc-8.gcc
# (Greg Buchholz's C program); deviations in clbg/README.md.
# Licence: BSD-3-Clause (LICENSES/benchmarksgame-BSD-3-Clause, for the program it ports).
#
# mandelbrot: the Mandelbrot set on [-1.5, 0.5] x [-1, 1] as an N x N
# bitmap in PBM (P4) format, a pixel set when 50 iterations of z^2 + c
# stay within |z| <= 2; in F32. Instead of writing the bitmap it prints its
# byte count and FNV-1a hash (clbg/digest.c). N = 6000 times the length of
# IO.args (the Benchmarks Game draws 16000).

import Base

type Out is Data:
  Out{bytes: U32, hash: U32}

def put(o: Out, +b: U32) -> Out:
  Out{+n, +h} = o
  Out{U32.inc(n), U32.mul(U32.xor(h, b), 16777619)}

def put.str(s: String, o: Out) -> Out:
  match s:
    case SNil{}:
      o
    case SCon{Chr{+c}, t}:
      put.str(t, put(o, c))

# the C program's inner loop: while i < 50 and Tr + Ti <= 4; in is that
# test, and the pixel's bit once the loop stops
def point(i: Nat, +zr: F32, +zi: F32, +tr: F32, +ti: F32, +cr: F32, +ci: F32,
          in: Bool) -> Bool:
  match i in:
    case _ False{}:
      False{}
    case 0n True{}:
      True{}
    case 1n+p True{}:
      +zi1 = F32.add(F32.mul(F32.mul(2.0, zr), zi), ci)
      +zr1 = F32.add(F32.sub(tr, ti), cr)
      +tr1 = F32.mul(zr1, zr1)
      +ti1 = F32.mul(zi1, zi1)
      point(p, zr1, zi1, tr1, ti1, cr, ci, F32.is_le(F32.add(tr1, ti1), 4.0))

# a row: byte_acc collects bits, a byte goes out after every eighth pixel
# and, padded, after the last one
type Row is Data:
  Row{acc: U32, bits: U32, o: Out}

def row.at(+w: U32, +acc: U32, +bits: U32, o: Out, full: Bool, last: Bool) ->
  Row:
  match full last:
    case True{} _:
      Row{0, 0, put(o, acc)}
    case False{} True{}:
      +pad = U32.to_nat(U32.sub(8, U32.mod(w, 8)))
      Row{0, 0, put(o, U32.and(U32.shln(acc, pad), 255))}
    case False{} False{}:
      Row{acc, bits, o}

def row.put(+w: U32, +x: U32, bit: Bool, r: Row) -> Row:
  Row{acc, bits, o} = r
  +acc1 = U32.or(U32.shl(acc), Bool.to_u32(bit))
  +bits1 = U32.inc(bits)
  row.at(w, acc1, bits1, o, U32.is_eq(bits1, 8), U32.is_eq(x, U32.sub(w, 1)))

def row(n: Nat, +w: U32, +x: U32, +ci: F32, +fw: F32, r: Row) -> Row:
  match n:
    case 0n:
      r
    case 1n+p:
      +cr = F32.sub(F32.div(F32.mul(2.0, U32.to_f32(x)), fw), 1.5)
      row(p, w, U32.inc(x), ci, fw,
        row.put(w, x, point(50n, 0.0, 0.0, 0.0, 0.0, cr, ci, True{}), r))

def rows(n: Nat, +w: U32, +y: U32, r: Row) -> Row:
  match n:
    case 0n:
      r
    case 1n+p:
      +fw = U32.to_f32(w)
      +ci = F32.sub(F32.div(F32.mul(2.0, U32.to_f32(y)), fw), 1.0)
      rows(p, w, U32.inc(y), row(U32.to_nat(w), w, 0, ci, fw, r))

def show(r: Row) -> String:
  Row{acc, bits, o} = r
  Out{+n, +h} = o
  "bytes " ++ U32.show(n) ++ "\nfnv1a " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +w : U32 = U32.from_nat(Nat.mul(6000n, List.length(&1, String, args)))
    +o : Out = put.str("P4\n" ++ U32.show(w) ++ " " ++ U32.show(w) ++ "\n",
      Out{0, 2166136261})
    IO.print(show(rows(U32.to_nat(w), w, 0, Row{0, 0, o})))
