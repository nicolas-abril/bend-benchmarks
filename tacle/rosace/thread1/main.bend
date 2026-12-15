# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's rosace thread 1 (tacle/tacle-bench @ c6a0d73e47,
# bench/parallel/rosace/thread1/: ros_th1.c, common.c, assemblage.c,
# assemblage_includes.c, io.c; ONERA's ROSACE case study as Prelude /
# SchedMCore generate it); deviations in tacle/README.md.
# Licence: LGPL-2.1-or-later, as rosace is (LICENSES/LGPL-2.1; its notice is
# kept in tacle/reference/rosace/thread1/*.c): Copyright (C) 2009-2011, ONERA,
# Toulouse, FRANCE - LIFL, Lille, FRANCE. This port is free software; you can
# redistribute it and/or modify it under the terms of the GNU Lesser General
# Public License as published by the Free Software Foundation; either version
# 2.1 of the License, or (at your option) any later version. It is distributed
# in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even
# the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
#
# rosace thread 1: the first of the five threads of ROSACE's flight
# controller, alone, over a 60,000-step (300 s at 200 Hz) simulation: every
# step the engine (a first-order thrust model, 200 Hz), every 2 steps the
# vertical-speed filter (a second-order Butterworth filter, 100 Hz), every 20
# the airspeed command input (10 Hz), every 4 the airspeed controller (a PI
# controller giving the throttle command, 50 Hz) and its actuator output,
# then the output record copy. The tasks talk through the double and triple
# buffers of Prelude's protocol (write cells, read cells, a write on every
# other instance). Alone, nothing writes the aircraft's outputs (thread 2
# does), so the filter filters 0.0 and the controller sees Va_f = 0: the
# throttle command ramps with the controller's integral and the engine
# follows it. In float: TACLeBench's double is F32 here (see the README).
# Run k (0, 1, ..) is a fresh simulation with the airspeed command
# Va_c = 0.25 * k (TACLeBench's 0 in run 0). Prints the run count and a hash,
# h = h * 31 + (IEEE bits), of every actuator output (15,000 a run) and, at
# the end of each run, of what the thread hands to the others. RUNS is 4,096
# times the number of command-line words (1 with no arguments).

import Base

# Floats from their bits (C: SET_FLOAT_WORD)
def F32.of_bits(u: U32) -> F32:
  U32{w} = u
  F32{w}

# Buffers
# -------

# assemblage.c's 2- and 3-cell communication buffers (C: double x[2], x[3])
type B2 is Data:
  B2{c0: F32, c1: F32}

type B3 is Data:
  B3{c0: F32, c1: F32, c2: F32}

# buf[i], for a buffer given by its cells
def B2.at(+i: U32, +c0: F32, +c1: F32) -> F32:
  Bool.pick(F32, U32.is_eq(i, 0), c0, c1)

# buf[i] = v
def B2.set(b: B2, +i: U32, +v: F32) -> B2:
  B2{+c0, +c1} = b
  B2{Bool.pick(F32, U32.is_eq(i, 0), v, c0), Bool.pick(F32, U32.is_eq(i, 1), v, c1)}

# if (c) buf[i] = v
def B2.put(c: Bool, b: B2, +i: U32, +v: F32) -> B2:
  match c:
    case True{}:
      B2.set(b, i, v)
    case False{}:
      b

def B3.set(b: B3, +i: U32, +v: F32) -> B3:
  B3{+c0, +c1, +c2} = b
  B3{Bool.pick(F32, U32.is_eq(i, 0), v, c0), Bool.pick(F32, U32.is_eq(i, 1), v, c1),
    Bool.pick(F32, U32.is_eq(i, 2), v, c2)}

# must_write (com_patterns.h) for the protocol all these buffers use (no
# prefix, periodic pattern {true, false}): instance n writes iff n % 2 == 0
def must_write(+n: U32) -> Bool:
  U32.is_eq((n % 2 : U32), 0)

# State
# -----

# engine's statics (y, x1) and engine486_fun's T_aircraft_dynamics495_T_wcell
type Eng is Data:
  Eng{y: F32, x1: F32, wcell: U32}

# Vz_filter_100's statics (y, x1, x2, debut) and Vz_filter_100452_fun's
# (Vz_rcell, the write cells of its two outputs, instance)
type VzF is Data:
  VzF{y: F32, x1: F32, x2: F32, debut: Bool, rcell: U32, wa: U32, wb: U32, inst: U32}

# Va_control_50's statics (y, integrator) and Va_control_50474_fun's read cells
type VaC is Data:
  VaC{y: F32, integ: F32, va_rc: U32, vz_rc: U32, q_rc: U32}

# io.h's output_t
type Out is Data:
  Out{va: F32, vz: F32, q: F32, az: F32, h: F32, t_simu: U32, dth: F32, de: F32}

# Everything thread 1 keeps between steps: the statics above, assemblage.c's
# globals it reads or writes (named after their C names, shortened):
# ad_x: aircraft_dynamics495_x_x_filter_..; vzf_va, vzf_vz:
# Vz_filter_100452_Vz_f_{Va,Vz}_control_..; vaf_va: Va_filter_.._Va_f;
# qf_va: q_filter_.._q_f_Va_control_..; va_c_va: Va_c_Va_control_50474_Va_c;
# dth_eng, dth: Va_control_50474_delta_th_c_{engine486_,}delta_th_c;
# t: engine486_T_aircraft_dynamics495_T; dec: Vz_control_50483_delta_e_c_..;
# va_c: the airspeed command (assemblage_includes.c's Va_c); the output
# record outs; and the hash
type W is Data:
  W{eng: Eng, vzf: VzF, vac: VaC, ad_va: B2, ad_vz: B2, ad_q: B2, ad_az: B2, ad_h: B2,
    vzf_va: B2, vzf_vz: B2, vaf_va: B2, qf_va: B2, va_c_va: F32, dth_eng: F32, dth: F32,
    t: B3, dec: F32, va_c: F32, outs: Out, h: U32}

# Tasks
# -----
# Each is assemblage.c's task function with the assemblage_includes.c node
# it calls written in place.

# engine486_fun: T = engine( delta_th_c ) into the thrust buffer; engine:
# y = 26350 x1, x1 += dt_dx * (-tau x1 + tau delta_th_c), tau = 0.75
def engine486_fun(w: W) -> W:
  W{eng, vzf, vac, ad_va, ad_vz, ad_q, ad_az, ad_h, vzf_va, vzf_vz, vaf_va, qf_va, +va_c_va,
    +dth_eng, +dth, t, +dec, +va_c, outs, +h} = w
  Eng{_, +x1, +wc} = eng
  +y = (26350.0 * x1 : F32)
  +x1_dot = (F32.neg(0.75) * x1 + 0.75 * dth_eng : F32)
  W{Eng{y, (x1 + 0.005 * x1_dot : F32), ((wc + 1) % 3 : U32)}, vzf, vac, ad_va, ad_vz, ad_q,
    ad_az, ad_h, vzf_va, vzf_vz, vaf_va, qf_va, va_c_va, dth_eng, dth, B3.set(t, wc, y), dec,
    va_c, outs, h}

# Vz_filter_100's state on its first call (debut): x1 = x2 = 0
def Vz_filter_100.start(debut: Bool, +x: F32) -> F32:
  match debut:
    case True{}:
      0.0
    case False{}:
      x

# Vz_filter_100452_fun: Vz_f = Vz_filter_100( Vz[ Vz_rcell ] ), written to
# both controllers' buffers on even instances; Vz_filter_100: y = x2,
# x1 = -a0 x2 + b0 Vz, x2 = x1 - a1 x2 + b1 Vz
def Vz_filter_100452_fun(w: W) -> W:
  W{eng, VzF{_, +x1o, +x2o, +debut, +rc, +wa, +wb, +inst}, vac, ad_va, B2{+vz0, +vz1}, ad_q,
    ad_az, ad_h, vzf_va, vzf_vz, vaf_va, qf_va, +va_c_va, +dth_eng, +dth, t, +dec, +va_c, outs,
    +h} = w
  +vz = B2.at(rc, vz0, vz1)
  +x1 = Vz_filter_100.start(debut, x1o)
  +x2 = Vz_filter_100.start(debut, x2o)
  +mw = must_write(inst)
  +f1 = (F32.neg(0.956543675476034) * x2 + 0.000479064865372430 * vz : F32)
  +f2 = (x1 - F32.neg(1.955578398054313) * x2 + 0.000486212556348925 * vz : F32)
  W{eng, VzF{x2, f1, f2, False{}, ((rc + 1) % 2 : U32), Bool.pick(U32, mw, ((wa + 1) % 2 : U32), wa),
    Bool.pick(U32, mw, ((wb + 1) % 2 : U32), wb), (inst + 1 : U32)}, vac, ad_va, B2{vz0, vz1},
    ad_q, ad_az, ad_h, B2.put(mw, vzf_va, wa, x2), B2.put(mw, vzf_vz, wb, x2), vaf_va, qf_va,
    va_c_va, dth_eng, dth, t, dec, va_c, outs, h}

# Va_c0_fun: Va_c = input_Va_c( ) (the command)
def Va_c0_fun(w: W) -> W:
  W{eng, vzf, vac, ad_va, ad_vz, ad_q, ad_az, ad_h, vzf_va, vzf_vz, vaf_va, qf_va, _, +dth_eng,
    +dth, t, +dec, +va_c, outs, +h} = w
  W{eng, vzf, vac, ad_va, ad_vz, ad_q, ad_az, ad_h, vzf_va, vzf_vz, vaf_va, qf_va, va_c,
    dth_eng, dth, t, dec, va_c, outs, h}

# Va_control_50474_fun: delta_th_c = Va_control_50( Va_f, Vz_f, q_f, Va_c ),
# each read at its read cell; Va_control_50: y = K1_intVa integrator +
# K1_Va (Va_f - Va_eq) + K1_Vz Vz_f + K1_q q_f + delta_th_eq, integrator +=
# Ts_K1 (Va_c - Va_f + Va_eq), Ts_K1 = 1 / 50
def Va_control_50474_fun(w: W) -> W:
  W{eng, vzf, VaC{_, +integ, +va_rc, +vz_rc, +q_rc}, ad_va, ad_vz, ad_q, ad_az, ad_h, vzf_va,
    B2{+vzf0, +vzf1}, B2{+vaf0, +vaf1}, B2{+qf0, +qf1}, +va_c_va, _, _, t, +dec, +va_c, outs,
    +h} = w
  +va_f = B2.at(va_rc, vaf0, vaf1)
  +vz_f = B2.at(vz_rc, vzf0, vzf1)
  +q_f = B2.at(q_rc, qf0, qf1)
  +y = (0.049802610664357 * integ + F32.neg(0.486813084356079) * (va_f - 230.0)
    + F32.neg(0.077603095495388) * vz_f + 21.692383376322041 * q_f + 1.5868660794926 : F32)
  +integ2 = (integ + 0.02 * (va_c_va - va_f + 230.0) : F32)
  W{eng, vzf, VaC{y, integ2, ((va_rc + 1) % 2 : U32), ((vz_rc + 1) % 2 : U32),
    ((q_rc + 1) % 2 : U32)}, ad_va, ad_vz, ad_q, ad_az, ad_h, vzf_va, B2{vzf0, vzf1},
    B2{vaf0, vaf1}, B2{qf0, qf1}, va_c_va, y, y, t, dec, va_c, outs, h}

# delta_th_c0_fun: output_delta_th_c( delta_th_c ), folded into the hash
def delta_th_c0_fun(w: W) -> W:
  W{eng, vzf, vac, ad_va, ad_vz, ad_q, ad_az, ad_h, vzf_va, vzf_vz, vaf_va, qf_va, +va_c_va,
    +dth_eng, +dth, t, +dec, +va_c, outs, +h} = w
  W{eng, vzf, vac, ad_va, ad_vz, ad_q, ad_az, ad_h, vzf_va, vzf_vz, vaf_va, qf_va, va_c_va,
    dth_eng, dth, t, dec, va_c, outs, (h * 31 + F32.bits(dth) : U32)}

# The end of a step: outs.t_simu += 5, copy_output_vars( &outs, step_simu )
def copy_output_vars(w: W, +step: U32) -> W:
  W{eng, vzf, vac, B2{+va0, +va1}, B2{+vz0, +vz1}, B2{+q0, +q1}, B2{+az0, +az1},
    B2{+h0, +h1}, vzf_va, vzf_vz, vaf_va, qf_va, +va_c_va, +dth_eng, +dth, t, +dec, +va_c,
    Out{_, _, _, _, _, +t_simu, _, _}, +h} = w
  +i = (step % 2 : U32)
  W{eng, vzf, vac, B2{va0, va1}, B2{vz0, vz1}, B2{q0, q1}, B2{az0, az1}, B2{h0, h1}, vzf_va,
    vzf_vz, vaf_va, qf_va, va_c_va, dth_eng, dth, t, dec, va_c,
    Out{B2.at(i, va0, va1), B2.at(i, vz0, vz1), B2.at(i, q0, q1), B2.at(i, az0, az1),
      B2.at(i, h0, h1), (t_simu + 5 : U32), dth, dec}, h}

# Thread
# ------

# if (c) task
def when(~f: W -> W, c: Bool, w: W) -> W:
  match c:
    case True{}:
      f(w)
    case False{}:
      w

# ros_th1_thread1: n more steps from step m (step_simu = mystep_simu = m)
def thread1(n: Nat, +m: U32, w: W) -> W:
  match n:
    case 0n:
      w
    case 1n+p:
      w = engine486_fun(w)
      w = when(~Vz_filter_100452_fun, U32.is_eq((m % 2 : U32), 0), w)
      w = when(~Va_c0_fun, U32.is_eq((m % 20 : U32), 0), w)
      w = when(~Va_control_50474_fun, U32.is_eq((m % 4 : U32), 0), w)
      w = when(~delta_th_c0_fun, U32.is_eq((m % 4 : U32), 3), w)
      thread1(p, (m + 1 : U32), copy_output_vars(w, (m + 1 : U32)))

# A run's start: every static and global at its initial value, the command
# Va_c set, and the hash so far
def start(+va_c: F32, +h: U32) -> W:
  +z = {B2{0.0, 0.0} : B2}
  W{Eng{1.5868660794926, 1.5868660794926, 1}, VzF{0.0, 0.0, 0.0, True{}, 0, 0, 0, 0},
    VaC{0.0, 0.0, 0, 0, 0}, z, z, z, z, z, z, z, z, z, 0.0, 0.0, 0.0,
    B3{41813.9211946, 41813.9211946, 41813.9211946}, 0.0, va_c,
    Out{0.0, 0.0, 0.0, 0.0, 0.0, 0, 0.0, 0.0}, h}

def fold(+h: U32, +x: F32) -> U32:
  (h * 31 + F32.bits(x) : U32)

# The end of a run: what thread 1 hands to the others (the thrust buffer,
# the filtered Vz buffers) and the output record, folded into the hash
def finish(w: W) -> U32:
  W{_, _, _, _, _, _, _, _, B2{+a0, +a1}, B2{+b0, +b1}, _, _, _, _, _, B3{+t0, +t1, +t2}, _, _,
    Out{+va, +vz, +q, +az, +hh, +t_simu, +dth, +de}, +h} = w
  +h = fold(fold(fold(fold(fold(fold(fold(h, t0), t1), t2), a0), a1), b0), b1)
  +h = fold(fold(fold(fold(fold(fold(fold(h, va), vz), q), az), hh), dth), de)
  (h * 31 + t_simu : U32)

# n runs from run k: ros_th1_init (rosace_init), ros_th1_main (run_rosace
# of 300 * 200 steps)
def runs(n: Nat, +k: U32, +h: U32) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      +va_c = (0.25 * U32.to_f32(k) : F32)
      runs(p, (k + 1 : U32), finish(thread1(60000n, 0, start(va_c, h))))

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(4096n, List.length(&1, String, args))))
