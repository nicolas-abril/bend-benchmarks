# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's PapaBench fly-by-wire (tacle/tacle-bench @
# c6a0d73e47, bench/parallel/PapaBench: sw/airborne/fly_by_wire/{main,ppm,
# servo,spi,adc_fbw}.c, sw/var/include/{airframe,radio}.h), the Paparazzi UAV
# fly-by-wire processor by Pascal Brisset and Antoine Drouin (PPM, servo and
# ADC code after Trammell Hudson); it follows
# tacle/reference/papabench/fly_by_wire/fly_by_wire_driver.c, deviations in
# tacle/README.md.
# Licence: GPL-2.0-or-later, as PapaBench is (LICENSES/GPL-2.0; Copyright (C)
# 2003 Pascal Brisset, Antoine Drouin; Copyright (C) 2002, 2003 Trammell
# Hudson).
#
# papabench/fly_by_wire: the fly-by-wire's main loop and interrupts driven by
# a simulation, RUNS ticks of Timer2 (61 Hz). Every tick: the input-capture
# interrupt for each edge of the radio receiver's PPM signal in the tick (a
# 25 ms frame of 9 pulses from a pilot's script, with bad pulses and
# dropouts), one sweep of the 6 ADC channels, on every third tick the 23-byte
# SPI exchange with the autopilot (its commands, with bad checksums and a
# stall), one pass of the main loop (decoding and averaging the radio
# channels, manual and auto modes, the failsafe, the frame for the
# autopilot), and the servo output-compare interrupt for each compare in the
# tick (the pulse train of 10 servos). Module state is records;
# ppm_pulses, servo_widths, the ADC averaging buffers and adc_samples are
# Arrays; the inter-MCU messages are records read and written byte by byte.
# Floats are F32 (avr-gcc's double is 32 bits). The UART is left out: it only
# sends the constant boot banner. Prints the tick count, a hash of the servo
# pulse train (OCR1A after every compare) and a hash of every byte sent to
# the autopilot, h = h * 31 + x. RUNS is 3500000 times the number of
# command-line words.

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

# (float) a
def I32.to_f32(+a: U32) -> F32:
  Bool.pick(F32, I32.is_neg(a), F32.neg(U32.to_f32((0 - a : U32))), U32.to_f32(a))

# (int) x: truncates toward zero
def I32.of_f32(+x: F32) -> U32:
  Bool.pick(U32, F32.is_lt(x, 0.0), (0 - F32.to_u32(F32.neg(x)) : U32), F32.to_u32(x))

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

# the PPM decoder (ppm.c: SIG_INPUT_CAPTURE1's last, state, sync_start; ppm_valid; last_radio_contains_avg_channels; radio.h's avg_cpt and avg_last_radio of the averaged channels MODE, GAIN1, GAIN2, LLS, CALIB)
type Ppm is Data:
  Ppm{last: U32, state: U32, sync: U32, avg_cpt: U32, valid: Bool, avgd: Bool, a_mode: U32, a_gain1: U32, a_gain2: U32, a_lls: U32, a_calib: U32}

# ppm_pulses and last_radio (ppm.c), one field per channel
type Ch is Data:
  Ch{c0: U32, c1: U32, c2: U32, c3: U32, c4: U32, c5: U32, c6: U32, c7: U32, c8: U32}

# main.c's state: mode, time_since_last_mega128, time_since_last_ppm, radio_ok, mega128_ok, radio_really_lost, ppm_cpt, last_ppm_cpt, _1Hz, _20Hz
type Fbw is Data:
  Fbw{mode: U32, t_mega: U32, t_ppm: U32, radio_ok: Bool, mega_ok: Bool, lost: Bool, ppm_cpt: U32, last_ppm_cpt: U32, hz1: U32, hz20: U32}

# spi.c's state: idx_buf, xor_in, xor_out, SPDR (the byte to send), mega128_receive_valid, spi_was_interrupted
type Spi is Data:
  Spi{idx: U32, xin: U32, xout: U32, spdr: U32, rvalid: Bool, interrupted: Bool}

# struct inter_mcu_msg (link_autopilot.h): channels[9], ppm_cpt, status, nb_err, vsupply
type Msg is Data:
  Msg{c0: U32, c1: U32, c2: U32, c3: U32, c4: U32, c5: U32, c6: U32, c7: U32, c8: U32, ppm_cpt: U32, status: U32, nb_err: U32, vsupply: U32}

# the servo interrupt's state (servo.c: SIG_OUTPUT_COMPARE1A's servo; OCR1A)
type Srv is Data:
  Srv{servo: U32, ocr: U32}

# the simulation: the next PPM frame's start and edge (from the tick's start), frame number and edge index, the next servo compare, the cycle count, the hashes
type Sim is Data:
  Sim{frame: U32, off: U32, f: U32, edge: U32, snext: U32, now: U32, h_servo: U32, h_spi: U32}

# the fly-by-wire's scalar state, by module; pp and lr are ppm_pulses and last_radio, tm and fm are to_mega128 and from_mega128
type S is Data:
  S{p: Ppm, pp: Ch, lr: Ch, f: Fbw, sp: Spi, tm: Msg, fm: Msg, sv: Srv, x: Sim}

# Fields: T.f(r) reads field f of r, T.set_f(r, v) gives r with f = v;
# S.m.f(s) and S.m.set_f(s, v) do the same for field f of module m

def Ppm.last(r: Ppm) -> U32:
  match r:
    case Ppm{v, _, _, _, _, _, _, _, _, _, _}:
      v

def Ppm.state(r: Ppm) -> U32:
  match r:
    case Ppm{_, v, _, _, _, _, _, _, _, _, _}:
      v

def Ppm.sync(r: Ppm) -> U32:
  match r:
    case Ppm{_, _, v, _, _, _, _, _, _, _, _}:
      v

def Ppm.avg_cpt(r: Ppm) -> U32:
  match r:
    case Ppm{_, _, _, v, _, _, _, _, _, _, _}:
      v

def Ppm.valid(r: Ppm) -> Bool:
  match r:
    case Ppm{_, _, _, _, v, _, _, _, _, _, _}:
      v

def Ppm.avgd(r: Ppm) -> Bool:
  match r:
    case Ppm{_, _, _, _, _, v, _, _, _, _, _}:
      v

def Ppm.a_mode(r: Ppm) -> U32:
  match r:
    case Ppm{_, _, _, _, _, _, v, _, _, _, _}:
      v

def Ppm.a_gain1(r: Ppm) -> U32:
  match r:
    case Ppm{_, _, _, _, _, _, _, v, _, _, _}:
      v

def Ppm.a_gain2(r: Ppm) -> U32:
  match r:
    case Ppm{_, _, _, _, _, _, _, _, v, _, _}:
      v

def Ppm.a_lls(r: Ppm) -> U32:
  match r:
    case Ppm{_, _, _, _, _, _, _, _, _, v, _}:
      v

def Ppm.a_calib(r: Ppm) -> U32:
  match r:
    case Ppm{_, _, _, _, _, _, _, _, _, _, v}:
      v

def Ppm.set_last(r: Ppm, v: U32) -> Ppm:
  match r:
    case Ppm{_, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10}:
      Ppm{v, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10}

def Ppm.set_state(r: Ppm, v: U32) -> Ppm:
  match r:
    case Ppm{f0, _, f2, f3, f4, f5, f6, f7, f8, f9, f10}:
      Ppm{f0, v, f2, f3, f4, f5, f6, f7, f8, f9, f10}

def Ppm.set_sync(r: Ppm, v: U32) -> Ppm:
  match r:
    case Ppm{f0, f1, _, f3, f4, f5, f6, f7, f8, f9, f10}:
      Ppm{f0, f1, v, f3, f4, f5, f6, f7, f8, f9, f10}

def Ppm.set_valid(r: Ppm, v: Bool) -> Ppm:
  match r:
    case Ppm{f0, f1, f2, f3, _, f5, f6, f7, f8, f9, f10}:
      Ppm{f0, f1, f2, f3, v, f5, f6, f7, f8, f9, f10}

def Ppm.set_avgd(r: Ppm, v: Bool) -> Ppm:
  match r:
    case Ppm{f0, f1, f2, f3, f4, _, f6, f7, f8, f9, f10}:
      Ppm{f0, f1, f2, f3, f4, v, f6, f7, f8, f9, f10}

def Ch.c0(r: Ch) -> U32:
  match r:
    case Ch{v, _, _, _, _, _, _, _, _}:
      v

def Ch.c1(r: Ch) -> U32:
  match r:
    case Ch{_, v, _, _, _, _, _, _, _}:
      v

def Ch.c2(r: Ch) -> U32:
  match r:
    case Ch{_, _, v, _, _, _, _, _, _}:
      v

def Ch.c3(r: Ch) -> U32:
  match r:
    case Ch{_, _, _, v, _, _, _, _, _}:
      v

def Ch.c4(r: Ch) -> U32:
  match r:
    case Ch{_, _, _, _, v, _, _, _, _}:
      v

def Ch.c5(r: Ch) -> U32:
  match r:
    case Ch{_, _, _, _, _, v, _, _, _}:
      v

def Ch.c6(r: Ch) -> U32:
  match r:
    case Ch{_, _, _, _, _, _, v, _, _}:
      v

def Ch.c7(r: Ch) -> U32:
  match r:
    case Ch{_, _, _, _, _, _, _, v, _}:
      v

def Ch.c8(r: Ch) -> U32:
  match r:
    case Ch{_, _, _, _, _, _, _, _, v}:
      v

def Ch.set_c0(r: Ch, v: U32) -> Ch:
  match r:
    case Ch{_, f1, f2, f3, f4, f5, f6, f7, f8}:
      Ch{v, f1, f2, f3, f4, f5, f6, f7, f8}

def Ch.set_c1(r: Ch, v: U32) -> Ch:
  match r:
    case Ch{f0, _, f2, f3, f4, f5, f6, f7, f8}:
      Ch{f0, v, f2, f3, f4, f5, f6, f7, f8}

def Ch.set_c2(r: Ch, v: U32) -> Ch:
  match r:
    case Ch{f0, f1, _, f3, f4, f5, f6, f7, f8}:
      Ch{f0, f1, v, f3, f4, f5, f6, f7, f8}

def Ch.set_c3(r: Ch, v: U32) -> Ch:
  match r:
    case Ch{f0, f1, f2, _, f4, f5, f6, f7, f8}:
      Ch{f0, f1, f2, v, f4, f5, f6, f7, f8}

def Ch.set_c4(r: Ch, v: U32) -> Ch:
  match r:
    case Ch{f0, f1, f2, f3, _, f5, f6, f7, f8}:
      Ch{f0, f1, f2, f3, v, f5, f6, f7, f8}

def Ch.set_c5(r: Ch, v: U32) -> Ch:
  match r:
    case Ch{f0, f1, f2, f3, f4, _, f6, f7, f8}:
      Ch{f0, f1, f2, f3, f4, v, f6, f7, f8}

def Ch.set_c6(r: Ch, v: U32) -> Ch:
  match r:
    case Ch{f0, f1, f2, f3, f4, f5, _, f7, f8}:
      Ch{f0, f1, f2, f3, f4, f5, v, f7, f8}

def Ch.set_c7(r: Ch, v: U32) -> Ch:
  match r:
    case Ch{f0, f1, f2, f3, f4, f5, f6, _, f8}:
      Ch{f0, f1, f2, f3, f4, f5, f6, v, f8}

def Ch.set_c8(r: Ch, v: U32) -> Ch:
  match r:
    case Ch{f0, f1, f2, f3, f4, f5, f6, f7, _}:
      Ch{f0, f1, f2, f3, f4, f5, f6, f7, v}

def Fbw.mode(r: Fbw) -> U32:
  match r:
    case Fbw{v, _, _, _, _, _, _, _, _, _}:
      v

def Fbw.t_mega(r: Fbw) -> U32:
  match r:
    case Fbw{_, v, _, _, _, _, _, _, _, _}:
      v

def Fbw.t_ppm(r: Fbw) -> U32:
  match r:
    case Fbw{_, _, v, _, _, _, _, _, _, _}:
      v

def Fbw.radio_ok(r: Fbw) -> Bool:
  match r:
    case Fbw{_, _, _, v, _, _, _, _, _, _}:
      v

def Fbw.mega_ok(r: Fbw) -> Bool:
  match r:
    case Fbw{_, _, _, _, v, _, _, _, _, _}:
      v

def Fbw.lost(r: Fbw) -> Bool:
  match r:
    case Fbw{_, _, _, _, _, v, _, _, _, _}:
      v

def Fbw.ppm_cpt(r: Fbw) -> U32:
  match r:
    case Fbw{_, _, _, _, _, _, v, _, _, _}:
      v

def Fbw.last_ppm_cpt(r: Fbw) -> U32:
  match r:
    case Fbw{_, _, _, _, _, _, _, v, _, _}:
      v

def Fbw.hz1(r: Fbw) -> U32:
  match r:
    case Fbw{_, _, _, _, _, _, _, _, v, _}:
      v

def Fbw.hz20(r: Fbw) -> U32:
  match r:
    case Fbw{_, _, _, _, _, _, _, _, _, v}:
      v

def Fbw.set_mode(r: Fbw, v: U32) -> Fbw:
  match r:
    case Fbw{_, f1, f2, f3, f4, f5, f6, f7, f8, f9}:
      Fbw{v, f1, f2, f3, f4, f5, f6, f7, f8, f9}

def Fbw.set_radio_ok(r: Fbw, v: Bool) -> Fbw:
  match r:
    case Fbw{f0, f1, f2, _, f4, f5, f6, f7, f8, f9}:
      Fbw{f0, f1, f2, v, f4, f5, f6, f7, f8, f9}

def Fbw.set_mega_ok(r: Fbw, v: Bool) -> Fbw:
  match r:
    case Fbw{f0, f1, f2, f3, _, f5, f6, f7, f8, f9}:
      Fbw{f0, f1, f2, f3, v, f5, f6, f7, f8, f9}

def Fbw.set_lost(r: Fbw, v: Bool) -> Fbw:
  match r:
    case Fbw{f0, f1, f2, f3, f4, _, f6, f7, f8, f9}:
      Fbw{f0, f1, f2, f3, f4, v, f6, f7, f8, f9}

def Fbw.set_hz1(r: Fbw, v: U32) -> Fbw:
  match r:
    case Fbw{f0, f1, f2, f3, f4, f5, f6, f7, _, f9}:
      Fbw{f0, f1, f2, f3, f4, f5, f6, f7, v, f9}

def Fbw.set_hz20(r: Fbw, v: U32) -> Fbw:
  match r:
    case Fbw{f0, f1, f2, f3, f4, f5, f6, f7, f8, _}:
      Fbw{f0, f1, f2, f3, f4, f5, f6, f7, f8, v}

def Spi.idx(r: Spi) -> U32:
  match r:
    case Spi{v, _, _, _, _, _}:
      v

def Spi.xin(r: Spi) -> U32:
  match r:
    case Spi{_, v, _, _, _, _}:
      v

def Spi.xout(r: Spi) -> U32:
  match r:
    case Spi{_, _, v, _, _, _}:
      v

def Spi.spdr(r: Spi) -> U32:
  match r:
    case Spi{_, _, _, v, _, _}:
      v

def Spi.rvalid(r: Spi) -> Bool:
  match r:
    case Spi{_, _, _, _, v, _}:
      v

def Spi.interrupted(r: Spi) -> Bool:
  match r:
    case Spi{_, _, _, _, _, v}:
      v

def Spi.set_rvalid(r: Spi, v: Bool) -> Spi:
  match r:
    case Spi{f0, f1, f2, f3, _, f5}:
      Spi{f0, f1, f2, f3, v, f5}

def Spi.set_interrupted(r: Spi, v: Bool) -> Spi:
  match r:
    case Spi{f0, f1, f2, f3, f4, _}:
      Spi{f0, f1, f2, f3, f4, v}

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

def Srv.servo(r: Srv) -> U32:
  match r:
    case Srv{v, _}:
      v

def Srv.ocr(r: Srv) -> U32:
  match r:
    case Srv{_, v}:
      v

def Sim.frame(r: Sim) -> U32:
  match r:
    case Sim{v, _, _, _, _, _, _, _}:
      v

def Sim.off(r: Sim) -> U32:
  match r:
    case Sim{_, v, _, _, _, _, _, _}:
      v

def Sim.f(r: Sim) -> U32:
  match r:
    case Sim{_, _, v, _, _, _, _, _}:
      v

def Sim.edge(r: Sim) -> U32:
  match r:
    case Sim{_, _, _, v, _, _, _, _}:
      v

def Sim.snext(r: Sim) -> U32:
  match r:
    case Sim{_, _, _, _, v, _, _, _}:
      v

def Sim.now(r: Sim) -> U32:
  match r:
    case Sim{_, _, _, _, _, v, _, _}:
      v

def Sim.h_servo(r: Sim) -> U32:
  match r:
    case Sim{_, _, _, _, _, _, v, _}:
      v

def Sim.h_spi(r: Sim) -> U32:
  match r:
    case Sim{_, _, _, _, _, _, _, v}:
      v

def Sim.set_frame(r: Sim, v: U32) -> Sim:
  match r:
    case Sim{_, f1, f2, f3, f4, f5, f6, f7}:
      Sim{v, f1, f2, f3, f4, f5, f6, f7}

def Sim.set_off(r: Sim, v: U32) -> Sim:
  match r:
    case Sim{f0, _, f2, f3, f4, f5, f6, f7}:
      Sim{f0, v, f2, f3, f4, f5, f6, f7}

def Sim.set_edge(r: Sim, v: U32) -> Sim:
  match r:
    case Sim{f0, f1, f2, _, f4, f5, f6, f7}:
      Sim{f0, f1, f2, v, f4, f5, f6, f7}

def Sim.set_snext(r: Sim, v: U32) -> Sim:
  match r:
    case Sim{f0, f1, f2, f3, _, f5, f6, f7}:
      Sim{f0, f1, f2, f3, v, f5, f6, f7}

def Sim.set_now(r: Sim, v: U32) -> Sim:
  match r:
    case Sim{f0, f1, f2, f3, f4, _, f6, f7}:
      Sim{f0, f1, f2, f3, f4, v, f6, f7}

def Sim.set_h_servo(r: Sim, v: U32) -> Sim:
  match r:
    case Sim{f0, f1, f2, f3, f4, f5, _, f7}:
      Sim{f0, f1, f2, f3, f4, f5, v, f7}

def Sim.set_h_spi(r: Sim, v: U32) -> Sim:
  match r:
    case Sim{f0, f1, f2, f3, f4, f5, f6, _}:
      Sim{f0, f1, f2, f3, f4, f5, f6, v}

def S.p(r: S) -> Ppm:
  match r:
    case S{v, _, _, _, _, _, _, _, _}:
      v

def S.pp(r: S) -> Ch:
  match r:
    case S{_, v, _, _, _, _, _, _, _}:
      v

def S.lr(r: S) -> Ch:
  match r:
    case S{_, _, v, _, _, _, _, _, _}:
      v

def S.f(r: S) -> Fbw:
  match r:
    case S{_, _, _, v, _, _, _, _, _}:
      v

def S.sp(r: S) -> Spi:
  match r:
    case S{_, _, _, _, v, _, _, _, _}:
      v

def S.tm(r: S) -> Msg:
  match r:
    case S{_, _, _, _, _, v, _, _, _}:
      v

def S.fm(r: S) -> Msg:
  match r:
    case S{_, _, _, _, _, _, v, _, _}:
      v

def S.sv(r: S) -> Srv:
  match r:
    case S{_, _, _, _, _, _, _, v, _}:
      v

def S.x(r: S) -> Sim:
  match r:
    case S{_, _, _, _, _, _, _, _, v}:
      v

def S.set_p(r: S, v: Ppm) -> S:
  match r:
    case S{_, f1, f2, f3, f4, f5, f6, f7, f8}:
      S{v, f1, f2, f3, f4, f5, f6, f7, f8}

def S.set_pp(r: S, v: Ch) -> S:
  match r:
    case S{f0, _, f2, f3, f4, f5, f6, f7, f8}:
      S{f0, v, f2, f3, f4, f5, f6, f7, f8}

def S.set_lr(r: S, v: Ch) -> S:
  match r:
    case S{f0, f1, _, f3, f4, f5, f6, f7, f8}:
      S{f0, f1, v, f3, f4, f5, f6, f7, f8}

def S.set_f(r: S, v: Fbw) -> S:
  match r:
    case S{f0, f1, f2, _, f4, f5, f6, f7, f8}:
      S{f0, f1, f2, v, f4, f5, f6, f7, f8}

def S.set_sp(r: S, v: Spi) -> S:
  match r:
    case S{f0, f1, f2, f3, _, f5, f6, f7, f8}:
      S{f0, f1, f2, f3, v, f5, f6, f7, f8}

def S.set_tm(r: S, v: Msg) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, _, f6, f7, f8}:
      S{f0, f1, f2, f3, f4, v, f6, f7, f8}

def S.set_fm(r: S, v: Msg) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, f5, _, f7, f8}:
      S{f0, f1, f2, f3, f4, f5, v, f7, f8}

def S.set_sv(r: S, v: Srv) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, f5, f6, _, f8}:
      S{f0, f1, f2, f3, f4, f5, f6, v, f8}

def S.set_x(r: S, v: Sim) -> S:
  match r:
    case S{f0, f1, f2, f3, f4, f5, f6, f7, _}:
      S{f0, f1, f2, f3, f4, f5, f6, f7, v}

def S.p.last(+s: S) -> U32:
  Ppm.last(S.p(s))

def S.p.state(+s: S) -> U32:
  Ppm.state(S.p(s))

def S.p.sync(+s: S) -> U32:
  Ppm.sync(S.p(s))

def S.p.valid(+s: S) -> Bool:
  Ppm.valid(S.p(s))

def S.p.avgd(+s: S) -> Bool:
  Ppm.avgd(S.p(s))

def S.f.mode(+s: S) -> U32:
  Fbw.mode(S.f(s))

def S.f.t_mega(+s: S) -> U32:
  Fbw.t_mega(S.f(s))

def S.f.t_ppm(+s: S) -> U32:
  Fbw.t_ppm(S.f(s))

def S.f.radio_ok(+s: S) -> Bool:
  Fbw.radio_ok(S.f(s))

def S.f.mega_ok(+s: S) -> Bool:
  Fbw.mega_ok(S.f(s))

def S.f.lost(+s: S) -> Bool:
  Fbw.lost(S.f(s))

def S.f.hz1(+s: S) -> U32:
  Fbw.hz1(S.f(s))

def S.f.hz20(+s: S) -> U32:
  Fbw.hz20(S.f(s))

def S.sp.xin(+s: S) -> U32:
  Spi.xin(S.sp(s))

def S.sp.spdr(+s: S) -> U32:
  Spi.spdr(S.sp(s))

def S.sp.rvalid(+s: S) -> Bool:
  Spi.rvalid(S.sp(s))

def S.sp.interrupted(+s: S) -> Bool:
  Spi.interrupted(S.sp(s))

def S.tm.nb_err(+s: S) -> U32:
  Msg.nb_err(S.tm(s))

def S.sv.servo(+s: S) -> U32:
  Srv.servo(S.sv(s))

def S.sv.ocr(+s: S) -> U32:
  Srv.ocr(S.sv(s))

def S.x.frame(+s: S) -> U32:
  Sim.frame(S.x(s))

def S.x.off(+s: S) -> U32:
  Sim.off(S.x(s))

def S.x.snext(+s: S) -> U32:
  Sim.snext(S.x(s))

def S.x.now(+s: S) -> U32:
  Sim.now(S.x(s))

def S.x.h_servo(+s: S) -> U32:
  Sim.h_servo(S.x(s))

def S.x.h_spi(+s: S) -> U32:
  Sim.h_spi(S.x(s))

def S.p.set_last(+s: S, v: U32) -> S:
  S.set_p(s, Ppm.set_last(S.p(s), v))

def S.p.set_state(+s: S, v: U32) -> S:
  S.set_p(s, Ppm.set_state(S.p(s), v))

def S.p.set_sync(+s: S, v: U32) -> S:
  S.set_p(s, Ppm.set_sync(S.p(s), v))

def S.p.set_valid(+s: S, v: Bool) -> S:
  S.set_p(s, Ppm.set_valid(S.p(s), v))

def S.p.set_avgd(+s: S, v: Bool) -> S:
  S.set_p(s, Ppm.set_avgd(S.p(s), v))

def S.f.set_mode(+s: S, v: U32) -> S:
  S.set_f(s, Fbw.set_mode(S.f(s), v))

def S.f.set_radio_ok(+s: S, v: Bool) -> S:
  S.set_f(s, Fbw.set_radio_ok(S.f(s), v))

def S.f.set_mega_ok(+s: S, v: Bool) -> S:
  S.set_f(s, Fbw.set_mega_ok(S.f(s), v))

def S.f.set_lost(+s: S, v: Bool) -> S:
  S.set_f(s, Fbw.set_lost(S.f(s), v))

def S.f.set_hz1(+s: S, v: U32) -> S:
  S.set_f(s, Fbw.set_hz1(S.f(s), v))

def S.f.set_hz20(+s: S, v: U32) -> S:
  S.set_f(s, Fbw.set_hz20(S.f(s), v))

def S.sp.set_rvalid(+s: S, v: Bool) -> S:
  S.set_sp(s, Spi.set_rvalid(S.sp(s), v))

def S.sp.set_interrupted(+s: S, v: Bool) -> S:
  S.set_sp(s, Spi.set_interrupted(S.sp(s), v))

def S.tm.set_nb_err(+s: S, v: U32) -> S:
  S.set_tm(s, Msg.set_nb_err(S.tm(s), v))

def S.x.set_frame(+s: S, v: U32) -> S:
  S.set_x(s, Sim.set_frame(S.x(s), v))

def S.x.set_snext(+s: S, v: U32) -> S:
  S.set_x(s, Sim.set_snext(S.x(s), v))

def S.x.set_now(+s: S, v: U32) -> S:
  S.set_x(s, Sim.set_now(S.x(s), v))

def S.x.set_h_spi(+s: S, v: U32) -> S:
  S.set_x(s, Sim.set_h_spi(S.x(s), v))

# an ADC averaging buffer (adc_fbw.h's struct adc_buf)
type Buf is Type:
  Buf{sum: U32, head: U32, vals: Array<U32>}

# the ADC (adc_fbw.c): the channel ADMUX selects, the vsupply and vservos
# buffers, adc_samples
type AdcB is Type:
  AdcB{ch: U32, vsup: Buf, vserv: Buf, smp: Array<U32>}

# everything: the scalar state, servo_widths, the ADC
type W is Type:
  W{s: S, wid: Array<U32>, ad: AdcB}

def MIN_PPRZ() -> U32:
  (0 - 9600 : U32)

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

# ppm_pulses[n] = v
def Ch.put(+c: Ch, +n: U32, +v: U32) -> Ch:
  match n:
    case 0:
      Ch.set_c0(c, v)
    case 1:
      Ch.set_c1(c, v)
    case 2:
      Ch.set_c2(c, v)
    case 3:
      Ch.set_c3(c, v)
    case 4:
      Ch.set_c4(c, v)
    case 5:
      Ch.set_c5(c, v)
    case 6:
      Ch.set_c6(c, v)
    case 7:
      Ch.set_c7(c, v)
    case _:
      Ch.set_c8(c, v)

# The servos (servo.c, airframe.h)
# --------------------------------

# ChopServo, of a uint16_t
def chop(+x: U32) -> U32:
  Bool.pick(U32, U32.is_lt(x, 16000), 16000, Bool.pick(U32, U32.is_gt(x, 32000), 32000, x))

# ChopServo(servo_value), servo_value = (uint16_t)(neutral + (int16_t)x)
def servo_value(+n: U32, +x: F32) -> U32:
  chop(u16((n + i16(I32.of_f32(x)) : U32)))

# servo_set (ServoSet), of the channels throttle, roll, pitch, yaw and gain1
def servo_set(+thr: U32, +roll: U32, +pitch: U32, +yaw: U32, +g1: U32, wid: Array<U32>) -> Array<U32>:
  +r = I32.to_f32(roll)
  +pos = I32.is_gt(roll, 0)
  wid = wid[3] <- servo_value(16000, (I32.to_f32((2 * g1 : U32)) * 0.833333333333 : F32))
  wid = wid[9] <- servo_value(16000, (I32.to_f32((2 * thr : U32)) * 0.833333333333 : F32))
  wid = wid[6] <- servo_value(24480, (I32.to_f32(pitch) * 0.496666666667 : F32))
  wid = wid[0] <- servo_value(25600, ((Bool.pick(F32, pos, 1.0, 0.66) * r : F32) * F32.neg(0.55) : F32))
  wid = wid[2] <- servo_value(26400, ((Bool.pick(F32, pos, 0.66, 1.0) * r : F32) * F32.neg(0.520833333333) : F32))
  wid[7] <- servo_value(23200, ((I32.to_f32(yaw) + (r * 1.0 : F32) : F32) * F32.neg(0.483333333333) : F32))

def servo_if(c: Bool, +thr: U32, +roll: U32, +pitch: U32, +yaw: U32, +g1: U32, wid: Array<U32>) -> Array<U32>:
  match c:
    case True{}:
      servo_set(thr, roll, pitch, yaw, g1, wid)
    case False{}:
      wid

# SIG_OUTPUT_COMPARE1A, given servo_widths[servo]; the simulation hashes
# OCR1A and moves the next compare
def servo_isr.at(+sv: U32, +s: S, ad: AdcB, r: Array<U32> & U32) -> W:
  (wid, +width) = r
  +ocr = u16((S.sv.ocr(s) + width : U32))
  +x = S.x(s)
  +s = S.set_sv(s, Srv{inc8(sv), ocr})
  W{S.set_x(s, Sim.set_snext(Sim.set_h_servo(x, hash(Sim.h_servo(x), ocr)), (Sim.snext(x) + width : U32))), wid, ad}

def servo_isr(w: W) -> W:
  W{+s, wid, ad} = w
  +sv0 = S.sv.servo(s)
  +sv = Bool.pick(U32, U32.is_ge(sv0, 10), 0, sv0)
  servo_isr.at(sv, s, ad, Array.get(U32, wid, sv))

# The PPM decoder (ppm.c, radio.h)
# --------------------------------

# RestartPpmCycle
def ppm.restart(+t2: U32, +s: S) -> S:
  S.p.set_sync(S.p.set_state(s, 0), t2)

def ppm_isr.end(done: Bool, +st: U32, +t2: U32, +s: S) -> S:
  match done:
    case True{}:
      S.p.set_valid(ppm.restart(t2, s), True{})
    case False{}:
      S.p.set_state(s, (st + 1 : U32))

def ppm_isr.data(bad: Bool, +st: U32, +width: U32, +t2: U32, +s: S) -> S:
  match bad:
    case True{}:
      ppm.restart(t2, s)
    case False{}:
      +s = S.set_pp(s, Ch.put(S.pp(s), (st - 1 : U32), width))
      ppm_isr.end(U32.is_ge(st, 9), st, t2, s)

def ppm_isr.st(sync: Bool, +st: U32, +width: U32, +t2: U32, +s: S) -> S:
  match sync:
    case True{}:
      +diff = u8((t2 - S.p.sync(s) : U32))
      S.p.set_state(S.p.set_sync(s, t2), b2u(U32.is_gt(diff, 109)))
    case False{}:
      ppm_isr.data(Bool.or(U32.is_lt(width, 11200), U32.is_gt(width, 36800)), st, width, t2, s)

# SIG_INPUT_CAPTURE1 at cycle t: ICR1 = (uint16_t)t, TCNT2 = (uint8_t)(t >> 10)
def ppm_isr(+t: U32, +s: S) -> S:
  +this = u16(t)
  +width = u16((this - S.p.last(s) : U32))
  +st = S.p.state(s)
  ppm_isr.st(U32.is_eq(st, 0), st, width, u8(U32.shrn(t, 10n)), S.p.set_last(s, this))

# the clamp of a channel to [lo, MAX_PPRZ]
def clamp(+x: U32, +lo: U32) -> U32:
  Bool.pick(U32, I32.is_gt(x, 9600), 9600, Bool.pick(U32, I32.is_lt(x, lo), lo, x))

# (int16_t)(tmp * k)
def lr.mul(+tmp: U32, +k: F32) -> U32:
  i16(I32.of_f32((I32.to_f32(tmp) * k : F32)))

# a centred channel of pulse p: both arms of the ?:, MAX_PPRZ / 1 /
# (float)(CLOCK * 600) and MIN_PPRZ / 1 / (float)(CLOCK * -600), are 1.0f
def centred(+p: U32) -> U32:
  clamp(lr.mul(i16((p - 25600 : U32)), (9600.0 / 9600.0 : F32)), MIN_PPRZ())

# avg += tmp * k: both arms are 960 / 9600.0f
def lr.avg(+a: U32, +p: U32) -> U32:
  +tmp = i16((p - 25600 : U32))
  i16(I32.of_f32((I32.to_f32(a) + (I32.to_f32(tmp) * (960.0 / 9600.0 : F32) : F32) : F32)))

# the end of an averaging period: the averaged channels to last_radio
def lrp.end(done: Bool, +s: S) -> S:
  match done:
    case True{}:
      +p = S.p(s)
      +lr = S.lr(s)
      +nlr : Ch = Ch{Ch.c0(lr), Ch.c1(lr), Ch.c2(lr), Ch.c3(lr), clamp(Ppm.a_mode(p), MIN_PPRZ()), clamp(Ppm.a_gain1(p), MIN_PPRZ()), clamp(Ppm.a_gain2(p), MIN_PPRZ()), clamp(Ppm.a_lls(p), MIN_PPRZ()), clamp(Ppm.a_calib(p), MIN_PPRZ())}
      +np : Ppm = Ppm{Ppm.last(p), Ppm.state(p), Ppm.sync(p), 0, Ppm.valid(p), True{}, 0, 0, 0, 0, 0}
      S.set_lr(S.set_p(s, np), nlr)
    case False{}:
      s

# last_radio_from_ppm (LastRadioFromPpm); the throttle's factor is
# MAX_PPRZ / 1 / (float)(CLOCK * 1200)
def lrp(+s: S) -> S:
  +pp = S.pp(s)
  +p = S.p(s)
  +lr = S.lr(s)
  +thr = clamp(lr.mul(i16((Ch.c0(pp) - 16000 : U32)), (9600.0 / 19200.0 : F32)), 0)
  +cpt = inc8(Ppm.avg_cpt(p))
  +np : Ppm = Ppm{Ppm.last(p), Ppm.state(p), Ppm.sync(p), cpt, Ppm.valid(p), Ppm.avgd(p), lr.avg(Ppm.a_mode(p), Ch.c4(pp)), lr.avg(Ppm.a_gain1(p), Ch.c5(pp)), lr.avg(Ppm.a_gain2(p), Ch.c6(pp)), lr.avg(Ppm.a_lls(p), Ch.c7(pp)), lr.avg(Ppm.a_calib(p), Ch.c8(pp))}
  +nlr : Ch = Ch{thr, centred(Ch.c1(pp)), centred(Ch.c2(pp)), centred(Ch.c3(pp)), Ch.c4(lr), Ch.c5(lr), Ch.c6(lr), Ch.c7(lr), Ch.c8(lr)}
  lrp.end(U32.is_eq(cpt, 10), S.set_lr(S.set_p(s, np), nlr))

# The SPI link (spi.c)
# --------------------

def spi_reset(+s: S) -> S:
  +b = Msg.byte(S.tm(s), 0)
  S.set_sp(s, Spi{0, 0, b, b, False{}, S.sp.interrupted(s)})

def spi_isr.b(last: Bool, +idx: U32, +rx: U32, +s: S) -> S:
  match last:
    case True{}:
      +ok = U32.is_eq(rx, S.sp.xin(s))
      +s = S.sp.set_rvalid(s, Bool.or(ok, S.sp.rvalid(s)))
      S.tm.set_nb_err(s, Bool.pick(U32, ok, S.tm.nb_err(s), inc8(S.tm.nb_err(s))))
    case False{}:
      +sp = S.sp(s)
      +pay = U32.is_lt(idx, 22)
      +tmp = Msg.byte(S.tm(s), idx)
      +xout = Bool.pick(U32, pay, U32.xor(Spi.xout(sp), tmp), Spi.xout(sp))
      +spdr = Bool.pick(U32, pay, tmp, Spi.xout(sp))
      +s = S.set_sp(s, Spi{idx, U32.xor(Spi.xin(sp), rx), xout, spdr, Spi.rvalid(sp), True{}})
      S.set_fm(s, Msg.put_byte(S.fm(s), (idx - 1 : U32), rx))

def spi_isr.a(over: Bool, +idx: U32, +rx: U32, +s: S) -> S:
  match over:
    case True{}:
      s
    case False{}:
      spi_isr.b(U32.is_eq(idx, 23), idx, rx, s)

# SIG_SPI, the byte rx received
def spi_isr(+rx: U32, +s: S) -> S:
  +sp = S.sp(s)
  +idx = inc8(Spi.idx(sp))
  +s = S.set_sp(s, Spi{idx, Spi.xin(sp), Spi.xout(sp), Spi.spdr(sp), Spi.rvalid(sp), True{}})
  spi_isr.a(U32.is_gt(idx, 23), idx, rx, s)

# The ADC (adc_fbw.c)
# -------------------

def buf_put.at(+sum: U32, +nh: U32, +v: U32, r: Array<U32> & U32) -> Buf:
  (vals, +old) = r
  Buf{u16(((sum - old : U32) + v : U32)), nh, vals}

# a new value in an averaging buffer (SIG_ADC's "if (buf)")
def buf_put(bf: Buf, +v: U32) -> Buf:
  Buf{+sum, +head, vals} = bf
  +nh = Bool.pick(U32, U32.is_ge((head + 1 : U32), 32), 0, (head + 1 : U32))
  buf_put.at(sum, nh, v, Array.swap(U32, vals, nh, v))

def adc_isr.buf(+ch: U32, +nc: U32, +v: U32, vsup: Buf, vserv: Buf, smp: Array<U32>) -> AdcB:
  match ch:
    case 3:
      AdcB{nc, buf_put(vsup, v), vserv, smp}
    case 6:
      AdcB{nc, vsup, buf_put(vserv, v), smp}
    case _:
      AdcB{nc, vsup, vserv, smp}

# the next input: 4 and 5 are skipped
def adc_next(+c: U32) -> U32:
  +n = Bool.pick(U32, U32.is_eq(c, 4), 6, c)
  Bool.pick(U32, U32.is_ge(n, 8), 0, n)

# SIG_ADC: the conversion v of channel ch
def adc_isr(+ch: U32, +v: U32, vsup: Buf, vserv: Buf, smp: Array<U32>) -> AdcB:
  smp = smp[ch] <- v
  adc_isr.buf(ch, adc_next((ch + 1 : U32)), v, vsup, vserv, smp)

# The tasks (main.c)
# ------------------

def test_ppm.valid(v: Bool, +s: S, wid: Array<U32>, ad: AdcB) -> W:
  match v:
    case True{}:
      +f = S.f(s)
      +s = S.set_f(S.p.set_valid(s, False{}), Fbw{Fbw.mode(f), Fbw.t_mega(f), 0, True{}, Fbw.mega_ok(f), False{}, inc8(Fbw.ppm_cpt(f)), Fbw.last_ppm_cpt(f), Fbw.hz1(f), Fbw.hz20(f)})
      +s = lrp(s)
      +lr = S.lr(s)
      +s = S.f.set_mode(s, Bool.pick(U32, S.p.avgd(s), b2u(Bool.not(I32.is_lt(Ch.c4(lr), (0 - 4800 : U32)))), S.f.mode(s)))
      W{s, servo_if(U32.is_eq(S.f.mode(s), 0), Ch.c0(lr), Ch.c1(lr), Ch.c2(lr), Ch.c3(lr), Ch.c5(lr), wid), ad}
    case False{}:
      W{S.f.set_mode(s, Bool.pick(U32, Bool.and(U32.is_eq(S.f.mode(s), 0), S.f.lost(s)), 1, S.f.mode(s))), wid, ad}

def test_ppm.after(w: W) -> W:
  W{+s, wid, ad} = w
  +t = S.f.t_ppm(s)
  +s = S.f.set_radio_ok(s, Bool.and(S.f.radio_ok(s), U32.is_lt(t, 30)))
  W{S.f.set_lost(s, Bool.or(S.f.lost(s), U32.is_ge(t, 300))), wid, ad}

def test_ppm_task(w: W) -> W:
  W{+s, wid, ad} = w
  test_ppm.after(test_ppm.valid(S.p.valid(s), s, wid, ad))

# SpiIsSelected() is false whenever the main loop runs in the simulation
def check_mega128_values_task(w: W) -> W:
  W{+s, wid, ad} = w
  +ok = Bool.and(S.sp.interrupted(s), S.sp.rvalid(s))
  +fm = S.fm(s)
  +f = S.f(s)
  +s = S.set_f(s, Fbw{Fbw.mode(f), Bool.pick(U32, ok, 0, Fbw.t_mega(f)), Fbw.t_ppm(f), Fbw.radio_ok(f), Bool.or(ok, Fbw.mega_ok(f)), Fbw.lost(f), Fbw.ppm_cpt(f), Fbw.last_ppm_cpt(f), Fbw.hz1(f), Fbw.hz20(f)})
  +s = S.f.set_mega_ok(s, Bool.and(S.f.mega_ok(s), U32.is_ne(S.f.t_mega(s), 30)))
  W{s, servo_if(Bool.and(ok, U32.is_eq(S.f.mode(s), 1)), Msg.c0(fm), Msg.c1(fm), Msg.c2(fm), Msg.c3(fm), Msg.c5(fm), wid), ad}

# to_autopilot_from_last_radio, with vsupply_adc_buf.sum
def to_ap(+vsum: U32, +s: S) -> S:
  +lr = S.lr(s)
  +f = S.f(s)
  +st = U32.or(U32.or(b2u(Fbw.radio_ok(f)), Bool.pick(U32, Fbw.lost(f), 2, 0)), Bool.pick(U32, S.p.avgd(s), 4, 0))
  +v = F32.to_u32(((((0.0175 * U32.to_f32(vsum) : F32) / 32.0 : F32) + 0.088 : F32) * 10.0 : F32))
  +s = S.p.set_avgd(s, False{})
  S.set_tm(s, Msg{Ch.c0(lr), Ch.c1(lr), Ch.c2(lr), Ch.c3(lr), Ch.c4(lr), Ch.c5(lr), Ch.c6(lr), Ch.c7(lr), Ch.c8(lr), Fbw.last_ppm_cpt(f), st, S.tm.nb_err(s), u8(v)})

def send_data.if(c: Bool, +vsum: U32, +s: S) -> S:
  match c:
    case True{}:
      spi_reset(to_ap(vsum, S.sp.set_interrupted(s, False{})))
    case False{}:
      s

def send_data_to_autopilot_task(w: W) -> W:
  W{+s, wid, ad} = w
  AdcB{+ch, vsup, vserv, smp} = ad
  Buf{+sum, +head, vals} = vsup
  W{send_data.if(S.sp.interrupted(s), sum, s), wid, AdcB{ch, Buf{sum, head, vals}, vserv, smp}}

def check_failsafe_task(w: W) -> W:
  W{+s, wid, ad} = w
  +md = S.f.mode(s)
  +c = Bool.or(Bool.and(U32.is_eq(md, 0), Bool.not(S.f.radio_ok(s))), Bool.and(U32.is_eq(md, 1), Bool.not(S.f.mega_ok(s))))
  W{s, servo_if(c, 0, 0, 0, 0, 0, wid), ad}

# fbw_schedule (servo_transmit is unreachable: _20Hz < 3 here)
def fbw_schedule(w: W) -> W:
  W{+s, wid, ad} = w
  +f = S.f(s)
  +tm = Fbw.t_mega(f)
  +tp = Fbw.t_ppm(f)
  +z = U32.is_eq(Fbw.hz1(f), 0)
  +s = S.set_f(s, Fbw{Fbw.mode(f), Bool.pick(U32, U32.is_lt(tm, 30), (tm + 1 : U32), tm), Bool.pick(U32, U32.is_lt(tp, 300), (tp + 1 : U32), tp), Fbw.radio_ok(f), Fbw.mega_ok(f), Fbw.lost(f), Bool.pick(U32, z, 0, Fbw.ppm_cpt(f)), Bool.pick(U32, z, Fbw.ppm_cpt(f), Fbw.last_ppm_cpt(f)), Fbw.hz1(f), Fbw.hz20(f)})
  w = test_ppm_task(W{s, wid, ad})
  w = check_mega128_values_task(w)
  w = send_data_to_autopilot_task(w)
  check_failsafe_task(w)

# main's "if (timer_periodic())", true once per tick
def fbw_timer(w: W) -> W:
  W{+s, wid, ad} = w
  +h1 = (S.f.hz1(s) + 1 : U32)
  +h20 = (S.f.hz20(s) + 1 : U32)
  W{S.f.set_hz20(S.f.set_hz1(s, Bool.pick(U32, U32.is_ge(h1, 60), 0, h1)), Bool.pick(U32, U32.is_ge(h20, 3), 0, h20)), wid, ad}

# one pass of main's loop
def fbw_loop(w: W) -> W:
  fbw_timer(fbw_schedule(w))

# The simulation (as the driver's)
# --------------------------------

# a triangle wave: 0 up to p and back, period 2p
def tri(+k: U32, +p: U32) -> U32:
  +m = (k % (2 * p : U32) : U32)
  Bool.pick(U32, U32.is_lt(m, p), m, ((2 * p : U32) - m : U32))

def pulse_us.ch(+f: U32, +c: U32) -> U32:
  match c:
    case 0:
      (1000 + (2 * tri(f, 400) : U32) : U32)
    case 1:
      (1300 + (2 * tri((f + 77 : U32), 300) : U32) : U32)
    case 2:
      (1350 + (2 * tri(f, 250) : U32) : U32)
    case 3:
      (1330 + (3 * tri((f + 33 : U32), 180) : U32) : U32)
    case 4:
      Bool.pick(U32, U32.is_lt((f % 2000 : U32), 700), 1100, 1900)
    case 5:
      (1350 + tri(f, 500) : U32)
    case 6:
      1500
    case 7:
      1200
    case _:
      Bool.pick(U32, U32.is_lt((f % 600 : U32), 300), 1900, 1300)

# the receiver: pulse c of frame f, in microseconds
def pulse_us(+f: U32, +c: U32) -> U32:
  +short = Bool.and(U32.is_eq((f % 50 : U32), 49), U32.is_eq(c, ((f / 50 : U32) % 9 : U32)))
  +long = Bool.and(U32.is_eq((f % 73 : U32), 72), U32.is_eq(c, ((f / 73 : U32) % 9 : U32)))
  Bool.pick(U32, short, 600, Bool.pick(U32, long, 2350, pulse_us.ch(f, c)))

def ppm.deliver(lost: Bool, +t: U32, +s: S) -> S:
  match lost:
    case True{}:
      s
    case False{}:
      ppm_isr(t, s)

# the next edge: the end of the next pulse, or the next frame's sync
def ppm.next(more: Bool, +s: S) -> S:
  match more:
    case True{}:
      +x = S.x(s)
      S.set_x(s, Sim.set_edge(Sim.set_off(x, (Sim.off(x) + (16 * pulse_us(Sim.f(x), Sim.edge(x)) : U32) : U32)), (Sim.edge(x) + 1 : U32)))
    case False{}:
      +x = S.x(s)
      S.set_x(s, Sim{(Sim.frame(x) + 400000 : U32), 0, (Sim.f(x) + 1 : U32), 0, Sim.snext(x), Sim.now(x), Sim.h_servo(x), Sim.h_spi(x)})

# the PPM edges in the tick; frames 1000 to 1029 and 4000 to 4299 of every
# 5000 are lost
@unsafe def sim_ppm.if(c: Bool, +e: U32, +s: S) -> S:
  match c:
    case True{}:
      +x = S.x(s)
      +m = (Sim.f(x) % 5000 : U32)
      +lost = Bool.or(Bool.and(U32.is_ge(m, 1000), U32.is_lt(m, 1030)), Bool.and(U32.is_ge(m, 4000), U32.is_lt(m, 4300)))
      +s = ppm.deliver(lost, (Sim.now(x) + e : U32), s)
      sim_ppm(ppm.next(U32.is_lt(Sim.edge(x), 9), s))
    case False{}:
      S.x.set_frame(s, (S.x.frame(s) - 262144 : U32))

@unsafe def sim_ppm(+s: S) -> S:
  +e = (S.x.frame(s) + S.x.off(s) : U32)
  sim_ppm.if(I32.is_lt(e, 262144), e, s)

# the ADC: one sweep of the 6 channels; the supply voltage drifts
def adc_value(+k: U32, +ch: U32) -> U32:
  Bool.pick(U32, U32.is_eq(ch, 3), (610 + (tri(k, 3000) / 50 : U32) : U32), Bool.pick(U32, U32.is_eq(ch, 6), (500 + tri(k, 100) : U32), (300 + (37 * ch : U32) : U32)))

def sim_adc(c: Nat, +k: U32, ad: AdcB) -> AdcB:
  match c:
    case 0n:
      ad
    case 1n+p:
      AdcB{+ch, vsup, vserv, smp} = ad
      sim_adc(p, k, adc_isr(ch, adc_value(k, ch), vsup, vserv, smp))

# the autopilot's side of exchange n: channel i's command, as a uint16_t
def ap_ch(+n: U32, +i: U32) -> U32:
  u16(((tri(((n * 7 : U32) + (100 * i : U32) : U32), 900) - 450 : U32) * 21 : U32))

def ap_byte.tail(+n: U32, +i: U32) -> U32:
  match i:
    case 18:
      u8(n)
    case 19:
      1
    case 20:
      u8(U32.shrn(n, 8n))
    case _:
      110

# byte i (below 22) of the frame
def ap_byte(+n: U32, +i: U32) -> U32:
  +c = ap_ch(n, U32.shr(i))
  Bool.pick(U32, U32.is_lt(i, 18), Bool.pick(U32, U32.is_eq(U32.and(i, 1), 0), u8(c), U32.shrn(c, 8n)), ap_byte.tail(n, i))

def ap_xor(c: Nat, +n: U32, +i: U32, +x: U32) -> U32:
  match c:
    case 0n:
      x
    case 1n+p:
      ap_xor(p, n, (i + 1 : U32), U32.xor(x, ap_byte(n, i)))

# the 23 bytes: hash what the fly-by-wire sends, then SIG_SPI
def spi_send(c: Nat, +n: U32, +i: U32, +ck: U32, +s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+p:
      +b = Bool.pick(U32, U32.is_eq(i, 22), ck, ap_byte(n, i))
      +s = S.x.set_h_spi(s, hash(S.x.h_spi(s), S.sp.spdr(s)))
      spi_send(p, n, (i + 1 : U32), ck, spi_isr(b, s))

def sim_spi.if(stall: Bool, +n: U32, +ck: U32, +s: S) -> S:
  match stall:
    case True{}:
      s
    case False{}:
      spi_send(23n, n, 0, ck, s)

# exchange n: the checksum is wrong for every 97th; exchanges 500 to 539 of
# every 600 do not happen
def sim_spi(+n: U32, +s: S) -> S:
  +m = (n % 600 : U32)
  +x = ap_xor(22n, n, 0, 0)
  +ck = Bool.pick(U32, U32.is_eq((n % 97 : U32), 96), U32.xor(x, 90), x)
  sim_spi.if(Bool.and(U32.is_ge(m, 500), U32.is_lt(m, 540)), n, ck, s)

def tick.spi(c: Bool, +k: U32, +s: S) -> S:
  match c:
    case True{}:
      sim_spi((k / 3 : U32), s)
    case False{}:
      s

# the servo compares in the tick
@unsafe def sim_servo.if(c: Bool, +s: S, wid: Array<U32>, ad: AdcB) -> W:
  match c:
    case True{}:
      sim_servo(servo_isr(W{s, wid, ad}))
    case False{}:
      W{S.x.set_snext(s, (S.x.snext(s) - 262144 : U32)), wid, ad}

@unsafe def sim_servo(w: W) -> W:
  W{+s, wid, ad} = w
  sim_servo.if(I32.is_lt(S.x.snext(s), 262144), s, wid, ad)

def tick.end(w: W) -> W:
  W{+s, wid, ad} = w
  W{S.x.set_now(s, (S.x.now(s) + 262144 : U32)), wid, ad}

def tick(w: W, +k: U32) -> W:
  W{+s, wid, ad} = w
  +s = sim_ppm(s)
  ad = sim_adc(6n, k, ad)
  w = fbw_loop(W{tick.spi(U32.is_eq((k % 3 : U32), 2), k, s), wid, ad})
  tick.end(sim_servo(w))

def ticks(c: Nat, +k: U32, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+p:
      ticks(p, (k + 1 : U32), tick(w, k))

# the state after fbw_init
def init_s() -> S:
  S{Ppm{0, 0, 0, 0, False{}, False{}, 0, 0, 0, 0, 0},
    Ch{0, 0, 0, 0, 0, 0, 0, 0, 0},
    Ch{0, 0, 0, 0, 0, 0, 0, 0, 0},
    Fbw{0, 0, 0, False{}, False{}, False{}, 0, 0, 0, 0},
    Spi{0, 0, 0, 0, False{}, False{}},
    Msg{0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0},
    Msg{0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0},
    Srv{0, 32768},
    Sim{150000, 0, 0, 0, 32768, 0, 0, 0}}

def show(w: W) -> String:
  W{+s, wid, ad} = w
  "servo " ++ U32.show(S.x.h_servo(s)) ++ " spi " ++ U32.show(S.x.h_spi(s))

def run(+n: Nat) -> String:
  ad : AdcB = AdcB{0, Buf{0, 0, Array.new(U32, 5n, 0)}, Buf{0, 0, Array.new(U32, 5n, 0)}, Array.new(U32, 3n, 0)}
  w : W = W{init_s(), Array.new(U32, 4n, 24000), ad}
  "runs " ++ Nat.show(n) ++ " " ++ show(ticks(n, 0, w))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(3500000n, List.length(&1, String, args))))
