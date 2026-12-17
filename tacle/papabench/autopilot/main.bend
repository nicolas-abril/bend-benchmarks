# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's PapaBench autopilot (tacle/tacle-bench @
# c6a0d73e47, bench/parallel/PapaBench: sw/airborne/autopilot/{mainloop,main,
# estimator,pid,nav,infrared,gps_ubx,link_fbw,spi,modem,adc,if_calib}.c, the
# flight plan of sw/var/include/flight_plan.h, sw/lib/c/math.c), the
# Paparazzi UAV autopilot by Pascal Brisset and Antoine Drouin; it follows
# tacle/reference/papabench/autopilot/autopilot_driver.c, deviations in
# tacle/README.md.
# Licence: GPL-2.0-or-later, as PapaBench is (LICENSES/GPL-2.0; Copyright (C)
# 2003 Pascal Brisset, Antoine Drouin; sw/lib/c/math.c Copyright (C) 2007
# IRIT - UPS).
#
# papabench/autopilot: the autopilot's main loop driven by a simulation, RUNS
# ticks of Timer2 (61 Hz). Every tick: one sweep of the 8 ADC channels (the
# two infrared sensors move), one UBX message from the GPS (POSUTM, STATUS,
# VELNED at 4 Hz: the aircraft waits at home, then circles and climbs), one
# pass of the main loop (periodic_task: navigation through the 6 blocks of the
# flight plan, course, altitude and climb control, telemetry, stabilisation,
# the SPI frame to the fly-by-wire; the GPS task; the radio control task:
# modes, events, ground and in-flight calibration), the SPI exchange with the
# fly-by-wire (a pilot's script of radio channels), and 80 bits of the modem
# clock. Module state is records; tx_buf, ubx_msg_buf, the ADC averaging
# buffers and adc_samples are Arrays; the inter-MCU messages are records read
# and written byte by byte. Floats are F32 (avr-gcc's double is 32 bits).
# Prints the tick count, a hash of every bit the modem sends and a hash of
# every byte sent to the fly-by-wire, h = h * 31 + x. RUNS is 350000 times the
# number of command-line words.

import Base

# C integers in a U32
# -------------------

def I32.flip(+a: U32) -> U32:
  U32.xor(a, 2147483648)

def I32.is_neg(+a: U32) -> Bool:
  U32.is_ne(U32.and(a, 2147483648), 0)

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

# (float) a
def I32.to_f32(+a: U32) -> F32:
  Bool.pick(F32, I32.is_neg(a), F32.neg(U32.to_f32((0 - a : U32))), U32.to_f32(a))

# (int) x: truncates toward zero
def I32.of_f32(+x: F32) -> U32:
  Bool.pick(U32, F32.is_lt(x, 0.0), (0 - F32.to_u32(F32.neg(x)) : U32), F32.to_u32(x))

def F32.of_bits(u: U32) -> F32:
  U32{w} = u
  F32{w}

# uint8_t, uint16_t and int16_t (sign-extended) values
def u8(+x: U32) -> U32:
  U32.and(x, 255)

def u16(+x: U32) -> U32:
  U32.and(x, 65535)

def i16(+x: U32) -> U32:
  (U32.xor(U32.and(x, 65535), 32768) - 32768 : U32)

def inc8(+x: U32) -> U32:
  u8((x + 1 : U32))

def b2u(+b: Bool) -> U32:
  Bool.pick(U32, b, 1, 0)

def hash(+h: U32, +x: U32) -> U32:
  ((h * 31 : U32) + x : U32)

# A record behind a pointer. Bend stores a non-recursive record's fields
# inline, in every variable and argument that holds it; with every module's
# record inline in S (161 words), clang crashes compiling the C ("live
# register clobbered by inserted prologue instructions"). BoxRec, never
# built, makes Box recursive, which Bend stores behind a pointer. S keeps the
# records of the interrupt-driven modules (UBX parser, SPI link, modem) and
# of the clock, the modes and the estimator inline, the others in Boxes.
type Box<-T: Data> is Data:
  Box{v: T}
  BoxRec{b: Box<T>}

def Box.get(-T: Data, b: Box<T>) -> T:
  match b:
    case Box{v}:
      v
    case BoxRec{c}:
      Box.get(T, c)

# sw/include/math.h and sw/lib/c/math.c
# -------------------------------------

def PI() -> F32:
  3.141592653589793238462643

def HALFPI() -> F32:
  1.57079632679489661923

# 2 * M_PI
def TWOPI() -> F32:
  (2.0 * PI() : F32)

# fabs, Max and Min (the macros)
def fabs(+x: F32) -> F32:
  Bool.pick(F32, F32.is_lt(x, 0.0), F32.neg(x), x)

def fmax(+x: F32, +y: F32) -> F32:
  Bool.pick(F32, F32.is_ge(x, y), x, y)

def fmin(+x: F32, +y: F32) -> F32:
  Bool.pick(F32, F32.is_le(x, y), x, y)

def pp_atan2(+x: F32, +y: F32) -> F32:
  +c1 = (PI() / 4.0 : F32)
  +c2 = (3.0 * c1 : F32)
  +ay = (fabs(y) + 0.0000000001 : F32)
  +r1 = ((x - ay : F32) / (x + ay : F32) : F32)
  +r2 = ((x + ay : F32) / (ay - x : F32) : F32)
  +angle = Bool.pick(F32, F32.is_gt(x, 0.0), (c1 - (c1 * r1 : F32) : F32), (c2 - (c1 * r2 : F32) : F32))
  Bool.pick(F32, F32.is_lt(y, 0.0), F32.neg(angle), angle)

# pp_sin's two while loops
@unsafe def sin.up(+x: F32) -> F32:
  sin.up.if(F32.is_lt(x, F32.neg(1.57079632679489661923)), x)

@unsafe def sin.up.if(c: Bool, +x: F32) -> F32:
  match c:
    case True{}:
      sin.up((x + 6.28318530717958647692 : F32))
    case False{}:
      x

@unsafe def sin.dn(+x: F32) -> F32:
  sin.dn.if(F32.is_gt(x, 4.71238898038468985769), x)

@unsafe def sin.dn.if(c: Bool, +x: F32) -> F32:
  match c:
    case True{}:
      sin.dn((x - 6.28318530717958647692 : F32))
    case False{}:
      x

def pp_sin(+x: F32) -> F32:
  +xi = sin.dn(sin.up(x))
  +neg = F32.is_gt(xi, 1.57079632679489661923)
  +xj = Bool.pick(F32, neg, (xi - 3.141592653589793238462643 : F32), xi)
  +q = (xj / 1.57079632679 : F32)
  +q2 = (q * q : F32)
  +y = (((((((((0.00015148419 * q2 : F32) - 0.00467376557 : F32) * q2 : F32) + 0.07968967928 : F32) * q2 : F32) - 0.64596371106 : F32) * q2 : F32) + 1.57079631847 : F32) * q : F32)
  Bool.pick(F32, neg, F32.neg(y), y)

# cos(x): pp_sin(x + HALFPI)
def pp_cos(+x: F32) -> F32:
  pp_sin((x + HALFPI() : F32))

def sqrt.newton(c: Nat, +n: F32, +x: F32) -> F32:
  match c:
    case 0n:
      x
    case 1n+p:
      sqrt.newton(p, n, ((x + (n / x : F32) : F32) / 2.0 : F32))

# pp_sqrt (its "#if 0" body): x = ldexp(frexpf(n)'s mantissa, e / 2), then 5
# Newton steps; for normal n > 0, the only ones navigation gives it
def pp_sqrt(+n: F32) -> F32:
  +w = F32.bits(n)
  +e = (U32.and(U32.shrn(w, 23n), 255) - 126 : U32)
  sqrt.newton(5n, n, F32.of_bits(U32.or(U32.and(w, 2155872255), U32.shln((126 + I32.div(e, 2) : U32), 23n))))

# while (x > M_PI) x -= 2 * M_PI; while (x < -M_PI) x += 2 * M_PI;
@unsafe def norm.dn(+x: F32) -> F32:
  norm.dn.if(F32.is_gt(x, PI()), x)

@unsafe def norm.dn.if(c: Bool, +x: F32) -> F32:
  match c:
    case True{}:
      norm.dn((x - TWOPI() : F32))
    case False{}:
      x

@unsafe def norm.up(+x: F32) -> F32:
  norm.up.if(F32.is_lt(x, F32.neg(PI())), x)

@unsafe def norm.up.if(c: Bool, +x: F32) -> F32:
  match c:
    case True{}:
      norm.up((x + TWOPI() : F32))
    case False{}:
      x

def norm_pi(+x: F32) -> F32:
  norm.up(norm.dn(x))

# NormCourse: while (x < 0) x += 360; while (x >= 360) x -= 360;
@unsafe def deg.up(+x: F32) -> F32:
  deg.up.if(F32.is_lt(x, 0.0), x)

@unsafe def deg.up.if(c: Bool, +x: F32) -> F32:
  match c:
    case True{}:
      deg.up((x + 360.0 : F32))
    case False{}:
      x

@unsafe def deg.dn(+x: F32) -> F32:
  deg.dn.if(F32.is_ge(x, 360.0), x)

@unsafe def deg.dn.if(c: Bool, +x: F32) -> F32:
  match c:
    case True{}:
      deg.dn((x - 360.0 : F32))
    case False{}:
      x

def norm_deg(+x: F32) -> F32:
  deg.dn(deg.up(x))

# link_autopilot.h and autopilot.h
# --------------------------------

# TRIM_PPRZ and TRIM_UPPRZ, stored in an int16_t
def trim_pprz(+p: F32) -> U32:
  i16(I32.of_f32(Bool.pick(F32, F32.is_lt(p, F32.neg(9600.0)), F32.neg(9600.0), Bool.pick(F32, F32.is_gt(p, 9600.0), 9600.0, p))))

def trim_upprz(+p: F32) -> U32:
  i16(I32.of_f32(Bool.pick(F32, F32.is_lt(p, 0.0), 0.0, Bool.pick(F32, F32.is_gt(p, 9600.0), 9600.0, p))))

# FLOAT_OF_PPRZ(pprz, center, travel)
def fop(+p: U32, +c: F32, +t: F32) -> F32:
  (((I32.to_f32(p) / 9600.0 : F32) * t : F32) + c : F32)

# PPRZ_MODE_OF_PULSE, IR_ESTIM_MODE_OF_PULSE, IF_CALIB_MODE_OF_PULSE
def mode_of_pulse(+p: U32) -> U32:
  Bool.pick(U32, I32.is_gt(p, 3200), 2, Bool.pick(U32, I32.is_gt(p, (0 - 4800 : U32)), 1, 0))

def irm_of_pulse(+p: U32) -> U32:
  Bool.pick(U32, I32.is_lt(p, 3200), 0, 1)

def calib_of_pulse(+p: U32) -> U32:
  Bool.pick(U32, I32.is_lt(p, (0 - 4800 : U32)), 2, Bool.pick(U32, I32.is_lt(p, 3200), 0, 1))

# STICK_PUSHED
def stick_pushed(+p: U32) -> Bool:
  Bool.or(I32.is_lt(p, (0 - 4800 : U32)), I32.is_gt(p, 3200))

# the flight plan's waypoints (x, y; every altitude is 200)
def wp_x(+i: U32) -> F32:
  match i:
    case 2:
      115.0
    case 3:
      156.7
    case 4:
      115.0
    case 6:
      F32.neg(51.7)
    case _:
      0.0

def wp_y(+i: U32) -> F32:
  match i:
    case 2:
      F32.neg(75.0)
    case 3:
      F32.neg(41.7)
    case 5:
      F32.neg(75.0)
    case 6:
      F32.neg(36.7)
    case _:
      0.0

def WP_ALT() -> F32:
  200.0

# RadOfDeg(QFU)
def QFU_RAD() -> F32:
  ((270.0 / 180.0 : F32) * PI() : F32)

# 256.f * 1024.f / CLOCK / 1000000.f
def PERIOD() -> F32:
  (((256.0 * 1024.0 : F32) / 16.0 : F32) / 1000000.0 : F32)

# the modes (main.c's pprz_mode, vertical_mode, lateral_mode, ir_estim_mode, auto_pitch; if_calib.c's inflight_calib_mode)
type Modes is Data:
  Modes{pprz: U32, vert: U32, lat: U32, irm: U32, cal: U32, auto_pitch: Bool}

# radio_control_task's state (main.c: rc_event_1, rc_event_2 and their counters, vsupply, mcu1_status, mcu1_ppm_cpt, launch, low_battery, periodic_task's battery counter t, ground_calibrate's calib_status)
type Radio is Data:
  Radio{ev1: Bool, ev2: Bool, ev1_cpt: U32, ev2_cpt: U32, vsupply: U32, mcu1_status: U32, mcu1_ppm_cpt: U32, launch: Bool, low_bat: Bool, bat_t: U32, calib_status: U32}

# the reporting task (main.c: boot, count, odd, slider_1_val, slider_2_val)
type Rep is Data:
  Rep{boot: Bool, count: U32, odd: U32, slider_1: F32, slider_2: F32}

# periodic_task's counters (main.c: _20Hz, _10Hz, _4Hz, _1Hz, cputime, fatal_error_nb)
type Clk is Data:
  Clk{hz20: U32, hz10: U32, hz4: U32, hz1: U32, cputime: U32, fatal: U32}

# the in-flight calibration (if_calib.c: slider1_init, slider2_init, ir_pitch_neutral_init, ir_roll_neutral_init, course_pgain_init, max_roll_init)
type Cal is Data:
  Cal{s1_init: U32, s2_init: U32, pn_init: U32, rn_init: U32, cpg_init: F32, mr_init: F32}

# the estimator (estimator.c: estimator_x, _y, _z, _phi, _theta, _z_dot, _hspeed_mod, _hspeed_dir, _flight_time, _t; estimator_psi stays 0)
type Est is Data:
  Est{x: F32, y: F32, z: F32, phi: F32, theta: F32, zdot: F32, hmod: F32, hdir: F32, ft: U32, t: F32}

# the infrared gain estimation (estimator.c: estimator_rad_of_ir, estimator_ir, estimator_rad; estimator_update_ir_estim's last_hspeed_dir, last_t, initialized, sum_xy, sum_xx)
type Lls is Data:
  Lls{rad_of_ir: F32, ir: F32, rad: F32, last_hdir: F32, last_t: F32, inited: Bool, sum_xy: F32, sum_xx: F32}

# the navigation (nav.c: nav_block, nav_stage, last_x, last_y, last_wp, stage_time, block_time, stage_time_ds, qdr, carrot; Goto3D's carrot_x, carrot_y)
type Nav is Data:
  Nav{block: U32, stage: U32, last_x: F32, last_y: F32, last_wp: U32, stage_time: U32, block_time: U32, stage_ds: F32, qdr: F32, carrot: F32, carrot_x: F32, carrot_y: F32}

# the navigation's outputs (nav.c: desired_altitude, desired_x, desired_y, nav_desired_gaz, nav_pitch, nav_desired_roll, dist2_to_wp, dist2_to_home, too_far_from_home)
type Navo is Data:
  Navo{alt: F32, dx: F32, dy: F32, gaz: U32, pitch: F32, roll: F32, d2wp: F32, d2home: F32, too_far: Bool}

# the controllers (pid.c: desired_roll, desired_pitch, desired_gaz, desired_aileron, desired_elevator, pitch_of_roll, pitch_of_vz, course_pgain, desired_course, max_roll, desired_climb, pre_climb, climb_sum_err, climb_pitch_sum_err)
type Pid is Data:
  Pid{roll: F32, pitch: F32, gaz: U32, aileron: U32, elevator: U32, pitch_of_roll: F32, pitch_of_vz: F32, course_pgain: F32, course: F32, max_roll: F32, climb: F32, pre_climb: F32, climb_sum: F32, climb_pitch_sum: F32}

# the GPS (gps_ubx.c: gps_ftow, gps_falt, gps_fspeed, gps_fclimb, gps_fcourse, gps_utm_east, gps_utm_north, gps_east, gps_north, gps_mode, gps_msg_received, gps_pos_available, gps_nb_ovrn)
type Gps is Data:
  Gps{ftow: F32, falt: F32, fspeed: F32, fclimb: F32, fcourse: F32, utm_e: U32, utm_n: U32, east: F32, north: F32, mode: U32, received: Bool, avail: Bool, ovrn: U32}

# the UBX parser (gps_ubx.c: ubx_status, ubx_len, ubx_msg_idx, ck_a, ck_b, ubx_id, ubx_class)
type Ubx is Data:
  Ubx{status: U32, len: U32, idx: U32, ck_a: U32, ck_b: U32, mid: U32, cls: U32}

# the infrared sensors (infrared.c: ir_roll, ir_pitch, ir_contrast, ir_roll_neutral, ir_pitch_neutral, ir_rad_of_ir)
type Ir is Data:
  Ir{roll: U32, pitch: U32, contrast: U32, roll_n: U32, pitch_n: U32, rad_of_ir: F32}

# the SPI link to the fly-by-wire (link_fbw.c: idx_buf, xor_in, xor_out, link_fbw_receive_complete, link_fbw_receive_valid, link_fbw_nb_err, link_fbw_fbw_nb_err; spi.c: spi_cur_slave, spi_nb_ovrn; the SPDR register's send side)
type Link is Data:
  Link{idx: U32, xin: U32, xout: U32, complete: Bool, valid: Bool, nb_err: U32, fbw_nb_err: U32, slave: U32, spi_ovrn: U32, spdr: U32}

# the modem (modem.c: tx_head, tx_tail, tx_byte, tx_byte_idx, modem_nb_ovrn; the clock interrupt's enable bit in EIMSK)
type Modem is Data:
  Modem{head: U32, tail: U32, cur: U32, idx: U32, ovrn: U32, on: Bool}

# the simulation: the GPS trajectory (gx, gy in cm, ghdg in 1e-5 degrees), the frames the fly-by-wire sent, the two hashes
type Sim is Data:
  Sim{gx: U32, gy: U32, ghdg: U32, frames: U32, h_dl: U32, h_spi: U32}

# struct inter_mcu_msg (link_autopilot.h): 9 int16 radio channels, ppm_cpt, status, nb_err, vsupply
type Msg is Data:
  Msg{c0: U32, c1: U32, c2: U32, c3: U32, c4: U32, c5: U32, c6: U32, c7: U32, c8: U32, ppm_cpt: U32, status: U32, nb_err: U32, vsupply: U32}

# the autopilot's scalar state, by module (the large records in Boxes); fb and tb are from_fbw and to_fbw
type S is Data:
  S{mo: Modes, ra: Box<Radio>, rp: Box<Rep>, ck: Clk, ca: Box<Cal>, e: Est, ll: Box<Lls>, n: Box<Nav>, no: Box<Navo>, p: Box<Pid>, g: Box<Gps>, u: Ubx, i: Box<Ir>, l: Link, d: Modem, x: Sim, fb: Box<Msg>, tb: Box<Msg>}

# Fields: T.f(r) reads field f of r, T.set_f(r, v) gives r with f = v;
# S.m.f(s) and S.m.set_f(s, v) do the same for field f of module m

def Modes.pprz(r: Modes) -> U32:
  match r:
    case Modes{v, _, _, _, _, _}:
      v

def Modes.vert(r: Modes) -> U32:
  match r:
    case Modes{_, v, _, _, _, _}:
      v

def Modes.lat(r: Modes) -> U32:
  match r:
    case Modes{_, _, v, _, _, _}:
      v

def Modes.irm(r: Modes) -> U32:
  match r:
    case Modes{_, _, _, v, _, _}:
      v

def Modes.cal(r: Modes) -> U32:
  match r:
    case Modes{_, _, _, _, v, _}:
      v

def Modes.auto_pitch(r: Modes) -> Bool:
  match r:
    case Modes{_, _, _, _, _, v}:
      v

def Modes.set_pprz(r: Modes, v: U32) -> Modes:
  match r:
    case Modes{_, f1, f2, f3, f4, f5}:
      Modes{v, f1, f2, f3, f4, f5}

def Modes.set_vert(r: Modes, v: U32) -> Modes:
  match r:
    case Modes{f0, _, f2, f3, f4, f5}:
      Modes{f0, v, f2, f3, f4, f5}

def Modes.set_lat(r: Modes, v: U32) -> Modes:
  match r:
    case Modes{f0, f1, _, f3, f4, f5}:
      Modes{f0, f1, v, f3, f4, f5}

def Modes.set_irm(r: Modes, v: U32) -> Modes:
  match r:
    case Modes{f0, f1, f2, _, f4, f5}:
      Modes{f0, f1, f2, v, f4, f5}

def Modes.set_cal(r: Modes, v: U32) -> Modes:
  match r:
    case Modes{f0, f1, f2, f3, _, f5}:
      Modes{f0, f1, f2, f3, v, f5}

def Modes.set_auto_pitch(r: Modes, v: Bool) -> Modes:
  match r:
    case Modes{f0, f1, f2, f3, f4, _}:
      Modes{f0, f1, f2, f3, f4, v}

def Radio.ev1(r: Radio) -> Bool:
  match r:
    case Radio{v, _, _, _, _, _, _, _, _, _, _}:
      v

def Radio.ev2(r: Radio) -> Bool:
  match r:
    case Radio{_, v, _, _, _, _, _, _, _, _, _}:
      v

def Radio.ev1_cpt(r: Radio) -> U32:
  match r:
    case Radio{_, _, v, _, _, _, _, _, _, _, _}:
      v

def Radio.ev2_cpt(r: Radio) -> U32:
  match r:
    case Radio{_, _, _, v, _, _, _, _, _, _, _}:
      v

def Radio.vsupply(r: Radio) -> U32:
  match r:
    case Radio{_, _, _, _, v, _, _, _, _, _, _}:
      v

def Radio.mcu1_status(r: Radio) -> U32:
  match r:
    case Radio{_, _, _, _, _, v, _, _, _, _, _}:
      v

def Radio.mcu1_ppm_cpt(r: Radio) -> U32:
  match r:
    case Radio{_, _, _, _, _, _, v, _, _, _, _}:
      v

def Radio.launch(r: Radio) -> Bool:
  match r:
    case Radio{_, _, _, _, _, _, _, v, _, _, _}:
      v

def Radio.low_bat(r: Radio) -> Bool:
  match r:
    case Radio{_, _, _, _, _, _, _, _, v, _, _}:
      v

def Radio.bat_t(r: Radio) -> U32:
  match r:
    case Radio{_, _, _, _, _, _, _, _, _, v, _}:
      v

def Radio.calib_status(r: Radio) -> U32:
  match r:
    case Radio{_, _, _, _, _, _, _, _, _, _, v}:
      v

def Radio.set_ev1(r: Radio, v: Bool) -> Radio:
  match r:
    case Radio{_, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10}:
      Radio{v, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10}

def Radio.set_ev2(r: Radio, v: Bool) -> Radio:
  match r:
    case Radio{f0, _, f2, f3, f4, f5, f6, f7, f8, f9, f10}:
      Radio{f0, v, f2, f3, f4, f5, f6, f7, f8, f9, f10}

def Radio.set_ev1_cpt(r: Radio, v: U32) -> Radio:
  match r:
    case Radio{f0, f1, _, f3, f4, f5, f6, f7, f8, f9, f10}:
      Radio{f0, f1, v, f3, f4, f5, f6, f7, f8, f9, f10}

def Radio.set_ev2_cpt(r: Radio, v: U32) -> Radio:
  match r:
    case Radio{f0, f1, f2, _, f4, f5, f6, f7, f8, f9, f10}:
      Radio{f0, f1, f2, v, f4, f5, f6, f7, f8, f9, f10}

def Radio.set_vsupply(r: Radio, v: U32) -> Radio:
  match r:
    case Radio{f0, f1, f2, f3, _, f5, f6, f7, f8, f9, f10}:
      Radio{f0, f1, f2, f3, v, f5, f6, f7, f8, f9, f10}

def Radio.set_mcu1_status(r: Radio, v: U32) -> Radio:
  match r:
    case Radio{f0, f1, f2, f3, f4, _, f6, f7, f8, f9, f10}:
      Radio{f0, f1, f2, f3, f4, v, f6, f7, f8, f9, f10}

def Radio.set_mcu1_ppm_cpt(r: Radio, v: U32) -> Radio:
  match r:
    case Radio{f0, f1, f2, f3, f4, f5, _, f7, f8, f9, f10}:
      Radio{f0, f1, f2, f3, f4, f5, v, f7, f8, f9, f10}

def Radio.set_launch(r: Radio, v: Bool) -> Radio:
  match r:
    case Radio{f0, f1, f2, f3, f4, f5, f6, _, f8, f9, f10}:
      Radio{f0, f1, f2, f3, f4, f5, f6, v, f8, f9, f10}

def Radio.set_low_bat(r: Radio, v: Bool) -> Radio:
  match r:
    case Radio{f0, f1, f2, f3, f4, f5, f6, f7, _, f9, f10}:
      Radio{f0, f1, f2, f3, f4, f5, f6, f7, v, f9, f10}

def Radio.set_bat_t(r: Radio, v: U32) -> Radio:
  match r:
    case Radio{f0, f1, f2, f3, f4, f5, f6, f7, f8, _, f10}:
      Radio{f0, f1, f2, f3, f4, f5, f6, f7, f8, v, f10}

def Radio.set_calib_status(r: Radio, v: U32) -> Radio:
  match r:
    case Radio{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, _}:
      Radio{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, v}

def Rep.boot(r: Rep) -> Bool:
  match r:
    case Rep{v, _, _, _, _}:
      v

def Rep.count(r: Rep) -> U32:
  match r:
    case Rep{_, v, _, _, _}:
      v

def Rep.odd(r: Rep) -> U32:
  match r:
    case Rep{_, _, v, _, _}:
      v

def Rep.slider_1(r: Rep) -> F32:
  match r:
    case Rep{_, _, _, v, _}:
      v

def Rep.slider_2(r: Rep) -> F32:
  match r:
    case Rep{_, _, _, _, v}:
      v

def Rep.set_boot(r: Rep, v: Bool) -> Rep:
  match r:
    case Rep{_, f1, f2, f3, f4}:
      Rep{v, f1, f2, f3, f4}

def Rep.set_count(r: Rep, v: U32) -> Rep:
  match r:
    case Rep{f0, _, f2, f3, f4}:
      Rep{f0, v, f2, f3, f4}

def Rep.set_odd(r: Rep, v: U32) -> Rep:
  match r:
    case Rep{f0, f1, _, f3, f4}:
      Rep{f0, f1, v, f3, f4}

def Rep.set_slider_1(r: Rep, v: F32) -> Rep:
  match r:
    case Rep{f0, f1, f2, _, f4}:
      Rep{f0, f1, f2, v, f4}

def Rep.set_slider_2(r: Rep, v: F32) -> Rep:
  match r:
    case Rep{f0, f1, f2, f3, _}:
      Rep{f0, f1, f2, f3, v}

def Clk.hz20(r: Clk) -> U32:
  match r:
    case Clk{v, _, _, _, _, _}:
      v

def Clk.hz10(r: Clk) -> U32:
  match r:
    case Clk{_, v, _, _, _, _}:
      v

def Clk.hz4(r: Clk) -> U32:
  match r:
    case Clk{_, _, v, _, _, _}:
      v

def Clk.hz1(r: Clk) -> U32:
  match r:
    case Clk{_, _, _, v, _, _}:
      v

def Clk.cputime(r: Clk) -> U32:
  match r:
    case Clk{_, _, _, _, v, _}:
      v

def Clk.fatal(r: Clk) -> U32:
  match r:
    case Clk{_, _, _, _, _, v}:
      v

def Clk.set_cputime(r: Clk, v: U32) -> Clk:
  match r:
    case Clk{f0, f1, f2, f3, _, f5}:
      Clk{f0, f1, f2, f3, v, f5}

def Clk.set_fatal(r: Clk, v: U32) -> Clk:
  match r:
    case Clk{f0, f1, f2, f3, f4, _}:
      Clk{f0, f1, f2, f3, f4, v}

def Cal.s1_init(r: Cal) -> U32:
  match r:
    case Cal{v, _, _, _, _, _}:
      v

def Cal.s2_init(r: Cal) -> U32:
  match r:
    case Cal{_, v, _, _, _, _}:
      v

def Cal.pn_init(r: Cal) -> U32:
  match r:
    case Cal{_, _, v, _, _, _}:
      v

def Cal.rn_init(r: Cal) -> U32:
  match r:
    case Cal{_, _, _, v, _, _}:
      v

def Cal.cpg_init(r: Cal) -> F32:
  match r:
    case Cal{_, _, _, _, v, _}:
      v

def Cal.mr_init(r: Cal) -> F32:
  match r:
    case Cal{_, _, _, _, _, v}:
      v

def Cal.set_s1_init(r: Cal, v: U32) -> Cal:
  match r:
    case Cal{_, f1, f2, f3, f4, f5}:
      Cal{v, f1, f2, f3, f4, f5}

def Cal.set_s2_init(r: Cal, v: U32) -> Cal:
  match r:
    case Cal{f0, _, f2, f3, f4, f5}:
      Cal{f0, v, f2, f3, f4, f5}

def Cal.set_pn_init(r: Cal, v: U32) -> Cal:
  match r:
    case Cal{f0, f1, _, f3, f4, f5}:
      Cal{f0, f1, v, f3, f4, f5}

def Cal.set_rn_init(r: Cal, v: U32) -> Cal:
  match r:
    case Cal{f0, f1, f2, _, f4, f5}:
      Cal{f0, f1, f2, v, f4, f5}

def Cal.set_cpg_init(r: Cal, v: F32) -> Cal:
  match r:
    case Cal{f0, f1, f2, f3, _, f5}:
      Cal{f0, f1, f2, f3, v, f5}

def Cal.set_mr_init(r: Cal, v: F32) -> Cal:
  match r:
    case Cal{f0, f1, f2, f3, f4, _}:
      Cal{f0, f1, f2, f3, f4, v}

def Est.x(r: Est) -> F32:
  match r:
    case Est{v, _, _, _, _, _, _, _, _, _}:
      v

def Est.y(r: Est) -> F32:
  match r:
    case Est{_, v, _, _, _, _, _, _, _, _}:
      v

def Est.z(r: Est) -> F32:
  match r:
    case Est{_, _, v, _, _, _, _, _, _, _}:
      v

def Est.phi(r: Est) -> F32:
  match r:
    case Est{_, _, _, v, _, _, _, _, _, _}:
      v

def Est.theta(r: Est) -> F32:
  match r:
    case Est{_, _, _, _, v, _, _, _, _, _}:
      v

def Est.zdot(r: Est) -> F32:
  match r:
    case Est{_, _, _, _, _, v, _, _, _, _}:
      v

def Est.hmod(r: Est) -> F32:
  match r:
    case Est{_, _, _, _, _, _, v, _, _, _}:
      v

def Est.hdir(r: Est) -> F32:
  match r:
    case Est{_, _, _, _, _, _, _, v, _, _}:
      v

def Est.ft(r: Est) -> U32:
  match r:
    case Est{_, _, _, _, _, _, _, _, v, _}:
      v

def Est.t(r: Est) -> F32:
  match r:
    case Est{_, _, _, _, _, _, _, _, _, v}:
      v

def Est.set_phi(r: Est, v: F32) -> Est:
  match r:
    case Est{f0, f1, f2, _, f4, f5, f6, f7, f8, f9}:
      Est{f0, f1, f2, v, f4, f5, f6, f7, f8, f9}

def Est.set_theta(r: Est, v: F32) -> Est:
  match r:
    case Est{f0, f1, f2, f3, _, f5, f6, f7, f8, f9}:
      Est{f0, f1, f2, f3, v, f5, f6, f7, f8, f9}

def Est.set_ft(r: Est, v: U32) -> Est:
  match r:
    case Est{f0, f1, f2, f3, f4, f5, f6, f7, _, f9}:
      Est{f0, f1, f2, f3, f4, f5, f6, f7, v, f9}

def Est.set_t(r: Est, v: F32) -> Est:
  match r:
    case Est{f0, f1, f2, f3, f4, f5, f6, f7, f8, _}:
      Est{f0, f1, f2, f3, f4, f5, f6, f7, f8, v}

def Lls.rad_of_ir(r: Lls) -> F32:
  match r:
    case Lls{v, _, _, _, _, _, _, _}:
      v

def Lls.ir(r: Lls) -> F32:
  match r:
    case Lls{_, v, _, _, _, _, _, _}:
      v

def Lls.rad(r: Lls) -> F32:
  match r:
    case Lls{_, _, v, _, _, _, _, _}:
      v

def Lls.last_hdir(r: Lls) -> F32:
  match r:
    case Lls{_, _, _, v, _, _, _, _}:
      v

def Lls.last_t(r: Lls) -> F32:
  match r:
    case Lls{_, _, _, _, v, _, _, _}:
      v

def Lls.inited(r: Lls) -> Bool:
  match r:
    case Lls{_, _, _, _, _, v, _, _}:
      v

def Lls.sum_xy(r: Lls) -> F32:
  match r:
    case Lls{_, _, _, _, _, _, v, _}:
      v

def Lls.sum_xx(r: Lls) -> F32:
  match r:
    case Lls{_, _, _, _, _, _, _, v}:
      v

def Lls.set_rad_of_ir(r: Lls, v: F32) -> Lls:
  match r:
    case Lls{_, f1, f2, f3, f4, f5, f6, f7}:
      Lls{v, f1, f2, f3, f4, f5, f6, f7}

def Lls.set_ir(r: Lls, v: F32) -> Lls:
  match r:
    case Lls{f0, _, f2, f3, f4, f5, f6, f7}:
      Lls{f0, v, f2, f3, f4, f5, f6, f7}

def Lls.set_rad(r: Lls, v: F32) -> Lls:
  match r:
    case Lls{f0, f1, _, f3, f4, f5, f6, f7}:
      Lls{f0, f1, v, f3, f4, f5, f6, f7}

def Lls.set_last_hdir(r: Lls, v: F32) -> Lls:
  match r:
    case Lls{f0, f1, f2, _, f4, f5, f6, f7}:
      Lls{f0, f1, f2, v, f4, f5, f6, f7}

def Lls.set_last_t(r: Lls, v: F32) -> Lls:
  match r:
    case Lls{f0, f1, f2, f3, _, f5, f6, f7}:
      Lls{f0, f1, f2, f3, v, f5, f6, f7}

def Lls.set_inited(r: Lls, v: Bool) -> Lls:
  match r:
    case Lls{f0, f1, f2, f3, f4, _, f6, f7}:
      Lls{f0, f1, f2, f3, f4, v, f6, f7}

def Lls.set_sum_xy(r: Lls, v: F32) -> Lls:
  match r:
    case Lls{f0, f1, f2, f3, f4, f5, _, f7}:
      Lls{f0, f1, f2, f3, f4, f5, v, f7}

def Lls.set_sum_xx(r: Lls, v: F32) -> Lls:
  match r:
    case Lls{f0, f1, f2, f3, f4, f5, f6, _}:
      Lls{f0, f1, f2, f3, f4, f5, f6, v}

def Nav.block(r: Nav) -> U32:
  match r:
    case Nav{v, _, _, _, _, _, _, _, _, _, _, _}:
      v

def Nav.stage(r: Nav) -> U32:
  match r:
    case Nav{_, v, _, _, _, _, _, _, _, _, _, _}:
      v

def Nav.last_x(r: Nav) -> F32:
  match r:
    case Nav{_, _, v, _, _, _, _, _, _, _, _, _}:
      v

def Nav.last_y(r: Nav) -> F32:
  match r:
    case Nav{_, _, _, v, _, _, _, _, _, _, _, _}:
      v

def Nav.last_wp(r: Nav) -> U32:
  match r:
    case Nav{_, _, _, _, v, _, _, _, _, _, _, _}:
      v

def Nav.stage_time(r: Nav) -> U32:
  match r:
    case Nav{_, _, _, _, _, v, _, _, _, _, _, _}:
      v

def Nav.block_time(r: Nav) -> U32:
  match r:
    case Nav{_, _, _, _, _, _, v, _, _, _, _, _}:
      v

def Nav.stage_ds(r: Nav) -> F32:
  match r:
    case Nav{_, _, _, _, _, _, _, v, _, _, _, _}:
      v

def Nav.qdr(r: Nav) -> F32:
  match r:
    case Nav{_, _, _, _, _, _, _, _, v, _, _, _}:
      v

def Nav.carrot(r: Nav) -> F32:
  match r:
    case Nav{_, _, _, _, _, _, _, _, _, v, _, _}:
      v

def Nav.carrot_x(r: Nav) -> F32:
  match r:
    case Nav{_, _, _, _, _, _, _, _, _, _, v, _}:
      v

def Nav.carrot_y(r: Nav) -> F32:
  match r:
    case Nav{_, _, _, _, _, _, _, _, _, _, _, v}:
      v

def Nav.set_block(r: Nav, v: U32) -> Nav:
  match r:
    case Nav{_, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11}:
      Nav{v, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11}

def Nav.set_stage(r: Nav, v: U32) -> Nav:
  match r:
    case Nav{f0, _, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11}:
      Nav{f0, v, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11}

def Nav.set_last_wp(r: Nav, v: U32) -> Nav:
  match r:
    case Nav{f0, f1, f2, f3, _, f5, f6, f7, f8, f9, f10, f11}:
      Nav{f0, f1, f2, f3, v, f5, f6, f7, f8, f9, f10, f11}

def Nav.set_stage_time(r: Nav, v: U32) -> Nav:
  match r:
    case Nav{f0, f1, f2, f3, f4, _, f6, f7, f8, f9, f10, f11}:
      Nav{f0, f1, f2, f3, f4, v, f6, f7, f8, f9, f10, f11}

def Nav.set_block_time(r: Nav, v: U32) -> Nav:
  match r:
    case Nav{f0, f1, f2, f3, f4, f5, _, f7, f8, f9, f10, f11}:
      Nav{f0, f1, f2, f3, f4, f5, v, f7, f8, f9, f10, f11}

def Nav.set_stage_ds(r: Nav, v: F32) -> Nav:
  match r:
    case Nav{f0, f1, f2, f3, f4, f5, f6, _, f8, f9, f10, f11}:
      Nav{f0, f1, f2, f3, f4, f5, f6, v, f8, f9, f10, f11}

def Nav.set_qdr(r: Nav, v: F32) -> Nav:
  match r:
    case Nav{f0, f1, f2, f3, f4, f5, f6, f7, _, f9, f10, f11}:
      Nav{f0, f1, f2, f3, f4, f5, f6, f7, v, f9, f10, f11}

def Nav.set_carrot(r: Nav, v: F32) -> Nav:
  match r:
    case Nav{f0, f1, f2, f3, f4, f5, f6, f7, f8, _, f10, f11}:
      Nav{f0, f1, f2, f3, f4, f5, f6, f7, f8, v, f10, f11}

def Nav.set_carrot_x(r: Nav, v: F32) -> Nav:
  match r:
    case Nav{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, _, f11}:
      Nav{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, v, f11}

def Nav.set_carrot_y(r: Nav, v: F32) -> Nav:
  match r:
    case Nav{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, _}:
      Nav{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, v}

def Navo.alt(r: Navo) -> F32:
  match r:
    case Navo{v, _, _, _, _, _, _, _, _}:
      v

def Navo.dx(r: Navo) -> F32:
  match r:
    case Navo{_, v, _, _, _, _, _, _, _}:
      v

def Navo.dy(r: Navo) -> F32:
  match r:
    case Navo{_, _, v, _, _, _, _, _, _}:
      v

def Navo.gaz(r: Navo) -> U32:
  match r:
    case Navo{_, _, _, v, _, _, _, _, _}:
      v

def Navo.pitch(r: Navo) -> F32:
  match r:
    case Navo{_, _, _, _, v, _, _, _, _}:
      v

def Navo.roll(r: Navo) -> F32:
  match r:
    case Navo{_, _, _, _, _, v, _, _, _}:
      v

def Navo.d2wp(r: Navo) -> F32:
  match r:
    case Navo{_, _, _, _, _, _, v, _, _}:
      v

def Navo.d2home(r: Navo) -> F32:
  match r:
    case Navo{_, _, _, _, _, _, _, v, _}:
      v

def Navo.too_far(r: Navo) -> Bool:
  match r:
    case Navo{_, _, _, _, _, _, _, _, v}:
      v

def Navo.set_alt(r: Navo, v: F32) -> Navo:
  match r:
    case Navo{_, f1, f2, f3, f4, f5, f6, f7, f8}:
      Navo{v, f1, f2, f3, f4, f5, f6, f7, f8}

def Navo.set_dx(r: Navo, v: F32) -> Navo:
  match r:
    case Navo{f0, _, f2, f3, f4, f5, f6, f7, f8}:
      Navo{f0, v, f2, f3, f4, f5, f6, f7, f8}

def Navo.set_dy(r: Navo, v: F32) -> Navo:
  match r:
    case Navo{f0, f1, _, f3, f4, f5, f6, f7, f8}:
      Navo{f0, f1, v, f3, f4, f5, f6, f7, f8}

def Navo.set_gaz(r: Navo, v: U32) -> Navo:
  match r:
    case Navo{f0, f1, f2, _, f4, f5, f6, f7, f8}:
      Navo{f0, f1, f2, v, f4, f5, f6, f7, f8}

def Navo.set_pitch(r: Navo, v: F32) -> Navo:
  match r:
    case Navo{f0, f1, f2, f3, _, f5, f6, f7, f8}:
      Navo{f0, f1, f2, f3, v, f5, f6, f7, f8}

def Navo.set_roll(r: Navo, v: F32) -> Navo:
  match r:
    case Navo{f0, f1, f2, f3, f4, _, f6, f7, f8}:
      Navo{f0, f1, f2, f3, f4, v, f6, f7, f8}

def Navo.set_d2wp(r: Navo, v: F32) -> Navo:
  match r:
    case Navo{f0, f1, f2, f3, f4, f5, _, f7, f8}:
      Navo{f0, f1, f2, f3, f4, f5, v, f7, f8}

def Navo.set_d2home(r: Navo, v: F32) -> Navo:
  match r:
    case Navo{f0, f1, f2, f3, f4, f5, f6, _, f8}:
      Navo{f0, f1, f2, f3, f4, f5, f6, v, f8}

def Navo.set_too_far(r: Navo, v: Bool) -> Navo:
  match r:
    case Navo{f0, f1, f2, f3, f4, f5, f6, f7, _}:
      Navo{f0, f1, f2, f3, f4, f5, f6, f7, v}

def Pid.roll(r: Pid) -> F32:
  match r:
    case Pid{v, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      v

def Pid.pitch(r: Pid) -> F32:
  match r:
    case Pid{_, v, _, _, _, _, _, _, _, _, _, _, _, _}:
      v

def Pid.gaz(r: Pid) -> U32:
  match r:
    case Pid{_, _, v, _, _, _, _, _, _, _, _, _, _, _}:
      v

def Pid.aileron(r: Pid) -> U32:
  match r:
    case Pid{_, _, _, v, _, _, _, _, _, _, _, _, _, _}:
      v

def Pid.elevator(r: Pid) -> U32:
  match r:
    case Pid{_, _, _, _, v, _, _, _, _, _, _, _, _, _}:
      v

def Pid.pitch_of_roll(r: Pid) -> F32:
  match r:
    case Pid{_, _, _, _, _, v, _, _, _, _, _, _, _, _}:
      v

def Pid.pitch_of_vz(r: Pid) -> F32:
  match r:
    case Pid{_, _, _, _, _, _, v, _, _, _, _, _, _, _}:
      v

def Pid.course_pgain(r: Pid) -> F32:
  match r:
    case Pid{_, _, _, _, _, _, _, v, _, _, _, _, _, _}:
      v

def Pid.course(r: Pid) -> F32:
  match r:
    case Pid{_, _, _, _, _, _, _, _, v, _, _, _, _, _}:
      v

def Pid.max_roll(r: Pid) -> F32:
  match r:
    case Pid{_, _, _, _, _, _, _, _, _, v, _, _, _, _}:
      v

def Pid.climb(r: Pid) -> F32:
  match r:
    case Pid{_, _, _, _, _, _, _, _, _, _, v, _, _, _}:
      v

def Pid.pre_climb(r: Pid) -> F32:
  match r:
    case Pid{_, _, _, _, _, _, _, _, _, _, _, v, _, _}:
      v

def Pid.climb_sum(r: Pid) -> F32:
  match r:
    case Pid{_, _, _, _, _, _, _, _, _, _, _, _, v, _}:
      v

def Pid.climb_pitch_sum(r: Pid) -> F32:
  match r:
    case Pid{_, _, _, _, _, _, _, _, _, _, _, _, _, v}:
      v

def Pid.set_roll(r: Pid, v: F32) -> Pid:
  match r:
    case Pid{_, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13}:
      Pid{v, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13}

def Pid.set_pitch(r: Pid, v: F32) -> Pid:
  match r:
    case Pid{f0, _, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13}:
      Pid{f0, v, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13}

def Pid.set_gaz(r: Pid, v: U32) -> Pid:
  match r:
    case Pid{f0, f1, _, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13}:
      Pid{f0, f1, v, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13}

def Pid.set_aileron(r: Pid, v: U32) -> Pid:
  match r:
    case Pid{f0, f1, f2, _, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13}:
      Pid{f0, f1, f2, v, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13}

def Pid.set_elevator(r: Pid, v: U32) -> Pid:
  match r:
    case Pid{f0, f1, f2, f3, _, f5, f6, f7, f8, f9, f10, f11, f12, f13}:
      Pid{f0, f1, f2, f3, v, f5, f6, f7, f8, f9, f10, f11, f12, f13}

def Pid.set_pitch_of_roll(r: Pid, v: F32) -> Pid:
  match r:
    case Pid{f0, f1, f2, f3, f4, _, f6, f7, f8, f9, f10, f11, f12, f13}:
      Pid{f0, f1, f2, f3, f4, v, f6, f7, f8, f9, f10, f11, f12, f13}

def Pid.set_pitch_of_vz(r: Pid, v: F32) -> Pid:
  match r:
    case Pid{f0, f1, f2, f3, f4, f5, _, f7, f8, f9, f10, f11, f12, f13}:
      Pid{f0, f1, f2, f3, f4, f5, v, f7, f8, f9, f10, f11, f12, f13}

def Pid.set_course_pgain(r: Pid, v: F32) -> Pid:
  match r:
    case Pid{f0, f1, f2, f3, f4, f5, f6, _, f8, f9, f10, f11, f12, f13}:
      Pid{f0, f1, f2, f3, f4, f5, f6, v, f8, f9, f10, f11, f12, f13}

def Pid.set_course(r: Pid, v: F32) -> Pid:
  match r:
    case Pid{f0, f1, f2, f3, f4, f5, f6, f7, _, f9, f10, f11, f12, f13}:
      Pid{f0, f1, f2, f3, f4, f5, f6, f7, v, f9, f10, f11, f12, f13}

def Pid.set_max_roll(r: Pid, v: F32) -> Pid:
  match r:
    case Pid{f0, f1, f2, f3, f4, f5, f6, f7, f8, _, f10, f11, f12, f13}:
      Pid{f0, f1, f2, f3, f4, f5, f6, f7, f8, v, f10, f11, f12, f13}

def Pid.set_climb(r: Pid, v: F32) -> Pid:
  match r:
    case Pid{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, _, f11, f12, f13}:
      Pid{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, v, f11, f12, f13}

def Pid.set_pre_climb(r: Pid, v: F32) -> Pid:
  match r:
    case Pid{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, _, f12, f13}:
      Pid{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, v, f12, f13}

def Pid.set_climb_sum(r: Pid, v: F32) -> Pid:
  match r:
    case Pid{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, _, f13}:
      Pid{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, v, f13}

def Pid.set_climb_pitch_sum(r: Pid, v: F32) -> Pid:
  match r:
    case Pid{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, _}:
      Pid{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, v}

def Gps.ftow(r: Gps) -> F32:
  match r:
    case Gps{v, _, _, _, _, _, _, _, _, _, _, _, _}:
      v

def Gps.falt(r: Gps) -> F32:
  match r:
    case Gps{_, v, _, _, _, _, _, _, _, _, _, _, _}:
      v

def Gps.fspeed(r: Gps) -> F32:
  match r:
    case Gps{_, _, v, _, _, _, _, _, _, _, _, _, _}:
      v

def Gps.fclimb(r: Gps) -> F32:
  match r:
    case Gps{_, _, _, v, _, _, _, _, _, _, _, _, _}:
      v

def Gps.fcourse(r: Gps) -> F32:
  match r:
    case Gps{_, _, _, _, v, _, _, _, _, _, _, _, _}:
      v

def Gps.utm_e(r: Gps) -> U32:
  match r:
    case Gps{_, _, _, _, _, v, _, _, _, _, _, _, _}:
      v

def Gps.utm_n(r: Gps) -> U32:
  match r:
    case Gps{_, _, _, _, _, _, v, _, _, _, _, _, _}:
      v

def Gps.east(r: Gps) -> F32:
  match r:
    case Gps{_, _, _, _, _, _, _, v, _, _, _, _, _}:
      v

def Gps.north(r: Gps) -> F32:
  match r:
    case Gps{_, _, _, _, _, _, _, _, v, _, _, _, _}:
      v

def Gps.mode(r: Gps) -> U32:
  match r:
    case Gps{_, _, _, _, _, _, _, _, _, v, _, _, _}:
      v

def Gps.received(r: Gps) -> Bool:
  match r:
    case Gps{_, _, _, _, _, _, _, _, _, _, v, _, _}:
      v

def Gps.avail(r: Gps) -> Bool:
  match r:
    case Gps{_, _, _, _, _, _, _, _, _, _, _, v, _}:
      v

def Gps.ovrn(r: Gps) -> U32:
  match r:
    case Gps{_, _, _, _, _, _, _, _, _, _, _, _, v}:
      v

def Gps.set_ftow(r: Gps, v: F32) -> Gps:
  match r:
    case Gps{_, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12}:
      Gps{v, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12}

def Gps.set_falt(r: Gps, v: F32) -> Gps:
  match r:
    case Gps{f0, _, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12}:
      Gps{f0, v, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12}

def Gps.set_fspeed(r: Gps, v: F32) -> Gps:
  match r:
    case Gps{f0, f1, _, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12}:
      Gps{f0, f1, v, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12}

def Gps.set_fclimb(r: Gps, v: F32) -> Gps:
  match r:
    case Gps{f0, f1, f2, _, f4, f5, f6, f7, f8, f9, f10, f11, f12}:
      Gps{f0, f1, f2, v, f4, f5, f6, f7, f8, f9, f10, f11, f12}

def Gps.set_fcourse(r: Gps, v: F32) -> Gps:
  match r:
    case Gps{f0, f1, f2, f3, _, f5, f6, f7, f8, f9, f10, f11, f12}:
      Gps{f0, f1, f2, f3, v, f5, f6, f7, f8, f9, f10, f11, f12}

def Gps.set_utm_e(r: Gps, v: U32) -> Gps:
  match r:
    case Gps{f0, f1, f2, f3, f4, _, f6, f7, f8, f9, f10, f11, f12}:
      Gps{f0, f1, f2, f3, f4, v, f6, f7, f8, f9, f10, f11, f12}

def Gps.set_utm_n(r: Gps, v: U32) -> Gps:
  match r:
    case Gps{f0, f1, f2, f3, f4, f5, _, f7, f8, f9, f10, f11, f12}:
      Gps{f0, f1, f2, f3, f4, f5, v, f7, f8, f9, f10, f11, f12}

def Gps.set_east(r: Gps, v: F32) -> Gps:
  match r:
    case Gps{f0, f1, f2, f3, f4, f5, f6, _, f8, f9, f10, f11, f12}:
      Gps{f0, f1, f2, f3, f4, f5, f6, v, f8, f9, f10, f11, f12}

def Gps.set_north(r: Gps, v: F32) -> Gps:
  match r:
    case Gps{f0, f1, f2, f3, f4, f5, f6, f7, _, f9, f10, f11, f12}:
      Gps{f0, f1, f2, f3, f4, f5, f6, f7, v, f9, f10, f11, f12}

def Gps.set_mode(r: Gps, v: U32) -> Gps:
  match r:
    case Gps{f0, f1, f2, f3, f4, f5, f6, f7, f8, _, f10, f11, f12}:
      Gps{f0, f1, f2, f3, f4, f5, f6, f7, f8, v, f10, f11, f12}

def Gps.set_received(r: Gps, v: Bool) -> Gps:
  match r:
    case Gps{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, _, f11, f12}:
      Gps{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, v, f11, f12}

def Gps.set_avail(r: Gps, v: Bool) -> Gps:
  match r:
    case Gps{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, _, f12}:
      Gps{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, v, f12}

def Gps.set_ovrn(r: Gps, v: U32) -> Gps:
  match r:
    case Gps{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, _}:
      Gps{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, v}

def Ubx.status(r: Ubx) -> U32:
  match r:
    case Ubx{v, _, _, _, _, _, _}:
      v

def Ubx.len(r: Ubx) -> U32:
  match r:
    case Ubx{_, v, _, _, _, _, _}:
      v

def Ubx.idx(r: Ubx) -> U32:
  match r:
    case Ubx{_, _, v, _, _, _, _}:
      v

def Ubx.ck_a(r: Ubx) -> U32:
  match r:
    case Ubx{_, _, _, v, _, _, _}:
      v

def Ubx.ck_b(r: Ubx) -> U32:
  match r:
    case Ubx{_, _, _, _, v, _, _}:
      v

def Ubx.mid(r: Ubx) -> U32:
  match r:
    case Ubx{_, _, _, _, _, v, _}:
      v

def Ubx.cls(r: Ubx) -> U32:
  match r:
    case Ubx{_, _, _, _, _, _, v}:
      v

def Ubx.set_status(r: Ubx, v: U32) -> Ubx:
  match r:
    case Ubx{_, f1, f2, f3, f4, f5, f6}:
      Ubx{v, f1, f2, f3, f4, f5, f6}

def Ubx.set_len(r: Ubx, v: U32) -> Ubx:
  match r:
    case Ubx{f0, _, f2, f3, f4, f5, f6}:
      Ubx{f0, v, f2, f3, f4, f5, f6}

def Ubx.set_idx(r: Ubx, v: U32) -> Ubx:
  match r:
    case Ubx{f0, f1, _, f3, f4, f5, f6}:
      Ubx{f0, f1, v, f3, f4, f5, f6}

def Ubx.set_ck_a(r: Ubx, v: U32) -> Ubx:
  match r:
    case Ubx{f0, f1, f2, _, f4, f5, f6}:
      Ubx{f0, f1, f2, v, f4, f5, f6}

def Ubx.set_ck_b(r: Ubx, v: U32) -> Ubx:
  match r:
    case Ubx{f0, f1, f2, f3, _, f5, f6}:
      Ubx{f0, f1, f2, f3, v, f5, f6}

def Ubx.set_mid(r: Ubx, v: U32) -> Ubx:
  match r:
    case Ubx{f0, f1, f2, f3, f4, _, f6}:
      Ubx{f0, f1, f2, f3, f4, v, f6}

def Ubx.set_cls(r: Ubx, v: U32) -> Ubx:
  match r:
    case Ubx{f0, f1, f2, f3, f4, f5, _}:
      Ubx{f0, f1, f2, f3, f4, f5, v}

def Ir.roll(r: Ir) -> U32:
  match r:
    case Ir{v, _, _, _, _, _}:
      v

def Ir.pitch(r: Ir) -> U32:
  match r:
    case Ir{_, v, _, _, _, _}:
      v

def Ir.contrast(r: Ir) -> U32:
  match r:
    case Ir{_, _, v, _, _, _}:
      v

def Ir.roll_n(r: Ir) -> U32:
  match r:
    case Ir{_, _, _, v, _, _}:
      v

def Ir.pitch_n(r: Ir) -> U32:
  match r:
    case Ir{_, _, _, _, v, _}:
      v

def Ir.rad_of_ir(r: Ir) -> F32:
  match r:
    case Ir{_, _, _, _, _, v}:
      v

def Ir.set_roll(r: Ir, v: U32) -> Ir:
  match r:
    case Ir{_, f1, f2, f3, f4, f5}:
      Ir{v, f1, f2, f3, f4, f5}

def Ir.set_pitch(r: Ir, v: U32) -> Ir:
  match r:
    case Ir{f0, _, f2, f3, f4, f5}:
      Ir{f0, v, f2, f3, f4, f5}

def Ir.set_contrast(r: Ir, v: U32) -> Ir:
  match r:
    case Ir{f0, f1, _, f3, f4, f5}:
      Ir{f0, f1, v, f3, f4, f5}

def Ir.set_roll_n(r: Ir, v: U32) -> Ir:
  match r:
    case Ir{f0, f1, f2, _, f4, f5}:
      Ir{f0, f1, f2, v, f4, f5}

def Ir.set_pitch_n(r: Ir, v: U32) -> Ir:
  match r:
    case Ir{f0, f1, f2, f3, _, f5}:
      Ir{f0, f1, f2, f3, v, f5}

def Ir.set_rad_of_ir(r: Ir, v: F32) -> Ir:
  match r:
    case Ir{f0, f1, f2, f3, f4, _}:
      Ir{f0, f1, f2, f3, f4, v}

def Link.idx(r: Link) -> U32:
  match r:
    case Link{v, _, _, _, _, _, _, _, _, _}:
      v

def Link.xin(r: Link) -> U32:
  match r:
    case Link{_, v, _, _, _, _, _, _, _, _}:
      v

def Link.xout(r: Link) -> U32:
  match r:
    case Link{_, _, v, _, _, _, _, _, _, _}:
      v

def Link.complete(r: Link) -> Bool:
  match r:
    case Link{_, _, _, v, _, _, _, _, _, _}:
      v

def Link.valid(r: Link) -> Bool:
  match r:
    case Link{_, _, _, _, v, _, _, _, _, _}:
      v

def Link.nb_err(r: Link) -> U32:
  match r:
    case Link{_, _, _, _, _, v, _, _, _, _}:
      v

def Link.fbw_nb_err(r: Link) -> U32:
  match r:
    case Link{_, _, _, _, _, _, v, _, _, _}:
      v

def Link.slave(r: Link) -> U32:
  match r:
    case Link{_, _, _, _, _, _, _, v, _, _}:
      v

def Link.spi_ovrn(r: Link) -> U32:
  match r:
    case Link{_, _, _, _, _, _, _, _, v, _}:
      v

def Link.spdr(r: Link) -> U32:
  match r:
    case Link{_, _, _, _, _, _, _, _, _, v}:
      v

def Link.set_idx(r: Link, v: U32) -> Link:
  match r:
    case Link{_, f1, f2, f3, f4, f5, f6, f7, f8, f9}:
      Link{v, f1, f2, f3, f4, f5, f6, f7, f8, f9}

def Link.set_xin(r: Link, v: U32) -> Link:
  match r:
    case Link{f0, _, f2, f3, f4, f5, f6, f7, f8, f9}:
      Link{f0, v, f2, f3, f4, f5, f6, f7, f8, f9}

def Link.set_xout(r: Link, v: U32) -> Link:
  match r:
    case Link{f0, f1, _, f3, f4, f5, f6, f7, f8, f9}:
      Link{f0, f1, v, f3, f4, f5, f6, f7, f8, f9}

def Link.set_complete(r: Link, v: Bool) -> Link:
  match r:
    case Link{f0, f1, f2, _, f4, f5, f6, f7, f8, f9}:
      Link{f0, f1, f2, v, f4, f5, f6, f7, f8, f9}

def Link.set_valid(r: Link, v: Bool) -> Link:
  match r:
    case Link{f0, f1, f2, f3, _, f5, f6, f7, f8, f9}:
      Link{f0, f1, f2, f3, v, f5, f6, f7, f8, f9}

def Link.set_nb_err(r: Link, v: U32) -> Link:
  match r:
    case Link{f0, f1, f2, f3, f4, _, f6, f7, f8, f9}:
      Link{f0, f1, f2, f3, f4, v, f6, f7, f8, f9}

def Link.set_fbw_nb_err(r: Link, v: U32) -> Link:
  match r:
    case Link{f0, f1, f2, f3, f4, f5, _, f7, f8, f9}:
      Link{f0, f1, f2, f3, f4, f5, v, f7, f8, f9}

def Link.set_slave(r: Link, v: U32) -> Link:
  match r:
    case Link{f0, f1, f2, f3, f4, f5, f6, _, f8, f9}:
      Link{f0, f1, f2, f3, f4, f5, f6, v, f8, f9}

def Link.set_spi_ovrn(r: Link, v: U32) -> Link:
  match r:
    case Link{f0, f1, f2, f3, f4, f5, f6, f7, _, f9}:
      Link{f0, f1, f2, f3, f4, f5, f6, f7, v, f9}

def Link.set_spdr(r: Link, v: U32) -> Link:
  match r:
    case Link{f0, f1, f2, f3, f4, f5, f6, f7, f8, _}:
      Link{f0, f1, f2, f3, f4, f5, f6, f7, f8, v}

def Modem.head(r: Modem) -> U32:
  match r:
    case Modem{v, _, _, _, _, _}:
      v

def Modem.tail(r: Modem) -> U32:
  match r:
    case Modem{_, v, _, _, _, _}:
      v

def Modem.cur(r: Modem) -> U32:
  match r:
    case Modem{_, _, v, _, _, _}:
      v

def Modem.idx(r: Modem) -> U32:
  match r:
    case Modem{_, _, _, v, _, _}:
      v

def Modem.ovrn(r: Modem) -> U32:
  match r:
    case Modem{_, _, _, _, v, _}:
      v

def Modem.on(r: Modem) -> Bool:
  match r:
    case Modem{_, _, _, _, _, v}:
      v

def Modem.set_head(r: Modem, v: U32) -> Modem:
  match r:
    case Modem{_, f1, f2, f3, f4, f5}:
      Modem{v, f1, f2, f3, f4, f5}

def Modem.set_cur(r: Modem, v: U32) -> Modem:
  match r:
    case Modem{f0, f1, _, f3, f4, f5}:
      Modem{f0, f1, v, f3, f4, f5}

def Modem.set_idx(r: Modem, v: U32) -> Modem:
  match r:
    case Modem{f0, f1, f2, _, f4, f5}:
      Modem{f0, f1, f2, v, f4, f5}

def Modem.set_ovrn(r: Modem, v: U32) -> Modem:
  match r:
    case Modem{f0, f1, f2, f3, _, f5}:
      Modem{f0, f1, f2, f3, v, f5}

def Modem.set_on(r: Modem, v: Bool) -> Modem:
  match r:
    case Modem{f0, f1, f2, f3, f4, _}:
      Modem{f0, f1, f2, f3, f4, v}

def Sim.gx(r: Sim) -> U32:
  match r:
    case Sim{v, _, _, _, _, _}:
      v

def Sim.gy(r: Sim) -> U32:
  match r:
    case Sim{_, v, _, _, _, _}:
      v

def Sim.ghdg(r: Sim) -> U32:
  match r:
    case Sim{_, _, v, _, _, _}:
      v

def Sim.frames(r: Sim) -> U32:
  match r:
    case Sim{_, _, _, v, _, _}:
      v

def Sim.h_dl(r: Sim) -> U32:
  match r:
    case Sim{_, _, _, _, v, _}:
      v

def Sim.h_spi(r: Sim) -> U32:
  match r:
    case Sim{_, _, _, _, _, v}:
      v

def Sim.set_gx(r: Sim, v: U32) -> Sim:
  match r:
    case Sim{_, f1, f2, f3, f4, f5}:
      Sim{v, f1, f2, f3, f4, f5}

def Sim.set_gy(r: Sim, v: U32) -> Sim:
  match r:
    case Sim{f0, _, f2, f3, f4, f5}:
      Sim{f0, v, f2, f3, f4, f5}

def Sim.set_ghdg(r: Sim, v: U32) -> Sim:
  match r:
    case Sim{f0, f1, _, f3, f4, f5}:
      Sim{f0, f1, v, f3, f4, f5}

def Sim.set_frames(r: Sim, v: U32) -> Sim:
  match r:
    case Sim{f0, f1, f2, _, f4, f5}:
      Sim{f0, f1, f2, v, f4, f5}

def Sim.set_h_dl(r: Sim, v: U32) -> Sim:
  match r:
    case Sim{f0, f1, f2, f3, _, f5}:
      Sim{f0, f1, f2, f3, v, f5}

def Sim.set_h_spi(r: Sim, v: U32) -> Sim:
  match r:
    case Sim{f0, f1, f2, f3, f4, _}:
      Sim{f0, f1, f2, f3, f4, v}

def Msg.c0(r: Msg) -> U32:
  match r:
    case Msg{v, _, _, _, _, _, _, _, _, _, _, _, _}:
      v

def Msg.c1(r: Msg) -> U32:
  match r:
    case Msg{_, v, _, _, _, _, _, _, _, _, _, _, _}:
      v

def Msg.c2(r: Msg) -> U32:
  match r:
    case Msg{_, _, v, _, _, _, _, _, _, _, _, _, _}:
      v

def Msg.c3(r: Msg) -> U32:
  match r:
    case Msg{_, _, _, v, _, _, _, _, _, _, _, _, _}:
      v

def Msg.c4(r: Msg) -> U32:
  match r:
    case Msg{_, _, _, _, v, _, _, _, _, _, _, _, _}:
      v

def Msg.c5(r: Msg) -> U32:
  match r:
    case Msg{_, _, _, _, _, v, _, _, _, _, _, _, _}:
      v

def Msg.c6(r: Msg) -> U32:
  match r:
    case Msg{_, _, _, _, _, _, v, _, _, _, _, _, _}:
      v

def Msg.c7(r: Msg) -> U32:
  match r:
    case Msg{_, _, _, _, _, _, _, v, _, _, _, _, _}:
      v

def Msg.c8(r: Msg) -> U32:
  match r:
    case Msg{_, _, _, _, _, _, _, _, v, _, _, _, _}:
      v

def Msg.ppm_cpt(r: Msg) -> U32:
  match r:
    case Msg{_, _, _, _, _, _, _, _, _, v, _, _, _}:
      v

def Msg.status(r: Msg) -> U32:
  match r:
    case Msg{_, _, _, _, _, _, _, _, _, _, v, _, _}:
      v

def Msg.nb_err(r: Msg) -> U32:
  match r:
    case Msg{_, _, _, _, _, _, _, _, _, _, _, v, _}:
      v

def Msg.vsupply(r: Msg) -> U32:
  match r:
    case Msg{_, _, _, _, _, _, _, _, _, _, _, _, v}:
      v

def Msg.set_c0(r: Msg, v: U32) -> Msg:
  match r:
    case Msg{_, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12}:
      Msg{v, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12}

def Msg.set_c1(r: Msg, v: U32) -> Msg:
  match r:
    case Msg{f0, _, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12}:
      Msg{f0, v, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12}

def Msg.set_c2(r: Msg, v: U32) -> Msg:
  match r:
    case Msg{f0, f1, _, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12}:
      Msg{f0, f1, v, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12}

def Msg.set_c3(r: Msg, v: U32) -> Msg:
  match r:
    case Msg{f0, f1, f2, _, f4, f5, f6, f7, f8, f9, f10, f11, f12}:
      Msg{f0, f1, f2, v, f4, f5, f6, f7, f8, f9, f10, f11, f12}

def Msg.set_c4(r: Msg, v: U32) -> Msg:
  match r:
    case Msg{f0, f1, f2, f3, _, f5, f6, f7, f8, f9, f10, f11, f12}:
      Msg{f0, f1, f2, f3, v, f5, f6, f7, f8, f9, f10, f11, f12}

def Msg.set_c5(r: Msg, v: U32) -> Msg:
  match r:
    case Msg{f0, f1, f2, f3, f4, _, f6, f7, f8, f9, f10, f11, f12}:
      Msg{f0, f1, f2, f3, f4, v, f6, f7, f8, f9, f10, f11, f12}

def Msg.set_c6(r: Msg, v: U32) -> Msg:
  match r:
    case Msg{f0, f1, f2, f3, f4, f5, _, f7, f8, f9, f10, f11, f12}:
      Msg{f0, f1, f2, f3, f4, f5, v, f7, f8, f9, f10, f11, f12}

def Msg.set_c7(r: Msg, v: U32) -> Msg:
  match r:
    case Msg{f0, f1, f2, f3, f4, f5, f6, _, f8, f9, f10, f11, f12}:
      Msg{f0, f1, f2, f3, f4, f5, f6, v, f8, f9, f10, f11, f12}

def Msg.set_c8(r: Msg, v: U32) -> Msg:
  match r:
    case Msg{f0, f1, f2, f3, f4, f5, f6, f7, _, f9, f10, f11, f12}:
      Msg{f0, f1, f2, f3, f4, f5, f6, f7, v, f9, f10, f11, f12}

def Msg.set_ppm_cpt(r: Msg, v: U32) -> Msg:
  match r:
    case Msg{f0, f1, f2, f3, f4, f5, f6, f7, f8, _, f10, f11, f12}:
      Msg{f0, f1, f2, f3, f4, f5, f6, f7, f8, v, f10, f11, f12}

def Msg.set_status(r: Msg, v: U32) -> Msg:
  match r:
    case Msg{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, _, f11, f12}:
      Msg{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, v, f11, f12}

def Msg.set_nb_err(r: Msg, v: U32) -> Msg:
  match r:
    case Msg{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, _, f12}:
      Msg{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, v, f12}

def Msg.set_vsupply(r: Msg, v: U32) -> Msg:
  match r:
    case Msg{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, _}:
      Msg{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, v}

def S.mo(r: S) -> Modes:
  match r:
    case S{v, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      v

def S.ra(r: S) -> Radio:
  match r:
    case S{_, v, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      Box.get(Radio, v)

def S.rp(r: S) -> Rep:
  match r:
    case S{_, _, v, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      Box.get(Rep, v)

def S.ck(r: S) -> Clk:
  match r:
    case S{_, _, _, v, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      v

def S.ca(r: S) -> Cal:
  match r:
    case S{_, _, _, _, v, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      Box.get(Cal, v)

def S.e(r: S) -> Est:
  match r:
    case S{_, _, _, _, _, v, _, _, _, _, _, _, _, _, _, _, _, _}:
      v

def S.ll(r: S) -> Lls:
  match r:
    case S{_, _, _, _, _, _, v, _, _, _, _, _, _, _, _, _, _, _}:
      Box.get(Lls, v)

def S.n(r: S) -> Nav:
  match r:
    case S{_, _, _, _, _, _, _, v, _, _, _, _, _, _, _, _, _, _}:
      Box.get(Nav, v)

def S.no(r: S) -> Navo:
  match r:
    case S{_, _, _, _, _, _, _, _, v, _, _, _, _, _, _, _, _, _}:
      Box.get(Navo, v)

def S.p(r: S) -> Pid:
  match r:
    case S{_, _, _, _, _, _, _, _, _, v, _, _, _, _, _, _, _, _}:
      Box.get(Pid, v)

def S.g(r: S) -> Gps:
  match r:
    case S{_, _, _, _, _, _, _, _, _, _, v, _, _, _, _, _, _, _}:
      Box.get(Gps, v)

def S.u(r: S) -> Ubx:
  match r:
    case S{_, _, _, _, _, _, _, _, _, _, _, v, _, _, _, _, _, _}:
      v

def S.i(r: S) -> Ir:
  match r:
    case S{_, _, _, _, _, _, _, _, _, _, _, _, v, _, _, _, _, _}:
      Box.get(Ir, v)

def S.l(r: S) -> Link:
  match r:
    case S{_, _, _, _, _, _, _, _, _, _, _, _, _, v, _, _, _, _}:
      v

def S.d(r: S) -> Modem:
  match r:
    case S{_, _, _, _, _, _, _, _, _, _, _, _, _, _, v, _, _, _}:
      v

def S.x(r: S) -> Sim:
  match r:
    case S{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, v, _, _}:
      v

def S.fb(r: S) -> Msg:
  match r:
    case S{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, v, _}:
      Box.get(Msg, v)

def S.tb(r: S) -> Msg:
  match r:
    case S{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, v}:
      Box.get(Msg, v)

def S.set_mo(r: S, v: Modes) -> S:
  match r:
    case S{_, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      S{v, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def S.set_ra(r: S, v: Radio) -> S:
  match r:
    case S{f0, _, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      S{f0, Box{v}, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def S.set_rp(r: S, v: Rep) -> S:
  match r:
    case S{f0, f1, _, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      S{f0, f1, Box{v}, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def S.set_ck(r: S, v: Clk) -> S:
  match r:
    case S{f0, f1, f2, _, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      S{f0, f1, f2, v, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def S.set_ca(r: S, v: Cal) -> S:
  match r:
    case S{f0, f1, f2, f3, _, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      S{f0, f1, f2, f3, Box{v}, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def S.set_e(r: S, v: Est) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, _, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      S{f0, f1, f2, f3, f4, v, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def S.set_ll(r: S, v: Lls) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, f5, _, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      S{f0, f1, f2, f3, f4, f5, Box{v}, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def S.set_n(r: S, v: Nav) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, f5, f6, _, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      S{f0, f1, f2, f3, f4, f5, f6, Box{v}, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def S.set_no(r: S, v: Navo) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, f5, f6, f7, _, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      S{f0, f1, f2, f3, f4, f5, f6, f7, Box{v}, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def S.set_p(r: S, v: Pid) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, f5, f6, f7, f8, _, f10, f11, f12, f13, f14, f15, f16, f17}:
      S{f0, f1, f2, f3, f4, f5, f6, f7, f8, Box{v}, f10, f11, f12, f13, f14, f15, f16, f17}

def S.set_g(r: S, v: Gps) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, _, f11, f12, f13, f14, f15, f16, f17}:
      S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, Box{v}, f11, f12, f13, f14, f15, f16, f17}

def S.set_u(r: S, v: Ubx) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, _, f12, f13, f14, f15, f16, f17}:
      S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, v, f12, f13, f14, f15, f16, f17}

def S.set_i(r: S, v: Ir) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, _, f13, f14, f15, f16, f17}:
      S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, Box{v}, f13, f14, f15, f16, f17}

def S.set_l(r: S, v: Link) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, _, f14, f15, f16, f17}:
      S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, v, f14, f15, f16, f17}

def S.set_d(r: S, v: Modem) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, _, f15, f16, f17}:
      S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, v, f15, f16, f17}

def S.set_x(r: S, v: Sim) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, _, f16, f17}:
      S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, v, f16, f17}

def S.set_fb(r: S, v: Msg) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, _, f17}:
      S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, Box{v}, f17}

def S.set_tb(r: S, v: Msg) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, _}:
      S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, Box{v}}

def S.mo.pprz(+s: S) -> U32:
  Modes.pprz(S.mo(s))

def S.mo.vert(+s: S) -> U32:
  Modes.vert(S.mo(s))

def S.mo.lat(+s: S) -> U32:
  Modes.lat(S.mo(s))

def S.mo.irm(+s: S) -> U32:
  Modes.irm(S.mo(s))

def S.mo.cal(+s: S) -> U32:
  Modes.cal(S.mo(s))

def S.mo.auto_pitch(+s: S) -> Bool:
  Modes.auto_pitch(S.mo(s))

def S.ra.ev1(+s: S) -> Bool:
  Radio.ev1(S.ra(s))

def S.ra.vsupply(+s: S) -> U32:
  Radio.vsupply(S.ra(s))

def S.ra.mcu1_status(+s: S) -> U32:
  Radio.mcu1_status(S.ra(s))

def S.ra.mcu1_ppm_cpt(+s: S) -> U32:
  Radio.mcu1_ppm_cpt(S.ra(s))

def S.ra.launch(+s: S) -> Bool:
  Radio.launch(S.ra(s))

def S.ra.low_bat(+s: S) -> Bool:
  Radio.low_bat(S.ra(s))

def S.ra.bat_t(+s: S) -> U32:
  Radio.bat_t(S.ra(s))

def S.ra.calib_status(+s: S) -> U32:
  Radio.calib_status(S.ra(s))

def S.rp.boot(+s: S) -> Bool:
  Rep.boot(S.rp(s))

def S.rp.count(+s: S) -> U32:
  Rep.count(S.rp(s))

def S.rp.odd(+s: S) -> U32:
  Rep.odd(S.rp(s))

def S.rp.slider_1(+s: S) -> F32:
  Rep.slider_1(S.rp(s))

def S.rp.slider_2(+s: S) -> F32:
  Rep.slider_2(S.rp(s))

def S.ck.hz20(+s: S) -> U32:
  Clk.hz20(S.ck(s))

def S.ck.hz4(+s: S) -> U32:
  Clk.hz4(S.ck(s))

def S.ck.cputime(+s: S) -> U32:
  Clk.cputime(S.ck(s))

def S.ck.fatal(+s: S) -> U32:
  Clk.fatal(S.ck(s))

def S.e.x(+s: S) -> F32:
  Est.x(S.e(s))

def S.e.y(+s: S) -> F32:
  Est.y(S.e(s))

def S.e.z(+s: S) -> F32:
  Est.z(S.e(s))

def S.e.phi(+s: S) -> F32:
  Est.phi(S.e(s))

def S.e.theta(+s: S) -> F32:
  Est.theta(S.e(s))

def S.e.zdot(+s: S) -> F32:
  Est.zdot(S.e(s))

def S.e.hmod(+s: S) -> F32:
  Est.hmod(S.e(s))

def S.e.hdir(+s: S) -> F32:
  Est.hdir(S.e(s))

def S.e.ft(+s: S) -> U32:
  Est.ft(S.e(s))

def S.e.t(+s: S) -> F32:
  Est.t(S.e(s))

def S.ll.rad_of_ir(+s: S) -> F32:
  Lls.rad_of_ir(S.ll(s))

def S.ll.ir(+s: S) -> F32:
  Lls.ir(S.ll(s))

def S.ll.rad(+s: S) -> F32:
  Lls.rad(S.ll(s))

def S.n.block(+s: S) -> U32:
  Nav.block(S.n(s))

def S.n.stage(+s: S) -> U32:
  Nav.stage(S.n(s))

def S.n.last_x(+s: S) -> F32:
  Nav.last_x(S.n(s))

def S.n.last_y(+s: S) -> F32:
  Nav.last_y(S.n(s))

def S.n.last_wp(+s: S) -> U32:
  Nav.last_wp(S.n(s))

def S.n.stage_time(+s: S) -> U32:
  Nav.stage_time(S.n(s))

def S.n.block_time(+s: S) -> U32:
  Nav.block_time(S.n(s))

def S.n.stage_ds(+s: S) -> F32:
  Nav.stage_ds(S.n(s))

def S.n.qdr(+s: S) -> F32:
  Nav.qdr(S.n(s))

def S.n.carrot(+s: S) -> F32:
  Nav.carrot(S.n(s))

def S.n.carrot_x(+s: S) -> F32:
  Nav.carrot_x(S.n(s))

def S.n.carrot_y(+s: S) -> F32:
  Nav.carrot_y(S.n(s))

def S.no.alt(+s: S) -> F32:
  Navo.alt(S.no(s))

def S.no.dx(+s: S) -> F32:
  Navo.dx(S.no(s))

def S.no.dy(+s: S) -> F32:
  Navo.dy(S.no(s))

def S.no.gaz(+s: S) -> U32:
  Navo.gaz(S.no(s))

def S.no.pitch(+s: S) -> F32:
  Navo.pitch(S.no(s))

def S.no.roll(+s: S) -> F32:
  Navo.roll(S.no(s))

def S.no.d2wp(+s: S) -> F32:
  Navo.d2wp(S.no(s))

def S.no.d2home(+s: S) -> F32:
  Navo.d2home(S.no(s))

def S.no.too_far(+s: S) -> Bool:
  Navo.too_far(S.no(s))

def S.p.roll(+s: S) -> F32:
  Pid.roll(S.p(s))

def S.p.pitch(+s: S) -> F32:
  Pid.pitch(S.p(s))

def S.p.gaz(+s: S) -> U32:
  Pid.gaz(S.p(s))

def S.p.aileron(+s: S) -> U32:
  Pid.aileron(S.p(s))

def S.p.elevator(+s: S) -> U32:
  Pid.elevator(S.p(s))

def S.p.pitch_of_roll(+s: S) -> F32:
  Pid.pitch_of_roll(S.p(s))

def S.p.pitch_of_vz(+s: S) -> F32:
  Pid.pitch_of_vz(S.p(s))

def S.p.course_pgain(+s: S) -> F32:
  Pid.course_pgain(S.p(s))

def S.p.course(+s: S) -> F32:
  Pid.course(S.p(s))

def S.p.max_roll(+s: S) -> F32:
  Pid.max_roll(S.p(s))

def S.p.climb(+s: S) -> F32:
  Pid.climb(S.p(s))

def S.p.pre_climb(+s: S) -> F32:
  Pid.pre_climb(S.p(s))

def S.p.climb_sum(+s: S) -> F32:
  Pid.climb_sum(S.p(s))

def S.p.climb_pitch_sum(+s: S) -> F32:
  Pid.climb_pitch_sum(S.p(s))

def S.g.ftow(+s: S) -> F32:
  Gps.ftow(S.g(s))

def S.g.falt(+s: S) -> F32:
  Gps.falt(S.g(s))

def S.g.fspeed(+s: S) -> F32:
  Gps.fspeed(S.g(s))

def S.g.fclimb(+s: S) -> F32:
  Gps.fclimb(S.g(s))

def S.g.fcourse(+s: S) -> F32:
  Gps.fcourse(S.g(s))

def S.g.utm_e(+s: S) -> U32:
  Gps.utm_e(S.g(s))

def S.g.utm_n(+s: S) -> U32:
  Gps.utm_n(S.g(s))

def S.g.mode(+s: S) -> U32:
  Gps.mode(S.g(s))

def S.g.received(+s: S) -> Bool:
  Gps.received(S.g(s))

def S.g.avail(+s: S) -> Bool:
  Gps.avail(S.g(s))

def S.g.ovrn(+s: S) -> U32:
  Gps.ovrn(S.g(s))

def S.u.mid(+s: S) -> U32:
  Ubx.mid(S.u(s))

def S.u.cls(+s: S) -> U32:
  Ubx.cls(S.u(s))

def S.i.roll(+s: S) -> U32:
  Ir.roll(S.i(s))

def S.i.pitch(+s: S) -> U32:
  Ir.pitch(S.i(s))

def S.i.contrast(+s: S) -> U32:
  Ir.contrast(S.i(s))

def S.i.roll_n(+s: S) -> U32:
  Ir.roll_n(S.i(s))

def S.i.pitch_n(+s: S) -> U32:
  Ir.pitch_n(S.i(s))

def S.i.rad_of_ir(+s: S) -> F32:
  Ir.rad_of_ir(S.i(s))

def S.l.idx(+s: S) -> U32:
  Link.idx(S.l(s))

def S.l.complete(+s: S) -> Bool:
  Link.complete(S.l(s))

def S.l.valid(+s: S) -> Bool:
  Link.valid(S.l(s))

def S.l.nb_err(+s: S) -> U32:
  Link.nb_err(S.l(s))

def S.l.fbw_nb_err(+s: S) -> U32:
  Link.fbw_nb_err(S.l(s))

def S.l.slave(+s: S) -> U32:
  Link.slave(S.l(s))

def S.l.spi_ovrn(+s: S) -> U32:
  Link.spi_ovrn(S.l(s))

def S.l.spdr(+s: S) -> U32:
  Link.spdr(S.l(s))

def S.d.head(+s: S) -> U32:
  Modem.head(S.d(s))

def S.d.tail(+s: S) -> U32:
  Modem.tail(S.d(s))

def S.d.cur(+s: S) -> U32:
  Modem.cur(S.d(s))

def S.d.idx(+s: S) -> U32:
  Modem.idx(S.d(s))

def S.d.ovrn(+s: S) -> U32:
  Modem.ovrn(S.d(s))

def S.d.on(+s: S) -> Bool:
  Modem.on(S.d(s))

def S.x.h_dl(+s: S) -> U32:
  Sim.h_dl(S.x(s))

def S.x.h_spi(+s: S) -> U32:
  Sim.h_spi(S.x(s))

def S.mo.set_pprz(+s: S, v: U32) -> S:
  S.set_mo(s, Modes.set_pprz(S.mo(s), v))

def S.mo.set_vert(+s: S, v: U32) -> S:
  S.set_mo(s, Modes.set_vert(S.mo(s), v))

def S.mo.set_lat(+s: S, v: U32) -> S:
  S.set_mo(s, Modes.set_lat(S.mo(s), v))

def S.mo.set_irm(+s: S, v: U32) -> S:
  S.set_mo(s, Modes.set_irm(S.mo(s), v))

def S.mo.set_cal(+s: S, v: U32) -> S:
  S.set_mo(s, Modes.set_cal(S.mo(s), v))

def S.mo.set_auto_pitch(+s: S, v: Bool) -> S:
  S.set_mo(s, Modes.set_auto_pitch(S.mo(s), v))

def S.ra.set_ev1(+s: S, v: Bool) -> S:
  S.set_ra(s, Radio.set_ev1(S.ra(s), v))

def S.ra.set_vsupply(+s: S, v: U32) -> S:
  S.set_ra(s, Radio.set_vsupply(S.ra(s), v))

def S.ra.set_mcu1_status(+s: S, v: U32) -> S:
  S.set_ra(s, Radio.set_mcu1_status(S.ra(s), v))

def S.ra.set_mcu1_ppm_cpt(+s: S, v: U32) -> S:
  S.set_ra(s, Radio.set_mcu1_ppm_cpt(S.ra(s), v))

def S.ra.set_launch(+s: S, v: Bool) -> S:
  S.set_ra(s, Radio.set_launch(S.ra(s), v))

def S.ra.set_low_bat(+s: S, v: Bool) -> S:
  S.set_ra(s, Radio.set_low_bat(S.ra(s), v))

def S.ra.set_bat_t(+s: S, v: U32) -> S:
  S.set_ra(s, Radio.set_bat_t(S.ra(s), v))

def S.ra.set_calib_status(+s: S, v: U32) -> S:
  S.set_ra(s, Radio.set_calib_status(S.ra(s), v))

def S.rp.set_boot(+s: S, v: Bool) -> S:
  S.set_rp(s, Rep.set_boot(S.rp(s), v))

def S.rp.set_count(+s: S, v: U32) -> S:
  S.set_rp(s, Rep.set_count(S.rp(s), v))

def S.rp.set_odd(+s: S, v: U32) -> S:
  S.set_rp(s, Rep.set_odd(S.rp(s), v))

def S.rp.set_slider_1(+s: S, v: F32) -> S:
  S.set_rp(s, Rep.set_slider_1(S.rp(s), v))

def S.rp.set_slider_2(+s: S, v: F32) -> S:
  S.set_rp(s, Rep.set_slider_2(S.rp(s), v))

def S.ck.set_cputime(+s: S, v: U32) -> S:
  S.set_ck(s, Clk.set_cputime(S.ck(s), v))

def S.ck.set_fatal(+s: S, v: U32) -> S:
  S.set_ck(s, Clk.set_fatal(S.ck(s), v))

def S.e.set_phi(+s: S, v: F32) -> S:
  S.set_e(s, Est.set_phi(S.e(s), v))

def S.e.set_theta(+s: S, v: F32) -> S:
  S.set_e(s, Est.set_theta(S.e(s), v))

def S.e.set_ft(+s: S, v: U32) -> S:
  S.set_e(s, Est.set_ft(S.e(s), v))

def S.e.set_t(+s: S, v: F32) -> S:
  S.set_e(s, Est.set_t(S.e(s), v))

def S.ll.set_rad_of_ir(+s: S, v: F32) -> S:
  S.set_ll(s, Lls.set_rad_of_ir(S.ll(s), v))

def S.n.set_block(+s: S, v: U32) -> S:
  S.set_n(s, Nav.set_block(S.n(s), v))

def S.n.set_stage(+s: S, v: U32) -> S:
  S.set_n(s, Nav.set_stage(S.n(s), v))

def S.n.set_last_wp(+s: S, v: U32) -> S:
  S.set_n(s, Nav.set_last_wp(S.n(s), v))

def S.n.set_stage_time(+s: S, v: U32) -> S:
  S.set_n(s, Nav.set_stage_time(S.n(s), v))

def S.n.set_block_time(+s: S, v: U32) -> S:
  S.set_n(s, Nav.set_block_time(S.n(s), v))

def S.n.set_stage_ds(+s: S, v: F32) -> S:
  S.set_n(s, Nav.set_stage_ds(S.n(s), v))

def S.n.set_qdr(+s: S, v: F32) -> S:
  S.set_n(s, Nav.set_qdr(S.n(s), v))

def S.n.set_carrot(+s: S, v: F32) -> S:
  S.set_n(s, Nav.set_carrot(S.n(s), v))

def S.n.set_carrot_x(+s: S, v: F32) -> S:
  S.set_n(s, Nav.set_carrot_x(S.n(s), v))

def S.n.set_carrot_y(+s: S, v: F32) -> S:
  S.set_n(s, Nav.set_carrot_y(S.n(s), v))

def S.no.set_alt(+s: S, v: F32) -> S:
  S.set_no(s, Navo.set_alt(S.no(s), v))

def S.no.set_dx(+s: S, v: F32) -> S:
  S.set_no(s, Navo.set_dx(S.no(s), v))

def S.no.set_dy(+s: S, v: F32) -> S:
  S.set_no(s, Navo.set_dy(S.no(s), v))

def S.no.set_gaz(+s: S, v: U32) -> S:
  S.set_no(s, Navo.set_gaz(S.no(s), v))

def S.no.set_pitch(+s: S, v: F32) -> S:
  S.set_no(s, Navo.set_pitch(S.no(s), v))

def S.no.set_roll(+s: S, v: F32) -> S:
  S.set_no(s, Navo.set_roll(S.no(s), v))

def S.no.set_d2wp(+s: S, v: F32) -> S:
  S.set_no(s, Navo.set_d2wp(S.no(s), v))

def S.no.set_d2home(+s: S, v: F32) -> S:
  S.set_no(s, Navo.set_d2home(S.no(s), v))

def S.no.set_too_far(+s: S, v: Bool) -> S:
  S.set_no(s, Navo.set_too_far(S.no(s), v))

def S.p.set_roll(+s: S, v: F32) -> S:
  S.set_p(s, Pid.set_roll(S.p(s), v))

def S.p.set_pitch(+s: S, v: F32) -> S:
  S.set_p(s, Pid.set_pitch(S.p(s), v))

def S.p.set_gaz(+s: S, v: U32) -> S:
  S.set_p(s, Pid.set_gaz(S.p(s), v))

def S.p.set_aileron(+s: S, v: U32) -> S:
  S.set_p(s, Pid.set_aileron(S.p(s), v))

def S.p.set_elevator(+s: S, v: U32) -> S:
  S.set_p(s, Pid.set_elevator(S.p(s), v))

def S.p.set_pitch_of_roll(+s: S, v: F32) -> S:
  S.set_p(s, Pid.set_pitch_of_roll(S.p(s), v))

def S.p.set_pitch_of_vz(+s: S, v: F32) -> S:
  S.set_p(s, Pid.set_pitch_of_vz(S.p(s), v))

def S.p.set_course_pgain(+s: S, v: F32) -> S:
  S.set_p(s, Pid.set_course_pgain(S.p(s), v))

def S.p.set_course(+s: S, v: F32) -> S:
  S.set_p(s, Pid.set_course(S.p(s), v))

def S.p.set_max_roll(+s: S, v: F32) -> S:
  S.set_p(s, Pid.set_max_roll(S.p(s), v))

def S.p.set_climb(+s: S, v: F32) -> S:
  S.set_p(s, Pid.set_climb(S.p(s), v))

def S.p.set_pre_climb(+s: S, v: F32) -> S:
  S.set_p(s, Pid.set_pre_climb(S.p(s), v))

def S.p.set_climb_sum(+s: S, v: F32) -> S:
  S.set_p(s, Pid.set_climb_sum(S.p(s), v))

def S.p.set_climb_pitch_sum(+s: S, v: F32) -> S:
  S.set_p(s, Pid.set_climb_pitch_sum(S.p(s), v))

def S.g.set_mode(+s: S, v: U32) -> S:
  S.set_g(s, Gps.set_mode(S.g(s), v))

def S.g.set_received(+s: S, v: Bool) -> S:
  S.set_g(s, Gps.set_received(S.g(s), v))

def S.g.set_avail(+s: S, v: Bool) -> S:
  S.set_g(s, Gps.set_avail(S.g(s), v))

def S.g.set_ovrn(+s: S, v: U32) -> S:
  S.set_g(s, Gps.set_ovrn(S.g(s), v))

def S.i.set_roll(+s: S, v: U32) -> S:
  S.set_i(s, Ir.set_roll(S.i(s), v))

def S.i.set_pitch(+s: S, v: U32) -> S:
  S.set_i(s, Ir.set_pitch(S.i(s), v))

def S.i.set_contrast(+s: S, v: U32) -> S:
  S.set_i(s, Ir.set_contrast(S.i(s), v))

def S.i.set_roll_n(+s: S, v: U32) -> S:
  S.set_i(s, Ir.set_roll_n(S.i(s), v))

def S.i.set_pitch_n(+s: S, v: U32) -> S:
  S.set_i(s, Ir.set_pitch_n(S.i(s), v))

def S.i.set_rad_of_ir(+s: S, v: F32) -> S:
  S.set_i(s, Ir.set_rad_of_ir(S.i(s), v))

def S.l.set_idx(+s: S, v: U32) -> S:
  S.set_l(s, Link.set_idx(S.l(s), v))

def S.l.set_complete(+s: S, v: Bool) -> S:
  S.set_l(s, Link.set_complete(S.l(s), v))

def S.l.set_spi_ovrn(+s: S, v: U32) -> S:
  S.set_l(s, Link.set_spi_ovrn(S.l(s), v))

def S.d.set_head(+s: S, v: U32) -> S:
  S.set_d(s, Modem.set_head(S.d(s), v))

def S.d.set_cur(+s: S, v: U32) -> S:
  S.set_d(s, Modem.set_cur(S.d(s), v))

def S.d.set_idx(+s: S, v: U32) -> S:
  S.set_d(s, Modem.set_idx(S.d(s), v))

def S.d.set_ovrn(+s: S, v: U32) -> S:
  S.set_d(s, Modem.set_ovrn(S.d(s), v))

def S.d.set_on(+s: S, v: Bool) -> S:
  S.set_d(s, Modem.set_on(S.d(s), v))

def S.x.set_h_dl(+s: S, v: U32) -> S:
  S.set_x(s, Sim.set_h_dl(S.x(s), v))

def S.x.set_h_spi(+s: S, v: U32) -> S:
  S.set_x(s, Sim.set_h_spi(S.x(s), v))

# an ADC averaging buffer (adc.h's struct adc_buf)
type Buf is Type:
  Buf{sum: U32, head: U32, vals: Array<U32>}

# the ADC (adc.c): the channel ADMUX selects, the IR1 and IR2 buffers,
# adc_samples
type AdcB is Type:
  AdcB{ch: U32, ir1: Buf, ir2: Buf, smp: Array<U32>}

# everything: the scalar state, tx_buf, ubx_msg_buf, the ADC
type W is Type:
  W{s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB}

# The inter-MCU messages, byte by byte
# ------------------------------------

def Msg.field(+m: Msg, +n: U32) -> U32:
  match n:
    case 0:
      Msg.c0(m)
    case 1:
      Msg.c1(m)
    case 2:
      Msg.c2(m)
    case 3:
      Msg.c3(m)
    case 4:
      Msg.c4(m)
    case 5:
      Msg.c5(m)
    case 6:
      Msg.c6(m)
    case 7:
      Msg.c7(m)
    case 8:
      Msg.c8(m)
    case 9:
      Msg.ppm_cpt(m)
    case 10:
      Msg.status(m)
    case 11:
      Msg.nb_err(m)
    case _:
      Msg.vsupply(m)

def Msg.put(+m: Msg, +n: U32, +v: U32) -> Msg:
  match n:
    case 0:
      Msg.set_c0(m, v)
    case 1:
      Msg.set_c1(m, v)
    case 2:
      Msg.set_c2(m, v)
    case 3:
      Msg.set_c3(m, v)
    case 4:
      Msg.set_c4(m, v)
    case 5:
      Msg.set_c5(m, v)
    case 6:
      Msg.set_c6(m, v)
    case 7:
      Msg.set_c7(m, v)
    case 8:
      Msg.set_c8(m, v)
    case 9:
      Msg.set_ppm_cpt(m, v)
    case 10:
      Msg.set_status(m, v)
    case 11:
      Msg.set_nb_err(m, v)
    case _:
      Msg.set_vsupply(m, v)

# ((uint8_t *)&m)[i] (little-endian, as the AVR)
def Msg.byte(+m: Msg, +i: U32) -> U32:
  +lo = U32.is_lt(i, 18)
  +v = Msg.field(m, Bool.pick(U32, lo, U32.shr(i), (i - 9 : U32)))
  Bool.pick(U32, Bool.and(lo, U32.is_ne(U32.and(i, 1), 0)), U32.and(U32.shrn(v, 8n), 255), U32.and(v, 255))

# ((uint8_t *)&m)[i] = b
def Msg.put_byte(+m: Msg, +i: U32, +b: U32) -> Msg:
  +lo = U32.is_lt(i, 18)
  +n = Bool.pick(U32, lo, U32.shr(i), (i - 9 : U32))
  +old = Msg.field(m, n)
  +ch = i16(Bool.pick(U32, U32.is_ne(U32.and(i, 1), 0), U32.or(U32.and(old, 255), U32.shln(b, 8n)), U32.or(U32.and(old, 65280), b)))
  Msg.put(m, n, Bool.pick(U32, lo, ch, b))

# The downlink (modem.c, modem.h, downlink.h, messages.h)
# -------------------------------------------------------

# the bytes of a message's fields (MODEM_PUT_<n>_BYTE_BY_ADDR), before t
def by1(+x: U32, t: List<U32>) -> List<U32>:
  Con{u8(x), t}

def by2(+x: U32, t: List<U32>) -> List<U32>:
  Con{u8(x), Con{u8(U32.shrn(x, 8n)), t}}

def by4(+x: U32, t: List<U32>) -> List<U32>:
  Con{u8(x), Con{u8(U32.shrn(x, 8n)), Con{u8(U32.shrn(x, 16n)), Con{U32.shrn(x, 24n), t}}}}

def byf(+x: F32, t: List<U32>) -> List<U32>:
  by4(F32.bits(x), t)

# the fields of message id (main.c's DOWNLINK_SEND_ calls)
def msg(+id: U32, +s: S) -> List<U32>:
  match id:
    case 1:
      by2(1, Nil{})
    case 2:
      Nil{}
    case 3:
      by2(S.i.contrast(s), Nil{})
    case 4:
      by2(S.ck.cputime(s), Nil{})
    case 5:
      byf(S.ll.ir(s), byf(S.ll.rad(s), byf(S.ll.rad_of_ir(s), by2(S.i.roll_n(s), by2(S.i.pitch_n(s), Nil{})))))
    case 6:
      byf(S.e.phi(s), byf(0.0, byf(S.e.theta(s), Nil{})))
    case 7:
      by2(S.i.roll(s), by2(S.i.pitch(s), Nil{}))
    case 8:
      by1(S.g.mode(s), by4(S.g.utm_e(s), by4(S.g.utm_n(s), byf(S.g.fcourse(s), byf(S.g.falt(s), byf(S.g.fspeed(s), byf(S.g.fclimb(s), byf(S.g.ftow(s), Nil{}))))))))
    case 9:
      by4(605530, by4(5797350, Nil{}))
    case 10:
      by1(S.n.block(s), by1(S.n.stage(s), byf(S.e.x(s), byf(S.e.y(s), byf(S.p.course(s), byf(S.no.d2wp(s), byf(S.p.course_pgain(s), byf(S.no.d2home(s), Nil{}))))))))
    case 11:
      by1(S.mo.pprz(s), by1(S.mo.vert(s), by1(S.mo.cal(s), by1(S.ra.mcu1_status(s), by1(S.mo.irm(s), Nil{})))))
    case 12:
      by1(S.ra.vsupply(s), by2(S.e.ft(s), by1(b2u(S.ra.low_bat(s)), by2(S.n.block_time(s), by2(S.n.stage_time(s), Nil{})))))
    case 13:
      by1(S.l.nb_err(s), by1(S.l.fbw_nb_err(s), by1(S.d.ovrn(s), by1(S.g.ovrn(s), by1(S.ra.mcu1_ppm_cpt(s), Nil{})))))
    case 14:
      by2(S.p.gaz(s), byf(S.p.climb(s), byf(S.p.climb_sum(s), byf(F32.neg(0.03), Nil{}))))
    case 17:
      by1(S.mo.cal(s), byf(S.rp.slider_1(s), byf(S.rp.slider_2(s), Nil{})))
    case _:
      byf(S.p.roll(s), byf(S.p.pitch(s), byf(S.no.dx(s), byf(S.no.dy(s), byf(S.no.alt(s), Nil{})))))

# the free space each DOWNLINK_SEND_ macro checks: the message's length
def msg_len(+id: U32) -> U32:
  match id:
    case 1:
      6
    case 2:
      4
    case 3:
      6
    case 4:
      6
    case 5:
      20
    case 6:
      16
    case 7:
      8
    case 8:
      33
    case 9:
      12
    case 10:
      30
    case 11:
      9
    case 12:
      12
    case 13:
      9
    case 14:
      18
    case 17:
      13
    case _:
      24

# tx_head++ (or tx_tail++), back to 0 at TX_BUF_SIZE
def tx_next(+h: U32) -> U32:
  Bool.pick(U32, U32.is_ge((h + 1 : U32), 255), 0, (h + 1 : U32))

# MODEM_LOAD_NEXT_BYTE, given tx_buf[tx_tail]
def modem_load(+s: S, ubx: Array<U32>, ad: AdcB, r: Array<U32> & U32) -> W:
  (tx, +x) = r
  +d = S.d(s)
  W{S.set_d(s, Modem{Modem.head(d), tx_next(Modem.tail(d)), x, 0, Modem.ovrn(d), Modem.on(d)}), tx, ubx, ad}

# MODEM_CHECK_RUNNING: start the clock interrupt if it is off
def modem_check(on: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match on:
    case True{}:
      W{s, tx, ubx, ad}
    case False{}:
      +t = S.d.tail(s)
      modem_load(S.d.set_on(s, True{}), ubx, ad, Array.get(U32, tx, t))

# the fields, each added to ck_a and ck_b; then ck_a, ck_b (ModemEndMessage)
def dl.put(bs: List<U32>, +h: U32, +a: U32, +b: U32, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match bs:
    case Nil{}:
      +h1 = tx_next(h)
      tx = tx[h] <- a
      tx = tx[h1] <- b
      +s = S.d.set_head(s, tx_next(h1))
      modem_check(S.d.on(s), s, tx, ubx, ad)
    case Con{+x, rest}:
      +a2 = u8((a + x : U32))
      dl.put(rest, tx_next(h), a2, u8((b + a2 : U32)), s, tx[h] <- x, ubx, ad)

# ModemStartMessage(id), the fields, ModemEndMessage if there is room;
# else modem_nb_ovrn++
def dl.send(c: Bool, +id: U32, bs: List<U32>, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match c:
    case True{}:
      +h = S.d.head(s)
      +h1 = tx_next(h)
      tx = tx[h] <- 5
      tx = tx[h1] <- id
      dl.put(bs, tx_next(h1), id, id, s, tx, ubx, ad)
    case False{}:
      W{S.d.set_ovrn(s, inc8(S.d.ovrn(s))), tx, ubx, ad}

# DOWNLINK_SEND_<id>: MODEM_CHECK_FREE_SPACE, then the message
def dl(+s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB, +id: U32) -> W:
  +h = S.d.head(s)
  +t = S.d.tail(s)
  +n = msg_len(id)
  +free = Bool.pick(Bool, U32.is_ge(h, t), U32.is_lt(n, (255 - (h - t : U32) : U32)), U32.is_lt(n, (t - h : U32)))
  dl.send(free, id, msg(id, s), s, tx, ubx, ad)

def dl.if(c: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB, +id: U32) -> W:
  match c:
    case True{}:
      dl(s, tx, ubx, ad, id)
    case False{}:
      W{s, tx, ubx, ad}

def dl.w(w: W, +id: U32) -> W:
  W{+s, tx, ubx, ad} = w
  dl(s, tx, ubx, ad, id)

# SIG_INTERRUPT4 once tx_byte_idx reached 10: stop, or load the next byte
def modem_isr.load(c: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match c:
    case True{}:
      W{S.d.set_on(s, False{}), tx, ubx, ad}
    case False{}:
      +t = S.d.tail(s)
      modem_load(s, ubx, ad, Array.get(U32, tx, t))

def modem_isr.next(c: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match c:
    case True{}:
      modem_isr.load(U32.is_eq(S.d.head(s), S.d.tail(s)), s, tx, ubx, ad)
    case False{}:
      W{s, tx, ubx, ad}

# SIG_INTERRUPT4: the next bit on the modem's data line (start bit, 8 data
# bits, stop bit); the simulation hashes it
def modem_isr(+s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  +i = S.d.idx(s)
  +cur = S.d.cur(s)
  +data = Bool.and(U32.is_ne(i, 0), U32.is_lt(i, 9))
  +bit = Bool.pick(U32, U32.is_eq(i, 0), 0, Bool.pick(U32, data, U32.and(cur, 1), 1))
  +i2 = inc8(i)
  +s = S.d.set_idx(S.d.set_cur(s, Bool.pick(U32, data, U32.shr(cur), cur)), i2)
  +s = S.x.set_h_dl(s, hash(S.x.h_dl(s), bit))
  modem_isr.next(U32.is_ge(i2, 10), s, tx, ubx, ad)

# The ADC (adc.c) and the infrared sensors (infrared.c)
# -----------------------------------------------------

def buf_put.at(+sum: U32, +nh: U32, +v: U32, r: Array<U32> & U32) -> Buf:
  (vals, +old) = r
  Buf{u16(((sum - old : U32) + v : U32)), nh, vals}

# a new value in an averaging buffer (SIG_ADC's "if (buf)")
def buf_put(bf: Buf, +v: U32) -> Buf:
  Buf{+sum, +head, vals} = bf
  +nh = Bool.pick(U32, U32.is_ge((head + 1 : U32), 32), 0, (head + 1 : U32))
  buf_put.at(sum, nh, v, Array.swap(U32, vals, nh, v))

def adc_isr.buf(+ch: U32, +nc: U32, +v: U32, ir1: Buf, ir2: Buf, smp: Array<U32>) -> AdcB:
  match ch:
    case 1:
      AdcB{nc, buf_put(ir1, v), ir2, smp}
    case 2:
      AdcB{nc, ir1, buf_put(ir2, v), smp}
    case _:
      AdcB{nc, ir1, ir2, smp}

# SIG_ADC: the conversion v of channel ch
def adc_isr(+ch: U32, +v: U32, ir1: Buf, ir2: Buf, smp: Array<U32>) -> AdcB:
  +nc = Bool.pick(U32, U32.is_ge((ch + 1 : U32), 8), 0, (ch + 1 : U32))
  smp = smp[ch] <- v
  adc_isr.buf(ch, nc, v, ir1, ir2, smp)

# ir_update: roll and pitch from the two sensors' means
def ir_update(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  AdcB{ch, ir1, ir2, smp} = ad
  Buf{+s1, h1, v1} = ir1
  Buf{+s2, h2, v2} = ir2
  +x1 = (s1 / 32 : U32)
  +x2 = (s2 / 32 : U32)
  +roll = i16((((0 - x1 : U32) - x2 : U32) - S.i.roll_n(s) : U32))
  +pitch = i16(((x2 - x1 : U32) - S.i.pitch_n(s) : U32))
  W{S.i.set_pitch(S.i.set_roll(s, roll), pitch), tx, ubx, AdcB{ch, Buf{s1, h1, v1}, Buf{s2, h2, v2}, smp}}

# The GPS (gps_ubx.c)
# -------------------

# SIG_UART1_RECV with byte c: parse_ubx
def ubx_rx.st(+st: U32, +c: U32, +u: Ubx, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match st:
    case 0:
      W{S.set_u(s, Ubx.set_status(u, Bool.pick(U32, U32.is_eq(c, 181), 1, 0))), tx, ubx, ad}
    case 1:
      W{S.set_u(s, Bool.pick(Ubx, U32.is_eq(c, 98), Ubx.set_status(Ubx.set_ck_b(Ubx.set_ck_a(u, 0), 0), 2), Ubx.set_status(u, 0))), tx, ubx, ad}
    case 2:
      +busy = S.g.received(s)
      +s = S.g.set_ovrn(s, Bool.pick(U32, busy, inc8(S.g.ovrn(s)), S.g.ovrn(s)))
      W{S.set_u(s, Bool.pick(Ubx, busy, Ubx.set_status(u, 0), Ubx.set_status(Ubx.set_cls(u, c), 3))), tx, ubx, ad}
    case 3:
      W{S.set_u(s, Ubx.set_status(Ubx.set_mid(u, c), 4)), tx, ubx, ad}
    case 4:
      W{S.set_u(s, Ubx.set_status(Ubx.set_len(u, c), 5)), tx, ubx, ad}
    case 5:
      +u = Ubx.set_len(u, U32.or(Ubx.len(u), U32.shln(c, 8n)))
      W{S.set_u(s, Bool.pick(Ubx, U32.is_gt(Ubx.len(u), 255), Ubx.set_status(u, 0), Ubx.set_status(Ubx.set_idx(u, 0), 6))), tx, ubx, ad}
    case 6:
      +i = Ubx.idx(u)
      +u = Ubx.set_idx(u, inc8(i))
      W{S.set_u(s, Bool.pick(Ubx, U32.is_ge(Ubx.idx(u), Ubx.len(u)), Ubx.set_status(u, 7), u)), tx, ubx[i] <- c, ad}
    case 7:
      W{S.set_u(s, Ubx.set_status(u, Bool.pick(U32, U32.is_eq(c, Ubx.ck_a(u)), 8, 0))), tx, ubx, ad}
    case 8:
      +s = S.g.set_received(s, Bool.or(U32.is_eq(c, Ubx.ck_b(u)), S.g.received(s)))
      W{S.set_u(s, Ubx.set_status(u, 0)), tx, ubx, ad}
    case _:
      W{S.set_u(s, u), tx, ubx, ad}

def ubx_rx(w: W, +c: U32) -> W:
  W{+s, tx, ubx, ad} = w
  +u = S.u(s)
  +st = Ubx.status(u)
  +pre = U32.is_lt(st, 7)
  +ca = Bool.pick(U32, pre, u8((Ubx.ck_a(u) + c : U32)), Ubx.ck_a(u))
  +cb = Bool.pick(U32, pre, u8((Ubx.ck_b(u) + ca : U32)), Ubx.ck_b(u))
  ubx_rx.st(st, c, Ubx.set_ck_b(Ubx.set_ck_a(u, ca), cb), s, tx, ubx, ad)

# the little-endian 32-bit word at ubx_msg_buf + o
def rd32.d(+v: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (ubx, +x) = r
  (ubx, U32.or(v, U32.shln(x, 24n)))

def rd32.c(+o: U32, +v: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (ubx, +x) = r
  rd32.d(U32.or(v, U32.shln(x, 16n)), Array.get(U32, ubx, (o + 3 : U32)))

def rd32.b(+o: U32, +v: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (ubx, +x) = r
  rd32.c(o, U32.or(v, U32.shln(x, 8n)), Array.get(U32, ubx, (o + 2 : U32)))

def rd32.a(+o: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (ubx, +x) = r
  rd32.b(o, x, Array.get(U32, ubx, (o + 1 : U32)))

def rd32(ubx: Array<U32>, +o: U32) -> Array<U32> & U32:
  rd32.a(o, Array.get(U32, ubx, o))

# four words
def rd4.d(+v0: U32, +v1: U32, +v2: U32, r: Array<U32> & U32) -> Array<U32> & U32 & U32 & U32 & U32:
  (ubx, v3) = r
  (ubx, v0, v1, v2, v3)

def rd4.c(+v0: U32, +v1: U32, +o3: U32, r: Array<U32> & U32) -> Array<U32> & U32 & U32 & U32 & U32:
  (ubx, +v2) = r
  rd4.d(v0, v1, v2, rd32(ubx, o3))

def rd4.b(+v0: U32, +o2: U32, +o3: U32, r: Array<U32> & U32) -> Array<U32> & U32 & U32 & U32 & U32:
  (ubx, +v1) = r
  rd4.c(v0, v1, o3, rd32(ubx, o2))

def rd4.a(+o1: U32, +o2: U32, +o3: U32, r: Array<U32> & U32) -> Array<U32> & U32 & U32 & U32 & U32:
  (ubx, +v0) = r
  rd4.b(v0, o2, o3, rd32(ubx, o1))

def rd4(ubx: Array<U32>, +o0: U32, +o1: U32, +o2: U32, +o3: U32) -> Array<U32> & U32 & U32 & U32 & U32:
  rd4.a(o1, o2, o3, rd32(ubx, o0))

# parse_gps_msg: NAV-POSUTM (EAST, NORTH, ALT)
def gps_posutm(+s: S, tx: Array<U32>, ad: AdcB, r: Array<U32> & U32 & U32 & U32 & U32) -> W:
  (ubx, +e, +n, +a, _) = r
  +g = Gps.set_utm_n(Gps.set_utm_e(S.g(s), e), n)
  W{S.set_g(s, Gps.set_falt(g, (I32.to_f32(a) / 100.0 : F32))), tx, ubx, ad}

# NAV-STATUS (GPSfix)
def gps_status(+s: S, tx: Array<U32>, ad: AdcB, r: Array<U32> & U32) -> W:
  (ubx, +m) = r
  W{S.g.set_mode(s, m), tx, ubx, ad}

# NAV-VELNED (GSpeed, VEL_D, Heading, ITOW)
def gps_velned(+s: S, tx: Array<U32>, ad: AdcB, r: Array<U32> & U32 & U32 & U32 & U32) -> W:
  (ubx, sp, vd, hd, tw) = r
  +g = S.g(s)
  +g = Gps.set_fspeed(g, (U32.to_f32(sp) / 100.0 : F32))
  +g = Gps.set_fclimb(g, (I32.to_f32(vd) / F32.neg(100.0) : F32))
  +g = Gps.set_fcourse(g, (((I32.to_f32(hd) / 100000.0 : F32) / 180.0 : F32) * 3.1415927 : F32))
  +g = Gps.set_ftow(g, (U32.to_f32(tw) / 1000.0 : F32))
  +g = Gps.set_east(g, I32.to_f32((I32.div(Gps.utm_e(g), 100) - 605530 : U32)))
  +g = Gps.set_north(g, I32.to_f32((I32.div(Gps.utm_n(g), 100) - 5797350 : U32)))
  W{S.set_g(s, Gps.set_avail(g, True{})), tx, ubx, ad}

def gps_parse.id(+id: U32, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match id:
    case 8:
      gps_posutm(s, tx, ad, rd4(ubx, 4, 8, 12, 12))
    case 3:
      gps_status(s, tx, ad, Array.get(U32, ubx, 4))
    case 18:
      gps_velned(s, tx, ad, rd4(ubx, 20, 12, 24, 0))
    case _:
      W{s, tx, ubx, ad}

def gps_parse.cls(c: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match c:
    case True{}:
      gps_parse.id(S.u.mid(s), s, tx, ubx, ad)
    case False{}:
      W{s, tx, ubx, ad}

# parse_gps_msg
def gps_parse(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  gps_parse.cls(U32.is_eq(S.u.cls(s), 1), s, tx, ubx, ad)

# The SPI link to the fly-by-wire (spi.c, link_fbw.c)
# ---------------------------------------------------

def link_send.if(busy: Bool, +s: S) -> S:
  match busy:
    case True{}:
      S.l.set_spi_ovrn(s, inc8(S.l.spi_ovrn(s)))
    case False{}:
      +x = Msg.byte(S.tb(s), 0)
      +l = S.l(s)
      S.set_l(s, Link{0, 0, x, Link.complete(l), False{}, Link.nb_err(l), Link.fbw_nb_err(l), 1, Link.spi_ovrn(l), x})

# link_fbw_send: select the fly-by-wire and send to_fbw's first byte
def link_send(+s: S) -> S:
  link_send.if(U32.is_ne(S.l.slave(s), 0), s)

# SIG_SPI: link_fbw_on_spi_it (it only sets timer registers) or an error
def sig_spi(+s: S) -> S:
  S.ck.set_fatal(s, Bool.pick(U32, U32.is_eq(S.l.slave(s), 1), S.ck.fatal(s), inc8(S.ck.fatal(s))))

def link_oc1a.if(c: Bool, +idx: U32, +rx: U32, +s: S) -> S:
  match c:
    case True{}:
      +l = S.l(s)
      +l = Bool.pick(Link, U32.is_eq(rx, Link.xin(l)), Link.set_fbw_nb_err(Link.set_valid(l, True{}), Msg.nb_err(S.fb(s))), Link.set_nb_err(l, inc8(Link.nb_err(l))))
      S.set_l(s, Link.set_slave(Link.set_complete(l, True{}), 0))
    case False{}:
      +pay = U32.is_lt(idx, 22)
      +tmp = Msg.byte(S.tb(s), idx)
      +l = S.l(s)
      +l = Link.set_spdr(Link.set_xout(l, Bool.pick(U32, pay, U32.xor(Link.xout(l), tmp), Link.xout(l))), Bool.pick(U32, pay, tmp, Link.xout(l)))
      +l = Link.set_xin(l, U32.xor(Link.xin(l), rx))
      S.set_fb(S.set_l(s, l), Msg.put_byte(S.fb(s), (idx - 1 : U32), rx))

# SIG_OUTPUT_COMPARE1A: the byte rx the SPI shifted in; send the next one
def link_oc1a(+s: S, +rx: U32) -> S:
  +idx = inc8(S.l.idx(s))
  link_oc1a.if(U32.is_eq(idx, 23), idx, rx, S.l.set_idx(s, idx))

# The estimator (estimator.c)
# ---------------------------

# estimator_update_state_infrared
def est_infrared(+s: S) -> S:
  +r = Bool.pick(F32, U32.is_eq(S.mo.irm(s), 1), S.ll.rad_of_ir(s), S.i.rad_of_ir(s))
  +s = S.e.set_phi(s, (r * I32.to_f32(S.i.roll(s)) : F32))
  S.e.set_theta(s, (r * I32.to_f32(S.i.pitch(s)) : F32))

def ir_estim.dt(c: Bool, +dt: F32, +ll: Lls, +s: S) -> Lls:
  match c:
    case True{}:
      +phi = norm_pi((S.e.hdir(s) - Lls.last_hdir(ll) : F32))
      +phi = norm_pi((((phi / dt : F32) * 10.0 : F32) / 9.81 : F32))
      +ir = I32.to_f32(S.i.roll(s))
      +ll = Lls.set_rad(Lls.set_ir(ll, ir), phi)
      +ab = fabs(phi)
      +roll = S.i.roll(s)
      +ct = S.i.contrast(s)
      +inr = Bool.and(Bool.and(F32.is_lt(ab, 1.0), F32.is_gt(ab, 0.05)), Bool.and(I32.is_lt(I32.div((0 - ct : U32), 2), roll), I32.is_lt(roll, I32.div(ct, 2))))
      +sxy = ((phi * ir : F32) + (0.999 * Lls.sum_xy(ll) : F32) : F32)
      +sxx = ((ir * ir : F32) + (0.999 * Lls.sum_xx(ll) : F32) : F32)
      Bool.pick(Lls, inr, Lls.set_rad_of_ir(Lls.set_sum_xx(Lls.set_sum_xy(ll, sxy), sxx), (sxy / sxx : F32)), ll)
    case False{}:
      ll

def ir_estim.init(c: Bool, +ll: Lls, +s: S) -> Lls:
  match c:
    case True{}:
      +dt = (S.g.ftow(s) - Lls.last_t(ll) : F32)
      ir_estim.dt(F32.is_gt(dt, 0.1), dt, ll, s)
    case False{}:
      +c2 = I32.to_f32(S.i.contrast(s))
      +i2 = (c2 * c2 : F32)
      Lls.set_sum_xx(Lls.set_sum_xy(Lls.set_inited(ll, True{}), ((100.0 * Lls.rad_of_ir(ll) : F32) * i2 : F32)), (100.0 * i2 : F32))

# estimator_update_ir_estim
def ir_estim(+s: S) -> S:
  +ll = S.ll(s)
  +ll = ir_estim.init(Lls.inited(ll), ll, s)
  S.set_ll(s, Lls.set_last_t(Lls.set_last_hdir(ll, S.e.hdir(s)), S.g.ftow(s)))

def ir_estim.if(c: Bool, +s: S) -> S:
  match c:
    case True{}:
      ir_estim(s)
    case False{}:
      s

def est_gps.if(c: Bool, +s: S) -> S:
  match c:
    case True{}:
      +g = S.g(s)
      +e = S.e(s)
      +e : Est = Est{Gps.east(g), Gps.north(g), Gps.falt(g), Est.phi(e), Est.theta(e), Gps.fclimb(g), Gps.fspeed(g), Gps.fcourse(g), Est.ft(e), Est.t(e)}
      ir_estim.if(U32.is_ne(Est.ft(e), 0), S.set_e(s, e))
    case False{}:
      s

# estimator_update_state_gps
def est_gps(+s: S) -> S:
  est_gps.if(U32.is_eq(S.g.mode(s), 3), s)

# Navigation (nav.c and the flight plan, flight_plan.h's auto_nav)
# ---------------------------------------------------------------

# InitStage, NextStage, NextStageFrom, InitBlock, NextBlock, GotoBlock
def init_stage(+s: S) -> S:
  +n = S.n(s)
  S.set_n(s, Nav{Nav.block(n), Nav.stage(n), S.e.x(s), S.e.y(s), Nav.last_wp(n), 0, Nav.block_time(n), 0.0, Nav.qdr(n), Nav.carrot(n), Nav.carrot_x(n), Nav.carrot_y(n)})

def next_stage(+s: S) -> S:
  init_stage(S.n.set_stage(s, inc8(S.n.stage(s))))

def next_stage_from(+s: S, +wp: U32) -> S:
  next_stage(S.n.set_last_wp(s, wp))

def init_block(+s: S) -> S:
  init_stage(S.n.set_block_time(S.n.set_stage(s, 0), 0))

def next_block(+s: S) -> S:
  init_block(S.n.set_block(s, inc8(S.n.block(s))))

def goto_block(+s: S, +b: U32) -> S:
  init_block(S.n.set_block(s, b))

def dist2_home(+s: S) -> S:
  +px = (wp_x(0) - S.e.x(s) : F32)
  +py = (wp_y(0) - S.e.y(s) : F32)
  +d2 = ((px * px : F32) + (py * py : F32) : F32)
  S.no.set_too_far(S.no.set_d2home(s, d2), F32.is_gt(d2, (500.0 * 500.0 : F32)))

def fly_to_xy(+s: S, +x: F32, +y: F32) -> S:
  +c = ((PI() / 2.0 : F32) - pp_atan2((y - S.e.y(s) : F32), (x - S.e.x(s) : F32)) : F32)
  S.p.set_course(S.no.set_dy(S.no.set_dx(s, x), y), c)

# approaching(wp)'s updates (dist2_to_wp, carrot), then its result
def approach.upd(+s: S, +wp: U32) -> S:
  +px = (wp_x(wp) - S.e.x(s) : F32)
  +py = (wp_y(wp) - S.e.y(s) : F32)
  +c = (5.0 * S.e.hmod(s) : F32)
  S.n.set_carrot(S.no.set_d2wp(s, ((px * px : F32) + (py * py : F32) : F32)), Bool.pick(F32, F32.is_lt(c, 40.0), 40.0, c))

def approach.test(+s: S, +wp: U32) -> Bool:
  +px = (wp_x(wp) - S.e.x(s) : F32)
  +py = (wp_y(wp) - S.e.y(s) : F32)
  +c = S.n.carrot(s)
  +sp = (((wp_x(wp) - S.n.last_x(s) : F32) * px : F32) + ((wp_y(wp) - S.n.last_y(s) : F32) * py : F32) : F32)
  Bool.or(F32.is_lt(S.no.d2wp(s), (c * c : F32)), F32.is_lt(sp, 0.0))

def route_to(+s: S, +lw: U32, +wp: U32) -> S:
  +lx = wp_x(lw)
  +ly = wp_y(lw)
  +gx = (wp_x(wp) - lx : F32)
  +gy = (wp_y(wp) - ly : F32)
  +leg2 = ((gx * gx : F32) + (gy * gy : F32) : F32)
  +al = ((((S.e.x(s) - lx : F32) * gx : F32) + ((S.e.y(s) - ly : F32) * gy : F32) : F32) / leg2 : F32)
  +al = fmax(al, 0.0)
  +leg = pp_sqrt(leg2)
  +al = (al + fmax((S.n.carrot(s) / leg : F32), 0.0) : F32)
  +al = fmin(1.0, al)
  fly_to_xy(s, (lx + (al * gx : F32) : F32), (ly + (al * gy : F32) : F32))

# CircleXY(x, y, r) (Circle, Goto3D, nav_home)
def circle(+s: S, +x: F32, +y: F32, +r: F32) -> S:
  +al = pp_atan2((S.e.y(s) - y : F32), (S.e.x(s) - x : F32))
  +ac = (al + (5.0 / (F32.neg(r) * S.e.hmod(s) : F32) : F32) : F32)
  +s = fly_to_xy(s, (x + (pp_cos(ac) * r : F32) : F32), (y + (pp_sin(ac) * r : F32) : F32))
  S.n.set_qdr(s, norm_deg(((((PI() / 2.0 : F32) - ac : F32) / PI() : F32) * 180.0 : F32)))

# a stage's "auto_pitch = FALSE; nav_pitch = 0; vertical_mode =
# VERTICAL_MODE_AUTO_ALT; desired_altitude = a; pre_climb = 0."
def nav.alt(+s: S, +a: F32) -> S:
  +s = S.mo.set_vert(S.mo.set_auto_pitch(s, False{}), 3)
  S.p.set_pre_climb(S.no.set_alt(S.no.set_pitch(s, 0.0), a), 0.0)

def nav.go.if(c: Bool, +wp: U32, +s: S) -> S:
  match c:
    case True{}:
      next_stage_from(s, wp)
    case False{}:
      nav.alt(fly_to_xy(s, wp_x(wp), wp_y(wp)), WP_ALT())

# if (approaching(wp)) NextStageFrom(wp) else { fly_to(wp); ... }
def nav.go(+s: S, +wp: U32) -> S:
  +s = approach.upd(s, wp)
  nav.go.if(approach.test(s, wp), wp, s)

def nav.route.if(c: Bool, +wp: U32, +s: S) -> S:
  match c:
    case True{}:
      next_stage_from(s, wp)
    case False{}:
      nav.alt(route_to(s, S.n.last_wp(s), wp), WP_ALT())

# if (approaching(wp)) NextStageFrom(wp) else { route_to(last_wp, wp); ... }
def nav.route(+s: S, +wp: U32) -> S:
  +s = approach.upd(s, wp)
  nav.route.if(approach.test(s, wp), wp, s)

# block 0 (init): stage 2, the take-off: full gaz, pitch up
def nav.b0.s2.if(c: Bool, +s: S) -> S:
  match c:
    case True{}:
      next_stage(s)
    case False{}:
      +s = S.mo.set_vert(S.mo.set_auto_pitch(S.p.set_course(s, QFU_RAD()), False{}), 1)
      S.no.set_gaz(S.no.set_pitch(s, 0.15), trim_upprz((0.8 * 9600.0 : F32)))

def nav.b0.s2(+s: S) -> S:
  +s = S.n.set_stage(s, 2)
  nav.b0.s2.if(U32.is_gt(S.e.ft(s), 8), s)

# stage 3: climb to SECURITY_ALT
def nav.b0.s3.if(c: Bool, +s: S) -> S:
  match c:
    case True{}:
      next_stage(s)
    case False{}:
      +s = S.mo.set_vert(S.mo.set_auto_pitch(S.p.set_course(s, QFU_RAD()), False{}), 2)
      S.p.set_climb(S.no.set_pitch(s, 0.0), 8.0)

# stage 0 (and 1): wait for the take-off
def nav.b0.s0.if(c: Bool, +s: S) -> S:
  match c:
    case True{}:
      nav.b0.s2(s)
    case False{}:
      next_stage(s)

def nav.b0.s0(+s: S) -> S:
  +s = S.n.set_stage(s, 0)
  nav.b0.s0.if(U32.is_ne(S.e.ft(s), 0), s)

def nav.b0(+st: U32, +s: S) -> S:
  match st:
    case 0:
      nav.b0.s0(s)
    case 1:
      nav.b0.s0(s)
    case 2:
      nav.b0.s2(s)
    case 3:
      nav.b0.s3.if(F32.is_gt(S.e.z(s), 150.0), s)
    case 4:
      next_block(s)
    case _:
      s

# block 1 (two): waypoints 1 and 4; stage 3 jumps to while_3, which (without
# a "nav_stage = 0") goes on to stage 4 and the next block
def nav.b1(+st: U32, +s: S) -> S:
  match st:
    case 0:
      next_stage(s)
    case 1:
      nav.go(s, 1)
    case 2:
      nav.go(s, 4)
    case 3:
      next_stage(s)
    case 4:
      next_block(s)
    case _:
      s

# block 2 (height): the 8 shape, 6 1 2 3 4 5, forever
def nav.b2(+st: U32, +s: S) -> S:
  match st:
    case 0:
      next_stage(s)
    case 1:
      nav.go(s, 6)
    case 2:
      nav.go(s, 1)
    case 3:
      nav.route(s, 2)
    case 4:
      nav.go(s, 3)
    case 5:
      nav.go(s, 4)
    case 6:
      nav.route(s, 5)
    case 7:
      next_stage(S.n.set_stage(s, 0))
    case 8:
      next_block(s)
    case _:
      s

# block 3 (xyz): Goto3D(50), the sticks move the carrot in auto2
def goto3d.adj(c: Bool, +s: S) -> S:
  match c:
    case True{}:
      +fb = S.fb(s)
      +yaw = Msg.c3(fb)
      +cx = S.n.carrot_x(s)
      +cx = Bool.pick(F32, Bool.or(I32.is_gt(yaw, 480), I32.is_lt(yaw, (0 - 480 : U32))), fmax(fmin((cx + fop(yaw, 0.0, F32.neg(20.0)) : F32), 250.0), F32.neg(250.0)), cx)
      +pitch = Msg.c2(fb)
      +cy = S.n.carrot_y(s)
      +cy = Bool.pick(F32, Bool.or(I32.is_gt(pitch, 480), I32.is_lt(pitch, (0 - 480 : U32))), fmax(fmin((cy + fop(pitch, 0.0, F32.neg(20.0)) : F32), 250.0), F32.neg(250.0)), cy)
      +roll = Msg.c1(fb)
      +al = S.no.alt(s)
      +al = Bool.pick(F32, Bool.or(I32.is_gt(roll, 480), I32.is_lt(roll, (0 - 480 : U32))), fmin(fmax((al + fop(roll, 0.0, F32.neg(1.0)) : F32), 175.0), 275.0), al)
      S.no.set_alt(S.mo.set_vert(S.n.set_carrot_y(S.n.set_carrot_x(s, cx), cy), 3), al)
    case False{}:
      s

def goto3d(+s: S) -> S:
  +s = goto3d.adj(U32.is_eq(S.mo.pprz(s), 2), s)
  circle(s, S.n.carrot_x(s), S.n.carrot_y(s), 50.0)

def nav.b3(+st: U32, +s: S) -> S:
  match st:
    case 0:
      goto3d(s)
    case 1:
      next_block(s)
    case _:
      s

# block 4: circle around home
def nav.b4(+st: U32, +s: S) -> S:
  match st:
    case 0:
      circle(nav.alt(s, WP_ALT()), wp_x(0), wp_y(0), 150.0)
    case 1:
      next_block(s)
    case _:
      s

def nav.b5.if(c: Bool, +s: S) -> S:
  match c:
    case True{}:
      next_stage(s)
    case False{}:
      s

# block 5: circles around 1 and 4, each left when qdr is in (lo, hi)
def nav.b5.c(+s: S, +wp: U32, +lo: F32, +hi: F32) -> S:
  +s = circle(nav.alt(s, WP_ALT()), wp_x(wp), wp_y(wp), 100.0)
  +q = S.n.qdr(s)
  nav.b5.if(Bool.and(F32.is_lt(lo, q), F32.is_lt(q, hi)), s)

def nav.b5(+st: U32, +s: S) -> S:
  match st:
    case 0:
      next_stage(s)
    case 1:
      nav.b5.c(s, 1, 0.0, 10.0)
    case 2:
      nav.b5.c(s, 4, 180.0, 190.0)
    case 3:
      next_stage(S.n.set_stage(s, 0))
    case 4:
      next_block(s)
    case _:
      s

def nav.blk(+b: U32, +st: U32, +s: S) -> S:
  match b:
    case 1:
      nav.b1(st, s)
    case 2:
      nav.b2(st, s)
    case 3:
      nav.b3(st, s)
    case 4:
      nav.b4(st, s)
    case _:
      nav.b5(st, s)

# blocks 1 to 5: "if RcEvent1() { GotoBlock(next) }" first
def nav.ev(e: Bool, +b: U32, +nb: U32, +s: S) -> S:
  match e:
    case True{}:
      goto_block(S.ra.set_ev1(s, False{}), nb)
    case False{}:
      nav.blk(b, S.n.stage(s), s)

def auto_nav(+b: U32, +s: S) -> S:
  match b:
    case 0:
      nav.b0(S.n.stage(s), s)
    case 1:
      nav.ev(S.ra.ev1(s), 1, 2, s)
    case 2:
      nav.ev(S.ra.ev1(s), 2, 3, s)
    case 3:
      nav.ev(S.ra.ev1(s), 3, 4, s)
    case 4:
      nav.ev(S.ra.ev1(s), 4, 5, s)
    case 5:
      nav.ev(S.ra.ev1(s), 5, 1, s)
    case _:
      s

# nav_home: circle home at GROUND_ALT + 50
def nav_home(+s: S) -> S:
  +s = circle(s, wp_x(0), wp_y(0), 50.0)
  +s = S.mo.set_vert(S.no.set_pitch(s, 0.0), 3)
  +s = dist2_home(S.no.set_alt(s, (125.0 + 50.0 : F32)))
  S.no.set_d2wp(s, S.no.d2home(s))

def navigation.if(home: Bool, +s: S) -> S:
  match home:
    case True{}:
      nav_home(s)
    case False{}:
      +s = dist2_home(s)
      auto_nav(S.n.block(s), s)

# navigation_update
def navigation_update(+s: S) -> S:
  +s = S.mo.set_lat(s, 3)
  navigation.if(U32.is_eq(S.mo.pprz(s), 3), s)

# The controllers (pid.c)
# -----------------------

# roll_pitch_pid_run
def roll_pitch_pid(+s: S) -> S:
  +phi = S.e.phi(s)
  +s = S.p.set_aileron(s, trim_pprz((10000.0 * (phi - S.p.roll(s) : F32) : F32)))
  +por = S.p.pitch_of_roll(s)
  +s = S.p.set_pitch_of_roll(s, Bool.pick(F32, F32.is_lt(por, 0.0), 0.0, por))
  +err = F32.neg(((S.e.theta(s) - S.p.pitch(s) : F32) - (S.p.pitch_of_roll(s) * fabs(phi) : F32) : F32))
  S.p.set_elevator(s, trim_pprz((15000.0 * err : F32)))

# course_pid_run
def course_pid(+s: S) -> S:
  +err = norm_pi((S.e.hdir(s) - S.p.course(s) : F32))
  +r = (S.p.course_pgain(s) * err : F32)
  +m = S.p.max_roll(s)
  S.no.set_roll(s, Bool.pick(F32, F32.is_gt(r, m), m, Bool.pick(F32, F32.is_lt(r, F32.neg(m)), F32.neg(m), r)))

# altitude_pid_run
def altitude_pid(+s: S) -> S:
  +c = (S.p.pre_climb(s) + (F32.neg(0.025) * (S.e.z(s) - S.no.alt(s) : F32) : F32) : F32)
  +c = Bool.pick(F32, F32.is_lt(c, F32.neg(1.0)), F32.neg(1.0), c)
  S.p.set_climb(s, Bool.pick(F32, F32.is_gt(c, 1.0), 1.0, c))

def clamp100(+x: F32) -> F32:
  +x = Bool.pick(F32, F32.is_gt(x, 100.0), 100.0, x)
  Bool.pick(F32, F32.is_lt(x, F32.neg(100.0)), F32.neg(100.0), x)

def climb_pid.if(c: Bool, +err: F32, +s: S) -> S:
  match c:
    case True{}:
      +s = S.p.set_gaz(s, S.no.gaz(s))
      +dp = (F32.neg(0.1) * (err + (0.025 * S.p.climb_pitch_sum(s) : F32) : F32) : F32)
      +dp = Bool.pick(F32, F32.is_gt(dp, 0.35), 0.35, dp)
      +s = S.p.set_pitch(s, Bool.pick(F32, F32.is_lt(dp, F32.neg(0.35)), F32.neg(0.35), dp))
      S.p.set_climb_pitch_sum(s, clamp100((S.p.climb_pitch_sum(s) + err : F32)))
    case False{}:
      +dc = S.p.climb(s)
      +s = S.p.set_pitch_of_vz(s, Bool.pick(F32, F32.is_gt(dc, 0.0), (dc * 0.05 : F32), 0.0))
      +fgaz = (((F32.neg(0.03) * (err + (0.1 * S.p.climb_sum(s) : F32) : F32) : F32) + 0.31 : F32) + (0.2 * dc : F32) : F32)
      +s = S.p.set_climb_sum(s, clamp100((S.p.climb_sum(s) + err : F32)))
      +s = S.p.set_gaz(s, trim_upprz((fgaz * 9600.0 : F32)))
      S.p.set_pitch(s, (S.no.pitch(s) + S.p.pitch_of_vz(s) : F32))

# climb_pid_run
def climb_pid(+s: S) -> S:
  climb_pid.if(S.mo.auto_pitch(s), (S.e.zdot(s) - S.p.climb(s) : F32), s)

# The tasks (main.c)
# ------------------

def auto2_or_home(+s: S) -> Bool:
  U32.is_ge(S.mo.pprz(s), 2)

def course_pid.if(c: Bool, +s: S) -> S:
  match c:
    case True{}:
      course_pid(s)
    case False{}:
      s

def climb_pid.when(c: Bool, +s: S) -> S:
  match c:
    case True{}:
      climb_pid(s)
    case False{}:
      s

def course_run.if(c: Bool, +s: S) -> S:
  match c:
    case True{}:
      +s = course_pid.if(U32.is_ge(S.mo.lat(s), 3), s)
      S.p.set_roll(s, S.no.roll(s))
    case False{}:
      s

def altitude_control.if(c: Bool, +s: S) -> S:
  match c:
    case True{}:
      altitude_pid(s)
    case False{}:
      s

def climb_control.if(c: Bool, +s: S) -> S:
  match c:
    case True{}:
      +v = S.mo.vert(s)
      +s = climb_pid.when(U32.is_ge(v, 2), s)
      +s = S.p.set_gaz(s, Bool.pick(U32, U32.is_eq(v, 1), S.no.gaz(s), S.p.gaz(s)))
      S.p.set_gaz(s, Bool.pick(U32, Bool.or(S.ra.low_bat(s), Bool.and(U32.is_eq(S.e.ft(s), 0), Bool.not(S.ra.launch(s)))), 0, S.p.gaz(s)))
    case False{}:
      s

# course_run, altitude_control_task, climb_control_task
def control(+s: S) -> S:
  +s = course_run.if(auto2_or_home(s), s)
  +s = altitude_control.if(Bool.and(auto2_or_home(s), U32.is_eq(S.mo.vert(s), 3)), s)
  climb_control.if(auto2_or_home(s), s)

# stabilisation_task after ir_update, and the commands it puts in to_fbw
def stabilisation(+s: S) -> S:
  +s = roll_pitch_pid(est_infrared(s))
  +tb = S.tb(s)
  +tb = Msg.set_c2(Msg.set_c1(Msg.set_c0(tb, S.p.gaz(s)), S.p.aileron(s)), S.p.elevator(s))
  S.set_tb(s, Msg.set_c5(tb, trim_pprz(((9600.0 / 0.75 : F32) * F32.neg(S.e.phi(s)) : F32))))

# inflight_calib in auto1: the IR neutrals
def calib.a1(c: Bool, +mc: Bool, +s: S) -> S:
  match c:
    case True{}:
      +fb = S.fb(s)
      +ca = S.ca(s)
      +ca = Bool.pick(Cal, mc, Cal.set_s1_init(Cal.set_pn_init(ca, S.i.pitch_n(s)), Msg.c5(fb)), ca)
      +pn = i16((Cal.pn_init(ca) + I32.of_f32(((I32.to_f32((Msg.c5(fb) - Cal.s1_init(ca) : U32)) * 60.0 : F32) / 9600.0 : F32)) : U32))
      +s = S.rp.set_slider_1(S.i.set_pitch_n(s, pn), I32.to_f32(pn))
      +ca = Bool.pick(Cal, mc, Cal.set_s2_init(Cal.set_rn_init(ca, S.i.roll_n(s)), Msg.c6(fb)), ca)
      +rn = i16((Cal.rn_init(ca) + I32.of_f32(((I32.to_f32((Msg.c6(fb) - Cal.s2_init(ca) : U32)) * F32.neg(60.0) : F32) / 9600.0 : F32)) : U32))
      S.set_ca(S.rp.set_slider_2(S.i.set_roll_n(s, rn), I32.to_f32(rn)), ca)
    case False{}:
      s

# inflight_calib in auto2: course_pgain and max_roll
def calib.a2(c: Bool, +mc: Bool, +s: S) -> S:
  match c:
    case True{}:
      +fb = S.fb(s)
      +ca = S.ca(s)
      +ca = Bool.pick(Cal, mc, Cal.set_s1_init(Cal.set_cpg_init(ca, S.p.course_pgain(s)), Msg.c5(fb)), ca)
      +cpg = (Cal.cpg_init(ca) + ((I32.to_f32((Msg.c5(fb) - Cal.s1_init(ca) : U32)) * 0.1 : F32) / 9600.0 : F32) : F32)
      +s = S.rp.set_slider_1(S.p.set_course_pgain(s, cpg), cpg)
      +ca = Bool.pick(Cal, mc, Cal.set_s2_init(Cal.set_mr_init(ca, S.p.max_roll(s)), Msg.c6(fb)), ca)
      +mr = (Cal.mr_init(ca) + ((I32.to_f32((Msg.c6(fb) - Cal.s2_init(ca) : U32)) * F32.neg(0.2) : F32) / 9600.0 : F32) : F32)
      S.set_ca(S.rp.set_slider_2(S.p.set_max_roll(s, mr), mr), ca)
    case False{}:
      s

def inflight_calib(+s: S, +mc: Bool) -> S:
  +up = U32.is_eq(S.mo.cal(s), 2)
  +s = calib.a1(Bool.and(U32.is_eq(S.mo.pprz(s), 1), up), mc, s)
  calib.a2(Bool.and(U32.is_eq(S.mo.pprz(s), 2), up), mc, s)

# radio_control_task's "if (bit_is_set(from_fbw.status,
# AVERAGED_CHANNELS_SENT))": pprz_mode_update, ir_estim_mode_update,
# inflight_calib_mode_update, inflight_calib
def rc.avg(+s: S, +home: Bool, +pmc: Bool, +cmc: Bool, +nm: U32) -> S:
  +fb = S.fb(s)
  +s = S.ra.set_ev1(s, Bool.and(Bool.not(home), S.ra.ev1(s)))
  +s = S.mo.set_pprz(s, Bool.pick(U32, pmc, nm, S.mo.pprz(s)))
  +s = S.mo.set_cal(S.mo.set_irm(s, irm_of_pulse(Msg.c7(fb))), calib_of_pulse(Msg.c8(fb)))
  inflight_calib(s, Bool.or(cmc, pmc))

def rc.avg.if(c: Bool, +s: S, +home: Bool, +pmc: Bool, +cmc: Bool, +nm: U32) -> S:
  match c:
    case True{}:
      rc.avg(s, home, pmc, cmc, nm)
    case False{}:
      s

# EventUpdate's counter and event
def ev_cpt(+c: Bool, +cpt: U32) -> U32:
  Bool.pick(U32, c, Bool.pick(U32, U32.is_lt(cpt, 20), (cpt + 1 : U32), cpt), 0)

def ev_flag(+c: Bool, +cpt: U32, +ev: Bool) -> Bool:
  Bool.pick(Bool, c, Bool.or(ev, U32.is_eq(cpt, 19)), False{})

# events_update: GAIN1 held up (event 1) or down (event 2)
def events_update(+s: S) -> S:
  +none = U32.is_eq(S.mo.cal(s), 0)
  +g1 = Msg.c5(S.fb(s))
  +c1 = Bool.and(none, I32.is_gt(g1, 7200))
  +c2 = Bool.and(none, I32.is_lt(g1, (0 - 7200 : U32)))
  +ra = S.ra(s)
  +ra = Radio.set_ev1(Radio.set_ev1_cpt(ra, ev_cpt(c1, Radio.ev1_cpt(ra))), ev_flag(c1, Radio.ev1_cpt(ra), Radio.ev1(ra)))
  +ra = Radio.set_ev2(Radio.set_ev2_cpt(ra, ev_cpt(c2, Radio.ev2_cpt(ra))), ev_flag(c2, Radio.ev2_cpt(ra), Radio.ev2(ra)))
  S.set_ra(s, ra)

# ground_calibrate: with the stick pushed, the IR contrast gives the gain
def ground_cal.push(c: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match c:
    case True{}:
      +ct = i16((0 - S.i.pitch(s) : U32))
      +r = (0.75 / I32.to_f32(ct) : F32)
      +s = S.ll.set_rad_of_ir(S.i.set_rad_of_ir(S.i.set_contrast(s, ct), r), r)
      w = dl(S.ra.set_calib_status(s, 2), tx, ubx, ad, 5)
      dl.w(w, 3)
    case False{}:
      W{s, tx, ubx, ad}

def ground_cal(+cs: U32, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match cs:
    case 0:
      +go = Bool.and(U32.is_lt(S.ck.cputime(s), 10), U32.is_eq(S.mo.pprz(s), 1))
      dl.if(go, S.ra.set_calib_status(s, Bool.pick(U32, go, 1, S.ra.calib_status(s))), tx, ubx, ad, 2)
    case 1:
      ground_cal.push(stick_pushed(Msg.c1(S.fb(s))), s, tx, ubx, ad)
    case _:
      W{s, tx, ubx, ad}

def radio.launch(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  +go = Bool.and(U32.is_eq(S.mo.pprz(s), 2), I32.is_gt(Msg.c0(S.fb(s)), i16(I32.of_f32((9600.0 * 0.9 : F32)))))
  W{S.ra.set_launch(s, Bool.or(go, S.ra.launch(s))), tx, ubx, ad}

def radio.ground(c: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match c:
    case True{}:
      radio.launch(ground_cal(S.ra.calib_status(s), s, tx, ubx, ad))
    case False{}:
      W{s, tx, ubx, ad}

# radio_control_task after the PPRZ_MODE message
def radio.post(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  +fb = S.fb(s)
  +pp = S.mo.pprz(s)
  +a1 = U32.is_eq(pp, 1)
  +s = S.p.set_roll(s, Bool.pick(F32, a1, fop(Msg.c1(fb), 0.0, F32.neg(0.6)), S.p.roll(s)))
  +s = S.p.set_pitch(s, Bool.pick(F32, a1, fop(Msg.c2(fb), 0.0, 0.5), S.p.pitch(s)))
  +s = S.p.set_gaz(s, Bool.pick(U32, U32.is_le(pp, 1), Msg.c0(fb), S.p.gaz(s)))
  +s = events_update(S.ra.set_vsupply(S.ra.set_mcu1_ppm_cpt(s, Msg.ppm_cpt(fb)), Msg.vsupply(fb)))
  radio.ground(U32.is_eq(S.e.ft(s), 0), s, tx, ubx, ad)

def radio.if(c: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match c:
    case True{}:
      +fb = S.fb(s)
      +s = S.set_tb(s, Msg.set_status(Msg.set_c3(S.tb(s), Msg.c3(fb)), 0))
      +lost = Bool.or(Bool.and(U32.is_ne(U32.and(Msg.status(fb), 2), 0), U32.is_le(S.mo.pprz(s), 1)), S.no.too_far(s))
      +s = S.mo.set_pprz(s, Bool.pick(U32, lost, 3, S.mo.pprz(s)))
      +avg = U32.is_ne(U32.and(Msg.status(fb), 4), 0)
      +pp = S.mo.pprz(s)
      +home = U32.is_eq(pp, 3)
      +nm = mode_of_pulse(Msg.c4(fb))
      +pmc = Bool.and(Bool.or(Bool.not(home), S.ra.ev1(s)), U32.is_ne(pp, nm))
      +irc = U32.is_ne(S.mo.irm(s), irm_of_pulse(Msg.c7(fb)))
      +cmc = U32.is_ne(S.mo.cal(s), calib_of_pulse(Msg.c8(fb)))
      +s = rc.avg.if(avg, s, home, pmc, cmc, nm)
      +ms = S.ra.mcu1_status(s)
      +ns = Msg.status(fb)
      +mcc = Bool.and(U32.is_ne(ms, ns), U32.is_ne(U32.and(ms, 3), U32.and(ns, 3)))
      +s = S.ra.set_mcu1_status(s, ns)
      +mc = Bool.or(Bool.or(lost, mcc), Bool.and(avg, Bool.or(pmc, Bool.or(irc, cmc))))
      radio.post(dl.if(mc, s, tx, ubx, ad, 11))
    case False{}:
      W{s, tx, ubx, ad}

def radio.task(c: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match c:
    case True{}:
      +s = S.l.set_complete(s, False{})
      radio.if(S.l.valid(s), s, tx, ubx, ad)
    case False{}:
      W{s, tx, ubx, ad}

# "if (link_fbw_receive_complete) { ...; radio_control_task(); }"
def radio_task(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  radio.task(S.l.complete(s), s, tx, ubx, ad)

def W.est_gps(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  W{est_gps(s), tx, ubx, ad}

# send_gps_pos
def gps.pos(c: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match c:
    case True{}:
      W.est_gps(dl(s, tx, ubx, ad, 8))
    case False{}:
      W{s, tx, ubx, ad}

def send_gps_pos(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  +s = S.g.set_received(s, False{})
  gps.pos(S.g.avail(s), s, tx, ubx, ad)

def send_radir(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  dl.if(S.g.avail(s), s, tx, ubx, ad, 5)

def takeoff.if(c: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match c:
    case True{}:
      +go = Bool.and(U32.is_eq(S.e.ft(s), 0), F32.is_gt(S.e.hmod(s), 5.0))
      +s = S.ra.set_launch(S.e.set_ft(s, Bool.pick(U32, go, 1, S.e.ft(s))), Bool.or(go, S.ra.launch(s)))
      dl.if(go, S.g.set_avail(s, False{}), tx, ubx, ad, 4)
    case False{}:
      W{s, tx, ubx, ad}

def send_takeoff(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  takeoff.if(S.g.avail(s), s, tx, ubx, ad)

def gps.task(c: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match c:
    case True{}:
      w = gps_parse(W{s, tx, ubx, ad})
      w = send_gps_pos(w)
      w = send_radir(w)
      send_takeoff(w)
    case False{}:
      W{s, tx, ubx, ad}

# "if (gps_msg_received)": receive_gps_data_task
def gps_task(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  gps.task(S.g.received(s), s, tx, ubx, ad)

# The reporting task (main.c's send_ functions)
# ---------------------------------------------

def boot.if(c: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match c:
    case True{}:
      w = dl(S.rp.set_boot(s, False{}), tx, ubx, ad, 1)
      dl.w(w, 5)
    case False{}:
      W{s, tx, ubx, ad}

def send_boot(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  boot.if(S.rp.boot(s), s, tx, ubx, ad)

def attitude.if(boot: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match boot:
    case True{}:
      W{s, tx, ubx, ad}
    case False{}:
      +c = inc8(S.rp.count(s))
      +c = Bool.pick(U32, U32.is_eq(c, 250), 0, c)
      dl.if(U32.is_eq((c % 5 : U32), 0), S.rp.set_count(s, c), tx, ubx, ad, 6)

def send_attitude(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  attitude.if(S.rp.boot(s), s, tx, ubx, ad)

# "if (!boot) { if (count % m == r) <send id> }"
def send_at(w: W, +m: U32, +r: U32, +id: U32) -> W:
  W{+s, tx, ubx, ad} = w
  dl.if(Bool.and(Bool.not(S.rp.boot(s)), U32.is_eq((S.rp.count(s) % m : U32), r)), s, tx, ubx, ad, id)

def send_settings(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  +c = Bool.and(Bool.not(S.rp.boot(s)), U32.is_eq((S.rp.count(s) % 5 : U32), 2))
  dl.if(Bool.and(c, U32.is_ne(S.mo.cal(s), 0)), s, tx, ubx, ad, 17)

def reporting(w: W) -> W:
  w = send_boot(w)
  w = send_attitude(w)
  w = send_at(w, 5, 1, 7)
  w = send_settings(w)
  w = send_at(w, 10, 3, 18)
  w = send_at(w, 20, 8, 12)
  w = send_at(w, 20, 18, 14)
  w = send_at(w, 50, 9, 11)
  w = send_at(w, 50, 29, 13)
  send_at(w, 100, 49, 9)

# periodic_task
# -------------

def wrap(+x: U32, +n: U32) -> U32:
  Bool.pick(U32, U32.is_ge((x + 1 : U32), n), 0, (x + 1 : U32))

def clock.sec(c: Bool, +s: S) -> S:
  match c:
    case True{}:
      +ft = S.e.ft(s)
      +s = S.e.set_ft(s, Bool.pick(U32, U32.is_ne(ft, 0), u16((ft + 1 : U32)), ft))
      +s = S.ck.set_cputime(s, u16((S.ck.cputime(s) + 1 : U32)))
      +s = S.n.set_stage_ds(s, I32.to_f32(i16(I32.of_f32((S.n.stage_ds(s) + 0.5 : F32)))))
      +s = S.n.set_block_time(S.n.set_stage_time(s, u16((S.n.stage_time(s) + 1 : U32))), u16((S.n.block_time(s) + 1 : U32)))
      +t = Bool.pick(U32, U32.is_lt(S.ra.vsupply(s), 93), inc8(S.ra.bat_t(s)), 0)
      S.ra.set_low_bat(S.ra.set_bat_t(s, t), Bool.or(S.ra.low_bat(s), U32.is_ge(t, 5)))
    case False{}:
      s

# estimator_t, the 20, 10, 4 and 1 Hz counters, the stage and block times
def clock(+s: S) -> S:
  +s = S.e.set_t(s, (S.e.t(s) + PERIOD() : F32))
  +ck = S.ck(s)
  +h10 = wrap(Clk.hz10(ck), 6)
  +h1 = wrap(Clk.hz1(ck), 61)
  +s = S.set_ck(s, Clk{wrap(Clk.hz20(ck), 3), h10, wrap(Clk.hz4(ck), 15), h1, Clk.cputime(ck), Clk.fatal(ck)})
  +s = S.n.set_stage_ds(s, Bool.pick(F32, U32.is_eq(h10, 0), (S.n.stage_ds(s) + 0.1 : F32), S.n.stage_ds(s)))
  clock.sec(U32.is_eq(h1, 0), s)

def W.control(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  W{control(s), tx, ubx, ad}

# the 4 Hz tasks: navigation_update, send_nav_values, course_run,
# altitude_control_task, climb_control_task
def periodic.nav(c: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match c:
    case True{}:
      W.control(dl(navigation_update(s), tx, ubx, ad, 10))
    case False{}:
      W{s, tx, ubx, ad}

def report.if(c: Bool, w: W) -> W:
  match c:
    case True{}:
      reporting(w)
    case False{}:
      w

def report.odd(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  +o = inc8(S.rp.odd(s))
  report.if(U32.is_ne(U32.and(o, 1), 0), W{S.rp.set_odd(s, o), tx, ubx, ad})

# stabilisation_task, then link_fbw_send
def W.stab(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  W{link_send(stabilisation(s)), tx, ubx, ad}

def stab.send(w: W) -> W:
  W.stab(ir_update(w))

def periodic.fast(+h: U32, w: W) -> W:
  match h:
    case 0:
      w
    case 1:
      report.odd(w)
    case 2:
      stab.send(w)
    case _:
      W{+s, tx, ubx, ad} = w
      W{S.ck.set_fatal(s, inc8(S.ck.fatal(s))), tx, ubx, ad}

def periodic_task(w: W) -> W:
  W{+s, tx, ubx, ad} = w
  +s = clock(s)
  +h20 = S.ck.hz20(s)
  periodic.fast(h20, periodic.nav(U32.is_eq(S.ck.hz4(s), 0), s, tx, ubx, ad))

# one pass of mainloop.c's loop (timer_periodic is true once per tick)
def ap_loop(w: W) -> W:
  w = periodic_task(w)
  w = gps_task(w)
  radio_task(w)

# The simulation (as the driver's)
# --------------------------------

# a triangle wave: 0 up to p and back, period 2p
def tri(+k: U32, +p: U32) -> U32:
  +m = (k % (2 * p : U32) : U32)
  Bool.pick(U32, U32.is_lt(m, p), m, ((2 * p : U32) - m : U32))

# the ADC: one sweep of the 8 channels; IR1 and IR2 move
def adc_value(+k: U32, +ch: U32) -> U32:
  Bool.pick(U32, U32.is_eq(ch, 1), (445 + tri(k, 40) : U32), Bool.pick(U32, U32.is_eq(ch, 2), (420 + tri((k + 23 : U32), 32) : U32), (300 + (37 * ch : U32) : U32)))

def sim_adc.one(ad: AdcB, +k: U32) -> AdcB:
  AdcB{+ch, ir1, ir2, smp} = ad
  adc_isr(ch, adc_value(k, ch), ir1, ir2, smp)

def sim_adc(c: Nat, +k: U32, ad: AdcB) -> AdcB:
  match c:
    case 0n:
      ad
    case 1n+p:
      sim_adc(p, k, sim_adc.one(ad, k))

def W.adc(w: W, +k: U32) -> W:
  W{s, tx, ubx, ad} = w
  W{s, tx, ubx, sim_adc(8n, k, ad)}

# the GPS: a 4 Hz sample g every 15 ticks, sent as POSUTM, STATUS and VELNED
# on its first 3 ticks; the aircraft waits at home for 40 samples, then
# flies a circle of radius 260 m (an integer Minsky circle, 1/64 rad per
# sample, centre 260 m west of home) climbing 0.5 m per sample for 150
# samples, then 10 m up and down every 80 samples
def itow(+gs: U32) -> U32:
  (100000 + (250 * gs : U32) : U32)

def ubx_body(+ty: U32, +gs: U32, +up: U32, +gx: U32, +gy: U32, +hdg: U32) -> List<U32>:
  match ty:
    case 0:
      +alt = Bool.pick(U32, I32.is_neg(up), 12500, Bool.pick(U32, I32.is_lt(up, 150), (12500 + (50 * up : U32) : U32), (20000 + (25 * (tri(up, 80) - 40 : U32) : U32) : U32)))
      Con{1, Con{8, Con{18, Con{0, by4(itow(gs), by4(((60553000 + gx : U32) - 26000 : U32), by4((579735000 + gy : U32), by4(alt, [32, 0]))))}}}}
    case 1:
      Con{1, Con{3, Con{16, Con{0, by4(itow(gs), Con{Bool.pick(U32, U32.is_lt(gs, 4), 2, 3), Con{13, Con{0, Con{0, by4(30000, by4(itow(gs), Nil{}))}}}})}}}}
    case _:
      +fly = Bool.not(I32.is_neg(up))
      +vd = Bool.pick(U32, Bool.and(fly, I32.is_lt(up, 150)), (0 - 200 : U32), 0)
      +sp = Bool.pick(U32, fly, 1625, 0)
      Con{1, Con{18, Con{36, Con{0, by4(itow(gs), by4(0, by4(0, by4(vd, by4(sp, by4(sp, by4(Bool.pick(U32, fly, hdg, 0), by4(50, by4(100, Nil{})))))))))}}}}

# the UBX checksum over class, id, length and payload: ck_a, or ck_b
def ubx_ck(bs: List<U32>, +a: U32, +b: U32, +want_a: Bool) -> U32:
  match bs:
    case Nil{}:
      Bool.pick(U32, want_a, a, b)
    case Con{x, rest}:
      +a2 = u8((a + x : U32))
      ubx_ck(rest, a2, u8((b + a2 : U32)), want_a)

def ubx_feed(bs: List<U32>, w: W) -> W:
  match bs:
    case Nil{}:
      w
    case Con{c, rest}:
      ubx_feed(rest, ubx_rx(w, c))

def sim_gps.if(c: Bool, +k: U32, w: W) -> W:
  match c:
    case True{}:
      W{+s, tx, ubx, ad} = w
      +gs = (k / 15 : U32)
      +ty = (k % 15 : U32)
      +up = (gs - 40 : U32)
      +x = S.x(s)
      +fly = Bool.and(U32.is_eq(ty, 0), I32.is_gt(up, 0))
      +gx = Bool.pick(U32, fly, (Sim.gx(x) - I32.asr(Sim.gy(x), 6n) : U32), Sim.gx(x))
      +gy = Bool.pick(U32, fly, (Sim.gy(x) + I32.asr(gx, 6n) : U32), Sim.gy(x))
      +hdg = Bool.pick(U32, fly, (((Sim.ghdg(x) + 36000000 : U32) - 89525 : U32) % 36000000 : U32), Sim.ghdg(x))
      +b = ubx_ck(ubx_body(ty, gs, up, gx, gy, hdg), 0, 0, False{})
      +b = Bool.pick(U32, Bool.and(U32.is_eq(ty, 1), U32.is_eq((gs % 53 : U32), 52)), U32.xor(b, 85), b)
      w = ubx_feed([181, 98], W{S.set_x(s, Sim.set_ghdg(Sim.set_gy(Sim.set_gx(x, gx), gy), hdg)), tx, ubx, ad})
      w = ubx_feed(ubx_body(ty, gs, up, gx, gy, hdg), w)
      ubx_feed([ubx_ck(ubx_body(ty, gs, up, gx, gy, hdg), 0, 0, True{}), b], w)
    case False{}:
      w

def sim_gps(w: W, +k: U32) -> W:
  sim_gps.if(U32.is_le((k % 15 : U32), 2), k, w)

# the fly-by-wire side of the SPI link: a frame of radio channels from a
# pilot's script (manual, then auto1 with the ground calibration, then auto2
# with a take-off; in flight, auto1 for 1024 of every 8192 ticks with the
# in-flight calibration on, and the GAIN1 stick pushed for 100 of every 1024
# ticks)
def fbw_list(+thr: U32, +roll: U32, +pitch: U32, +yaw: U32, +mode: U32, +g1: U32, +g2: U32, +lls: U32, +cal: U32, t: List<U32>) -> List<U32>:
  by2(thr, by2(roll, by2(pitch, by2(yaw, by2(mode, by2(g1, by2(g2, by2(lls, by2(cal, t)))))))))

def xor_all(bs: List<U32>, +x: U32) -> U32:
  match bs:
    case Nil{}:
      x
    case Con{b, rest}:
      xor_all(rest, U32.xor(x, b))

def fbw_frame(+k: U32, +f: U32) -> List<U32>:
  +cyc = (k % 8192 : U32)
  +thr = Bool.pick(U32, U32.is_lt(k, 300), 0, Bool.pick(U32, U32.is_lt(k, 600), 4800, 9600))
  +roll = Bool.pick(U32, Bool.and(U32.is_ge(k, 450), U32.is_lt(k, 480)), (0 - 9600 : U32), ((tri(k, 256) - 128 : U32) * 10 : U32))
  +pitch = ((tri((k + 100 : U32), 320) - 160 : U32) * 6 : U32)
  +yaw = ((tri((k + 50 : U32), 200) - 100 : U32) * 9 : U32)
  +mode = Bool.pick(U32, U32.is_lt(k, 300), (0 - 9600 : U32), Bool.pick(U32, Bool.or(U32.is_lt(k, 600), U32.is_lt(cyc, 1024)), 0, 9600))
  +g1 = Bool.pick(U32, Bool.and(U32.is_ge(k, 1200), U32.is_lt((k % 1024 : U32), 100)), 9600, 0)
  +g2 = ((tri(k, 1000) * 4 : U32) - 2000 : U32)
  +lls = Bool.pick(U32, U32.is_lt((k % 16384 : U32), 12000), 9600, (0 - 9600 : U32))
  +cal = Bool.pick(U32, Bool.and(U32.is_ge(k, 600), Bool.and(U32.is_ge(cyc, 200), U32.is_lt(cyc, 800))), (0 - 9600 : U32), 0)
  +b18 = (40 + U32.and(f, 3) : U32)
  +b19 = U32.or(1, Bool.pick(U32, U32.is_eq((f % 5 : U32), 0), 4, 0))
  +b20 = U32.and(U32.shrn(f, 7n), 255)
  +b21 = (100 + (U32.shrn(k, 12n) % 20 : U32) : U32)
  +x = xor_all(fbw_list(thr, roll, pitch, yaw, mode, g1, g2, lls, cal, [b18, b19, b20, b21]), 0)
  fbw_list(thr, roll, pitch, yaw, mode, g1, g2, lls, cal, [b18, b19, b20, b21, Bool.pick(U32, U32.is_eq((f % 97 : U32), 96), U32.xor(x, 255), x)])

# per byte: SIG_SPI, SIG_OUTPUT_COMPARE1A, and the next byte sent is hashed
def spi_bytes(bs: List<U32>, +i: U32, +s: S) -> S:
  match bs:
    case Nil{}:
      s
    case Con{b, rest}:
      +s = link_oc1a(sig_spi(s), b)
      +s = S.x.set_h_spi(s, Bool.pick(U32, U32.is_lt(i, 22), hash(S.x.h_spi(s), S.l.spdr(s)), S.x.h_spi(s)))
      spi_bytes(rest, (i + 1 : U32), s)

def sim_spi.if(c: Bool, +k: U32, +s: S) -> S:
  match c:
    case True{}:
      +x = S.x(s)
      +f = Sim.frames(x)
      +s = S.set_x(s, Sim.set_h_spi(Sim.set_frames(x, (f + 1 : U32)), hash(Sim.h_spi(x), S.l.spdr(s))))
      spi_bytes(fbw_frame(k, f), 0, s)
    case False{}:
      s

# the SPI exchange link_fbw_send started
def W.spi(w: W, +k: U32) -> W:
  W{+s, tx, ubx, ad} = w
  W{sim_spi.if(U32.is_eq(S.l.slave(s), 1), k, s), tx, ubx, ad}

def modem.bit(on: Bool, +s: S, tx: Array<U32>, ubx: Array<U32>, ad: AdcB) -> W:
  match on:
    case True{}:
      modem_isr(s, tx, ubx, ad)
    case False{}:
      W{s, tx, ubx, ad}

# the modem clock: 80 bits per tick (4800 baud) while its interrupt is on
def sim_modem(c: Nat, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+p:
      W{+s, tx, ubx, ad} = w
      sim_modem(p, modem.bit(S.d.on(s), s, tx, ubx, ad))

def tick(w: W, +k: U32) -> W:
  w = W.adc(w, k)
  w = sim_gps(w, k)
  w = ap_loop(w)
  w = W.spi(w, k)
  sim_modem(80n, w)

def ticks(c: Nat, +k: U32, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+p:
      ticks(p, (k + 1 : U32), tick(w, k))

# the state after ap_init (the init functions; the wait for 30 timer periods
# changes nothing else)
def init_s() -> S:
  +r = (0.75 / 200.0 : F32)
  S{Modes{0, 0, 0, 1, 0, False{}},
    Box{Radio{False{}, False{}, 0, 0, 0, 0, 0, False{}, False{}, 0, 0}},
    Box{Rep{True{}, 0, 0, 0.0, 0.0}},
    Clk{0, 0, 0, 0, 0, 0},
    Box{Cal{0, 0, 0, 0, 0.0, 0.0}},
    Est{0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0, 0.0},
    Box{Lls{r, 0.0, 0.0, 0.0, 0.0, False{}, 0.0, 0.0}},
    Box{Nav{0, 0, 0.0, 0.0, 0, 0, 0, 0.0, 0.0, 0.0, 0.0, 0.0}},
    Box{Navo{(125.0 + 50.0 : F32), 0.0, 0.0, 0, 0.0, 0.0, 0.0, 0.0, False{}}},
    Box{Pid{0.0, 0.0, 0, 0, 0, 0.0, 0.0, F32.neg(0.2), 0.0, 0.35, 0.0, 0.0, 0.0, 0.0}},
    Box{Gps{0.0, 0.0, 0.0, 0.0, 0.0, 0, 0, 0.0, 0.0, 0, False{}, False{}, 0}},
    Ubx{0, 0, 0, 0, 0, 0, 0},
    Box{Ir{0, 0, 200, (0 - 915 : U32), 110, r}},
    Link{0, 0, 0, False{}, False{}, 0, 0, 0, 0, 0},
    Modem{0, 0, 0, 0, 0, False{}},
    Sim{26000, 0, 0, 0, 0, 0},
    Box{Msg{0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}},
    Box{Msg{0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}}}

def show(w: W) -> String:
  W{+s, tx, ubx, ad} = w
  "downlink " ++ U32.show(S.x.h_dl(s)) ++ " spi " ++ U32.show(S.x.h_spi(s))

def run(+n: Nat) -> String:
  ad : AdcB = AdcB{0, Buf{0, 0, Array.new(U32, 5n, 0)}, Buf{0, 0, Array.new(U32, 5n, 0)}, Array.new(U32, 3n, 0)}
  w : W = W{init_s(), Array.new(U32, 8n, 0), Array.new(U32, 8n, 0), ad}
  "runs " ++ Nat.show(n) ++ " " ++ show(ticks(n, 0, w))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(350000n, List.length(&1, String, args))))
