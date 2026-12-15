# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's pm (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/pm/pm.c, pm_libm.c, pm_stdlib.c), the HPEC Challenge pattern
# match kernel by Hector Chan, MIT Lincoln Laboratory; deviations in
# tacle/README.md.
# Licence: MIT for this port; the program it ports is BSD 3-clause,
# Copyright (c) 2006, Massachusetts Institute of Technology, All rights
# reserved (LICENSES/tacle-pm-BSD-3-Clause, kept as license.txt in
# tacle/reference/pm/).
#
# pm: find which of 60 templates (64-pixel profiles in dB) best matches a
# test pattern, RUNS times. pm_kernel's float work, as in pm.c: the test
# pattern's noise level and peak; the pattern padded with noise on both
# sides for 21 range shifts, and the mean of its pixels above twice the noise
# for each shift; then per template: scale it to the test peak and move it
# to the test noise level (pm.c's own series for 10^x and log10, unrolled,
# 64 of each per template), the MSE against each of the 21 shifts, and for
# the best shift the MSE of 21 magnitude scalings; the match is the template
# with the least MSE. The kernel overwrites the templates, so every run
# starts from a fresh copy; run k's template t is TACLeBench's template
# (t + k) mod 60. Profiles and pm_data_t's arrays are Array<F32>s (the
# template_exceed flags an Array<U32>), held in a record. Prints the run
# count and a hash of every run's 60 minimum scores (float bits) and match,
# h = h * 31 + value. RUNS is 5500 times the number of command-line words.

import Base

# Floats and C ints
# -----------------

# a float from its IEEE bits (C: the float constants, exactly)
def F32.of_bits(u: U32) -> F32:
  U32{w} = u
  F32{w}

def I32.is_neg(+a: U32) -> Bool:
  U32.is_ne(U32.and(a, 2147483648), 0)

# (float) a, a C int
def I32.to_f32(+a: U32) -> F32:
  Bool.pick(F32, I32.is_neg(a), F32.neg(U32.to_f32((0 - a : U32))), U32.to_f32(a))

# (int) x: truncates toward zero
def I32.of_f32(+x: F32) -> U32:
  Bool.pick(U32, F32.is_lt(x, 0.0), (0 - F32.to_u32(F32.neg(x)) : U32), F32.to_u32(x))

# pm_libm.c
# ---------

def LOG10() -> F32:
  F32.of_bits(1075010958)

# pm_pow_coeff, as pm_math_init sets them
def PC0() -> F32:
  F32.of_bits(1056964608)
def PC1() -> F32:
  F32.of_bits(1042983595)
def PC2() -> F32:
  F32.of_bits(1026206378)
def PC3() -> F32:
  F32.of_bits(1007192201)
def PC4() -> F32:
  F32.of_bits(985008993)
def PC5() -> F32:
  F32.of_bits(961547521)
def PC6() -> F32:
  F32.of_bits(936381697)
def PC7() -> F32:
  F32.of_bits(909700893)
def PC8() -> F32:
  F32.of_bits(882111102)
def PC9() -> F32:
  F32.of_bits(852963883)
def PC10() -> F32:
  F32.of_bits(823097032)
def PC11() -> F32:
  F32.of_bits(791712305)
def PC12() -> F32:
  F32.of_bits(759810981)
def PC13() -> F32:
  F32.of_bits(727138207)
def PC14() -> F32:
  F32.of_bits(693583775)
def PC15() -> F32:
  F32.of_bits(659199548)
def PC16() -> F32:
  F32.of_bits(624169923)
def PC17() -> F32:
  F32.of_bits(588752090)
def PC18() -> F32:
  F32.of_bits(552771933)

# pm_log_coeff
def LC0() -> F32:
  F32.of_bits(1051372203)
def LC1() -> F32:
  F32.of_bits(1045220557)
def LC2() -> F32:
  F32.of_bits(1041385765)
def LC3() -> F32:
  F32.of_bits(1038323257)
def LC4() -> F32:
  F32.of_bits(1035611788)
def LC5() -> F32:
  F32.of_bits(1033734617)
def LC6() -> F32:
  F32.of_bits(1032358025)
def LC7() -> F32:
  F32.of_bits(1030811889)
def LC8() -> F32:
  F32.of_bits(1029149750)
def LC9() -> F32:
  F32.of_bits(1027804209)
def LC10() -> F32:
  F32.of_bits(1026692675)
def LC11() -> F32:
  F32.of_bits(1025758986)
def LC12() -> F32:
  F32.of_bits(1024963622)
def LC13() -> F32:
  F32.of_bits(1024277963)
def LC14() -> F32:
  F32.of_bits(1023680776)
def LC15() -> F32:
  F32.of_bits(1022901776)

# 0.86858896381f, 0.1f and pm_MIN_NOISE (1e-10f)
def LOGK() -> F32:
  F32.of_bits(1063148505)

def TENTH() -> F32:
  F32.of_bits(1036831949)

def MIN_NOISE() -> F32:
  F32.of_bits(786163455)

# pm_pow10f: 10^x by its Taylor series, unrolled as in the C
def pow10f(+x: F32) -> F32:
  +term = (x * LOG10() : F32)
  +m0 = (x * LOG10() : F32)
  +a0 = (1.0 + m0 : F32)
  +m1 = (m0 * term : F32)
  +a1 = (a0 + PC0() * m1 : F32)
  +m2 = (m1 * term : F32)
  +a2 = (a1 + PC1() * m2 : F32)
  +m3 = (m2 * term : F32)
  +a3 = (a2 + PC2() * m3 : F32)
  +m4 = (m3 * term : F32)
  +a4 = (a3 + PC3() * m4 : F32)
  +m5 = (m4 * term : F32)
  +a5 = (a4 + PC4() * m5 : F32)
  +m6 = (m5 * term : F32)
  +a6 = (a5 + PC5() * m6 : F32)
  +m7 = (m6 * term : F32)
  +a7 = (a6 + PC6() * m7 : F32)
  +m8 = (m7 * term : F32)
  +a8 = (a7 + PC7() * m8 : F32)
  +m9 = (m8 * term : F32)
  +a9 = (a8 + PC8() * m9 : F32)
  +m10 = (m9 * term : F32)
  +a10 = (a9 + PC9() * m10 : F32)
  +m11 = (m10 * term : F32)
  +a11 = (a10 + PC10() * m11 : F32)
  +m12 = (m11 * term : F32)
  +a12 = (a11 + PC11() * m12 : F32)
  +m13 = (m12 * term : F32)
  +a13 = (a12 + PC12() * m13 : F32)
  +m14 = (m13 * term : F32)
  +a14 = (a13 + PC13() * m14 : F32)
  +m15 = (m14 * term : F32)
  +a15 = (a14 + PC14() * m15 : F32)
  +m16 = (m15 * term : F32)
  +a16 = (a15 + PC15() * m16 : F32)
  +m17 = (m16 * term : F32)
  +a17 = (a16 + PC16() * m17 : F32)
  +m18 = (m17 * term : F32)
  +a18 = (a17 + PC17() * m18 : F32)
  +m19 = (m18 * term : F32)
  (a18 + PC18() * m19 : F32)

# pm_log10f: log10(x) by the series of atanh((x - 1) / (x + 1)), unrolled
def log10f(+x: F32) -> F32:
  +m0 = ((x - 1.0) / (x + 1.0) : F32)
  +term = (m0 * m0 : F32)
  +m1 = (m0 * term : F32)
  +a1 = (m0 + LC0() * m1 : F32)
  +m2 = (m1 * term : F32)
  +a2 = (a1 + LC1() * m2 : F32)
  +m3 = (m2 * term : F32)
  +a3 = (a2 + LC2() * m3 : F32)
  +m4 = (m3 * term : F32)
  +a4 = (a3 + LC3() * m4 : F32)
  +m5 = (m4 * term : F32)
  +a5 = (a4 + LC4() * m5 : F32)
  +m6 = (m5 * term : F32)
  +a6 = (a5 + LC5() * m6 : F32)
  +m7 = (m6 * term : F32)
  +a7 = (a6 + LC6() * m7 : F32)
  +m8 = (m7 * term : F32)
  +a8 = (a7 + LC7() * m8 : F32)
  +m9 = (m8 * term : F32)
  +a9 = (a8 + LC8() * m9 : F32)
  +m10 = (m9 * term : F32)
  +a10 = (a9 + LC9() * m10 : F32)
  +m11 = (m10 * term : F32)
  +a11 = (a10 + LC10() * m11 : F32)
  +m12 = (m11 * term : F32)
  +a12 = (a11 + LC11() * m12 : F32)
  +m13 = (m12 * term : F32)
  +a13 = (a12 + LC12() * m13 : F32)
  +m14 = (m13 * term : F32)
  +a14 = (a13 + LC13() * m14 : F32)
  +m15 = (m14 * term : F32)
  +a15 = (a14 + LC14() * m15 : F32)
  +m16 = (m15 * term : F32)
  +a16 = (a15 + LC15() * m16 : F32)
  (a16 * LOGK() : F32)

def fabs(+n: F32) -> F32:
  Bool.pick(F32, F32.is_ge(n, 0.0), n, F32.neg(n))

def floor(+x: F32) -> F32:
  Bool.pick(F32, F32.is_ge(x, 0.0), I32.to_f32(I32.of_f32(x)),
    F32.neg(I32.to_f32((I32.of_f32(F32.neg(x)) + 1 : U32))))

def ceil(+x: F32) -> F32:
  Bool.pick(F32, F32.is_gt(x, 0.0), I32.to_f32(I32.of_f32((x + 1.0 : F32))), I32.to_f32(I32.of_f32(x)))

# Array loops (C: the kernel's pointer loops, pm_memcpy and pm_memset)
# ---------------------------------------------------------------------

def fget(a: Array<F32>, +i: U32) -> Array<F32> & F32:
  Array.get(F32, a, i)

def fset(a: Array<F32>, +i: U32, +x: F32) -> Array<F32>:
  Array.set(F32, a, i, x)

# a[i] = v for c slots
def fill(c: Nat, +i: U32, +v: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      fill(p, (i + 1 : U32), v, fset(a, i, v))

# pm_memset(template_exceed, 0, profile_size)
def zero(c: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      zero(p, (i + 1 : U32), a[i] <- 0)

# pm_memcpy: dst[d ..] = src[s ..], c floats; gives back (src, dst)
@unsafe def copy(c: Nat, +d: U32, +s: U32, src: Array<F32>, dst: Array<F32>) -> Array<F32> & Array<F32>:
  match c:
    case 0n:
      (src, dst)
    case 1n+p:
      copy.at(p, d, s, dst, fget(src, s))

@unsafe def copy.at(p: Nat, +d: U32, +s: U32, dst: Array<F32>, r: Array<F32> & F32) -> Array<F32> & Array<F32>:
  (src, +x) = r
  copy(p, (d + 1 : U32), (s + 1 : U32), src, fset(dst, d, x))

# the peak: m = a[i] if m < a[i], over c slots
@unsafe def peak(c: Nat, +i: U32, +m: F32, a: Array<F32>) -> Array<F32> & F32:
  match c:
    case 0n:
      (a, m)
    case 1n+p:
      peak.at(p, i, m, fget(a, i))

@unsafe def peak.at(p: Nat, +i: U32, +m: F32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +x) = r
  peak(p, (i + 1 : U32), Bool.pick(F32, F32.is_lt(m, x), x, m), a)

# the first slot, then the peak of the c after it
def peak1.at(c: Nat, +i: U32, r: Array<F32> & F32) -> Array<F32> & F32:
  (a, +m) = r
  peak(c, (i + 1 : U32), m, a)

def peak1(c: Nat, +i: U32, a: Array<F32>) -> Array<F32> & F32:
  peak1.at(c, i, fget(a, i))

def clamp.set(lt: Bool, +i: U32, +v: F32, a: Array<F32>) -> Array<F32>:
  match lt:
    case True{}:
      fset(a, i, v)
    case False{}:
      a

# if (*fptr < test_noise_db) *fptr = test_noise_db, c slots from i
@unsafe def clamp(c: Nat, +i: U32, +db: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      clamp.at(p, i, db, fget(a, i))

@unsafe def clamp.at(p: Nat, +i: U32, +db: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +x) = r
  clamp(p, (i + 1 : U32), db, clamp.set(F32.is_lt(x, db), i, db, a))

# if (src[s] < test_noise_db) dst[d] = test_noise_db (CASE 2 and 4)
@unsafe def lowto(c: Nat, +d: U32, +s: U32, +db: F32, src: Array<F32>, dst: Array<F32>) -> Array<F32> & Array<F32>:
  match c:
    case 0n:
      (src, dst)
    case 1n+p:
      lowto.at(p, d, s, db, dst, fget(src, s))

@unsafe def lowto.at(p: Nat, +d: U32, +s: U32, +db: F32, dst: Array<F32>, r: Array<F32> & F32) -> Array<F32> & Array<F32>:
  (src, +x) = r
  lowto(p, (d + 1 : U32), (s + 1 : U32), db, src, clamp.set(F32.is_lt(x, db), d, db, dst))

# the pixels above twice test noise from i to e: their count and sum
@unsafe def above(+i: U32, +e: U32, +db3: F32, +n: U32, +sum: F32, a: Array<F32>) -> Array<F32> & U32 & F32:
  above.go(U32.is_ne(i, e), i, e, db3, n, sum, a)

@unsafe def above.go(more: Bool, +i: U32, +e: U32, +db3: F32, +n: U32, +sum: F32, a: Array<F32>) -> Array<F32> & U32 & F32:
  match more:
    case True{}:
      above.at(i, e, db3, n, sum, fget(a, i))
    case False{}:
      (a, n, sum)

@unsafe def above.at(+i: U32, +e: U32, +db3: F32, +n: U32, +sum: F32, r: Array<F32> & F32) -> Array<F32> & U32 & F32:
  (a, +x) = r
  +up = F32.is_gt(x, db3)
  above((i + 1 : U32), e, db3, Bool.pick(U32, up, (n + 1 : U32), n), Bool.pick(F32, up, (sum + x : F32), sum), a)

# the weighted MSE: sum of (a[i] - b[j])^2 over c slots
@unsafe def wmse(c: Nat, +i: U32, +j: U32, +acc: F32, a: Array<F32>, b: Array<F32>) -> Array<F32> & Array<F32> & F32:
  match c:
    case 0n:
      (a, b, acc)
    case 1n+p:
      wmse.a(p, i, j, acc, b, fget(a, i))

@unsafe def wmse.a(p: Nat, +i: U32, +j: U32, +acc: F32, b: Array<F32>, r: Array<F32> & F32) -> Array<F32> & Array<F32> & F32:
  (a, +x) = r
  wmse.b(p, i, j, acc, x, a, fget(b, j))

@unsafe def wmse.b(p: Nat, +i: U32, +j: U32, +acc: F32, +x: F32, a: Array<F32>, r: Array<F32> & F32) -> Array<F32> & Array<F32> & F32:
  (b, +y) = r
  +t = (x - y : F32)
  wmse(p, (i + 1 : U32), (j + 1 : U32), (acc + t * t : F32), a, b)

# the first minimum (strictly smaller) of c slots from i, and its index
@unsafe def amin(c: Nat, +i: U32, +m: F32, +mi: U32, a: Array<F32>) -> Array<F32> & F32 & U32:
  match c:
    case 0n:
      (a, m, mi)
    case 1n+p:
      amin.at(p, i, m, mi, fget(a, i))

@unsafe def amin.at(p: Nat, +i: U32, +m: F32, +mi: U32, r: Array<F32> & F32) -> Array<F32> & F32 & U32:
  (a, +x) = r
  +lt = F32.is_gt(m, x)
  amin(p, (i + 1 : U32), Bool.pick(F32, lt, x, m), Bool.pick(U32, lt, i, mi), a)

def amin1.at(c: Nat, r: Array<F32> & F32) -> Array<F32> & F32 & U32:
  (a, +m) = r
  amin(c, 1, m, 0, a)

# from slot 0: the minimum of 1 + c slots and its index
def amin1(c: Nat, a: Array<F32>) -> Array<F32> & F32 & U32:
  amin1.at(c, fget(a, 0))

# The kernel's state (C: pm_data_t's arrays) and constants
# --------------------------------------------------------

# lib: the templates pm_kernel works on (60 x 64); src: TACLeBench's
# templates, copied into lib before every run; pat: the test pattern; the
# rest are pm_init_data's arrays: noise (test_noise_db_array), sh
# (all_shifted_test_db), means (test_exceed_means), tc (template_copy), ex
# (template_exceed, C: unsigned char), mse (MSE_scores), mag
# (mag_shift_scores), mins (minimum_MSE_score)
type D is Type:
  D{lib: Array<F32>, src: Array<F32>, pat: Array<F32>, noise: Array<F32>, sh: Array<F32>,
    means: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>,
    mins: Array<F32>}

# what pm_kernel computes before its template loop: test_noise, test_noise_db,
# test_noise_db_plus_3, test_peak, sumWeights_inv, shift_size,
# half_shift_size
type K is Data:
  K{noise: F32, db: F32, db3: F32, peak: F32, inv: F32, ss: U32, hs: U32}

# Per template (C: the body of the template_index loop)
# -----------------------------------------------------

# cur_tp[i] = pm_pow10f((cur_tp[i] + noise_shift) * 0.1f), 64 slots
@unsafe def tpow(c: Nat, +i: U32, +ns: F32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      tpow.at(p, i, ns, fget(a, i))

@unsafe def tpow.at(p: Nat, +i: U32, +ns: F32, r: Array<F32> & F32) -> Array<F32>:
  (a, +x) = r
  tpow(p, (i + 1 : U32), ns, fset(a, i, pow10f(((x + ns : F32) * TENTH() : F32))))

def nonzero(+t: F32) -> F32:
  Bool.pick(F32, F32.is_eq(t, 0.0), MIN_NOISE(), t)

def tlog.ex(up: Bool, +j: U32, ex: Array<U32>) -> Array<U32>:
  match up:
    case True{}:
      ex[j] <- 1
    case False{}:
      ex

# cur_tp[i] = 10 log10(|cur_tp[i] + noise_shift2|) + test_noise_db, marking
# the pixels above twice test noise in template_exceed; their count and sum
@unsafe def tlog(c: Nat, +i: U32, +j: U32, +ns2: F32, +db: F32, +db3: F32, +n: U32, +sum: F32, a: Array<F32>, ex: Array<U32>) -> Array<F32> & Array<U32> & U32 & F32:
  match c:
    case 0n:
      (a, ex, n, sum)
    case 1n+p:
      tlog.at(p, i, j, ns2, db, db3, n, sum, ex, fget(a, i))

@unsafe def tlog.at(p: Nat, +i: U32, +j: U32, +ns2: F32, +db: F32, +db3: F32, +n: U32, +sum: F32, ex: Array<U32>, r: Array<F32> & F32) -> Array<F32> & Array<U32> & U32 & F32:
  (a, +x) = r
  +v = ((10.0 * log10f(fabs(nonzero((x + ns2 : F32)))) : F32) + db : F32)
  +up = F32.is_gt(v, db3)
  tlog(p, (i + 1 : U32), (j + 1 : U32), ns2, db, db3, Bool.pick(U32, up, (n + 1 : U32), n),
    Bool.pick(F32, up, (sum + v : F32), sum), fset(a, i, v), tlog.ex(up, j, ex))

# CASE 1: template_copy[i] += power_ratio where template_exceed[i]; then up
# to test_noise_db
@unsafe def case1(c: Nat, +i: U32, +pr: F32, +db: F32, tc: Array<F32>, ex: Array<U32>) -> Array<F32> & Array<U32>:
  match c:
    case 0n:
      (tc, ex)
    case 1n+p:
      case1.ex(p, i, pr, db, tc, ex[i])

@unsafe def case1.ex(p: Nat, +i: U32, +pr: F32, +db: F32, tc: Array<F32>, r: Array<U32> & U32) -> Array<F32> & Array<U32>:
  (ex, +e) = r
  case1.at(p, i, pr, db, U32.is_ne(e, 0), ex, fget(tc, i))

@unsafe def case1.at(p: Nat, +i: U32, +pr: F32, +db: F32, +e: Bool, ex: Array<U32>, r: Array<F32> & F32) -> Array<F32> & Array<U32>:
  (tc, +x) = r
  +y = Bool.pick(F32, e, (x + pr : F32), x)
  case1(p, (i + 1 : U32), pr, db, fset(tc, i, Bool.pick(F32, F32.is_lt(y, db), db, y)), ex)

# the MSE of shift cs against template_copy, into MSE_scores[cs]
def score.fin(+cs: U32, +inv: F32, mse: Array<F32>, r: Array<F32> & Array<F32> & F32) -> Array<F32> & Array<F32> & Array<F32>:
  (sh, tc, w) = r
  (sh, tc, fset(mse, cs, (w * inv : F32)))

def shift.c1(lib: Array<F32>, r: Array<F32> & Array<U32>) -> Array<F32> & Array<F32> & Array<U32>:
  (tc, ex) = r
  (lib, tc, ex)

def shift.c2(ex: Array<U32>, r: Array<F32> & Array<F32>) -> Array<F32> & Array<F32> & Array<U32>:
  (lib, tc) = r
  (lib, tc, ex)

# CASE 1 and CASE 2 (the template has pixels above twice test noise)
def shift.case(nz: Bool, +cur: U32, +cs: U32, +pr: F32, +db: F32, lib: Array<F32>, tc: Array<F32>, ex: Array<U32>) -> Array<F32> & Array<F32> & Array<U32>:
  match nz:
    case True{}:
      shift.c1(lib, case1(64n, 0, pr, db, tc, ex))
    case False{}:
      shift.c2(ex, lowto(64n, 0, cur, db, lib, tc))

type S is Type:
  S{lib: Array<F32>, sh: Array<F32>, means: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>}

# the current_shift loop when num_template_exceed > 0
@unsafe def shifts(c: Nat, +cs: U32, +cur: U32, +tem: F32, +k: K, s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+p:
      S{lib, sh, means, tc, ex, mse} = s
      shifts.copy(p, cs, cur, tem, k, sh, means, ex, mse, copy(64n, 0, cur, lib, tc))

@unsafe def shifts.copy(p: Nat, +cs: U32, +cur: U32, +tem: F32, +k: K, sh: Array<F32>, means: Array<F32>, ex: Array<U32>, mse: Array<F32>, r: Array<F32> & Array<F32>) -> S:
  (lib, tc) = r
  shifts.mean(p, cs, cur, tem, k, lib, sh, tc, ex, mse, fget(means, cs))

@unsafe def shifts.mean(p: Nat, +cs: U32, +cur: U32, +tem: F32, +k: K, lib: Array<F32>, sh: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, r: Array<F32> & F32) -> S:
  K{_, +db, _, _, _, _, _} = k
  (means, +m) = r
  shifts.case(p, cs, cur, tem, k, sh, means, mse, shift.case(F32.is_ne(m, 0.0), cur, cs, (m - tem : F32), db, lib, tc, ex))

@unsafe def shifts.case(p: Nat, +cs: U32, +cur: U32, +tem: F32, +k: K, sh: Array<F32>, means: Array<F32>, mse: Array<F32>, r: Array<F32> & Array<F32> & Array<U32>) -> S:
  K{_, _, _, _, +inv, _, _} = k
  (lib, tc, ex) = r
  shifts.score(p, cs, cur, tem, k, lib, means, ex, score.fin(cs, inv, mse, wmse(64n, cs, 0, 0.0, sh, tc)))

@unsafe def shifts.score(p: Nat, +cs: U32, +cur: U32, +tem: F32, +k: K, lib: Array<F32>, means: Array<F32>, ex: Array<U32>, r: Array<F32> & Array<F32> & Array<F32>) -> S:
  (sh, tc, mse) = r
  shifts(p, (cs + 1 : U32), cur, tem, k, S{lib, sh, means, tc, ex, mse})

# the current_shift loop when num_template_exceed is 0: CASE 3 compares the
# template itself, CASE 4 a copy raised to test_noise_db
@unsafe def shifts0(c: Nat, +cs: U32, +cur: U32, +k: K, s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+p:
      S{lib, sh, means, tc, ex, mse} = s
      shifts0.mean(p, cs, cur, k, lib, sh, tc, ex, mse, fget(means, cs))

@unsafe def shifts0.mean(p: Nat, +cs: U32, +cur: U32, +k: K, lib: Array<F32>, sh: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, r: Array<F32> & F32) -> S:
  (means, +m) = r
  shifts0.case(F32.is_ne(m, 0.0), p, cs, cur, k, lib, sh, means, tc, ex, mse)

@unsafe def shifts0.case(nz: Bool, p: Nat, +cs: U32, +cur: U32, +k: K, lib: Array<F32>, sh: Array<F32>, means: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>) -> S:
  match nz:
    case True{}:
      K{_, _, _, _, +inv, _, _} = k
      shifts0.c3(p, cs, cur, k, means, tc, ex, score.fin(cs, inv, mse, wmse(64n, cs, cur, 0.0, sh, lib)))
    case False{}:
      K{_, +db, _, _, _, _, _} = k
      shifts0.c4(p, cs, cur, k, sh, means, ex, mse, shifts0.low(cur, db, copy(64n, 0, cur, lib, tc)))

@unsafe def shifts0.low(+cur: U32, +db: F32, r: Array<F32> & Array<F32>) -> Array<F32> & Array<F32>:
  (lib, tc) = r
  lowto(64n, 0, cur, db, lib, tc)

@unsafe def shifts0.c3(p: Nat, +cs: U32, +cur: U32, +k: K, means: Array<F32>, tc: Array<F32>, ex: Array<U32>, r: Array<F32> & Array<F32> & Array<F32>) -> S:
  (sh, lib, mse) = r
  shifts0(p, (cs + 1 : U32), cur, k, S{lib, sh, means, tc, ex, mse})

@unsafe def shifts0.c4(p: Nat, +cs: U32, +cur: U32, +k: K, sh: Array<F32>, means: Array<F32>, ex: Array<U32>, mse: Array<F32>, r: Array<F32> & Array<F32>) -> S:
  K{_, _, _, _, +inv, _, _} = k
  (lib, tc) = r
  shifts0.c4s(p, cs, cur, k, lib, means, ex, score.fin(cs, inv, mse, wmse(64n, cs, 0, 0.0, sh, tc)))

@unsafe def shifts0.c4s(p: Nat, +cs: U32, +cur: U32, +k: K, lib: Array<F32>, means: Array<F32>, ex: Array<U32>, r: Array<F32> & Array<F32> & Array<F32>) -> S:
  (sh, tc, mse) = r
  shifts0(p, (cs + 1 : U32), cur, k, S{lib, sh, means, tc, ex, mse})

# template_copy[i] = cur_tp[i] + power_shift where template_exceed[i]
@unsafe def magset(c: Nat, +i: U32, +cur: U32, +ps: F32, lib: Array<F32>, tc: Array<F32>, ex: Array<U32>) -> Array<F32> & Array<F32> & Array<U32>:
  match c:
    case 0n:
      (lib, tc, ex)
    case 1n+p:
      magset.ex(p, i, cur, ps, lib, tc, ex[i])

@unsafe def magset.ex(p: Nat, +i: U32, +cur: U32, +ps: F32, lib: Array<F32>, tc: Array<F32>, r: Array<U32> & U32) -> Array<F32> & Array<F32> & Array<U32>:
  (ex, +e) = r
  magset.at(U32.is_ne(e, 0), p, i, cur, ps, lib, tc, ex)

@unsafe def magset.at(e: Bool, p: Nat, +i: U32, +cur: U32, +ps: F32, lib: Array<F32>, tc: Array<F32>, ex: Array<U32>) -> Array<F32> & Array<F32> & Array<U32>:
  match e:
    case True{}:
      magset.set(p, i, cur, ps, tc, ex, fget(lib, (cur + i : U32)))
    case False{}:
      magset(p, (i + 1 : U32), cur, ps, lib, tc, ex)

@unsafe def magset.set(p: Nat, +i: U32, +cur: U32, +ps: F32, tc: Array<F32>, ex: Array<U32>, r: Array<F32> & F32) -> Array<F32> & Array<F32> & Array<U32>:
  (lib, +x) = r
  magset(p, (i + 1 : U32), cur, ps, lib, fset(tc, i, (x + ps : F32)), ex)

type M is Type:
  M{lib: Array<F32>, sh: Array<F32>, tc: Array<F32>, ex: Array<U32>, mag: Array<F32>}

# the magnitude loop: for (j = 0, mag_db = -5.0f; mag_db <= 5.0f; mag_db += 0.5f)
@unsafe def mags(+j: U32, +mdb: F32, +mi: U32, +cur: U32, +apr: F32, +inv: F32, m: M) -> M:
  mags.go(F32.is_le(mdb, 5.0), j, mdb, mi, cur, apr, inv, m)

@unsafe def mags.go(more: Bool, +j: U32, +mdb: F32, +mi: U32, +cur: U32, +apr: F32, +inv: F32, m: M) -> M:
  match more:
    case True{}:
      M{lib, sh, tc, ex, mag} = m
      mags.set(j, mdb, mi, cur, apr, inv, sh, mag, magset(64n, 0, cur, (apr + mdb : F32), lib, tc, ex))
    case False{}:
      m

@unsafe def mags.set(+j: U32, +mdb: F32, +mi: U32, +cur: U32, +apr: F32, +inv: F32, sh: Array<F32>, mag: Array<F32>, r: Array<F32> & Array<F32> & Array<U32>) -> M:
  (lib, tc, ex) = r
  mags.score(j, mdb, mi, cur, apr, inv, lib, ex, score.fin(j, inv, mag, wmse(64n, mi, 0, 0.0, sh, tc)))

@unsafe def mags.score(+j: U32, +mdb: F32, +mi: U32, +cur: U32, +apr: F32, +inv: F32, lib: Array<F32>, ex: Array<U32>, r: Array<F32> & Array<F32> & Array<F32>) -> M:
  (sh, tc, mag) = r
  mags((j + 1 : U32), (mdb + 0.5 : F32), mi, cur, apr, inv, M{lib, sh, tc, ex, mag})

# the template loop's state
type R is Type:
  R{lib: Array<F32>, sh: Array<F32>, means: Array<F32>, tc: Array<F32>, ex: Array<U32>,
    mse: Array<F32>, mag: Array<F32>, mins: Array<F32>}

# template t (C: cur_tp = template_profiles_db + t * profile_size)
@unsafe def tmpl(+t: U32, +k: K, r: R) -> R:
  R{lib, sh, means, tc, ex, mse, mag, mins} = r
  tmpl.peak(t, k, sh, means, tc, zero(64n, 0, ex), mse, mag, mins, peak1(63n, (t * 64 : U32), lib))

@unsafe def tmpl.peak(+t: U32, +k: K, sh: Array<F32>, means: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, mins: Array<F32>, r: Array<F32> & F32) -> R:
  K{_, _, _, +tp, _, _, _} = k
  (lib, +tpk) = r
  tmpl.tn(t, k, sh, means, tc, ex, mse, mag, mins, fget(tpow(64n, (t * 64 : U32), (tp - tpk : F32), lib), (t * 64 : U32)))

@unsafe def tmpl.tn(+t: U32, +k: K, sh: Array<F32>, means: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, mins: Array<F32>, r: Array<F32> & F32) -> R:
  (lib, +x0) = r
  tmpl.tn2(t, k, x0, sh, means, tc, ex, mse, mag, mins, fget(lib, (t * 64 + 63 : U32)))

# template_noise, noise_shift2, then the log pass
@unsafe def tmpl.tn2(+t: U32, +k: K, +x0: F32, sh: Array<F32>, means: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, mins: Array<F32>, r: Array<F32> & F32) -> R:
  K{+tnoise, +db, +db3, _, _, _, _} = k
  (lib, +x63) = r
  tmpl.log(t, k, sh, means, tc, mse, mag, mins, tlog(64n, (t * 64 : U32), 0, (tnoise - (x0 + x63 : F32) * 0.5 : F32), db, db3, 0, 0.0, lib, ex))

@unsafe def tmpl.log(+t: U32, +k: K, sh: Array<F32>, means: Array<F32>, tc: Array<F32>, mse: Array<F32>, mag: Array<F32>, mins: Array<F32>, r: Array<F32> & Array<U32> & U32 & F32) -> R:
  (lib, ex, n0, s0) = r
  +n = n0
  +sum = s0
  +tem = (sum / U32.to_f32(n) : F32)
  tmpl.min(t, k, n, tem, mag, mins, tmpl.sh(U32.is_ne(n, 0), t, tem, k, S{lib, sh, means, tc, ex, mse}))

# template_exceed_mean is only used (and only set, in the C) when n > 0
@unsafe def tmpl.sh(nz: Bool, +t: U32, +tem: F32, +k: K, s: S) -> S:
  match nz:
    case True{}:
      K{_, _, _, _, _, +ss, _} = k
      shifts(U32.to_nat(ss), 0, (t * 64 : U32), tem, k, s)
    case False{}:
      K{_, _, _, _, _, +ss, _} = k
      shifts0(U32.to_nat(ss), 0, (t * 64 : U32), k, s)

# the range shift with the least MSE
@unsafe def tmpl.min(+t: U32, +k: K, +n: U32, +tem: F32, mag: Array<F32>, mins: Array<F32>, s: S) -> R:
  K{_, _, _, _, _, +ss, _} = k
  S{lib, sh, means, tc, ex, mse} = s
  tmpl.mi(t, k, n, tem, lib, sh, means, tc, ex, mag, mins, amin1(U32.to_nat((ss - 1 : U32)), mse))

@unsafe def tmpl.mi(+t: U32, +k: K, +n: U32, +tem: F32, lib: Array<F32>, sh: Array<F32>, means: Array<F32>, tc: Array<F32>, ex: Array<U32>, mag: Array<F32>, mins: Array<F32>, r: Array<F32> & F32 & U32) -> R:
  (mse, m0, mi0) = r
  +mi = mi0
  tmpl.cp(t, k, n, tem, mi, sh, means, ex, mse, mag, mins, copy(64n, 0, (t * 64 : U32), lib, tc))

@unsafe def tmpl.cp(+t: U32, +k: K, +n: U32, +tem: F32, +mi: U32, sh: Array<F32>, means: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, mins: Array<F32>, r: Array<F32> & Array<F32>) -> R:
  (lib, tc) = r
  tmpl.mean(t, k, n, tem, mi, lib, sh, tc, ex, mse, mag, mins, fget(means, mi))

@unsafe def tmpl.mean(+t: U32, +k: K, +n: U32, +tem: F32, +mi: U32, lib: Array<F32>, sh: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, mins: Array<F32>, r: Array<F32> & F32) -> R:
  (means, +m) = r
  tmpl.case(F32.is_ne(m, 0.0), U32.is_ne(n, 0), t, k, (m - tem : F32), mi, means, mse, mins, M{lib, sh, tc, ex, mag})

# if test_exceed_means[min_MSE_index] != 0: the magnitude scaling loop (when
# n > 0), then the least of mag_shift_scores; else the MSE of the template
# raised to test_noise_db
@unsafe def tmpl.case(nz: Bool, nte: Bool, +t: U32, +k: K, +apr: F32, +mi: U32, means: Array<F32>, mse: Array<F32>, mins: Array<F32>, m: M) -> R:
  match nz:
    case True{}:
      tmpl.flag(t, means, mse, mins, tmpl.mags(nte, t, k, apr, mi, m))
    case False{}:
      K{_, +db, _, _, _, _, _} = k
      M{lib, sh, tc, ex, mag} = m
      tmpl.low(t, k, mi, sh, means, ex, mse, mag, mins, lowto(64n, 0, (t * 64 : U32), db, lib, tc))

@unsafe def tmpl.mags(nte: Bool, +t: U32, +k: K, +apr: F32, +mi: U32, m: M) -> M:
  match nte:
    case True{}:
      K{_, _, _, _, +inv, _, _} = k
      mags(0, F32.neg(5.0), mi, (t * 64 : U32), apr, inv, m)
    case False{}:
      m

# mag_shift_scores_flag: minimum_MSE_score[t] = the least of the 21 scores
@unsafe def tmpl.flag(+t: U32, means: Array<F32>, mse: Array<F32>, mins: Array<F32>, m: M) -> R:
  M{lib, sh, tc, ex, mag} = m
  tmpl.flag.at(t, lib, sh, means, tc, ex, mse, mins, amin1(20n, mag))

@unsafe def tmpl.flag.at(+t: U32, lib: Array<F32>, sh: Array<F32>, means: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mins: Array<F32>, r: Array<F32> & F32 & U32) -> R:
  (mag, v, m0) = r
  R{lib, sh, means, tc, ex, mse, mag, fset(mins, t, v)}

@unsafe def tmpl.low(+t: U32, +k: K, +mi: U32, sh: Array<F32>, means: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, mins: Array<F32>, r: Array<F32> & Array<F32>) -> R:
  K{_, _, _, _, +inv, _, _} = k
  (lib, tc) = r
  tmpl.low.at(lib, means, ex, mse, mag, score.fin(t, inv, mins, wmse(64n, mi, 0, 0.0, sh, tc)))

@unsafe def tmpl.low.at(lib: Array<F32>, means: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, r: Array<F32> & Array<F32> & Array<F32>) -> R:
  (sh, tc, mins) = r
  R{lib, sh, means, tc, ex, mse, mag, mins}

@unsafe def tmpls(c: Nat, +t: U32, +k: K, r: R) -> R:
  match c:
    case 0n:
      r
    case 1n+p:
      tmpls(p, (t + 1 : U32), k, tmpl(t, k, r))

# pm_kernel, before the template loop
# ----------------------------------

# test_exceed_means[cs] for each shift: the mean of the shifted pattern's
# pixels above twice test noise
@unsafe def tmeans(c: Nat, +cs: U32, +hs: U32, +db3: F32, sh: Array<F32>, ms: Array<F32>) -> Array<F32> & Array<F32>:
  match c:
    case 0n:
      (sh, ms)
    case 1n+p:
      +low = U32.is_lt(cs, hs)
      tmeans.at(p, cs, hs, db3, ms, above(Bool.pick(U32, low, hs, cs), Bool.pick(U32, low, (cs + 64 : U32), (hs + 64 : U32)), db3, 0, 0.0, sh))

@unsafe def tmeans.at(p: Nat, +cs: U32, +hs: U32, +db3: F32, ms: Array<F32>, r: Array<F32> & U32 & F32) -> Array<F32> & Array<F32>:
  (sh, n0, s0) = r
  +n = n0
  +sum = s0
  tmeans(p, (cs + 1 : U32), hs, db3, sh, fset(ms, cs, Bool.pick(F32, U32.is_ne(n, 0), (sum / U32.to_f32(n) : F32), 0.0)))

def kernel.fin.at(lib: Array<F32>, sh: Array<F32>, means: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, r: Array<F32> & F32 & U32) -> R & U32:
  (mins, m0, mi) = r
  (R{lib, sh, means, tc, ex, mse, mag, mins}, mi)

# the final match: the template with the least minimum_MSE_score
def kernel.fin(r: R) -> R & U32:
  R{lib, sh, means, tc, ex, mse, mag, mins} = r
  kernel.fin.at(lib, sh, means, tc, ex, mse, mag, amin1(59n, mins))

# shift_size = roundf(64 / 3.0f), as pm_init_data computes it
def shift_size() -> U32:
  +x = (64.0 / 3.0 : F32)
  Bool.pick(U32, F32.is_lt((x - I32.to_f32(I32.of_f32(x)) : F32), 0.5), I32.of_f32(floor(x)), I32.of_f32(ceil(x)))

# pm_kernel: the noise levels, the shifted test pattern and its means, then
# the templates; gives back the state and match_index
@unsafe def kernel(d: D) -> D & U32:
  D{lib, src, pat, noise, sh, ms, tc, ex, mse, mag, mins} = d
  kernel.p0(lib, src, noise, sh, ms, tc, ex, mse, mag, mins, fget(pat, 0))

@unsafe def kernel.p0(lib: Array<F32>, src: Array<F32>, noise: Array<F32>, sh: Array<F32>, ms: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, mins: Array<F32>, r: Array<F32> & F32) -> D & U32:
  (pat, +p0) = r
  kernel.p63(p0, lib, src, noise, sh, ms, tc, ex, mse, mag, mins, fget(pat, 63))

@unsafe def kernel.p63(+p0: F32, lib: Array<F32>, src: Array<F32>, noise: Array<F32>, sh: Array<F32>, ms: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, mins: Array<F32>, r: Array<F32> & F32) -> D & U32:
  (pat, +p63) = r
  +tnoise = ((pow10f((p0 * TENTH() : F32)) + pow10f((p63 * TENTH() : F32)) : F32) * 0.5 : F32)
  +ss = shift_size()
  +hs = I32.of_f32(ceil((I32.to_f32(ss) / 2.0 : F32)))
  +db = Bool.pick(F32, F32.is_eq(tnoise, 0.0), F32.neg(100.0), (10.0 * log10f(fabs(tnoise)) : F32))
  +inv = (1.0 / 64.0 : F32)
  kernel.peak(tnoise, db, inv, ss, hs, lib, src, sh, ms, tc, ex, mse, mag, mins, fill(64n, 0, db, noise), peak1(63n, 0, pat))

@unsafe def kernel.peak(+tnoise: F32, +db: F32, +inv: F32, +ss: U32, +hs: U32, lib: Array<F32>, src: Array<F32>, sh: Array<F32>, ms: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, mins: Array<F32>, noise: Array<F32>, r: Array<F32> & F32) -> D & U32:
  (pat, +tpeak) = r
  +k : K = K{tnoise, db, (db + 3.0 : F32), tpeak, inv, ss, hs}
  kernel.sh1(k, lib, src, ms, tc, ex, mse, mag, mins, pat, copy(U32.to_nat(hs), 0, 0, noise, sh))

@unsafe def kernel.sh1(+k: K, lib: Array<F32>, src: Array<F32>, ms: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, mins: Array<F32>, pat: Array<F32>, r: Array<F32> & Array<F32>) -> D & U32:
  K{_, _, _, _, _, _, +hs} = k
  (noise, sh) = r
  kernel.sh2(k, lib, src, ms, tc, ex, mse, mag, mins, noise, copy(64n, hs, 0, pat, sh))

@unsafe def kernel.sh2(+k: K, lib: Array<F32>, src: Array<F32>, ms: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, mins: Array<F32>, noise: Array<F32>, r: Array<F32> & Array<F32>) -> D & U32:
  K{_, _, _, _, _, _, +hs} = k
  (pat, sh) = r
  kernel.sh3(k, lib, src, pat, ms, tc, ex, mse, mag, mins, copy(U32.to_nat(hs), (hs + 64 : U32), 0, noise, sh))

@unsafe def kernel.sh3(+k: K, lib: Array<F32>, src: Array<F32>, pat: Array<F32>, ms: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, mins: Array<F32>, r: Array<F32> & Array<F32>) -> D & U32:
  K{_, +db, +db3, _, _, +ss, +hs} = k
  (noise, sh) = r
  kernel.ms(k, lib, src, pat, noise, tc, ex, mse, mag, mins, tmeans(U32.to_nat(ss), 0, hs, db3, clamp(64n, hs, db, sh), ms))

@unsafe def kernel.ms(+k: K, lib: Array<F32>, src: Array<F32>, pat: Array<F32>, noise: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, mins: Array<F32>, r: Array<F32> & Array<F32>) -> D & U32:
  (sh, ms) = r
  kernel.end(src, pat, noise, kernel.fin(tmpls(60n, 0, k, R{lib, sh, ms, tc, ex, mse, mag, mins})))

def kernel.end(src: Array<F32>, pat: Array<F32>, noise: Array<F32>, r: R & U32) -> D & U32:
  (rr, +mi) = r
  R{lib, sh, ms, tc, ex, mse, mag, mins} = rr
  (D{lib, src, pat, noise, sh, ms, tc, ex, mse, mag, mins}, mi)

# pm_main(k)
# ----------

# pm_init_lib: template t of run k is TACLeBench's template (t + k) mod 60,
# copied into the working library
@unsafe def initlib(c: Nat, +t: U32, +k: U32, src: Array<F32>, lib: Array<F32>) -> Array<F32> & Array<F32>:
  match c:
    case 0n:
      (src, lib)
    case 1n+p:
      initlib.at(p, t, k, copy(64n, (t * 64 : U32), ((t + k) % 60 * 64 : U32), src, lib))

@unsafe def initlib.at(p: Nat, +t: U32, +k: U32, r: Array<F32> & Array<F32>) -> Array<F32> & Array<F32>:
  (src, lib) = r
  initlib(p, (t + 1 : U32), k, src, lib)

# h = h * 31 + the bits of minimum_MSE_score[0 .. 59]
@unsafe def hmins(c: Nat, +i: U32, +h: U32, a: Array<F32>) -> Array<F32> & U32:
  match c:
    case 0n:
      (a, h)
    case 1n+p:
      hmins.at(p, i, h, fget(a, i))

@unsafe def hmins.at(p: Nat, +i: U32, +h: U32, r: Array<F32> & F32) -> Array<F32> & U32:
  (a, +x) = r
  hmins(p, (i + 1 : U32), (h * 31 + F32.bits(x) : U32), a)

@unsafe def run1(+k: U32, +h: U32, d: D) -> D & U32:
  D{lib, src, pat, noise, sh, ms, tc, ex, mse, mag, mins} = d
  run1.lib(h, pat, noise, sh, ms, tc, ex, mse, mag, mins, initlib(60n, 0, k, src, lib))

@unsafe def run1.lib(+h: U32, pat: Array<F32>, noise: Array<F32>, sh: Array<F32>, ms: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, mins: Array<F32>, r: Array<F32> & Array<F32>) -> D & U32:
  (src, lib) = r
  run1.k(h, kernel(D{lib, src, pat, noise, sh, ms, tc, ex, mse, mag, mins}))

@unsafe def run1.k(+h: U32, r: D & U32) -> D & U32:
  (d, +mi) = r
  D{lib, src, pat, noise, sh, ms, tc, ex, mse, mag, mins} = d
  run1.h(mi, lib, src, pat, noise, sh, ms, tc, ex, mse, mag, hmins(60n, 0, h, mins))

@unsafe def run1.h(+mi: U32, lib: Array<F32>, src: Array<F32>, pat: Array<F32>, noise: Array<F32>, sh: Array<F32>, ms: Array<F32>, tc: Array<F32>, ex: Array<U32>, mse: Array<F32>, mag: Array<F32>, r: Array<F32> & U32) -> D & U32:
  (mins, +h) = r
  (D{lib, src, pat, noise, sh, ms, tc, ex, mse, mag, mins}, (h * 31 + mi : U32))

@unsafe def runs(n: Nat, +k: U32, +h: U32, d: D) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, run1(k, h, d))

@unsafe def runs.at(p: Nat, +k: U32, r: D & U32) -> U32:
  (d, +h) = r
  runs(p, (k + 1 : U32), h, d)

# The input (C: pm_lib_data, pm_pattern_data[0]): each float's bits as 8 hex
# digits, a template a line
# ---------------------------------------------------------------------------

def hex(+c: U32) -> U32:
  Bool.pick(U32, U32.is_le(c, 57), (c - 48 : U32), (c - 87 : U32))

def num(c: Nat, s: String, +v: U32) -> String & U32:
  match c:
    case 0n:
      (s, v)
    case 1n+p:
      match s:
        case SCon{ch, t}:
          num(p, t, (v * 16 + hex(Char.to_u32(ch)) : U32))
        case SNil{}:
          (SNil{}, v)

@unsafe def load(c: Nat, s: String, +i: U32, a: Array<F32>) -> Array<F32>:
  match c:
    case 0n:
      a
    case 1n+p:
      load.at(p, i, a, num(8n, s, 0))

@unsafe def load.at(p: Nat, +i: U32, a: Array<F32>, r: String & U32) -> Array<F32>:
  (s, +u) = r
  load(p, s, (i + 1 : U32), fset(a, i, F32.of_bits(u)))

def row0() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row1() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row2() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row3() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row4() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row5() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row6() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row7() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row8() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row9() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row10() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row11() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row12() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000424800004248000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row13() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000424800004248000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row14() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000424800004248000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row15() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000424800004248000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row16() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row17() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row18() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row19() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row20() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row21() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row22() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row23() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row24() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row25() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row26() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row27() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row28() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000424800004248000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row29() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000424800004248000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row30() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000424800004248000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row31() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000424800004248000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row32() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row33() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row34() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row35() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row36() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row37() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row38() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row39() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row40() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row41() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row42() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row43() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row44() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000424800004248000041200000412000004248000042480000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row45() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000424800004248000041200000412000004248000042480000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row46() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000424800004248000041200000412000004248000042480000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row47() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000424800004248000041200000412000004248000042480000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row48() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row49() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row50() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row51() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row52() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row53() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000424800004248000041200000412000004120000041200000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row54() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row55() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row56() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row57() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000041200000412000004120000041200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row58() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004120000041200000412000004120000042480000424800004120000041200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def row59() -> String:
  "3dcccccd3dcccccd3dcccccd3dcccccd41200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000412000004120000041200000412000004248000042480000412000004120000042480000424800004120000041200000424800004248000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000004120000041200000412000003dcccccd3dcccccd3dcccccd3dcccccd"

def pat0() -> String:
  "3dcccccd3dceddce3dd46fdf3dcb687e411c5a47411f53114123ced9411c6d9c4122089a411e13554121c361411c7b0141204674411995df411e6c0d41217a78411ef909424cf2474245798c41188f32411c0f08424c38ef42478c154121367a41230553411936ed411defdd411dbf0a411cbdee411f6ad34124de01411fe0804123ed91411dc5ac41200625411d7ea64121e0df411f3238412189374122233a411fbfdb4122d845412763f14121adac411ff6554122ebee41202de0411c751b41218db9411ffbe7411f1dbd412415b54125f694411e53ed412054ca411d6a6041222d7741186eeb41232b024120b3683dcddf013dd1c53f3dcbaccf3dcc412f"

def lib(a: Array<F32>) -> Array<F32>:
  a = load(64n, row0(), 0, a)
  a = load(64n, row1(), 64, a)
  a = load(64n, row2(), 128, a)
  a = load(64n, row3(), 192, a)
  a = load(64n, row4(), 256, a)
  a = load(64n, row5(), 320, a)
  a = load(64n, row6(), 384, a)
  a = load(64n, row7(), 448, a)
  a = load(64n, row8(), 512, a)
  a = load(64n, row9(), 576, a)
  a = load(64n, row10(), 640, a)
  a = load(64n, row11(), 704, a)
  a = load(64n, row12(), 768, a)
  a = load(64n, row13(), 832, a)
  a = load(64n, row14(), 896, a)
  a = load(64n, row15(), 960, a)
  a = load(64n, row16(), 1024, a)
  a = load(64n, row17(), 1088, a)
  a = load(64n, row18(), 1152, a)
  a = load(64n, row19(), 1216, a)
  a = load(64n, row20(), 1280, a)
  a = load(64n, row21(), 1344, a)
  a = load(64n, row22(), 1408, a)
  a = load(64n, row23(), 1472, a)
  a = load(64n, row24(), 1536, a)
  a = load(64n, row25(), 1600, a)
  a = load(64n, row26(), 1664, a)
  a = load(64n, row27(), 1728, a)
  a = load(64n, row28(), 1792, a)
  a = load(64n, row29(), 1856, a)
  a = load(64n, row30(), 1920, a)
  a = load(64n, row31(), 1984, a)
  a = load(64n, row32(), 2048, a)
  a = load(64n, row33(), 2112, a)
  a = load(64n, row34(), 2176, a)
  a = load(64n, row35(), 2240, a)
  a = load(64n, row36(), 2304, a)
  a = load(64n, row37(), 2368, a)
  a = load(64n, row38(), 2432, a)
  a = load(64n, row39(), 2496, a)
  a = load(64n, row40(), 2560, a)
  a = load(64n, row41(), 2624, a)
  a = load(64n, row42(), 2688, a)
  a = load(64n, row43(), 2752, a)
  a = load(64n, row44(), 2816, a)
  a = load(64n, row45(), 2880, a)
  a = load(64n, row46(), 2944, a)
  a = load(64n, row47(), 3008, a)
  a = load(64n, row48(), 3072, a)
  a = load(64n, row49(), 3136, a)
  a = load(64n, row50(), 3200, a)
  a = load(64n, row51(), 3264, a)
  a = load(64n, row52(), 3328, a)
  a = load(64n, row53(), 3392, a)
  a = load(64n, row54(), 3456, a)
  a = load(64n, row55(), 3520, a)
  a = load(64n, row56(), 3584, a)
  a = load(64n, row57(), 3648, a)
  a = load(64n, row58(), 3712, a)
  a = load(64n, row59(), 3776, a)
  a

def run(+n: Nat) -> String:
  src = lib(Array.new(F32, 12n, 0.0))
  pat = load(64n, pat0(), 0, Array.new(F32, 6n, 0.0))
  d : D = D{Array.new(F32, 12n, 0.0), src, pat, Array.new(F32, 6n, 0.0), Array.new(F32, 7n, 0.0),
    Array.new(F32, 5n, 0.0), Array.new(F32, 6n, 0.0), Array.new(U32, 6n, 0), Array.new(F32, 5n, 0.0),
    Array.new(F32, 5n, 0.0), Array.new(F32, 7n, 0.0)}
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, d))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(5500n, List.length(&1, String, args))))
