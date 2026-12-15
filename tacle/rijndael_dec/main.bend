# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's rijndael_dec (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/rijndael_dec: rijndael_dec.c, aes.c, aes.h, aestab.h,
# rijndael_dec_libc.c, input_small_enc.c), Dr Brian Gladman's AES (Rijndael) from
# MiBench; deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports is Copyright (c) 2001
# Dr Brian Gladman <brg@gladman.uk.net>, Worcester, UK, under his terms (in
# its headers, kept in tacle/reference/rijndael_dec/):
# "Redistribution and use in source and binary forms, with or without
# modification, are permitted provided that the following conditions are met:
# 1. Redistributions of source code must retain the above copyright notice,
# this list of conditions and the following disclaimer. 2. Redistributions in
# binary form must reproduce the above copyright notice, this list of
# conditions and the following disclaimer in the documentation and/or other
# materials provided with the distribution. This software is provided 'as is'
# with no guarantees of correctness or fitness for purpose."
#
# rijndael_dec: AES-256 decryption in CBC mode of TACLeBench's 32,768-byte
# cipher text (input_small_enc.c), RUNS times: rijndael_dec_init (the
# pseudo-file, the key from its 64 hexadecimal digits), then
# rijndael_dec_main: the key schedule (60 words, by the fl_tab S-box tables
# and rcon_tab) and the decryption schedule (inv_mcol by im_tab), and the file
# decrypted block by block after its IV block (2,047 blocks of 14 rounds of
# it_tab lookups, the last round il_tab), each xor-ed with the previous
# cipher block, the checksum adding up every decrypted block's last byte
# before the xor. Run k xors the input with k first (TACLeBench's init xors
# it with a volatile 0; the input changes cumulatively from run to run). The
# C's types are a 32-bit machine's (word: 32 bits). The input, the key and
# the buffers are bytes, one per U32 slot of an Array<U32>; the key
# schedules are Array<U32>s of words; the tables (it_tab, il_tab, im_tab,
# fl_tab, rcon_tab) are one Array<U32>, each at its offset, built at startup
# from aestab.h's data as its macros do. Prints the run count and a hash
# (h = h * 31 + checksum) of every run's checksum. RUNS is 7,000 times the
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

def IT() -> U32:
  0

def IL() -> U32:
  1024

def IM() -> U32:
  2048

def FL() -> U32:
  3072

def RCON() -> U32:
  4096

# aestab.h's tables, r(p,q,r,s) as 0xpqrs: f_table gives fl_tab[k], its byte
# q shifted left by 8k bits (w0 .. w3); i_table gives it_tab[k] and m_table
# im_tab[k], rotated left by 8k bits (r0 .. r3); li_table gives il_tab[k],
# shifted left by 8k bits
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

def i_table() -> List<U32>:
  [1353184337, 1399144830, 3282310938, 2522752826, 3412831035, 4047871263,
   2874735276, 2466505547, 1442459680, 4134368941, 2440481928, 625738485,
   4242007375, 3620416197, 2151953702, 2409849525, 1230680542, 1729870373,
   2551114309, 3787521629, 41234371, 317738113, 2744600205, 3338261355,
   3881799427, 2510066197, 3950669247, 3663286933, 763608788, 3542185048,
   694804553, 1154009486, 1787413109, 2021232372, 1799248025, 3715217703,
   3058688446, 397248752, 1722556617, 3023752829, 407560035, 2184256229,
   1613975959, 1165972322, 3765920945, 2226023355, 480281086, 2485848313,
   1483229296, 436028815, 2272059028, 3086515026, 601060267, 3791801202,
   1468997603, 715871590, 120122290, 63092015, 2591802758, 2768779219,
   4068943920, 2997206819, 3127509762, 1552029421, 723308426, 2461301159,
   4042393587, 2715969870, 3455375973, 3586000134, 526529745, 2331944644,
   2639474228, 2689987490, 853641733, 1978398372, 971801355, 2867814464,
   111112542, 1360031421, 4186579262, 1023860118, 2919579357, 1186850381,
   3045938321, 90031217, 1876166148, 4279586912, 620468249, 2548678102,
   3426959497, 2006899047, 3175278768, 2290845959, 945494503, 3689859193,
   1191869601, 3910091388, 3374220536, 0, 2206629897, 1223502642, 2893025566,
   1316117100, 4227796733, 1446544655, 517320253, 658058550, 1691946762,
   564550760, 3511966619, 976107044, 2976320012, 266819475, 3533106868,
   2660342555, 1338359936, 2720062561, 1766553434, 370807324, 179999714,
   3844776128, 1138762300, 488053522, 185403662, 2915535858, 3114841645,
   3366526484, 2233069911, 1275557295, 3151862254, 4250959779, 2670068215,
   3170202204, 3309004356, 880737115, 1982415755, 3703972811, 1761406390,
   1676797112, 3403428311, 277177154, 1076008723, 538035844, 2099530373,
   4164795346, 288553390, 1839278535, 1261411869, 4080055004, 3964831245,
   3504587127, 1813426987, 2579067049, 4199060497, 577038663, 3297574056,
   440397984, 3626794326, 4019204898, 3343796615, 3251714265, 4272081548,
   906744984, 3481400742, 685669029, 646887386, 2764025151, 3835509292,
   227702864, 2613862250, 1648787028, 3256061430, 3904428176, 1593260334,
   4121936770, 3196083615, 2090061929, 2838353263, 3004310991, 999926984,
   2809993232, 1852021992, 2075868123, 158869197, 4095236462, 28809964,
   2828685187, 1701746150, 2129067946, 147831841, 3873969647, 3650873274,
   3459673930, 3557400554, 3598495785, 2947720241, 824393514, 815048134,
   3227951669, 935087732, 2798289660, 2966458592, 366520115, 1251476721,
   4158319681, 240176511, 804688151, 2379631990, 1303441219, 1414376140,
   3741619940, 3820343710, 461924940, 3089050817, 2136040774, 82468509,
   1563790337, 1937016826, 776014843, 1511876531, 1389550482, 861278441,
   323475053, 2355222426, 2047648055, 2383738969, 2302415851, 3995576782,
   902390199, 3991215329, 1018251130, 1507840668, 1064563285, 2043548696,
   3208103795, 3939366739, 1537932639, 342834655, 2262516856, 2180231114,
   1053059257, 741614648, 1598071746, 1925389590, 203809468, 2336832552,
   1100287487, 1895934009, 3736275976, 2632234200, 2428589668, 1636092795,
   1890988757, 1952214088, 1113045200]

def m_table() -> List<U32>:
  [0, 185403662, 370807324, 488053522, 741614648, 658058550, 976107044,
   824393514, 1483229296, 1399144830, 1316117100, 1165972322, 1952214088,
   2136040774, 1648787028, 1766553434, 2966458592, 3151862254, 2798289660,
   2915535858, 2632234200, 2548678102, 2331944644, 2180231114, 3904428176,
   3820343710, 4272081548, 4121936770, 3297574056, 3481400742, 3533106868,
   3650873274, 2075868123, 1890988757, 1839278535, 1722556617, 1468997603,
   1552029421, 1100287487, 1251476721, 601060267, 685669029, 902390199,
   1053059257, 266819475, 82468509, 436028815, 317738113, 3412831035,
   3227951669, 3715217703, 3598495785, 3881799427, 3964831245, 4047871263,
   4199060497, 2466505547, 2551114309, 2233069911, 2383738969, 3208103795,
   3023752829, 2838353263, 2720062561, 4134368941, 4250959779, 3765920945,
   3950669247, 3663286933, 3511966619, 3426959497, 3343796615, 2919579357,
   2768779219, 3089050817, 3004310991, 2184256229, 2302415851, 2485848313,
   2670068215, 1186850381, 1303441219, 1353184337, 1537932639, 1787413109,
   1636092795, 2090061929, 2006899047, 517320253, 366520115, 147831841,
   63092015, 853641733, 971801355, 620468249, 804688151, 2379631990,
   2262516856, 2613862250, 2428589668, 2715969870, 2867814464, 3086515026,
   3170202204, 3586000134, 3736275976, 3282310938, 3366526484, 4186579262,
   4068943920, 4019204898, 3835509292, 1023860118, 906744984, 723308426,
   538035844, 288553390, 440397984, 120122290, 203809468, 1701746150,
   1852021992, 1937016826, 2021232372, 1230680542, 1113045200, 1598071746,
   1414376140, 4158319681, 4242007375, 3787521629, 3939366739, 3689859193,
   3504587127, 3455375973, 3338261355, 2947720241, 2764025151, 3114841645,
   2997206819, 2206629897, 2290845959, 2510066197, 2660342555, 1191869601,
   1275557295, 1360031421, 1511876531, 1799248025, 1613975959, 2099530373,
   1982415755, 526529745, 342834655, 158869197, 41234371, 861278441,
   945494503, 625738485, 776014843, 2355222426, 2272059028, 2591802758,
   2440481928, 2689987490, 2874735276, 3058688446, 3175278768, 3557400554,
   3741619940, 3256061430, 3374220536, 4164795346, 4080055004, 3995576782,
   3844776128, 1018251130, 935087732, 715871590, 564550760, 277177154,
   461924940, 111112542, 227702864, 1691946762, 1876166148, 1925389590,
   2043548696, 1223502642, 1138762300, 1593260334, 1442459680, 28809964,
   179999714, 397248752, 480281086, 763608788, 646887386, 999926984,
   815048134, 1507840668, 1389550482, 1338359936, 1154009486, 1978398372,
   2129067946, 1676797112, 1761406390, 2976320012, 3127509762, 2809993232,
   2893025566, 2639474228, 2522752826, 2336832552, 2151953702, 3910091388,
   3791801202, 4279586912, 4095236462, 3309004356, 3459673930, 3542185048,
   3626794326, 2047648055, 1895934009, 1813426987, 1729870373, 1446544655,
   1563790337, 1076008723, 1261411869, 577038663, 694804553, 880737115,
   1064563285, 240176511, 90031217, 407560035, 323475053, 3403428311,
   3251714265, 3703972811, 3620416197, 3873969647, 3991215329, 4042393587,
   4227796733, 2461301159, 2579067049, 2226023355, 2409849525, 3196083615,
   3045938321, 2828685187, 2744600205]

def li_table() -> List<U32>:
  [82, 9, 106, 213, 48, 54, 165, 56, 191, 64, 163, 158, 129, 243, 215, 251,
   124, 227, 57, 130, 155, 47, 255, 135, 52, 142, 67, 68, 196, 222, 233, 203,
   84, 123, 148, 50, 166, 194, 35, 61, 238, 76, 149, 11, 66, 250, 195, 78, 8,
   46, 161, 102, 40, 217, 36, 178, 118, 91, 162, 73, 109, 139, 209, 37, 114,
   248, 246, 100, 134, 104, 152, 22, 212, 164, 92, 204, 93, 101, 182, 146,
   108, 112, 72, 80, 253, 237, 185, 218, 94, 21, 70, 87, 167, 141, 157, 132,
   144, 216, 171, 0, 140, 188, 211, 10, 247, 228, 88, 5, 184, 179, 69, 6,
   208, 44, 30, 143, 202, 63, 15, 2, 193, 175, 189, 3, 1, 19, 138, 107, 58,
   145, 17, 65, 79, 103, 220, 234, 151, 242, 207, 206, 240, 180, 230, 115,
   150, 172, 116, 34, 231, 173, 53, 133, 226, 249, 55, 232, 28, 117, 223,
   110, 71, 241, 26, 113, 29, 41, 197, 137, 111, 183, 98, 14, 170, 24, 190,
   27, 252, 86, 62, 75, 198, 210, 121, 32, 154, 219, 192, 254, 120, 205, 90,
   244, 31, 221, 168, 51, 136, 7, 199, 49, 177, 18, 16, 89, 39, 128, 236, 95,
   96, 81, 127, 169, 25, 181, 74, 13, 45, 229, 122, 159, 147, 201, 156, 239,
   160, 224, 59, 77, 174, 42, 245, 176, 200, 235, 187, 60, 131, 83, 153, 97,
   23, 43, 4, 126, 186, 119, 214, 38, 225, 105, 20, 99, 85, 33, 12, 125]

# rijndael_dec_rcon_tab[29]
def rcon() -> List<U32>:
  [1, 2, 4, 8, 16, 32, 64, 128, 27, 54, 108, 216, 171, 77, 154, 47, 94, 188,
   99, 198, 151, 53, 106, 212, 179, 125, 250, 239, 197]

# tab[k][i] = rotl(v, 8k), for it_tab and im_tab
def mk.r(xs: List<U32>, +base: U32, +i: U32, t: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      t
    case Con{+v, rest}:
      t[(base + i : U32)] <- v
      t[(base + 256 + i : U32)] <- rotl(v, 8n)
      t[(base + 512 + i : U32)] <- rotl(v, 16n)
      t[(base + 768 + i : U32)] <- rotl(v, 24n)
      mk.r(rest, base, (i + 1 : U32), t)

# tab[k][i] = q << 8k, for fl_tab (q = byte 2 of f_table) and il_tab
def mk.w(xs: List<U32>, +base: U32, +sh: Nat, +i: U32, t: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      t
    case Con{+v, rest}:
      +q = ((v >> sh) .&. 255 : U32)
      t[(base + i : U32)] <- q
      t[(base + 256 + i : U32)] <- (q << 8n : U32)
      t[(base + 512 + i : U32)] <- (q << 16n : U32)
      t[(base + 768 + i : U32)] <- (q << 24n : U32)
      mk.w(rest, base, sh, (i + 1 : U32), t)

def load_list(xs: List<U32>, +i: U32, a: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      a
    case x <> t:
      load_list(t, (i + 1 : U32), a[i] <- x)

def tables() -> Array<U32>:
  t = Array.new(U32, 13n, 0)
  t = mk.r(i_table(), IT(), 0, t)
  t = mk.r(m_table(), IM(), 0, t)
  t = mk.w(li_table(), IL(), 0n, 0, t)
  t = mk.w(f_table(), FL(), 16n, 0, t)
  load_list(rcon(), RCON(), t)

# The cipher (aes.c)
# ------------------

# struct aes, with the tables: Nkey, Nrnd, e_key[64], d_key[64], mode
type Ctx is Type:
  Ctx{t: Array<U32>, ek: Array<U32>, dk: Array<U32>, nkey: U32, nrnd: U32, mode: U32}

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

type T3 is Type:
  T3{t: Array<U32>, ek: Array<U32>, dk: Array<U32>}

def mix.w(+kt: U32, +x0: U32, +x1: U32, +x2: U32, ek: Array<U32>, dk: Array<U32>, r: Array<U32> & U32) -> T3:
  (t, +x3) = r
  T3{t, ek, set4(dk, kt, x0, x1, x2, x3)}

def mix.y2(+kt: U32, +w3: U32, +x0: U32, +x1: U32, ek: Array<U32>, dk: Array<U32>, r: Array<U32> & U32) -> T3:
  (t, +x2) = r
  mix.w(kt, x0, x1, x2, ek, dk, tl4(IM(), bv(w3, 0n), bv(w3, 8n), bv(w3, 16n), bv(w3, 24n), t))

def mix.y1(+kt: U32, +w2: U32, +w3: U32, +x0: U32, ek: Array<U32>, dk: Array<U32>, r: Array<U32> & U32) -> T3:
  (t, +x1) = r
  mix.y2(kt, w3, x0, x1, ek, dk, tl4(IM(), bv(w2, 0n), bv(w2, 8n), bv(w2, 16n), bv(w2, 24n), t))

def mix.y0(+kt: U32, +w1: U32, +w2: U32, +w3: U32, ek: Array<U32>, dk: Array<U32>, r: Array<U32> & U32) -> T3:
  (t, +x0) = r
  mix.y1(kt, w2, w3, x0, ek, dk, tl4(IM(), bv(w1, 0n), bv(w1, 8n), bv(w1, 16n), bv(w1, 24n), t))

def mix.at(+kt: U32, t: Array<U32>, dk: Array<U32>, q: Q) -> T3:
  Q{ek, +w0, +w1, +w2, +w3} = q
  mix.y0(kt, w1, w2, w3, ek, dk, tl4(IM(), bv(w0, 0n), bv(w0, 8n), bv(w0, 16n), bv(w0, 24n), t))

# mix(kt, kf): kt[0 .. 3] = inv_mcol(kf[0 .. 3]), inv_mcol(x) = im_tab[0][byte 0]
# ^ im_tab[1][byte 1] ^ im_tab[2][byte 2] ^ im_tab[3][byte 3]
def mix(+kt: U32, +kf: U32, s: T3) -> T3:
  T3{t, ek, dk} = s
  mix.at(kt, t, dk, get4(kf, ek))

def cpy.at(+kt: U32, t: Array<U32>, dk: Array<U32>, q: Q) -> T3:
  Q{ek, +w0, +w1, +w2, +w3} = q
  T3{t, ek, set4(dk, kt, w0, w1, w2, w3)}

# cpy(kt, kf): kt[0 .. 3] = kf[0 .. 3]
def cpy(+kt: U32, +kf: U32, s: T3) -> T3:
  T3{t, ek, dk} = s
  cpy.at(kt, t, dk, get4(kf, ek))

# for (i = 1; i < Nrnd; ++i) { mix(kt, kf); kt -= 2 * nc; }
def mixes(n: Nat, +kt: U32, +kf: U32, s: T3) -> T3:
  match n:
    case 0n:
      s
    case 1n+p:
      mixes(p, (kt - 4 : U32), (kf + 4 : U32), mix(kt, kf, s))

# the decryption key schedule: kt = d_key + nc * Nrnd, kf = e_key; cpy;
# kt -= 2 * nc; Nrnd - 1 mixes (each kt += nc, kf += nc, kt -= 2 * nc); cpy,
# at kt = d_key, kf = e_key + nc * Nrnd
def dsched(+nr: U32, s: T3) -> T3:
  +kt = (4 * nr : U32)
  cpy(0, kt, mixes(U32.to_nat((nr - 1 : U32)), (kt - 4 : U32), 4, cpy(kt, 0, s)))

def set_key.dk(key: Array<U32>, +nk: U32, +nr: U32, +m: U32, s: T3) -> KC:
  T3{t, ek, dk} = s
  KC{key, Ctx{t, ek, dk, nk, nr, m}}

def set_key.mode(enc: Bool, key: Array<U32>, +nk: U32, +nr: U32, +m: U32, s: T3) -> KC:
  match enc:
    case True{}:
      set_key.dk(key, nk, nr, m, s)
    case False{}:
      set_key.dk(key, nk, nr, m, dsched(nr, s))

def set_key.fin(key: Array<U32>, dk: Array<U32>, +nk: U32, +nr: U32, +m: U32, r: TE) -> KC:
  TE{t, ek} = r
  set_key.mode(U32.is_eq((m .&. 3 : U32), 1), key, nk, nr, m, T3{t, ek, dk})

# e_key[4 .. 7] = word_in(in_key + 16 .. 28) (case 8), then the loop up to
# kt = nc * (Nrnd + 1) - Nkey
def set_key.k1(+nk: U32, +nr: U32, +m: U32, t: Array<U32>, ek: Array<U32>, dk: Array<U32>, q: Q) -> KC:
  Q{key, +a, +b, +c, +d} = q
  set_key.fin(key, dk, nk, nr, m, ks8(16n, 0, 0, ((4 * (nr + 1)) - nk : U32), t, set4(ek, 4, a, b, c, d)))

def set_key.k0(+nk: U32, +nr: U32, +m: U32, t: Array<U32>, ek: Array<U32>, dk: Array<U32>, q: Q) -> KC:
  Q{key, +a, +b, +c, +d} = q
  set_key.k1(nk, nr, m, t, set4(ek, 0, a, b, c, d), dk, ld4(16, key))

def set_key.go(bad: Bool, +nb: U32, +f: U32, key: Array<U32>, c: Ctx) -> KC:
  match bad:
    case True{}:
      Ctx{t, ek, dk, +nkey, +nrnd, +mode} = c
      KC{key, Ctx{t, ek, dk, nkey, nrnd, Bool.pick(U32, U32.is_ne(nb, 0), (mode .&. 252 : U32), mode)}}
    case False{}:
      Ctx{t, ek, dk, _, _, +mode} = c
      +nk = (nb >> 2n : U32)
      set_key.k0(nk, (Bool.pick(U32, U32.is_gt(nk, 4), nk, 4) + 6 : U32), ((mode .&. 252) .|. (f .&. 3) : U32), t, ek, dk, ld4(0, key))

# rijndael_dec_set_key(in_key, n_bytes, f, cx), for TACLeBench's 32-byte key
# (Nkey = 8: the cases for 16- and 24-byte keys are left out)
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
  rnd.y3(k, y0, y1, (k2 .^. v : U32), k3, col(base, x3, x2, x1, x0, t))

def rnd.y1(+base: U32, +x0: U32, +x1: U32, +x2: U32, +x3: U32, +k2: U32, +k3: U32, k: Array<U32>, +y0: U32, +k1: U32, r: Array<U32> & U32) -> B:
  (t, +v) = r
  rnd.y2(base, x0, x1, x2, x3, k3, k, y0, (k1 .^. v : U32), k2, col(base, x2, x1, x0, x3, t))

def rnd.y0(+base: U32, +x0: U32, +x1: U32, +x2: U32, +x3: U32, +k1: U32, +k2: U32, +k3: U32, k: Array<U32>, +k0: U32, r: Array<U32> & U32) -> B:
  (t, +v) = r
  rnd.y1(base, x0, x1, x2, x3, k2, k3, k, (k0 .^. v : U32), k1, col(base, x1, x0, x3, x2, t))

def rnd.k(+base: U32, +x0: U32, +x1: U32, +x2: U32, +x3: U32, t: Array<U32>, q: Q) -> B:
  Q{k, +k0, +k1, +k2, +k3} = q
  rnd.y0(base, x0, x1, x2, x3, k1, k2, k3, k, k0, col(base, x0, x3, x2, x1, t))

# one round: b1[i] = kp[i] ^ (tab[0][(byte)b0[i]] ^ tab[1][(byte)(b0[i + 3] >> 8)]
# ^ tab[2][(byte)(b0[i + 2] >> 16)] ^ tab[3][(byte)(b0[i + 1] >> 24)]) (indexes mod 4)
def rnd(+kp: U32, +base: U32, s: B) -> B:
  B{t, k, +x0, +x1, +x2, +x3} = s
  rnd.k(base, x0, x1, x2, x3, t, get4(kp, k))

# the 14 rounds of a 32-byte key (case 14, falling through cases 12 and 10):
# it_tab, then il_tab for the last
def rounds(s: B) -> B:
  s = rnd(4, IT(), s)
  s = rnd(8, IT(), s)
  s = rnd(12, IT(), s)
  s = rnd(16, IT(), s)
  s = rnd(20, IT(), s)
  s = rnd(24, IT(), s)
  s = rnd(28, IT(), s)
  s = rnd(32, IT(), s)
  s = rnd(36, IT(), s)
  s = rnd(40, IT(), s)
  s = rnd(44, IT(), s)
  s = rnd(48, IT(), s)
  s = rnd(52, IT(), s)
  rnd(56, IL(), s)

type CB is Type:
  CB{c: Ctx, inb: Array<U32>, outb: Array<U32>}

def decrypt.out(ek: Array<U32>, +nkey: U32, +nrnd: U32, +mode: U32, inb: Array<U32>, outb: Array<U32>, s: B) -> CB:
  B{t, dk, +a, +b, +c, +d} = s
  outb = put_word(outb, 0, a)
  outb = put_word(outb, 4, b)
  outb = put_word(outb, 8, c)
  CB{Ctx{t, ek, dk, nkey, nrnd, mode}, inb, put_word(outb, 12, d)}

def decrypt.k(ek: Array<U32>, +nkey: U32, +nrnd: U32, +mode: U32, t: Array<U32>, inb: Array<U32>, outb: Array<U32>, +w0: U32, +w1: U32, +w2: U32, +w3: U32, q: Q) -> CB:
  Q{dk, +k0, +k1, +k2, +k3} = q
  decrypt.out(ek, nkey, nrnd, mode, inb, outb, rounds(B{t, dk, (w0 .^. k0 : U32), (w1 .^. k1 : U32), (w2 .^. k2 : U32), (w3 .^. k3 : U32)}))

def decrypt.in(ek: Array<U32>, +nkey: U32, +nrnd: U32, +mode: U32, t: Array<U32>, dk: Array<U32>, outb: Array<U32>, q: Q) -> CB:
  Q{inb, +w0, +w1, +w2, +w3} = q
  decrypt.k(ek, nkey, nrnd, mode, t, inb, outb, w0, w1, w2, w3, get4(0, dk))

def decrypt.go(skip: Bool, c: Ctx, inb: Array<U32>, outb: Array<U32>) -> CB:
  match skip:
    case True{}:
      CB{c, inb, outb}
    case False{}:
      Ctx{t, ek, dk, +nkey, +nrnd, +mode} = c
      decrypt.in(ek, nkey, nrnd, mode, t, dk, outb, ld4(0, inb))

# rijndael_dec_decrypt(in_blk, out_blk, cx), with kp = cx->d_key
def decrypt(c: Ctx, inb: Array<U32>, outb: Array<U32>) -> CB:
  Ctx{t, ek, dk, +nkey, +nrnd, +mode} = c
  decrypt.go(U32.is_zero((mode .&. 2 : U32)), Ctx{t, ek, dk, nkey, nrnd, mode}, inb, outb)

# rijndael_dec_decfile
# --------------------

# the context, the pseudo-file, the two input buffers (bp1, bp2), outbuf,
# the key and the checksum
type St is Type:
  St{c: Ctx, fin: Fin, bp1: Array<U32>, bp2: Array<U32>, outb: Array<U32>, key: Array<U32>, cs: U32}

def dblock.x(c: Ctx, fin: Fin, bp1: Array<U32>, key: Array<U32>, +cs: U32, r: A2) -> St:
  A2{outb, bp2} = r
  St{c, fin, bp1, bp2, outb, key, cs}

def dblock.cs(c: Ctx, fin: Fin, key: Array<U32>, +cs: U32, bp2: Array<U32>, bp1: Array<U32>, r: Array<U32> & U32) -> St:
  (outb, +b) = r
  dblock.x(c, fin, bp1, key, (cs + b : U32), xorb(16n, 0, outb, bp2))

def dblock.d(fin: Fin, key: Array<U32>, +cs: U32, bp2: Array<U32>, r: CB) -> St:
  CB{c, bp1, outb} = r
  dblock.cs(c, fin, key, cs, bp2, bp1, outb[15])

# decrypt bp1 into outbuf, checksum += outbuf[15], outbuf ^= bp2
def dblock(s: St) -> St:
  St{c, fin, bp1, bp2, outb, key, +cs} = s
  dblock.d(fin, key, cs, bp2, decrypt(c, bp1, outb))

# swap the buffer pointers
def swap(s: St) -> St:
  St{c, fin, bp1, bp2, outb, key, +cs} = s
  St{c, fin, bp2, bp1, outb, key, cs}

@unsafe def dloop.go(p: Nat, brk: Bool, s: St) -> St:
  match brk:
    case True{}:
      s
    case False{}:
      dloop(p, swap(dblock(s)))

@unsafe def dloop.rd(p: Nat, c: Ctx, bp2: Array<U32>, outb: Array<U32>, key: Array<U32>, +cs: U32, r: FB) -> St:
  FB{fin, bp1, +n} = r
  dloop.go(p, U32.is_ne(n, 16), St{c, fin, bp1, bp2, outb, key, cs})

# while (1) { i = fread(bp1, 1, 16, fin); if (i != 16) break; decrypt bp1,
# checksum, xor with bp2; swap }
@unsafe def dloop(f: Nat, s: St) -> St:
  match f:
    case 0n:
      s
    case 1n+p:
      St{c, fin, bp1, bp2, outb, key, +cs} = s
      dloop.rd(p, c, bp2, outb, key, cs, fread(fin, bp1, 0, 16))

# if (i && i != 16) checksum = -10; else decrypt inbuf2, xor with inbuf1,
# bp1 = inbuf1, bp2 = inbuf2, and loop
def decfile.go(bad: Bool, +size: U32, s: St) -> St:
  match bad:
    case True{}:
      St{c, fin, bp1, bp2, outb, key, _} = s
      St{c, fin, bp1, bp2, outb, key, 4294967286}
    case False{}:
      dloop(U32.to_nat(size), swap(dblock(s)))

def decfile.r2(c: Ctx, in1: Array<U32>, outb: Array<U32>, key: Array<U32>, +cs: U32, r: FB) -> St:
  FB{fin, in2, +i} = r
  Fin{data, +size, +pos} = fin
  decfile.go(U32.is_ne(i, 0) && U32.is_ne(i, 16), size, St{c, Fin{data, size, pos}, in2, in1, outb, key, cs})

def decfile.r1(c: Ctx, in2: Array<U32>, outb: Array<U32>, key: Array<U32>, +cs: U32, r: FB) -> St:
  FB{fin, in1, _} = r
  decfile.r2(c, in1, outb, key, cs, fread(fin, in2, 0, 16))

# rijndael_dec_decfile(fin, ctx): the IV (inbuf1), then CBC
def decfile(s: St) -> St:
  St{c, fin, in1, in2, outb, key, +cs} = s
  decfile.r1(c, in2, outb, key, cs, fread(fin, in1, 0, 16))

# rijndael_dec_main: set the key for decryption (dec = 2), decrypt the file
def dec_main.k(fin: Fin, in1: Array<U32>, in2: Array<U32>, outb: Array<U32>, +cs: U32, r: KC) -> St:
  KC{key, c} = r
  decfile(St{c, fin, in1, in2, outb, key, cs})

def dec_main(+len: U32, s: St) -> St:
  St{c, fin, in1, in2, outb, key, +cs} = s
  dec_main.k(fin, in1, in2, outb, cs, set_key(key, len, 2, c))

# rijndael_dec_init: the pseudo-file at 0, the input xor-ed with the run
# number (the driver's change), the key from its hexadecimal digits
def init.k(c: Ctx, fin: Fin, in1: Array<U32>, in2: Array<U32>, outb: Array<U32>, r: KL) -> St & U32:
  KL{key, +len} = r
  (St{c, fin, in1, in2, outb, key, 0}, len)

def init(+k: U32, s: St) -> St & U32:
  St{c, fin, in1, in2, outb, key, _} = s
  Fin{data, +size, _} = fin
  init.k(c, Fin{xorin(U32.to_nat(size), 0, (0 .^. k : U32), data), size, 0}, in1, in2, outb, hexkey(keyhex(), 0, 0, key))

# Runs
# ----

@unsafe def runs.at(p: Nat, +k: U32, +h: U32, s: St) -> U32:
  St{c, fin, in1, in2, outb, key, +cs} = s
  runs(p, (k + 1 : U32), (h * 31 + cs : U32), St{c, fin, in1, in2, outb, key, cs})

@unsafe def runs.main(p: Nat, +k: U32, +h: U32, r: St & U32) -> U32:
  (s, +len) = r
  runs.at(p, k, h, dec_main(len, s))

# run k: rijndael_dec_init, rijndael_dec_main
@unsafe def runs(n: Nat, +k: U32, +h: U32, s: St) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.main(p, k, h, init(k, s))

# rijndael_dec_data (input_small_enc.c): 32,768 bytes, in hex, 512 bytes a
# piece
def data0() -> String:
  "60537f1cd45c92662611c18e5fd9b8694f7090702cca8d30b5b1525cd0fad89829d007e8ee7486eee6beefc3eb507d33fb270764d5bebd51f131d7fefdcb0da4aff4196fe2e1b0603aa520f344cdd1f2bae5a79bee6978adf6481d6047a9539ae281ec34f39f3d471477f5c419cb0b0a25a38bb4fabf8a634ec049ba160c7797b99bc33649cf6caa70ed64a5dbdf17b37cac34168f39843cb0da0b56593bfe54b44c78ae11d65830f00c385d889c4bb01e2b046b1ed21ab7eb2723cd8b50f9b60f5bd2ea2f4340ea946cf0f2200b30c7751f951e6195f132b1a67f1f8773f04dc6586cf66c949e59ade9fc5f332ada361c8fcba44a93376ce1de57a1f323b3821d46e1b29498f7a715f5548b03e4dd193524791dcc23012e1a08ed66e7fcb058186effa356407544b249dbc9189b4cfffdc7a55ff6b30f2fcb515ce7f6f76f3a52dec11825a4a108a9acdf6fba48a074f208c0b2e0b1e42a66ceed348f10968f6c035851c7316edc0559f4e31be26509ee00cee4fe13bdf09f1d2e02ceb8cde490f1584e9c172cc86392b360018f5739274bae20be7d98b72e278858f06e6846fd1d6e71eb7b383cf3eef6710b12f66c5feeb12b037079a1c4ccd3abc529f947c299521c0a1c0cf1d45a7cecab3623e298f6f14a8b85f14cb7c5e8fa36ca0b0acb1ea98a6efc3eac06f151b557b180dd6f855efbb8365cf21c708a7420a49e3b"

def data1() -> String:
  "331e9b7ec475e9755c4a044813edf88eb8af7ecb04d246286910242a766e04b4d034e8e66b9ae93db0aa203b3c2f2b4647033a18a616a59affa60c513f74920c050685f06efdd10f47b35dcb3a8a055a6f8c13babf44e6795fa6db6be99c1291ef96eabf5be97205d7551e4221987580ecbdc9cb0ab8c6f93d1b9066f6bf36815608c562e7eadea4a12896fdd0525ce155ce3b01aa05ffdb59cc7aa94e0805464b8050b010d6fdb0ffbf5b597e9b80c338966583ffeaf1fa3dd2551315177ab4226466a68015b10b566e70b37e2498c43eb9ba145b235594a84491f5aa19beedc07dbab616bca17ac2150e66ce3c819cadb025708191b165ceb323dd6be4b5d434fdf191798044764e42a64eb03ed9f3c101fec82343e24d374806901655fcd18e41e29e7ea8afb3db74ebe32a317e7ed7c87e0027f7a1d91ae4e871359722df5bf29b9c90e5ed7fe331ef4766734a87670d036c65d3243b928fe62cd491e5356caf2a83717b1e1c959975e94c21946e13537d872cca029b04f0a7070d73f3d849f8d852e69930ea9d0282639302f4137d1e279431868cf080e6ab1835f536486fe6c0a5c72fbaee795fdc4ce5fd9d2f222f274dc7cba394ac38cc6045ebd7605c8b5c3149e446dd1254a7b3c9ef47401df754389424a990c03c99ab597d3062c938e69a922eb8ca0327715af9a300bce90ad8119f2a86394618213f08435507"

def data2() -> String:
  "85b47f0cea79b726839af1ec4543743628e106dc16fb01646ea5720caa15be67f2abd8421e03d689e7ac3d08f9c671b5ab0d9f159343f95ebdae0f023efe1d20d1a9b877dc62f8a3ab163e7d9b64ba61a3f546d8f6010b532964403463b897632e64a89ed29626e71bff3b8de87f3827c268b2970f19dbdd5177b2995ead40d78084a39fd6feb5c271908d67116cb23b3ecd7539b76112d257a3e7d5e9fb5e88d9a84530374490cbbb33d39701c276b59a67ba572b80d74f65af3cdd9ebd5ec2574948a2fc1a288e56e452ff7ac0a74eb128f9c364bc1fd07c7b1f79f4045203840f021dba4c6a6d9e7219d44a40ff2b28929fe1274155253ca07b747f862db1bf3188d3a7dac50f602d370bed6776cf00d3198f135d725a69fd588ccf389600889f863f4b8eb1006b694e94d6f846487ddc9cdcde66cab00c3a1827feaa824dcbc1a238a2394c99aa705e00dc3a3a28ad02c1a4a87fe1ee0ac270d5b57ede980c390e92899acbb32d8546cc42f920889100dde00a01ca8b91f748fe20a979a772c6f4fbf30872bcb2ad19f37adc2d6207a8423ae1d998515927a792b58afdc4910448090e899b20d94004addc427215897657a3d9cc4aec2daa3c8dd8eab64f4a495e3f5986584020f10972fda46c1f1b2aac0766d59953019888e0f846700fd3c2d810ff3e5393adc0ef3712df229819a3e50437dbebbb33740ccac674bcd9"

def data3() -> String:
  "5b1e0b090dde78105d6338811b859b787c70652ade7a7c3b54e4cabd0d0b0a2cdc614335f62fe683c001f7895a4df38302825db7756645bf1b5767da9d7c11d1875c4ed38d199d3511f9d1ce541387fd39242670b83d4c05cb9b0709b3a72688bd2813b7845187a7304abaf990c196490ac0bfa04af60c266b03427ab8a8dae94ed80b397c68a700bb02d688fc3c5580801f46c5d3b4d84bd4a3a80fae2cc2e718b59aa1f15fc5e392c3bb457f9a91b0b49d0de16b3c1d0edf5dd6f86b41a8fbe72e22cb4c14ce7d5019c43cd533ee4911df972c3cd5a475bc42c3aabe756e151b4ef47ce08eb60a7a87798ff07c0608160f03890c130b3ed4cd03cabd9d8d44ab8e6a45cf0874c206c860dcf8842eab39ea1f03706c0f8bf322b5fa0a5647a2a755b139a65029fd801c7fdc951b1d29c974d3ec22c8649d82df04a26cb528ff60124d24d911e18e7c115be30de0d52573d85d95676998becf364ae24e85c8fc9d982700ada8848e1142f1890c6a2a51ef4e1f8331f37ab2d489a0680f910f74678d5e287fb4ae60deb6e2a8ae71e49c0a12e77a96b211c8fe602af3e13aeb409f49a2482ea021bf6349822087541d64e84b6eb4e20b8f7f4ff63094e5d3cc48125916fbca080a0282e6db47428e952f0c75cae0f8234bf2577de64226a03ef8d520a653dce600019333806e14102b8e5a0002686fe8261db5f3827969b1a871"

def data4() -> String:
  "7ebf3bcd1bb43180a0e117adc19b7b0cad488b3f17e88aeb27b39e5f67c00df20b7fef5b0d7713b96957c3a8910f359223e365eac6f7131d867ed3854eba7f81b573853ea68580e1656292af6e71ab750482bebad811c91d3e4d4abd329bbc5ded1a64e15b78e5a310d2a78af19324380c642137e8c87603de1f48a75b2d853eb8407874f90c0ff36291eafd47c23d046670231b4b0d010480eeaabb5093d8a593f8faf1456ae9e31699788a7153689a326399bc45fcabb1314a86dbf7ffbfcaa5efb3935bd7c39d4415b470bb334250cd64234e3b5caf57e0aaeddfe053b6c72f5f6f2ac516158f7bad45f71fcd45888988f1e94307e170665cb4d3fe1d811d15bc2c5f397a11c4d521381758ecb923119ca55d6c9dc6057ce1969c92745874b5cf5a5591e4e75b744f067706cfbe6648f202fd4f5c58bd1c391c65c7867cd73b25de36c297fcb94a65c12bbab8ff9e81b753b0f9863a0f31d57fa2b338350472701d54f66d2e99611ed062ea9b689e5d0935af3136a0ee967591cad2250f03641474995a1702923ab6c7c57a591e98f1696173836f04ebd9d590dad9c98d7115edfeb8b587b156d7f8a937e7e53c850cc2ce70ceafd883b5299aeb4c983a766f20dcdbfdc612e34781c5e3609b4200338496d0b1bc9564ec17312dec83e1ce4d4d5e0cf49f55f7bd6d8dd950732cab8a448093f4d52bbb877e9c9ec73db470"

def data5() -> String:
  "82e692646a384647ea03ca012d14889570b2196ea0dd39bf4e09fae904901cdbc8cbe3dae56c3bdd8d007a79419ccc1398d740a40f4d1a7152e51767cc977668ab7348bf059f8553dde4787f2ee90e1bd81f3fb3e0e2791d3e2fc7433cf055aff271a8a05d93cd67436eed8f9441d11f64fca6feaa34cbde4bdb4dd9ca1275fd5c1dcd7335fffb96a448920665a17f324998c2b40b790be593978fe2c4ee838dad99bd7210520146ef16556c7115e72b06e4365ec8babe8f759c161e09401908741bf0189692e049615fb797b9b21052f3d0a0baf6eadf2306a60769e0f60ed00146f4ddeeeb5651882863685916c228242d7e8aae16cee49272a204d3d5a3e05b03558c8ccacc17c26ca67b0124bfa126e441f9eb1a9c5344c7ef6d01cbc6191680a50f7d8bbe64b89f10c2f4e412d767a920d00c685e47d1c1a0a149262331ca1dc1786462db2c1be0dee2699911fc788fbeadb059cd950b631f6b66bb646bc80182594b47c49659e71cd5ade5ad689c7be3a341e6a743f28fe0e0a1f9cd8c959c028ab1c188e1b122f61bb36c74a900b7a90cefe67fa9aa9097246f3484020fedd185fef1b8e8740bddd24060121ef55f8e54da5c97149b65c99952a32ba8985ae01270a17b738188c632baef1c505b14490696bb3836c8431a3e00e52ad26bf553ace9c38c1f18cdca8091f249715cb00392aa156a4335fec0d4c2063451"

def data6() -> String:
  "a3ec3f5fa45b3c1409c94a8f376e4c3d73b15469bfc7f83359235b2cc70dfe828e88406f80e5abd0b7f2c3fb48a81f4c59667ab5396e11c41f88b9c47664bc6415efce4d61ee4ed7e071d27a8dbe67870c29ce9d9a0aa785b73ce6eb6d215f7922ce01957204fc2a115dbf9085e265d77c58a31b1dbd2333b670f25e38c463f24d5f7bdb5147e58a65084d4f02a6c3ef94ddbc14aa1ad78b2aab99db6bbf5ab9f1255429e81b7b245671ff19f5bb156e0d112b635bb6f3efc296bb6f1e531c6ff99fd4bbb8b10cea6bd32076840a911396cee69e50652943264f39a4509340cfe7e5a205b928a411549c0134b5433fb6194437a7e67de1ea7d4f662336020c914306fcdae70e3addf8ab175d0e334c9b61ef0b5ff59ad17fd013d19e43a4017be65aec944dd2f01b9a1092136b6a8d5e901c18826fa42e6c59ab34c079bca6cfa46239bd36be120478b512d8a2136ffe47abc24f497a09733f3d5875eacbfaa7666265b1050de4cd736bdbd721960df2b4471b00fae43281d75daea9a77d0e5982c37f9efaf98ed50501fa1f7aab3e8e2654a55fed9091bdc1f87970160b1ac05a4c7559a0e4981881eb25184244a17e932cac8986cba298ffa187061f484509e403501c32f0b042ffe715e99537d30fb674a5d3be1c452803a4acd496b5d520aed808f31d987c076f8c359d9ee9af3cbfb383f8fc32aba5053345d7a8de39dd"

def data7() -> String:
  "a438c1721259dbdec6a3c8e91c33be19cef33f332c0a3947fce6a18d4f1f1e9665a81746d8d8a0f1c06a5cc28d5164dea5b41b46c9db1fb1bd721e4a06b872d0bdf6536be5994542c9fdb705869cc884bb49afd5b20e42650de031cdf47ce712475ef61d4ec98a3c61369c7b908f06bf718cfbcb7dc487a9c522d74d8ada3f38914ae10fe37071a0a57a55b3619205dd85ecaa02ec8013fcee7800c037058aa1de94bd8235fa2499f8d2c5a7ec80bf25fb97a3be9b261ba4a6eeb90bd6d47aced4ff67ff459236b63436a979f4cdf4a860a3dc4bc20a85cc690ae48b3e27fe8305f3360e9e6b768f5137fb97e21d36da63bb4cb23dce14aae5be4dd72f68f45765523229ff3806e216991348e33fe04f0382dc87742719626b32d6b778d71aa0f71abe7792b593240f4b6d47482c0e093dc9c8de35f639453f6c858c9621e92e546696cc81c3610445b0a6b60aed8d2146c862659d0946e36cc3f14869564305f2c795212b69ce7a140d1c9e832fca46095c200afb6731b923f2a897eaedd45b517185f7cc170409e20e1d75ec65fa2ea19583628de44812a4fc3807a0d9b77d799aa998d37218be8d8729adfa3236c5414375f6eb828e8a3ed833c1f71ea4ebd19d8a049306fdbb227c018f3c5fa848a748480d8e23b96b1d33bd308dc2214d76115058cc93948f67f661b499a07051c402de947ef01b3d809bb86a592488e6"

def data8() -> String:
  "8054d9828b6873e1494d0731b704fa7cc422b7d111885c105e334eaeb975f3450bd6844856d404c1fd7d2d9461570665c3a95673dafe283bff8987b7fd75aa1dbf8af7757dea1e285c08b4f0888e6fef42e1c4975d827effc322fc1165b3784c04e30d0c42cdebb11dbb19724477729ed595d2056847b57ed320633c334b558a8a4473512511652475ecb64d6271c6c3494fd774f82df43ccd235fe426b4faf63fd32cc5a218c33d888e5b8d3e228b3c8eee439436842973f1dbc079092d4bb7dfd5a5a1dbb5a11b249ea30c0c8d53699d76a8f4cc20348358f6e679153a5bd98a1bfbae9633f0c91e421394b97a350fb0909403ee3bd39b4d5351f5baa9d9c9676d8977926412c8b9d4ca115892ea31be138b2b01301540eb59bf4a59551040cb6398ff3d9f2405c7315ee5a3c029a514cbb09512983dd8bccbb467cab0b1d2ff1afe462bd65fd049947c13d7447b0ab358a7e017f696c9339d8bbb67bbc6bdcc7e4a7c17966c74c4825c00d397133af932ba3666a47ae447a3a3754eeac546604f0458f2db781cb2a588b2817d4f8c413e4eed680b2dbfa391ae1722f02b8966bd8c8904de370654c233a46bea27d80f0c2c56aa792e04dcc82a350be46ebb74b6f22a5d6d2f6db49b1f633c6b7252c4922de05acd22c82aad71251a9a4a12a52d168d01f4409fa4a264064391c7cdfe95388a0faccdcbbffd7eeea7d26721"

def data9() -> String:
  "8f55a196630ccfee6e9dbe34f9798bbc004a5c6a65febefbd5a74e24e01806c38018152342dfcc54b16de2d74f13ec494af49239e4fedf9e2a531db50e933c04936b5fdcb4828c1c76b327b3fab81bd1c7979a796951d78f2e5bd95ee6faa515f0ea5d00b0147fb5247f31244fe9e539f1387797deefcbd94aa4582f192b3a883de94685b57afaa9f9262428b6c92840da913fd17ef841178e9303f1c857845d1f165a56f42feb35bb60a5ddb97686815e40bc84d8c6834ac12029c245c9401f06eb5fb5cfbb3cfa18e97f0405bef2a8efb9ac4e8879b4bf5436fc53ca6f2064d507b2e14744f4248df2c7b94737f4a6712942b137fbb3fbc202361464f152d5ec2dc47786a7a3863ddacfc8768ff9a5694ed0d5ce484c7b2f1f09ea127d5faac77b8b9ef4ab06caf0d65e2e3c6db9afccb0e56e8bf9ea03cae719c39688baf648f285f9e53a701ce47955735a5f208d87d90cbb32e54267cc005d56f53bad1c478387767d710c0dcaf2cdff98f3a0f3940a1c6a38115deacc66351630bc0fff0e0375bed374374dcdabe478f401a933f196ce6314447789b42c7155f28f9461954b14e459e27a660dc33a6fb252e29052ed1b5ef41d6620a250e442cb6bd3ab04383eb83f8905b3e7b9ac66be2a50a47b4414248761669c85a5caf054a81e5f3903b6e00a543c58bf007ebef0ca8d59eed465d5810ff55e1831483bed79f1c7"

def data10() -> String:
  "1c6a71ed529096704f5affa6e647841806528f96c2ecfd2e9e8f051ff39c041359515e5e2709c7062c23048f123e1ba5b1a23579924ab5fc1bcf1166c4ac4b0411d71460092ac763ce5e4e79250b987df96b99b4559bdc44df57ccaf7593d94706be8463e305b4a8f97eca662a1aafc6b9d3ce9a3c18b718cb2e15b0c27474d2a2d6d74f579f10370cf833114fb79117d13ae15415ed66fa5dde5757cb048ac4061c8f2d444dd3b42fc605aaa6dd6bca43dcb29c27025793ea55c7610a97f079e584e6f9f4394d1d7b957951f5256a9d27b91faf66bb25951bd7979b5ea0b43b5fc8952ab255ab291f1410c70ecae62a3b53ef9b413fed59853e1770ece222fa860eea02d42987bd723c933113c1a99d293e242a02acedfa56fcc750c2c3b688d15a500979a4a863eb83813b1a297cc26e8fb77e5b32a8d32bb15fc45eced6ad5998ad2735bebac14b17b54199398ed79b93f16ee666b098e353576ef38ffe7ffe7575ad6a507fe727dcb22c5f1e3cded448a954c228a49c91b67f33406c907c88ee04710e446a9e14e76d6346d6441df09a5fcebc88b429dce4c65233764114c6bb160886fc56e36e69c6f23008c0a550d201afbc63fcb207461bf9af9183e456e5515dcbc2e26efa86ebc3aa6b83b95163a87cd76c28c6c1755888867291ef0900b86a6f3f065c1e037407e8b6b83c20a1b7a7a3b9722b4d861da487039bff"

def data11() -> String:
  "53fecb01f3a7eca24d8cfae019f65193cf007f737f97bfb3804d8ecbab992ff4a5eb14402463c9be53f47d70311a5f7dfe8c558e70aae1047ef3e0b4899866095c43f714bd3a584ab7c92b01027be4d34f5b14406fee3c4ccf5b5a82a9eefed07d8c075e3f122e7c10fde4eeb3638128590c282a5eed6f7016a2401959663819f580dd56928af243a672cc26594d7f4024b7a1feb94c5b0a1c929afe76c8ce5f06b623b2b372573cd058b4a1ab279c8302537c0bdf39be124ff5c60b3783c51c4a20df90e7e319edf39140b73ea3215d9b52e4ce454d6508f0038700b599ae521d812853eb536269ebd279ef4ef0d990e6e1039d0e7640e41d6ee6f7997503511817a902f7ee9089f18cc0b9a50d7a30b4fe368086f7572adba607f85b27e2f52c981e477d8166481042770fbdfa4670a80705b50f72497010b841c036331fca260baa95256b2cf11e2317b06352e63cce27f9e3729885e93cbc4f34f1bfd0a0d59fdbbcde2febbb09ba704e65e57398d8c458e4bde2d628a39bc1eee04840c704b6f88fdbaae337d7875c7538e1dc814ae2378449d5515d6b311d9b3e8d30bef2dd5f3db3a5d5317df56a231839678c4fac261daa9197cc72a17502c791d2b84750fbb643dc0302d21c11684496ffae22cef561ad085ca0909536397291d773ba91a5bacf6b0eff5891e16ebe4e5d93e1f77a34879359030a772b9a1dba4432"

def data12() -> String:
  "7d98cdf2716a5044152d93d405011b2733dd19266643c2fa7933424c9bcdc736b1ca00f9e1e7b3453416574dc1235803ee3e0c9fddcbe67a5c471ada29da4b15c9a6e0ad6eb961a1e3092b6ca23ee4c920b2bf7323763ba5df8784e66ed56044beedd59255b3f29b7ad90769467b0a057a99cadac3cf49afa11fc82fed4022e322423a1d1ca6f280214f207d3ccfdec3b4894eb184f9932640f7b551609ba7715fc51e5312805d83f2c532926a8f38d850509fa49adcf8c13afd3fdb5b8caa47980845258ab3df3662e5b56b32ae061445653239663d7bdae24d1981bc67165142e8135867b857fc6d1ff22825eeed14e8aa7324537f41d05538c0787499c8746cf36e0809a2ceac1900674fef08b88e57565f8bdfb406cd274c193e20f4ab989230e01417dbfa739f830e5b051b1a3cef05299fe267b12be0337b819412f142c0c7975ecfee7822ea4bc14142f37d1539718f2c3199a88166151165b6d9d811074663c2222f31f119f2a3fb1caca70460d5ec3cdf3496d8a89d05387e32e482a636c45556a29a525422e4eb9de62f4d977fe25291cdc92831b2e44d84d05d0402492e45bc3c82d90161b1f0121a8d6105aa5238da53031de40db3e89a3298283a00cac3245b68250a5900fa922df84425b4812e8a2b62287aae93555eff4c81f587c6ce90bdbecffdbf68a38d7401c0c8c1cdc497e7febe11acfec4f348eaec"

def data13() -> String:
  "5c6c99b827c96de926b2a32e9699aaee54c49bab1f03ba375764b33da377524b6bad089187e2f30826667b78a9d7b1846f1af2cd968fc59889c1aeabeab7ddbd28d4bf892f99554c3bff1033ba69e00e4929542a0cbac6855208a1ad82191a169884ddb6447ea0f8b7708153b537119112dc8f1131120fbf6828438b7f6a384104786405582c52f08a402a9e188285edeb7073a4f9f7e9ad74f51725d8b476b73af6fe675d3724d54c867a74a40f0b73a8b9e24ffaecac18e2309643803fd3ebdb78d8121f5288699776c12b219b37081103d36e731b7a03c36101e3167cd53b590dfdddcfe51948c890d193b94484680722ed2d0211d157aae33ce635ba3b27fe39bfc93bca7790a3ff4ec7093b8140e81f146e3fac55ef61d8fc9e4c4037852b6516041b86d209782cff698e5306ee3de2766fd9ea993009c185ac1479d228f3310db8987ef86425bbd80ffa56b2181eaed8978b1ba6bec8e41998d446072d8d368f6ace31aac33d18511474935f31f5b3dfedb86e319ebed3841e16c3eaa78f041a09d7306435ddb1ac84b8e5a5cfd5c01a3ad3e34194c605f8a9207918a4c189dada692a88925b48eee718116cc2ce05b465c7a1ac824e6eff3e9e6fccdf21b72b0a5dfdf9c195591533c6ba5b8e799d23fe153702077720af6bc756ae2590c00deaf498964d455bae8dd34755bee77c505089c305c415ef6e5c639ef7e5"

def data14() -> String:
  "b2639cde8777c5f2623a008661c51e71a4b7090161a65e75b7672d93d789084009954282a65e4830b59ce9a7743b0a75cb356e850361543cb35a2f2d4e2959bfea518145b34cddb0ab3a9e97fb4fbd7c9f28bde57ea8188dd1d769aaa6b5712404ac5a7be89a96e057f986880e1c17434ebbd1379d5f2488536736ec3e51422c5578dbb23e7ecbc1e59219bbfe8d93b99e67d8d82622f52ba9c8818207efcf9bfa59d1ee144a8564439529bb480987a58c0e5a33f1d807b0eefe5435e7570c33de3646a365823f2578b4dba145d5e982c77c0224e08c5fc91748dbdeb5ed860b675ef6fbd7dae45a2436ed31cc0dc2dd12ba2390b302625a6ea5422698ce00795a195e91853a8f8aaf50e96e4e5400cf574e1bf3a0e7f153ada3bfcdb8d8e824c2340548f92a67fed5299fd138de28e0b1c3d60b54ddf5898317dcfba71122d62966e2df4f35775411db13505a8413b04991261cc6b08d5cf245ae3ff42c98667897a773436e779f383f1d46fd7677dcb547c1a74db2ecbbc1ec93e7d138a8ca07c6d011141f2a46ed94a2a180875825db3853f874142c11e79cbbfbeda57ba5b5a6d463841a7af0df82ebf8ef0ba1206dd261ad0cfb5e76076bce699e1004f59f4396e2352af1f9926b6f4b93888d613165e9a8c5485f8aa2679aa2c04e296634cfa5305d2968885ba9a733d9c519ee030423409299206b42e1f994e182c5c2"

def data15() -> String:
  "2264ebc8cc27e62567db8b08e83f5f9a4cc3e2bbce74152862b1f409729416b9f35d08548972d9f045b97b01e1a0ddb7519f1f42ddc9c57189b5f9d3d3e23e0c746f82c563551dbf5e0ea689930e853ae69490573075fc407212b93fa49f1a4fbcf27edfd5f5c3901344af490f5a2df56fd40f6c6cc7b4e75cfb45fb64b3a07dfa2a4f7665c36c0ff37c4cf889503110e959f7bc66d4526fb843466e4ff10f9de142575123c8d215f3c456302e9896ec4c2db2835a55936b19c2b66abfa1475ed3ac5d8011bcf07f04127cc77aa38ce45ba33bc5bfe7a24df818a877b6a98c37cf694651204fd4013b0b37913d5a86ca3169759e5b568b375aaba7ed8d01b8313f07e23599c8bce0ea686576ee5d22fc78fbb167d5adb8e7e16fbad2286f41043c7cdd43c9d2415a4a242758e940acb3123bb65298c09adcd1b8dad2acfa9bc7aff6da2dd3cc83cc496bf63485666787052eaf3fcc5c6c7e7ec2d0b2a6c6bff08005cbbd6694411d92021815c99391f8554d3ff5b0c7c6ed22659f90a61d66af794e4bc4cc509cecc6e87570873d3f3f5202418b46454e40309a0ffa4fbefb5ecdfcecf102abe87680471237310d1b2495dc959637c8c0972fda86cd5d07ce2ce5d03ed03737ef3f2d9aab46df904efb058ae015b8573745e0e7254157724ed829318fe9b6d65414149c110cadac5097251cbf459266410f988fc62dcc048c5a"

def data16() -> String:
  "952d9dbe77c479c7b07ac68da11f189560e7467aa013644b708d12af6d62136eed0105ab9913fb3db4f909bbc4f87f0d15f4e02a6128ecbe127b851aeb09965a15bdbd65e2be52122d03acbb484af4d34c0246a829c3a5b28b059b64c700e348f7ba21a92268c403fdca138c647a907dc9cac2f5b41b0acfb41f1998f38f335a214a937f422f0a416347f3f1dddb20d562437782fe0b954049a849ed6e12f315b1356d02f259882224870c0c7dfb688980982946a3b8ed89f93f38852700f3f850b830ee9bc115895f9092d197c5c77a3c30fa014fa23a4ee1b8c723bae113441fc79655c54cf6962f3f37c4c80aa3aaf622c457002d1206a8f882b805c5613880feec200ab6c68bff2b299f77fd51f8fbfdb862e506084030be697da8bf2b5d9c27f4dc8ac5751b9891fee9d321ea0548f731dd23bcd214e75aff251e7ed141897b7ebf9ee3c98113a433e8bcb9604318be3810e522db9689e23b3a0393e82363cf65add9128b015e7b04e893f30dc1c1bbe864bb776948561ea514c0139d43fdccf68555fc6da96acb534833d9ac07d468aaa615b50b0e9121afeba942cb4e6cd164835dc0469dbae0aead16a757f4e3da6062ba18cd3e424fc6fea0257f105fab2f22502b1a6f41cf1d8b87450d6e856e418c3dcf75626a1da6e04ed0fcc25b0426003d85b4a895d30750e387330bf9e41ac6f4022fe25d93de7dc8cda69a"

def data17() -> String:
  "ea5027465462d10106db110bfd7e91e7830ea36bc8c3a7400665d1ff74b345a485174e6269b6ec22f63a51b7641e2cbba45bef84339a0902d7babf4fedb38da9edcebec940df8f3cad6c60d8b7466e053be6cec228d36d920166c2d45ad62b6f867a9209dcc648c44413d6dc0badf30ffe9ec1d3bf37a3d412142ac7bf4aeebf71ad7dcb30017720e008b2b30043993ee319fe7e1757432b2dfa2ad676b36fbd678523c43617cbda3bb1c237d2994ecf919de577daad1468fb30ccf5a6fb7b52afefd79ec801ae28c8206cb800895a519f80a50ae9d234304aa4f6c7f09a0cfe46256a2c557b977799aa3090f1724073789f0d31d3b6637c194649c4b3c9db7c1689e5a09b0a9eea84cbd04c51621e8e9a449e5c6bfc0416da02a7be988dfb89ec57baeb5a008444e8423f0029eb9d2d44c22d12f9fe3c210a56b72d05fdfdd42c5ecb29359265947bc65c0eb55731e5b1f9d8080c256cdcec0d487a30ebdb4adcbb8242f929b88c6501cb6e163e1776c720bfa28cbb9d50903b70ee2065ee2fe14563b2f6314c5165bb473b8ce551fd2acc9e4ab8edc50e5b5122737be0a70f7054e16867d0ecb7b98eaf93edbc9f7d8efd7957ef4e39b30d7b4a94c54ae36e30f8a5f8f92bf9004507b744a7b527369027d42428ab306a4c32c96ffe56f0270e3b3a6e369b0206cdbeed7e3acc709f91bcd0c4c534365e547f2e385d98be85"

def data18() -> String:
  "78a64b3406707047778fda13f2ae30f61df3895e7f5f4c3114959ffb3b9266f2de9da27c9a192ff68726b1a5f6e0ca04b1ffcbf53aaca4219bb33829ca2791b082ab1e4db140cb46e6f2f076911e59b80b7b9dd49c1c05c8609d667ed4958990a927d39fc1fe41c99aa525810ef21c251182cae3f131bfd5b348f376348595089ce75ed70f1576c2fe6bf92899455f8d6125e0529247231a587f89f7f2f38771bd9b3862635a6cba76b2fd322c1e2bdfabba2c78d7802d41b28e9f274625a83e7fdb6f28ef862f72452d570fea64095adccbf12896efa427a4c4759c848f5792be82a8f4c1656e9ee73992ebe3080cd0d1cb2326f22d2b76fcc9f4822a12854281d14dd045ec8afefff570ec56ab016f6b45d5dee8c731c1aec664aab7960ae91cd2db7be97e694bdee70d89f2b129893cca5c1083e2c1984f5feb69e3ac07a0b492bef32213bad76a5f98315a44475adef04810994572c1d7afa5e0c69a46684f61993699b302cfc5f30c9f4ca888d9744f6815d748c723994332910bfd3efe7901089327145e9b502987872d553d8c1ac350bbfcaffd98aaa976eb9e8652bc56344620efd49d73891cbf9cc588e2ab11e7b54ff6e8b2f2e971d2e623c9d51c481bb71a6af06f6fff7a80eab3c942a5f5c6c98a14d48b9fc85b96afd1cbff511e1b53d877243070ede5afcc95c0b7b8a5b0e7b0df51d6e1916bf8e1d506633b"

def data19() -> String:
  "c5b77dd01a13b2929af247bd0bf63008071c69d0140dec4df4da65d97dc7994dc1d6e95b30c9d1069b57d0dd09494cbf17f9ed92bdb1370844c06fcc13a4bddf53dc9c4f0c52b295665e78e5c64d88f454215a42c12dfca09742f087e893eb6bad1eb86783a837c36f10cae3cb100ee268dc7e79a3051afd23c40d5ac4209d1c9846cdec658ecf7ee643c28f434d5b614787f428687827a95b7ca26f79097692d770789d16c6f1c420b03cf4c525d2d77d7a8ffdaf655ccd2baa46b7ada282e2297a9e82b7dfa2d4c22685fc39f5bba8a5cc7708f9ae0acefb37d476d44ae2e38d8a7acc530eaff8129f4f4f643825e5d1ddeec5a42a9fcb431f08c348fb8ee53c18fe617cdbc9ffe83c4d13dcef0a9e3e75f5a73f26d8a9d11df51104f1da534830d6e4556774f885c84b51dccf3be26632ee8a2c78a2dc6905780b99629004c5d927eb8d947b33d5ff9011bd90d6f62d5fe57f6b13a48f30d21df9420babbf4963a172be501fd74310bbf62f6e9d21d0977a02e4a13309d721f6432c13291d0a2a82f45f2dc79cfb97d279c6342c57d67ed65df2c91f2cfa8b4e3b5f742d64bb61ce8f9e3662711e659738bb74c79d6c885a2455fdab8cfd0ee5ee41dc38a2c28a2efb5a5c79caca62854ee5571f9e0caf7a11410aa333a35f8fd009c03a1d8204edc2f6520b14311ab122cab4d26fea97251be107cd23f2b062e83c596321"

def data20() -> String:
  "e96aec60f84765852cbef14c7192b56abf82647fce8a767c9f8ad75216e011727f6dcb3c21437e9119c75861962844b990dae651cbdf2dd1fa16ea0c9931136b614f7e6480100c534a5e179fc0c14a99f60c9df86a22234063b8895b1a9a7f9bda24b9401a29ece8df9f0a1da50cf4d6e7e7d49aa94227998126282e8c8cac00fb29f49938b443162821096f4f0bd73142c32d7116296d277cb231ad19f59dbe3f744fd5c8ab5579b9c6635ceb7f9d122dc9bbc18c4f2141180baf69e92ff2248bfec3301f92200096ed34a504aee651489265f1ce9297696affa57fc445fa9bf8b1fee81e6da9214c7048d6fe71aaeabf4c1484d1f398f16b0c6b1f10958108a007361fdb3a5d4c328fd249833b22265809d9c1ce9336f40bf0b4f37b447c519984312621dc7da4eca280caf6b7b223f26d4c07d75c95207522ae7a226505434f18304bc2080c6271240d4f105ef96e93d469cd271f7fb6d5611ce269d9f5548a773a88894fc174e24865008eab3b28cb9e64bb8908097de910f1c087044884597e2200c5509f654d1234b3f9a95f7d781238b16a066463c5c56f6878d3a356e06a9d307054e8abacdc6b8876aa691085df4d413d29b8584362afd88b388c1a12b3d4b4daeb4eb49a90c3bc7ecd253acbdff89c578bb04df4754d9455bb8e77907180d921056bf70ab242ce80bb9ba196a609c2125752052a4afad75391089e"

def data21() -> String:
  "b69c52a113575c4d0e07d017080d3b39a7fceca744ced0aded548d0e76fac2258392171125e42a8682c12253976be385bd9d6049b073cd6f9f59b62bb41b24391e9753b502023511e7af5c34617c19ac11ce53254f3cae2fb5cf73d8003bb2bade9a300acbeda86643610c50a4c42466f9c6df288bf7ee64a7b3d1aa83c6a6698b76a499564bbbbbc5a044c6124348559e08c60d2685e32f0640fa88b2806c7451bacee99fb33c7288de1ac6dd09df207b2317bc929bd54c9f20fcd3b9019db287e3f8679dd5bd946b87ecfeec70d3d8859241c19c0c44818291cb8cae63a49124fc29afce9373c404ae6c117ae68693e2a37b7dc3107a3b9df3e0de234b9ea5b760dcfb9a9b8c90ee577620287832ede78ba76920e1e856dc9a4bc447415ddc3d7733b1f6dd91607b1319ec653aa14954b08569c486ac1ba2e2e0371089a8c1be24ae15d8d6766881ff44976ca76d5242b7f69c46ea9881159cf466b344fdab56bdbcbffe51d2ad73cc23a4906cece164313cd2265abb31b4c05e1bf1ff639e07ed5318ec0fbc7ba5c562e63e2ee0758b66b483e3da367e349894fcd95d209a60a1f228aa1a384afe0a0f13c9d5512e9ee994a3df7443aaa8113473de3c18fb064a5956f2f52d80b603c39a14b371992cf2b4531a5cdc576328ea242f6805d80f4b1cfa0d54c79b973d3ad68eadd748b93ce94966b1b5aa0730a66e20e318fe"

def data22() -> String:
  "2b9d6177017d9af450c4774689a31d9d1560284d952b59734e42434e827a8d6cf55e0d5be91c6368961d687addba967ea43b93844a01548186c7b813a4acdae24560bb03db3714242bdc83a68badbd075fd5dc4270202ce7a32a176afd628ee96ca4f26fdf827165b467454f03d486710efc29f757bc93b0abdaf9b0c59d760d49f6ce6a3278119493a4b946909e74d65cf6b8445564f09a029ca4d46ef1998107decb9d305e67596ec5660a4cea160c68caa73938b2344928d45fc4d4a6550f29518d7c82644f64af7ee19766742b11be74744f333bf3950b7903ea67ddeac9f5050b141db58a43be77cd42e19b420ecd4472cf07b475b9b0cc09097ecd3a8e1c88e83595eda92cb94e8f63998fbb9d576ac93f02cd60e2041cd051c5627ea8aa3f1d0fe417520c6dcce3e7e457c43f75441fce13b1e142e9f43ab9d0bc99fd003c7a0b24c1eb5a155967e8bb44d6e8b40d8f9d63b4e8d55a71c2c1c2e6f22d8733c950ab809096b8c1d3164abab0ed85b553d8fa4c1c90ff4c1d401b193658a1842622ec204d6a9d064a7840d3edada41d166bec09438846579934f5a234d56d427b741336d2d81048c0f9b76cc13cf278baa0c889b8b4610f5fa7a957929753f4b20b72e73bf6af1de55fa6c7f44a064f070f963537940ad675d6d6126f174dc07ac1ffc4727859e9c814858c84a2882d0ad86ea98add0f725042cf9f591f"

def data23() -> String:
  "b70670d1725539ab630e53da13f08593d03270d1d57271804373ab39b8ca6f778008cc8589b3d88e4a39564bc0ede46c4569c18dfa4ccc809b1a42acedfab3bac7d398410698c969fb4eba9d424565be11e660a89c1d073bfa8d918dea649527accd39273d06dafeb5b85e9bfbec0811fc849938a4e6f9cb3c4ee388766145f7aa53e67d6855ef13dc0f94fbf9c48a2651d10fe7efb74979579dbfab0063646969dfe271c6b3c84b8837bec2a65e8ee027c1a38a03cbdc2276d8228e6fe3f1cd9adca26bc864d9c27acfeaa16877c9542e259f824c8893fa1dd197915cbd694f657504d1e5ab16a80bd2a0789eda27815f1efe25a011e241269b817adeaa857186a887d439c8f8e23e3ec89f7f2a335a311c8606e2e39fa38eb3ad97a82f6a962bcd14f5b552d249ad5d49844547c381d66a9775878ae07ea730532224c80d1def500be0921ea54fe7d177a88ad964ca9a84ce3647aa4a7e0b69605eb08569a73c517f50ee567e3693107536e60c4cc408b10b3db1711e28121a1237254a5ef3defa900143ec3d5ecc312c3f807bfda3241fa82a90c68435d4b701eaa4fe3771131cb8d271045f925ca49878b0daed86c1f36d0223fd5e19c0f676badcda51d9247ed718567f7245b0ed1434ef0152955ae3d86cb064294440610d0d0a8468fcc21e8615ea798589ee3701e92929a51887f3ce0f41b8afde22d8028f54cf88c3"

def data24() -> String:
  "600772e6f49e451e3eb79d3a9df823a3591b122c954aff8cd8cb3a664b187b0b4fe0babb37b216aa4a41f8b958ae64b32a93a55e956a010e31876ef0c9249176973edcf5f6bcfecf62e72f4326e16e5632a8a003bce9980dc75dab4898b5df9069ce40c6337d76a86b6e2a577e8964348bbb544e6d449df2692ac0c7e3e5a79573de754092a85645a0255bb84bac6bb2cd716dc58fb145f183bf677091c2ea98bfc479bd7655f8da8171f73a70a8d40fe2f97907c177db999886573235017ae48546daebb0e2b5e4f7abedd05ddbd2cc6351235ed5f4d68557269ddc4cf1fa09ae5ec8dc2a215421140656a5461117933a4ade1f29ae84e29e0261977676c7edfbb5897a86b4ce197f061c58e363e6153313c9b3938331aa31680f8a89a9785ecd502be6ef7ca5e124e4d16ccc877d9d5ecb748d1d9c6192e1502bfe33783add0bb0a5b3ae35d8c36e18b17d65ab566cb60e5b92f67ff9c0dd8fd35a090c82f6aa6bc1861c3123fe83897dcfc448505a1eae8face2320cec3aebcdfbeaab0ec9e883e6d4a28fbdb32c64e0310f9baae49e97ef1300e8ccd84c1595828e3f92987c88810eb6d41d08f40c241c8634d86ae56b9608dff775e5fbd89ee461f094e4318a5022cc34ed2b698ee71420462cb4d479e5b13298ee4833746f121bd328d361e2129b15d8a6a525ea3879a59fc557cb92458919948ff6f783645b2d197f67"

def data25() -> String:
  "23db201fed5d5ca7c240ffbc408b7687d438d8a76624dc6d15935c4e0841d5b30b28e353cfaf384bc169ef91c16bea6532617bf6891eb495123ea2a310c04f3dde1923b50d0a5a19d84cdb7564f49facdf6a1301b0b49adeb6caf1d996cbf4d55eb29e82a669a776c2998e3c86d88ed8fe0207361ac5198a4a27656ba86e183abf8819281a4f6004192086b44513c6d0fec58548f2426b179d8f7532e0c6f6081331d59f09c9a09ec83b91776e3abe84a8dc40ab678ccaa782bec339c25a0bd613354458590eeb1432f9f864f10a95235d04543e4b29df5138120e65e0287635fc48c2b90feb78aaabedf2c9609d5df8e39ceff9be0ab1934d129d3572e9a80e1c503259f87f9c62c16fca26f83cf3f0c67ae3a0758af7abeb2f17f5b10c18d5d675d256553799191035c351f7d9686daa3f4fa926962aa7cee6336d3ecacda41cf05a527739de5fc36ac1c5b449186c8f72361d64ff7c1e8f7893546e9d35e26875413cbbad5e3b847991bcdc690430598252ecd48ab3c5b6730653c484b894b7658d5c54999385d408fae2a7d1165f2c67f31b6f69806e586ebee5511adbe553f710119ee4c520c1dfb8b259152bfe7c90c8838a056b628b10b87ff4338d58b284cdef7b0e2202f4ee9ae692570f14a4ae9f1cd351e6e39e10a8081269b144327f40497be92c229f854264a3b8f4abf0ebe6a08983c8e6bd8889f06efd00fa"

def data26() -> String:
  "347e7bd153bd3df3993c249d9c8dafd4dbd92190857e0729e44df72fa22f039d20db958a33b541f2334cb93305bcd8211fb3f75d37f167fd0e06201189c27eeb84735da7bbbe93beff78a62676f181a325279b8e259386dd88637298fa8f3568670725b2c37cc8c42208f7ff9c8d1dcaef46bd9000a7b66939cdda36971d074c075414f6b9d85d15601973b026b4b1e070685c119837d315d262f9c9155554b9353b93c601fbb9eb844943c2dc78bfce49359eed662917850e512fcc098e7cb473ecb4beda445c7136faae637e01ba58e7603393eca487d24bf2c4356865e90081ad35762abc8bbbfb8f25dec6a8c2676b38f0d562004170bbe6cbcf687c4e82429cd65f162eb5fe0fc98aa08aabca03a9bb6e3a2bda3e7031cebaa11f8cb7548ffad97b09d25701d04d8f2106edad6cbb89839491167b8e929cdf3d7c973911588b38081acda3c148c9d1dcd761ac49638b6f7d5ec44eebe06726ed098e83e52df7acdb1d66437cab710255943896e32d93c8ab2af4806a022ff5d3a3f0295632462c5ba6f76eea8a98046431f8c6337cfd7e7a1ea500b7f8411e9ca134a44c2cc6631418615de86833c80099435dac5ed97f221d4095294ed33fbc3d66027fa6c2053bcb05e044fa3acaecdaeba800cd5235633390008c2d2ed5cf11dd2f55d3570223a7ecbf4693c9c84501e488f37afd22c95c5ac20877c5c5b29dcfaa93"

def data27() -> String:
  "e805c8f1061b78f2e8a31aeae632d6c27d873e1c76189b27a6faccbda95e6e51de517f4731b0b2253fdb480064ffc946b1d05165b11f82bbc477a1d9cfd83b6a0f3886e5634449d7091977525813b82a2628b00622a7f98f06d8808b4b03e57e79bb44dbbb639aaff0564b288592df69dc537e5ace8866c724d9384ee28a3b8edf44afbf53e0d0c30266a8c29ee78fa2535c5dee0ce78e296a42b244539b18669670011bafef55af3d4b9df5793eabd937da562d0ae4cbc1d85a8e6de8a8119591a9c786c26e684282d7b3cd06b75d2f8308680ca95c452bc14ddfee240f3b885f57c4a92376fc1306f7acdb9f6d769a0ac7e3a424551b253495556b86cb27703febe5e18d7f2ebc7d30b7894f9dfb80d61d3cc02b14164d3e05e5c93dd9b544a1e8dcbdceaa30c7fb0a5d99702351ae11dc36b704e50ee7210e3f797dcd656eff9137823804ecab1b0a82bc737d68b2296430c8e7299c207d16a7d1ddc93fa5d20f0e53a22db083c32291789b4352fee7b3956104541e3e8c27eb5b915c5957609060df99001c75eea8280b8cc5a2ac4817789993c306272436aecab64ae81ef00a82bc7f02304409bff5b0f9a913159a2df97289dfbefc572455f26015ea129d6c56b367579579e7136f9d9aab9e8044fd9d92090b5265dab525491f137ad36866acf4775eeb8ff17118d384e3a9fe3c762d7ab161a1aae9d48b17b33d75af"

def data28() -> String:
  "7e1277f20e43fe933e3d3a362a4b86a3863814de01c7a8268e720e546ada18f5813b56d9504f77da35887c3f5ab3cd70c074badf41346da9c4d149ef7ce00f4e86a441bd3a16a6394068b9652be7fe919c4a26c9791c19dd81521a0e24209ed04602c946bed0f636ef9e8cd4e1d1b1561f202d5dcfff0cb09ad9c1a63df1355025d62241cf72a38474853fd9ea056fbc4f016e589c11f2018a6990d57bd407a4c8afa1916c68aecaca2399588a693a8f39e35a26bd264250deae07ca39ecef68331afc8c024a04a3d3c7cab941cb0dd245e4731f648fbd64e4d16b374896ff90e89b0f2a129531cf2094b270fe43330ed929cbd9cd65dfa194215ca4fa5b50fb689de1ac12f505361e08fe6d03cad7b3a1ec9368fee8d97cb201ce26a84d0870ea9aa25e035a5e7289732a62ca00d6ca415d34b37b4a560aabd3ab2ce2380da3079239fd735d9c8477926b62da13c305c3bee7da8f3041665c00f46c9490d66380d0557c054b26835d2615aa1869aa87981526bffb58b23e54b1ef3d9c3f2fc3759fc6b67ed867a59e33462221f1d80b32989d641e4293582611fb13b64741c796d7bcbc5053025349b7fb556519ad32f38ac262d168db192d6fac73ee9504cd7b70dac0f766bf1ee1e624bcdbdc13d57fe2e3115ad85881f9e65b2a6f662d2aafa1bcc3b8ee394558a8a717402fc9334f4175fe9264081ed12a8a84d1f142f9"

def data29() -> String:
  "e4c030154bca7b634c57226320e08c5e5ab22fa517e35cda2d2c6809175efec3100c698730e1078b94c79d8bf347fe0f408f8c03ddda757622b19c32dc63db04f7f41064334955b5187f66adeecd8f443f2cc56aa5960bf4c624650a4fcfb7d6e4e2e2eb4d0baf505ac523630779d0ec8dabb09edba2a6a8930283b439e56a3fc2fa153f98106d14d0e3e10a1602df8059642f65a50093c62f6d5e71b76571f84f151a8db03476478faec2f8c7c2f569705cb416b8da4ec02911ab8fcb0251b2b18a6571be4d464955e4c20246bf362bbce91b878c7f0a3b2656e27fa6844515c86b21591898585a4b90ec2c0a798ba9717f68e3a49145c4e9ed7f84ccf4b2f7bfcf3f87d687d5972c2bbe20f1dd7651912b1df4ef4ef573e5b2ff931095ff9ad9e2ea63f792d12a094adcc7b2a5f6bc163388263f7d2d6cbe6f48f839106b78f59ed78809193da2946d70c13851798fd0e11482f50c519cbd661733874ccd3bc59823507fa8df3014683945843548dca1b2db2125f53ac711f6270254fb143e1538d18f9518443b11f0d75fc3bce761292062396bac5a9f8496e24b97900c6f06fd70d51cb3e8e9498b54e8cc00944d30b725d543c3d3ce0c6ed4b4c9e54d0730dd2c6617a891c84d6707adf7546e7b1705919a7c5f67594e884a2f885687fa3ce4404ee4ac6fcc59907708f8514671597132467cb63ab34dc5a08829c313a3"

def data30() -> String:
  "de172246cb9c89d192d570d2cb8aec2418396a4b73702be5ef9a85a0d324f1e55e6ee0b6a255bd147d091a89b9b10e8a05e184aef4d1bb5c8c1d9e6f96082063638ed51365a440be3ddbc676f6d96eadf81864d8be76c6d140eecdb02e748367f3947b4588902e7070a2db15cd88c1986086101692bec213772f2c4383a66dd79f5a58d40b47eb371f0471acbba90a90a96c4f91071d18dde61c7120bea043282b6bdeddafb4c8d90f80fdcecb6aa7a3591d1cf7f00e7985da9aa74d62959791044ee887c3799dd8b2d3f3c947dc96774a476ec8ea6469f82f192301f1a6065829f6b0b5154b9614e31340e2d1c279aef0db85fda192e6457a2aa5524e2db93d0c0e940d779b9d1c5ae27709c9c7405d78738a9ceb7b346f953049b5ccb50a9d103764f30a1d9f8b5810011fc9f202edbab5d98b66cd77c5c9dd6ccdab366d1f4cc71ca0d60ec919d3bd902c4546cd4f96956c1708ab3c127fa12947efa8598c31959d6de88de3eff772ae8113fc824acae0497af62f9308253cfd650baba0275cb4b728fee975c88b258c1c23080a28a7f7f854d73aaa02070145d60a07e9d1b5d422442e8dc689f82d82617b688d117e07c737c2a045270d46293fcd6301452e5c4d3814f7e0e23c9951b45b9f9c1b77727ed21a7ba5cced514b822d3c009b0b7d1bca23e665a45675e217abfddedf2668e07c5cfb6e91f7c69e19ac543157"

def data31() -> String:
  "01a85f7c92052eb3c6eb45c83fd43b6e34c33647a9eabd3ab495c20a766342427bc0f833ed810a8f5e3787f738a3288b96c08e40a95a2a74e43e4382d4d417d2b65f6de0b9ff9c66b8ab2a62d9da1b50ab7d31e910ee2a663d5fb431c043708f6a91b9efb4b578187fd7e97beb68e4f8df5ad3d34cb3c6fddcabf7ab0bed11f9517a6fffd578a7c0956607cc566b9c53ae12ed8f554cf5bd565a7645648c7911ff11d1905a03bfc9866c00c4859927f88ad74912158cacb29ac2aa2d7071d5249b001ed5ba2706f15c6f8b34543adabb3c7b71beb959f2f8ddeead91d6ed8565068fbc740dbdcdcb938cd7af26634d366292366528ceaf1ac3213f14d260e37d6ce6b37b5187b784d838dfc58d9e72e443ac5f4c45d4bcf40c109e776a2c272426a4adb6acd2b0137d06248a4d41db1e2da7157d3145ad17f2f6199bc2a18c7d619944787217f3f2c08144582ba1219882e8b3469cdbc6018703b2315c1e7db927b9458f1eb4716de99c6552ef8e3aea9743028cc607b4a721a883d59d8b2bd01bd9f573003b9b45ecd1658bd3f7022971de07026d3de8d79112ca9ebb8836bea90d3bcc7525a00679c809bd1f00fb4edf2b7a052a184af7f1442a311c990328a62f3753baec45845b73841ad6a033a1e893acaf90353af101f5357ed37962e441a609ba5d6ff9576d55dab1a0e16383a7ad240a797962f96344809fd9cf4134"

def data32() -> String:
  "f7353a870b4cee65a2a6647e889d2bacba9d8a02848da5985cea035c516f53efeacc98f04ac62a3883686053cf6d1eb92df2029b2f126f7739ef07582d56ef0ab2923af860a6eafdcae06f78d846cd1d9ae8d8a5de4c992e058f47c5afc67fe7776e2f803d8629736503237fc90c9801a3295be90ae6962c8ceaa4b8d6da7217dda33902059342df5aee885f8a741b5bdf34f3f6b7d7a6aaa9088c5bada0a06945f11f212194d74382b5017268cec0c3f7e563541d028492bff325242eb0a44454799f06a0c3aa2b8082a52c9d53adb65d5acae3858c27cbca023160b2be930f6347d8a66182570495176bf6d8d5de4029d725d315355a82a5b5bc5746083572e312c013c8c353e401abcae55c5ce330fb1fc63ba277094b731e7f085963f95698c635cf52fb4452f715d612f676515ef022aee9cdcc4700fe18b2a6f80c46bba3a85f176c9cd2f4c6d83620539e791a74fc7a49bc869ab4e58b660208abc905bb3923fe2313a11058d79e94f9c941b190458aa1dcffbedf2bb50b9e67c10e15311028df9b0ca4171f0f14ee8355b5509580c47b9bec095efcb6363ed77373e0f28d89ee73656b41ca4f4f1bef1d9a131204b990bf6b5c1d26f88e516d40a117495d1f72335162d1451b2b1604a8583c955964527a5f152661b957425210f26d645ea40649824c89dae2a623159c48fd94e48e8629910f90d7bb78efc3cb2cfa"

def data33() -> String:
  "2e48b52bff51f764c3f8d0738d20be834de6dc36c53c1673b174fa003c908044f5e7c7d811d8e378dd44e9ecca79bded953cf482faa94665930831f83dcfca94e457ea75ee345c7694cbceaf4b40d73946c4343e1d74f1b96083c9db1003bc9f81860b8a0d0348c1b7ec5baba134a617fe76eeb437d7a5a39aca1b3d961f0c01f9000c1d84d5a86935703602ec83e603d345f3e9ad91691b12fce0052e12e960ed8f34439e1ef2976294d03c8f0ef5fab9976f9391c5a5e912b2f053e4d5ed3a1498f9f1facc0fa761f206e4758502c7dcd4efce68e791211196df7eaddf9415e4293f251366495fc428970213efb616b2a5f29fd0e248b3c96d9d12e682dd59adf2aa0b9214877002ca1e196a9734df010312974a7131ba70a07926e99bbcedfbb208c878869816e8fadbed9d17869e7aca7859f8442eb8b45d5455b1ec3e32673e5169210f61cbc084db46cb68a262b3e02c65dd54b0614d542dffe3506b2d466a44ce86b6cdffeb2c83517e8e1e825785e30fc8c205e6e6a9417468c1c4d612c738720507bd9e2077355da9ac8ddf47c2ccdded7610c6a90a269c984cb9490fe3763995a00e9e128b75f98e0caffc09ca41c417d3aea955f49aef1cc7c4abf11b8cde3619e54566867debf69c294bd4e1a9cf58f688b01b28cde4ef18d92ad43fbb4b3cc561f50323f3802481911f1bc1147a748f829f50cbfde942765cb1"

def data34() -> String:
  "53378dbd73f07d6b08ddedab18b7dcae953351ddbbe9157425587b14d0c98d9b8894400e66ccf8adf93d4bfdc72ec08a4f53a17feb8cad9e7fe84d112dcf9a334f39b816dce13de9bc77ddfe5769971d9ca212caf4246918f0c3c6271f9b873edcb4354679feeac24fb1b54b1714d9d16b64af5319d43e0b6c21901196b0e15636be085296db50484b64c5485faebd9e6d92674365a5bfb29420ad93c3911b777e2eba78e229d133ab1d04f4b8d15c9fdd7aa31ef64408be928f9f74d353f75af1c10a3afa3c45b6ccb5cf6b2568960e453714079e60caf844dcd18485a43aaf67a601ae0020b60dc753309434c613873a2e6da431c71a6d84132e763b1bca49040116b7a3f72d60ce2befba83053dc62e631f59c2f1cfaa50fa48e1599a97a5ab2a3b3a4449b258996ff7e9138233c2128e8134fca7b7ee63c6558614725e5a07df93b2879cd8450e2ab5e8cb3fefd52ae1bddf0feedb3eda0fd28db8e20be4092825761ac2d5dc63f70789bb3d403856a98fe087a6041c3757d82d382725b5ea2604f1b82b866cf5f7e663a25fd65cbf532698f1262120265cdee48a0b8f8753b58c6309fc7bd7d4516c47029ff65276ba3045d493da3db7aa82e9e391659c146a80d6ee0ca33b98fa70ad2a05014423340dc6790b75107e8f36b8cd2cee2fda4b70e4b73716bd23921b2ce5bef16e2a980c8d83b7541f28b96cb0adf7d9d6"

def data35() -> String:
  "9b6cb098c9c9b907e3bb57472d62e09f7de68413e962ae5d50f5205efd239644b053327fc495b0bf88c254e46aee2fce6ecc097488e6f95ad7a033973d5cbb5281654bee16a68456b77195d727f2d69447a8ec1469f9db17653f5cad287efd91a109483cd73b9be4ffc9c13c81331dcfed2b91a1297362138afd42e8e9ba4f7201a4b80e3d97c63cf77305b084c9f53c15ee3c85ba129a59aa1766026f9319d098ad0d3a7db573dac46badc03c5e8cfe5350d6dcf5fefa27ca848e5410c714819f18127b8f9db0c7ad38a9defc3f1bf2898afd8f04d17c56f3aa9879e718ee23711bcd3b99a1ea4199ed61c562d8811eaed3c1a766e5f0c655c1fd4976b93f03e3a58b266dd66cfd30e3fddb01e2592f915608ea929fe66cd46f7081791ca4698a8f6a84fecab1ab7b26a2706158dd5f05a1de4ceafdefe70d3ef350a4cc43e52b67981e83f0dab895a1ea7cee7e21ea8501c971b0bee7d76340dbe01dd917e8b9d7380e801fe3e350d5efe024901af324b5814568372ad41bfc4aadc4ff60993503630da7f4b75ce78cd2746224bb7e544d906d7e8a35ed6460d144cc3d68f64023626352984476335265884c95ea876e25a79a1191969459b87b6cff023162657d586e02928278d4f915a4a4a12fc946722e9500588e3ce43ab5afcfdec7518779c8cd8f841f5db3ca8454031328be6378262aa59f129963d47804eded0839"

def data36() -> String:
  "45e4badcb7798b71b3c815a64b1395878aaa950ea66e5e81e942bba3d560ac0491cd2919611a426368ace349c1238ee4ca55d10a4d2f15080ed768d33eba13e2b4bb518c65bcfcad01f20942b149054fe635431ccf62c7341b4299c887f7f6d2809cadf95ca55d70f76e00853840c7478768f232da1cf2d8dfe55c132724a1e968cd385c142c51f4d755744f2c68ecc548119d69d54c5a5509364cf81b27af6b4f8e1f8c30c249d64f8341bfafd39ae1b6e25aa9b25f47590304531b98da4343e15a9ff4d7e32935d628b2562e5c1bc8687ecbb9965adcd28c21ee71361f790431843efa09b478f1f85643fe39a68d22a5da49a7a65532bf88b1d4af85081e6ac964d028776bb6e71bed3a16e13f15a0b007df7ce535f6aa9b464b44ccdd92306d9919009d36d0dcf0d8711ee61e2e8b74d7de0af76718567d084dca27980ae1831275e3f97fa08f5680cf63cfe02a6ee82456b3f98a54793205955d07c873d16e987c4d344fdd9dc38c36133ccd9ec77fcf07750be3c548c7bbb82b5f003d8fb0cf418257528cb5b6b8dfeef4d1aa070b645305627d1abc2889f216f9e3b8502c91208ffeda736b4c8bd457fd0c0b79d89f7957b665cd9705007e9606a673240e809f7ec82abd92c0dfba2347e03f21d3cf5d42c91f42dc42616b5f9dd55c51d97df265f3b8ff9b02a5098f67f385adcaca28dd49b1f839f37d827f662f03e3"

def data37() -> String:
  "1bcb21b3f9751c709d00d28b2b0fc02fca2d840a1aa32fdc41a9e1eb783919b0ce10266e54911c2b3f2390eaf93b169810aff802066d375c7c4deda6cf52ee8c161ed690b1b6e51bb496babbe7b8f217b2772418a5520fc337936b2dc685c25f149208deeb435077ea30dfa3333cd9e4abc3e7fa2e6f8a8f0130ae74c5ba283db13541e1ab5fbad1c7fe9862b3478c7fc1b1ab3de375825c942bc79cb0db34da85a07b0bdd68fefd909cf5059cf6e2c6deacf60d23d23363cbd59ff88b474d784bc3590b7a7d2b391ee92d0a5766ab2f15a7af8fcf796230dcf748b86153984833881134f9a9088cdb9805dd84e111751c48dc45c76c8cafcea529274dc2f99a791755cd80227631dc5505f0b51ad21db118845b39da4ad987e194525f62367f3a01550c7a023a511020a899ba61d651b0f486a86f7f15fbe3d78dbf8d5a15b18eac1dd480a336ac1423ae01e1e84a49e29aec2dd3401c8e5aaf93e6f342a0cfbad4c9223acaec09da0ae2bd4a6a4b2b5d0105a2242a36565323f272a55d4c085e156e65f177db4e73b60569744932c166fe2bc540ec066954ce4f7fc3976a4c7aadeacb2214cc22c3f4d13c20709d96b931230b29e6153f89017f93c14d88ae6d7af377a01a05bbbf5a531ad6eda2c6b8b3ccf6712b91e404fa1cbb169579435ecae54023ccae6ab428e0927592d9091d16cab16019a5006192780f1de6cb1e"

def data38() -> String:
  "b549253b269c087bd7fce59df03a5b4e03bd27e81cafc3455e7fb0da2028ec71af6ef1b5ee0f2e6a3aaa303afefdbeccacd61fca968661e6e0ff79ce6e66e0315ef8176df317d032789ba610c1086fd45872a3f7ff9012575c2f3cfa23666596e4221c123baf8878bac10f978f4c36609db73e04f5e7845e838bc0fd48c2f207ca1314f57a72b165856b6d6d709747ef732b9db939951b52bf7672506073a64fa63b175bdf9fd9443f9badc84920c7e9f1ce857d595747ac5b38dbe9731a3f3562d13997f38d368b6b78fc59f9854355908756ee0985735f5c61d4517546e1c77b3154105413869c214ec34fbf702cce51f9bf046a9f98f6b9f67d07ba6aef1990794ec2c7c3da76bd4202dc69004d418937a9529c7e928b472cf7d22dab6efcdd33509da4630af1af4120b4febb59dfe7e3d8c563d941bbeb983f4ab024aaec862e620d6ca07eb9f5646028f045ab0a028d39693852a82e7ea105db7e0101a55cdb51ca564eaed1c3078ef477ff73f2dc0ba887054791896c0a111eb28eca93188da1c04f363e8eef42d1f86586530a777916f019e33cb4122ea469591ec4a7ce20204c36230ad2aa727f00d81c4706d80f38c9c2f673b6e7ca3eda5dfc977d30e7855943af585019d050fbe20c04e17d254ecae3d4b3dbeadfcfbc7ed6163b86a16c0a73412844d3c08140a3b2b7a462d4149219109a1db06b030f3ee24377"

def data39() -> String:
  "bd2d7bbb53dece3887f2793ddc85ab968bdd45700db7b44c617aa84fcb883ea18a28fdb60333e53ac34fbfcbf8bfb46528bd167f438bdbd54e0b43d752296b368f48df59f69c5b0b9d10e1edd594bbc9e96546d3c971a4b98ca9822a01de5c3b42116c43c5c0fb37cb6dbde683edd7f14194fdf1278d9b949cf40c44476debf104a1b1da72ad71920b03db218dd73e2dd7b8c461a2fada6e01be0843f15e52c44055768bf0474331f13181f72cd32ee3738c7bc03f52099b53a7fa463d42bad92e9b80ffe838e020fe0ccc0255ad144bd649e512f79153f114f59b0f5c6fb465b3f605f370c42c9210809b506a936e576011f3f71557954ef81499f9c40bb160e3b98807f436b15bc0c16f159f698feca7d7f479cff5caa1d72de9207bdc3922ab7325a34bfd8ce8338fccfc92a85594c9a1b5e77d2cac4fd20c935226fe9de1a7e6b67b3f8d929888be509ca3e721b83ac8861c46ca58c327e09f9aceb70b6066881aeeb3bde2121ebc941903fc9a8e93917e0b3701036c9037fba7367fb4d84d468a5fa65a3002d3eceb836bfb5beeff007129f30ef1fca3634a19ac577d24cb60bd7ddea58a194c884389a116e81f056092d69215b5c6c722be3fbfc968747bc94080548b5666f4f1a27e04098402357115015f07d47bfc64574e471c8387b748c42142ed0c873a6645ead6f4392cb5789cda6392610f4d71b38e71e22648"

def data40() -> String:
  "80d3a05f34b51ec840ea08e596dbe11ea2df34f21d1fe25b66eb7fd5697b0bacbe983b4501fd7e139163211ac6504a2f3b4d9e3ce7334191d2e847644947b0ef2a7cb01ffe40df33c36ca54ecaaed4209d3a918554e611ce6b485981f0b338e7da37ece77a8932f5ab6bdf56119b44f1dc78265f4a6ed6cadf3c2378214f203a4d1c79b46340c9519c251cfedb994ac8b246fc8c897fc3ee67e42c60d80cc6f6ce824347817291a8409180a9a90b1c9140905cceab878079548e4b25c7d061f3723a98f4c9774cb20380b9fc9226a535baaf6651e973bee3131f868472180215f9e4804a77904a2ba8c983affe2a67175e8a3d2881fc335096878537367abb5d2a099a325d8ff11a506c073390da8130a842966c567f9ce8053607b649d22e73549171fec3a66a7774e99aaab9ff63df85737a0ad24c7b5c1c9f8a85467ef0d72477b4dd9c2e594701aff7666b43883e8ec5d4329f6bfe2c1e3bea33372367aae7296fb20e1b4d282b58c794d38c113b54b6c35ce66ddaa57527eac35e4697caa711b3cdd544660b78d2962f9673ba5189358424e06b73648f76d4efb08bf324ebbd302b19828f02a575ad3fbd56b45316cce28d4ec7e2c35eb75867b4cd60feeb4190e70bc16f34816e7d442aea8a767045b2bfd573e6ddde613cbb9aa1181993cd452f2df154eef981066b7ef5bb3ef79fb2066450f4e53553bad074a453d9"

def data41() -> String:
  "4c15bfcf2c1315fd99545c6029090abb529bde924782d92c4b333877044d8d2e00619db02a1e66292730bfc9e29c50181c6d96d7fed31157726ffa073ce937798b79a7d5006a55b77afe41345f81c59c7deb2f2ebf2c8bf4d9efd8e40eead8130d7cdda63c7cbb53f29a39b67dac7b64a59cc4fe1349ea53d1f211360c73a39420922956ab0b4d47a2cb2a9947d9fe1fd6b83a29f584f936aca3e1cbcd3440696e80a2b076f3adad450b6213b753f705895bc07a0f977dc0dccf0676540856c4583bf608fa0a1b07e9e1dcd5deef8ab1ad3f3a104471dad8181993b0e8f987c2051a256efb0db2371c7454a2919975c22910b34079347fe8e83587d4487a2070980af1d96b03635b73586b9278169c994468d4274c90363a3d5bd4608b23b8251137df0f4b12377ce8150a9318dd1757ba1b9833f7703f3859b4c3435969ec66eb39112d975bbae0ab0b956f66953290faf3b314fbcbe5e4be21d1feed703cdeb313e0044ef6eff850a9b447be1db2fd82cf4dca106c8ec9ee87f79bedbbf38bf7158d7dd5226ab7047d280868804979a37abe79982dae34b58bfef29224a3b7931beaa0de5de8fb99b99ed709563148579a58a952bac6f0685c81d90c7c71ce7574959f957cdb8a6032b191f408e8da9e16461f34e25a07bb874223c13e7a48c9644289ec9ebbc36bea1b9bbbdd8302a7a512e14348be3f884520b9b5ea9f39"

def data42() -> String:
  "04657f790302ebdc2cf5a04740af378753fad9ef7951b5a0974638654aa98ea70ab3e98c9ccb6e0f5f0f08a9a4282b3294d8a7a1248e917eeca79a786eef8a3598e97321cbfdf9aeb02b00b27885d3fc5fddddb92491350f7d1ae82af95608cdb772513ebba204fb1a4f9f9c2a0753610e7c26fcd7228dfce23dedfc7275bb1535ec97099328443f0aa654ec00a9c4ef6bd620358eac16f5169a9669df05b23097bffb3f32ff36cedd31f92385c5f82f9bb96cacb368794819534ecd8888fa2f44b3a6e5edd4d668bf589f2b1ea85919894f8e07ed13e657ff14b61bd9c5502d7773f1b5609ba03e39a267abc4d6f3c229dfbb16049d8b0462c1ab1bd9081b64de1eeb047f61f3e766252fed3a4fbd8fc1900096b700641d82a6e996f13daf1738ef183b8f4f1b177c0409cf4915b5e350954fe2556eff7e0b42a7cb5b32ffbd5b324f73a0c9700d19644408dafdb95a554f4a1b7b17e539615b7f6abdbad54ae90b89b5334f6c109143525df5c7b67072d0649775de22bbe88972fb75d99925d71671f9c615b8f56b6b1be0029ea59b9b686cd7699a4cabaff5f5cee355e7d07fc4bf30962c26c2bf3b0a0aaf94a2a37aa7cf9169ea39c72870cd62f2ee2644c09e5b8d50360cc1d708c988b9e56daf19f5d193c5e91150bd9631daf64e1e7040d46d4be8e4ab66efdb989ed9792bae63520771de6ba41ecdec98139d3c52a5"

def data43() -> String:
  "227517a6b9d1d407fa20a7acea758b6ebf0e2c9e5f737e73ead1ae5fa375f3cbb671b60421648f2de1804549b7f65b1c391401af7d802604365dff1c6a7a2a68234ff2754bed951cb254e0b774fe7803469a083984560e770482039be9b11b1ce994cd6d1d272100a0d681cfb4e3836d1d883c2fea633439e457728ab913949872300ce7b643e45efdc722abee4d3b538089344a23ec26b5a56aa10c644c64ed450dd3d275b9b211e75586654209472a587db76ad926af838b4ba386954678929cc4979af2e8a321ceb37b66f91c0b735814c0f44a21a5b0d78e57e5bc8be1c06fcb3719f1da167779594574d6fe5e89fda89c9b2296387ee54f31966d63c2b328723fdca1fe499ad3f515ff3fd12d8756eab8d55f1c1cf42a42c853be51f7189981b42d9f8404bbab58b28c8f3cd4bb667dd4425585f83af07ec407444789ca744f89e59c7a455e92e2c6bf74602132bd2004055c741d7a898c2ac78a3b2630b273d8c9e1aab737f8973abbb8986a82b0342449634d0ca6ee34e756905b02f8f67f05b6c995cdf6499e6204148a33b047a9d1ede664f4f36b5071f6e9731aaf480b26a5446ca31b262bf61299d076ebc9e1eb114135ad48e6e869d729b4bf3d1f1cd6db1dd15acee8501665ed3d6980f9e017f208fabe82cf9466a6f1433a083d2b3a1594bc288b740b4fba5509f0a475ee9d3bf4b8fa458f58937eed25069f"

def data44() -> String:
  "8212488afb3a889b5c2aadfdaba639a0a2d3adf1427925b0b48c75f084b510eaad3b62097b1f12a52db65970824f350a78fc34723a399257de9ae7d7db54f65539ceb4427dd4e22dd44a841bb92296eb77da4d46ebab707bae57a05956db032f27f07466466b1f3766a704657792b0eda87b5476da707634123878d842bb1f0ccd35771ae1d7c3e202c94b6941512def72b69b875f99f08f6d6ddbdae01aaf235680d1ff471a56731646a7036980a08ea395a870080c0e77412bb769c59ccfe2e7ef303e0431a9ea7b1aa4627721aa2b2706800fd9d1e56df0b496a9fc76f2f06ccc186bc76cb86ed034aff5f17b5a7b96d3384bf78cbb35acae5adf7580fe61ebaac1be22d76d126d0d76862d1664498dc7cb7ca9bf666cfac9bc27ec4a9a9faa89453f522cb1f0b29d35590663050d86a9c379e5b3d47bc68360fabb5e6a33db1093e36c7cf0edac2b539d7cf676f9af2bebdd1218a67fffd2c73986498dfedbd113d9241968e1851803823e6794d4f37a34d5661a90e3bd8f97e66257d6936e1f2bf88e7ec75faaba43e1d031329f6cae98762bc1bb0d3f8d5e7671c84ba575f735d197a3f11817fc9512104d45d0dbfe9fdc3e631a1fe75896dba897b2b5ea8d7c82250115c3608bb388911d9fd5f80aaed516b4fafb1e2ae48bb25a13e46478cd3606bdd5cbc12bdad31b5d4cb57f9f2b60e9f976fc7f3b4352413064aa"

def data45() -> String:
  "e3c58d31991fbdb0660e6598f219fb2ff243723db81d3ca3ba1311242a4c1ff6c3e0cedd5945da7094623c9a1cc7ce3b9dc712d635d9d3fe80dcbd60863949982934005d17d77cd13ffc8640e0b7c55e2ed6d6e9cad39bec1feedc8436587a8c920b58a4ee9c48efe1529d901bf005e759193f32e3db0305da7d0d973b28a2d34f219d4cf537e58c5832dd2a34a26ad47dbbfe007e9c6295235ef7d7835674b003381e1a8a7147ff4d8f346f14712f58686ee1a4e2084ab4b6b7ced7540c2e3db1a866f45dc7f3f7d6e383b96783310331124a6ff9960271a5dd075d6e3bf2f6f3a82db62d8c1329480aa4be11aed824d80301c6e6961300720a4ba68aa10071848074c9932a3fd338c32d7d4537b195e4074ed985236cb6d2b97cbba75ff6ca79a73d3def25998f6d7e2a45aefd84a1760e0a078d5cbc3c51ae5d1c3adfd97754d5e684f81f2f8d58f91ccd1305b7a758b142f23242ff1fdab6d10cf69757fcd3e720785f4cb4147ceebe3ca5efcf25dd73917e3d338d3640dbf7a44a13075d1b9673e0e4ace871069428e5e420115cd74b4032eb7f6d7f98634937d2f53725ecf4889ab1e7771ebbe153f0edb750f50a81b59c891b4f61914e647f4fe0daf43146e1838a66206e7b6e31a1f61b6373ab9f2d2c0f6c33ad1804aa4cff291b001b233d91f6f18a982f330299ab4f51b07b3fc04a1bf3163356f3301881a245da"

def data46() -> String:
  "668f876b34b6bd198ecee3908c397cfc619d3d372b4c34c5929a53009610554ce62017561ff1fb58b7c3f2c0b5a0e5b9e5ba48dbf98e6fb22aa3755d1faba1e3c23324357400e92596809008a8c64423399440cf9440d5aedfae81ab5184015ad06469d10ad1e48aa952c525ac20de46b44e3bea6afa4ced3badb2d4976b83f50eda4738bb8a4a650f20128315390620734bf477a89e9a93488fe83331b5731b608d5dca2426173d96abef420db77e1863af6ebd58aafc8b7fb36af38cd0f36e9140a104bfd1d348871879d26d2a8609a0f1baa1cb55d40317e44b9385096441c3a5fce5b1c7aa3fc2f74cab42cbc1034a5b561f55b9341bafaf548933e91a34104bb95f23a7fb4353d909f12bfc4cf2657385ad9afb217476f3983fad993f4b5a6acbc58d957f0985dadfc13e1330e72d9215a4012a2bbb4b581427e9a5144c1a91e29b6abb1ac317d4313c919525a7496acbe4b9df6c0cbbef587e1b9aebcbcfbb01720c70ee11b978e3b1f2bf0a12f18f15ef1f96663c0fa7d14075ed2d2dd993201c62dd0c1402b0d5935f1fb040ed37352c69f92b6f49a2b4043e427624d7feb7f9aa27154593416988e8a0ae8d54debd21fac5e2aaf67f57190ab52e97d8fae3837340d90bbec77a94f2dd2ea92d36095afb5e3dd31e43c773cc04c7cb6d893cdfce0390aad7e048f78040938cdf7d1443f8fdce052c48a02114a6507b"

def data47() -> String:
  "c2dc1086ce1842d9b1e7df42fbfdebb424cd6badc66c5378528078f54317f8cb1c0e4beb756f227f2734a9651c907b14c574608dc9f63d65847f62b2ba8be28437e5744b2bf1778b68a9d7c7e271b2d6999f8bd06a884d9548f831b3626ec069801bf524d7d2bb622d5c33ee3999711556937a8a034642548760c7177b69e251ab17e449eaf032876c8f8cf71af52b5eb7b4f0eb9f7f397706223a70aa3e2539ab38df9362ccb7929a55ac314c54e78a752e5139f02b6682ead0ed58a47c8068a72658490783ea4304d508d35451c5857bf7fe65e644f5dcc198d05b3f6de4b8751c7292628ec3048b30baf2d37cafe04526230efdf5f2b88a04cedd0f7dbd617f2ed40a370145381fb4f55daf3adc03a458164a9d71f6bd4161ebbd7e6a3278b447780bc8301339ec40eab4f320e47fe4fd2a14ee6da1434934237ec505750c56d7a83c9f044ac15c68be1eb9bb99d057f53ec810ccbd8dbce2bb90653356cc1a16f6e6b051c3137e3a5b1eccb2f8d9519b44912a091644166b195699e1e08f805ea441a8adb2b561649fd4a4d54b1923e18505f341279e9b99035135a59934ede27af5f8ff3c0d0229cae8b8399885699f21dc31874cc6d446a82be9a8b4588bf6db780ca1ee58e4094dec81e3495b68de68cd1c8ccda7b2de96c58bcd42f530f150e1da1b9fcd40946b362ebe3d00a1e47c7b12aa232e353dab9a79fdbb9e"

def data48() -> String:
  "66c2845e31ef5639cd81b9ea3238db24384df7a04bef9a7a22228f423514d4f6034fe5773284ddbbd05295b797c8b5610c0488e9abf780d3ea7a988cdd525362b95f7a17787c70f02710318ce1875845607df663e0a594b2233fc0d927993f206d8ee00c840a37318cd98d710a485c2579604823b8469ce18c6e96185fd1ac8cbb0a9a3a71d7fe24659b052ef93beea419d42305572db77cae06b6f1ce8076beefa08c02955ab97dc0084b69b833020bc655f9645849e5bd5051f4a73e6e340dfe7a90aace40efbf0049eb8f78512157539a9ca31fac68c44e90640336ca43b1d950cfeb300c7f4e7460eee2619a61781321590ea095f3f6c4db4a71e15c20d80a32b07f713f9d8fbef55ef467558fa23db1cbf0cc37b7e2fbcd351913c5a0222a80a9500bd2856980af6b48de825fd15da11023f4b2ec641481be76f66c44ce693a5b5a9500a85f733f36f007a4ba644c51e13ab20e2e4f1fe2b422a4bf5416f45a690d5385e6512d319d5416a8a7cddb7bd15057cdb498a2e1e58e48faf086b991709519b9c6aed5539197e48a6098f2fbe335e5882593b88d68dd33db155d2afdb739cb5c07f052ab67a773e9af8e08700a382cc0e74f120844806a79e1951ed2ad56f01e8ac559d53fa16a418d396066bf1c3809c903f871763379f7538733360e1331af3bce70ac9bf34b139a66bc0b4cc6880b2c9a8b3022c274aac67f"

def data49() -> String:
  "84e7c82c3dd25d149fc9b7274eb2e17032fec6c8cf12c4d1defc4338ba4718d21e69206663efc3bf83f641795b42701caa431c90bb2e7561bbf0fa76f94497f8dbd067f2a67adc3b32d75aa00f0f6059a75716fd89ca7e91a2ab61b566326be61fb7856917e9e40df7a94f354c8a1d3335dd7ec72f99b8b7c66dc0cbb21a73b1769eb52b30aec3fd2b12acab6581ff3f2931a00f566ceb5773245d2ea498311f897dae73c4f075e2b797491e4b3b3da0609dd7f6a088525fb50dcf9e6a51121bb623f94894800f5244c5009f95ef22faab46c8dbd612860e4745db91d07d41e8c9d49427d08e3626209a7c234cadf0e8174ab77689f4b495c3c66919f6ec9b58e686207eb7487f818ba1e0de7f6bc94ee3cf0a3009c7f0b031a55fc8655928e51c0829c1adda3fe5d8aa525aa2f3007df84fbae42cc5b23ac4fb5513fe826e4e5bd992105add0681ad49384d4813080e8154135892fc89a5de07c76b870dfd89b4b8f025ee858750aaac3c505e82f6a63fb51e67618ac19460523d2fbce676414a1c7b32490cbb7b81135fd53d9955f32cc3f9fa79af2abb9ae95bd9318281acfab6cb1e5dd5d9181cc604d03dcf6c78162788fc7b0fbc2223b12386b2ddd916331216d72f44788200c0f2aaaacadcb3b951cc0a73b5e7f6ac262b9138abdb221160a5d1352c444aecf9c023cc7b3876aeac97f924158577ede83d7d067cc83e"

def data50() -> String:
  "444328c4ca54d5a0ed55f97d29bb7e30987c68d37f60a7b817a1446a77e0e294ea369ba8bac1a70ff264520fcdf722188698738472c40088f2495b235a04a18aa31510f43c9ec7f6e9960a8ef8c4e081089e510b5c60c5172d68ebfa091f2f997416aaba962ed6f64b7404f293a8b1868f95248be07f8fa7d0739efa84047ccc63d9ef6105263211b0ab605c58dbc3b8a09eaf0aaf21f51c3738cf2f2e726cc4655d27e3b728286d797b5a55a2a5e3c8ee88df244db32d9c335f210fdb4725628d96b34ed9dd82ba9b5492d9d2ca5bd43281bccb1cd50ae6282fd74da1584738527c82f9468b8e174e8bfc20df5ad61b5e170cf04d9147ac4beb8d53913265a6579ab3cb1be9a92d1c29d32e907b3e3ecdb2b45920c2ee97d9a4d6f1a460d72e8dbd56618f04e34914ddee42038487e5163c9866d314fae124d483b6d4d8548d8556a3886bdb0864bd8ad93c83ed4025f1558c2f364b3a4c4268f5c9c7ecbc471eabe9be5178a63fedf9e9c00518e7c12763656c5c6d9cd36f579d82103a712f65983cb725e334ffd51070eadfc56549785e3c9e52e3830d04a74e7e789a1af62391289607d0f3644459c88b8a79251c23c5e34f1382ab5b7439998cd9ec07b4dde2a3c79e83c82530299daf8b4735ac719f852f8b719d28582c736968dbd312a4aa7f05b273b58f1ead06bab72d385efcd2ab9a0a112299040bb055907224f7"

def data51() -> String:
  "2243bb45a4a87852ba2e0f9369304ceb0fda56a013dc77f167fcc43a4a83d66d11af4bcba7113c34fb8237b8a553e1e7b8d0c4584608032b4e6b9eb482f8c2102e3664627943b911b5d2050fb2c450dc1c67dce7a70a7ae1c2769dc0c3cd82fd5ef6b14a955a78bce6304da8324c8288c8dbd1c0140ac161cd88627580aac6dcdab4b2ba96e3c4a104f47c1f55f3224ebbe2a4a77a3872e88cbda013b8dfa5ca56d266b7321e6d861766ab825d6a02755052c5c1f789ffff7f260d526733b3dc85f76898a0e5a0d6989d57b7522b241350c07abac974bedc83e499c5d470e97c72d46ac3818dccee62f75af4177602a84730dffdbb10cce62edd1ef31b819bd29f5438d4c583ae3b556c50241fd247e4feab43819aaff58c0ba72b45e7e35bb7856c04978040f3d74aa0bad9261cba4bb297d605319ef27e5bf9589c6e7ccd7de313ebac67c8be79a98c769c1598221feb2ebf6b256d8770c309f52b60e84a08c183468cb4ccdbf34846100be3001bfc8eb7c7677295ddeb455cf509e32bad8b775568d6547ef4f37a0ea4b968b037852c1cd0e83247204ec85f994652f35ba4409fadf4674e1ddad17c76992a45f0ede4219b113d1be9ab06f03071f386cf78d83dbcf7e7b9a32b8c8aeb84db2f265dcd06f7c3c84f576fd236deb36ca3fd161665b4063d295b5fedbaa66ee18bcd92298599723f306ed0a826e98d1788ec16"

def data52() -> String:
  "dc0e3ee02e14c1b56b0eea9cea6c1e70eb7eedbdfcf0f003afd25523e673dbb8ad3054fa34712cbbadfd99b1207f6264b4d34792520145c8a5c67985e800ed9da91f866af3f510e435858fff7baf130a6275b42632be3f466a08dd4e4281beb5a577f2651312b55bdf1e5dfd4af2708b1e7919649020d48f03608671c1be33083c6c58a88e2fd9ad2ccfaea1edb393041e05b1ca2bef0f872cd80ab73f1b9fc338ee5fd52d2cfc0465e92658427e95c457d33726115c1a4c9cb7889aa6db7d0a58f0610e5643044aec47480a31129e94800ff11109ecf31674a041a622714c296499b8163efcdc2fb47c67f2680df488219221b01f9feb1dddffb65ab79eba9b5589ad81475b93111ef0d66e4f401581616dfdc6cb74eb59a697746ac21b33b11777c7e3328f81eabcd90988307305fcf1c374ef44b037790226e5e05eccc87354eb83acf238d0291524719c8906e18404b5c1540ad59b96487f176bff69fa3dead3e1a95d3f8a5fc94ad06377b8db3e56a38e2318565ce035543965714c1a4eae311cea99f01b725785824e4290cd98aba988db8edf9195c406a76d34bc0062f2feb881fa3ff40a61bc0789b7a5445b1abce6f6e30cd9aae07787f39558431775ad82a4e9f4fb0b7b39506ff992e7d59e1aecfad5e475fb658008f1fb242895943c92306879a3e902180a155d897c0873dcff6b996906ff20a0604a54b81f9b"

def data53() -> String:
  "76ce3a836f968991162d8ad37697f8bd4052de0989723b594df9f5c392c62bd1ba977988aa51352b7e0f3e58abcee822633406167e8c20b57afde67fd3fe3dfe6c7226d6a4f457f3bbb9396918f43bfe5c8feb2646b17e7b3df32d7f4c7f272dfeef43dd18511882f76aef5d1239f204df8356f9f15195e69a110eb3c2ea1155bc21a23e499dfdf86f61cd2f4adfc0b9d499f09c68402ed192381b15b85f6b5f65f38592c2f0336d9ee1125042044ffcaebb37e636332a57229f9bb876a7962e209cf47cde54f70ce777ed87e1e361b225d0707e20e33cefc2b7a9d0ddfab438894399aaf2363730db4f6af9fa3882b82b3872af7af96bbc3fa9192b443df62fbf759607a3902aba05c30b44d7db57d52a5463251d4e22b4830fabbae1a3cce148c6e37af504852886113d70379f257670add27e0917d1410e6d10f7fe2daa218f236b86338487e228709c7a051f257118019903b4e3f9ac5d144f7e2afe645056b47b47d520b21c3f4bb1f6197721ecc21f5ea961602a1da5eac70c4c08f2e5a082a94c789f191224b6ded269fb02286fd4f9773089324792d82f123cc21277c5d854aa8ff13dcfceee332791ab516c4000e553be51951b4d2c2286b2fa09f480af7c1c2974fe1ea258cfe7de9be0eac93877bfbe9ec310999863f43ccfcd8522650068908d79a82c28ea31238827f20ec6bc7ca18771b444da0a2fdfbe00ee"

def data54() -> String:
  "6d9595190eda6d556a7d2d1d3f7a4ab82799485145d43e50a16e6738fe07c6c92fca91937307fc159dd366287574296ebd2d29802e1228e42b9fca5a724ec109edac3b5932da2f8e8b7692c9089e74478569b1c718cadb408865a20be10d3cd90d7d0926e05a4ea69165a784183a491302b953946e85bf4c4712a867007bc32729f3d73e269c652a902b7d9a2e984af2fb9eb4bde4a5404bdcb8a00917398a1058f005ea6abcab7837cb2b482143811af2805990e2813a8f6eb9d89eeeaf22793b314cb25158b517db4201e4228ffa294d07f54103cb35908cc2471b0aafda95f2d59609c716ca9b052c176f660596203e1fdc0181976d1bd736eb689d7b08595ea1c500a34b7c29f0c06d09ca7c19525ff3aa3f5bf8043f2fd0f33d553e6b205713d05778ea6cf42c9eee5bb9db690dfe55d05d9490a062ed481b3b77166334c1be39ab2ef7b47e1e10c85823d4d7fdda1960282c351d81999ac5ee54c9f46ab8b27f36c63ca06204e56edce11afeee7b45f8de2b7acf3fa6f6ab81e7075984f54c37aeb85d8bddfa0b56eff80e62e242922d3b6a4e06fd068035ae07246482162f9d931b1f0f617a2e89547e6830d9ec8333fd931723852bb77cc59655aa2760e32c823353e016b127417d621ca238197051321c76b82dece257756fdb9d22e04d443b5b50b1b2bccbf785820f3d7dfc12c9579d9e2f059768e77fa19aace0"

def data55() -> String:
  "4a5fc379afc8121af0c2de55bdee6a88c31caa0a7319eccb7ffe674faf399f66c16a8882c310130ef0824ad99a05d9581571cd8af1d127ffb66429f3c7bf077bb907ba1c2047ec10dcde057a4a375f13e67fc982b48f8e95e52b515f208aa52a88e76a225a873c3c69bf32c33ee6bd64296e3dcc8bedb9d0883df90c14e6308d4111cc7ed7494d8131e627f7de6d3297fff68dfee9759cac714a4885dae304c01bb915633d2234704a129526c32b9a0810bd8e8ba789029ba501ff9e6b838d705766610ce41e8f3c0eeeb7915874bb408a888a1810f17e256763cba4c6818cbd12b2f19a0751084bc4837913345a7d47b30866957558023a7329fe76cd1cf4994fb388c23b37e93057da97daac6d489c70af816f7c977045afedafd0230f46bdf576e53379ed6a39be9d2a256b6cf08eb47b3af3634c995eeb940392c6fa03b049694003819b45427237351fc8ab097fe351ee001d364fb8d52c15156a76c1c184d859276b281dc6e5b87b20e1944e28ec6c64708b21b0c92938b45764a1f7b530d72058030245bda2b99b818397aac9cbc08d1b2615ae64308ad8717b89a15c9981b815cd12beb8bd3982a843a110cfdf23fe28a94168b2a458c6283addd3605b62939dc179d31cb9d9543aec46b5233a1b6f34d5675d9a123cc9b41d1c557eaabee7401bbf539e7d7c2bacc619976c7407a4725cd7c5de1fe729702aaccfa4"

def data56() -> String:
  "577b8a9c4e2c837f9b728adb34df96e65ea5672d8beea1d075b2e1435a5a6eb0146e04bdc28a0ca896b58b36f1f3571388fb4401ef55a18b4375efa2d660cd424f0d2f1048ab21f65dc541736c57537431422212654118b293223df233f6bff9a4c8d296922e9d8993a11965d98e7df149735356d0a7e94d6d59c5db6cce366371654d29fb18cbb31c6d3ef871c5522359840bb8c2ed8e4751ad24dc6742fe4efc69d3599584da2b2d4d4089f8ee91ac404e7be1a1a6ca5ed2e324fe99e61715527da7730a198d90e21997169da202fa10a1306f7909bfe5298853a3a50ac3223891a663b8b4b49f5f6e112ee3f561cf1b717937c41df8ab6cfaec011f6c0f22e920fa7f439f979105abdb669f89e782e5b1d1fd96d94c3e6f2a1998a953f5a47f3d8023ea084598676b126265d6cd8844a53630bd3b1dfe80fff92e17f61d83b91ba0eb1034e8f764e6895b6f30ca1f7ea7a22d9f42d7b02005ff526c1fb859064908d156ca7a6f84278ca04a94fe152150b4a5f1b64acdf3c211d87108efbe229e1f3adff9334aaebf9db90c62be875bc619dd4c7658f0b8bc465c24d07c2be4c856c1b2fb73e9f00b865be68dc3a1ff0c6755bb5481ca30559bf2e2b96d7e0208aeddcb43b63472f3db2059b77d12d1c863747bb911fafadf81dd93f98eee19e655558df8900df1030afd4a605273d2dd114fd5771bc03729a17da7572d0a"

def data57() -> String:
  "f6164cf55304a0f23edd59ce50eb2122517d1c75e9a75906848a8258e3f52c8ab42ad704b109a787adeab977646c04ed9134e33de7824d61ccaf88e11b1d248e9781aa69e958397adb3c1046fdda7bbc31d2797396f9d5f64c02c5c418a98fafe68a2051bf0da6d3fc6e54ddf40d2d74f27b1299a3bb2e211ca0dbb355a6027d5c63933d04c8f587acbb046566554fa835de8196fcfdfc2d2740216845efb447eab1f5b93bee58413a9c54ee962eec41e521dda866f9a39b24bd36d39af7452d2f8c773f8f81a3267858d8427576b05d992a81c62dcb1a962b113568c452ea3b81510e68e508ccbb08a87012d39ac3b557f1ea9444e5e717860e617716307b117369b47c8733b168bb17d24ca1082439dafc8eec9ab27781bdffd0381946443239ac4d9aa35021b47639696105329eb9e277eda32f4fe972a0f65deec5d9f03779258a68f5b51e85815e611fbc79774ae3a7c4c26cb93ff200e008a231ad39fa0c71eef100b4b4c639b4f8f3d67a6751cdf3e8d5277a8e6b043f7b93164eaec8211b104c8be62065f6e4f6590f1e0b57ae46c3680e1ad19513fe793ebae038f70aed6653d7d3167ba134fb7a8ee4bf5d97aeb0a640b8fe718cd66d9f7ec95ff5a7b4a56a3d538fef44fe00c9eda2e76c9883f827958350e0290e9d6010fb8b0f992d1d54749addea7f270af4035c9a5d7dd1fc90498b2f5d624e073dad752e9b"

def data58() -> String:
  "494c7fca05df71d756365200691034e28ce835174c75d48bb7705fa2ae996804f1859fbc04935c7d85681af1820def60eb24c34ac17e361b37be612c1a6a1f4cf4aeb30161a8720e413cc7b6858241af5fe07d4a9d22631a87a0bcf472afd3c24a61b6f45d03dbdf9acc0a84e9a517ccbba3b317488916287b4dd85f2c1437d5a57d11ed4d8c0292c1680953287eb18935593b173150f0a84661fa24a111e4a188d52b766ac6fb44df224f7b765bdeec49ecaffff8f96035f5f8ee0c6a7fb7011fc10e7e0713fc66bf4ad0738c4c85b35205537a9a522513abbeb1b1e9f8afd65d1179a7f9a595bf91bcda639a376dca0c11386b7c899ce95512edcf09480ada623a46fecfb33dc9faa387d782b62f5d7b0efbfc22f0ac976f7f1306a560fe0f2099f75bc84ea9a01c4692fbae3136625da11369c33ec42654357ab19eb3715d5b665a773478f7d0e4e961f0bbcd0ec22386e5f1109882ce3f5d6e1534aa4363d679e6c985ad8fe151b88b69e23aed6a105ba30f043f5eba50db55d1b7817a27088cb4cba7df944a931ded6c698fe5fe68f36fd20bb99e975a2f2be95b127790b83f4003f4e11e86c6d22967021fdd4a1a361217f268271fa7b7d169c058db1986e408de9519c38d3d2172d55d063a0cbf71d89927ebad92228bd20d3bf0580a47481be120465cb6789752f6f85d770dc7a130ca5458e2c6f998a522b76d09c4"

def data59() -> String:
  "e8a8ecf15564b551eb55f755ad398d9174fe92f9a185f511758dd031f579b59e90c5c83fca779e6b7038b2e31d573097e437c282340c23f5ab955ace97cdb8dd2d397e40cbf4a7ac868d0591651d21855a11407f98d14e0a83979dcce7ffa47a104edcf5a1e55acb0ccd5f082f335c17765fd37c74934a4f0ac0d94a507f116938f89048c59fe613931f32efec5ced839f5863ab4cd129b5c21c03f289e314c678060c612dd28fb13c533d8784bb363d5295c1172d065f1ca700431b115df12bdd6d66b3cc50c63ce5262f64eb32a6c14fff47cf74d8c9ff86c2c922a9fa1cd9c6b00acbc1c57d5074956ce00ac344e4da559277434976baaba256c6b04929a2edc48220e746c58b8cb697dd375fb73a2b8da094c1c5a2bd3e24e2ffd64ba6a34e1efd3408be37f13cbbe222b1669b38a533b702b5f77d3524ce49201314cce469fe22c9a1afe8dfd867f70d4431ceac7a0b110337655e2712b7d61095fc8927cd54725065f6dead91e5c7495bdb7beb2dbe27f192d17cb2971e131a7096c0b7ed7cfda51c8284a19d8c9fa357b5d3a6e900b4577de5ad805a1726eb8f1f7542cb4c96f913172db838f9dc72cd01d7a9cdad3abc80747ab830725fa703bf88ee7cf5a652bf10d495b7a60ed4ff436a329facd365cfc6f2b32801491440b91d15d8f69a689cd6e7c089dc96d704506ea4b944726eea2d8fabc49497ed10fb44dd"

def data60() -> String:
  "6412d46e3b9371d9981c53c6d3e72327c613a34328187c348aa1fee95a18d6de79bd5fb44d9315bb6f09b84bd1fa516e2261c684b6e5c0d043627c6c8d59257c0b05804c0ddca7c9b6972deb258e23c01cd1fe280f16b7b58a9048153009857f4abb13aa58d177c2e6f3ed9cb89c2e763a078ba39da741f966e4c91bffbd3697a86c81716af5f49eb0f7c1a15ef8be26d0b1f66c9ec738258d65662c6d9017d6ebfbd2b86791f876a28b543d921d46aa501e919ccab9de57f7899962a63dadc8a4280289e242a218ac2ecb50b09c5d1a304582c08154460f19e0af1fa16e3ddcd6dc981629333972b68b819fc2a985f625174f5a58e706fc65f1faa84795fcc47e021db146da78cb48f32e2d95396c25c626b1d220fce3a04daed3cfd4528bbd4fc674a5b931bc2b74e6b622e08ad85d5d5eaf0ad929d1b1248ecdf12281085b4ed2e7a6bc124d8bc9cb039a8308c1cfff62a6c0d7ceecd909134ee3699238323c7214efba7771b74fba7edf831ed9f9520abceea12eae6006bbfbea3ea3d53747fd19c11ab06f14a7dcf04ef32a68c2003e3577c709ca14a4379bcc6b78b40614727a828f7c5982428c2bb7cbd84e56b210e29fc0cd69718aa56c12d6649a47962e46b2b54444a0fd1213dcfdcf576920efe5899bb08ba8f88f5643e092115093571ea87da95b3b37a98ee247b57228e7e59b1b1f90a66009555a981953710f"

def data61() -> String:
  "416aa2974a071bbcdd966c6066e9aed009aa9fef43e6bb5d8d66dabf3016357c54606e2b1c7e1a206868416370cfa736afa59869ea128a94650957209bc00764654885cbaaf8debef3004b642634627d42b968ff08b874c320efd5361cb960b1e91ed2199b1c803558659244343c37b7ab9dcf80353c166435797ccda33752a2606347b8f3a9894dbf10373bdcc514043d59049d60ab915b911324c32a849853ff89402548be521db529af902ee5ecd969c20776132f97eedeffb7ecb5af875b37a3049cbe129915b23366243efde40c66e68ab7b6fd36aafb326bdfb4b14aa9e7d04c2f929efbb509dbf0a948faf17d56c87da68941731244f17c3380df71efc9dd9815727f4f652c30f115dd5bf0d6a6778c158f9bac1acfe90080762d1606de4b5a63add6793547b7fd135f4742102923c3095df72a96312ee549dc0ce6336d936c7c66534e4b438d37f69bc3be38743bb9ed684e42ada5b2205d0e0a2e1ee56c3234bc02f48ec908f535d2840fb852559c8e233127b73a3d608f3cbe299809b77f5a9d6dc44c24b1f4ad3fe901106ed8cb5ef5c34737a195e67a9f858fb481066f38d31e0d8ed87a57455be9fe04e8cf9d207132e3e99eab26e4bf7938a5de16b4d96f6870860c16f42cea22fdd9d48c5deb24360481205bc5a3184785a16f721d132d640acf8b9edbcea0f85e0cf13a768d73a6b14ead3b555161f09ae7"

def data62() -> String:
  "4fc8c7c3cd62f581f6d961d1f9c21cb331f80e06803db20fbe20fb6fe194000be3f6922e29e718502baee4a6abce488efd60f2b51fcf5f425898a54307ee177232e0d4f1cae0f746d7a208ed79a9febf1e1348fc036d05ce698245fafae887cbfd4d66cb284880df3c3b5367a2752fc841582ba8a8ff2ea656c1e7e35cdeba2c14a6887bc1589ba6b949557cfd502bb0adbf020a32658f118138bf5367b78ff7fda1014ca14c7fc26c588a9893a441933da0c02c3867903399e02661ad802255598f11efc82fa00297f9dbd07447cd48d2b2cdb8cf13257fb715e5b05bc4cbe143bd5ed6b4cb8cba27fa42038023ce2b43f4cf9da5bcc9ad2b2fd28bfe90da3e3706bb2080ce384a422a9fab6c38dcf67f7f20ddbe215b5d582433735d2fcb859ba60d7c7638b6ca37e0e224e909c8d9f916fcd1b342201e8130bae842f8c578a8bf7c10e8752c7dbc9d4723f5db116f299f602ce903696dc7b62a2257da308ec46325592cadb8a068cbe0e63a3cd5840909fdfb484bebe014c6d0b22afd7e69e3ab595d2adeb9e808f8534e842526ad4374b9d82fc0c4ddac1a05bf292172288b1693adea29fc76f44949ed2a067be4d5d2ca41c3fd7039ca55f70fa0ed8a4c465ee6a370d9864ed53744c61dc3108aa213229e908340f450553faf2f3fe9afa8be27042fc809a1f8c6b6a638170579bc2e5a38d848cb6bd4ab6e86ff18f31e"

def data63() -> String:
  "bc376f08eec6c9b496e6bff80a52b2f772d853b718bc831af6d22a1e6fb5d7812915cf0f5356fca9dcf67572fe8fc13c7be2ca124ddd8754b4e54f8ff1dbd9559e3f05f5863f66449164230d7ff14cd3cc2d7daf808ef4bdcb8a3ff902aea7ab20830cfaf8c6f50362046ff4e27a883abdeaf46a755c61bff75f7214973343aeec6dfcd76bb7aefe3b169ecb98c287c83dc1f9c718a777dfcd8770337678fd4b3d65acd524e28736e5d6970902c55416cf37b6bf35f33f350d5d792caeedc08a74d0c8865e227a6e9de7a9b1b4cba77d492c3968ccae24ac2f1524dc5c3ebf4d71052008733debed1b4c45bb75481a31d9f982868b1be5b79250039a191a34af9d015b7ea506a8863c20e344a17ecff7a067699c81d3dc9bde3cb8ff950974c9972a7e0024a7b228a0057352b0cf260ad58439ff8a04cc202180ae635ea1ed00e6d1c659a750c174c36fccf1a92e756cf4f70cd86a32f2d13d2ad62119268ad9e1694cf47efcfd39ee6ba69efa84695bb8d1d905ca54fe33e93a028d822f617df45fb14409d57376d7460940718b13a5e7ccbf810feb8fe1f14ba8e37e3ac96210e31b94a601226e54780bb5966fa7b831f4e7c02c3b297a3a0cb9b4367a6ac902417681958b1fc9cd5a604c172bda0fe9ca6754127a19da26fcde68ac601e39cd826ab7bde6433fa28e2ec72df4031ad0770f101dc4b25a295ec14033cd889d"

def hexdigit(+c: U32) -> U32:
  Bool.pick(U32, U32.is_lt(c, 97), (c - 48 : U32), (c - 87 : U32))

@unsafe def hexload.lo(t: String, +i: U32, +hi: U32, a: Array<U32>) -> Array<U32>:
  match t:
    case SNil{}:
      a
    case SCon{c, r}:
      hexload(r, (i + 1 : U32), a[i] <- ((hi << 4n) + hexdigit(Char.to_u32(c)) : U32))

# two hex digits a byte, from slot i
@unsafe def hexload(s: String, +i: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SNil{}:
      a
    case SCon{c, t}:
      hexload.lo(t, i, hexdigit(Char.to_u32(c)), a)

def input() -> Array<U32>:
  a = Array.new(U32, 15n, 0)
  a = hexload(data0(), 0, a)
  a = hexload(data1(), 512, a)
  a = hexload(data2(), 1024, a)
  a = hexload(data3(), 1536, a)
  a = hexload(data4(), 2048, a)
  a = hexload(data5(), 2560, a)
  a = hexload(data6(), 3072, a)
  a = hexload(data7(), 3584, a)
  a = hexload(data8(), 4096, a)
  a = hexload(data9(), 4608, a)
  a = hexload(data10(), 5120, a)
  a = hexload(data11(), 5632, a)
  a = hexload(data12(), 6144, a)
  a = hexload(data13(), 6656, a)
  a = hexload(data14(), 7168, a)
  a = hexload(data15(), 7680, a)
  a = hexload(data16(), 8192, a)
  a = hexload(data17(), 8704, a)
  a = hexload(data18(), 9216, a)
  a = hexload(data19(), 9728, a)
  a = hexload(data20(), 10240, a)
  a = hexload(data21(), 10752, a)
  a = hexload(data22(), 11264, a)
  a = hexload(data23(), 11776, a)
  a = hexload(data24(), 12288, a)
  a = hexload(data25(), 12800, a)
  a = hexload(data26(), 13312, a)
  a = hexload(data27(), 13824, a)
  a = hexload(data28(), 14336, a)
  a = hexload(data29(), 14848, a)
  a = hexload(data30(), 15360, a)
  a = hexload(data31(), 15872, a)
  a = hexload(data32(), 16384, a)
  a = hexload(data33(), 16896, a)
  a = hexload(data34(), 17408, a)
  a = hexload(data35(), 17920, a)
  a = hexload(data36(), 18432, a)
  a = hexload(data37(), 18944, a)
  a = hexload(data38(), 19456, a)
  a = hexload(data39(), 19968, a)
  a = hexload(data40(), 20480, a)
  a = hexload(data41(), 20992, a)
  a = hexload(data42(), 21504, a)
  a = hexload(data43(), 22016, a)
  a = hexload(data44(), 22528, a)
  a = hexload(data45(), 23040, a)
  a = hexload(data46(), 23552, a)
  a = hexload(data47(), 24064, a)
  a = hexload(data48(), 24576, a)
  a = hexload(data49(), 25088, a)
  a = hexload(data50(), 25600, a)
  a = hexload(data51(), 26112, a)
  a = hexload(data52(), 26624, a)
  a = hexload(data53(), 27136, a)
  a = hexload(data54(), 27648, a)
  a = hexload(data55(), 28160, a)
  a = hexload(data56(), 28672, a)
  a = hexload(data57(), 29184, a)
  a = hexload(data58(), 29696, a)
  a = hexload(data59(), 30208, a)
  a = hexload(data60(), 30720, a)
  a = hexload(data61(), 31232, a)
  a = hexload(data62(), 31744, a)
  a = hexload(data63(), 32256, a)
  a

def st0() -> St:
  St{Ctx{tables(), Array.new(U32, 6n, 0), Array.new(U32, 6n, 0), 0, 0, 0}, Fin{input(), 32768, 0}, Array.new(U32, 4n, 0), Array.new(U32, 4n, 0), Array.new(U32, 4n, 0), Array.new(U32, 5n, 0), 0}

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, st0()))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(7000n, List.length(&1, String, args))))
