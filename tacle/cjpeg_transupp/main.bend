# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's cjpeg_transupp (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/cjpeg_transupp/cjpeg_transupp.c), from the Independent
# JPEG Group's transupp.c (Thomas G. Lane); deviations in tacle/README.md.
# Licence: the IJG's, as the program it ports is
# (LICENSES/tacle-cjpeg_transupp-IJG, TACLeBench's README of cjpeg_transupp).
# This software is based in part on the work of the Independent JPEG Group;
# it changes the IJG's transupp.c as tacle/README.md describes.
#
# cjpeg_transupp: jpegtran's lossless transforms on 8 x 8 blocks of DCT
# coefficients (signed chars), as TACLeBench reduced them: vertical flip,
# 90, 270 and 180 degree rotation and transverse transposition, each walking
# the blocks of three components (luma 2 x 2 sampled, two chroma) and
# copying, transposing and negating coefficients from a small input array
# into an output array (TACLeBench keeps one block of input per transform, so
# every block reads the same input and overwrites the same output). The
# inputs come from TACLeBench's random generator, seeded with k on run k
# (TACLeBench: 0). Arrays are Array<U32>s holding each signed char as its
# byte (0 .. 255); negation is mod 256, as the C's store into a signed char.
# Prints the run count and a hash, h = h * 31 + value, of every run's
# checksum (cjpeg_transupp_return: the sum of the five 512-byte outputs) and
# then of the outputs' 2560 values after the last run. RUNS is 11,000 times
# the number of command-line words (1 with no arguments).

import Base

# Helpers
# -------

def lt(+a: U32, +b: U32) -> Bool:
  U32.is_lt(a, b)

# a signed char's byte as a C int (two's complement in a U32)
def sext(+b: U32) -> U32:
  Bool.pick(U32, U32.is_lt(b, 128), b, (b - 256 : U32))

def I32.abs(+a: U32) -> U32:
  Bool.pick(U32, U32.is_ne(U32.and(a, 2147483648), 0), (0 - a : U32), a)

# a % b as C ints (the sign of a)
def I32.mod(+a: U32, +b: U32) -> U32:
  +r = (I32.abs(a) % I32.abs(b) : U32)
  Bool.pick(U32, U32.is_ne(U32.and(a, 2147483648), 0), (0 - r : U32), r)

# The image description (C: the fields of jpeg_compress_struct used)
type Info is Data:
  Info{image_width: U32, image_height: U32, max_h_samp_factor: U32, max_v_samp_factor: U32, num_components: U32}

# A transform's arrays: the source a (and b, the second source where there is
# one), the destination, and src_ptr and dst_ptr as indices
type S is Type:
  S{a: Array<U32>, b: Array<U32>, dst: Array<U32>, sp: U32, dp: U32}

def put(+di: U32, b: Array<U32>, dst: Array<U32>, +sp: U32, +dp: U32, r: Array<U32> & U32) -> S:
  (a, +v) = r
  S{a, b, Array.set(U32, dst, di, v), sp, dp}

def putn(+di: U32, b: Array<U32>, dst: Array<U32>, +sp: U32, +dp: U32, r: Array<U32> & U32) -> S:
  (a, +v) = r
  S{a, b, Array.set(U32, dst, di, U32.and((0 - v : U32), 255)), sp, dp}

def putb(+di: U32, a: Array<U32>, dst: Array<U32>, +sp: U32, +dp: U32, r: Array<U32> & U32) -> S:
  (b, +v) = r
  S{a, b, Array.set(U32, dst, di, v), sp, dp}

def putbn(+di: U32, a: Array<U32>, dst: Array<U32>, +sp: U32, +dp: U32, r: Array<U32> & U32) -> S:
  (b, +v) = r
  S{a, b, Array.set(U32, dst, di, U32.and((0 - v : U32), 255)), sp, dp}

# dst_ptr[di] = src_ptr[si]
def cpa(+si: U32, +di: U32, s: S) -> S:
  S{a, b, dst, +sp, +dp} = s
  put(di, b, dst, sp, dp, Array.get(U32, a, si))

# dst_ptr[di] = -src_ptr[si]
def nga(+si: U32, +di: U32, s: S) -> S:
  S{a, b, dst, +sp, +dp} = s
  putn(di, b, dst, sp, dp, Array.get(U32, a, si))

# the same from the second source
def cpb(+si: U32, +di: U32, s: S) -> S:
  S{a, b, dst, +sp, +dp} = s
  putb(di, a, dst, sp, dp, Array.get(U32, b, si))

def ngb(+si: U32, +di: U32, s: S) -> S:
  S{a, b, dst, +sp, +dp} = s
  putbn(di, a, dst, sp, dp, Array.get(U32, b, si))

# *dst_ptr++ = *src_ptr++
def cpp(s: S) -> S:
  S{a, b, dst, +sp, +dp} = s
  put(dp, b, dst, (sp + 1 : U32), (dp + 1 : U32), Array.get(U32, a, sp))

# *dst_ptr++ = - *src_ptr++
def ngp(s: S) -> S:
  S{a, b, dst, +sp, +dp} = s
  putn(dp, b, dst, (sp + 1 : U32), (dp + 1 : U32), Array.get(U32, a, sp))

# src_ptr = input; dst_ptr = output
def reset(s: S) -> S:
  S{a, b, dst, _, _} = s
  S{a, b, dst, 0, 0}

# dst[j * 8 + i] = src[i * 8 + j], from a or b, maybe negated
def ta(+i: U32, +j: U32, s: S) -> S:
  cpa((i * 8 + j : U32), (j * 8 + i : U32), s)

def tan(+i: U32, +j: U32, s: S) -> S:
  nga((i * 8 + j : U32), (j * 8 + i : U32), s)

def tb(+i: U32, +j: U32, s: S) -> S:
  cpb((i * 8 + j : U32), (j * 8 + i : U32), s)

def tbn(+i: U32, +j: U32, s: S) -> S:
  ngb((i * 8 + j : U32), (j * 8 + i : U32), s)

# if (c) dst[j * 8 + i] = src[i * 8 + j]
def ta.if(c: Bool, +i: U32, +j: U32, s: S) -> S:
  match c:
    case True{}:
      ta(i, j, s)
    case False{}:
      s

def tan.if(c: Bool, +i: U32, +j: U32, s: S) -> S:
  match c:
    case True{}:
      tan(i, j, s)
    case False{}:
      s

def tb.if(c: Bool, +i: U32, +j: U32, s: S) -> S:
  match c:
    case True{}:
      tb(i, j, s)
    case False{}:
      s

# Block loops shared by the transforms
# ------------------------------------

# for (j = 0; j < DCTSIZE; j++) dst[j * 8 + i] = src[i * 8 + j]
def rowa(n: Nat, +i: U32, +j: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      rowa(q, i, (j + 1 : U32), ta(i, j, s))

# the same, negated
def rowan(n: Nat, +i: U32, +j: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      rowan(q, i, (j + 1 : U32), tan(i, j, s))

def rowb(n: Nat, +i: U32, +j: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      rowb(q, i, (j + 1 : U32), tb(i, j, s))

def rowbn(n: Nat, +i: U32, +j: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      rowbn(q, i, (j + 1 : U32), tbn(i, j, s))

# for (i = 0; i < DCTSIZE; i++) { row i; i++; row i negated }: transpose and
# mirror (rot_90's block), from a
def mirra(n: Nat, +i: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      mirra(q, (i + 2 : U32), rowan(8n, (i + 1 : U32), 0, rowa(8n, i, 0, s)))

# the same from b (transverse's bottom-edge block)
def mirrb(n: Nat, +i: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      mirrb(q, (i + 2 : U32), rowbn(8n, (i + 1 : U32), 0, rowb(8n, i, 0, s)))

# for (i = 0; i < DCTSIZE; i++) j = 0;  (leaves i at DCTSIZE)
def setj(n: Nat, +i: U32) -> U32:
  match n:
    case 0n:
      i
    case 1n+q:
      setj(q, (i + 1 : U32))

# for (; j < DCTSIZE; j++) if (c) dst[j * 8 + i] = src[i * 8 + j]
def edgea(n: Nat, +i: U32, +j: U32, +c: Bool, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      edgea(q, i, (j + 1 : U32), c, ta.if(c, i, j, s))

def edgeb(n: Nat, +i: U32, +j: U32, +c: Bool, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      edgeb(q, i, (j + 1 : U32), c, tb.if(c, i, j, s))

# for (j = 0; j < DCTSIZE; j++) { if (c) dst[j*8+i] = src[i*8+j]; j++;
# dst[j*8+i] = -src[i*8+j]; }
def pairs(n: Nat, +i: U32, +j: U32, +c: Bool, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      pairs(q, i, (j + 2 : U32), c, tan(i, (j + 1 : U32), ta.if(c, i, j, s)))

# for (j = 0; j < DCTSIZE; j++) { if (c) dst[j*8+i] = -src[i*8+j]; j++;
# dst[j*8+i] = src[i*8+j]; }
def pairsn(n: Nat, +i: U32, +j: U32, +c: Bool, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      pairsn(q, i, (j + 2 : U32), c, ta(i, (j + 1 : U32), tan.if(c, i, j, s)))

# for (i = 0; i < DCTSIZE; i++) the pairs of row i
def pairs.i(n: Nat, +i: U32, +c: Bool, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      pairs.i(q, (i + 1 : U32), c, pairs(4n, i, 0, c, s))

# Vertical flip (cjpeg_transupp_do_flip_v)
# ----------------------------------------

def fv.op(neg: Bool, s: S) -> S:
  match neg:
    case True{}:
      ngp(s)
    case False{}:
      cpp(s)

def fv.if(c: Bool, neg: Bool, s: S) -> S:
  match c:
    case True{}:
      fv.op(neg, s)
    case False{}:
      s

# j = 0; do { if (c) *dst_ptr++ = (-) *src_ptr++; j++; } while (j < DCTSIZE)
def fv.row(n: Nat, +c: Bool, +neg: Bool, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      fv.row(q, c, neg, fv.if(c, neg, s))

# for (i = 0; i < DCTSIZE; i += 2) an even row copied, an odd row negated
def fv.i(n: Nat, +c: Bool, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      fv.i(q, c, fv.row(8n, c, True{}, fv.row(8n, c, False{}, s)))

# for (dst_blk_x = 0; dst_blk_x < width_in_blocks; dst_blk_x++)
@unsafe def fv.x(n: Nat, +x: U32, +wib: U32, +ch: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      fv.x.at(q, x, wib, ch, lt(x, wib), s)

@unsafe def fv.x.at(q: Nat, +x: U32, +wib: U32, +ch: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      fv.x(q, (x + 1 : U32), wib, ch, fv.i(4n, lt(x, ch), reset(s)))
    case False{}:
      s

# if (dst_blk_y < comp_height) the row of blocks
@unsafe def fv.blks(c: Bool, +wib: U32, +ch: U32, s: S) -> S:
  match c:
    case True{}:
      fv.x(U32.to_nat(wib), 0, wib, ch, s)
    case False{}:
      s

# for (offset_y = 0; offset_y < v_samp_factor; offset_y++)
@unsafe def fv.oy(n: Nat, +oy: U32, +vs: U32, +y: U32, +ch: U32, +wib: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      fv.oy.at(q, oy, vs, y, ch, wib, lt(oy, vs), s)

@unsafe def fv.oy.at(q: Nat, +oy: U32, +vs: U32, +y: U32, +ch: U32, +wib: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      fv.oy(q, (oy + 1 : U32), vs, y, ch, wib, fv.blks(lt(y, ch), wib, ch, s))
    case False{}:
      s

# for (dst_blk_y = 0; dst_blk_y < height_in_blocks; dst_blk_y += v_samp_factor)
@unsafe def fv.y(n: Nat, +y: U32, +hib: U32, +vs: U32, +ch: U32, +wib: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      fv.y.at(q, y, hib, vs, ch, wib, lt(y, hib), s)

@unsafe def fv.y.at(q: Nat, +y: U32, +hib: U32, +vs: U32, +ch: U32, +wib: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      fv.y(q, (y + vs : U32), hib, vs, ch, wib, fv.oy(U32.to_nat(vs), 0, vs, y, ch, wib, s))
    case False{}:
      s

# for (ci = 0; ci < num_components; ci++, v_samp_factor = 1, width_in_blocks = 15)
@unsafe def fv.ci(n: Nat, +ci: U32, +nc: U32, +mr: U32, +vs: U32, +wib: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      fv.ci.at(q, ci, nc, mr, vs, wib, lt(ci, nc), s)

@unsafe def fv.ci.at(q: Nat, +ci: U32, +nc: U32, +mr: U32, +vs: U32, +wib: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      fv.ci(q, (ci + 1 : U32), nc, mr, 1, 15, fv.y(10n, 0, 10, vs, (mr * vs : U32), wib, s))
    case False{}:
      s

# MCU_rows = image_height / (max_v_samp_factor * DCTSIZE); the luma's
# v_samp_factor 8 and width_in_blocks 29 (height_in_blocks: 10)
@unsafe def flip_v(+info: Info, s: S) -> S:
  Info{_, +h, _, +mv, +nc} = info
  fv.ci(U32.to_nat(nc), 0, nc, (h / (mv * 8) : U32), 8, 29, s)

# 90 degree rotation (cjpeg_transupp_do_rot_90)
# ---------------------------------------------

# if (dst_blk_x < comp_width) transpose and mirror, else (edge block)
# transpose (only if dst_blk_y < comp_width)
def r90.blk(c: Bool, +y: U32, +cw: U32, s: S) -> S:
  match c:
    case True{}:
      mirra(4n, 0, s)
    case False{}:
      edgea(8n, setj(8n, 0), 0, lt(y, cw), s)

# for (offset_x = 0; offset_x < h_samp_factor; offset_x++)
@unsafe def r90.ox(n: Nat, +ox: U32, +hs: U32, +x: U32, +y: U32, +cw: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      r90.ox.at(q, ox, hs, x, y, cw, lt(ox, hs), s)

@unsafe def r90.ox.at(q: Nat, +ox: U32, +hs: U32, +x: U32, +y: U32, +cw: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      r90.ox(q, (ox + 1 : U32), hs, x, y, cw, r90.blk(lt(x, cw), y, cw, s))
    case False{}:
      s

# for (dst_blk_x = 0; dst_blk_x < width_in_blocks; dst_blk_x += h_samp_factor)
@unsafe def r90.x(n: Nat, +x: U32, +wib: U32, +hs: U32, +y: U32, +cw: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      r90.x.at(q, x, wib, hs, y, cw, lt(x, wib), s)

@unsafe def r90.x.at(q: Nat, +x: U32, +wib: U32, +hs: U32, +y: U32, +cw: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      r90.x(q, (x + hs : U32), wib, hs, y, cw, r90.ox(U32.to_nat(hs), 0, hs, x, y, cw, s))
    case False{}:
      s

# for (offset_y = 0; offset_y < v_samp_factor; offset_y++)
@unsafe def r90.oy(n: Nat, +oy: U32, +vs: U32, +wib: U32, +hs: U32, +y: U32, +cw: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      r90.oy.at(q, oy, vs, wib, hs, y, cw, lt(oy, vs), s)

@unsafe def r90.oy.at(q: Nat, +oy: U32, +vs: U32, +wib: U32, +hs: U32, +y: U32, +cw: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      r90.oy(q, (oy + 1 : U32), vs, wib, hs, y, cw, r90.x(U32.to_nat(wib), 0, wib, hs, y, cw, s))
    case False{}:
      s

# for (dst_blk_y = 0; dst_blk_y < height_in_blocks; dst_blk_y += v_samp_factor)
@unsafe def r90.y(n: Nat, +y: U32, +hib: U32, +vs: U32, +wib: U32, +hs: U32, +cw: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      r90.y.at(q, y, hib, vs, wib, hs, cw, lt(y, hib), s)

@unsafe def r90.y.at(q: Nat, +y: U32, +hib: U32, +vs: U32, +wib: U32, +hs: U32, +cw: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      r90.y(q, (y + vs : U32), hib, vs, wib, hs, cw, r90.oy(U32.to_nat(vs), 0, vs, wib, hs, y, cw, s))
    case False{}:
      s

# for (ci = 0; ci < num_components; ci++, h_samp_factor = v_samp_factor = 1,
# height_in_blocks = 15, width_in_blocks = 10)
@unsafe def r90.ci(n: Nat, +ci: U32, +nc: U32, +mc: U32, +hs: U32, +vs: U32, +hib: U32, +wib: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      r90.ci.at(q, ci, nc, mc, hs, vs, hib, wib, lt(ci, nc), s)

@unsafe def r90.ci.at(q: Nat, +ci: U32, +nc: U32, +mc: U32, +hs: U32, +vs: U32, +hib: U32, +wib: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      r90.ci(q, (ci + 1 : U32), nc, mc, 1, 1, 15, 10, r90.y(U32.to_nat(hib), 0, hib, vs, wib, hs, (mc * hs : U32), s))
    case False{}:
      s

# MCU_cols = image_width / (max_h_samp_factor * DCTSIZE)
@unsafe def rot_90(+info: Info, s: S) -> S:
  Info{+w, _, +mh, _, +nc} = info
  r90.ci(U32.to_nat(nc), 0, nc, (w / (mh * 8) : U32), 2, 8, 29, 19, s)

# 270 degree rotation (cjpeg_transupp_do_rot_270)
# -----------------------------------------------

# for (j = 0; j < DCTSIZE; j++) { dst[j*8+i] = src[i*8+j]; j++;
# dst[j*8+i] = -src[i*8+j]; }
def r270.j(n: Nat, +i: U32, +j: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      r270.j(q, i, (j + 2 : U32), tan(i, (j + 1 : U32), ta(i, j, s)))

# for (i = 0; i < DCTSIZE; i++) the row
def r270.i(n: Nat, +i: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      r270.i(q, (i + 1 : U32), r270.j(4n, i, 0, s))

# if (dst_blk_y < comp_height) mirror and transpose from input3, else (edge
# block) transpose from input3_2 (only if dst_blk_y < comp_height)
def r270.blk(c: Bool, +y: U32, +ch: U32, s: S) -> S:
  match c:
    case True{}:
      r270.i(8n, 0, s)
    case False{}:
      edgeb(8n, setj(8n, 0), 0, lt(y, ch), s)

@unsafe def r270.ox(n: Nat, +ox: U32, +hs: U32, +y: U32, +ch: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      r270.ox.at(q, ox, hs, y, ch, lt(ox, hs), s)

@unsafe def r270.ox.at(q: Nat, +ox: U32, +hs: U32, +y: U32, +ch: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      r270.ox(q, (ox + 1 : U32), hs, y, ch, r270.blk(lt(y, ch), y, ch, s))
    case False{}:
      s

@unsafe def r270.x(n: Nat, +x: U32, +wib: U32, +hs: U32, +y: U32, +ch: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      r270.x.at(q, x, wib, hs, y, ch, lt(x, wib), s)

@unsafe def r270.x.at(q: Nat, +x: U32, +wib: U32, +hs: U32, +y: U32, +ch: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      r270.x(q, (x + hs : U32), wib, hs, y, ch, r270.ox(U32.to_nat(hs), 0, hs, y, ch, s))
    case False{}:
      s

@unsafe def r270.oy(n: Nat, +oy: U32, +vs: U32, +wib: U32, +hs: U32, +y: U32, +ch: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      r270.oy.at(q, oy, vs, wib, hs, y, ch, lt(oy, vs), s)

@unsafe def r270.oy.at(q: Nat, +oy: U32, +vs: U32, +wib: U32, +hs: U32, +y: U32, +ch: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      r270.oy(q, (oy + 1 : U32), vs, wib, hs, y, ch, r270.x(U32.to_nat(wib), 0, wib, hs, y, ch, s))
    case False{}:
      s

@unsafe def r270.y(n: Nat, +y: U32, +hib: U32, +vs: U32, +wib: U32, +hs: U32, +ch: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      r270.y.at(q, y, hib, vs, wib, hs, ch, lt(y, hib), s)

@unsafe def r270.y.at(q: Nat, +y: U32, +hib: U32, +vs: U32, +wib: U32, +hs: U32, +ch: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      r270.y(q, (y + vs : U32), hib, vs, wib, hs, ch, r270.oy(U32.to_nat(vs), 0, vs, wib, hs, y, ch, s))
    case False{}:
      s

@unsafe def r270.ci(n: Nat, +ci: U32, +nc: U32, +mr: U32, +hs: U32, +vs: U32, +hib: U32, +wib: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      r270.ci.at(q, ci, nc, mr, hs, vs, hib, wib, lt(ci, nc), s)

@unsafe def r270.ci.at(q: Nat, +ci: U32, +nc: U32, +mr: U32, +hs: U32, +vs: U32, +hib: U32, +wib: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      r270.ci(q, (ci + 1 : U32), nc, mr, 1, 1, 15, 10, r270.y(U32.to_nat(hib), 0, hib, vs, wib, hs, (mr * vs : U32), s))
    case False{}:
      s

# MCU_rows = image_height / (max_v_samp_factor * DCTSIZE)
@unsafe def rot_270(+info: Info, s: S) -> S:
  Info{_, +h, _, +mv, +nc} = info
  r270.ci(U32.to_nat(nc), 0, nc, (h / (mv * 8) : U32), 2, 8, 29, 19, s)

# 180 degree rotation (cjpeg_transupp_do_rot_180)
# -----------------------------------------------

def both.op(neg: Bool, s: S) -> S:
  match neg:
    case True{}:
      cpp(ngp(s))
    case False{}:
      ngp(cpp(s))

def both.if(c: Bool, neg: Bool, s: S) -> S:
  match c:
    case True{}:
      both.op(neg, s)
    case False{}:
      s

# for (j = 0; j < DCTSIZE; j += 2) if (c) { *dst++ = *src++; *dst++ = -*src++; }
# (neg: the odd row's -*src, *src)
def both.j(n: Nat, +c: Bool, +neg: Bool, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      both.j(q, c, neg, both.if(c, neg, s))

# for (i = 0; i < DCTSIZE; i += 2) an even and an odd row
def both.i(n: Nat, +c: Bool, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      both.i(q, c, both.j(4n, c, True{}, both.j(4n, c, False{}, s)))

# for (dst_blk_x = 0; dst_blk_x < comp_width; dst_blk_x++): the blocks that can
# be mirrored both ways; dst_blk_x at the end
@unsafe def both.x(n: Nat, +x: U32, +cw: U32, +ch: U32, s: S) -> S & U32:
  match n:
    case 0n:
      (s, x)
    case 1n+q:
      both.x.at(q, x, cw, ch, lt(x, cw), s)

@unsafe def both.x.at(q: Nat, +x: U32, +cw: U32, +ch: U32, more: Bool, s: S) -> S & U32:
  match more:
    case True{}:
      both.x(q, (x + 1 : U32), cw, ch, both.i(4n, lt(x, ch), reset(s)))
    case False{}:
      (s, x)

# j = 0; for (; j < DCTSIZE; j++) *dst++ = (-) *src++
def plain(n: Nat, +neg: Bool, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      plain(q, neg, fv.op(neg, s))

# for (i = 0; i < DCTSIZE; i += 2) an even row copied, an odd row negated
def vonly.i(n: Nat, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      vonly.i(q, plain(8n, True{}, plain(8n, False{}, s)))

# for (; dst_blk_x < width_in_blocks; dst_blk_x++): right-edge blocks, only
# mirrored vertically
@unsafe def vonly.x(n: Nat, +x: U32, +wib: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      vonly.x.at(q, x, wib, lt(x, wib), s)

@unsafe def vonly.x.at(q: Nat, +x: U32, +wib: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      vonly.x(q, (x + 1 : U32), wib, vonly.i(4n, reset(s)))
    case False{}:
      s

@unsafe def mirrored.fin(+wib: U32, r: S & U32) -> S:
  (s, +x) = r
  vonly.x(U32.to_nat(wib), x, wib, s)

# while (i < DCTSIZE2) { *dst++ = *src++; *dst++ = -*src++; i += 2; }
@unsafe def hor.w(n: Nat, +i: U32, s: S) -> S & U32:
  match n:
    case 0n:
      (s, i)
    case 1n+q:
      hor.w.at(q, i, lt(i, 64), s)

@unsafe def hor.w.at(q: Nat, +i: U32, more: Bool, s: S) -> S & U32:
  match more:
    case True{}:
      hor.w(q, (i + 2 : U32), ngp(cpp(s)))
    case False{}:
      (s, i)

# dst_blk_x and i
type XI is Data:
  XI{x: U32, i: U32}

# dst_blk_x = 0; do { the block mirrored horizontally; dst_blk_x++; }
# while (dst_blk_x < comp_width); dst_blk_x and i at the end
@unsafe def hor.x(n: Nat, +x: U32, +cw: U32, s: S) -> S & XI:
  match n:
    case 0n:
      (s, XI{x, 64})
    case 1n+q:
      hor.x.at(q, (x + 1 : U32), cw, hor.w(32n, 0, reset(s)))

@unsafe def hor.x.at(q: Nat, +x: U32, +cw: U32, r: S & U32) -> S & XI:
  (s, +i) = r
  hor.x.end(q, x, cw, i, lt(x, cw), s)

@unsafe def hor.x.end(q: Nat, +x: U32, +cw: U32, +i: U32, more: Bool, s: S) -> S & XI:
  match more:
    case True{}:
      hor.x(q, x, cw, s)
    case False{}:
      (s, XI{x, i})

# do { *dst++ = *src++; i++; } while (i < DCTSIZE2)
@unsafe def copy.dw(n: Nat, +i: U32, s: S) -> S & U32:
  match n:
    case 0n:
      (s, i)
    case 1n+q:
      copy.dw.at(q, (i + 1 : U32), cpp(s))

@unsafe def copy.dw.at(q: Nat, +i: U32, s: S) -> S & U32:
  copy.dw.end(q, i, lt(i, 64), s)

@unsafe def copy.dw.end(q: Nat, +i: U32, more: Bool, s: S) -> S & U32:
  match more:
    case True{}:
      copy.dw(q, i, s)
    case False{}:
      (s, i)

# for (; dst_blk_x < width_in_blocks; dst_blk_x++): right-edge blocks, copied
@unsafe def copy.x(n: Nat, +x: U32, +wib: U32, +i: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      copy.x.at(q, x, wib, i, lt(x, wib), s)

@unsafe def copy.x.at(q: Nat, +x: U32, +wib: U32, +i: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      copy.x.next(q, (x + 1 : U32), wib, copy.dw(64n, i, reset(s)))
    case False{}:
      s

@unsafe def copy.x.next(q: Nat, +x: U32, +wib: U32, r: S & U32) -> S:
  (s, +i) = r
  copy.x(q, x, wib, i, s)

@unsafe def hor.fin(+wib: U32, r: S & XI) -> S:
  (s, XI{+x, +i}) = r
  copy.x(U32.to_nat(wib), x, wib, i, s)

# if (dst_blk_y < comp_height) the row is within the mirrorable area, else
# its blocks are only mirrored horizontally
@unsafe def r180.row(c: Bool, +cw: U32, +ch: U32, +wib: U32, s: S) -> S:
  match c:
    case True{}:
      mirrored.fin(wib, both.x(U32.to_nat(cw), 0, cw, ch, s))
    case False{}:
      hor.fin(wib, hor.x(U32.to_nat((cw + 1 : U32)), 0, cw, s))

@unsafe def r180.oy(n: Nat, +oy: U32, +vs: U32, +y: U32, +cw: U32, +ch: U32, +wib: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      r180.oy.at(q, oy, vs, y, cw, ch, wib, lt(oy, vs), s)

@unsafe def r180.oy.at(q: Nat, +oy: U32, +vs: U32, +y: U32, +cw: U32, +ch: U32, +wib: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      r180.oy(q, (oy + 1 : U32), vs, y, cw, ch, wib, r180.row(lt(y, ch), cw, ch, wib, s))
    case False{}:
      s

@unsafe def r180.y(n: Nat, +y: U32, +hib: U32, +vs: U32, +cw: U32, +ch: U32, +wib: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      r180.y.at(q, y, hib, vs, cw, ch, wib, lt(y, hib), s)

@unsafe def r180.y.at(q: Nat, +y: U32, +hib: U32, +vs: U32, +cw: U32, +ch: U32, +wib: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      r180.y(q, (y + vs : U32), hib, vs, cw, ch, wib, r180.oy(U32.to_nat(vs), 0, vs, y, cw, ch, wib, s))
    case False{}:
      s

# for (ci = 0; ci < num_components; ci++, h_samp_factor = v_samp_factor = 1,
# width_in_blocks = 15, height_in_blocks = 10)
@unsafe def r180.ci(n: Nat, +ci: U32, +nc: U32, +mc: U32, +mr: U32, +hs: U32, +vs: U32, +wib: U32, +hib: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      r180.ci.at(q, ci, nc, mc, mr, hs, vs, wib, hib, lt(ci, nc), s)

@unsafe def r180.ci.at(q: Nat, +ci: U32, +nc: U32, +mc: U32, +mr: U32, +hs: U32, +vs: U32, +wib: U32, +hib: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      r180.ci(q, (ci + 1 : U32), nc, mc, mr, 1, 1, 15, 10, r180.y(U32.to_nat(hib), 0, hib, vs, (mc * hs : U32), (mr * vs : U32), wib, s))
    case False{}:
      s

@unsafe def rot_180(+info: Info, s: S) -> S:
  Info{+w, +h, +mh, +mv, +nc} = info
  r180.ci(U32.to_nat(nc), 0, nc, (w / (mh * 8) : U32), (h / (mv * 8) : U32), 2, 8, 29, 19, s)

# Transverse transposition (cjpeg_transupp_do_transverse)
# -------------------------------------------------------

# for (i = 0; i < DCTSIZE; i++) { pairs of row i; i++; negated pairs of row i }
def tv.mirr(n: Nat, +i: U32, +c: Bool, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      tv.mirr(q, (i + 2 : U32), c, pairsn(4n, (i + 1 : U32), 0, c, pairs(4n, i, 0, c, s)))

# for (i = 0; i < DCTSIZE; i++) for (j = 0; j < DCTSIZE; j++) dst[j*8+i] = src[i*8+j]
def tv.corner(n: Nat, +i: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      tv.corner(q, (i + 1 : U32), rowb(8n, i, 0, s))

# within the mirrorable rows (from input5): mirrored blocks, or right-edge
# blocks mirrored in y only
def tv.top(c: Bool, +yw: Bool, s: S) -> S:
  match c:
    case True{}:
      tv.mirr(4n, 0, yw, s)
    case False{}:
      pairs.i(8n, 0, yw, s)

# bottom rows (from input5_2): mirrored in x only, or the lower right
# corner, only transposed
def tv.bot(c: Bool, s: S) -> S:
  match c:
    case True{}:
      mirrb(4n, 0, s)
    case False{}:
      tv.corner(8n, 0, s)

def tv.blk(top: Bool, +x: U32, +y: U32, +cw: U32, s: S) -> S:
  match top:
    case True{}:
      tv.top(lt(x, cw), lt(y, cw), s)
    case False{}:
      tv.bot(lt(x, cw), s)

# for (offset_x = 0; offset_x < h_samp_factor; offset_x++) { the block;
# dst_blk_x += h_samp_factor; }  dst_blk_x at the end
@unsafe def tv.ox(n: Nat, +ox: U32, +hs: U32, +x: U32, +y: U32, +cw: U32, +ch: U32, s: S) -> S & U32:
  match n:
    case 0n:
      (s, x)
    case 1n+q:
      tv.ox.at(q, ox, hs, x, y, cw, ch, lt(ox, hs), s)

@unsafe def tv.ox.at(q: Nat, +ox: U32, +hs: U32, +x: U32, +y: U32, +cw: U32, +ch: U32, more: Bool, s: S) -> S & U32:
  match more:
    case True{}:
      tv.ox(q, (ox + 1 : U32), hs, (x + hs : U32), y, cw, ch, tv.blk(lt(y, ch), x, y, cw, s))
    case False{}:
      (s, x)

# dst_blk_x = 0; do { the offset_x loop } while (dst_blk_x < width_in_blocks)
@unsafe def tv.x(n: Nat, +x: U32, +wib: U32, +hs: U32, +y: U32, +cw: U32, +ch: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      tv.x.at(q, wib, hs, y, cw, ch, tv.ox(U32.to_nat(hs), 0, hs, x, y, cw, ch, s))

@unsafe def tv.x.at(q: Nat, +wib: U32, +hs: U32, +y: U32, +cw: U32, +ch: U32, r: S & U32) -> S:
  (s, +x) = r
  tv.x.end(q, x, wib, hs, y, cw, ch, lt(x, wib), s)

@unsafe def tv.x.end(q: Nat, +x: U32, +wib: U32, +hs: U32, +y: U32, +cw: U32, +ch: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      tv.x(q, x, wib, hs, y, cw, ch, s)
    case False{}:
      s

# offset_y = 0; do { the dst_blk_x loop; offset_y++; } while (offset_y < v_samp_factor)
@unsafe def tv.oy(n: Nat, +oy: U32, +vs: U32, +wib: U32, +hs: U32, +y: U32, +cw: U32, +ch: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      tv.oy.at(q, (oy + 1 : U32), vs, wib, hs, y, cw, ch, tv.x(U32.to_nat(wib), 0, wib, hs, y, cw, ch, s))

@unsafe def tv.oy.at(q: Nat, +oy: U32, +vs: U32, +wib: U32, +hs: U32, +y: U32, +cw: U32, +ch: U32, s: S) -> S:
  tv.oy.end(q, oy, vs, wib, hs, y, cw, ch, lt(oy, vs), s)

@unsafe def tv.oy.end(q: Nat, +oy: U32, +vs: U32, +wib: U32, +hs: U32, +y: U32, +cw: U32, +ch: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      tv.oy(q, oy, vs, wib, hs, y, cw, ch, s)
    case False{}:
      s

@unsafe def tv.y(n: Nat, +y: U32, +hib: U32, +vs: U32, +wib: U32, +hs: U32, +cw: U32, +ch: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      tv.y.at(q, y, hib, vs, wib, hs, cw, ch, lt(y, hib), s)

@unsafe def tv.y.at(q: Nat, +y: U32, +hib: U32, +vs: U32, +wib: U32, +hs: U32, +cw: U32, +ch: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      tv.y(q, (y + vs : U32), hib, vs, wib, hs, cw, ch, tv.oy(U32.to_nat(vs), 0, vs, wib, hs, y, cw, ch, s))
    case False{}:
      s

# for (ci = 0; ci < num_components; ci++, h_samp_factor = v_samp_factor = 1,
# height_in_blocks = 15, width_in_blocks = 10)
@unsafe def tv.ci(n: Nat, +ci: U32, +nc: U32, +mc: U32, +mr: U32, +hs: U32, +vs: U32, +hib: U32, +wib: U32, s: S) -> S:
  match n:
    case 0n:
      s
    case 1n+q:
      tv.ci.at(q, ci, nc, mc, mr, hs, vs, hib, wib, lt(ci, nc), s)

@unsafe def tv.ci.at(q: Nat, +ci: U32, +nc: U32, +mc: U32, +mr: U32, +hs: U32, +vs: U32, +hib: U32, +wib: U32, more: Bool, s: S) -> S:
  match more:
    case True{}:
      tv.ci(q, (ci + 1 : U32), nc, mc, mr, 1, 1, 15, 10, tv.y(U32.to_nat(hib), 0, hib, vs, wib, hs, (mc * hs : U32), (mr * vs : U32), s))
    case False{}:
      s

@unsafe def transverse(+info: Info, s: S) -> S:
  Info{+w, +h, +mh, +mv, +nc} = info
  tv.ci(U32.to_nat(nc), 0, nc, (w / (mh * 8) : U32), (h / (mv * 8) : U32), 2, 8, 29, 19, s)

# The program's state
# -------------------

# cjpeg_transupp_input .. input5_2 (256, 80, 65, 65, 64, 65, 65 bytes),
# output_data .. output_data5 (512 bytes each), an empty array for the
# transforms with one source, and the random generator's seed
type R is Type:
  R{i1: Array<U32>, i2: Array<U32>, i3: Array<U32>, i32: Array<U32>, i4: Array<U32>, i5: Array<U32>, i52: Array<U32>, o1: Array<U32>, o2: Array<U32>, o3: Array<U32>, o4: Array<U32>, o5: Array<U32>, z: Array<U32>, seed: U32}

# cjpeg_transupp_randomInteger: the next seed (its low byte is the value)
def next(+seed: U32) -> U32:
  (I32.mod((seed * 133 + 81 : U32), 256) - 128 : U32)

# n random bytes into a from slot i; the seed at the end
def fill(n: Nat, +i: U32, +seed: U32, a: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (a, seed)
    case 1n+q:
      +s = next(seed)
      fill(q, (i + 1 : U32), s, Array.set(U32, a, i, U32.and(s, 255)))

def init.g(i1: Array<U32>, i2: Array<U32>, i3: Array<U32>, i32: Array<U32>, i4: Array<U32>, i5: Array<U32>, o1: Array<U32>, o2: Array<U32>, o3: Array<U32>, o4: Array<U32>, o5: Array<U32>, z: Array<U32>, r: Array<U32> & U32) -> R:
  (i52, +sd) = r
  R{i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, sd}

def init.f(i1: Array<U32>, i2: Array<U32>, i3: Array<U32>, i32: Array<U32>, i4: Array<U32>, i52: Array<U32>, o1: Array<U32>, o2: Array<U32>, o3: Array<U32>, o4: Array<U32>, o5: Array<U32>, z: Array<U32>, r: Array<U32> & U32) -> R:
  (i5, +sd) = r
  init.g(i1, i2, i3, i32, i4, i5, o1, o2, o3, o4, o5, z, fill(65n, 0, sd, i52))

def init.e(i1: Array<U32>, i2: Array<U32>, i3: Array<U32>, i32: Array<U32>, i5: Array<U32>, i52: Array<U32>, o1: Array<U32>, o2: Array<U32>, o3: Array<U32>, o4: Array<U32>, o5: Array<U32>, z: Array<U32>, r: Array<U32> & U32) -> R:
  (i4, +sd) = r
  init.f(i1, i2, i3, i32, i4, i52, o1, o2, o3, o4, o5, z, fill(65n, 0, sd, i5))

def init.d(i1: Array<U32>, i2: Array<U32>, i3: Array<U32>, i4: Array<U32>, i5: Array<U32>, i52: Array<U32>, o1: Array<U32>, o2: Array<U32>, o3: Array<U32>, o4: Array<U32>, o5: Array<U32>, z: Array<U32>, r: Array<U32> & U32) -> R:
  (i32, +sd) = r
  init.e(i1, i2, i3, i32, i5, i52, o1, o2, o3, o4, o5, z, fill(64n, 0, sd, i4))

def init.c(i1: Array<U32>, i2: Array<U32>, i32: Array<U32>, i4: Array<U32>, i5: Array<U32>, i52: Array<U32>, o1: Array<U32>, o2: Array<U32>, o3: Array<U32>, o4: Array<U32>, o5: Array<U32>, z: Array<U32>, r: Array<U32> & U32) -> R:
  (i3, +sd) = r
  init.d(i1, i2, i3, i4, i5, i52, o1, o2, o3, o4, o5, z, fill(65n, 0, sd, i32))

def init.b(i1: Array<U32>, i3: Array<U32>, i32: Array<U32>, i4: Array<U32>, i5: Array<U32>, i52: Array<U32>, o1: Array<U32>, o2: Array<U32>, o3: Array<U32>, o4: Array<U32>, o5: Array<U32>, z: Array<U32>, r: Array<U32> & U32) -> R:
  (i2, +sd) = r
  init.c(i1, i2, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, fill(65n, 0, sd, i3))

def init.a(i2: Array<U32>, i3: Array<U32>, i32: Array<U32>, i4: Array<U32>, i5: Array<U32>, i52: Array<U32>, o1: Array<U32>, o2: Array<U32>, o3: Array<U32>, o4: Array<U32>, o5: Array<U32>, z: Array<U32>, r: Array<U32> & U32) -> R:
  (i1, +sd) = r
  init.b(i1, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, fill(80n, 0, sd, i2))

# cjpeg_transupp_init, run k: the seed starts at k (cjpeg_transupp_initSeed)
def init(+k: U32, r: R) -> R:
  R{i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, _} = r
  init.a(i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, fill(256n, 0, k, i1))

# Each transform on its arrays
# ----------------------------

def st.fv.fin(i2: Array<U32>, i3: Array<U32>, i32: Array<U32>, i4: Array<U32>, i5: Array<U32>, i52: Array<U32>, o2: Array<U32>, o3: Array<U32>, o4: Array<U32>, o5: Array<U32>, +sd: U32, s: S) -> R:
  S{i1, z, o1, _, _} = s
  R{i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, sd}

@unsafe def st.fv(+info: Info, r: R) -> R:
  R{i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, +sd} = r
  st.fv.fin(i2, i3, i32, i4, i5, i52, o2, o3, o4, o5, sd, flip_v(info, S{i1, z, o1, 0, 0}))

def st.r90.fin(i1: Array<U32>, i3: Array<U32>, i32: Array<U32>, i4: Array<U32>, i5: Array<U32>, i52: Array<U32>, o1: Array<U32>, o3: Array<U32>, o4: Array<U32>, o5: Array<U32>, +sd: U32, s: S) -> R:
  S{i2, z, o2, _, _} = s
  R{i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, sd}

@unsafe def st.r90(+info: Info, r: R) -> R:
  R{i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, +sd} = r
  st.r90.fin(i1, i3, i32, i4, i5, i52, o1, o3, o4, o5, sd, rot_90(info, S{i2, z, o2, 0, 0}))

def st.r270.fin(i1: Array<U32>, i2: Array<U32>, i4: Array<U32>, i5: Array<U32>, i52: Array<U32>, o1: Array<U32>, o2: Array<U32>, o4: Array<U32>, o5: Array<U32>, z: Array<U32>, +sd: U32, s: S) -> R:
  S{i3, i32, o3, _, _} = s
  R{i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, sd}

@unsafe def st.r270(+info: Info, r: R) -> R:
  R{i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, +sd} = r
  st.r270.fin(i1, i2, i4, i5, i52, o1, o2, o4, o5, z, sd, rot_270(info, S{i3, i32, o3, 0, 0}))

def st.r180.fin(i1: Array<U32>, i2: Array<U32>, i3: Array<U32>, i32: Array<U32>, i5: Array<U32>, i52: Array<U32>, o1: Array<U32>, o2: Array<U32>, o3: Array<U32>, o5: Array<U32>, +sd: U32, s: S) -> R:
  S{i4, z, o4, _, _} = s
  R{i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, sd}

@unsafe def st.r180(+info: Info, r: R) -> R:
  R{i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, +sd} = r
  st.r180.fin(i1, i2, i3, i32, i5, i52, o1, o2, o3, o5, sd, rot_180(info, S{i4, z, o4, 0, 0}))

def st.tv.fin(i1: Array<U32>, i2: Array<U32>, i3: Array<U32>, i32: Array<U32>, i4: Array<U32>, o1: Array<U32>, o2: Array<U32>, o3: Array<U32>, o4: Array<U32>, z: Array<U32>, +sd: U32, s: S) -> R:
  S{i5, i52, o5, _, _} = s
  R{i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, sd}

@unsafe def st.tv(+info: Info, r: R) -> R:
  R{i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, +sd} = r
  st.tv.fin(i1, i2, i3, i32, i4, o1, o2, o3, o4, z, sd, transverse(info, S{i5, i52, o5, 0, 0}))

# cjpeg_transupp_main: dstinfo's image size set before each transform (the
# sampling factors and component count are cjpeg_transupp_init's)
@unsafe def transupp_main(r: R) -> R:
  +wide = {Info{227, 149, 2, 2, 3} : Info}
  +tall = {Info{149, 227, 2, 2, 3} : Info}
  st.tv(tall, st.r180(wide, st.r270(tall, st.r90(tall, st.fv(wide, r)))))

# Checksum and hash
# -----------------

# checksum += output[i] for i < 512, the signed chars as ints
@unsafe def sum(n: Nat, +i: U32, +c: U32, a: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (a, c)
    case 1n+q:
      sum.at(q, i, c, Array.get(U32, a, i))

@unsafe def sum.at(q: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  sum(q, (i + 1 : U32), (c + sext(x) : U32), a)

# h = h * 31 + output[i] for i < 512, the signed chars as ints
@unsafe def hash(n: Nat, +i: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (a, h)
    case 1n+q:
      hash.at(q, i, h, Array.get(U32, a, i))

@unsafe def hash.at(q: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  hash(q, (i + 1 : U32), (h * 31 + sext(x) : U32), a)

# fold the five outputs in order, with sum or hash (go: True{} hashes)
@unsafe def five.fold(go: Bool, +c: U32, a: Array<U32>) -> Array<U32> & U32:
  match go:
    case True{}:
      hash(512n, 0, c, a)
    case False{}:
      sum(512n, 0, c, a)

@unsafe def five.e(+go: Bool, i1: Array<U32>, i2: Array<U32>, i3: Array<U32>, i32: Array<U32>, i4: Array<U32>, i5: Array<U32>, i52: Array<U32>, o1: Array<U32>, o2: Array<U32>, o3: Array<U32>, o4: Array<U32>, z: Array<U32>, +sd: U32, r: Array<U32> & U32) -> R & U32:
  (o5, +c) = r
  (R{i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, sd}, c)

@unsafe def five.d(+go: Bool, i1: Array<U32>, i2: Array<U32>, i3: Array<U32>, i32: Array<U32>, i4: Array<U32>, i5: Array<U32>, i52: Array<U32>, o1: Array<U32>, o2: Array<U32>, o3: Array<U32>, o5: Array<U32>, z: Array<U32>, +sd: U32, r: Array<U32> & U32) -> R & U32:
  (o4, +c) = r
  five.e(go, i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, z, sd, five.fold(go, c, o5))

@unsafe def five.c(+go: Bool, i1: Array<U32>, i2: Array<U32>, i3: Array<U32>, i32: Array<U32>, i4: Array<U32>, i5: Array<U32>, i52: Array<U32>, o1: Array<U32>, o2: Array<U32>, o4: Array<U32>, o5: Array<U32>, z: Array<U32>, +sd: U32, r: Array<U32> & U32) -> R & U32:
  (o3, +c) = r
  five.d(go, i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o5, z, sd, five.fold(go, c, o4))

@unsafe def five.b(+go: Bool, i1: Array<U32>, i2: Array<U32>, i3: Array<U32>, i32: Array<U32>, i4: Array<U32>, i5: Array<U32>, i52: Array<U32>, o1: Array<U32>, o3: Array<U32>, o4: Array<U32>, o5: Array<U32>, z: Array<U32>, +sd: U32, r: Array<U32> & U32) -> R & U32:
  (o2, +c) = r
  five.c(go, i1, i2, i3, i32, i4, i5, i52, o1, o2, o4, o5, z, sd, five.fold(go, c, o3))

@unsafe def five.a(+go: Bool, i1: Array<U32>, i2: Array<U32>, i3: Array<U32>, i32: Array<U32>, i4: Array<U32>, i5: Array<U32>, i52: Array<U32>, o2: Array<U32>, o3: Array<U32>, o4: Array<U32>, o5: Array<U32>, z: Array<U32>, +sd: U32, r: Array<U32> & U32) -> R & U32:
  (o1, +c) = r
  five.b(go, i1, i2, i3, i32, i4, i5, i52, o1, o3, o4, o5, z, sd, five.fold(go, c, o2))

# cjpeg_transupp_return (go False{}: the checksum from c) or the final hash
# (go True{}: from h = c)
@unsafe def five(+go: Bool, +c: U32, r: R) -> R & U32:
  R{i1, i2, i3, i32, i4, i5, i52, o1, o2, o3, o4, o5, z, +sd} = r
  five.a(go, i1, i2, i3, i32, i4, i5, i52, o2, o3, o4, o5, z, sd, five.fold(go, c, o1))

# Runs
# ----

@unsafe def runs.at(n: Nat, +k: U32, +h: U32, r: R & U32) -> U32:
  (st, +c) = r
  runs(n, (k + 1 : U32), (h * 31 + c : U32), st)

def fin(r: R & U32) -> U32:
  (_, +h) = r
  h

# run k: cjpeg_transupp_init(k), cjpeg_transupp_main, cjpeg_transupp_return
@unsafe def runs(n: Nat, +k: U32, +h: U32, r: R) -> U32:
  match n:
    case 0n:
      fin(five(True{}, h, r))
    case 1n+q:
      runs.at(q, k, h, five(False{}, 0, transupp_main(init(k, r))))

def arr(+d: Nat) -> Array<U32>:
  Array.new(U32, d, 0)

@unsafe def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, R{arr(8n), arr(7n), arr(7n), arr(7n), arr(6n), arr(7n), arr(7n), arr(9n), arr(9n), arr(9n), arr(9n), arr(9n), arr(0n), 0}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(11000n, List.length(&1, String, args))))
