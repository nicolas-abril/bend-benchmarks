# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's rijndael_enc (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/rijndael_enc: rijndael_enc.c, aes.c, aes.h, aestab.h,
# rijndael_enc_libc.c, input_small.c), Dr Brian Gladman's AES (Rijndael) from
# MiBench; deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports is Copyright (c) 2001
# Dr Brian Gladman <brg@gladman.uk.net>, Worcester, UK, under his terms (in
# its headers, kept in tacle/reference/rijndael_enc/):
# "Redistribution and use in source and binary forms, with or without
# modification, are permitted provided that the following conditions are met:
# 1. Redistributions of source code must retain the above copyright notice,
# this list of conditions and the following disclaimer. 2. Redistributions in
# binary form must reproduce the above copyright notice, this list of
# conditions and the following disclaimer in the documentation and/or other
# materials provided with the distribution. This software is provided 'as is'
# with no guarantees of correctness or fitness for purpose."
#
# rijndael_enc: AES-256 encryption in CBC mode of TACLeBench's 31,369-byte
# text, RUNS times: rijndael_enc_init (the pseudo-file, the key from its 64
# hexadecimal digits), then rijndael_enc_main: the key schedule (60 words, by
# the fl_tab S-box tables and rcon_tab), an IV from the PRNG, and the file
# encrypted block by block (1,961 blocks of 14 rounds of ft_tab lookups, the
# last round fl_tab), the checksum adding up every cipher block's last byte.
# Run k xors the input with k first (TACLeBench's init xors it with a
# volatile 0; the input changes cumulatively from run to run), and the PRNG
# carries on from run to run, as its state is static in the C. The C's
# types are a 32-bit machine's (word, unsigned long: 32 bits). The input,
# the key and the buffers are bytes, one per U32 slot of an Array<U32>; the
# key schedule is an Array<U32> of words; the tables (ft_tab, fl_tab,
# rcon_tab) are one Array<U32>, each at its offset, built at startup from
# aestab.h's data as its macros do. Prints the run count and a hash
# (h = h * 31 + checksum) of every run's checksum. RUNS is 7,500 times the
# number of command-line words (1 with no arguments).

import Base

type A2 is Type:
  A2{a: Array<U32>, b: Array<U32>}

# an array and four words read from it
type Q is Type:
  Q{arr: Array<U32>, a: U32, b: U32, c: U32, d: U32}

# Array helpers
# -------------

def get4.d(+a: U32, +b: U32, +c: U32, r: Array<U32> & U32) -> Q:
  (arr, +d) = r
  Q{arr, a, b, c, d}

def get4.c(+i: U32, +a: U32, +b: U32, r: Array<U32> & U32) -> Q:
  (arr, +c) = r
  get4.d(a, b, c, arr[(i + 3 : U32)])

def get4.b(+i: U32, +a: U32, r: Array<U32> & U32) -> Q:
  (arr, +b) = r
  get4.c(i, a, b, arr[(i + 2 : U32)])

def get4.a(+i: U32, r: Array<U32> & U32) -> Q:
  (arr, +a) = r
  get4.b(i, a, arr[(i + 1 : U32)])

# arr[i .. i + 3]
def get4(+i: U32, arr: Array<U32>) -> Q:
  get4.a(i, arr[i])

def set4(arr: Array<U32>, +i: U32, +a: U32, +b: U32, +c: U32, +d: U32) -> Array<U32>:
  arr[i] <- a
  arr[(i + 1 : U32)] <- b
  arr[(i + 2 : U32)] <- c
  arr[(i + 3 : U32)] <- d

# word_out: a word's bytes, little-endian, at arr[i .. i + 3]
def put_word(arr: Array<U32>, +i: U32, +x: U32) -> Array<U32>:
  set4(arr, i, (x .&. 255 : U32), ((x >> 8n) .&. 255 : U32), ((x >> 16n) .&. 255 : U32), (x >> 24n : U32))

def ld.at(q: Q) -> Array<U32> & U32:
  Q{arr, +b0, +b1, +b2, +b3} = q
  (arr, (((b0 .|. (b1 << 8n)) .|. (b2 << 16n)) .|. (b3 << 24n) : U32))

# word_in: the little-endian word at bytes arr[i .. i + 3]
def ld(+i: U32, arr: Array<U32>) -> Array<U32> & U32:
  ld.at(get4(i, arr))

def ld4.d(+a: U32, +b: U32, +c: U32, r: Array<U32> & U32) -> Q:
  (arr, +d) = r
  Q{arr, a, b, c, d}

def ld4.c(+i: U32, +a: U32, +b: U32, r: Array<U32> & U32) -> Q:
  (arr, +c) = r
  ld4.d(a, b, c, ld((i + 12 : U32), arr))

def ld4.b(+i: U32, +a: U32, r: Array<U32> & U32) -> Q:
  (arr, +b) = r
  ld4.c(i, a, b, ld((i + 8 : U32), arr))

def ld4.a(+i: U32, r: Array<U32> & U32) -> Q:
  (arr, +a) = r
  ld4.b(i, a, ld((i + 4 : U32), arr))

# the 4 words at bytes arr[i .. i + 15]
def ld4(+i: U32, arr: Array<U32>) -> Q:
  ld4.a(i, ld(i, arr))

def memset(n: Nat, +i: U32, +v: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      memset(p, (i + 1 : U32), v, a[i] <- v)

# n bytes from src[i] to dst[o]
@unsafe def copy.at(n: Nat, +o: U32, +i: U32, dst: Array<U32>, r: Array<U32> & U32) -> A2:
  (src, +v) = r
  copy(n, (o + 1 : U32), (i + 1 : U32), dst[o] <- v, src)

@unsafe def copy(n: Nat, +o: U32, +i: U32, dst: Array<U32>, src: Array<U32>) -> A2:
  match n:
    case 0n:
      A2{dst, src}
    case 1n+p:
      copy.at(p, o, i, dst, src[i])

# bval(x, n): byte n of a word
def bv(+x: U32, +n: Nat) -> U32:
  ((x >> n) .&. 255 : U32)

def rotl(+x: U32, +n: Nat) -> U32:
  ((x << n) .|. (x >> (32n - n : Nat)) : U32)

# tab[0][i0] ^ tab[1][i1] ^ tab[2][i2] ^ tab[3][i3], the [4][256] table at t[base]
def tl4.d(+acc: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (t, +v) = r
  (t, (acc .^. v : U32))

def tl4.c(+base: U32, +i3: U32, +acc: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (t, +v) = r
  tl4.d((acc .^. v : U32), t[(base + 768 + i3 : U32)])

def tl4.b(+base: U32, +i2: U32, +i3: U32, +acc: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (t, +v) = r
  tl4.c(base, i3, (acc .^. v : U32), t[(base + 512 + i2 : U32)])

def tl4.a(+base: U32, +i1: U32, +i2: U32, +i3: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (t, +v) = r
  tl4.b(base, i2, i3, v, t[(base + 256 + i1 : U32)])

def tl4(+base: U32, +i0: U32, +i1: U32, +i2: U32, +i3: U32, t: Array<U32>) -> Array<U32> & U32:
  tl4.a(base, i1, i2, i3, t[(base + i0 : U32)])

# a[i] ^= b[i] for n bytes (the xor loops of encfile and decfile)
@unsafe def xorb.b(p: Nat, +i: U32, +x: U32, a: Array<U32>, r: Array<U32> & U32) -> A2:
  (b, +y) = r
  xorb(p, (i + 1 : U32), a[i] <- (x .^. y : U32), b)

@unsafe def xorb.a(p: Nat, +i: U32, b: Array<U32>, r: Array<U32> & U32) -> A2:
  (a, +x) = r
  xorb.b(p, i, x, a, b[i])

@unsafe def xorb(n: Nat, +i: U32, a: Array<U32>, b: Array<U32>) -> A2:
  match n:
    case 0n:
      A2{a, b}
    case 1n+p:
      xorb.a(p, i, b, a[i])

# Pseudo-file (rijndael_*_libc.c)
# -------------------------------

type Fin is Type:
  Fin{data: Array<U32>, size: U32, pos: U32}

type FB is Type:
  FB{fin: Fin, buf: Array<U32>, n: U32}

def fread.at(+size: U32, +pos: U32, +n: U32, r: A2) -> FB:
  A2{buf, data} = r
  FB{Fin{data, size, (pos + n : U32)}, buf, n}

# fread(buf + o, 1, count, fin)
def fread(fin: Fin, buf: Array<U32>, +o: U32, +count: U32) -> FB:
  Fin{data, +size, +pos} = fin
  +left = (size - pos : U32)
  +n = Bool.pick(U32, U32.is_ge(left, count), count, left)
  fread.at(size, pos, n, copy(U32.to_nat(n), o, pos, buf, data))

# Init (rijndael_*_init)
# ----------------------

# data[i] ^= x ^ run, x being TACLeBench's volatile 0 (the driver's change)
@unsafe def xorin.at(p: Nat, +i: U32, +x: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +v) = r
  xorin(p, (i + 1 : U32), x, a[i] <- ((v .^. x) .&. 255 : U32))

@unsafe def xorin(n: Nat, +i: U32, +x: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      xorin.at(p, i, x, a[i])

def keyhex() -> String:
  "1234567890abcdeffedcba09876543211234567890abcdeffedcba0987654321"

# rijndael_*_toupper
def toupper(+c: U32) -> U32:
  Bool.pick(U32, U32.is_ge(c, 97) && U32.is_le(c, 122), ((c - 97) + 65 : U32), c)

# a hexadecimal digit's value ('0' .. '9', 'A' .. 'F')
def hexval(+ch: U32) -> U32:
  Bool.pick(U32, U32.is_ge(ch, 48) && U32.is_le(ch, 57), (ch - 48 : U32), ((ch - 65) + 10 : U32))

def hexkey.put(odd: Bool, +i: U32, +by: U32, key: Array<U32>) -> Array<U32>:
  match odd:
    case True{}:
      key[(((i + 1) / 2) - 1 : U32)] <- (by .&. 255 : U32)
    case False{}:
      key

type KL is Type:
  KL{key: Array<U32>, len: U32}

# by = (by << 4) + digit; if (i++ & 1) key[i / 2 - 1] = by & 0xff
def hexkey(s: String, +i: U32, +by: U32, key: Array<U32>) -> KL:
  match s:
    case SNil{}:
      KL{key, (i / 2 : U32)}
    case SCon{c, t}:
      +by2 = ((by << 4n) + hexval(toupper(Char.to_u32(c))) : U32)
      hexkey(t, (i + 1 : U32), by2, hexkey.put(U32.is_ne((i .&. 1 : U32), 0), i, by2, key))

# Tables: one Array<U32>, each [4][256] table at its offset
# ---------------------------------------------------------

def FT() -> U32:
  0

def FL() -> U32:
  1024

def RCON() -> U32:
  2048

# aestab.h's f_table: r(p,q,r,s) as 0xpqrs; ft_tab[k] is it rotated left by
# 8k bits (r0 .. r3), fl_tab[k] its byte q shifted left by 8k bits (w0 .. w3)
def f_table() -> List<U32>:
  [2774754246, 2222750968, 2574743534, 2373680118, 234025727, 3177933782,
   2976870366, 1422247313, 1345335392, 50397442, 2842126286, 2099981142,
   436141799, 1658312629, 3870010189, 2591454956, 1170918031, 2642575903,
   1086966153, 2273148410, 368769775, 3948501426, 3376891790, 200339707,
   3970805057, 1742001331, 4255294047, 3937382213, 3214711843, 4154762323,
   2524082916, 1539358875, 3266819957, 486407649, 2928907069, 1780885068,
   1513502316, 1094664062, 49805301, 1338821763, 1546925160, 4104496465,
   887481809, 150073849, 2473685474, 1943591083, 1395732834, 1058346282,
   201589768, 1388824469, 1696801606, 1589887901, 672667696, 2711000631,
   251987210, 3046808111, 151455502, 907153956, 2608889883, 1038279391,
   652995533, 1764173646, 3451040383, 2675275242, 453576978, 2659418909,
   1949051992, 773462580, 756751158, 2993581788, 3998898868, 4221608027,
   4132590244, 1295727478, 1641469623, 3467883389, 2066295122, 1055122397,
   1898917726, 2542044179, 4115878822, 1758581177, 0, 753790401, 1612718144,
   536673507, 3367088505, 3982187446, 3194645204, 1187761037, 3653156455,
   1262041458, 3729410708, 3561770136, 3898103984, 1255133061, 1808847035,
   720367557, 3853167183, 385612781, 3309519750, 3612167578, 1429418854,
   2491778321, 3477423498, 284817897, 100794884, 2172616702, 4031795360,
   1144798328, 3131023141, 3819481163, 4082192802, 4272137053, 3225436288,
   2324664069, 2912064063, 3164445985, 1211644016, 83228145, 3753688163,
   3249976951, 1977277103, 1663115586, 806359072, 452984805, 250868733,
   1842533055, 1288555905, 336333848, 890442534, 804056259, 3781124030,
   2727843637, 3427026056, 957814574, 1472513171, 4071073621, 2189328124,
   1195195770, 2892260552, 3881655738, 723065138, 2507371494, 2690670784,
   2558624025, 3511635870, 2145180835, 1713513028, 2116692564, 2878378043,
   2206763019, 3393603212, 703524551, 3552098411, 1007948840, 2044649127,
   3797835452, 487262998, 1994120109, 1004593371, 1446130276, 1312438900,
   503974420, 3679013266, 168166924, 1814307912, 3831258296, 1573044895,
   1859376061, 4021070915, 2791465668, 2828112185, 2761266481, 937747667,
   2339994098, 854058965, 1137232011, 1496790894, 3077402074, 2358086913,
   1691735473, 3528347292, 3769215305, 3027004632, 4199962284, 133494003,
   636152527, 2942657994, 2390391540, 3920539207, 403179536, 3585784431,
   2289596656, 1864705354, 1915629148, 605822008, 4054230615, 3350508659,
   1371981463, 602466507, 2094914977, 2624877800, 555687742, 3712699286,
   3703422305, 2257292045, 2240449039, 2423288032, 1111375484, 3300242801,
   2858837708, 3628615824, 84083462, 32962295, 302911004, 2741068226,
   1597322602, 4183250862, 3501832553, 2441512471, 1489093017, 656219450,
   3114180135, 954327513, 335083755, 3013122091, 856756514, 3144247762,
   1893325225, 2307821063, 2811532339, 3063651117, 572399164, 2458355477,
   552200649, 1238290055, 4283782570, 2015897680, 2061492133, 2408352771,
   4171342169, 2156497161, 386731290, 3669999461, 837215959, 3326231172,
   3093850320, 3275833730, 2962856233, 1999449434, 286199582, 3417354363,
   4233385128, 3602627437, 974525996]

# rijndael_enc_rcon_tab[29]
def rcon() -> List<U32>:
  [1, 2, 4, 8, 16, 32, 64, 128, 27, 54, 108, 216, 171, 77, 154, 47, 94, 188,
   99, 198, 151, 53, 106, 212, 179, 125, 250, 239, 197]

def mk.f(xs: List<U32>, +i: U32, t: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      t
    case Con{+v, rest}:
      +q = ((v >> 16n) .&. 255 : U32)
      t[(FT() + i : U32)] <- v
      t[(FT() + 256 + i : U32)] <- rotl(v, 8n)
      t[(FT() + 512 + i : U32)] <- rotl(v, 16n)
      t[(FT() + 768 + i : U32)] <- rotl(v, 24n)
      t[(FL() + i : U32)] <- q
      t[(FL() + 256 + i : U32)] <- (q << 8n : U32)
      t[(FL() + 512 + i : U32)] <- (q << 16n : U32)
      t[(FL() + 768 + i : U32)] <- (q << 24n : U32)
      mk.f(rest, (i + 1 : U32), t)

def load_list(xs: List<U32>, +i: U32, a: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      a
    case x <> t:
      load_list(t, (i + 1 : U32), a[i] <- x)

def tables() -> Array<U32>:
  load_list(rcon(), RCON(), mk.f(f_table(), 0, Array.new(U32, 12n, 0)))

# The cipher (aes.c)
# ------------------

# struct aes, with the tables: Nkey, Nrnd, e_key[64], mode (d_key is not
# used when encrypting)
type Ctx is Type:
  Ctx{t: Array<U32>, ek: Array<U32>, nkey: U32, nrnd: U32, mode: U32}

type TE is Type:
  TE{t: Array<U32>, ek: Array<U32>}

# the key schedule loop for a 32-byte key (case 8), kf from 0:
# kf[8] = kf[0] ^ ls_box(kf[7], 3) ^ rcon_tab[rci++]; kf[9 .. 11] = kf[1 .. 3]
# ^ kf[8 .. 10]; kf[12] = kf[4] ^ ls_box(kf[11], 0); kf[13 .. 15] = kf[5 .. 7]
# ^ kf[12 .. 14]; kf += 8; while kf < kt
@unsafe def ks8.f(p: Nat, +kf: U32, +rci: U32, +kt: U32, go: Bool, t: Array<U32>, ek: Array<U32>) -> TE:
  match go:
    case True{}:
      ks8(p, kf, rci, kt, t, ek)
    case False{}:
      TE{t, ek}

@unsafe def ks8.e(p: Nat, +kf: U32, +rci: U32, +kt: U32, +w4: U32, +w5: U32, +w6: U32, +w7: U32, +n8: U32, +n9: U32, +n10: U32, +n11: U32, ek: Array<U32>, r: Array<U32> & U32) -> TE:
  (t, +ls) = r
  +n12 = (w4 .^. ls : U32)
  +n13 = (w5 .^. n12 : U32)
  +n14 = (w6 .^. n13 : U32)
  +n15 = (w7 .^. n14 : U32)
  ek = set4(ek, (kf + 8 : U32), n8, n9, n10, n11)
  ks8.f(p, (kf + 8 : U32), (rci + 1 : U32), kt, U32.is_lt((kf + 8 : U32), kt), t, set4(ek, (kf + 12 : U32), n12, n13, n14, n15))

@unsafe def ks8.d(p: Nat, +kf: U32, +rci: U32, +kt: U32, +w0: U32, +w1: U32, +w2: U32, +w3: U32, +w4: U32, +w5: U32, +w6: U32, +w7: U32, +ls: U32, ek: Array<U32>, r: Array<U32> & U32) -> TE:
  (t, +rc) = r
  +n8 = ((w0 .^. ls) .^. rc : U32)
  +n9 = (w1 .^. n8 : U32)
  +n10 = (w2 .^. n9 : U32)
  +n11 = (w3 .^. n10 : U32)
  ks8.e(p, kf, rci, kt, w4, w5, w6, w7, n8, n9, n10, n11, ek, tl4(FL(), bv(n11, 0n), bv(n11, 8n), bv(n11, 16n), bv(n11, 24n), t))

@unsafe def ks8.c(p: Nat, +kf: U32, +rci: U32, +kt: U32, +w0: U32, +w1: U32, +w2: U32, +w3: U32, +w4: U32, +w5: U32, +w6: U32, +w7: U32, ek: Array<U32>, r: Array<U32> & U32) -> TE:
  (t, +ls) = r
  ks8.d(p, kf, rci, kt, w0, w1, w2, w3, w4, w5, w6, w7, ls, ek, t[(RCON() + rci : U32)])

@unsafe def ks8.b(p: Nat, +kf: U32, +rci: U32, +kt: U32, +w0: U32, +w1: U32, +w2: U32, +w3: U32, t: Array<U32>, q: Q) -> TE:
  Q{ek, +w4, +w5, +w6, +w7} = q
  ks8.c(p, kf, rci, kt, w0, w1, w2, w3, w4, w5, w6, w7, ek, tl4(FL(), bv(w7, 8n), bv(w7, 16n), bv(w7, 24n), bv(w7, 0n), t))

@unsafe def ks8.a(p: Nat, +kf: U32, +rci: U32, +kt: U32, t: Array<U32>, q: Q) -> TE:
  Q{ek, +w0, +w1, +w2, +w3} = q
  ks8.b(p, kf, rci, kt, w0, w1, w2, w3, t, get4((kf + 4 : U32), ek))

@unsafe def ks8(f: Nat, +kf: U32, +rci: U32, +kt: U32, t: Array<U32>, ek: Array<U32>) -> TE:
  match f:
    case 0n:
      TE{t, ek}
    case 1n+p:
      ks8.a(p, kf, rci, kt, t, get4(kf, ek))

type KC is Type:
  KC{key: Array<U32>, c: Ctx}

def set_key.fin(key: Array<U32>, +nk: U32, +nr: U32, +m: U32, r: TE) -> KC:
  TE{t, ek} = r
  KC{key, Ctx{t, ek, nk, nr, m}}

# e_key[4 .. 7] = word_in(in_key + 16 .. 28) (case 8), then the loop up to
# kt = nc * (Nrnd + 1) - Nkey
def set_key.k1(+nk: U32, +nr: U32, +m: U32, t: Array<U32>, ek: Array<U32>, q: Q) -> KC:
  Q{key, +a, +b, +c, +d} = q
  set_key.fin(key, nk, nr, m, ks8(16n, 0, 0, ((4 * (nr + 1)) - nk : U32), t, set4(ek, 4, a, b, c, d)))

def set_key.k0(+nk: U32, +nr: U32, +m: U32, t: Array<U32>, ek: Array<U32>, q: Q) -> KC:
  Q{key, +a, +b, +c, +d} = q
  set_key.k1(nk, nr, m, t, set4(ek, 0, a, b, c, d), ld4(16, key))

def set_key.go(bad: Bool, +nb: U32, +f: U32, key: Array<U32>, c: Ctx) -> KC:
  match bad:
    case True{}:
      Ctx{t, ek, +nkey, +nrnd, +mode} = c
      KC{key, Ctx{t, ek, nkey, nrnd, Bool.pick(U32, U32.is_ne(nb, 0), (mode .&. 252 : U32), mode)}}
    case False{}:
      Ctx{t, ek, _, _, +mode} = c
      +nk = (nb >> 2n : U32)
      set_key.k0(nk, (Bool.pick(U32, U32.is_gt(nk, 4), nk, 4) + 6 : U32), ((mode .&. 252) .|. (f .&. 3) : U32), t, ek, ld4(0, key))

# rijndael_enc_set_key(in_key, n_bytes, f, cx), for TACLeBench's 32-byte key
# (Nkey = 8: the cases for 16- and 24-byte keys are left out, and so is the
# d_key schedule, as f = enc)
def set_key(key: Array<U32>, +nb: U32, +f: U32, c: Ctx) -> KC:
  +bad = (U32.is_ne((nb .&. 7 : U32), 0) || U32.is_lt(nb, 16)) || (U32.is_gt(nb, 32) || (U32.is_zero((f .&. 1 : U32)) && U32.is_zero((f .&. 2 : U32))))
  set_key.go(bad, nb, f, key, c)

# the cipher state: the tables, the key schedule and b0 (or b1)
type B is Type:
  B{t: Array<U32>, k: Array<U32>, a: U32, b: U32, c: U32, d: U32}

# tab[0][(byte)x0] ^ tab[1][(byte)(x1 >> 8)] ^ tab[2][(byte)(x2 >> 16)] ^
# tab[3][(byte)(x3 >> 24)]
def col(+base: U32, +x0: U32, +x1: U32, +x2: U32, +x3: U32, t: Array<U32>) -> Array<U32> & U32:
  tl4(base, bv(x0, 0n), bv(x1, 8n), bv(x2, 16n), (x3 >> 24n : U32), t)

def rnd.y3(k: Array<U32>, +y0: U32, +y1: U32, +y2: U32, +k3: U32, r: Array<U32> & U32) -> B:
  (t, +v) = r
  B{t, k, y0, y1, y2, (k3 .^. v : U32)}

def rnd.y2(+base: U32, +x0: U32, +x1: U32, +x2: U32, +x3: U32, +k3: U32, k: Array<U32>, +y0: U32, +y1: U32, +k2: U32, r: Array<U32> & U32) -> B:
  (t, +v) = r
  rnd.y3(k, y0, y1, (k2 .^. v : U32), k3, col(base, x3, x0, x1, x2, t))

def rnd.y1(+base: U32, +x0: U32, +x1: U32, +x2: U32, +x3: U32, +k2: U32, +k3: U32, k: Array<U32>, +y0: U32, +k1: U32, r: Array<U32> & U32) -> B:
  (t, +v) = r
  rnd.y2(base, x0, x1, x2, x3, k3, k, y0, (k1 .^. v : U32), k2, col(base, x2, x3, x0, x1, t))

def rnd.y0(+base: U32, +x0: U32, +x1: U32, +x2: U32, +x3: U32, +k1: U32, +k2: U32, +k3: U32, k: Array<U32>, +k0: U32, r: Array<U32> & U32) -> B:
  (t, +v) = r
  rnd.y1(base, x0, x1, x2, x3, k2, k3, k, (k0 .^. v : U32), k1, col(base, x1, x2, x3, x0, t))

def rnd.k(+base: U32, +x0: U32, +x1: U32, +x2: U32, +x3: U32, t: Array<U32>, q: Q) -> B:
  Q{k, +k0, +k1, +k2, +k3} = q
  rnd.y0(base, x0, x1, x2, x3, k1, k2, k3, k, k0, col(base, x0, x1, x2, x3, t))

# one round: b1[i] = kp[i] ^ (tab[0][(byte)b0[i]] ^ tab[1][(byte)(b0[i + 1] >> 8)]
# ^ tab[2][(byte)(b0[i + 2] >> 16)] ^ tab[3][(byte)(b0[i + 3] >> 24)])
def rnd(+kp: U32, +base: U32, s: B) -> B:
  B{t, k, +x0, +x1, +x2, +x3} = s
  rnd.k(base, x0, x1, x2, x3, t, get4(kp, k))

# the 14 rounds of a 32-byte key (case 14, falling through cases 12 and 10):
# ft_tab, then fl_tab for the last
def rounds(s: B) -> B:
  s = rnd(4, FT(), s)
  s = rnd(8, FT(), s)
  s = rnd(12, FT(), s)
  s = rnd(16, FT(), s)
  s = rnd(20, FT(), s)
  s = rnd(24, FT(), s)
  s = rnd(28, FT(), s)
  s = rnd(32, FT(), s)
  s = rnd(36, FT(), s)
  s = rnd(40, FT(), s)
  s = rnd(44, FT(), s)
  s = rnd(48, FT(), s)
  s = rnd(52, FT(), s)
  rnd(56, FL(), s)

type CB is Type:
  CB{c: Ctx, inb: Array<U32>, outb: Array<U32>}

def encrypt.out(+nkey: U32, +nrnd: U32, +mode: U32, inb: Array<U32>, outb: Array<U32>, s: B) -> CB:
  B{t, ek, +a, +b, +c, +d} = s
  outb = put_word(outb, 0, a)
  outb = put_word(outb, 4, b)
  outb = put_word(outb, 8, c)
  CB{Ctx{t, ek, nkey, nrnd, mode}, inb, put_word(outb, 12, d)}

def encrypt.k(+nkey: U32, +nrnd: U32, +mode: U32, t: Array<U32>, inb: Array<U32>, outb: Array<U32>, +w0: U32, +w1: U32, +w2: U32, +w3: U32, q: Q) -> CB:
  Q{ek, +k0, +k1, +k2, +k3} = q
  encrypt.out(nkey, nrnd, mode, inb, outb, rounds(B{t, ek, (w0 .^. k0 : U32), (w1 .^. k1 : U32), (w2 .^. k2 : U32), (w3 .^. k3 : U32)}))

def encrypt.in(+nkey: U32, +nrnd: U32, +mode: U32, t: Array<U32>, ek: Array<U32>, outb: Array<U32>, q: Q) -> CB:
  Q{inb, +w0, +w1, +w2, +w3} = q
  encrypt.k(nkey, nrnd, mode, t, inb, outb, w0, w1, w2, w3, get4(0, ek))

def encrypt.go(skip: Bool, c: Ctx, inb: Array<U32>, outb: Array<U32>) -> CB:
  match skip:
    case True{}:
      CB{c, inb, outb}
    case False{}:
      Ctx{t, ek, +nkey, +nrnd, +mode} = c
      encrypt.in(nkey, nrnd, mode, t, ek, outb, ld4(0, inb))

# rijndael_enc_encrypt(in_blk, out_blk, cx)
def encrypt(c: Ctx, inb: Array<U32>, outb: Array<U32>) -> CB:
  Ctx{t, ek, +nkey, +nrnd, +mode} = c
  encrypt.go(U32.is_zero((mode .&. 1 : U32)), Ctx{t, ek, nkey, nrnd, mode}, inb, outb)

# The PRNG (rijndael_enc_fillrand)
# --------------------------------

# its static state: a[2], mt, count and r[4]
type Rng is Type:
  Rng{a0: U32, a1: U32, mt: U32, count: U32, r: Array<U32>}

type RB is Type:
  RB{g: Rng, buf: Array<U32>}

@unsafe def fr.byte(p: Nat, +i: U32, +a0: U32, +a1: U32, +count: U32, buf: Array<U32>, q: Array<U32> & U32) -> RB:
  (r, +v) = q
  fr.loop(p, (i + 1 : U32), a0, a1, (count + 1 : U32), r, buf[i] <- v)

@unsafe def fr.at(p: Nat, +i: U32, +a0: U32, +a1: U32, +count: U32, refill: Bool, r: Array<U32>, buf: Array<U32>) -> RB:
  match refill:
    case True{}:
      +na0 = ((36969 * (a0 .&. 65535)) + (a0 >> 16n) : U32)
      +na1 = ((18000 * (a1 .&. 65535)) + (a1 >> 16n) : U32)
      r = put_word(r, 0, ((na0 << 16n) + na1 : U32))
      fr.byte(p, i, na0, na1, 0, buf, r[0])
    case False{}:
      fr.byte(p, i, a0, a1, count, buf, r[count])

# for (i = 0; i < len; ++i) { if (count == 4) { *(word *)r = RAND(a[0],
# a[1]); count = 0; } buf[i] = r[count++]; }
@unsafe def fr.loop(n: Nat, +i: U32, +a0: U32, +a1: U32, +count: U32, r: Array<U32>, buf: Array<U32>) -> RB:
  match n:
    case 0n:
      RB{Rng{a0, a1, 0, count, r}, buf}
    case 1n+p:
      fr.at(p, i, a0, a1, count, U32.is_eq(count, 4), r, buf)

# rijndael_enc_fillrand(buf, len)
def fillrand(g: Rng, buf: Array<U32>, +len: U32) -> RB:
  Rng{+a0, +a1, +mt, +count, r} = g
  +first = U32.is_ne(mt, 0)
  fr.loop(U32.to_nat(len), 0, Bool.pick(U32, first, 60147, a0), Bool.pick(U32, first, 13822, a1), count, r, buf)

# rijndael_enc_encfile
# --------------------

type St is Type:
  St{c: Ctx, fin: Fin, inb: Array<U32>, outb: Array<U32>, g: Rng, key: Array<U32>, cs: U32}

def block.cs(fin: Fin, g: Rng, key: Array<U32>, +cs: U32, inb: Array<U32>, c: Ctx, r: Array<U32> & U32) -> St:
  (outb, +b) = r
  St{c, fin, inb, outb, g, key, (cs + b : U32)}

def block.enc(fin: Fin, g: Rng, key: Array<U32>, +cs: U32, r: CB) -> St:
  CB{c, inb, outb} = r
  block.cs(fin, g, key, cs, inb, c, outb[15])

def block.x(c: Ctx, fin: Fin, g: Rng, key: Array<U32>, +cs: U32, r: A2) -> St:
  A2{inb, outb} = r
  block.enc(fin, g, key, cs, encrypt(c, inb, outb))

# xor in the previous cipher text, encrypt, checksum += outbuf[15]
def block(s: St) -> St:
  St{c, fin, inb, outb, g, key, +cs} = s
  block.x(c, fin, g, key, cs, xorb(16n, 0, inb, outb))

def etail.go(go: Bool, +i: U32, s: St) -> St:
  match go:
    case True{}:
      St{c, fin, inb, outb, g, key, +cs} = s
      block(St{c, fin, memset(U32.to_nat((16 - i : U32)), i, 0, inb), outb, g, key, cs})
    case False{}:
      s

# after the loop: if (l == 15) ++i; if (i) { clear inbuf[i .. 15]; block }
def etail(+l: U32, +i: U32, s: St) -> St:
  +i2 = Bool.pick(U32, U32.is_eq(l, 15), (i + 1 : U32), i)
  etail.go(U32.is_ne(i2, 0), i2, s)

@unsafe def eloop.brk(p: Nat, +l: U32, +n: U32, brk: Bool, s: St) -> St:
  match brk:
    case True{}:
      etail(l, n, s)
    case False{}:
      eloop(p, 16, 16, block(s))

@unsafe def eloop.rd(p: Nat, +l: U32, c: Ctx, outb: Array<U32>, g: Rng, key: Array<U32>, +cs: U32, r: FB) -> St:
  FB{fin, inb, +n} = r
  eloop.brk(p, l, n, U32.is_lt(n, l), St{c, fin, inb, outb, g, key, cs})

@unsafe def eloop.eof(p: Nat, +l: U32, +i: U32, eof: Bool, s: St) -> St:
  match eof:
    case True{}:
      etail(l, i, s)
    case False{}:
      St{c, fin, inb, outb, g, key, +cs} = s
      eloop.rd(p, l, c, outb, g, key, cs, fread(fin, inb, (16 - l : U32), l))

# while (!feof(fin)) { i = fread(inbuf + 16 - l, 1, l, fin); if (i < l)
# break; block; l = 16; } (i is 16 after the block's xor loop)
@unsafe def eloop(f: Nat, +l: U32, +i: U32, s: St) -> St:
  match f:
    case 0n:
      etail(l, i, s)
    case 1n+p:
      St{c, fin, inb, outb, g, key, +cs} = s
      Fin{data, +size, +pos} = fin
      eloop.eof(p, l, i, U32.is_eq(pos, size), St{c, Fin{data, size, pos}, inb, outb, g, key, cs})

# inbuf[0] = ((char)flen & 15) | (inbuf[0] & ~15); l = 15
def encfile.b0(c: Ctx, +size: U32, outb: Array<U32>, g: Rng, key: Array<U32>, +cs: U32, data: Array<U32>, +pos: U32, r: Array<U32> & U32) -> St:
  (inb, +b) = r
  eloop(U32.to_nat(size), 15, 0, St{c, Fin{data, size, pos}, inb[0] <- ((size .&. 15) .|. (b .&. 240) : U32), outb, g, key, cs})

def encfile.len(c: Ctx, fin: Fin, outb: Array<U32>, key: Array<U32>, +cs: U32, r: RB) -> St:
  Fin{data, +size, +pos} = fin
  RB{g, inb} = r
  encfile.b0(c, size, outb, g, key, cs, data, pos, inb[0])

def encfile.iv(c: Ctx, fin: Fin, inb: Array<U32>, key: Array<U32>, +cs: U32, r: RB) -> St:
  RB{g, outb} = r
  encfile.len(c, fin, outb, key, cs, fillrand(g, inb, 1))

# rijndael_enc_encfile(fin, ctx): an IV, then CBC
def encfile(s: St) -> St:
  St{c, fin, inb, outb, g, key, +cs} = s
  encfile.iv(c, fin, inb, key, cs, fillrand(g, outb, 16))

# rijndael_enc_main: set the key for encryption (enc = 1), encrypt the file
def enc_main.k(fin: Fin, inb: Array<U32>, outb: Array<U32>, g: Rng, +cs: U32, r: KC) -> St:
  KC{key, c} = r
  encfile(St{c, fin, inb, outb, g, key, cs})

def enc_main(+len: U32, s: St) -> St:
  St{c, fin, inb, outb, g, key, +cs} = s
  enc_main.k(fin, inb, outb, g, cs, set_key(key, len, 1, c))

# rijndael_enc_init: the pseudo-file at 0, the input xor-ed with the run
# number (the driver's change), the key from its hexadecimal digits
def init.k(c: Ctx, fin: Fin, inb: Array<U32>, outb: Array<U32>, g: Rng, r: KL) -> St & U32:
  KL{key, +len} = r
  (St{c, fin, inb, outb, g, key, 0}, len)

def init(+k: U32, s: St) -> St & U32:
  St{c, fin, inb, outb, g, key, _} = s
  Fin{data, +size, _} = fin
  init.k(c, Fin{xorin(U32.to_nat(size), 0, (0 .^. k : U32), data), size, 0}, inb, outb, g, hexkey(keyhex(), 0, 0, key))

# Runs
# ----

@unsafe def runs.at(p: Nat, +k: U32, +h: U32, s: St) -> U32:
  St{c, fin, inb, outb, g, key, +cs} = s
  runs(p, (k + 1 : U32), (h * 31 + cs : U32), St{c, fin, inb, outb, g, key, cs})

@unsafe def runs.main(p: Nat, +k: U32, +h: U32, r: St & U32) -> U32:
  (s, +len) = r
  runs.at(p, k, h, enc_main(len, s))

# run k: rijndael_enc_init, rijndael_enc_main
@unsafe def runs(n: Nat, +k: U32, +h: U32, s: St) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.main(p, k, h, init(k, s))

# rijndael_enc_data (input_small.c): 31,369 characters, 1,024 a piece
def data0() -> String:
  "KurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonneguKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedB"

def data1() -> String:
  "uttrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestof"

def data2() -> String:
  "myadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworryKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonneguKurtVonnegutsCom"

def data3() -> String:
  "mencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllook"

def data4() -> String:
  "backatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthattsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefutureKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscree"

def data5() -> String:
  "nwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedY"

def data6() -> String:
  "ouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepoweraKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutur"

def data7() -> String:
  "eOrworrybutknowthatKurtVonneguKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryou"

def data8() -> String:
  "thuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthattsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefutureKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97Wearsunscreen"

def data9() -> String:
  "IfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibi"

def data10() -> String:
  "litylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepoweraKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYo"

def data11() -> String:
  "uarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonneguKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermind"

def data12() -> String:
  "YouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthattsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefutureKurtVonnegutsCommencementAddressatMI"

def data13() -> String:
  "TLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourse"

def data14() -> String:
  "lfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatsunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyo"

def data15() -> String:
  "fyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatndbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatsunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatndbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoullloo"

def data16() -> String:
  "kbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatsunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatbutknowthattsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefutureKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereli"

def data17() -> String:
  "ablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadie"

def data18() -> String:
  "sandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatsunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworry"

def data19() -> String:
  "aboutthefutureOrworrybutknowthat\nlassof97WearsunscreenIfIcouldofferyouonlyonetipforthefutureKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyour"

def data20() -> String:
  "youthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatsunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyown"

def data21() -> String:
  "meanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthat\nlassof97WearsunscreenIfIcouldofferyouonlyonetipforthefutureKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutkno"

def data22() -> String:
  "wthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrus"

def data23() -> String:
  "tmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatsunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthat\nlassof97WearsunscreenIfIcouldofferyouonlyonetipforthefutureKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldi"

def data24() -> String:
  "spensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97Wearsunscreen"

def data25() -> String:
  "IfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatsunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthat\nlassof9"

def data26() -> String:
  "7WearsunscreenIfIcouldofferyouonlyonetipforthefutureKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthep"

def data27() -> String:
  "owerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatsunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadv"

def data28() -> String:
  "icenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthat\nlassof97WearsunscreenIfIcouldofferyouonlyonetipforthefutureKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatM"

def data29() -> String:
  "ITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatKurtVonnegutsCommencementAddressatMITLadiesandgentlemenoftheclassof97WearsunscreenIfIcouldofferyouonlyonetipforthefuturesunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyours"

def data30() -> String:
  "elfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthatsunscreenwouldbeitThelongtermbenefitsofsunscreenhavebeenprovedbyscientistswhereastherestofmyadvicehasnobasismorereliablethanmyownmeanderingexperienceIwilldispensethisadvicenowEnjoythepowerandbeautyofyouryouthOhnevermindYouwillnotunderstandthepowerandbeautyofyouryouthuntiltheyvefadedButtrustmein20yearsyoulllookbackatphotosofyourselfandrecallinawayyoucantgraspnowhowmuchpossibilitylaybeforeyouandhowfabulousyoureallylookedYouarenotasfatasyouimagineDontworryaboutthefutureOrworrybutknowthat\n"

def load(s: String, +i: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SNil{}:
      a
    case SCon{c, t}:
      load(t, (i + 1 : U32), a[i] <- Char.to_u32(c))

def input() -> Array<U32>:
  a = Array.new(U32, 15n, 0)
  a = load(data0(), 0, a)
  a = load(data1(), 1024, a)
  a = load(data2(), 2048, a)
  a = load(data3(), 3072, a)
  a = load(data4(), 4096, a)
  a = load(data5(), 5120, a)
  a = load(data6(), 6144, a)
  a = load(data7(), 7168, a)
  a = load(data8(), 8192, a)
  a = load(data9(), 9216, a)
  a = load(data10(), 10240, a)
  a = load(data11(), 11264, a)
  a = load(data12(), 12288, a)
  a = load(data13(), 13312, a)
  a = load(data14(), 14336, a)
  a = load(data15(), 15360, a)
  a = load(data16(), 16384, a)
  a = load(data17(), 17408, a)
  a = load(data18(), 18432, a)
  a = load(data19(), 19456, a)
  a = load(data20(), 20480, a)
  a = load(data21(), 21504, a)
  a = load(data22(), 22528, a)
  a = load(data23(), 23552, a)
  a = load(data24(), 24576, a)
  a = load(data25(), 25600, a)
  a = load(data26(), 26624, a)
  a = load(data27(), 27648, a)
  a = load(data28(), 28672, a)
  a = load(data29(), 29696, a)
  a = load(data30(), 30720, a)
  a

def st0() -> St:
  St{Ctx{tables(), Array.new(U32, 6n, 0), 0, 0, 0}, Fin{input(), 31369, 0}, Array.new(U32, 4n, 0), Array.new(U32, 4n, 0), Rng{0, 0, 1, 4, Array.new(U32, 2n, 0)}, Array.new(U32, 5n, 0), 0}

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, st0()))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(7500n, List.length(&1, String, args))))
