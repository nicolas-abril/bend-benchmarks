# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's powerwindow (tacle/tacle-bench @ c6a0d73e47,
# bench/app/powerwindow/: powerwindow.c, powerwindow_PW_Control_DRV.c,
# powerwindow_PW_Control_PSG_{Front,BackL,BackR}.c, powerwindow_debounce.c,
# powerwindow_controlexclusion.c, powerwindow_powerwindow_control.c,
# powerwindow_const_params.c, powerwindow_inputs.c; CoSys-Lab, University of
# Antwerp); deviations in tacle/README.md.
# Licence: GPL, as powerwindow is (its files say "GNU General Public
# License", no version; their headers are kept in tacle/reference/powerwindow/).
#
# powerwindow: Simulink-generated code for a car's four power windows, stepped
# every 5 ms over 977 steps of recorded switch and sensor inputs. The driver
# model debounces the driver's eight switches (up/down for each window) and
# runs the driver's window; each passenger model (front, back-left, back-right)
# debounces the passenger's two switches, merges them with the driver's
# debounced ones (control exclusion) and runs its window. A window is a
# Stateflow chart (Neutral / Up / Down with auto modes, end-of-range and pinch
# sensing) triggered on both edges of a 50 ms pulse; a debounce is a chart on
# a 10 ms pulse. Each model's states are a record (Deb, Ctl, Drv, Psg); the 22
# input sequences live in Arrays (one for the input arrays the models read,
# one for the tables they are copied from at the start of every run, as
# powerwindow_main does). Run k copies the sequences rotated left by
# k mod 977, so every run does the same 977 steps on different inputs. Prints
# the run count and a hash of the 26 outputs of every step of every run,
# h = h * 31 + outputs packed in a word. RUNS is 9,000 times the number of
# command-line words (1 with no arguments).

import Base

# C ints (two's complement in a U32): the pulse generators' counters are C longs

def I32.flip(+a: U32) -> U32:
  U32.xor(a, 2147483648)

# a < b as C ints
def I32.is_lt(+a: U32, +b: U32) -> Bool:
  U32.is_lt(I32.flip(a), I32.flip(b))

# C's !x on a boolean_T or uint8_T, as 0 or 1
def not(+x: U32) -> U32:
  Bool.to_u32(U32.is_eq(x, 0))

# powerwindow_debounce
# --------------------

# powerwindow_rtDW_debounce_T and the trigger state powerwindow_rtZCE_debounce_T:
# clockTickCounter, is_active_c3_debounce, is_c3_debounce, is_debounce,
# temporalCounter_i1, Chart_Trig_ZCE
type Deb is Data:
  Deb{clk: U32, act: U32, c3: U32, dd: U32, tc: U32, zce: U32}

# a debounce's states and the block output Q (powerwindow_rtB_debounce_T) it
# steps; kept apart from Deb since the passenger models step two debounces on
# one Q
type DQ is Data:
  DQ{d: Deb, q: U32}

# powerwindow_debounce_initialize, _Start and _Init: all zero, the trigger at
# powerwindow_POS_ZCSIG
def Deb.init() -> Deb:
  Deb{0, 0, 0, 0, 0, 1}

def DQ.init() -> DQ:
  DQ{Deb.init(), 0}

# 'debounce' state's timeouts: after 3 ticks, leave for 'Off' or 'On'
def deb.out(t: Bool, +c3: U32, +q2: U32, +clk: U32, +act: U32, +c3o: U32, +dd: U32, +tc: U32, +z: U32, +q: U32) -> DQ:
  match t:
    case True{}:
      DQ{Deb{clk, act, c3, 0, tc, z}, q2}
    case False{}:
      DQ{Deb{clk, act, c3o, dd, tc, z}, q}

# 'debounce': is_debounce is Off (1) or On (2)
def deb.debounce(+dd: U32, +sw: U32, +q: U32, +clk: U32, +act: U32, +c3: U32, +tc: U32, +z: U32) -> DQ:
  match dd:
    case 1:
      # During 'Off'
      match sw:
        case 0:
          DQ{Deb{clk, act, c3, 2, 0, z}, q}
        case _:
          deb.out(U32.is_ge(tc, 3), 2, 1, clk, act, c3, dd, tc, z, q)
    case _:
      # During 'On'
      match sw:
        case 0:
          deb.out(U32.is_ge(tc, 3), 3, 0, clk, act, c3, dd, tc, z, q)
        case _:
          DQ{Deb{clk, act, c3, 1, 0, z}, q}

# is_c3_debounce is debounce (1), Off (2) or On (3)
def deb.c3(+c3: U32, +dd: U32, +sw: U32, +q: U32, +clk: U32, +act: U32, +tc: U32, +z: U32) -> DQ:
  match c3:
    case 1:
      deb.debounce(dd, sw, q, clk, act, c3, tc, z)
    case 2:
      # During 'Off'
      match sw:
        case 0:
          DQ{Deb{clk, act, 1, 2, 0, z}, q}
        case _:
          DQ{Deb{clk, act, c3, dd, tc, z}, q}
    case _:
      # During 'On'
      match sw:
        case 0:
          DQ{Deb{clk, act, c3, dd, tc, z}, q}
        case _:
          DQ{Deb{clk, act, 1, 1, 0, z}, q}

# Chart '<Root>/Chart' on a tick
def deb.chart(+act: U32, +c3: U32, +dd: U32, +sw: U32, +q: U32, +clk: U32, +tc: U32, +z: U32) -> DQ:
  match act:
    case 0:
      # Entry: Chart, into 'Off'
      DQ{Deb{clk, 1, 2, dd, tc, z}, 1}
    case _:
      deb.c3(c3, dd, sw, q, clk, act, tc, z)

def deb.trig(go: Bool, +z: U32, +sw: U32, +q: U32, +clk: U32, +act: U32, +c3: U32, +dd: U32, +tc: U32) -> DQ:
  match go:
    case True{}:
      deb.chart(act, c3, dd, sw, q, clk, Bool.pick(U32, U32.is_lt(tc, 7), (tc + 1 : U32), tc), z)
    case False{}:
      DQ{Deb{clk, act, c3, dd, tc, z}, q}

# powerwindow_debounce_main: one 5 ms step of the switch sw; the output is Q
def deb(+sw: U32, x: DQ) -> DQ:
  DQ{d, +q} = x
  Deb{+clk, +act, +c3, +dd, +tc, +zce} = d
  # DiscretePulseGenerator '<Root>/period of 10ms'
  +p = Bool.and(I32.is_lt(clk, 1), Bool.not(I32.is_lt(clk, 0)))
  +clk2 = Bool.pick(U32, I32.is_lt(clk, 1), (clk + 1 : U32), 0)
  # triggered on the rising edge of the pulse
  deb.trig(Bool.and(p, U32.is_ne(zce, 1)), Bool.to_u32(p), sw, q, clk2, act, c3, dd, tc)

# C's truth value of x, as 0 or 1
def truth(+x: U32) -> U32:
  Bool.to_u32(U32.is_ne(x, 0))

# powerwindow_controlexclusion_main: the driver's and the passenger's switches
# into one up command (rty_Up) and one down command (rty_Down)
def excl.up(+up_drv: U32, +down_drv: U32, +up_psg: U32, +down_psg: U32) -> U32:
  not(U32.or(U32.and(not(up_drv), truth(down_drv)), U32.and(U32.and(truth(down_drv), not(up_psg)), truth(down_psg))))

def excl.down(+up_drv: U32, +down_drv: U32, +up_psg: U32, +down_psg: U32) -> U32:
  not(U32.or(U32.and(truth(up_drv), not(down_drv)), U32.and(U32.and(truth(up_drv), truth(up_psg)), not(down_psg))))

# powerwindow_powerwindow_control
# -------------------------------

# powerwindow_rtDW_PowerWindow_control, the trigger state and the chart's five
# outputs: clockTickCounter, stateflowcontrolmodel_Trig_ZCE,
# is_active_c2_PowerWindow_contro, is_c2_PowerWindow_control, pinch,
# overcurrent, is_Logic, is_active_Logic, is_Up, is_Down, is_Sensing,
# is_active_Sensing, temporalCounter_i1, temporalCounter_i2, window_up,
# window_down, wake
type Ctl is Data:
  Ctl{clk: U32, zce: U32, act: U32, c2: U32, pi: U32, oc: U32, lg: U32, alg: U32, up: U32, dn: U32, sn: U32, asn: U32, t1: U32, t2: U32, wu: U32, wd: U32, wk: U32}

# powerwindow_powerwindow_control_initialize, _Start and _Init: all zero, the
# trigger at powerwindow_UNINITIALIZED_ZCSIG
def Ctl.init() -> Ctl:
  Ctl{0, 3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}

# rtCP_map_table (powerwindow_rtCP_pooled_6bUUQf1tASYw), the CombinatorialLogic
# '<S2>/map' truth table
def map_table(+i: U32) -> U32:
  match i:
    case 0:
      1
    case 1:
      0
    case 2:
      0
    case 3:
      1
    case 4:
      0
    case 5:
      1
    case 6:
      0
    case 7:
      0
    case 8:
      0
    case 9:
      0
    case 10:
      1
    case _:
      0

def Ctl.set_dn(+v: U32, c: Ctl) -> Ctl:
  Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
  Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, v, sn, asn, t1, t2, wu, wd, wk}

def Ctl.set_up(+v: U32, c: Ctl) -> Ctl:
  Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
  Ctl{clk, zce, act, c2, pi, oc, lg, alg, v, dn, sn, asn, t1, t2, wu, wd, wk}

def Ctl.set_zce(+v: U32, c: Ctl) -> Ctl:
  Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
  Ctl{clk, v, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk}

# Gateway: the temporal counters count the chart's ticks, saturating
def Ctl.tick(c: Ctl) -> Ctl:
  Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, +t1, +t2, wu, wd, wk} = c
  Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, Bool.pick(U32, U32.is_lt(t1, 63), (t1 + 1 : U32), t1), Bool.pick(U32, U32.is_lt(t2, 7), (t2 + 1 : U32), t2), wu, wd, wk}

# 'Logic', 'Down' (is_Logic 1): AutoDown (1), Down (2) or InitDown (3)
def lg.down.down(+m0: U32, c: Ctl) -> Ctl:
  match m0:
    case 0:
      c
    case _:
      Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
      Ctl{clk, zce, act, c2, pi, oc, 2, alg, up, 0, sn, asn, t1, t2, 0, 0, 0}

def lg.initdown.to(+m0: U32, +m2: U32, c: Ctl) -> Ctl:
  match m0:
    case 0:
      match m2:
        case 0:
          c
        case _:
          Ctl.set_dn(2, c)
    case _:
      Ctl.set_dn(1, c)

def lg.initdown(t: Bool, +m0: U32, +m2: U32, c: Ctl) -> Ctl:
  match t:
    case False{}:
      c
    case True{}:
      lg.initdown.to(m0, m2, c)

def lg.down(+m1: U32, +m0: U32, +m2: U32, c: Ctl) -> Ctl:
  match m1:
    case 0:
      Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, +dn, sn, asn, +t1, t2, wu, wd, wk} = c
      match dn:
        case 1:
          Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk}
        case 2:
          lg.down.down(m0, Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk})
        case _:
          lg.initdown(U32.is_ge(t1, 20), m0, m2, Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk})
    case _:
      # to 'Up', into its 'Up'
      Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
      Ctl{clk, zce, act, c2, pi, oc, 3, alg, 3, 0, sn, asn, t1, t2, 1, 0, 1}

# 'Logic', 'Neutral' (is_Logic 2)
def lg.neutral(+m1: U32, +m2: U32, c: Ctl) -> Ctl:
  match m1:
    case 0:
      match m2:
        case 0:
          c
        case _:
          # to 'Down', into 'InitDown'
          Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
          Ctl{clk, zce, act, c2, pi, oc, 1, alg, up, 3, sn, asn, 0, t2, 0, 1, 1}
    case _:
      # to 'Up', into 'InitUp'
      Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
      Ctl{clk, zce, act, c2, pi, oc, 3, alg, 2, dn, sn, asn, 0, t2, 1, 0, 1}

# 'Logic', 'Up' (is_Logic 3): AutoUp (1), InitUp (2) or Up (3)
def lg.initup.to(+m0: U32, +m1: U32, c: Ctl) -> Ctl:
  match m0:
    case 0:
      match m1:
        case 0:
          c
        case _:
          Ctl.set_up(3, c)
    case _:
      Ctl.set_up(1, c)

def lg.initup(t: Bool, +m0: U32, +m1: U32, c: Ctl) -> Ctl:
  match t:
    case False{}:
      c
    case True{}:
      lg.initup.to(m0, m1, c)

def lg.up.up(+m0: U32, c: Ctl) -> Ctl:
  match m0:
    case 0:
      c
    case _:
      Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
      Ctl{clk, zce, act, c2, pi, oc, 2, alg, 0, dn, sn, asn, t1, t2, 0, 0, 0}

def lg.up(+m2: U32, +m0: U32, +m1: U32, c: Ctl) -> Ctl:
  match m2:
    case 0:
      Ctl{clk, zce, act, c2, pi, oc, lg, alg, +up, dn, sn, asn, +t1, t2, wu, wd, wk} = c
      match up:
        case 1:
          Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk}
        case 2:
          lg.initup(U32.is_ge(t1, 20), m0, m1, Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk})
        case _:
          lg.up.up(m0, Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk})
    case _:
      # to 'Down', into its 'Down'
      Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
      Ctl{clk, zce, act, c2, pi, oc, 1, alg, 0, 2, sn, asn, t1, t2, 0, 1, 1}

# During 'Logic'
def logic(+m0: U32, +m1: U32, +m2: U32, c: Ctl) -> Ctl:
  Ctl{clk, zce, act, c2, pi, oc, +lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
  match lg:
    case 1:
      lg.down(m1, m0, m2, Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk})
    case 2:
      lg.neutral(m1, m2, Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk})
    case _:
      lg.up(m2, m0, m1, Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk})

# 'Sensing': SenseEnd (1), SensePinch (2) or Start (3)
def sense.end(t: Bool, +rt: U32, c: Ctl) -> Ctl:
  match t:
    case True{}:
      # to 'Start'
      Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
      Ctl{clk, zce, act, c2, 0, 0, lg, alg, up, dn, 3, asn, t1, 0, wu, wd, wk}
    case False{}:
      Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
      Ctl{clk, zce, act, c2, pi, Bool.to_u32(U32.is_gt(rt, 184)), lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk}

def sense.pinch(t: Bool, +rt: U32, c: Ctl) -> Ctl:
  match t:
    case True{}:
      # to 'SenseEnd'
      Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
      Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, 1, asn, t1, t2, wu, wd, wk}
    case False{}:
      Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
      Ctl{clk, zce, act, c2, Bool.to_u32(U32.is_gt(rt, 92)), oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk}

# During 'Sensing'
def sensing(+lo: U32, +rt: U32, c: Ctl) -> Ctl:
  Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, +sn, asn, t1, +t2, +wu, +wd, wk} = c
  match sn:
    case 1:
      sense.end(Bool.and(U32.is_eq(lo, 0), U32.is_eq(wu, 1)), rt, Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk})
    case 2:
      sense.pinch(Bool.or(U32.is_eq(lo, 1), U32.is_eq(wd, 1)), rt, Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk})
    case _:
      # 'Start': to 'SensePinch' after 6 ticks
      Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, Bool.pick(U32, U32.is_ge(t2, 6), 2, sn), asn, t1, t2, wu, wd, wk}

# from 'EndReached' or 'Pinch' back into 'System' once the time is up
def ticks.system(t: Bool, c: Ctl) -> Ctl:
  match t:
    case True{}:
      Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
      Ctl{clk, zce, act, 3, 0, 0, 2, 1, up, dn, 3, 1, t1, 0, 0, 0, 0}
    case False{}:
      c

# 'System': leave it on a pinch or on overcurrent, else step 'Logic' and
# 'Sensing'
def ticks.system.in(+pi: U32, +oc: U32, +lo: U32, +rt: U32, +m0: U32, +m1: U32, +m2: U32, c: Ctl) -> Ctl:
  match pi:
    case 1:
      # exit 'System' to 'Pinch': the window goes down
      Ctl{clk, zce, act, c2, pi2, oc2, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
      Ctl{clk, zce, act, 2, pi2, oc2, 0, 0, 0, 0, 0, 0, 0, t2, 0, 1, wk}
    case _:
      match oc:
        case 1:
          # exit 'System' to 'EndReached'
          Ctl{clk, zce, act, c2, pi2, oc2, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
          Ctl{clk, zce, act, 1, pi2, oc2, 0, 0, 0, 0, 0, 0, 0, t2, 0, 0, wk}
        case _:
          sensing(lo, rt, logic(m0, m1, m2, c))

def ticks.c2(+c2: U32, +t1: U32, +pi: U32, +oc: U32, +lo: U32, +rt: U32, +m0: U32, +m1: U32, +m2: U32, c: Ctl) -> Ctl:
  match c2:
    case 1:
      ticks.system(U32.is_ge(t1, 10), c)
    case 2:
      ticks.system(U32.is_ge(t1, 40), c)
    case _:
      ticks.system.in(pi, oc, lo, rt, m0, m1, m2, c)

# powerwindow_powerwindow_con_broadcast_ticks: the chart's step;
# is_c2_PowerWindow_control is EndReached (1), Pinch (2) or System (3)
def ticks(+lo: U32, +rt: U32, +m0: U32, +m1: U32, +m2: U32, c: Ctl) -> Ctl:
  Ctl{clk, zce, +act, +c2, +pi, +oc, lg, alg, up, dn, sn, asn, +t1, t2, wu, wd, wk} = c
  match act:
    case 0:
      # Entry: the chart, into 'System': 'Logic' at 'Neutral', 'Sensing' at 'Start'
      Ctl{clk, zce, 1, 3, 0, 0, 2, 1, up, dn, 3, 1, t1, 0, 0, 0, 0}
    case _:
      ticks.c2(c2, t1, pi, oc, lo, rt, m0, m1, m2, Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk})

def ctl.trig(go: Bool, +z: U32, +lo: U32, +rt: U32, +m0: U32, +m1: U32, +m2: U32, c: Ctl) -> Ctl:
  match go:
    case True{}:
      Ctl.set_zce(z, ticks(lo, rt, m0, m1, m2, Ctl.tick(c)))
    case False{}:
      Ctl.set_zce(z, c)

def ctl.go(+lo: U32, +rt: U32, +m0: U32, +m1: U32, +m2: U32, c: Ctl) -> Ctl:
  Ctl{+clk, +zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk} = c
  # DiscretePulseGenerator '<S2>/period of 50ms'
  +p = Bool.and(I32.is_lt(clk, 5), Bool.not(I32.is_lt(clk, 0)))
  +clk2 = Bool.pick(U32, I32.is_lt(clk, 9), (clk + 1 : U32), 0)
  # the chart is triggered on either edge of the pulse
  ctl.trig(Bool.and(Bool.xor(p, U32.is_eq(zce, 1)), U32.is_ne(zce, 3)), Bool.to_u32(p), lo, rt, m0, m1, m2, Ctl{clk2, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk})

# powerwindow_powerwindow_control_main: one 5 ms step on the up and down
# commands, the end-of-range sensor and the motor current
def ctl(+u: U32, +d: U32, +eod: U32, +cur: U32, c: Ctl) -> Ctl:
  # Logic '<S2>/Logical Operator', RateTransition1 and the map's row
  +row = (u * 2 + d : U32)
  ctl.go(not(eod), cur, map_table(row), map_table((row + 4 : U32)), map_table((row + 8 : U32)), c)

# the three window models
# ---------------------

# powerwindow_ExternalInputs_powerwindow_PW_C, In1 .. In10
type U10 is Data:
  U10{in1: U32, in2: U32, in3: U32, in4: U32, in5: U32, in6: U32, in7: U32, in8: U32, in9: U32, in10: U32}

# the passenger models' inputs read from the input sequences:
# Up_PSG_x, Down_PSG_x, endofdetectionrange, currentsense
type U4 is Data:
  U4{up: U32, dn: U32, eod: U32, cur: U32}

# powerwindow_ExternalOutputs_powerwindow_PW_, Out1 .. Out11
type Y is Data:
  Y{o1: U32, o2: U32, o3: U32, o4: U32, o5: U32, o6: U32, o7: U32, o8: U32, o9: U32, o10: U32, o11: U32}

# powerwindow_D_Work_powerwindow_PW_Control_D: the driver model's debounces
# (Debounce_Up_DRV, Debounce_Down_DRV, Debounce_Up_PSG_BackL, .._Down_PSG_BackL,
# .._Up_PSG_Front, .._Down_PSG_Front, .._Up_PSG_BackR, .._Down_PSG_BackR) and
# its window (PW_DRV); the debounces' Q are its Out6 .. Out11
type Drv is Data:
  Drv{dup: DQ, ddn: DQ, lup: DQ, ldn: DQ, fup: DQ, fdn: DQ, rup: DQ, rdn: DQ, c: Ctl}

# powerwindow_D_Work_PW_Control_PSG_x: a passenger model's debounce_Up and
# debounce_Down states, the one Q both step (Debounce_Down_DWORK1.rtb: the
# generated code hands debounce_Up the down debounce's block output too), and
# its window
type Psg is Data:
  Psg{up: Deb, dn: Deb, q: U32, c: Ctl}

def Drv.init() -> Drv:
  Drv{DQ.init(), DQ.init(), DQ.init(), DQ.init(), DQ.init(), DQ.init(), DQ.init(), DQ.init(), Ctl.init()}

def Psg.init() -> Psg:
  Psg{Deb.init(), Deb.init(), 0, Ctl.init()}

def drv.ctl(+in1: U32, +in3: U32, dup: DQ, ddn: DQ, lup: DQ, ldn: DQ, fup: DQ, fdn: DQ, rup: DQ, rdn: DQ, c: Ctl) -> Drv:
  DQ{d1, +q1} = dup
  DQ{d2, +q2} = ddn
  Drv{DQ{d1, q1}, DQ{d2, q2}, lup, ldn, fup, fdn, rup, rdn, ctl(q1, q2, in1, in3, c)}

# powerwindow_PW_Control_DRV_main: the driver's window and the debounces of
# the driver's switches for the other three
def drv.main(u: U10, s: Drv) -> Drv:
  U10{+in1, +in2, +in3, +in4, +in5, +in6, +in7, +in8, +in9, +in10} = u
  Drv{dup, ddn, lup, ldn, fup, fdn, rup, rdn, c} = s
  drv.ctl(in1, in3, deb(in2, dup), deb(in4, ddn), deb(in9, lup), deb(in10, ldn), deb(in5, fup), deb(in6, fdn), deb(in7, rup), deb(in8, rdn), c)

# the driver model's outputs Out1 .. Out11
def Drv.y(s: Drv) -> Drv & Y:
  Drv{dup, ddn, lup, ldn, fup, fdn, rup, rdn, c} = s
  DQ{d10, +o10} = lup
  DQ{d11, +o11} = ldn
  DQ{d6, +o6} = fup
  DQ{d7, +o7} = fdn
  DQ{d8, +o8} = rup
  DQ{d9, +o9} = rdn
  Ctl{clk, zce, act, c2, +pi, +oc, lg, alg, up, dn, sn, asn, t1, t2, +wu, +wd, +wk} = c
  (Drv{dup, ddn, DQ{d10, o10}, DQ{d11, o11}, DQ{d6, o6}, DQ{d7, o7}, DQ{d8, o8}, DQ{d9, o9}, Ctl{clk, zce, act, c2, pi, oc, lg, alg, up, dn, sn, asn, t1, t2, wu, wd, wk}}, Y{wu, wd, oc, pi, wk, o6, o7, o8, o9, o10, o11})

def psg.ctl(+up_drv: U32, +down_drv: U32, +qa: U32, +eod: U32, +cur: U32, up: Deb, c: Ctl, r: DQ) -> Psg:
  DQ{dn, +qb} = r
  Psg{up, dn, qb, ctl(excl.up(up_drv, down_drv, qa, qb), excl.down(up_drv, down_drv, qa, qb), eod, cur, c)}

def psg.down(+up_drv: U32, +down_drv: U32, +sw: U32, +eod: U32, +cur: U32, dn: Deb, c: Ctl, r: DQ) -> Psg:
  DQ{up, +qa} = r
  psg.ctl(up_drv, down_drv, qa, eod, cur, up, c, deb(sw, DQ{dn, qa}))

# powerwindow_PW_Control_PSG_x_main: a passenger's window, on the driver
# model's debounced switches for it and the passenger's own
def psg.main(+up_drv: U32, +down_drv: U32, u: U4, s: Psg) -> Psg:
  U4{+up_psg, +down_psg, +eod, +cur} = u
  Psg{up, dn, +q, c} = s
  psg.down(up_drv, down_drv, down_psg, eod, cur, dn, c, deb(up_psg, DQ{up, q}))

# the passenger model's outputs window_up, window_down, overcurrent, pinch,
# wake, packed from bit 0
def Psg.w(s: Psg) -> Psg & U32:
  Psg{up, dn, +q, c} = s
  Ctl{clk, zce, act, c2, +pi, +oc, lg, alg, up2, dn2, sn, asn, t1, t2, +wu, +wd, +wk} = c
  (Psg{up, dn, q, Ctl{clk, zce, act, c2, pi, oc, lg, alg, up2, dn2, sn, asn, t1, t2, wu, wd, wk}}, (wu + wd * 2 + oc * 4 + pi * 8 + wk * 16 : U32))

# the input sequences
# -------------------

# The 22 input arrays (powerwindow.c's *_Input_* globals, which the models
# read) live in one Array<U32>, 1024 slots apart, and the 22 input tables
# (powerwindow_inputs.c's *_Array globals they are copied from) in another,
# at the same channels: 0 .. 9 the driver model's In1 .. In10 (end of range,
# Up_DRV, current, Down_DRV, Up/Down Front, Up/Down BackR, Up/Down BackL),
# 10 .. 13 the front passenger's Up, Down, end of range, current, 14 .. 17
# back-left's, 18 .. 21 back-right's.

def CH() -> U32:
  1024

def LEN() -> U32:
  977

def next(+j: U32) -> U32:
  Bool.pick(U32, U32.is_eq((j + 1 : U32), LEN()), 0, (j + 1 : U32))

type IT is Type:
  IT{ins: Array<U32>, tab: Array<U32>}

# powerwindow_Booleaninputarray_initialize and _Uint8inputarray_initialize:
# input array dst = table src, rotated left by the run's k (j runs from k)
@unsafe def copy(n: Nat, +i: U32, +j: U32, +dst: U32, +src: U32, it: IT) -> IT:
  match n:
    case 0n:
      it
    case 1n+p:
      IT{ins, tab} = it
      copy.at(p, i, j, dst, src, ins, tab[(src + j : U32)])

@unsafe def copy.at(p: Nat, +i: U32, +j: U32, +dst: U32, +src: U32, ins: Array<U32>, r: Array<U32> & U32) -> IT:
  (tab, +v) = r
  copy(p, (i + 1 : U32), next(j), dst, src, IT{ins[(dst + i : U32)] <- v, tab})

# the same with the table as its own destination (the copy of
# currentsense_DRV_Array onto itself)
@unsafe def copy.self(n: Nat, +i: U32, +j: U32, +ch: U32, it: IT) -> IT:
  match n:
    case 0n:
      it
    case 1n+p:
      IT{ins, tab} = it
      copy.self.at(p, i, j, ch, ins, tab[(ch + j : U32)])

@unsafe def copy.self.at(p: Nat, +i: U32, +j: U32, +ch: U32, ins: Array<U32>, r: Array<U32> & U32) -> IT:
  (tab, +v) = r
  copy.self(p, (i + 1 : U32), next(j), ch, IT{ins, tab[(ch + i : U32)] <- v})

def cp(+dst: U32, +src: U32, +k: U32, it: IT) -> IT:
  copy(977n, 0, k, (dst * CH() : U32), (src * CH() : U32), it)

# powerwindow_input_initialize_DRV, upstream's copies in its order: the 7th
# copies BackR's Up table into BackL's Down input (over the 6th), so BackR's
# Up input (In7) is never written and stays 0, and the 10th copies the
# driver's current table onto itself, so its current input (In3) stays 0
def input.drv(+k: U32, it: IT) -> IT:
  copy.self(977n, 0, k, (2 * CH() : U32), cp(0, 0, k, cp(7, 7, k, cp(9, 6, k, cp(9, 9, k, cp(8, 8, k, cp(5, 5, k, cp(4, 4, k, cp(3, 3, k, cp(1, 1, k, it))))))))))

# powerwindow_input_initialize_PSG_x, channels ch .. ch + 3
def input.psg(+ch: U32, +k: U32, it: IT) -> IT:
  cp((ch + 3 : U32), (ch + 3 : U32), k, cp((ch + 2 : U32), (ch + 2 : U32), k, cp((ch + 1 : U32), (ch + 1 : U32), k, cp(ch, ch, k, it))))

# powerwindow_init_DRV(i): the driver model's inputs at step i
def drv.u10(+v1: U32, +v2: U32, +v3: U32, +v4: U32, +v5: U32, +v6: U32, +v7: U32, +v8: U32, +v9: U32, r: Array<U32> & U32) -> Array<U32> & U10:
  (a, +v10) = r
  (a, U10{v1, v2, v3, v4, v5, v6, v7, v8, v9, v10})

def drv.u9(+i: U32, +v1: U32, +v2: U32, +v3: U32, +v4: U32, +v5: U32, +v6: U32, +v7: U32, +v8: U32, r: Array<U32> & U32) -> Array<U32> & U10:
  (a, +v9) = r
  drv.u10(v1, v2, v3, v4, v5, v6, v7, v8, v9, a[(9 * CH() + i : U32)])

def drv.u8(+i: U32, +v1: U32, +v2: U32, +v3: U32, +v4: U32, +v5: U32, +v6: U32, +v7: U32, r: Array<U32> & U32) -> Array<U32> & U10:
  (a, +v8) = r
  drv.u9(i, v1, v2, v3, v4, v5, v6, v7, v8, a[(8 * CH() + i : U32)])

def drv.u7(+i: U32, +v1: U32, +v2: U32, +v3: U32, +v4: U32, +v5: U32, +v6: U32, r: Array<U32> & U32) -> Array<U32> & U10:
  (a, +v7) = r
  drv.u8(i, v1, v2, v3, v4, v5, v6, v7, a[(7 * CH() + i : U32)])

def drv.u6(+i: U32, +v1: U32, +v2: U32, +v3: U32, +v4: U32, +v5: U32, r: Array<U32> & U32) -> Array<U32> & U10:
  (a, +v6) = r
  drv.u7(i, v1, v2, v3, v4, v5, v6, a[(6 * CH() + i : U32)])

def drv.u5(+i: U32, +v1: U32, +v2: U32, +v3: U32, +v4: U32, r: Array<U32> & U32) -> Array<U32> & U10:
  (a, +v5) = r
  drv.u6(i, v1, v2, v3, v4, v5, a[(5 * CH() + i : U32)])

def drv.u4(+i: U32, +v1: U32, +v2: U32, +v3: U32, r: Array<U32> & U32) -> Array<U32> & U10:
  (a, +v4) = r
  drv.u5(i, v1, v2, v3, v4, a[(4 * CH() + i : U32)])

def drv.u3(+i: U32, +v1: U32, +v2: U32, r: Array<U32> & U32) -> Array<U32> & U10:
  (a, +v3) = r
  drv.u4(i, v1, v2, v3, a[(3 * CH() + i : U32)])

def drv.u2(+i: U32, +v1: U32, r: Array<U32> & U32) -> Array<U32> & U10:
  (a, +v2) = r
  drv.u3(i, v1, v2, a[(2 * CH() + i : U32)])

def drv.u1(+i: U32, r: Array<U32> & U32) -> Array<U32> & U10:
  (a, +v1) = r
  drv.u2(i, v1, a[(CH() + i : U32)])

def drv.u(+i: U32, a: Array<U32>) -> Array<U32> & U10:
  drv.u1(i, a[i])

# powerwindow_init_PSG_x(i): a passenger model's inputs at step i, channels
# ch .. ch + 3 (its Up_DRV and Down_DRV are the driver model's outputs)
def psg.u4(+v1: U32, +v2: U32, +v3: U32, r: Array<U32> & U32) -> Array<U32> & U4:
  (a, +v4) = r
  (a, U4{v1, v2, v3, v4})

def psg.u3(+at: U32, +v1: U32, +v2: U32, r: Array<U32> & U32) -> Array<U32> & U4:
  (a, +v3) = r
  psg.u4(v1, v2, v3, a[(at + 3 * CH() : U32)])

def psg.u2(+at: U32, +v1: U32, r: Array<U32> & U32) -> Array<U32> & U4:
  (a, +v2) = r
  psg.u3(at, v1, v2, a[(at + 2 * CH() : U32)])

def psg.u1(+at: U32, r: Array<U32> & U32) -> Array<U32> & U4:
  (a, +v1) = r
  psg.u2(at, v1, a[(at + CH() : U32)])

def psg.u(+ch: U32, +i: U32, a: Array<U32>) -> Array<U32> & U4:
  +at = (ch * CH() + i : U32)
  psg.u1(at, a[at])

# powerwindow_main's loop
# ----------------------

# the input arrays, the four models and the hash
type Run is Type:
  Run{ins: Array<U32>, drv: Drv, f: Psg, l: Psg, r: Psg, h: U32}

# h = h * 31 + the step's 26 outputs packed: the driver model's Out1 .. Out11
# from bit 0, then front's, back-left's and back-right's five
def step.fin(+h: U32, +w: U32, ins: Array<U32>, drv: Drv, fw: Psg & U32, lw: Psg & U32, rw: Psg & U32) -> Run:
  (f, +wf) = fw
  (l, +wl) = lw
  (r, +wr) = rw
  Run{ins, drv, f, l, r, (h * 31 + (w + wf * 2048 + wl * 65536 + wr * 2097152) : U32)}

def step.r(+h: U32, +w: U32, +o8: U32, +o9: U32, drv: Drv, fw: Psg & U32, lw: Psg & U32, r: Psg, ru: Array<U32> & U4) -> Run:
  (ins, u) = ru
  step.fin(h, w, ins, drv, fw, lw, Psg.w(psg.main(o8, o9, u, r)))

def step.l(+i: U32, +h: U32, +w: U32, +o8: U32, +o9: U32, +o10: U32, +o11: U32, drv: Drv, fw: Psg & U32, l: Psg, r: Psg, lu: Array<U32> & U4) -> Run:
  (ins, u) = lu
  step.r(h, w, o8, o9, drv, fw, Psg.w(psg.main(o10, o11, u, l)), r, psg.u(18, i, ins))

def step.f(+i: U32, +h: U32, +w: U32, +o8: U32, +o9: U32, +o10: U32, +o11: U32, +o6: U32, +o7: U32, drv: Drv, f: Psg, l: Psg, r: Psg, fu: Array<U32> & U4) -> Run:
  (ins, u) = fu
  step.l(i, h, w, o8, o9, o10, o11, drv, Psg.w(psg.main(o6, o7, u, f)), l, r, psg.u(14, i, ins))

def step.y(+i: U32, +h: U32, ins: Array<U32>, f: Psg, l: Psg, r: Psg, dy: Drv & Y) -> Run:
  (drv, y) = dy
  Y{+o1, +o2, +o3, +o4, +o5, +o6, +o7, +o8, +o9, +o10, +o11} = y
  +w = (o1 + o2 * 2 + o3 * 4 + o4 * 8 + o5 * 16 + o6 * 32 + o7 * 64 + o8 * 128 + o9 * 256 + o10 * 512 + o11 * 1024 : U32)
  step.f(i, h, w, o8, o9, o10, o11, o6, o7, drv, f, l, r, psg.u(10, i, ins))

def step.d(+i: U32, +h: U32, drv: Drv, f: Psg, l: Psg, r: Psg, du: Array<U32> & U10) -> Run:
  (ins, u) = du
  step.y(i, h, ins, f, l, r, Drv.y(drv.main(u, drv)))

# one 5 ms step: Task 1 the driver's window, Tasks 2 .. 4 the passengers'
def step(+i: U32, x: Run) -> Run:
  Run{ins, drv, f, l, r, +h} = x
  step.d(i, h, drv, f, l, r, drv.u(i, ins))

@unsafe def loop(n: Nat, +i: U32, x: Run) -> Run:
  match n:
    case 0n:
      x
    case 1n+p:
      loop(p, (i + 1 : U32), step(i, x))

# runs
# ----

type World is Type:
  World{ins: Array<U32>, tab: Array<U32>, h: U32}

def run.fin(tab: Array<U32>, x: Run) -> World:
  Run{ins, _, _, _, _, +h} = x
  World{ins, tab, h}

def run.go(+h: U32, it: IT) -> World:
  IT{ins, tab} = it
  run.fin(tab, loop(977n, 0, Run{ins, Drv.init(), Psg.init(), Psg.init(), Psg.init(), h}))

# powerwindow_init then powerwindow_main on the inputs rotated by k: the input
# copies, then the 977 steps
def run(+k: U32, w: World) -> World:
  World{ins, tab, +h} = w
  run.go(h, input.psg(18, k, input.psg(14, k, input.psg(10, k, input.drv(k, IT{ins, tab})))))

@unsafe def runs(n: Nat, +k: U32, w: World) -> World:
  match n:
    case 0n:
      w
    case 1n+p:
      runs(p, next(k), run(k, w))

# the input tables
# ----------------

# powerwindow_powerwindow_control_U_endofdetectionrange_DRV_Array (channel 0, one digit a value)
def T.eod_drv() -> String:
  "01000000000101011111111110001010000000001000000000100000000011111111001011111111011110000000000100000000000000000000000000000000000000000011000100001111111000000111001111001000111111110000000000000000000000000000000000001000000000000100001010111111110110111011111011111110101111101111111111111111111111111111001110010000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000011100110001000000100000000001001011100111011111010101000001000000000000000101000000000100010110001110100000000000111111111111111111111100110010011111110111011110101111111111110111111111111110011101111111111111100001110011100111011001001000010100010000000001001011011110110101011011110111101111010010111100001001100100001000010100000001001000010011100011001000000000011000000100100100011110111000001000110000001000001000001101011011010100000010000010000000"

# powerwindow_debounce_Driver_DRV_U_Up_Input_DRV_Array (channel 1, one digit a value)
def T.up_drv() -> String:
  "00000000000000100000001010011000000010000000000000001000001100111110101001101110000101000100100001010000001000000100100000000000000000000010001110101010111111111111111111111111111111111001111110111111111111111111111111110001000001000001101111111111111111111111111111111111111111111111111111111111111111111111111111111111001001010100111111111111111111111111111111111111111111111111111111111111111111111111111111110111111111011111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111110000110001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111110011111101111111111111111111111111111111111111111111111111110111111111111101111111011111111111111111111111111100100001001100110111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111101000010001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111001000010011"

# powerwindow_powerwindow_control_U_currentsense_DRV_Array (channel 2, two hex digits a value)
def T.cur_drv() -> String:
  "5c5c5c5c5c5c5c5c5c5c5c5e5c5c5c5c5c5c5c5c5c144914495c5e1d485848165d5959485d461e11485c794518085d545e0e4844545c54085c551d55485c5c1d5d1d5c5c485c5c5c5c5c7c7c5c5c5d694845151e58785d74105e0054745e41405e56494a481555745c005c745850085c547504081d4c0155485c547c54405d1d5d51bc7c7c7c5d001d1c1845085c5c5c747478745d5e5d5e7c7a7c6474747474747c745d5d5d0a655e66626101616161755e5d5e5d5e02025d085d5c5850515064507070756060505d5c7c595470707576107c5e5e5e7c5d085e0e48681c440048bc5d785d580a1c1414587858b05d78585d781d785d5c5d5d7578785d785972c5bd5d79707c5d5dc5c55ebdc505859dc570417919ba5d787a5e95c895959d96919c95949296949682969696969296969595869582819495949680c584948c84081454584c40141444441c1c1c1d1c1c081c141c1c1c1c1c0d0d160d460c4c18181848181c0d0d1818180e0e0d0e0e4e0d0e0e0e0d0d1e0508041414040404441c0408040c04040444445c04440404041c0404040404040404040404084c080c080c080c080c080c080c080c080c080c080c080c080c080c080c0c0c0c0c0c0c0e0c480e0d0c0e0e0d0e480d0d485d0d585e485e5d5e5e5e485e5d5e5d585848585c0c58045454545454545454544404441818180c18581c580c480c0c580c0c0c0c0c0c0c480c0c08141485859d9d5d899d5d94009490989c8c89809e908190808281849c9c48785d5d5d5689b2715d5c5505bcbc06bc1115c516c2c4bc0a64c08a9a895c89c8c8c806858088c800c0bc998c48c8c85cc87cc47c7474747c7c797c7cc87c5cb905757c78525870bcc1c648140478616179705d797150505d58595d585c58685959595c5879797a585e54547c745e687c5e6c5e58585474505e58585c195878686c015e6060625268145c620e5e06656d1678695d78517802015e1212785e420268445e495265795d71165d785e5d050d7a595a05655d6a5e4915485979495c5d5475001555340406c600b9c01dc2bd24245db93400040dbc091c5956b971baba0eb9bcbabc58bdbc747c44bcbcbcc65434bcc5b914be0506be1c80bdbdbd5dbd0e5ebd44bebebe9d548dc5bdc55dbd25bebe16bebebebe56bebebebd5ebebebebe56c6bebdc85e5e06be055602bebe21001c44105090903134744c5431c4c55d114989b95db9bcbcb90db9bababa0ebcbababc06babcbcbc54bcbcbcbc54bcbcbcbc45bcbdbcbc54bcbdbdbd18bdbdbdbd5634bd5d9554bd5d8dbd54bdbdbebe56bec68ebe56be8ebebe4c768e5e5e56c686c6c65506062e2655bebebabe4045454d56581c5d54740000"

# powerwindow_debounce_Driver_DRV_U_Down_Input_DRV_Array (channel 3, one digit a value)
def T.down_drv() -> String:
  "00000000100000000000001010111000010100001001010110000110010010000100000010101010101111111100010100001011110010101010010000000110101010000000001010101010111111111111111111111111111111111011111110111111111111111111111111110011111001100100011011111111111111111111111111111111111111111111111111111111111111111111111111111111000001101100111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111101110000111001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111110111111101111111111111111111111111111111111111111111111111111111111111111111111101111111111111111111111111111100100001001100010111111111111111111111111111111110111111111111111111111111111111111111111111111111111111111111111111111100100010001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111011111001010010011"

# powerwindow_debounce_Driver_Front_U_Up_Input_Front_Array (channel 4, one digit a value)
def T.up_drv_front() -> String:
  "00000001010001000001000001000000000000000000000000000000000000000000010100000000000001000000000000001000000000000000000010000100000000000000000000000000000000000000000000000000000000000000000000000000100000000000000000000000000000011101001010100001000000000000101000000010000010000111111010011100111011111011111011101101100000111011111111010100010101001010010000000000011111111001000010000000111110000100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001011100001001010001000010001010100100000000100000000000000010101000000110000000000001000000100000001001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000001111001000101111000011101101011011110011111101010110011111111111111111100011111110001100101100011000101101000011100000111100011100110101000011001110111000010110110001000010000100111000011000100001010111010111011000010000000000000000"

# powerwindow_debounce_Driver_Front_U_Down_Input_Front_Array (channel 5, one digit a value)
def T.down_drv_front() -> String:
  "00010001000101010101000000000000000000000000000000000000000010000000000100000000000000000010000000000000000000100001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000011111111111011110111111111111111111111101111101111000000111100111110110010101011100010010000000010111111111101011111110110111101111111111111111110110111111111111111011111011111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111110111111110111111110111101111101111011111111111111111111111111010111111101111111111110111111011111110110111000000000100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000000111101111011100111110010010100100101100000010101001100001010000000000011100000001111011010011100111010010111101000001010011110011001011111110110001000111101001001110111101111011000111100111011110101000101000110111101111000000000011"

# powerwindow_debounce_Driver_BackR_U_Up_Input_BackR_Array (channel 6, one digit a value)
def T.up_drv_backr() -> String:
  "00000001010001000001000001000000000000000000000000000000000000000000010100000000000001000000000000001000000000000000000010000100000000000000000000000000000000000000000000000000000000000000000000000000100000000000000000000000000000011101001010100001000000000000101000000010000010000111111010011100111011111011111011101101100000111011111111010100010101001010010000000000011111111001000010000000111110000100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001011100001001010001000010001010100100000000100000000000000010101000000110000000000001000000100000001001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000001111001000101111000011101101011011110011111101010110011111111111111111100011111110001100101100011000101101000011100000111100011100110101000011001110111000010110110001000010000100111000011000100001010111010111011000010000000000000000"

# powerwindow_debounce_Driver_BackR_U_Down_Input_BackR_Array (channel 7, one digit a value)
def T.down_drv_backr() -> String:
  "00010001000101010101000000000000000000000000000000000000000010000000000100000000000000000010000000000000000000100001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000011111111111011110111111111111111111111101111101111000000111100111110110010101011100010010000000010111111111101011111110110111101111111111111111110110111111111111111011111011111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111110111111110111111110111101111101111011111111111111111111111111010111111101111111111110111111011111110110111000000000100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000000111101111011100111110010010100100101100000010101001100001010000000000011100000001111011010011100111010010111101000001010011110011001011111110110001000111101001001110111101111011000111100111011110101000101000110111101111000000000011"

# powerwindow_debounce_Driver_BackL_U_Up_Input_BackL_Array (channel 8, one digit a value)
def T.up_drv_backl() -> String:
  "00000001010001000001000001000000000000000000000000000000000000000000010100000000000001000000000000001000000000000000000010000100000000000000000000000000000000000000000000000000000000000000000000000000100000000000000000000000000000011101001010100001000000000000101000000010000010000111111010011100111011111011111011101101100000111011111111010100010101001010010000000000011111111001000010000000111110000100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001011100001001010001000010001010100100000000100000000000000010101000000110000000000001000000100000001001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000001111001000101111000011101101011011110011111101010110011111111111111111100011111110001100101100011000101101000011100000111100011100110101000011001110111000010110110001000010000100111000011000100001010111010111011000010000000000000000"

# powerwindow_debounce_Driver_BackL_U_Down_Input_BackL_Array (channel 9, one digit a value)
def T.down_drv_backl() -> String:
  "00010001000101010101000000000000000000000000000000000000000010000000000100000000000000000010000000000000000000100001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000011111111111011110111111111111111111111101111101111000000111100111110110010101011100010010000000010111111111101011111110110111101111111111111111110110111111111111111011111011111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111110111111110111111110111101111101111011111111111111111111111111010111111101111111111110111111011111110110111000000000100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000000111101111011100111110010010100100101100000010101001100001010000000000011100000001111011010011100111010010111101000001010011110011001011111110110001000111101001001110111101111011000111100111011110101000101000110111101111000000000011"

# powerwindow_debounce_passenger_Front_U_Up_Front_Array (channel 10, one digit a value)
def T.up_front() -> String:
  "00000000000000100000001010011000000010000000000000001000001100111110101001101110000101000100100001010000001000000100100000000000000000000010001110101010111111111111111111111111111111111001111110111111111111111111111111110001000001000001101111111111111111111111111111111111111111111111111111111111111111111111111111111111001001010100111111111111111111111111111111111111111111111111111111111111111111111111111111110111111111011111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111110000110001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111110011111101111111111111111111111111111111111111111111111111110111111111111101111111011111111111111111111111111100100001001100110111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111101000010001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111001000010011"

# powerwindow_debounce_passenger_Front_U_Down_Front_Array (channel 11, one digit a value)
def T.down_front() -> String:
  "00000000100000000000001010111000010100001001010110000110010010000100000010101010101111111100010100001011110010101010010000000110101010000000001010101010111111111111111111111111111111111011111110111111111111111111111111110011111001100100011011111111111111111111111111111111111111111111111111111111111111111111111111111111000001101100111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111101110000111001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111110111111101111111111111111111111111111111111111111111111111111111111111111111111101111111111111111111111111111100100001001100010111111111111111111111111111111110111111111111111111111111111111111111111111111111111111111111111111111100100010001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111011111001010010011"

# powerwindow_powerwindow_control_U_endofdetectionrange_Front_Array (channel 12, one digit a value)
def T.eod_front() -> String:
  "01000000000101011111111110001010000000001000000000100000000011111111001011111111011110000000000100000000000000000000000000000000000000000011000100001111111000000111001111001000111111110000000000000000000000000000000000001000000000000100001010111111110110111011111011111110101111101111111111111111111111111111001110010000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000011100110001000000100000000001001011100111011111010101000001000000000000000101000000000100010110001110100000000000111111111111111111111100110010011111110111011110101111111111110111111111111110011101111111111111100001110011100111011001001000010100010000000001001011011110110101011011110111101111010010111100001001100100001000010100000001001000010011100011001000000000011000000100100100011110111000001000110000001000001000001101011011010100000010000010000000"

# powerwindow_powerwindow_control_U_currentsense_Front_Array (channel 13, two hex digits a value)
def T.cur_front() -> String:
  "5c5c5c5c5c5c5c5c5c5c5c5e5c5c5c5c5c5c5c5c5c144914495c5e1d485848165d5959485d461e11485c794518085d545e0e4844545c54085c551d55485c5c1d5d1d5c5c485c5c5c5c5c7c7c5c5c5d694845151e58785d74105e0054745e41405e56494a481555745c005c745850085c547504081d4c0155485c547c54405d1d5d51bc7c7c7c5d001d1c1845085c5c5c747478745d5e5d5e7c7a7c6474747474747c745d5d5d0a655e66626101616161755e5d5e5d5e02025d085d5c5850515064507070756060505d5c7c595470707576107c5e5e5e7c5d085e0e48681c440048bc5d785d580a1c1414587858b05d78585d781d785d5c5d5d7578785d785972c5bd5d79707c5d5dc5c55ebdc505859dc570417919ba5d787a5e95c895959d96919c95949296949682969696969296969595869582819495949680c584948c84081454584c40141444441c1c1c1d1c1c081c141c1c1c1c1c0d0d160d460c4c18181848181c0d0d1818180e0e0d0e0e4e0d0e0e0e0d0d1e0508041414040404441c0408040c04040444445c04440404041c0404040404040404040404084c080c080c080c080c080c080c080c080c080c080c080c080c080c080c0c0c0c0c0c0c0e0c480e0d0c0e0e0d0e480d0d485d0d585e485e5d5e5e5e485e5d5e5d585848585c0c58045454545454545454544404441818180c18581c580c480c0c580c0c0c0c0c0c0c480c0c08141485859d9d5d899d5d94009490989c8c89809e908190808281849c9c48785d5d5d5689b2715d5c5505bcbc06bc1115c516c2c4bc0a64c08a9a895c89c8c8c806858088c800c0bc998c48c8c85cc87cc47c7474747c7c797c7cc87c5cb905757c78525870bcc1c648140478616179705d797150505d58595d585c58685959595c5879797a585e54547c745e687c5e6c5e58585474505e58585c195878686c015e6060625268145c620e5e06656d1678695d78517802015e1212785e420268445e495265795d71165d785e5d050d7a595a05655d6a5e4915485979495c5d5475001555340406c600b9c01dc2bd24245db93400040dbc091c5956b971baba0eb9bcbabc58bdbc747c44bcbcbcc65434bcc5b914be0506be1c80bdbdbd5dbd0e5ebd44bebebe9d548dc5bdc55dbd25bebe16bebebebe56bebebebd5ebebebebe56c6bebdc85e5e06be055602bebe21001c44105090903134744c5431c4c55d114989b95db9bcbcb90db9bababa0ebcbababc06babcbcbc54bcbcbcbc54bcbcbcbc45bcbdbcbc54bcbdbdbd18bdbdbdbd5634bd5d9554bd5d8dbd54bdbdbebe56bec68ebe56be8ebebe4c768e5e5e56c686c6c65506062e2655bebebabe4045454d56581c5d54740000"

# powerwindow_debounce_passenger_BackL_U_Up_BackL_Array (channel 14, one digit a value)
def T.up_backl() -> String:
  "00000000000000100000001010011000000010000000000000001000001100111110101001101110000101000100100001010000001000000100100000000000000000000010001110101010111111111111111111111111111111111001111110111111111111111111111111110001000001000001101111111111111111111111111111111111111111111111111111111111111111111111111111111111001001010100111111111111111111111111111111111111111111111111111111111111111111111111111111110111111111011111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111110000110001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111110011111101111111111111111111111111111111111111111111111111110111111111111101111111011111111111111111111111111100100001001100110111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111101000010001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111001000010011"

# powerwindow_debounce_passenger_BackL_U_Down_BackL_Array (channel 15, one digit a value)
def T.down_backl() -> String:
  "00000000100000000000001010111000010100001001010110000110010010000100000010101010101111111100010100001011110010101010010000000110101010000000001010101010111111111111111111111111111111111011111110111111111111111111111111110011111001100100011011111111111111111111111111111111111111111111111111111111111111111111111111111111000001101100111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111101110000111001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111110111111101111111111111111111111111111111111111111111111111111111111111111111111101111111111111111111111111111100100001001100010111111111111111111111111111111110111111111111111111111111111111111111111111111111111111111111111111111100100010001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111011111001010010011"

# powerwindow_powerwindow_control_U_endofdetectionrange_BackL_Array (channel 16, one digit a value)
def T.eod_backl() -> String:
  "01000000000101011111111110001010000000001000000000100000000011111111001011111111011110000000000100000000000000000000000000000000000000000011000100001111111000000111001111001000111111110000000000000000000000000000000000001000000000000100001010111111110110111011111011111110101111101111111111111111111111111111001110010000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000011100110001000000100000000001001011100111011111010101000001000000000000000101000000000100010110001110100000000000111111111111111111111100110010011111110111011110101111111111110111111111111110011101111111111111100001110011100111011001001000010100010000000001001011011110110101011011110111101111010010111100001001100100001000010100000001001000010011100011001000000000011000000100100100011110111000001000110000001000001000001101011011010100000010000010000000"

# powerwindow_powerwindow_control_U_currentsense_BackL_Array (channel 17, two hex digits a value)
def T.cur_backl() -> String:
  "5c5c5c5c5c5c5c5c5c5c5c5e5c5c5c5c5c5c5c5c5c144914495c5e1d485848165d5959485d461e11485c794518085d545e0e4844545c54085c551d55485c5c1d5d1d5c5c485c5c5c5c5c7c7c5c5c5d694845151e58785d74105e0054745e41405e56494a481555745c005c745850085c547504081d4c0155485c547c54405d1d5d51bc7c7c7c5d001d1c1845085c5c5c747478745d5e5d5e7c7a7c6474747474747c745d5d5d0a655e66626101616161755e5d5e5d5e02025d085d5c5850515064507070756060505d5c7c595470707576107c5e5e5e7c5d085e0e48681c440048bc5d785d580a1c1414587858b05d78585d781d785d5c5d5d7578785d785972c5bd5d79707c5d5dc5c55ebdc505859dc570417919ba5d787a5e95c895959d96919c95949296949682969696969296969595869582819495949680c584948c84081454584c40141444441c1c1c1d1c1c081c141c1c1c1c1c0d0d160d460c4c18181848181c0d0d1818180e0e0d0e0e4e0d0e0e0e0d0d1e0508041414040404441c0408040c04040444445c04440404041c0404040404040404040404084c080c080c080c080c080c080c080c080c080c080c080c080c080c080c0c0c0c0c0c0c0e0c480e0d0c0e0e0d0e480d0d485d0d585e485e5d5e5e5e485e5d5e5d585848585c0c58045454545454545454544404441818180c18581c580c480c0c580c0c0c0c0c0c0c480c0c08141485859d9d5d899d5d94009490989c8c89809e908190808281849c9c48785d5d5d5689b2715d5c5505bcbc06bc1115c516c2c4bc0a64c08a9a895c89c8c8c806858088c800c0bc998c48c8c85cc87cc47c7474747c7c797c7cc87c5cb905757c78525870bcc1c648140478616179705d797150505d58595d585c58685959595c5879797a585e54547c745e687c5e6c5e58585474505e58585c195878686c015e6060625268145c620e5e06656d1678695d78517802015e1212785e420268445e495265795d71165d785e5d050d7a595a05655d6a5e4915485979495c5d5475001555340406c600b9c01dc2bd24245db93400040dbc091c5956b971baba0eb9bcbabc58bdbc747c44bcbcbcc65434bcc5b914be0506be1c80bdbdbd5dbd0e5ebd44bebebe9d548dc5bdc55dbd25bebe16bebebebe56bebebebd5ebebebebe56c6bebdc85e5e06be055602bebe21001c44105090903134744c5431c4c55d114989b95db9bcbcb90db9bababa0ebcbababc06babcbcbc54bcbcbcbc54bcbcbcbc45bcbdbcbc54bcbdbdbd18bdbdbdbd5634bd5d9554bd5d8dbd54bdbdbebe56bec68ebe56be8ebebe4c768e5e5e56c686c6c65506062e2655bebebabe4045454d56581c5d54740000"

# powerwindow_debounce_passenger_BackR_U_Up_BackR_Array (channel 18, one digit a value)
def T.up_backr() -> String:
  "00000000000000100000001010011000000010000000000000001000001100111110101001101110000101000100100001010000001000000100100000000000000000000010001110101010111111111111111111111111111111111001111110111111111111111111111111110001000001000001101111111111111111111111111111111111111111111111111111111111111111111111111111111111001001010100111111111111111111111111111111111111111111111111111111111111111111111111111111110111111111011111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111110000110001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111110011111101111111111111111111111111111111111111111111111111110111111111111101111111011111111111111111111111111100100001001100110111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111101000010001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111001000010011"

# powerwindow_debounce_passenger_BackR_U_Down_BackR_Array (channel 19, one digit a value)
def T.down_backr() -> String:
  "00000000100000000000001010111000010100001001010110000110010010000100000010101010101111111100010100001011110010101010010000000110101010000000001010101010111111111111111111111111111111111011111110111111111111111111111111110011111001100100011011111111111111111111111111111111111111111111111111111111111111111111111111111111000001101100111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111101110000111001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111110111111101111111111111111111111111111111111111111111111111111111111111111111111101111111111111111111111111111100100001001100010111111111111111111111111111111110111111111111111111111111111111111111111111111111111111111111111111111100100010001111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111011111001010010011"

# powerwindow_powerwindow_control_U_endofdetectionrange_BackR_Array (channel 20, one digit a value)
def T.eod_backr() -> String:
  "01000000000101011111111110001010000000001000000000100000000011111111001011111111011110000000000100000000000000000000000000000000000000000011000100001111111000000111001111001000111111110000000000000000000000000000000000001000000000000100001010111111110110111011111011111110101111101111111111111111111111111111001110010000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000011100110001000000100000000001001011100111011111010101000001000000000000000101000000000100010110001110100000000000111111111111111111111100110010011111110111011110101111111111110111111111111110011101111111111111100001110011100111011001001000010100010000000001001011011110110101011011110111101111010010111100001001100100001000010100000001001000010011100011001000000000011000000100100100011110111000001000110000001000001000001101011011010100000010000010000000"

# powerwindow_powerwindow_control_U_currentsense_BackR_Array (channel 21, two hex digits a value)
def T.cur_backr() -> String:
  "5c5c5c5c5c5c5c5c5c5c5c5e5c5c5c5c5c5c5c5c5c144914495c5e1d485848165d5959485d461e11485c794518085d545e0e4844545c54085c551d55485c5c1d5d1d5c5c485c5c5c5c5c7c7c5c5c5d694845151e58785d74105e0054745e41405e56494a481555745c005c745850085c547504081d4c0155485c547c54405d1d5d51bc7c7c7c5d001d1c1845085c5c5c747478745d5e5d5e7c7a7c6474747474747c745d5d5d0a655e66626101616161755e5d5e5d5e02025d085d5c5850515064507070756060505d5c7c595470707576107c5e5e5e7c5d085e0e48681c440048bc5d785d580a1c1414587858b05d78585d781d785d5c5d5d7578785d785972c5bd5d79707c5d5dc5c55ebdc505859dc570417919ba5d787a5e95c895959d96919c95949296949682969696969296969595869582819495949680c584948c84081454584c40141444441c1c1c1d1c1c081c141c1c1c1c1c0d0d160d460c4c18181848181c0d0d1818180e0e0d0e0e4e0d0e0e0e0d0d1e0508041414040404441c0408040c04040444445c04440404041c0404040404040404040404084c080c080c080c080c080c080c080c080c080c080c080c080c080c080c0c0c0c0c0c0c0e0c480e0d0c0e0e0d0e480d0d485d0d585e485e5d5e5e5e485e5d5e5d585848585c0c58045454545454545454544404441818180c18581c580c480c0c580c0c0c0c0c0c0c480c0c08141485859d9d5d899d5d94009490989c8c89809e908190808281849c9c48785d5d5d5689b2715d5c5505bcbc06bc1115c516c2c4bc0a64c08a9a895c89c8c8c806858088c800c0bc998c48c8c85cc87cc47c7474747c7c797c7cc87c5cb905757c78525870bcc1c648140478616179705d797150505d58595d585c58685959595c5879797a585e54547c745e687c5e6c5e58585474505e58585c195878686c015e6060625268145c620e5e06656d1678695d78517802015e1212785e420268445e495265795d71165d785e5d050d7a595a05655d6a5e4915485979495c5d5475001555340406c600b9c01dc2bd24245db93400040dbc091c5956b971baba0eb9bcbabc58bdbc747c44bcbcbcc65434bcc5b914be0506be1c80bdbdbd5dbd0e5ebd44bebebe9d548dc5bdc55dbd25bebe16bebebebe56bebebebd5ebebebebe56c6bebdc85e5e06be055602bebe21001c44105090903134744c5431c4c55d114989b95db9bcbcb90db9bababa0ebcbababc06babcbcbc54bcbcbcbc54bcbcbcbc45bcbdbcbc54bcbdbdbd18bdbdbdbd5634bd5d9554bd5d8dbd54bdbdbebe56bec68ebe56be8ebebe4c768e5e5e56c686c6c65506062e2655bebebabe4045454d56581c5d54740000"

# a table's '0'/'1' digits into slots i ..
def load.bits(s: String, +i: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SNil{}:
      a
    case SCon{c, t}:
      load.bits(t, (i + 1 : U32), a[i] <- (Char.to_u32(c) - 48 : U32))

def nibble(+c: U32) -> U32:
  Bool.pick(U32, U32.is_lt(c, 58), (c - 48 : U32), (c - 87 : U32))

# a table's hex digit pairs into slots i ..
def load.hex(s: String, +i: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SNil{}:
      a
    case SCon{c, t}:
      match t:
        case SNil{}:
          a
        case SCon{d, u}:
          load.hex(u, (i + 1 : U32), a[i] <- (nibble(Char.to_u32(c)) * 16 + nibble(Char.to_u32(d)) : U32))

def ch(+c: U32) -> U32:
  (c * CH() : U32)

def tables(a: Array<U32>) -> Array<U32>:
  a = load.bits(T.eod_drv(), ch(0), a)
  a = load.bits(T.up_drv(), ch(1), a)
  a = load.hex(T.cur_drv(), ch(2), a)
  a = load.bits(T.down_drv(), ch(3), a)
  a = load.bits(T.up_drv_front(), ch(4), a)
  a = load.bits(T.down_drv_front(), ch(5), a)
  a = load.bits(T.up_drv_backr(), ch(6), a)
  a = load.bits(T.down_drv_backr(), ch(7), a)
  a = load.bits(T.up_drv_backl(), ch(8), a)
  a = load.bits(T.down_drv_backl(), ch(9), a)
  a = load.bits(T.up_front(), ch(10), a)
  a = load.bits(T.down_front(), ch(11), a)
  a = load.bits(T.eod_front(), ch(12), a)
  a = load.hex(T.cur_front(), ch(13), a)
  a = load.bits(T.up_backl(), ch(14), a)
  a = load.bits(T.down_backl(), ch(15), a)
  a = load.bits(T.eod_backl(), ch(16), a)
  a = load.hex(T.cur_backl(), ch(17), a)
  a = load.bits(T.up_backr(), ch(18), a)
  a = load.bits(T.down_backr(), ch(19), a)
  a = load.bits(T.eod_backr(), ch(20), a)
  load.hex(T.cur_backr(), ch(21), a)

def report(+n: Nat, w: World) -> String:
  World{_, _, +h} = w
  "runs " ++ Nat.show(n) ++ "\nhash " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(9000n, List.length(&1, String, args))
    IO.print(report(n, runs(n, 0, World{Array.new(U32, 15n, 0), tables(Array.new(U32, 15n, 0)), 0})))
