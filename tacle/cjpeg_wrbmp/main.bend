# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's cjpeg_wrbmp (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/cjpeg_wrbmp/cjpeg_wrbmp.c and input.c), from the
# Independent JPEG Group's wrbmp.c (Thomas G. Lane); deviations in
# tacle/README.md.
# Licence: the IJG's, as the program it ports is (LICENSES/tacle-cjpeg_wrbmp-IJG,
# TACLeBench's README of cjpeg_wrbmp). This software is based in part on the
# work of the Independent JPEG Group; it changes the IJG's wrbmp.c as
# tacle/README.md describes.
#
# cjpeg_wrbmp: the BMP writer's finish_output_bmp and write_colormap, as
# TACLeBench drives them: twice (for a 2-component and a 3-component output,
# both with a 256-entry colormap), walk the 30 output rows (no progress
# monitor), then write the colormap as 256 four-byte entries (blue, green,
# red, 0) and pad it with zeros to 768 entries, byte by byte into a 6144-byte
# output buffer, summing the bytes into a checksum. The colormap (3 x 256
# bytes, input.c's) is an Array<U32> of a byte a slot, rebuilt each run with k
# added to every entry (mod 256) on run k; the output buffer is an
# Array<U32>. Prints the run count and a hash, h = h * 31 + value, of every
# run's checksum and then of the 6144 output bytes after the last run. RUNS is
# 800,000 times the number of command-line words (1 with no arguments).

import Base

# Data
# ----

# input.c's colormap (tmp[3][256]), two hex digits a byte, row after row
def colormap.hex() -> String:
  "2c69994797a0bc5ad183dd725d7cd0cfda36917199efe253f3976243729953ba7448bcbe6da2da85d0d173fb87598fe2e6f698f39873b44ef6a4fa754c9698bcfbc37f6fe1d05e5d8f83c9d3635dbe9d79f075b9a78998bcfa3bf8f573f0c0d18f8862e0a78784bd48f9cd2c6a6093f7f9e4e0f9be7087a85fcdab3a704fce4bf2bcbde1b951dd99f4c6aba39fd1f08a94cfa6c0bc9762bed19ae14860f9bfdfcfa3cf85fbb787899ff7a7537bc7cb908eed4d8075a9ca8880bca837dea9743c4baf66d9a8b9bde17dc0706fa8efe1a86181beafa9e1aae2e1e2e0866afade94f1a8a6a05fbe66b4c16f97a5abc83486a9dfa6e1a96fb96d38f49dfae2e777bc2a8f2e5b54c98c5b528c1f582cab3973ce3b91757435e875503c424075ae59b2933f533b678bd34044627635775aa1e8ab62b0ec769db44d72581c77286145bdfce17760db5452699e31c83d754e3f938c456c5aa169be72544c462b9cde60488f5a6938904e8123426564316982a0ef818d532b446a84535c82af3f834fc06939a076a28d4ec080cec9cba29fa3ddb79db1bdc0818236682d65fc345bb131dd746f8f5c8e9f83ad3d9fad5181d6d5918fe843918263ed6ea083433281837f4c5ccb60ceb0b45563a276404ebebf2d65813a48d3317373553d64746b8f75db9ae1aea0a377be6aba312db193558a2aae3b447847813895614458943cefb395682c4c25384c987a994dbf294c27612e6dac2b745b6631c944582d355fa0af66a474324c2d56bdd8323d5dc45b643a74dfa6667edd9e56eb37717834732a5637a5f7c2a06caa6c624da82ab346603e47d864479b79925686697231643277da5f51dc4e66327d44aa243e77812c97488ff183894f49377acc494a83dd355948b23c40919d9cb165b470c2ceb2a8dd99c977dea5bcd475b42d862a82e52f6bac28dd92848a6e90bc708440a2918cc8b5d78bc5b76a7e7459cc987ba1342e83a7ad3e469797c5b1b860616582363f8db92d7e602e47ac2672646a45768a7f637fc6ccf2f8c5f14abdb2fc412d949161a82d6f2b40a450712f88532a5bc55fdea75c62"

def hexd(+c: U32) -> U32:
  Bool.pick(U32, U32.is_lt(c, 97), (c - 48 : U32), (c - 87 : U32))

@unsafe def load.lo(s: String, +i: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SNil{}:
      a
    case SCon{c, t}:
      load(t, (i + 1 : U32), Array.set(U32, a, i, (hi * 16 + hexd(Char.to_u32(c)) : U32)))

# the bytes of a hex string into an array from slot i
@unsafe def load(s: String, +i: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SNil{}:
      a
    case SCon{c, t}:
      load.lo(t, i, hexd(Char.to_u32(c)), a)

# The state
# ---------

# C: cjpeg_wrbmp_colormap[3][256] (slot c * 256 + i), cjpeg_wrbmp_output_array
# (6144 bytes), cjpeg_wrbmp_jpeg_stream (an index into it) and
# cjpeg_wrbmp_checksum
type St is Type:
  St{cmap: Array<U32>, out: Array<U32>, ptr: U32, sum: U32}

# C: cd_progress_ptr's fields used here (TACLeBench's pointer is null)
type Progress is Data:
  Progress{pass_counter: U32, pass_limit: U32, completed_extra_passes: U32}

# C: the fields of jpeg_decompress_struct used here
type Dec is Data:
  Dec{progress: Maybe<&2, Progress>, output_height: U32, actual_number_of_colors: U32, out_color_components: U32}

# cjpeg_wrbmp_putc_modified: *stream++ = character; checksum += character
def putc(+c: U32, st: St) -> St:
  St{cmap, out, +ptr, +sum} = st
  St{cmap, Array.set(U32, out, ptr, c), (ptr + 1 : U32), (sum + c : U32)}

def getc.fin(out: Array<U32>, +ptr: U32, +sum: U32, r: Array<U32> & U32) -> St & U32:
  (cmap, +v) = r
  (St{cmap, out, ptr, sum}, v)

# GETJSAMPLE(cjpeg_wrbmp_colormap[c][i]): slot c * 256 + i
def getc(+at: U32, st: St) -> St & U32:
  St{cmap, out, +ptr, +sum} = st
  getc.fin(out, ptr, sum, Array.get(U32, cmap, at))

# cjpeg_wrbmp_finish_output_bmp
# -----------------------------

def finish.row(+row: U32, +h: U32, p: Maybe<&2, Progress>) -> Maybe<&2, Progress>:
  match p:
    case None{}:
      None{}
    case Some{Progress{_, _, +c}}:
      Some{Progress{(h - row : U32), h, c}}

# for (row = output_height; row > 0; --row): the progress fields if any
@unsafe def finish.rows(n: Nat, +row: U32, +h: U32, p: Maybe<&2, Progress>) -> Maybe<&2, Progress>:
  match n:
    case 0n:
      p
    case 1n+q:
      finish.rows.at(q, row, h, U32.is_gt(row, 0), p)

@unsafe def finish.rows.at(q: Nat, +row: U32, +h: U32, more: Bool, p: Maybe<&2, Progress>) -> Maybe<&2, Progress>:
  match more:
    case True{}:
      finish.rows(q, (row - 1 : U32), h, finish.row(row, h, p))
    case False{}:
      p

def finish.extra(p: Maybe<&2, Progress>) -> Maybe<&2, Progress>:
  match p:
    case None{}:
      None{}
    case Some{Progress{+a, +b, +c}}:
      Some{Progress{a, b, (c + 1 : U32)}}

def finish(d: Dec) -> Dec:
  Dec{p, +h, +nc, +cc} = d
  Dec{finish.extra(finish.rows(U32.to_nat(h), h, h, p)), h, nc, cc}

# cjpeg_wrbmp_write_colormap
# --------------------------

def entry.pad(four: Bool, st: St) -> St:
  match four:
    case True{}:
      putc(0, st)
    case False{}:
      st

def entry.r(+es: U32, r: St & U32) -> St:
  (st, +v) = r
  entry.pad(U32.is_eq(es, 4), putc(v, st))

def entry.g(+i: U32, +es: U32, r: St & U32) -> St:
  (st, +v) = r
  entry.r(es, getc(i, putc(v, st)))

def entry.b(+i: U32, +es: U32, r: St & U32) -> St:
  (st, +v) = r
  entry.g(i, es, getc((256 + i : U32), putc(v, st)))

# one colormap entry: colormap[2][i], [1][i], [0][i], and a 0 if 4 bytes
def entry(+i: U32, +es: U32, st: St) -> St:
  entry.b(i, es, getc((512 + i : U32), st))

# for (i = 0; i < num_colors; i++) an entry; i at the end
@unsafe def entries(n: Nat, +i: U32, +num: U32, +es: U32, st: St) -> St & U32:
  match n:
    case 0n:
      (st, i)
    case 1n+p:
      entries.at(p, i, num, es, U32.is_lt(U32.xor(i, 2147483648), U32.xor(num, 2147483648)), st)

@unsafe def entries.at(p: Nat, +i: U32, +num: U32, +es: U32, more: Bool, st: St) -> St & U32:
  match more:
    case True{}:
      entries(p, (i + 1 : U32), num, es, entry(i, es, st))
    case False{}:
      (st, i)

# the grayscale case's loop is the same as the RGB case's
def entries.gray(+n: Nat, +num: U32, +es: U32, st: St) -> St & U32:
  entries(n, 0, num, es, st)

def zeros(+es: U32, st: St) -> St:
  entry.pad(U32.is_eq(es, 4), putc(0, putc(0, putc(0, st))))

# for (; i < map_colors; i++) three zeros, and a fourth if 4 bytes
@unsafe def pad(n: Nat, +i: U32, +mc: U32, +es: U32, st: St) -> St:
  match n:
    case 0n:
      st
    case 1n+p:
      pad.at(p, i, mc, es, U32.is_lt(U32.xor(i, 2147483648), U32.xor(mc, 2147483648)), st)

@unsafe def pad.at(p: Nat, +i: U32, +mc: U32, +es: U32, more: Bool, st: St) -> St:
  match more:
    case True{}:
      pad(p, (i + 1 : U32), mc, es, zeros(es, st))
    case False{}:
      st

def pad.from(+mc: U32, +es: U32, r: St & U32) -> St:
  (st, +i) = r
  pad(U32.to_nat(mc), i, mc, es, st)

# a linear "map" when there is no colormap: entry i is i, i, i (and 0)
@unsafe def linear(n: Nat, +i: U32, +es: U32, st: St) -> St & U32:
  match n:
    case 0n:
      (st, i)
    case 1n+p:
      linear(p, (i + 1 : U32), es, entry.pad(U32.is_eq(es, 4), putc(i, putc(i, putc(i, st)))))

def colors(rgb: Bool, +num: U32, +es: U32, st: St) -> St & U32:
  match rgb:
    case True{}:
      entries(U32.to_nat(num), 0, num, es, st)
    case False{}:
      entries.gray(U32.to_nat(num), num, es, st)

def colormap.at(has: Bool, +cc: U32, +num: U32, +es: U32, st: St) -> St & U32:
  match has:
    case True{}:
      colors(U32.is_eq(cc, 3), num, es, st)
    case False{}:
      linear(256n, 0, es, st)

def write_colormap(+d: Dec, +mc: U32, +es: U32, +cmap: U32, st: St) -> St:
  Dec{_, _, +num, +cc} = d
  pad.from(mc, es, colormap.at(U32.is_ne(cmap, 0), cc, num, es, st))

# Runs
# ----

def dec1() -> Dec:
  Dec{None{}, 30, 256, 2}

def dec2() -> Dec:
  Dec{None{}, 30, 256, 3}

# cjpeg_wrbmp_main on decompress structs d1, d2; they hand back the dec
# structs (finish_output_bmp updates their progress monitor, if any)
def main.d2(d1: Dec, +d2: Dec, st: St) -> St:
  write_colormap(d2, 768, 4, 1, st)

def main.d1(+d1: Dec, d2: Dec, st: St) -> St:
  main.d2(d1, finish(d2), write_colormap(d1, 768, 4, 1, st))

def wrbmp_main(d1: Dec, d2: Dec, st: St) -> St:
  main.d1(finish(d1), d2, st)

@unsafe def init.at(+n: Nat, +i: U32, +k: U32, cmap: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (tmp, +v) = r
  init.cmap(n, (i + 1 : U32), k, Array.set(U32, cmap, i, U32.and((v + k : U32), 255)), tmp)

# cjpeg_wrbmp_initInput, run k: colormap[c][i] = tmp[c][i] + k (mod 256)
@unsafe def init.cmap(n: Nat, +i: U32, +k: U32, cmap: Array<U32>, tmp: Array<U32>) -> Array<U32> & Array<U32>:
  match n:
    case 0n:
      (tmp, cmap)
    case 1n+p:
      init.at(p, i, k, cmap, Array.get(U32, tmp, i))

# h = h * 31 + value over n values from slot i
@unsafe def hash(n: Nat, +i: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (a, h)
    case 1n+p:
      hash.at(p, i, h, Array.get(U32, a, i))

@unsafe def hash.at(p: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  hash(p, (i + 1 : U32), (h * 31 + x : U32), a)

@unsafe def runs.at(n: Nat, +k: U32, +h: U32, tmp: Array<U32>, st: St) -> U32:
  St{cmap, out, _, +sum} = st
  runs(n, (k + 1 : U32), (h * 31 + sum : U32), tmp, cmap, out)

@unsafe def runs.init(n: Nat, +k: U32, +h: U32, out: Array<U32>, r: Array<U32> & Array<U32>) -> U32:
  (tmp, cmap) = r
  runs.at(n, k, h, tmp, wrbmp_main(dec1(), dec2(), St{cmap, out, 0, 0}))

def fin(r: Array<U32> & U32) -> U32:
  (_, +h) = r
  h

# run k: cjpeg_wrbmp_init(k) (colormap, stream, checksum) and cjpeg_wrbmp_main
@unsafe def runs(n: Nat, +k: U32, +h: U32, tmp: Array<U32>, cmap: Array<U32>, out: Array<U32>) -> U32:
  match n:
    case 0n:
      fin(hash(6144n, 0, h, out))
    case 1n+p:
      runs.init(p, k, h, out, init.cmap(768n, 0, k, cmap, tmp))

def run(+n: Nat) -> String:
  tmp = load(colormap.hex(), 0, Array.new(U32, 10n, 0))
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, tmp, Array.new(U32, 10n, 0), Array.new(U32, 13n, 0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(800000n, List.length(&1, String, args))))
