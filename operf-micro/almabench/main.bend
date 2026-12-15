# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of operf-micro's almabench benchmark (OCamlPro/operf-micro @
# 037f56c493, share/operf-micro/benchmarks/almabench/almabench.ml, Shawn
# Wagner's OCaml version of ALMABENCH 1.0.1); deviations in
# operf-micro/README.md.
# Licence: MIT (LICENSES/operf-micro-MIT); ALMABENCH itself is public domain
# ("No rights reserved", its header).
#
# almabench: the daily ephemeris of the eight planets (Simon, Bretagnon et
# al., A&A 282, 663, 1994): for each day, each planet's mean Keplerian
# elements, 9 + 10 trigonometric perturbation terms, Kepler's equation by
# Newton's iteration, the position and velocity, and its right ascension
# and declination. DAYS days from J2000 + 1, DAYS being 250,000 times the
# number of command-line words (operf-micro: 20 to 100 days a run). Prints
# the first day's right ascension and declination of each planet, then the
# sums over all days and planets of the right ascensions, the declinations
# and the velocities' components. F32 throughout (OCaml: double); the
# expected output is the reference in single precision
# (operf-micro/reference/almabench/almabench_f32.ml).

import Base

def PIC() -> F32:
  3.14159265358979323846

def J2000() -> F32:
  2451545.0

def JMILLENIA() -> F32:
  365250.0

def TWOPI() -> F32:
  (2.0 * PIC() : F32)

def A2R() -> F32:
  (PIC() / 648000.0 : F32)

def R2H() -> F32:
  (12.0 / PIC() : F32)

def R2D() -> F32:
  (180.0 / PIC() : F32)

def GAUSSK() -> F32:
  0.01720209895

def SINEPS() -> F32:
  0.3977771559319137

def COSEPS() -> F32:
  0.9174820620691818

# a row of the mean-element tables: the constant, t and t^2 coefficients
type Tri is Data:
  Tri{x0: F32, x1: F32, x2: F32}

# a perturbation term: kp (or kq), ca (or cl), sa (or sl)
type Term is Data:
  Term{k: F32, c: F32, s: F32}

# one planet's rows of the tables a, dlm, e, pi, dinc, omega, amas, and its
# 9 terms of the semi-major axis (kp, ca, sa) and 10 of the mean longitude
# (kq, cl, sl)
type Planet is Data:
  Planet{a: Tri, dlm: Tri, e: Tri, pr: Tri, dinc: Tri, omega: Tri, amas: F32,
    ta: List<&2, Term>, tl: List<&2, Term>}

def planet0() -> Planet:
  Planet{Tri{0.3870983098, 0.0, 0.0},
    Tri{252.25090552, 5381016286.88982, F32.neg(1.92789)},
    Tri{0.2056317526, 0.0002040653, F32.neg(28349.0e-10)},
    Tri{77.45611904, 5719.11590, F32.neg(4.83016)},
    Tri{7.00498625, F32.neg(214.25629), 0.28977},
    Tri{48.33089304, F32.neg(4515.21727), F32.neg(31.79892)},
    6023600.0,
    [Term{69613.0, 4.0, F32.neg(29.0)}, Term{75645.0, F32.neg(13.0), F32.neg(1.0)}, Term{88306.0, 11.0, 9.0}, Term{59899.0, F32.neg(9.0), 6.0}, Term{15746.0, F32.neg(9.0), F32.neg(6.0)}, Term{71087.0, F32.neg(3.0), 5.0}, Term{142173.0, F32.neg(1.0), 4.0}, Term{3086.0, 4.0, 0.0}, Term{0.0, 0.0, 0.0}],
    [Term{3086.0, 21.0, F32.neg(342.0)}, Term{15746.0, F32.neg(95.0), 136.0}, Term{69613.0, F32.neg(157.0), F32.neg(23.0)}, Term{59899.0, 41.0, 62.0}, Term{75645.0, F32.neg(5.0), 66.0}, Term{88306.0, 42.0, F32.neg(52.0)}, Term{12661.0, 23.0, F32.neg(33.0)}, Term{2658.0, 30.0, 17.0}, Term{0.0, 0.0, 0.0}, Term{0.0, 0.0, 0.0}]}

def planet1() -> Planet:
  Planet{Tri{0.7233298200, 0.0, 0.0},
    Tri{181.97980085, 2106641364.33548, 0.59381},
    Tri{0.0067719164, F32.neg(0.0004776521), 98127.0e-10},
    Tri{131.56370300, 175.48640, F32.neg(498.48184)},
    Tri{3.39466189, F32.neg(30.84437), F32.neg(11.67836)},
    Tri{76.67992019, F32.neg(10008.48154), F32.neg(51.32614)},
    408523.5,
    [Term{21863.0, F32.neg(156.0), F32.neg(48.0)}, Term{32794.0, 59.0, F32.neg(125.0)}, Term{26934.0, F32.neg(42.0), F32.neg(26.0)}, Term{10931.0, 6.0, F32.neg(37.0)}, Term{26250.0, 19.0, 18.0}, Term{43725.0, F32.neg(20.0), F32.neg(13.0)}, Term{53867.0, F32.neg(10.0), F32.neg(20.0)}, Term{28939.0, F32.neg(12.0), F32.neg(2.0)}, Term{0.0, 0.0, 0.0}],
    [Term{21863.0, F32.neg(160.0), 524.0}, Term{32794.0, F32.neg(313.0), F32.neg(149.0)}, Term{10931.0, F32.neg(235.0), F32.neg(35.0)}, Term{73.0, 60.0, 117.0}, Term{4387.0, F32.neg(74.0), 151.0}, Term{26934.0, F32.neg(76.0), 122.0}, Term{1473.0, F32.neg(27.0), F32.neg(71.0)}, Term{2157.0, 34.0, F32.neg(62.0)}, Term{0.0, 0.0, 0.0}, Term{0.0, 0.0, 0.0}]}

def planet2() -> Planet:
  Planet{Tri{1.0000010178, 0.0, 0.0},
    Tri{100.46645683, 1295977422.83429, F32.neg(2.04411)},
    Tri{0.0167086342, F32.neg(0.0004203654), F32.neg(0.0000126734)},
    Tri{102.93734808, 11612.35290, 53.27577},
    Tri{0.0, 469.97289, F32.neg(3.35053)},
    Tri{174.87317577, F32.neg(8679.27034), 15.34191},
    328900.5,
    [Term{16002.0, 64.0, F32.neg(150.0)}, Term{21863.0, F32.neg(152.0), F32.neg(46.0)}, Term{32004.0, 62.0, 68.0}, Term{10931.0, F32.neg(8.0), 54.0}, Term{14529.0, 32.0, 14.0}, Term{16368.0, F32.neg(41.0), 24.0}, Term{15318.0, 19.0, F32.neg(28.0)}, Term{32794.0, F32.neg(11.0), 22.0}, Term{0.0, 0.0, 0.0}],
    [Term{10.0, F32.neg(325.0), F32.neg(105.0)}, Term{16002.0, F32.neg(322.0), F32.neg(137.0)}, Term{21863.0, F32.neg(79.0), 258.0}, Term{10931.0, 232.0, 35.0}, Term{1473.0, F32.neg(52.0), F32.neg(116.0)}, Term{32004.0, 97.0, F32.neg(88.0)}, Term{4387.0, 55.0, F32.neg(112.0)}, Term{73.0, F32.neg(41.0), F32.neg(80.0)}, Term{0.0, 0.0, 0.0}, Term{0.0, 0.0, 0.0}]}

def planet3() -> Planet:
  Planet{Tri{1.5236793419, 3.0e-10, 0.0},
    Tri{355.43299958, 689050774.93988, 0.94264},
    Tri{0.0934006477, 0.0009048438, F32.neg(80641.0e-10)},
    Tri{336.06023395, 15980.45908, F32.neg(62.32800)},
    Tri{1.84972648, F32.neg(293.31722), F32.neg(8.11830)},
    Tri{49.55809321, F32.neg(10620.90088), F32.neg(230.57416)},
    3098710.0,
    [Term{6345.0, 124.0, F32.neg(621.0)}, Term{7818.0, 621.0, 532.0}, Term{15636.0, F32.neg(145.0), F32.neg(694.0)}, Term{7077.0, 208.0, F32.neg(20.0)}, Term{8184.0, 54.0, 192.0}, Term{14163.0, F32.neg(57.0), F32.neg(94.0)}, Term{1107.0, 30.0, 71.0}, Term{4872.0, 15.0, F32.neg(73.0)}, Term{0.0, 0.0, 0.0}],
    [Term{10.0, 2268.0, 854.0}, Term{6345.0, F32.neg(979.0), F32.neg(205.0)}, Term{7818.0, 802.0, F32.neg(936.0)}, Term{1107.0, 602.0, F32.neg(240.0)}, Term{15636.0, F32.neg(668.0), 140.0}, Term{7077.0, F32.neg(33.0), F32.neg(341.0)}, Term{8184.0, 345.0, F32.neg(97.0)}, Term{532.0, 201.0, F32.neg(232.0)}, Term{10.0, F32.neg(55.0), 536.0}, Term{0.0, 0.0, 0.0}]}

def planet4() -> Planet:
  Planet{Tri{5.2026032092, 19132.0e-10, F32.neg(39.0e-10)},
    Tri{34.35151874, 109256603.77991, F32.neg(30.60378)},
    Tri{0.0484979255, 0.0016322542, F32.neg(0.0000471366)},
    Tri{14.33120687, 7758.75163, 259.95938},
    Tri{1.30326698, F32.neg(71.55890), 11.95297},
    Tri{100.46440702, 6362.03561, 326.52178},
    1047.355,
    [Term{1760.0, F32.neg(23437.0), F32.neg(14614.0)}, Term{1454.0, F32.neg(2634.0), F32.neg(19828.0)}, Term{1167.0, 6601.0, F32.neg(5869.0)}, Term{880.0, 6259.0, 1881.0}, Term{287.0, F32.neg(1507.0), F32.neg(4372.0)}, Term{2640.0, F32.neg(1821.0), F32.neg(2255.0)}, Term{19.0, 2620.0, 782.0}, Term{2047.0, F32.neg(2115.0), 930.0}, Term{1454.0, F32.neg(1489.0), 913.0}],
    [Term{19.0, 7610.0, F32.neg(56980.0)}, Term{1760.0, F32.neg(4997.0), 8016.0}, Term{1454.0, F32.neg(7689.0), 1012.0}, Term{287.0, F32.neg(5841.0), 1448.0}, Term{1167.0, F32.neg(2617.0), F32.neg(3024.0)}, Term{880.0, 1115.0, F32.neg(3710.0)}, Term{574.0, F32.neg(748.0), 318.0}, Term{2640.0, F32.neg(607.0), 503.0}, Term{19.0, 6074.0, 3767.0}, Term{1454.0, 354.0, 577.0}]}

def planet5() -> Planet:
  Planet{Tri{9.5549091915, F32.neg(0.0000213896), 444.0e-10},
    Tri{50.07744430, 43996098.55732, 75.61614},
    Tri{0.0555481426, F32.neg(0.0034664062), F32.neg(0.0000643639)},
    Tri{93.05723748, 20395.49439, 190.25952},
    Tri{2.48887878, 91.85195, F32.neg(17.66225)},
    Tri{113.66550252, F32.neg(9240.19942), F32.neg(66.23743)},
    3498.5,
    [Term{574.0, 62911.0, 139737.0}, Term{0.0, F32.neg(119919.0), 0.0}, Term{880.0, 79336.0, 24667.0}, Term{287.0, 17814.0, 51123.0}, Term{19.0, F32.neg(24241.0), F32.neg(5102.0)}, Term{1760.0, 12068.0, 7429.0}, Term{1167.0, 8306.0, F32.neg(4095.0)}, Term{306.0, F32.neg(4893.0), F32.neg(1976.0)}, Term{574.0, 8902.0, F32.neg(9566.0)}],
    [Term{19.0, F32.neg(18549.0), 138606.0}, Term{574.0, 30125.0, F32.neg(13478.0)}, Term{287.0, 20012.0, F32.neg(4964.0)}, Term{306.0, F32.neg(730.0), 1441.0}, Term{1760.0, 824.0, F32.neg(1319.0)}, Term{12.0, 23.0, F32.neg(1482.0)}, Term{31.0, 1289.0, 427.0}, Term{38.0, F32.neg(352.0), 1236.0}, Term{19.0, F32.neg(14767.0), F32.neg(9167.0)}, Term{574.0, F32.neg(2062.0), F32.neg(1918.0)}]}

def planet6() -> Planet:
  Planet{Tri{19.2184460618, F32.neg(3716.0e-10), 979.0e-10},
    Tri{314.05500511, 15424811.93933, F32.neg(1.75083)},
    Tri{0.0463812221, F32.neg(0.0002729293), 0.0000078913},
    Tri{173.00529106, 3215.56238, F32.neg(34.09288)},
    Tri{0.77319689, F32.neg(60.72723), 1.25759},
    Tri{74.00595701, 2669.15033, 145.93964},
    22869.0,
    [Term{204.0, 389061.0, F32.neg(138081.0)}, Term{0.0, F32.neg(262125.0), 0.0}, Term{177.0, F32.neg(44088.0), 37205.0}, Term{1265.0, 8387.0, F32.neg(49039.0)}, Term{4.0, F32.neg(22976.0), F32.neg(41901.0)}, Term{385.0, F32.neg(2093.0), F32.neg(33872.0)}, Term{200.0, F32.neg(615.0), F32.neg(27037.0)}, Term{208.0, F32.neg(9720.0), F32.neg(12474.0)}, Term{204.0, 6633.0, 18797.0}],
    [Term{4.0, F32.neg(135245.0), 71234.0}, Term{204.0, F32.neg(14594.0), F32.neg(41116.0)}, Term{177.0, 4197.0, 5334.0}, Term{8.0, F32.neg(4030.0), F32.neg(4935.0)}, Term{31.0, F32.neg(5630.0), F32.neg(1848.0)}, Term{200.0, F32.neg(2898.0), 66.0}, Term{1265.0, 2540.0, 434.0}, Term{102.0, F32.neg(306.0), F32.neg(1748.0)}, Term{4.0, 2939.0, 3780.0}, Term{204.0, 1986.0, F32.neg(701.0)}]}

def planet7() -> Planet:
  Planet{Tri{30.1103868694, F32.neg(16635.0e-10), 686.0e-10},
    Tri{304.34866548, 7865503.20744, 0.21103},
    Tri{0.0094557470, 0.0000603263, 0.0},
    Tri{48.12027554, 1050.71912, 27.39717},
    Tri{1.76995259, 8.12333, 0.08135},
    Tri{131.78405702, F32.neg(221.94322), F32.neg(0.78728)},
    19314.0,
    [Term{0.0, F32.neg(412235.0), 0.0}, Term{102.0, F32.neg(157046.0), 28492.0}, Term{106.0, F32.neg(31430.0), 133236.0}, Term{4.0, 37817.0, 69654.0}, Term{98.0, F32.neg(9740.0), 52322.0}, Term{1367.0, F32.neg(13.0), F32.neg(49577.0)}, Term{487.0, F32.neg(7449.0), F32.neg(26430.0)}, Term{204.0, 9644.0, F32.neg(3593.0)}, Term{0.0, 0.0, 0.0}],
    [Term{4.0, 89948.0, F32.neg(47645.0)}, Term{102.0, 2103.0, 11647.0}, Term{106.0, 8963.0, 2166.0}, Term{8.0, 2695.0, 3194.0}, Term{98.0, 3682.0, 679.0}, Term{1367.0, 1648.0, 0.0}, Term{487.0, 866.0, F32.neg(244.0)}, Term{204.0, F32.neg(154.0), F32.neg(419.0)}, Term{4.0, F32.neg(1963.0), F32.neg(2531.0)}, Term{102.0, F32.neg(283.0), 48.0}]}

def planets() -> List<&2, Planet>:
  [planet0(), planet1(), planet2(), planet3(), planet4(), planet5(), planet6(), planet7()]

# x0 + (x1 + x2 t) t
def poly(r: Tri, +t: F32) -> F32:
  Tri{+x0, +x1, +x2} = r
  (x0 + (x1 + x2 * t) * t : F32)

# (3600 x0 + (x1 + x2 t) t) a2r
def arc(r: Tri, +t: F32) -> F32:
  Tri{+x0, +x1, +x2} = r
  ((3600.0 * x0 + (x1 + x2 * t) * t) * A2R() : F32)

def anpm.out(+a: F32, +w: F32, neg: Bool) -> F32:
  match neg:
    case True{}:
      (w + TWOPI() : F32)
    case False{}:
      (w - TWOPI() : F32)

def anpm.at(+a: F32, +w: F32, big: Bool) -> F32:
  match big:
    case True{}:
      anpm.out(a, w, (a < 0.0 : F32))
    case False{}:
      w

# the angle in -pi <= a < pi
def anpm(+a: F32) -> F32:
  +w = F32.mod(a, TWOPI())
  anpm.at(a, w, (F32.abs(w) >= PIC() : F32))

# c (cos(k dmu)) + s sin(k dmu)
def term(+dmu: F32, r: Term) -> F32:
  Term{+k, +c, +s} = r
  +arg = (k * dmu : F32)
  (c * F32.cos(arg) + s * F32.sin(arg) : F32)

# x += term * 1e-7 for the first c terms; returns the other terms
def lead(ts: List<&2, Term>, c: Nat, +dmu: F32, +x: F32) -> List<&2, Term> & F32:
  match ts c:
    case Nil{} _:
      (Nil{}, x)
    case Con{h, rest} 0n:
      (Con{h, rest}, x)
    case Con{h, rest} 1n+m:
      lead(rest, m, dmu, (x + term(dmu, h) * 0.0000001 : F32))

# x += t * term * 1e-7 for every term
def tail(ts: List<&2, Term>, +dmu: F32, +t: F32, +x: F32) -> F32:
  match ts:
    case Nil{}:
      x
    case Con{h, rest}:
      tail(rest, dmu, t, (x + t * term(dmu, h) * 0.0000001 : F32))

def tail.at(+dmu: F32, +t: F32, r: List<&2, Term> & F32) -> F32:
  (ts, +x) = r
  tail(ts, dmu, t, x)

# the terms of a planet: 8 plain, then the others times t
def perturb(ts: List<&2, Term>, +dmu: F32, +t: F32, +x: F32) -> F32:
  tail.at(dmu, t, lead(ts, 8n, dmu, x))

# Kepler's equation: dae = (am - ae + de sin ae) / (1 - de cos ae)
def kepler.step(+am: F32, +de: F32, +ae: F32) -> F32:
  (((am - ae) + de * F32.sin(ae)) / (1.0 - de * F32.cos(ae)) : F32)

# while k < 10 || |dae| >= 1e-6 (the reference: 1e-12, out of F32's reach):
# ae += dae; c bounds the iterations (10 is all there are at every day run)
def kepler(c: Nat, go: Bool, +k: U32, +am: F32, +de: F32, +ae: F32) -> F32:
  match c go:
    case 0n _:
      ae
    case 1n+r False{}:
      ae
    case 1n+r True{}:
      +dae = kepler.step(am, de, ae)
      +k2 = (k + 1 : U32)
      kepler(r, (k2 < 10 : U32) || (F32.abs(dae) >= 0.000001 : F32), k2, am, de, (ae + dae : F32))

# a body's position and velocity
type PV is Data:
  PV{px: F32, py: F32, pz: F32, vx: F32, vy: F32, vz: F32}

# planetpv at epoch jd (and 0.0)
def planetpv(+jd: F32, p: Planet) -> PV:
  Planet{ra, rdlm, re, rpi, rdinc, romega, +amas, ta, tl} = p
  +t = ((jd - J2000() + 0.0) / JMILLENIA() : F32)
  +dmu = (0.35953620 * t : F32)
  +da = perturb(ta, dmu, t, poly(ra, t))
  +dl = F32.mod(perturb(tl, dmu, t, arc(rdlm, t)), TWOPI())
  +de = poly(re, t)
  +dp = anpm(arc(rpi, t))
  +di = arc(rdinc, t)
  +doh = anpm(arc(romega, t))
  +am = (dl - dp : F32)
  +ae0 = (am + de * F32.sin(am) : F32)
  +ae = kepler(100n, True{}, 0, am, de, ae0)
  +ae2 = (ae / 2.0 : F32)
  +at = (2.0 * F32.atan2((F32.sqrt(((1.0 + de) / (1.0 - de) : F32)) * F32.sin(ae2) : F32), F32.cos(ae2)) : F32)
  +r = (da * (1.0 - de * F32.cos(ae)) : F32)
  +v = (GAUSSK() * F32.sqrt(((1.0 + 1.0 / amas) / (da * da * da) : F32)) : F32)
  +si2 = F32.sin((di / 2.0 : F32))
  +xq = (si2 * F32.cos(doh) : F32)
  +xp = (si2 * F32.sin(doh) : F32)
  +tl2 = (at + dp : F32)
  +xsw = F32.sin(tl2)
  +xcw = F32.cos(tl2)
  +xm2 = (2.0 * (xp * xcw - xq * xsw) : F32)
  +xf = (da / F32.sqrt((1.0 - de * de : F32)) : F32)
  +ci2 = F32.cos((di / 2.0 : F32))
  +xms = ((de * F32.sin(dp) + xsw) * xf : F32)
  +xmc = ((de * F32.cos(dp) + xcw) * xf : F32)
  +xpxq2 = (2.0 * xp * xq : F32)
  +x = (r * (xcw - xm2 * xp) : F32)
  +y = (r * (xsw + xm2 * xq) : F32)
  +z = (r * (F32.neg(xm2) * ci2) : F32)
  +vx = (v * ((F32.neg(1.0) + 2.0 * xp * xp) * xms + xpxq2 * xmc) : F32)
  +vy = (v * ((1.0 - 2.0 * xq * xq) * xmc - xpxq2 * xms) : F32)
  +vz = (v * (2.0 * ci2 * (xp * xms + xq * xmc)) : F32)
  PV{x, (y * COSEPS() - z * SINEPS() : F32), (y * SINEPS() + z * COSEPS() : F32),
    vx, (vy * COSEPS() - vz * SINEPS() : F32), (vy * SINEPS() + vz * COSEPS() : F32)}

def ra.fix(+ra: F32, neg: Bool) -> F32:
  match neg:
    case True{}:
      (ra + 24.0 : F32)
    case False{}:
      ra

# radecdist: right ascension (hours) and declination (degrees); the
# velocity's components summed
type RD is Data:
  RD{ra: F32, dec: F32, vs: F32}

def radec(s: PV) -> RD:
  PV{+x, +y, +z, +vx, +vy, +vz} = s
  +dist = F32.sqrt((x * x + y * y + z * z : F32))
  +ra = (F32.atan2(y, x) * R2H() : F32)
  RD{ra.fix(ra, (ra < 0.0 : F32)), (F32.asin((z / dist : F32)) * R2D() : F32), (vx + vy + vz : F32)}

# the sums over days and planets
type Sums is Data:
  Sums{ra: F32, dec: F32, v: F32}

def add(s: Sums, r: RD) -> Sums:
  Sums{+a, +b, +c} = s
  RD{+ra, +dec, +vs} = r
  Sums{(a + ra : F32), (b + dec : F32), (c + vs : F32)}

def day(ps: List<&2, Planet>, +jd: F32, s: Sums) -> Sums:
  match ps:
    case Nil{}:
      s
    case Con{p, rest}:
      day(rest, jd, add(s, radec(planetpv(jd, p))))

# days i = 0 .. : jd = j2000 + (i + 1)
def days(c: Nat, +i: U32, +ps: List<&2, Planet>, s: Sums) -> Sums:
  match c:
    case 0n:
      s
    case 1n+r:
      days(r, (i + 1 : U32), ps, day(ps, (J2000() + U32.to_f32((i + 1 : U32)) : F32), s))

def first.show(r: RD) -> String:
  RD{+ra, +dec, +vs} = r
  F32.show(ra) ++ " " ++ F32.show(dec) ++ "\n"

def first(ps: List<&2, Planet>, +jd: F32) -> String:
  match ps:
    case Nil{}:
      ""
    case Con{p, rest}:
      first.show(radec(planetpv(jd, p))) ++ first(rest, jd)

def report(+n: Nat, s: Sums) -> String:
  Sums{+a, +b, +c} = s
  first(planets(), (J2000() + 1.0 : F32)) ++ "days " ++ Nat.show(n) ++ "\nsum ra " ++ F32.show(a)
    ++ "\nsum dec " ++ F32.show(b) ++ "\nsum v " ++ F32.show(c)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(250000n, List.length(&1, String, args))
    IO.print(report(n, days(n, 0, planets(), Sums{0.0, 0.0, 0.0})))
