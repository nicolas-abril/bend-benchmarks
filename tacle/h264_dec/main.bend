# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's h264_dec (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/h264_dec/h264_dec.c and h264_decinput.c), the chroma part
# of decode_one_macroblock of the H.264 reference decoder (ldecode, via
# MediaBench II); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports is Copyright 2001,
# International Telecommunications Union, Geneva, with the ITU's warranty
# disclaimer (LICENSES/tacle-h264_dec-ITU).
#
# h264_dec: the inter prediction of one macroblock's two 8x8 chroma blocks,
# RUNS times: for each of the 2 chroma planes, 4 times (b4), for each of 4x4
# pixels, read the motion vector at the pixel's block, clip the four
# reference positions around it into the 45x45 reference plane, interpolate
# them bilinearly (weights from the vector's fraction, eighth-pel) into
# img_mpr (signed char), then copy img_m7 into the decoded picture. Run k
# decodes the macroblock at chroma position (8 * (m % 44), 8 * ((m / 44) %
# 36)), m = k + 1440 (run 0 is TACLeBench's (256, 256)). The C's arrays are
# Array<U32>s (row-major, a value a slot, signed values in two's complement).
# Prints the run count and a hash, h = h * 31 + value, over img_mpr[0..3][0..3]
# after every run and the decoded picture after the last. RUNS is 2,400,000
# times the number of command-line words (1 with no arguments).

import Base

# C int helpers (two's complement in a U32)
# -----------------------------------------

def I32.flip(+a: U32) -> U32:
  U32.xor(a, 2147483648)

def I32.is_neg(+a: U32) -> Bool:
  U32.is_ne(U32.and(a, 2147483648), 0)

# a < b as C ints
def I32.is_lt(+a: U32, +b: U32) -> Bool:
  U32.is_lt(I32.flip(a), I32.flip(b))

def I32.is_gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(I32.flip(a), I32.flip(b))

def I32.abs(+a: U32) -> U32:
  Bool.pick(U32, I32.is_neg(a), (0 - a : U32), a)

# a >> n as C ints (arithmetic)
def I32.asr(+a: U32, +n: Nat) -> U32:
  Bool.pick(U32, I32.is_neg(a), U32.not(U32.shrn(U32.not(a), n)), U32.shrn(a, n))

# a / b as C ints (truncates toward zero)
def I32.div(+a: U32, +b: U32) -> U32:
  +q = (I32.abs(a) / I32.abs(b) : U32)
  Bool.pick(U32, Bool.xor(I32.is_neg(a), I32.is_neg(b)), (0 - q : U32), q)

# a % b as C ints (the sign of a)
def I32.mod(+a: U32, +b: U32) -> U32:
  +r = (I32.abs(a) % I32.abs(b) : U32)
  Bool.pick(U32, I32.is_neg(a), (0 - r : U32), r)

# (signed char) a, as an int
def I8.of(+a: U32) -> U32:
  (((a .&. 255) .^. 128) - 128 : U32)

# Array reads (a read hands the array back beside the value)
# ----------------------------------------------------------

type P2 is Type:
  P2{a: Array<U32>, x: U32, y: U32}

def get2.y(+x: U32, r: Array<U32> & U32) -> P2:
  (a, +y) = r
  P2{a, x, y}

def get2.x(+j: U32, r: Array<U32> & U32) -> P2:
  (a, +x) = r
  get2.y(x, a[j])

# a[i], a[j]
def get2(a: Array<U32>, +i: U32, +j: U32) -> P2:
  get2.x(j, a[i])

type P4 is Type:
  P4{a: Array<U32>, x: U32, y: U32, z: U32, w: U32}

def get4.w(+x: U32, +y: U32, +z: U32, r: Array<U32> & U32) -> P4:
  (a, +w) = r
  P4{a, x, y, z, w}

def get4.z(+l: U32, +x: U32, +y: U32, r: Array<U32> & U32) -> P4:
  (a, +z) = r
  get4.w(x, y, z, a[l])

def get4.y(+k: U32, +l: U32, +x: U32, r: Array<U32> & U32) -> P4:
  (a, +y) = r
  get4.z(l, x, y, a[k])

def get4.x(+j: U32, +k: U32, +l: U32, r: Array<U32> & U32) -> P4:
  (a, +x) = r
  get4.y(k, l, x, a[j])

# a[i], a[j], a[k], a[l]
def get4(a: Array<U32>, +i: U32, +j: U32, +k: U32, +l: U32) -> P4:
  get4.x(j, k, l, a[i])

# The decoder's data
# ------------------

# struct h264_dec_img_par: the fields the decode reads (mpr,
# direct_spatial_mv_pred_flag, type, chroma_log2_weight_denom and
# wp_round_chroma are read only on branches TACLeBench never takes)
type Img is Data:
  Img{width_cr: U32, pix_c_y: U32, pix_c_x: U32, apply_weights: U32,
      num_blk8x8_uv: U32, mb_cr_size_x: U32, mb_cr_size_y: U32}

# the decode's scale factors, from img: f1_x = 64 / mb_cr_size_x,
# f2_x = f1_x - 1, f1_y, f2_y likewise, f3 = f1_x * f1_y, f4 = f3 >> 1
type F is Data:
  F{f1_x: U32, f2_x: U32, f1_y: U32, f2_y: U32, f3: U32, f4: U32}

# the arrays: mv = h264_dec_mv_array[65][65][2], uv = h264_dec_list_imgUV
# [2][45][45], m7 = h264_dec_img_m7[16][16], mpr = h264_dec_img_mpr[7][7],
# pic = h264_dec_dec_picture_imgUV[2][64][54]
type S is Type:
  S{mv: Array<U32>, uv: Array<U32>, m7: Array<U32>, mpr: Array<U32>, pic: Array<U32>}

# h264_dec_list_imgUV[ 2 ][ 45 ][ 45 ] (h264_decinput.c), row-major, two hex digits a value
def list_imgUV() -> String:
  ("7b7b7b7b7b7b7b7b7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7d7e7e7e7e7e7e7e7d7b7a7a7a7a"
   ++ "7a7a7a7a7a7a7b7b7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7b7a7a797978787877777777777777787979"
   ++ "7979797979797878787a7a7c7c7c7b7a7a7a7a7a7a7a7979797979797979797979797979797979797979797979"
   ++ "7979797979797979797a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a79797979"
   ++ "7979797979797979797979797979797979797979797979797979797979797979797979797a7a7a7a7a7a7a7a79"
   ++ "7979797979797979797979797979797a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7b7b7b7b7b7b7b7c7d7d7d7d7d7d"
   ++ "7d7d7d7d7d7e7e7f7f7f808080807f8287898b8c8c8c8c8c8c8d8e8f8f8f8f8f8f8f8e8e8e8d8d8c8c8b8a8989"
   ++ "888887878786858586868787878787878787878787868686868686868686868686868686867b7b7b7b7b7b7b7b"
   ++ "7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7b7a7a7a7a7a7a7a7a7a7a7b7b"
   ++ "7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7b7a7a7979787878777777777777777879797979797979797878"
   ++ "787a7a7c7c7c7b7a7a7a7a7a7a7a79797979797979797979797979797979797979797979797979797979797979"
   ++ "797a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a797979797979797979797979"
   ++ "797979797979797979797979797979797979797979797979797979797a7a7a7a7a7a7a7a797979797979797979"
   ++ "797979797979797a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7b7b7b7b7b7b7b7c7d7d7d7d7d7d7d7d7d7d7d7e7e7f"
   ++ "7f7f808080807f8287898b8c8c8c8c8c8c8d8e8f8f8f8f8f8f8f8e8e8e8d8d8c8c8b8a89898888878787868585"
   ++ "86868787878787878787878787868686868686868686868686868686867b7b7b7b7b7b7b7b7c7c7c7c7c7c7c7c"
   ++ "7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7b7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7b7b7c7c7c7c7c7c7c7c"
   ++ "7c7c7c7c7c7c7c7c7c7c7c7b7a7a7979787878777777777777777879797979797979797878787a7a7c7c7c7b7a"
   ++ "7a7a7a7a7a7a79797979797979797979797979797979797979797979797979797979797a7a7a7a7a7a7a7a7a7a"
   ++ "7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7979797979797979797979797979797979797979797979"
   ++ "79797979797979797979797979797979797a7a7a7a7a7a7a7a797979797979797979797979797979797a7a7a7a"
   ++ "7a7a7a7a7a7a7a7a7a7a7a7a7b7b7b7b7b7b7b7c7d7d7d7d7d7d7d7d7d7d7d7e7e7f7f7f808080807f8287898b"
   ++ "8c8c8c8c8c8c8d8e8f8f8f8f8f8f8f8e8e8e8d8d8c8c8b8a898988888787878685858686878787878787878787"
   ++ "8787868686868686868686868686868686867c7c7c7c7c7c7c7c7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7c7c7c"
   ++ "7c7c7c7c7b7b7a7a7a7a7a7a7a7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7c7c7c7c7c7c7c7c"
   ++ "7b7a7a79797878787776767676767677787878787878787878777779797b7b7b7a7a7a7a7a7a7a7a7979797979"
   ++ "7979797979797979797979797979797979797979797979797979797a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7b7b"
   ++ "7b7b7b7b7b7b7b7b7b7b7b7b7b7b7a797979797979797979797979797979797979797979797979797979797979"
   ++ "7979797979797979797a7a7a7a7a7a7a7a797979797979797979797979797979797a7a7a7a7a7a7a7a7a7a7a7a"
   ++ "7a7a7a7a7b7b7b7b7b7b7b7c7d7d7d7d7d7d7d7d7d7d7d7e7e7f7f7f80808080808286888a8b8b8b8b8b8b8c8e"
   ++ "8f8f8f8e8e8e8e8e8e8e8d8d8c8c8b8a8989888887878786858586868787878787878787878787868686868686"
   ++ "868686868686868686867c7c7c7c7c7c7c7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7c7c7c7c7c7c7c7c7a7a7a"
   ++ "7a7a7a7a7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7b7c7c7c7c7c7c7c7c7b7a7a7979787877"
   ++ "7676767676767676777878787878787877777779797b7b7b7a7a7a7a7a7a7a7a79797979797979797979797979"
   ++ "797979797979797979797979797979797979797a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7b7b7b7b7b7b7b7b7b7b7b"
   ++ "7b7b7b7b7b7b7a7979797979797979797979797979797979797979797979797979797979797979797979797979"
   ++ "797a7a7a7a7a7a7a7a7979797d7c7b797979797979797979797979797979797a7a7a7a7a7a7a7a7a7a7a7a7a7a"
   ++ "7a7a7b7b7b7b7b7b7b7c7d7d7d7d7d7d7d7d7d7d7d7e7e7f7f7f80808081808386888a8b8b8b8b8b8b8c8e8f8f"
   ++ "8e8d8c8c8d8e8e8e8d8d8c8c8b8a89898888878787868585868687878787878787878787878686868686868686"
   ++ "86868686868686867d7d7d7d7d7d7d7d7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7d7c7c7c7c7c7c7c7b7b7b7b7b"
   ++ "7b7b7b7c7c7c7c7c7c7c7c7c7c7c7b7b7a7a7a7a7a7a7a7a7a7a7b7c7c7c7c7c7c7c7c7b7a7a79797878777675"
   ++ "757575757576777777777777777776767678787a7a7a7a7a7a7a7a7a7a7a797979797979797979797979797979"
   ++ "79797979797979797979797979797979797a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7b7c7c7c7c7c7c7c7c7c7c7c7c"
   ++ "7c7c7c7b7a7979797979797979797979797979797979797979797979797979797979797979797979797979797a"
   ++ "7a7a7a7a7a7a7a797979797979797979797979797979797a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7b7b7b7b7b7b"
   ++ "7b7c7d7d7d7d7d7d7d7d7d7d7d7e7e7f7f7f8080808181838587898a8a8a8a8a8a8b8e8f8f8e8c8b8b8c8d8e8e"
   ++ "8d8d8c8c8b8a898988888787878685858686878787878787878787878786868686868686868686868686868686"
   ++ "7d7d7d7d7d7d7d7d7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7d7c7c7c7c7c7c7c7b7b7b7b7b7b7b7b7c7c7c7c7c"
   ++ "7c7c7c7c7c7c7b7b7a7a7a7a7a7a7a7a7a7a7b7c7c7c7c7c7c7c7c7b7a7a797978787776757575757575767777"
   ++ "77777777777776767678787a7a7a7a7a7a7a7a7a7a7a7979797979797979797979797979797979797979797979"
   ++ "7979797979797979797a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7b7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7b7a797979"
   ++ "7979797979797979797979797979797979797979797979797979797979797979797979797a7a7a7a7a7a7a7a79"
   ++ "7979797979797979797979797979797a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7b7b7b7b7b7b7b7c7d7d7d7d7d7d"
   ++ "7d7d7d7d7d7e7e7f7f7f8080808181838587898a8a8a8a8a8a8b8e8f8f8e8c8b8b8c8d8e8e8d8d8c8c8b8a8989"
   ++ "888887878786858586868787878787878787878787868686868686868686868686868686867d7d7d7d7d7d7d7d"
   ++ "7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7d7c7c7c7c7b7b7b7b7b7b7b7b7b7b7b7c7b7b7b7b7b7b7b7c7c7c7b7b"
   ++ "7b7b7b7b7b7b7b7b7b7b7b7c7c7c7c7c7c7c7c7a79797878777776757474757575757677777777777777777777"
   ++ "7778787a7a7a7a7a7a7a7a7a7a7a79797979797979797a7a7a7a7a7a7a7a797979797979797979797979797979"
   ++ "797a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7b7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7b7a7a797979797979797979"
   ++ "797979797979797979797979797979797979797979797979797979797a7a7a7a7a7a7a7a797979797979797979"
   ++ "797979797979797a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7a7b7b7b7b7b7b7b7c7d7d7d7d7d7d7d7d7d7d7e7e7e7f"
   ++ "7f7f8080808181838486898a8a8a8a8a8a8b8e8e8e8d8c8b8b8c8d8d8d8d8d8c8c8b8a89898888878787868585"
   ++ "86868787878787878787878787868585868686868686868686868686867d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d"
   ++ "7d7d7d7d7d7d7d7d7d7d7d7b7b79797a7b7b7b7b7b7b7b7b7b7a7a7a7a7a7a7a7b7b7b7b7b7c7c7c7c7c7c7c7c"
   ++ "7c7c7c7c7c7c7c7c7c7c7b79777776767575747473737474757576777778787878787878787878797979797a7a"
   ++ "7a7a7a7a7a7a797979797a7a7a7b7b7b7b7b7b7b7b7b7a79797979797979797979797979797979797979797979"
   ++ "797979797a7a7b7b7c7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7c7b7b7a7a797878797979797979797979797979"
   ++ "797979797a7a7a7a7a7a7a7a79797979797979797a7a7a7a7a7a7a7a7a7a7a7a79797979797979797979797979"
   ++ "797979797979797a7a7a7a7a7a7a7b7c7c7c7c7c7c7c7c7d7d7d7d7d7d7d7d7e7e7f7f7f808080808080818182"
   ++ "83858889898a8a8b8b8c8d8d8d8c8c8b8b8b8c8c8c8c8c8c8c8b8a898988888787878686868687878787878787"
   ++ "8787878786858484858586868686868686868686867d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d"
   ++ "7d7d7d7b7a7878797a7b7b7b7b7b7b7b7a797979797979797a7a7a7b7b7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c"
   ++ "7c7c7b78767675757474737372727374757576777778787878787878787878797979797a7a7a7a7a7a7a7a7979"
   ++ "79797a7a7a7b7c7c7c7c7b7b7b7b7a79797979797979797979797979797979797979797979797979797a7a7b7b"
   ++ "7c7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7c7b7b7a7a797878797979797979797979797979797979797a7a7a7a"
   ++ "7a7a7a7a79797979797979797a7a7a7a7a7a7a7a7a7a7a7a79797979797979797979797979797979797979797a"
   ++ "7a7a7a7a7a7a7b7c7c7c7c7c7c7c7c7d7d7d7d7d7d7d7d7e7e7f7f7f80808080808081818282848788898a8a8b"
   ++ "8b8b8c8c8c8b8b8a8a8a8b8b8b8b8b8b8b8b8a8988888787868686868686878787878686868686868685848383"
   ++ "848485858586868686868686867d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7b7a787879"
   ++ "7a7b7b7a7a7a7a7a79797979797979797a7a7a7b7b7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7b7876757574"
   ++ "7473737272727374757576777878787879797978787878797979797a7a7a7a7a7a7a7a797979797a7a7a7b7c7c"
   ++ "7c7c7b7b7b7b7a79797979797979797979797979797979797979797979797979797a7a7b7b7c7d7d7d7d7d7d7d"
   ++ "7d7d7d7d7d7d7d7d7d7c7b7b7a7a797878797979797979797979797979797979797a7a7a7a7a7a7a7a79797979"
   ++ "797979797a7a7a7a7a7a7a7a7a7a7a7a79797979797979797979797979797979797979797a7a7a7a7a7a7a7b7c"
   ++ "7c7c7c7c7c7c7c7d7d7d7d7d7d7d7d7e7e7f7f7f8080808080808181828284878888898a8b8b8b8c8c8c8b8b8a"
   ++ "8a8a8b8b8b8b8b8b8b8a8988878786868585858586868686868685858585858585858483838484858484858585"
   ++ "85858585857d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d7c7c7b797878797a7a7a7a7a7a7a7a"
   ++ "79797979797979797a7a7a7b7b7c7c7c7c7c7c7c7c7c7c7c7c7c7c7c7b7b7b7a76747473737272727272737475"
   ++ "7575767879797979797979797878787979797a7a7979797a7a7a7a797979797a7a7a7b7c7c7c7c7b7b7b7b7a79"
   ++ "79797979797979797979797979797a7a7a7a7a7a7a7a7a7a7a7b7b7c7c7c7d7d7d7d7d7d7d7d7d7d7d7d7d7d7d")

# The decode (h264_dec_decode_one_macroblock)
# -------------------------------------------
# Its locals that are constants select one path, which is the one ported
# (cc -O2 folds them the same way): joff = ioff = 0, pred_dir = -1 (so the
# pred_dir != 2 branch), intra_prediction = curr_mb_field = smb =
# residue_transform_flag = 0, active_sps_chroma_format_idc = 1 (j1 += 0),
# max_y_cr = 287.

# ((0 < m) ? m : 0) % 45, m = (q > hi) ? hi : q
def clip45(+q: U32, +hi: U32) -> U32:
  +m = Bool.pick(U32, I32.is_gt(q, hi), hi, q)
  I32.mod(Bool.pick(U32, I32.is_lt(0, m), m, 0), 45)

# the interpolation of the four reference pixels a, b, c, d
def interp(+f: F, +if0: U32, +if1: U32, +jf0: U32, +jf1: U32, +a: U32, +b: U32, +c: U32, +d: U32) -> U32:
  F{_, _, _, _, +f3, +f4} = f
  I32.div((if0 * jf0 * a + if1 * jf0 * b + if0 * jf1 * c + if1 * jf1 * d + f4 : U32), f3)

# if ( img->apply_weights ) { } else img_mpr[ ii ][ jj ] = interpolation
def px.put(w: Bool, +f: F, +at: U32, +if0: U32, +if1: U32, +jf0: U32, +jf1: U32,
           +a: U32, +b: U32, +c: U32, +d: U32, mpr: Array<U32>) -> Array<U32>:
  match w:
    case True{}:
      mpr
    case False{}:
      Array.set(U32, mpr, at, I8.of(interp(f, if0, if1, jf0, jf1, a, b, c, d)))

def px.uv(+img: Img, +f: F, +at: U32, +if0: U32, +if1: U32, +jf0: U32, +jf1: U32,
          mv: Array<U32>, m7: Array<U32>, mpr: Array<U32>, pic: Array<U32>, q: P4) -> S:
  Img{_, _, _, +apply_weights, _, _, _} = img
  P4{uv, +a, +b, +c, +d} = q
  S{mv, uv, m7, px.put(U32.is_ne(apply_weights, 0), f, at, if0, if1, jf0, jf1, a, b, c, d, mpr), pic}

# the pixel (ii, jj) once its motion vector (mv0, mv1) is read
def px.mv(+img: Img, +f: F, +uv: U32, +j4: U32, +jj: U32, +i4: U32, +ii: U32,
          im: Array<U32>, m7: Array<U32>, mpr: Array<U32>, pic: Array<U32>, p: P2) -> S:
  Img{+width_cr, _, _, _, _, _, _} = img
  F{+f1_x, +f2_x, +f1_y, +f2_y, _, _} = f
  P2{mv, +mv0, +mv1} = p
  +i1 = ((i4 + ii) * f1_x + mv0 : U32)
  +j1 = ((j4 + jj) * f1_y + mv1 : U32)
  +ii0 = clip45(I32.div(i1, f1_x), (width_cr - 1 : U32))
  +jj0 = clip45(I32.div(j1, f1_y), 287)
  +ii1 = clip45(I32.div((i1 + f2_x : U32), f1_x), (width_cr - 1 : U32))
  +jj1 = clip45(I32.div((j1 + f2_y : U32), f1_y), 287)
  +if1 = (i1 .&. f2_x : U32)
  +jf1 = (j1 .&. f2_y : U32)
  +if0 = (f1_x - if1 : U32)
  +jf0 = (f1_y - jf1 : U32)
  +p0 = (uv * 2025 + jj0 * 45 : U32)
  +p1 = (uv * 2025 + jj1 * 45 : U32)
  px.uv(img, f, (ii * 7 + jj : U32), if0, if1, jf0, jf1, mv, m7, mpr, pic,
        get4(im, (p0 + ii0 : U32), (p0 + ii1 : U32), (p1 + ii0 : U32), (p1 + ii1 : U32)))

# one pixel: ifx, then the motion vector h264_dec_mv_array[ jf ][ ifx ]
def px(+img: Img, +f: F, +uv: U32, +j4: U32, +jj: U32, +jf: U32, +i4: U32, +ii: U32, s: S) -> S:
  Img{_, _, _, _, _, +mb_cr_size_x, _} = img
  S{mv, im, m7, mpr, pic} = s
  +ifx = I32.mod(I32.div((i4 + ii : U32), I32.div(mb_cr_size_x, 4)), 64)
  +at = ((jf * 65 + ifx) * 2 : U32)
  px.mv(img, f, uv, j4, jj, i4, ii, im, m7, mpr, pic, get2(mv, at, (at + 1 : U32)))

# for ( ii = 0; ii < 4; ii++ )
def pxs(c: Nat, +img: Img, +f: F, +uv: U32, +j4: U32, +jj: U32, +jf: U32, +i4: U32, +ii: U32, s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+r:
      pxs(r, img, f, uv, j4, jj, jf, i4, (ii + 1 : U32), px(img, f, uv, j4, jj, jf, i4, ii, s))

# for ( jj = 0; jj < 4; jj++ ): jf, then the row's pixels
def lines(c: Nat, +img: Img, +f: F, +uv: U32, +j4: U32, +i4: U32, +jj: U32, s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+r:
      Img{_, _, _, _, _, _, +mb_cr_size_y} = img
      +jf = I32.mod(I32.div((j4 + jj : U32), I32.div(mb_cr_size_y, 4)), 64)
      lines(r, img, f, uv, j4, i4, (jj + 1 : U32), pxs(4n, img, f, uv, j4, jj, jf, i4, 0, s))

# h264_dec_dec_picture_imgUV[ uv ][ ( j4 + jj ) % 64 ][ ( i4 + ii ) % 54 ] = h264_dec_img_m7[ ii ][ jj ]
def cp.put(+uv: U32, +j4: U32, +i4: U32, +ii: U32, +jj: U32, mv: Array<U32>, im: Array<U32>,
           mpr: Array<U32>, pic: Array<U32>, r: Array<U32> & U32) -> S:
  (m7, +v) = r
  +at = ((uv * 64 + I32.mod((j4 + jj : U32), 64)) * 54 + I32.mod((i4 + ii : U32), 54) : U32)
  S{mv, im, m7, mpr, Array.set(U32, pic, at, I8.of(v))}

def cp.one(+uv: U32, +j4: U32, +i4: U32, +ii: U32, +jj: U32, s: S) -> S:
  S{mv, im, m7, mpr, pic} = s
  cp.put(uv, j4, i4, ii, jj, mv, im, mpr, pic, m7[(ii * 16 + jj : U32)])

# for ( jj = 0; jj < 4; jj++ )
def cp.row(c: Nat, +uv: U32, +j4: U32, +i4: U32, +ii: U32, +jj: U32, s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+r:
      cp.row(r, uv, j4, i4, ii, (jj + 1 : U32), cp.one(uv, j4, i4, ii, jj, s))

# if ( !smb ): for ( ii = 0; ii < 4; ii++ )
def cp(c: Nat, +uv: U32, +j4: U32, +i4: U32, +ii: U32, s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+r:
      cp(r, uv, j4, i4, (ii + 1 : U32), cp.row(4n, uv, j4, i4, ii, 0, s))

# for ( b4 = 0; b4 < 4; b4++ ): j4 = img->pix_c_y + joff, i4 = img->pix_c_x + ioff
def b4s(c: Nat, +img: Img, +f: F, +uv: U32, s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+r:
      Img{_, +pix_c_y, +pix_c_x, _, _, _, _} = img
      b4s(r, img, f, uv, cp(4n, uv, pix_c_y, pix_c_x, 0, lines(4n, img, f, uv, pix_c_y, pix_c_x, 0, s)))

# for ( b8 = 0; b8 < ( img->num_blk8x8_uv / 2 ); b8++ )
def b8s(c: Nat, +img: Img, +f: F, +uv: U32, s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+r:
      b8s(r, img, f, uv, b4s(4n, img, f, uv, s))

# for ( uv = 0; uv < 2; uv++ )
def uvs(c: Nat, +img: Img, +f: F, +uv: U32, s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+r:
      Img{_, _, _, _, +num_blk8x8_uv, _, _} = img
      uvs(r, img, f, (uv + 1 : U32), b8s(U32.to_nat(I32.div(num_blk8x8_uv, 2)), img, f, uv, s))

def scale(+f1_x: U32, +f1_y: U32) -> F:
  +f3 = (f1_x * f1_y : U32)
  F{f1_x, (f1_x - 1 : U32), f1_y, (f1_y - 1 : U32), f3, I32.asr(f3, 1n)}

def decode(+img: Img, s: S) -> S:
  Img{_, _, _, _, _, +mb_cr_size_x, +mb_cr_size_y} = img
  uvs(2n, img, scale(I32.div(64, mb_cr_size_x), I32.div(64, mb_cr_size_y)), 0, s)

# Runs and the hash
# -----------------

# h = h * 31 + value over c values from at
@unsafe def hash(c: Nat, +at: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, h)
    case 1n+r:
      hash.at(r, at, h, a[at])

@unsafe def hash.at(c: Nat, +at: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  hash(c, (at + 1 : U32), (h * 31 + x : U32), a)

# over img_mpr[ i ][ 0..3 ] for c rows from i
@unsafe def hash.mpr(c: Nat, +i: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, h)
    case 1n+r:
      hash.mpr.at(r, i, hash(4n, (i * 7 : U32), h, a))

@unsafe def hash.mpr.at(c: Nat, +i: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +h) = r
  hash.mpr(c, (i + 1 : U32), h, a)

def last(r: Array<U32> & U32) -> U32:
  (a, +h) = r
  h

# run k: the macroblock at chroma position (8 * (m % 44), 8 * ((m / 44) % 36)), m = k + 1440
@unsafe def runs(n: Nat, +k: U32, +h: U32, s: S) -> U32:
  match n:
    case 0n:
      runs.end(h, s)
    case 1n+p:
      +m = (k + 1440 : U32)
      runs.hash(p, k, h, decode(Img{352, (m / 44 % 36 * 8 : U32), (m % 44 * 8 : U32), 0, 2, 8, 8}, s))

@unsafe def runs.hash(n: Nat, +k: U32, +h: U32, s: S) -> U32:
  S{mv, uv, m7, mpr, pic} = s
  runs.next(n, k, mv, uv, m7, pic, hash.mpr(4n, 0, h, mpr))

@unsafe def runs.next(n: Nat, +k: U32, mv: Array<U32>, uv: Array<U32>, m7: Array<U32>, pic: Array<U32>, r: Array<U32> & U32) -> U32:
  (mpr, +h) = r
  runs(n, (k + 1 : U32), h, S{mv, uv, m7, mpr, pic})

@unsafe def runs.end(+h: U32, s: S) -> U32:
  S{mv, uv, m7, mpr, pic} = s
  last(hash(6912n, 0, h, pic))

# The input
# ---------

def nib(+c: U32) -> U32:
  Bool.pick(U32, U32.is_lt(c, 58), (c - 48 : U32), (c - 87 : U32))

# two hex digits a value, into a from slot i
def load(s: String, +i: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SCon{hi, SCon{lo, t}}:
      load(t, (i + 1 : U32), Array.set(U32, a, i, (nib(Char.to_u32(hi)) * 16 + nib(Char.to_u32(lo)) : U32)))
    case s:
      a

# h264_dec_mv_array and h264_dec_img_m7 are all zeros in h264_decinput.c;
# h264_dec_init XORs every input byte with a volatile 0, which changes nothing
def input() -> S:
  S{Array.new(U32, 14n, 0), load(list_imgUV(), 0, Array.new(U32, 12n, 0)), Array.new(U32, 8n, 0),
    Array.new(U32, 6n, 0), Array.new(U32, 13n, 0)}

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, input()))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(2400000n, List.length(&1, String, args))))
