# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's statemate (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/statemate/statemate.c, Friedhelm Stappert's code generated
# by STARC from a car window lift statechart, from the Malardalen WCET
# benchmarks); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified,
# and re-distributed freely" (its header, kept in
# tacle/reference/statemate/statemate.c).
#
# statemate: 100 steps of the generated controller of a car window lift,
# RUNS times. Each step runs the dummy motor chart, enters the charts that
# are not active, runs FH_DU's static reactions, then the four charts
# KINDERSICHERUNG_CTRL, FH_TUERMODUL_CTRL, EINKLEMMSCHUTZ_CTRL and
# BLOCK_ERKENNUNG_CTRL (each a nest of switches on next_state variables and
# guarded transitions), copying the signals between the FH_DU and
# FH_TUERMODUL modules around each, and ends by saving the _old values. The
# bit list (char statemate_bitlist[64]) is an Array<U32>; the ~100 scalar
# globals are five records (Tm, Ns, Ct, Tu, Du) threaded with it, read and
# written through accessor defs. As in TACLeBench (and MRTC's statemate),
# the active_*_IDX bits are copied from the never-set active_*_old_IDX bits,
# so the four charts' bodies are compiled but never entered. TACLeBench's
# inputs are all 0; run k sets the window lift's switch and sensor inputs at
# each step from a hash of k and the step. Every run starts from the
# program's initial state. Prints the run count and a hash, h = h * 31 + x,
# of every variable after every run and of statemate_return's bit list
# checksum. RUNS is 2,000,000 times the number of command-line words (1
# with no arguments). The record accessors and the bulk copies below were
# written by a script, as the C was.

import Base

# C int comparisons (two's complement in a U32)
def I32.flip(+a: U32) -> U32:
  U32.xor(a, 2147483648)

def I32.is_lt(+a: U32, +b: U32) -> Bool:
  U32.is_lt(I32.flip(a), I32.flip(b))

def I32.is_le(+a: U32, +b: U32) -> Bool:
  U32.is_le(I32.flip(a), I32.flip(b))

def I32.is_gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(I32.flip(a), I32.flip(b))

def I32.is_ge(+a: U32, +b: U32) -> Bool:
  U32.is_ge(I32.flip(a), I32.flip(b))


# State
# -----

# the clock, the step loop and the timers (unsigned longs, small here)
type Tm is Data:
  Tm{time: U32, stable: U32, step: U32, tm_e: U32, tm_wb: U32, tm_w: U32, sc2375: U32, sc2352: U32, sc2329: U32, sc1781: U32, sc1739: U32}

# the next_state variable of each chart and sub-chart
type Ns is Data:
  Ns{ni: U32, zk: U32, mk: U32, kk: U32, bf: U32, af: U32, wf: U32, inf: U32, tf: U32, mf: U32, of: U32, sf: U32, dy: U32, ek: U32, bw: U32, be: U32}

# the charts' counters and flags
type Ct is Data:
  Ct{n: U32, n_old: U32, inrevers2: U32, inrevers2_copy: U32, inrevers1: U32, inrevers1_copy: U32, i_ein_max: U32, be_n: U32, be_n_old: U32}

# the FH_TUERMODUL__ signals (chars, POSITION and I_EIN ints)
type Tu is Data:
  Tu{sfhz_z: U32, sfhz_z_old: U32, sfhz_m: U32, sfhz_m_old: U32, sfha_z: U32, sfha_z_old: U32, sfha_m: U32, sfha_m_old: U32, kl50: U32, block: U32, block_copy: U32, block_old: U32, ft: U32, sfhz: U32, sfhz_copy: U32, sfhz_old: U32, sfha: U32, sfha_copy: U32, sfha_old: U32, mfhz: U32, mfhz_copy: U32, mfhz_old: U32, mfha: U32, mfha_copy: U32, mfha_old: U32, eks: U32, eks_old: U32, position: U32, i_ein: U32, i_ein_old: U32}

# the FH_DU__ signals (chars, MFH, POSITION and I_EIN ints)
type Du is Data:
  Du{mfh: U32, mfh_copy: U32, position: U32, i_ein: U32, i_ein_old: U32, kl50: U32, ftzu: U32, ftauf: U32, ft: U32, eks: U32, eks_old: U32, aufcan: U32, aufcan_old: U32, zucan: U32, zucan_old: U32, zudisc_t: U32, zudisc_t_old: U32, aufdisc_t: U32, aufdisc_t_old: U32, zudisc: U32, aufdisc: U32, door_id: U32, block: U32, block_copy: U32, block_old: U32, mfhz: U32, mfhz_copy: U32, mfhz_old: U32, mfha: U32, mfha_copy: U32, mfha_old: U32}

# the whole program state: the bit list (statemate_bitlist) and the records
type St is Type:
  St{b: Array<U32>, tm: Tm, ns: Ns, ct: Ct, tu: Tu, du: Du}

# Field reads and writes
# ----------------------

def Tm.time(c: Tm) -> U32:
  match c:
    case Tm{x, _, _, _, _, _, _, _, _, _, _}:
      x

def Tm.step(c: Tm) -> U32:
  match c:
    case Tm{_, _, x, _, _, _, _, _, _, _, _}:
      x

def Tm.tm_e(c: Tm) -> U32:
  match c:
    case Tm{_, _, _, x, _, _, _, _, _, _, _}:
      x

def Tm.tm_wb(c: Tm) -> U32:
  match c:
    case Tm{_, _, _, _, x, _, _, _, _, _, _}:
      x

def Tm.tm_w(c: Tm) -> U32:
  match c:
    case Tm{_, _, _, _, _, x, _, _, _, _, _}:
      x

def Tm.sc2375(c: Tm) -> U32:
  match c:
    case Tm{_, _, _, _, _, _, x, _, _, _, _}:
      x

def Tm.sc2352(c: Tm) -> U32:
  match c:
    case Tm{_, _, _, _, _, _, _, x, _, _, _}:
      x

def Tm.sc2329(c: Tm) -> U32:
  match c:
    case Tm{_, _, _, _, _, _, _, _, x, _, _}:
      x

def Tm.sc1781(c: Tm) -> U32:
  match c:
    case Tm{_, _, _, _, _, _, _, _, _, x, _}:
      x

def Tm.sc1739(c: Tm) -> U32:
  match c:
    case Tm{_, _, _, _, _, _, _, _, _, _, x}:
      x

def Tm.set_time(c: Tm, v: U32) -> Tm:
  match c:
    case Tm{_, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10}:
      Tm{v, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10}

def Tm.set_stable(c: Tm, v: U32) -> Tm:
  match c:
    case Tm{a0, _, a2, a3, a4, a5, a6, a7, a8, a9, a10}:
      Tm{a0, v, a2, a3, a4, a5, a6, a7, a8, a9, a10}

def Tm.set_step(c: Tm, v: U32) -> Tm:
  match c:
    case Tm{a0, a1, _, a3, a4, a5, a6, a7, a8, a9, a10}:
      Tm{a0, a1, v, a3, a4, a5, a6, a7, a8, a9, a10}

def Tm.set_tm_e(c: Tm, v: U32) -> Tm:
  match c:
    case Tm{a0, a1, a2, _, a4, a5, a6, a7, a8, a9, a10}:
      Tm{a0, a1, a2, v, a4, a5, a6, a7, a8, a9, a10}

def Tm.set_tm_wb(c: Tm, v: U32) -> Tm:
  match c:
    case Tm{a0, a1, a2, a3, _, a5, a6, a7, a8, a9, a10}:
      Tm{a0, a1, a2, a3, v, a5, a6, a7, a8, a9, a10}

def Tm.set_tm_w(c: Tm, v: U32) -> Tm:
  match c:
    case Tm{a0, a1, a2, a3, a4, _, a6, a7, a8, a9, a10}:
      Tm{a0, a1, a2, a3, a4, v, a6, a7, a8, a9, a10}

def Tm.set_sc2375(c: Tm, v: U32) -> Tm:
  match c:
    case Tm{a0, a1, a2, a3, a4, a5, _, a7, a8, a9, a10}:
      Tm{a0, a1, a2, a3, a4, a5, v, a7, a8, a9, a10}

def Tm.set_sc2352(c: Tm, v: U32) -> Tm:
  match c:
    case Tm{a0, a1, a2, a3, a4, a5, a6, _, a8, a9, a10}:
      Tm{a0, a1, a2, a3, a4, a5, a6, v, a8, a9, a10}

def Tm.set_sc2329(c: Tm, v: U32) -> Tm:
  match c:
    case Tm{a0, a1, a2, a3, a4, a5, a6, a7, _, a9, a10}:
      Tm{a0, a1, a2, a3, a4, a5, a6, a7, v, a9, a10}

def Tm.set_sc1781(c: Tm, v: U32) -> Tm:
  match c:
    case Tm{a0, a1, a2, a3, a4, a5, a6, a7, a8, _, a10}:
      Tm{a0, a1, a2, a3, a4, a5, a6, a7, a8, v, a10}

def Tm.set_sc1739(c: Tm, v: U32) -> Tm:
  match c:
    case Tm{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, _}:
      Tm{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, v}

def Ns.ni(c: Ns) -> U32:
  match c:
    case Ns{x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Ns.zk(c: Ns) -> U32:
  match c:
    case Ns{_, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Ns.mk(c: Ns) -> U32:
  match c:
    case Ns{_, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Ns.kk(c: Ns) -> U32:
  match c:
    case Ns{_, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Ns.bf(c: Ns) -> U32:
  match c:
    case Ns{_, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Ns.af(c: Ns) -> U32:
  match c:
    case Ns{_, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _}:
      x

def Ns.wf(c: Ns) -> U32:
  match c:
    case Ns{_, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _}:
      x

def Ns.inf(c: Ns) -> U32:
  match c:
    case Ns{_, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _}:
      x

def Ns.tf(c: Ns) -> U32:
  match c:
    case Ns{_, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _}:
      x

def Ns.mf(c: Ns) -> U32:
  match c:
    case Ns{_, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _}:
      x

def Ns.of(c: Ns) -> U32:
  match c:
    case Ns{_, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _}:
      x

def Ns.sf(c: Ns) -> U32:
  match c:
    case Ns{_, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _}:
      x

def Ns.dy(c: Ns) -> U32:
  match c:
    case Ns{_, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _}:
      x

def Ns.ek(c: Ns) -> U32:
  match c:
    case Ns{_, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _}:
      x

def Ns.bw(c: Ns) -> U32:
  match c:
    case Ns{_, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _}:
      x

def Ns.be(c: Ns) -> U32:
  match c:
    case Ns{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x}:
      x

def Ns.set_ni(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{_, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}:
      Ns{v, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}

def Ns.set_zk(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{a0, _, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}:
      Ns{a0, v, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}

def Ns.set_mk(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{a0, a1, _, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}:
      Ns{a0, a1, v, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}

def Ns.set_kk(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{a0, a1, a2, _, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}:
      Ns{a0, a1, a2, v, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}

def Ns.set_bf(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{a0, a1, a2, a3, _, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}:
      Ns{a0, a1, a2, a3, v, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}

def Ns.set_af(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{a0, a1, a2, a3, a4, _, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}:
      Ns{a0, a1, a2, a3, a4, v, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}

def Ns.set_wf(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{a0, a1, a2, a3, a4, a5, _, a7, a8, a9, a10, a11, a12, a13, a14, a15}:
      Ns{a0, a1, a2, a3, a4, a5, v, a7, a8, a9, a10, a11, a12, a13, a14, a15}

def Ns.set_inf(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{a0, a1, a2, a3, a4, a5, a6, _, a8, a9, a10, a11, a12, a13, a14, a15}:
      Ns{a0, a1, a2, a3, a4, a5, a6, v, a8, a9, a10, a11, a12, a13, a14, a15}

def Ns.set_tf(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{a0, a1, a2, a3, a4, a5, a6, a7, _, a9, a10, a11, a12, a13, a14, a15}:
      Ns{a0, a1, a2, a3, a4, a5, a6, a7, v, a9, a10, a11, a12, a13, a14, a15}

def Ns.set_mf(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{a0, a1, a2, a3, a4, a5, a6, a7, a8, _, a10, a11, a12, a13, a14, a15}:
      Ns{a0, a1, a2, a3, a4, a5, a6, a7, a8, v, a10, a11, a12, a13, a14, a15}

def Ns.set_of(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, _, a11, a12, a13, a14, a15}:
      Ns{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, v, a11, a12, a13, a14, a15}

def Ns.set_sf(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, _, a12, a13, a14, a15}:
      Ns{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, v, a12, a13, a14, a15}

def Ns.set_dy(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, _, a13, a14, a15}:
      Ns{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, v, a13, a14, a15}

def Ns.set_ek(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, _, a14, a15}:
      Ns{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, v, a14, a15}

def Ns.set_bw(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, _, a15}:
      Ns{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, v, a15}

def Ns.set_be(c: Ns, v: U32) -> Ns:
  match c:
    case Ns{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, _}:
      Ns{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, v}

def Ct.n(c: Ct) -> U32:
  match c:
    case Ct{x, _, _, _, _, _, _, _, _}:
      x

def Ct.n_old(c: Ct) -> U32:
  match c:
    case Ct{_, x, _, _, _, _, _, _, _}:
      x

def Ct.inrevers2(c: Ct) -> U32:
  match c:
    case Ct{_, _, x, _, _, _, _, _, _}:
      x

def Ct.inrevers1(c: Ct) -> U32:
  match c:
    case Ct{_, _, _, _, x, _, _, _, _}:
      x

def Ct.i_ein_max(c: Ct) -> U32:
  match c:
    case Ct{_, _, _, _, _, _, x, _, _}:
      x

def Ct.be_n(c: Ct) -> U32:
  match c:
    case Ct{_, _, _, _, _, _, _, x, _}:
      x

def Ct.be_n_old(c: Ct) -> U32:
  match c:
    case Ct{_, _, _, _, _, _, _, _, x}:
      x

def Ct.set_n(c: Ct, v: U32) -> Ct:
  match c:
    case Ct{_, a1, a2, a3, a4, a5, a6, a7, a8}:
      Ct{v, a1, a2, a3, a4, a5, a6, a7, a8}

def Ct.set_inrevers2_copy(c: Ct, v: U32) -> Ct:
  match c:
    case Ct{a0, a1, a2, _, a4, a5, a6, a7, a8}:
      Ct{a0, a1, a2, v, a4, a5, a6, a7, a8}

def Ct.set_inrevers1_copy(c: Ct, v: U32) -> Ct:
  match c:
    case Ct{a0, a1, a2, a3, a4, _, a6, a7, a8}:
      Ct{a0, a1, a2, a3, a4, v, a6, a7, a8}

def Ct.set_i_ein_max(c: Ct, v: U32) -> Ct:
  match c:
    case Ct{a0, a1, a2, a3, a4, a5, _, a7, a8}:
      Ct{a0, a1, a2, a3, a4, a5, v, a7, a8}

def Ct.set_be_n(c: Ct, v: U32) -> Ct:
  match c:
    case Ct{a0, a1, a2, a3, a4, a5, a6, _, a8}:
      Ct{a0, a1, a2, a3, a4, a5, a6, v, a8}

def Tu.sfhz_z(c: Tu) -> U32:
  match c:
    case Tu{x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.sfhz_z_old(c: Tu) -> U32:
  match c:
    case Tu{_, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.sfhz_m(c: Tu) -> U32:
  match c:
    case Tu{_, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.sfhz_m_old(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.sfha_z(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.sfha_z_old(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.sfha_m(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.sfha_m_old(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.kl50(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.block(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.block_old(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.sfhz(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.sfhz_old(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.sfha(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.sfha_old(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.mfhz(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _}:
      x

def Tu.mfhz_old(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _}:
      x

def Tu.mfha(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _}:
      x

def Tu.mfha_old(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _}:
      x

def Tu.eks(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _}:
      x

def Tu.eks_old(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _}:
      x

def Tu.position(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _}:
      x

def Tu.i_ein(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _}:
      x

def Tu.i_ein_old(c: Tu) -> U32:
  match c:
    case Tu{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x}:
      x

def Tu.set_block_copy(c: Tu, v: U32) -> Tu:
  match c:
    case Tu{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, _, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29}:
      Tu{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, v, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29}

def Tu.set_sfhz_copy(c: Tu, v: U32) -> Tu:
  match c:
    case Tu{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, _, a15, a16, a17, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29}:
      Tu{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, v, a15, a16, a17, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29}

def Tu.set_sfha_copy(c: Tu, v: U32) -> Tu:
  match c:
    case Tu{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, _, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29}:
      Tu{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, v, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29}

def Tu.set_mfhz_copy(c: Tu, v: U32) -> Tu:
  match c:
    case Tu{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, _, a21, a22, a23, a24, a25, a26, a27, a28, a29}:
      Tu{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, v, a21, a22, a23, a24, a25, a26, a27, a28, a29}

def Tu.set_mfha_copy(c: Tu, v: U32) -> Tu:
  match c:
    case Tu{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, _, a24, a25, a26, a27, a28, a29}:
      Tu{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, v, a24, a25, a26, a27, a28, a29}

def Du.aufcan(c: Du) -> U32:
  match c:
    case Du{_, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Du.aufcan_old(c: Du) -> U32:
  match c:
    case Du{_, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Du.zucan(c: Du) -> U32:
  match c:
    case Du{_, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Du.zucan_old(c: Du) -> U32:
  match c:
    case Du{_, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Du.zudisc_t(c: Du) -> U32:
  match c:
    case Du{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Du.zudisc_t_old(c: Du) -> U32:
  match c:
    case Du{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Du.aufdisc_t(c: Du) -> U32:
  match c:
    case Du{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Du.aufdisc_t_old(c: Du) -> U32:
  match c:
    case Du{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Du.door_id(c: Du) -> U32:
  match c:
    case Du{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _}:
      x

def Du.mfhz(c: Du) -> U32:
  match c:
    case Du{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _}:
      x

def Du.mfhz_old(c: Du) -> U32:
  match c:
    case Du{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _}:
      x

def Du.mfha(c: Du) -> U32:
  match c:
    case Du{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _}:
      x

def Du.mfha_old(c: Du) -> U32:
  match c:
    case Du{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x}:
      x

def Du.set_mfh(c: Du, v: U32) -> Du:
  match c:
    case Du{_, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29, a30}:
      Du{v, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29, a30}

def Du.set_ftzu(c: Du, v: U32) -> Du:
  match c:
    case Du{a0, a1, a2, a3, a4, a5, _, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29, a30}:
      Du{a0, a1, a2, a3, a4, a5, v, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29, a30}

def Du.set_ftauf(c: Du, v: U32) -> Du:
  match c:
    case Du{a0, a1, a2, a3, a4, a5, a6, _, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29, a30}:
      Du{a0, a1, a2, a3, a4, a5, a6, v, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29, a30}

def Du.set_aufcan(c: Du, v: U32) -> Du:
  match c:
    case Du{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, _, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29, a30}:
      Du{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, v, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29, a30}

def Du.set_zucan(c: Du, v: U32) -> Du:
  match c:
    case Du{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, _, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29, a30}:
      Du{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, v, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29, a30}

# Bulk assignments, inputs, records at 0 and their hashes
# -----------------------------------------------------

# the FH_TUERMODUL__ switch signals from FH_DU__'s (S_FH_AUFDISC, FTAUF, ZUDISC, FTZU)
def sync.tu(+du: Du, r: Tu) -> Tu:
  match du r:
    case Du{+d_mfh, +d_mfh_copy, +d_position, +d_i_ein, +d_i_ein_old, +d_kl50, +d_ftzu, +d_ftauf, +d_ft, +d_eks, +d_eks_old, +d_aufcan, +d_aufcan_old, +d_zucan, +d_zucan_old, +d_zudisc_t, +d_zudisc_t_old, +d_aufdisc_t, +d_aufdisc_t_old, +d_zudisc, +d_aufdisc, +d_door_id, +d_block, +d_block_copy, +d_block_old, +d_mfhz, +d_mfhz_copy, +d_mfhz_old, +d_mfha, +d_mfha_copy, +d_mfha_old} Tu{+t_sfhz_z, +t_sfhz_z_old, +t_sfhz_m, +t_sfhz_m_old, +t_sfha_z, +t_sfha_z_old, +t_sfha_m, +t_sfha_m_old, +t_kl50, +t_block, +t_block_copy, +t_block_old, +t_ft, +t_sfhz, +t_sfhz_copy, +t_sfhz_old, +t_sfha, +t_sfha_copy, +t_sfha_old, +t_mfhz, +t_mfhz_copy, +t_mfhz_old, +t_mfha, +t_mfha_copy, +t_mfha_old, +t_eks, +t_eks_old, +t_position, +t_i_ein, +t_i_ein_old}:
      +v0 = d_aufdisc
      +v1 = d_ftauf
      +v2 = d_zudisc
      +v3 = d_ftzu
      Tu{v3, t_sfhz_z_old, v2, t_sfhz_m_old, v1, t_sfha_z_old, v0, t_sfha_m_old, t_kl50, t_block, t_block_copy, t_block_old, t_ft, t_sfhz, t_sfhz_copy, t_sfhz_old, t_sfha, t_sfha_copy, t_sfha_old, t_mfhz, t_mfhz_copy, t_mfhz_old, t_mfha, t_mfha_copy, t_mfha_old, t_eks, t_eks_old, t_position, t_i_ein, t_i_ein_old}

# the 12 FH_DU__ signals from FH_TUERMODUL__'s
def sync.du(+tu: Tu, r: Du) -> Du:
  match tu r:
    case Tu{+t_sfhz_z, +t_sfhz_z_old, +t_sfhz_m, +t_sfhz_m_old, +t_sfha_z, +t_sfha_z_old, +t_sfha_m, +t_sfha_m_old, +t_kl50, +t_block, +t_block_copy, +t_block_old, +t_ft, +t_sfhz, +t_sfhz_copy, +t_sfhz_old, +t_sfha, +t_sfha_copy, +t_sfha_old, +t_mfhz, +t_mfhz_copy, +t_mfhz_old, +t_mfha, +t_mfha_copy, +t_mfha_old, +t_eks, +t_eks_old, +t_position, +t_i_ein, +t_i_ein_old} Du{+d_mfh, +d_mfh_copy, +d_position, +d_i_ein, +d_i_ein_old, +d_kl50, +d_ftzu, +d_ftauf, +d_ft, +d_eks, +d_eks_old, +d_aufcan, +d_aufcan_old, +d_zucan, +d_zucan_old, +d_zudisc_t, +d_zudisc_t_old, +d_aufdisc_t, +d_aufdisc_t_old, +d_zudisc, +d_aufdisc, +d_door_id, +d_block, +d_block_copy, +d_block_old, +d_mfhz, +d_mfhz_copy, +d_mfhz_old, +d_mfha, +d_mfha_copy, +d_mfha_old}:
      +v0 = t_mfha
      +v1 = t_mfhz
      +v2 = t_i_ein
      +v3 = t_eks
      +v4 = t_position
      +v5 = t_ft
      +v6 = t_sfha_m
      +v7 = t_sfha_z
      +v8 = t_sfhz_m
      +v9 = t_sfhz_z
      +v10 = t_kl50
      +v11 = t_block
      Du{d_mfh, d_mfh_copy, v4, v2, d_i_ein_old, v10, v9, v7, v5, v3, d_eks_old, d_aufcan, d_aufcan_old, d_zucan, d_zucan_old, d_zudisc_t, d_zudisc_t_old, d_aufdisc_t, d_aufdisc_t_old, v8, v6, d_door_id, v11, d_block_copy, d_block_old, v1, d_mfhz_copy, d_mfhz_old, v0, d_mfha_copy, d_mfha_old}

# FH_TUERMODUL_CTRL__N_old = N; BLOCK_ERKENNUNG_CTRL__N_old = N
def olds.ct(r: Ct) -> Ct:
  match r:
    case Ct{+c_n, +c_n_old, +c_inrevers2, +c_inrevers2_copy, +c_inrevers1, +c_inrevers1_copy, +c_i_ein_max, +c_be_n, +c_be_n_old}:
      +v0 = c_n
      +v1 = c_be_n
      Ct{c_n, v0, c_inrevers2, c_inrevers2_copy, c_inrevers1, c_inrevers1_copy, c_i_ein_max, c_be_n, v1}

# the FH_TUERMODUL__ _old values and copies, in the C's order
def olds.tu(r: Tu) -> Tu:
  match r:
    case Tu{+t_sfhz_z, +t_sfhz_z_old, +t_sfhz_m, +t_sfhz_m_old, +t_sfha_z, +t_sfha_z_old, +t_sfha_m, +t_sfha_m_old, +t_kl50, +t_block, +t_block_copy, +t_block_old, +t_ft, +t_sfhz, +t_sfhz_copy, +t_sfhz_old, +t_sfha, +t_sfha_copy, +t_sfha_old, +t_mfhz, +t_mfhz_copy, +t_mfhz_old, +t_mfha, +t_mfha_copy, +t_mfha_old, +t_eks, +t_eks_old, +t_position, +t_i_ein, +t_i_ein_old}:
      +v0 = t_i_ein
      +v1 = t_sfhz_z
      +v2 = t_sfhz_m
      +v3 = t_sfha_z
      +v4 = t_sfha_m
      +v5 = t_block_copy
      +v6 = v5
      +v7 = t_sfhz_copy
      +v8 = v7
      +v9 = t_sfha_copy
      +v10 = v9
      +v11 = t_mfhz_copy
      +v12 = v11
      +v13 = t_mfha_copy
      +v14 = v13
      +v15 = t_eks
      Tu{t_sfhz_z, v1, t_sfhz_m, v2, t_sfha_z, v3, t_sfha_m, v4, t_kl50, v5, t_block_copy, v6, t_ft, v7, t_sfhz_copy, v8, v9, t_sfha_copy, v10, v11, t_mfhz_copy, v12, v13, t_mfha_copy, v14, t_eks, v15, t_position, t_i_ein, v0}

# the FH_DU__ _old values and copies, in the C's order
def olds.du(r: Du) -> Du:
  match r:
    case Du{+d_mfh, +d_mfh_copy, +d_position, +d_i_ein, +d_i_ein_old, +d_kl50, +d_ftzu, +d_ftauf, +d_ft, +d_eks, +d_eks_old, +d_aufcan, +d_aufcan_old, +d_zucan, +d_zucan_old, +d_zudisc_t, +d_zudisc_t_old, +d_aufdisc_t, +d_aufdisc_t_old, +d_zudisc, +d_aufdisc, +d_door_id, +d_block, +d_block_copy, +d_block_old, +d_mfhz, +d_mfhz_copy, +d_mfhz_old, +d_mfha, +d_mfha_copy, +d_mfha_old}:
      +v0 = d_mfh_copy
      +v1 = d_i_ein
      +v2 = d_eks
      +v3 = d_aufcan
      +v4 = d_zucan
      +v5 = d_zudisc_t
      +v6 = d_aufdisc_t
      +v7 = d_block_copy
      +v8 = v7
      +v9 = d_mfhz_copy
      +v10 = v9
      +v11 = d_mfha_copy
      +v12 = v11
      Du{v0, d_mfh_copy, d_position, d_i_ein, v1, d_kl50, d_ftzu, d_ftauf, d_ft, d_eks, v2, d_aufcan, v3, d_zucan, v4, d_zudisc_t, v5, d_aufdisc_t, v6, d_zudisc, d_aufdisc, d_door_id, v7, d_block_copy, v8, v9, d_mfhz_copy, v10, v11, d_mfha_copy, v12}

# the FH_TUERMODUL__ inputs from the step's hash g
def sense.tu(+g: U32, r: Tu) -> Tu:
  match r:
    case Tu{+t_sfhz_z, +t_sfhz_z_old, +t_sfhz_m, +t_sfhz_m_old, +t_sfha_z, +t_sfha_z_old, +t_sfha_m, +t_sfha_m_old, +t_kl50, +t_block, +t_block_copy, +t_block_old, +t_ft, +t_sfhz, +t_sfhz_copy, +t_sfhz_old, +t_sfha, +t_sfha_copy, +t_sfha_old, +t_mfhz, +t_mfhz_copy, +t_mfhz_old, +t_mfha, +t_mfha_copy, +t_mfha_old, +t_eks, +t_eks_old, +t_position, +t_i_ein, +t_i_ein_old}:
      +v0 = ((g >> 6n) .&. 1 : U32)
      +v1 = ((g >> 7n) .&. 1 : U32)
      +v2 = ((g >> 8n) .&. 1 : U32)
      +v3 = ((g >> 9n) % 420 : U32)
      +v4 = ((g >> 20n) .&. 15 : U32)
      Tu{t_sfhz_z, t_sfhz_z_old, t_sfhz_m, t_sfhz_m_old, t_sfha_z, t_sfha_z_old, t_sfha_m, t_sfha_m_old, v0, t_block, t_block_copy, t_block_old, v2, t_sfhz, t_sfhz_copy, t_sfhz_old, t_sfha, t_sfha_copy, t_sfha_old, t_mfhz, t_mfhz_copy, t_mfhz_old, t_mfha, t_mfha_copy, t_mfha_old, v1, t_eks_old, v3, v4, t_i_ein_old}

# the FH_DU__ inputs from the step's hash g; the door id is k's lowest bit
def sense.du(+k: U32, +g: U32, r: Du) -> Du:
  match r:
    case Du{+d_mfh, +d_mfh_copy, +d_position, +d_i_ein, +d_i_ein_old, +d_kl50, +d_ftzu, +d_ftauf, +d_ft, +d_eks, +d_eks_old, +d_aufcan, +d_aufcan_old, +d_zucan, +d_zucan_old, +d_zudisc_t, +d_zudisc_t_old, +d_aufdisc_t, +d_aufdisc_t_old, +d_zudisc, +d_aufdisc, +d_door_id, +d_block, +d_block_copy, +d_block_old, +d_mfhz, +d_mfhz_copy, +d_mfhz_old, +d_mfha, +d_mfha_copy, +d_mfha_old}:
      +v0 = (g .&. 1 : U32)
      +v1 = ((g >> 1n) .&. 1 : U32)
      +v2 = ((g >> 2n) .&. 1 : U32)
      +v3 = ((g >> 3n) .&. 1 : U32)
      +v4 = ((g >> 4n) .&. 1 : U32)
      +v5 = ((g >> 5n) .&. 1 : U32)
      +v6 = (k .&. 1 : U32)
      Du{d_mfh, d_mfh_copy, d_position, d_i_ein, d_i_ein_old, d_kl50, d_ftzu, d_ftauf, d_ft, d_eks, d_eks_old, v3, d_aufcan_old, v2, d_zucan_old, v0, d_zudisc_t_old, v1, d_aufdisc_t_old, v4, v5, v6, d_block, d_block_copy, d_block_old, d_mfhz, d_mfhz_copy, d_mfhz_old, d_mfha, d_mfha_copy, d_mfha_old}

# the inputs of step i of run k, held for 4 steps: the bits of a hash g of
# (k, i / 4) (TACLeBench: all 0)
def sense(+k: U32, +i: U32, s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  +g0 = ((k * 1000003 + (i >> 2n)) * 2654435761 : U32)
  +g = U32.xor(g0, (g0 >> 15n : U32))
  St{b, tm, ns, ct, sense.tu(g, tu), sense.du(k, g, du)}

def Tm.zero() -> Tm:
  Tm{0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}

def Ns.zero() -> Ns:
  Ns{0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}

def Ct.zero() -> Ct:
  Ct{0, 0, 0, 0, 0, 0, 0, 0, 0}

def Tu.zero() -> Tu:
  Tu{0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}

def Du.zero() -> Du:
  Du{0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}

def Tm.hash(+h: U32, r: Tm) -> U32:
  match r:
    case Tm{+a0, +a1, +a2, +a3, +a4, +a5, +a6, +a7, +a8, +a9, +a10}:
      (((((((((((h * 31 + a0) * 31 + a1) * 31 + a2) * 31 + a3) * 31 + a4) * 31 + a5) * 31 + a6) * 31 + a7) * 31 + a8) * 31 + a9) * 31 + a10 : U32)

def Ns.hash(+h: U32, r: Ns) -> U32:
  match r:
    case Ns{+a0, +a1, +a2, +a3, +a4, +a5, +a6, +a7, +a8, +a9, +a10, +a11, +a12, +a13, +a14, +a15}:
      ((((((((((((((((h * 31 + a0) * 31 + a1) * 31 + a2) * 31 + a3) * 31 + a4) * 31 + a5) * 31 + a6) * 31 + a7) * 31 + a8) * 31 + a9) * 31 + a10) * 31 + a11) * 31 + a12) * 31 + a13) * 31 + a14) * 31 + a15 : U32)

def Ct.hash(+h: U32, r: Ct) -> U32:
  match r:
    case Ct{+a0, +a1, +a2, +a3, +a4, +a5, +a6, +a7, +a8}:
      (((((((((h * 31 + a0) * 31 + a1) * 31 + a2) * 31 + a3) * 31 + a4) * 31 + a5) * 31 + a6) * 31 + a7) * 31 + a8 : U32)

def Tu.hash(+h: U32, r: Tu) -> U32:
  match r:
    case Tu{+a0, +a1, +a2, +a3, +a4, +a5, +a6, +a7, +a8, +a9, +a10, +a11, +a12, +a13, +a14, +a15, +a16, +a17, +a18, +a19, +a20, +a21, +a22, +a23, +a24, +a25, +a26, +a27, +a28, +a29}:
      ((((((((((((((((((((((((((((((h * 31 + a0) * 31 + a1) * 31 + a2) * 31 + a3) * 31 + a4) * 31 + a5) * 31 + a6) * 31 + a7) * 31 + a8) * 31 + a9) * 31 + a10) * 31 + a11) * 31 + a12) * 31 + a13) * 31 + a14) * 31 + a15) * 31 + a16) * 31 + a17) * 31 + a18) * 31 + a19) * 31 + a20) * 31 + a21) * 31 + a22) * 31 + a23) * 31 + a24) * 31 + a25) * 31 + a26) * 31 + a27) * 31 + a28) * 31 + a29 : U32)

def Du.hash(+h: U32, r: Du) -> U32:
  match r:
    case Du{+a0, +a1, +a2, +a3, +a4, +a5, +a6, +a7, +a8, +a9, +a10, +a11, +a12, +a13, +a14, +a15, +a16, +a17, +a18, +a19, +a20, +a21, +a22, +a23, +a24, +a25, +a26, +a27, +a28, +a29, +a30}:
      (((((((((((((((((((((((((((((((h * 31 + a0) * 31 + a1) * 31 + a2) * 31 + a3) * 31 + a4) * 31 + a5) * 31 + a6) * 31 + a7) * 31 + a8) * 31 + a9) * 31 + a10) * 31 + a11) * 31 + a12) * 31 + a13) * 31 + a14) * 31 + a15) * 31 + a16) * 31 + a17) * 31 + a18) * 31 + a19) * 31 + a20) * 31 + a21) * 31 + a22) * 31 + a23) * 31 + a24) * 31 + a25) * 31 + a26) * 31 + a27) * 31 + a28) * 31 + a29) * 31 + a30 : U32)

# Control-flow templates
# ----------------------

def id(s: St) -> St:
  s

# if (go) f
def when(~f: St -> St, go: Bool, s: St) -> St:
  match go:
    case True{}:
      f(s)
    case False{}:
      s

# if (go) f else g
def pick(~f: St -> St, ~g: St -> St, go: Bool, s: St) -> St:
  match go:
    case True{}:
      f(s)
    case False{}:
      g(s)

# if (SYS_bit_get(..)) f else g, on a bit read
def onbit(~f: St -> St, ~g: St -> St, r: St & U32) -> St:
  (s, v) = r
  match v:
    case 0:
      g(s)
    case _:
      f(s)

# The bit list (SYS_bit_get, SYS_bit_set, SYS_bit_clr, SYS_bit_cpy)
# -----------------------------------------------------------------

def bit.at(tm: Tm, ns: Ns, ct: Ct, tu: Tu, du: Du, r: Array<U32> & U32) -> St & U32:
  (b, +v) = r
  (St{b, tm, ns, ct, tu, du}, v)

def bit(s: St, +i: U32) -> St & U32:
  St{b, tm, ns, ct, tu, du} = s
  bit.at(tm, ns, ct, tu, du, b[i])

def setb(s: St, +i: U32, +v: U32) -> St:
  St{b, tm, ns, ct, tu, du} = s
  St{b[i] <- v, tm, ns, ct, tu, du}

def cpy.at(+i: U32, r: St & U32) -> St:
  (s, +v) = r
  setb(s, i, v)

# bitlist[i] = bitlist[j]
def cpy(s: St, +i: U32, +j: U32) -> St:
  cpy.at(i, bit(s, j))

# Conditions on chars (a C char is true when not 0)
# -------------------------------------------------

def nz(+x: U32) -> Bool:
  U32.is_ne(x, 0)

def z(+x: U32) -> Bool:
  U32.is_eq(x, 0)

# x && !x_old
def rise(+x: U32, +o: U32) -> Bool:
  nz(x) && z(o)

# !x && x_old
def fall(+x: U32, +o: U32) -> Bool:
  z(x) && nz(o)

# statemate_stable = 0
def U(tm: Tm) -> Tm:
  Tm.set_stable(tm, 0)

def unstable(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), ns, ct, tu, du}

# statemate_interface
# -------------------

def itf.w(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, Tm.set_tm_w(tm, Tm.time(tm)), ns, ct, tu, du}

def itf.wb(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, Tm.set_tm_wb(tm, Tm.time(tm)), ns, ct, tu, du}

def itf.xb(s: St) -> St:
  onbit(~itf.wb, ~id, bit(s, 6))

# sc != 0 && time - sc >= 500
def due(+sc: U32, +time: U32) -> Bool:
  nz(sc) && U32.is_ge((time - sc : U32), 500)

def itf.sc2375.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, Tm.set_sc2375(tm, 0), ns, ct, Tu.set_mfha_copy(tu, 0), du}

def itf.sc2375(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~itf.sc2375.go, due(Tm.sc2375(tm), Tm.time(tm)), St{b, tm, ns, ct, tu, du})

def itf.sc2352.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, Tm.set_sc2352(tm, 0), ns, ct, Tu.set_mfhz_copy(tu, 0), du}

def itf.sc2352(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~itf.sc2352.go, due(Tm.sc2352(tm), Tm.time(tm)), St{b, tm, ns, ct, tu, du})

def itf.sc2329.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, Tm.set_sc2329(tm, 0), ns, ct, Tu.set_mfhz_copy(tu, 0), du}

def itf.sc2329(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~itf.sc2329.go, due(Tm.sc2329(tm), Tm.time(tm)), St{b, tm, ns, ct, tu, du})

def itf.sc1781.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, Tm.set_sc1781(tm, 0), ns, ct, tu, du}

def itf.sc1781(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~itf.sc1781.go, due(Tm.sc1781(tm), Tm.time(tm)), St{b, tm, ns, ct, tu, du})

def itf.sc1739.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, Tm.set_sc1739(tm, 0), ns, ct, tu, du}

def itf.sc1739(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~itf.sc1739.go, due(Tm.sc1739(tm), Tm.time(tm)), St{b, tm, ns, ct, tu, du})

def itf.e(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, Tm.set_tm_e(tm, Tm.time(tm)), ns, ct, tu, du}

def itf.en(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~itf.e, U32.is_ne(Ct.be_n(ct), Ct.be_n_old(ct)), St{b, tm, ns, ct, tu, du})

def interface(s: St) -> St:
  s = onbit(~itf.w, ~id, bit(s, 4))
  s = onbit(~itf.wb, ~itf.xb, bit(s, 4))
  s = itf.sc2375(s)
  s = itf.sc2352(s)
  s = itf.sc2329(s)
  s = itf.sc1781(s)
  s = itf.sc1739(s)
  onbit(~itf.e, ~itf.en, bit(s, 0))

# statemate_generic_KINDERSICHERUNG_CTRL
# --------------------------------------

# state ZENTRAL, IN_ZENTRAL: the edges of the central switches
def ks.z.e4(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_zk(ns, 1), ct, Tu.set_sfhz_copy(tu, 0), du}

def ks.z.c4(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~ks.z.e4, fall(Tu.sfhz_z(tu), Tu.sfhz_z_old(tu)), St{b, tm, ns, ct, tu, du})

def ks.z.e3(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_zk(ns, 1), ct, Tu.set_sfha_copy(tu, 0), du}

def ks.z.c3(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ks.z.e3, ~ks.z.c4, fall(Tu.sfha_z(tu), Tu.sfha_z_old(tu)), St{b, tm, ns, ct, tu, du})

def ks.z.e2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_zk(ns, 1), ct, Tu.set_sfhz_copy(tu, 1), du}

def ks.z.c2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ks.z.e2, ~ks.z.c3, rise(Tu.sfhz_z(tu), Tu.sfhz_z_old(tu)), St{b, tm, ns, ct, tu, du})

def ks.z.e1(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_zk(ns, 1), ct, Tu.set_sfha_copy(tu, 1), du}

def ks.z.c1(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ks.z.e1, ~ks.z.c2, rise(Tu.sfha_z(tu), Tu.sfha_z_old(tu)), St{b, tm, ns, ct, tu, du})

def ks.z.sw(+zk: U32, s: St) -> St:
  match zk:
    case 1:
      ks.z.c1(s)
    case _:
      unstable(s)

def ks.z.in(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  ks.z.sw(Ns.zk(ns), St{b, tm, ns, ct, tu, du})

def ks.z.leave(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_zk(Ns.set_kk(ns, 3), 0), ct, Tu.set_sfha_copy(Tu.set_sfhz_copy(tu, 0), 0), du}

def ks.z(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ks.z.leave, ~ks.z.in, Bool.not(nz(Tu.sfha_z(tu)) || nz(Tu.sfhz_z(tu))), St{b, tm, ns, ct, tu, du})

# state MEC, INMEC: the edges of the mechanical switches
def ks.m.e4(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_mk(ns, 1), ct, Tu.set_sfhz_copy(tu, 0), du}

def ks.m.c4(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~ks.m.e4, fall(Tu.sfhz_m(tu), Tu.sfhz_m_old(tu)), St{b, tm, ns, ct, tu, du})

def ks.m.e3(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_mk(ns, 1), ct, Tu.set_sfha_copy(tu, 0), du}

def ks.m.c3(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ks.m.e3, ~ks.m.c4, fall(Tu.sfha_m(tu), Tu.sfha_m_old(tu)), St{b, tm, ns, ct, tu, du})

def ks.m.e2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_mk(ns, 1), ct, Tu.set_sfhz_copy(tu, 1), du}

def ks.m.c2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ks.m.e2, ~ks.m.c3, rise(Tu.sfhz_m(tu), Tu.sfhz_m_old(tu)), St{b, tm, ns, ct, tu, du})

def ks.m.e1(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_mk(ns, 1), ct, Tu.set_sfha_copy(tu, 1), du}

def ks.m.c1(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ks.m.e1, ~ks.m.c2, rise(Tu.sfha_m(tu), Tu.sfha_m_old(tu)), St{b, tm, ns, ct, tu, du})

def ks.m.sw(+mk: U32, s: St) -> St:
  match mk:
    case 1:
      ks.m.c1(s)
    case _:
      unstable(s)

def ks.m.in(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  ks.m.sw(Ns.mk(ns), St{b, tm, ns, ct, tu, du})

def ks.m.leave(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_mk(Ns.set_kk(ns, 3), 0), ct, Tu.set_sfha_copy(Tu.set_sfhz_copy(tu, 0), 0), du}

def ks.m(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ks.m.leave, ~ks.m.in, Bool.not(nz(Tu.sfha_m(tu)) || nz(Tu.sfhz_m(tu))), St{b, tm, ns, ct, tu, du})

# state WAITING
def ks.w.e6(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_kk(ns, 1), ct, Tu.set_sfhz_copy(tu, 1), du}

def ks.w.c6(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~ks.w.e6, nz(Tu.sfhz_z(tu)) && z(Tu.sfha_z(tu)) && z(Tu.kl50(tu)), St{b, tm, ns, ct, tu, du})

def ks.w.e5(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_kk(ns, 1), ct, Tu.set_sfhz_copy(Tu.set_sfha_copy(tu, 1), 1), du}

def ks.w.c5(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ks.w.e5, ~ks.w.c6, nz(Tu.sfhz_z(tu)) && nz(Tu.sfha_z(tu)), St{b, tm, ns, ct, tu, du})

def ks.w.e4(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_kk(ns, 1), ct, Tu.set_sfha_copy(tu, 1), du}

def ks.w.c4(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ks.w.e4, ~ks.w.c5, z(Tu.sfhz_z(tu)) && nz(Tu.sfha_z(tu)) && z(Tu.kl50(tu)), St{b, tm, ns, ct, tu, du})

def ks.w.e3(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_kk(ns, 2), ct, Tu.set_sfha_copy(tu, 1), du}

def ks.w.c3(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ks.w.e3, ~ks.w.c4, z(Tu.kl50(tu)) && (z(Tu.sfhz_m(tu)) && nz(Tu.sfha_m(tu))), St{b, tm, ns, ct, tu, du})

def ks.w.e2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_kk(ns, 2), ct, Tu.set_sfhz_copy(tu, 1), du}

def ks.w.c2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ks.w.e2, ~ks.w.c3, z(Tu.kl50(tu)) && (nz(Tu.sfhz_m(tu)) && z(Tu.sfha_m(tu))), St{b, tm, ns, ct, tu, du})

def ks.w.e1(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_kk(ns, 2), ct, Tu.set_sfha_copy(Tu.set_sfhz_copy(tu, 1), 1), du}

def ks.w(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ks.w.e1, ~ks.w.c2, z(Tu.kl50(tu)) && (nz(Tu.sfhz_m(tu)) && nz(Tu.sfha_m(tu))), St{b, tm, ns, ct, tu, du})

def ks.default(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_kk(ns, 3), ct, tu, du}

def ks.sw(+kk: U32, s: St) -> St:
  match kk:
    case 1:
      ks.z(s)
    case 2:
      ks.m(s)
    case 3:
      ks.w(s)
    case _:
      ks.default(s)

def ks.on(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  ks.sw(Ns.kk(ns), St{b, tm, ns, ct, tu, du})

def kindersicherung(s: St) -> St:
  onbit(~ks.on, ~id, bit(s, 10))

# statemate_generic_FH_TUERMODUL_CTRL
# -----------------------------------

# chart B, state ZAEHLER_WHSP_ZU_HOCH
def ft.b1.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_inf(Ns.set_bf(ns, 3), 3), ct, tu, du}

def ft.b1(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~ft.b1.go, U32.is_eq(Ct.n(ct), 59) && Bool.not(U32.is_eq(Ct.n_old(ct), 59)), St{b, tm, ns, ct, tu, du})

# chart NICHT_INITIALISIERT, states SCHLIESSEN, OEFFNEN, BEREIT
def ft.ni1.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_ni(ns, 3), ct, Tu.set_mfhz_copy(tu, 0), du}

def ft.ni1(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~ft.ni1.go, z(Tu.sfhz(tu)), St{b, tm, ns, ct, tu, du})

def ft.ni2.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_ni(ns, 3), ct, Tu.set_mfha_copy(tu, 0), du}

def ft.ni2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~ft.ni2.go, z(Tu.sfha(tu)), St{b, tm, ns, ct, tu, du})

def ft.ni3.z(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_ni(ns, 1), ct, Tu.set_mfhz_copy(tu, 1), du}

def ft.ni3.c2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~ft.ni3.z, nz(Tu.sfhz(tu)), St{b, tm, ns, ct, tu, du})

def ft.ni3.a(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_ni(ns, 2), ct, Tu.set_mfha_copy(tu, 1), du}

def ft.ni3(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ft.ni3.a, ~ft.ni3.c2, nz(Tu.sfha(tu)), St{b, tm, ns, ct, tu, du})

def ft.ni.default(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_ni(ns, 3), ct, tu, du}

def ft.ni.sw(+ni: U32, s: St) -> St:
  match ni:
    case 1:
      ft.ni1(s)
    case 2:
      ft.ni2(s)
    case 3:
      ft.ni3(s)
    case _:
      ft.ni.default(s)

def ft.ni(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  ft.ni.sw(Ns.ni(ns), St{b, tm, ns, ct, tu, du})

# chart B, state NICHT_INITIALISIERT
def ft.b2.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, Tm.set_sc2329(U(tm), Tm.time(tm)), Ns.set_inf(Ns.set_bf(ns, 3), 3), ct, Tu.set_mfhz_copy(tu, 0), du}

def ft.b2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ft.b2.go, ~ft.ni, rise(Tu.block(tu), Tu.block_old(tu)) && nz(Tu.mfhz(tu)), St{b, tm, ns, ct, tu, du})

# chart OEFFNEN, states TIPP_OEFFNEN, MAN_OEFFNEN
def ft.o1.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_of(Ns.set_inf(ns, 3), 0), ct, Tu.set_mfha_copy(tu, 0), du}

def ft.o1(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~ft.o1.go, rise(Tu.sfhz(tu), Tu.sfhz_old(tu)) || rise(Tu.sfha(tu), Tu.sfha_old(tu)), St{b, tm, ns, ct, tu, du})

def ft.o2.a(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_of(Ns.set_inf(ns, 3), 0), ct, Tu.set_mfha_copy(tu, 0), du}

def ft.o2.c2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~ft.o2.a, fall(Tu.sfha(tu), Tu.sfha_old(tu)), St{b, tm, ns, ct, tu, du})

def ft.o2.z(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_of(ns, 1), ct, tu, du}

def ft.o2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ft.o2.z, ~ft.o2.c2, rise(Tu.sfhz(tu), Tu.sfhz_old(tu)), St{b, tm, ns, ct, tu, du})

def ft.o.default(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_of(ns, 2), ct, tu, du}

def ft.o.sw(+o: U32, s: St) -> St:
  match o:
    case 1:
      ft.o1(s)
    case 2:
      ft.o2(s)
    case _:
      ft.o.default(s)

def ft.o.in(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  ft.o.sw(Ns.of(ns), St{b, tm, ns, ct, tu, du})

# chart INITIALISIERT, state OEFFNEN
def ft.o.top(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_inf(ns, 3), ct, Tu.set_mfha_copy(tu, 0), du}

def ft.o(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ft.o.top, ~ft.o.in, I32.is_ge(Tu.position(tu), 405), St{b, tm, ns, ct, tu, du})

# chart TIPP_SCHLIESSEN, state REVERSIEREN2
def ft.t1.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  s = {St{b, U(tm), Ns.set_tf(ns, 2), Ct.set_inrevers2_copy(ct, 0), Tu.set_mfha_copy(Tu.set_mfhz_copy(tu, 1), 0), du} : St}
  setb(s, 17, 1)

def ft.t1(s: St) -> St:
  onbit(~ft.t1.go, ~id, bit(setb(s, 23, 0), 22))

# chart TIPP_SCHLIESSEN, state TIPP_SCHLIESSEN1
def ft.t2.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  s = {St{b, Tm.set_sc1781(U(tm), Tm.time(tm)), Ns.set_tf(ns, 1), Ct.set_inrevers2_copy(ct, 1), Tu.set_mfha_copy(Tu.set_mfhz_copy(tu, 0), 1), du} : St}
  setb(setb(s, 23, 1), 17, 0)

def ft.t2(s: St) -> St:
  onbit(~ft.t2.go, ~id, bit(s, 24))

def ft.t.default(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  setb(St{b, U(tm), Ns.set_tf(ns, 2), ct, tu, du}, 17, 1)

def ft.t.sw(+t: U32, s: St) -> St:
  match t:
    case 1:
      ft.t1(s)
    case 2:
      ft.t2(s)
    case _:
      ft.t.default(s)

def ft.t.in(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  ft.t.sw(Ns.tf(ns), St{b, tm, ns, ct, tu, du})

def ft.t.leave(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_inf(ns, 3), ct, Tu.set_mfhz_copy(tu, 0), du}

# chart SCHLIESSEN, state TIPP_SCHLIESSEN
def ft.t(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ft.t.leave, ~ft.t.in, rise(Tu.sfha(tu), Tu.sfha_old(tu)) || rise(Tu.sfhz(tu), Tu.sfhz_old(tu)), St{b, tm, ns, ct, tu, du})

# chart MANUELL_SCHLIESSEN, state REVERSIEREN1
def ft.m1.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  s = {St{b, U(tm), Ns.set_mf(ns, 2), Ct.set_inrevers1_copy(ct, 0), Tu.set_mfhz_copy(Tu.set_mfha_copy(tu, 0), 1), du} : St}
  setb(s, 17, 1)

def ft.m1(s: St) -> St:
  onbit(~ft.m1.go, ~id, bit(setb(s, 23, 0), 22))

# chart MANUELL_SCHLIESSEN, state MAN_SCHLIESSEN
def ft.m2.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  s = {St{b, Tm.set_sc1739(U(tm), Tm.time(tm)), Ns.set_mf(ns, 1), Ct.set_inrevers1_copy(ct, 1), Tu.set_mfha_copy(Tu.set_mfhz_copy(tu, 0), 1), du} : St}
  setb(setb(s, 23, 1), 17, 0)

def ft.m2.a(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_mf(Ns.set_sf(ns, 1), 0), ct, tu, du}

def ft.m2.c2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~ft.m2.a, rise(Tu.sfha(tu), Tu.sfha_old(tu)), St{b, tm, ns, ct, tu, du})

def ft.m2(s: St) -> St:
  onbit(~ft.m2.go, ~ft.m2.c2, bit(s, 24))

def ft.m.default(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  setb(St{b, U(tm), Ns.set_mf(ns, 2), ct, Tu.set_mfhz_copy(tu, 1), du}, 17, 1)

def ft.m.sw(+m: U32, s: St) -> St:
  match m:
    case 1:
      ft.m1(s)
    case 2:
      ft.m2(s)
    case _:
      ft.m.default(s)

def ft.m.in(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  ft.m.sw(Ns.mf(ns), St{b, tm, ns, ct, tu, du})

def ft.m.leave(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_inf(ns, 3), ct, Tu.set_mfhz_copy(tu, 0), du}

# chart SCHLIESSEN, state MANUELL_SCHLIESSEN
def ft.m(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ft.m.leave, ~ft.m.in, fall(Tu.sfhz(tu), Tu.sfhz_old(tu)), St{b, tm, ns, ct, tu, du})

def ft.s.default(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  setb(St{b, U(tm), Ns.set_mf(Ns.set_sf(ns, 2), 2), ct, Tu.set_mfhz_copy(tu, 1), du}, 17, 1)

def ft.s.sw(+sf: U32, s: St) -> St:
  match sf:
    case 1:
      ft.t(s)
    case 2:
      ft.m(s)
    case _:
      ft.s.default(s)

def ft.s.in(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  ft.s.sw(Ns.sf(ns), St{b, tm, ns, ct, tu, du})

def ft.s.bottom(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_inf(ns, 3), ct, Tu.set_mfhz_copy(tu, 0), du}

# chart INITIALISIERT, state SCHLIESSEN
def ft.s(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ft.s.bottom, ~ft.s.in, I32.is_le(Tu.position(tu), 0), St{b, tm, ns, ct, tu, du})

# chart INITIALISIERT, state BEREIT
def ft.r.a(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_of(Ns.set_inf(ns, 1), 2), ct, Tu.set_mfha_copy(tu, 1), du}

def ft.r.c2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~ft.r.a, rise(Tu.sfha(tu), Tu.sfha_old(tu)) && I32.is_lt(Tu.position(tu), 405), St{b, tm, ns, ct, tu, du})

def ft.r.z(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  setb(St{b, U(tm), Ns.set_mf(Ns.set_sf(Ns.set_inf(ns, 2), 2), 2), ct, Tu.set_mfhz_copy(tu, 1), du}, 17, 1)

def ft.r(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ft.r.z, ~ft.r.c2, rise(Tu.sfhz(tu), Tu.sfhz_old(tu)) && I32.is_gt(Tu.position(tu), 0), St{b, tm, ns, ct, tu, du})

def ft.i.default(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_inf(ns, 3), ct, tu, du}

def ft.i.sw(+i: U32, s: St) -> St:
  match i:
    case 1:
      ft.o(s)
    case 2:
      ft.s(s)
    case 3:
      ft.r(s)
    case _:
      ft.i.default(s)

def ft.i(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  ft.i.sw(Ns.inf(ns), St{b, tm, ns, ct, tu, du})

# chart B, state INITIALISIERT
def ft.b3.e3(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, Tm.set_sc2352(U(tm), Tm.time(tm)), Ns.set_ni(Ns.set_bf(ns, 2), 3), ct, Tu.set_mfhz_copy(tu, 0), du}

def ft.b3.c3(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ft.b3.e3, ~ft.i, rise(Tu.block(tu), Tu.block_old(tu)) && nz(Tu.mfhz(tu)), St{b, tm, ns, ct, tu, du})

def ft.b3.e2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, Tm.set_sc2375(U(tm), Tm.time(tm)), Ns.set_ni(Ns.set_bf(ns, 2), 3), ct, Tu.set_mfha_copy(tu, 0), du}

def ft.b3.c2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~ft.b3.e2, ~ft.b3.c3, rise(Tu.block(tu), Tu.block_old(tu)) && nz(Tu.mfha(tu)), St{b, tm, ns, ct, tu, du})

def ft.b3.e1(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_bf(ns, 1), ct, Tu.set_mfha_copy(Tu.set_mfhz_copy(tu, 0), 0), du}

def ft.b3(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  +n = Ct.n(ct)
  +over = I32.is_gt(n, 60) && Bool.not(I32.is_gt(Ct.n_old(ct), 60))
  pick(~ft.b3.e1, ~ft.b3.c2, over && Bool.not(nz(Ct.inrevers1(ct)) || nz(Ct.inrevers2(ct))), St{b, tm, ns, ct, tu, du})

def ft.b.default(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_bf(ns, 2), ct, tu, du}

def ft.b.sw(+bf: U32, s: St) -> St:
  match bf:
    case 1:
      ft.b1(s)
    case 2:
      ft.b2(s)
    case 3:
      ft.b3(s)
    case _:
      ft.b.default(s)

def ft.b(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  ft.b.sw(Ns.bf(ns), St{b, tm, ns, ct, tu, du})

# chart WIEDERHOLSPERRE, state WDHSP
def ft.wd.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_wf(ns, 1), Ct.set_n(ct, (Ct.n(ct) - 1 : U32)), tu, du}

# step == 1 && tm != 0 && time - tm == d
def ft.after(+step: U32, +tm: U32, +time: U32, +d: U32) -> Bool:
  U32.is_eq(step, 1) && nz(tm) && U32.is_eq((time - tm : U32), d)

def ft.wd(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  +moving = nz(Tu.mfhz(tu)) || nz(Tu.mfha(tu))
  when(~ft.wd.go, ft.after(Tm.step(tm), Tm.tm_w(tm), Tm.time(tm), 3) && (Bool.not(moving) && I32.is_gt(Ct.n(ct), 0)), St{b, tm, ns, ct, tu, du})

def ft.w.default(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  setb(St{b, U(tm), Ns.set_wf(ns, 1), ct, tu, du}, 5, 1)

def ft.w.sw(+w: U32, s: St) -> St:
  match w:
    case 1:
      ft.wd(s)
    case _:
      ft.w.default(s)

def ft.w.in(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  ft.w.sw(Ns.wf(ns), St{b, tm, ns, ct, tu, du})

# chart A, state WIEDERHOLSPERRE
def ft.a1.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  setb(St{b, U(tm), Ns.set_wf(Ns.set_af(ns, 1), 1), Ct.set_n(ct, (Ct.n(ct) + 1 : U32)), tu, du}, 5, 1)

def ft.a1.at(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  +moving = nz(Tu.mfhz(tu)) || nz(Tu.mfha(tu))
  pick(~ft.a1.go, ~ft.w.in, ft.after(Tm.step(tm), Tm.tm_wb(tm), Tm.time(tm), 1) && moving, St{b, tm, ns, ct, tu, du})

def ft.a1(s: St) -> St:
  ft.a1.at(setb(s, 5, 0))

def ft.a.default(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  setb(St{b, U(tm), Ns.set_wf(Ns.set_af(ns, 1), 1), Ct.set_n(ct, 0), tu, du}, 5, 1)

def ft.a.sw(+a: U32, s: St) -> St:
  match a:
    case 1:
      ft.a1(s)
    case _:
      ft.a.default(s)

def ft.a(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  ft.a.sw(Ns.af(ns), St{b, tm, ns, ct, tu, du})

# if (!active(KINDERSICHERUNG_CTRL)) its state = 3
def ft.kk3(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, tm, Ns.set_kk(ns, 3), ct, tu, du}

# if (!active(BLOCK_ERKENNUNG_CTRL)) { clr(entered_EINSCHALTSTROM_MESSEN); its state = 1 }
def ft.be1(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  setb(St{b, tm, Ns.set_be(ns, 1), ct, tu, du}, 0, 0)

def ft.on(s: St) -> St:
  s = onbit(~id, ~ft.kk3, bit(s, 10))
  s = setb(s, 11, 0)
  s = onbit(~id, ~ft.be1, bit(s, 19))
  s = setb(s, 20, 0)
  s = setb(s, 11, 1)
  s = setb(s, 20, 1)
  s = ft.b(s)
  s = ft.a(s)
  cpy(cpy(s, 5, 4), 7, 6)

# !active && active_old && !active_copy: clr(entered_WIEDERHOLSPERRE), clr(exited_BEREIT)
def ft.off(s: St) -> St:
  setb(setb(s, 4, 0), 6, 0)

def ft.off.copy(s: St) -> St:
  onbit(~id, ~ft.off, bit(s, 14))

def ft.off.old(s: St) -> St:
  onbit(~ft.off.copy, ~id, bit(s, 15))

def tuermodul(s: St) -> St:
  s = onbit(~id, ~ft.off.old, bit(s, 13))
  onbit(~ft.on, ~id, bit(s, 13))

# statemate_generic_EINKLEMMSCHUTZ_CTRL
# -------------------------------------

def ek1.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  setb(St{b, U(tm), Ns.set_ek(ns, 2), ct, tu, du}, 24, 1)

# state NORMALBETRIEB
def ek1(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~ek1.go, rise(Tu.eks(tu), Tu.eks_old(tu)) && Bool.not(nz(Tu.sfhz(tu)) && nz(Tu.sfha(tu))), St{b, tm, ns, ct, tu, du})

def ek2.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_ek(ns, 1), ct, tu, du}

def ek2.at(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~ek2.go, fall(Tu.eks(tu), Tu.eks_old(tu)), St{b, tm, ns, ct, tu, du})

# state EINKLEMMUNG
def ek2(s: St) -> St:
  ek2.at(setb(s, 24, 0))

def ek.default(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_ek(ns, 1), ct, tu, du}

def ek.sw(+e: U32, s: St) -> St:
  match e:
    case 1:
      ek1(s)
    case 2:
      ek2(s)
    case _:
      ek.default(s)

def ek.on(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  ek.sw(Ns.ek(ns), St{b, tm, ns, ct, tu, du})

def einklemmschutz(s: St) -> St:
  onbit(~ek.on, ~id, bit(s, 16))

# statemate_generic_BLOCK_ERKENNUNG_CTRL
# --------------------------------------

# state KEINE_BEWEGUNG
def be1.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  setb(St{b, U(tm), Ns.set_bw(Ns.set_be(ns, 2), 3), Ct.set_i_ein_max(Ct.set_be_n(ct, 0), 2), Tu.set_block_copy(tu, 0), du}, 0, 1)

def be1(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  +i = Tu.i_ein(tu)
  when(~be1.go, U32.is_ne(i, Tu.i_ein_old(tu)) && I32.is_gt(i, 0), St{b, tm, ns, ct, tu, du})

# state FENSTER_BEWEGT_SICH
def bw2.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_bw(ns, 1), ct, Tu.set_block_copy(tu, 1), du}

def bw2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~bw2.go, I32.is_gt(Tu.i_ein(tu), (Ct.i_ein_max(ct) - 2 : U32)), St{b, tm, ns, ct, tu, du})

# state EINSCHALTSTROM_MESSEN, its static reaction
def bw3.max(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, tm, ns, Ct.set_i_ein_max(ct, Tu.i_ein(tu)), tu, du}

def bw3.count(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  +ct = Ct.set_be_n(ct, (Ct.be_n(ct) + 1 : U32))
  when(~bw3.max, I32.is_gt(Tu.i_ein(tu), Ct.i_ein_max(ct)), St{b, tm, ns, ct, tu, du})

def bw3.tick(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~bw3.count, ft.after(Tm.step(tm), Tm.tm_e(tm), Tm.time(tm), 2), St{b, tm, ns, ct, tu, du})

def bw3.static(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~bw3.tick, U32.is_eq(Ns.bw(ns), 3), St{b, tm, ns, ct, tu, du})

def bw3.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_bw(ns, 2), ct, tu, du}

def bw3.at(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~bw3.go, ~bw3.static, U32.is_eq(Ct.be_n(ct), 11) && Bool.not(U32.is_eq(Ct.be_n_old(ct), 11)), St{b, tm, ns, ct, tu, du})

def bw3(s: St) -> St:
  bw3.at(setb(s, 0, 0))

def bw.default(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  setb(St{b, U(tm), Ns.set_bw(ns, 3), Ct.set_i_ein_max(Ct.set_be_n(ct, 0), 2), tu, du}, 0, 1)

def bw.sw(+w: U32, s: St) -> St:
  match w:
    case 1:
      s
    case 2:
      bw2(s)
    case 3:
      bw3(s)
    case _:
      bw.default(s)

def bw.in(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  bw.sw(Ns.bw(ns), St{b, tm, ns, ct, tu, du})

def be2.leave(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_bw(Ns.set_be(ns, 1), 0), ct, tu, du}

# state BEWEGUNG
def be2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~be2.leave, ~bw.in, fall(Tu.mfha(tu), Tu.mfha_old(tu)) || fall(Tu.mfhz(tu), Tu.mfhz_old(tu)), St{b, tm, ns, ct, tu, du})

def be.default(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_be(ns, 1), ct, tu, du}

def be.sw(+e: U32, s: St) -> St:
  match e:
    case 1:
      be1(s)
    case 2:
      be2(s)
    case _:
      be.default(s)

def be.on(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  be.sw(Ns.be(ns), St{b, tm, ns, ct, tu, du})

def be.off(s: St) -> St:
  setb(s, 0, 0)

def be.off.copy(s: St) -> St:
  onbit(~id, ~be.off, bit(s, 20))

def be.off.old(s: St) -> St:
  onbit(~be.off.copy, ~id, bit(s, 21))

def block_erkennung(s: St) -> St:
  s = onbit(~id, ~be.off.old, bit(s, 19))
  onbit(~be.on, ~id, bit(s, 19))

# statemate_FH_DU
# ---------------

# chart FH_STEUERUNG_DUMMY
def dy1.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_dy(ns, 2), ct, tu, Du.set_mfh(du, 0)}

def dy1(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~dy1.go, fall(Du.mfhz(du), Du.mfhz_old(du)), St{b, tm, ns, ct, tu, du})

def dy2.a(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_dy(ns, 3), ct, tu, Du.set_mfh(du, 100)}

def dy2.c2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~dy2.a, rise(Du.mfha(du), Du.mfha_old(du)), St{b, tm, ns, ct, tu, du})

def dy2.z(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_dy(ns, 1), ct, tu, Du.set_mfh(du, (0 - 100 : U32))}

def dy2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  pick(~dy2.z, ~dy2.c2, rise(Du.mfhz(du), Du.mfhz_old(du)), St{b, tm, ns, ct, tu, du})

def dy3.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_dy(ns, 2), ct, tu, Du.set_mfh(du, 0)}

def dy3(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~dy3.go, fall(Du.mfha(du), Du.mfha_old(du)), St{b, tm, ns, ct, tu, du})

def dy.default(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, U(tm), Ns.set_dy(ns, 2), ct, tu, Du.set_mfh(du, 0)}

def dy.sw(+d: U32, s: St) -> St:
  match d:
    case 1:
      dy1(s)
    case 2:
      dy2(s)
    case 3:
      dy3(s)
    case _:
      dy.default(s)

def dummy(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  dy.sw(Ns.dy(ns), St{b, tm, ns, ct, tu, du})

# entering the charts that are not active
def du.ek1(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, tm, Ns.set_ek(ns, 1), ct, tu, du}

def du.ft(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  s = {St{b, tm, Ns.set_wf(Ns.set_af(Ns.set_bf(ns, 2), 1), 1), Ct.set_n(ct, 0), tu, du} : St}
  setb(setb(setb(s, 4, 0), 6, 0), 5, 1)

def du.activate(s: St) -> St:
  s = onbit(~id, ~ft.kk3, bit(s, 10))
  s = setb(s, 11, 0)
  s = onbit(~id, ~du.ek1, bit(s, 16))
  s = setb(s, 17, 0)
  s = onbit(~id, ~ft.be1, bit(s, 19))
  s = setb(s, 20, 0)
  s = onbit(~id, ~du.ft, bit(s, 13))
  s = setb(s, 14, 0)
  s = setb(s, 11, 1)
  s = setb(s, 17, 1)
  s = setb(s, 20, 1)
  setb(s, 14, 1)

# the static reactions of FH_DU: the CAN and discrete switch signals
def du.r1.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, tm, ns, ct, tu, Du.set_ftzu(du, Du.zucan(du))}

def du.r1(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~du.r1.go, U32.is_ne(Du.zucan(du), Du.zucan_old(du)) && z(Du.door_id(du)), St{b, tm, ns, ct, tu, du})

def du.r2.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, tm, ns, ct, tu, Du.set_zucan(du, Du.zudisc_t(du))}

def du.r2(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~du.r2.go, U32.is_ne(Du.zudisc_t(du), Du.zudisc_t_old(du)) && nz(Du.door_id(du)), St{b, tm, ns, ct, tu, du})

def du.r3.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, tm, ns, ct, tu, Du.set_ftauf(du, Du.aufcan(du))}

def du.r3(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~du.r3.go, U32.is_ne(Du.aufcan(du), Du.aufcan_old(du)) && z(Du.door_id(du)), St{b, tm, ns, ct, tu, du})

def du.r4.go(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, tm, ns, ct, tu, Du.set_aufcan(du, Du.aufdisc_t(du))}

def du.r4(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  when(~du.r4.go, U32.is_ne(Du.aufdisc_t(du), Du.aufdisc_t_old(du)) && nz(Du.door_id(du)), St{b, tm, ns, ct, tu, du})

# the copies between the FH_DU and FH_TUERMODUL signals around each chart
def to_tu(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, tm, ns, ct, sync.tu(du, tu), du}

def sync(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  +du = sync.du(tu, du)
  St{b, tm, ns, ct, sync.tu(du, tu), du}

def sync_du(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, tm, ns, ct, tu, sync.du(tu, du)}

# the end of a step: the _old values and the copies
def olds(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, tm, ns, olds.ct(ct), olds.tu(tu), olds.du(du)}

# stable = 1; step++
def du.begin(s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  St{b, Tm.set_step(Tm.set_stable(tm, 1), (Tm.step(tm) + 1 : U32)), ns, ct, tu, du}

# one step of the window lift
def du.step(+k: U32, +i: U32, s: St) -> St:
  s = du.begin(s)
  s = sense(k, i, s)
  s = dummy(s)
  s = du.activate(s)
  s = du.r1(s)
  s = du.r2(s)
  s = du.r3(s)
  s = du.r4(s)
  s = cpy(s, 10, 12)
  s = cpy(s, 13, 15)
  s = cpy(s, 16, 18)
  s = cpy(s, 19, 21)
  s = to_tu(s)
  s = kindersicherung(s)
  s = sync(s)
  s = tuermodul(s)
  s = sync(s)
  s = einklemmschutz(s)
  s = sync(s)
  s = block_erkennung(s)
  s = sync_du(s)
  s = cpy(s, 11, 10)
  s = cpy(s, 14, 13)
  s = cpy(s, 17, 16)
  s = cpy(s, 20, 19)
  olds(s)

def du.loop(n: Nat, +k: U32, +i: U32, s: St) -> St:
  match n:
    case 0n:
      s
    case 1n+p:
      du.loop(p, k, (i + 1 : U32), du.step(k, i, s))

# time = 1; stable = 0; step = 0; then 100 steps
def fh_du(+k: U32, s: St) -> St:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  +tm = Tm.set_step(Tm.set_stable(Tm.set_time(tm, 1), 0), 0)
  du.loop(100n, k, 0, St{b, tm, ns, ct, tu, du})

# Runs
# ----

def zero(n: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      zero(p, (i + 1 : U32), a[i] <- 0)

# statemate_reset, then statemate_init (whose zeros are already there)
def init(s: St) -> St:
  St{b, _, _, _, _, _} = s
  interface(St{zero(64n, 0, b), Tm.zero(), Ns.zero(), Ct.zero(), Tu.zero(), Du.zero()})

# statemate_return's checksum: bitlist[i] << i summed for i = 63 .. 0 (the
# bits from 32 up fall out of the 32-bit sum)
@unsafe def bits.sum(n: Nat, +i: U32, +h: U32, b: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (b, h)
    case 1n+p:
      bits.sum.at(p, i, h, b[i])

@unsafe def bits.sum.at(n: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (b, +x) = r
  +v = Bool.pick(U32, U32.is_lt(i, 32), U32.shln(x, U32.to_nat(i)), 0)
  bits.sum(n, (i - 1 : U32), (h + v : U32), b)

@unsafe def hash.at(+h: U32, +tm: Tm, +ns: Ns, +ct: Ct, +tu: Tu, +du: Du, r: Array<U32> & U32) -> St & U32:
  (b, +sum) = r
  +h = Du.hash(Tu.hash(Ct.hash(Ns.hash(Tm.hash(h, tm), ns), ct), tu), du)
  (St{b, tm, ns, ct, tu, du}, (h * 31 + sum : U32))

# h = h * 31 + x over every variable (the records' fields in order), then
# over the bitlist checksum
@unsafe def hash(+h: U32, s: St) -> St & U32:
  St{b, +tm, +ns, +ct, +tu, +du} = s
  hash.at(h, tm, ns, ct, tu, du, bits.sum(64n, 63, 0, b))

@unsafe def runs(n: Nat, +k: U32, +h: U32, s: St) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, hash(h, fh_du(k, init(s))))

@unsafe def runs.at(n: Nat, +k: U32, r: St & U32) -> U32:
  (s, +h) = r
  runs(n, (k + 1 : U32), h, s)

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, St{[0 : U32*64n], Tm.zero(), Ns.zero(), Ct.zero(), Tu.zero(), Du.zero()}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(2000000n, List.length(&1, String, args))))
