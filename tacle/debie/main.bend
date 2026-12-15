# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's DEBIE, the debie1 benchmark (tacle/tacle-bench
# @ c6a0d73e47, bench/parallel/DEBIE: code/*.c, its test harness
# code/harness/harness.c and the x86 target code/arch/x86); deviations in
# tacle/README.md.
# Licence: the debie1 Terms of Use of May 2014 (LICENSES/tacle-debie-terms),
# not MIT; redistribution must impose them. Provenance: the DEBIE-1 instrument
# was developed by Patria Aviation Oy and its on-board software by Space
# Systems Finland Ltd; Tidorum Ltd extracted and modified the debie1 benchmark
# from that software. This file is that benchmark translated to Bend and
# modified as said below; it is not the original or complete form of the
# software. Any publication of it, or of data obtained with it, must say that
# it is based on the DEBIE-1 on-board software developed by Space Systems
# Finland Ltd for Patria Aviation Oy.
#
# debie: the on-board software of the DEBIE-1 space debris detector, run by
# its test harness on simulated hardware: telecommands (the TC interrupt's
# parity and validity checks, the TC task: settings, time, memory reads and
# patches, SU switching, acquisition start and stop), telemetry (register,
# science data and memory dump TM, two octets per TM interrupt), hits (the hit
# trigger interrupt's A/D conversions; the acquisition task's event record,
# classified with a float quality number and kept in the science data, the
# least valuable record giving way when it is full) and health monitoring (A/D
# voltage and temperature measurements, a code checksum, the SU self tests).
# The harness's A/D converter and event sensors take their values from its
# table of random octets; every check of the harness is counted and must pass.
# One run is one round of the harness's tests, from TC_ISR_Tests to
# SU_Self_Test_Tests; RUNS rounds run one after the other, as the harness's
# TARGET_REPEAT_TEST repeats them on the arm7-lpc2138-mam target (the x86
# target runs one), and each starts from the state the last one left, so its
# input differs (the random table goes on, internal_time counts on, the
# science data holds the last round's events); its work varies a little, as
# the monitoring cases run until 20 errors.
# The state of each module is a record (HA, HB, T, D below), telemetry_data
# and science_data are Arrays of their octets in the C's x86 layout,
# data_memory an Array of 64 K octets, event_queue an Array of event records.
# Prints the run count, the checks of all rounds, the failed checks (0) and a
# hash, h = h * 31 + x, of telemetry_data, science_data and data_memory after
# every round and of the round's checks, failed checks, internal_time,
# total_adc_hits and mail_overflows. RUNS is 20 times the number of
# command-line words.
#
# Left out, as they do nothing here: the harness's kernel, interrupt, delay
# and trace operations (TRACE_HARNESS is off) and the problem markers, the
# register writes the harness ignores (peak detector and delay counter resets,
# the A/D channel register update, the self test channel and the watchdog),
# ad_converting and EA; the functions never called (Init_DPU and its RAM tests,
# CopyProgramCode, GetVoltageStatus, Select*SwitchLevel, DAC_SelfTest); and
# Boot's paths for resets other than power-up, the only one that reaches it.

import Base

# C helpers
# ---------

# a < b and a >= b as C ints (two's complement in a U32)
def I32.is_lt(+a: U32, +b: U32) -> Bool:
  U32.is_lt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

def I32.is_ge(+a: U32, +b: U32) -> Bool:
  U32.is_ge(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

# (unsigned char) x, (unsigned short) x
def u8(x: U32) -> U32:
  (x .&. 255 : U32)

def u16(x: U32) -> U32:
  (x .&. 65535 : U32)

# a C condition as 1 or 0
def b2u(b: Bool) -> U32:
  Bool.to_u32(b)

# two results
type P2 is Data:
  P2{a: U32, b: U32}

# read-modify-write of an array slot
def arr.or.k(+i: U32, +v: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  a[i] <- (x .|. v : U32)

def arr.or(a: Array<U32>, +i: U32, +v: U32) -> Array<U32>:
  arr.or.k(i, v, a[i])

def arr.and.k(+i: U32, +v: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  a[i] <- (x .&. v : U32)

def arr.and(a: Array<U32>, +i: U32, +v: U32) -> Array<U32>:
  arr.and.k(i, v, a[i])

# a[i] = x for i in [i, i + n)
def arr.fill(n: Nat, +i: U32, +x: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      arr.fill(p, (i + 1 : U32), x, a[i] <- x)

type Ev is Data:
  Ev{quality_number: U32, classification: U32, SU_number: U32, hit_time: U32, SU_temperature_1: U32, SU_temperature_2: U32, plasma_1_plus: U32, plasma_1_minus: U32, piezo_1: U32, piezo_2: U32, plasma_2_plus: U32, rise_time: U32, delay_1: U32, delay_2: U32, delay_3: U32, checksum: U32}

def Ev.quality_number(e: Ev) -> U32:
  match e:
    case Ev{x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Ev.classification(e: Ev) -> U32:
  match e:
    case Ev{_, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Ev.SU_number(e: Ev) -> U32:
  match e:
    case Ev{_, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Ev.hit_time(e: Ev) -> U32:
  match e:
    case Ev{_, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Ev.SU_temperature_1(e: Ev) -> U32:
  match e:
    case Ev{_, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Ev.SU_temperature_2(e: Ev) -> U32:
  match e:
    case Ev{_, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _}:
      x

def Ev.plasma_1_plus(e: Ev) -> U32:
  match e:
    case Ev{_, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _}:
      x

def Ev.plasma_1_minus(e: Ev) -> U32:
  match e:
    case Ev{_, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _}:
      x

def Ev.piezo_1(e: Ev) -> U32:
  match e:
    case Ev{_, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _}:
      x

def Ev.piezo_2(e: Ev) -> U32:
  match e:
    case Ev{_, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _}:
      x

def Ev.plasma_2_plus(e: Ev) -> U32:
  match e:
    case Ev{_, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _}:
      x

def Ev.rise_time(e: Ev) -> U32:
  match e:
    case Ev{_, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _}:
      x

def Ev.delay_1(e: Ev) -> U32:
  match e:
    case Ev{_, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _}:
      x

def Ev.delay_2(e: Ev) -> U32:
  match e:
    case Ev{_, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _}:
      x

def Ev.delay_3(e: Ev) -> U32:
  match e:
    case Ev{_, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _}:
      x

def Ev.checksum(e: Ev) -> U32:
  match e:
    case Ev{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x}:
      x

def Ev.set_classification(e: Ev, x: U32) -> Ev:
  match e:
    case Ev{a0, _, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}:
      Ev{a0, x, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}

def Ev.set_quality_number(e: Ev, x: U32) -> Ev:
  match e:
    case Ev{_, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}:
      Ev{x, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15}

def Ev.set_checksum(e: Ev, x: U32) -> Ev:
  match e:
    case Ev{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, _}:
      Ev{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, x}

def Ev.zero() -> Ev:
  Ev{0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}

# byte b of the record as event_record_t lays it out in memory (28 octets,
# multi-octet fields little-endian; octets 3 and 27 are padding, always 0)
def Ev.byte(+e: Ev, b: U32) -> U32:
  match b:
    case 0:
      Ev.quality_number(e)
    case 1:
      Ev.classification(e)
    case 2:
      Ev.SU_number(e)
    case 4:
      u8(Ev.hit_time(e))
    case 5:
      u8((Ev.hit_time(e) >> 8n : U32))
    case 6:
      u8((Ev.hit_time(e) >> 16n : U32))
    case 7:
      (Ev.hit_time(e) >> 24n : U32)
    case 8:
      Ev.SU_temperature_1(e)
    case 9:
      Ev.SU_temperature_2(e)
    case 10:
      u8(Ev.plasma_1_plus(e))
    case 11:
      (Ev.plasma_1_plus(e) >> 8n : U32)
    case 12:
      u8(Ev.plasma_1_minus(e))
    case 13:
      (Ev.plasma_1_minus(e) >> 8n : U32)
    case 14:
      u8(Ev.piezo_1(e))
    case 15:
      (Ev.piezo_1(e) >> 8n : U32)
    case 16:
      u8(Ev.piezo_2(e))
    case 17:
      (Ev.piezo_2(e) >> 8n : U32)
    case 18:
      u8(Ev.plasma_2_plus(e))
    case 19:
      (Ev.plasma_2_plus(e) >> 8n : U32)
    case 20:
      Ev.rise_time(e)
    case 21:
      Ev.delay_1(e)
    case 22:
      u8(Ev.delay_2(e))
    case 23:
      (Ev.delay_2(e) >> 8n : U32)
    case 24:
      u8(Ev.delay_3(e))
    case 25:
      (Ev.delay_3(e) >> 8n : U32)
    case 26:
      Ev.checksum(e)
    case _:
      0

# the harness's A/D converter simulation (harness.c)
type HA is Data:
  HA{ad_conv_timer: U32, ad_conv_num: U32, ad_delay_rand: U32, ad_rand_index: U32, max_adc_hits: U32, ad_hit_rand_index: U32, total_adc_hits: U32, ad_random_failures: U32, ad_fail_index: U32, start_conversion_count: U32, ad_value: U32, end_of_adc_count: U32}

# the rest of the harness's simulated hardware and its checks (harness.c)
type HB is Data:
  HB{mail_overflows: U32, check_current_errors: U32, tc_msb: U32, tc_lsb: U32, tc_word: U32, tm_msb: U32, tm_lsb: U32, tc_timer_overflow: U32, hit_enabled: U32, trigger_flag: U32, event_flag: U32, trigger_source_0: U32, trigger_source_1: U32, msb_counter: U32, lsb1_counter: U32, lsb2_counter: U32, rise_time_counter: U32, sim_self_test: U32, self_test_pulse: U32, event_rand_index: U32, v_down_errors: U32, checks: U32, check_errors: U32, test_round: U32}

# tc_hand.c and telem.c
type T is Data:
  T{TC_state: U32, prev_TC_word: U32, prev_TC_address: U32, prev_TC_code: U32, TC_timeout: U32, memory_type: U32, address_MSB: U32, address_LSB: U32, memory_buffer_index: U32, write_checksum: U32, rc_TC_word: U32, rc_TC_address: U32, rc_TC_code: U32, max_events: U32, tp_reg: U32, tp_off: U32, te_reg: U32, te_off: U32, read_memory_checksum: U32, event_queue_length: U32, free_slot_index: U32}

# measure.c, health.c and hw_if.c
type D is Data:
  D{self_test_SU_number: U32, confirm_hit_result: U32, hit_budget: U32, hit_budget_left: U32, trigger_unit: U32, temp_meas_count: U32, voltage_meas_count: U32, checksum_count: U32, code_checksum: U32, self_test_flag: U32, ADC_channel_register: U32, internal_time: U32, health_mon_round: U32, s_w_reset: U32, SU_ctrl_register: U32, SU_self_test_channel: U32, failed_code_address: U32, failed_data_address: U32, memory_mode: U32, reference_checksum: U32, code_not_patched: U32}

# the whole machine: the scalars of the modules, then telemetry_data (bytes),
# science_data (bytes), data_memory, event_queue, the small arrays and the tables
type M is Type:
  M{ha: HA, hb: HB, t: T, d: D, tm: Array<U32>, sd: Array<U32>, dm: Array<U32>, eq: Array<Ev>, ar: Array<U32>, tb: Array<U32>}

def HA.ad_conv_timer(r: HA) -> U32:
  match r:
    case HA{x, _, _, _, _, _, _, _, _, _, _, _}:
      x

def HA.set_ad_conv_timer(r: HA, x: U32) -> HA:
  match r:
    case HA{_, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11}:
      HA{x, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11}

def HA.ad_conv_num(r: HA) -> U32:
  match r:
    case HA{_, x, _, _, _, _, _, _, _, _, _, _}:
      x

def HA.set_ad_conv_num(r: HA, x: U32) -> HA:
  match r:
    case HA{a0, _, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11}:
      HA{a0, x, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11}

def HA.ad_delay_rand(r: HA) -> U32:
  match r:
    case HA{_, _, x, _, _, _, _, _, _, _, _, _}:
      x

def HA.set_ad_delay_rand(r: HA, x: U32) -> HA:
  match r:
    case HA{a0, a1, _, a3, a4, a5, a6, a7, a8, a9, a10, a11}:
      HA{a0, a1, x, a3, a4, a5, a6, a7, a8, a9, a10, a11}

def HA.ad_rand_index(r: HA) -> U32:
  match r:
    case HA{_, _, _, x, _, _, _, _, _, _, _, _}:
      x

def HA.set_ad_rand_index(r: HA, x: U32) -> HA:
  match r:
    case HA{a0, a1, a2, _, a4, a5, a6, a7, a8, a9, a10, a11}:
      HA{a0, a1, a2, x, a4, a5, a6, a7, a8, a9, a10, a11}

def HA.max_adc_hits(r: HA) -> U32:
  match r:
    case HA{_, _, _, _, x, _, _, _, _, _, _, _}:
      x

def HA.set_max_adc_hits(r: HA, x: U32) -> HA:
  match r:
    case HA{a0, a1, a2, a3, _, a5, a6, a7, a8, a9, a10, a11}:
      HA{a0, a1, a2, a3, x, a5, a6, a7, a8, a9, a10, a11}

def HA.ad_hit_rand_index(r: HA) -> U32:
  match r:
    case HA{_, _, _, _, _, x, _, _, _, _, _, _}:
      x

def HA.set_ad_hit_rand_index(r: HA, x: U32) -> HA:
  match r:
    case HA{a0, a1, a2, a3, a4, _, a6, a7, a8, a9, a10, a11}:
      HA{a0, a1, a2, a3, a4, x, a6, a7, a8, a9, a10, a11}

def HA.total_adc_hits(r: HA) -> U32:
  match r:
    case HA{_, _, _, _, _, _, x, _, _, _, _, _}:
      x

def HA.set_total_adc_hits(r: HA, x: U32) -> HA:
  match r:
    case HA{a0, a1, a2, a3, a4, a5, _, a7, a8, a9, a10, a11}:
      HA{a0, a1, a2, a3, a4, a5, x, a7, a8, a9, a10, a11}

def HA.ad_random_failures(r: HA) -> U32:
  match r:
    case HA{_, _, _, _, _, _, _, x, _, _, _, _}:
      x

def HA.set_ad_random_failures(r: HA, x: U32) -> HA:
  match r:
    case HA{a0, a1, a2, a3, a4, a5, a6, _, a8, a9, a10, a11}:
      HA{a0, a1, a2, a3, a4, a5, a6, x, a8, a9, a10, a11}

def HA.ad_fail_index(r: HA) -> U32:
  match r:
    case HA{_, _, _, _, _, _, _, _, x, _, _, _}:
      x

def HA.set_ad_fail_index(r: HA, x: U32) -> HA:
  match r:
    case HA{a0, a1, a2, a3, a4, a5, a6, a7, _, a9, a10, a11}:
      HA{a0, a1, a2, a3, a4, a5, a6, a7, x, a9, a10, a11}

def HA.start_conversion_count(r: HA) -> U32:
  match r:
    case HA{_, _, _, _, _, _, _, _, _, x, _, _}:
      x

def HA.set_start_conversion_count(r: HA, x: U32) -> HA:
  match r:
    case HA{a0, a1, a2, a3, a4, a5, a6, a7, a8, _, a10, a11}:
      HA{a0, a1, a2, a3, a4, a5, a6, a7, a8, x, a10, a11}

def HA.ad_value(r: HA) -> U32:
  match r:
    case HA{_, _, _, _, _, _, _, _, _, _, x, _}:
      x

def HA.set_ad_value(r: HA, x: U32) -> HA:
  match r:
    case HA{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, _, a11}:
      HA{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, x, a11}

def HA.end_of_adc_count(r: HA) -> U32:
  match r:
    case HA{_, _, _, _, _, _, _, _, _, _, _, x}:
      x

def HA.set_end_of_adc_count(r: HA, x: U32) -> HA:
  match r:
    case HA{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, _}:
      HA{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, x}

def HB.mail_overflows(r: HB) -> U32:
  match r:
    case HB{x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def HB.set_mail_overflows(r: HB, x: U32) -> HB:
  match r:
    case HB{_, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{x, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.check_current_errors(r: HB) -> U32:
  match r:
    case HB{_, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def HB.set_check_current_errors(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, _, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, x, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.tc_msb(r: HB) -> U32:
  match r:
    case HB{_, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def HB.set_tc_msb(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, _, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, x, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.tc_lsb(r: HB) -> U32:
  match r:
    case HB{_, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def HB.set_tc_lsb(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, _, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, x, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.tc_word(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def HB.set_tc_word(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, _, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, x, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.set_tm_msb(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, _, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, x, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.set_tm_lsb(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, _, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, x, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.tc_timer_overflow(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def HB.set_tc_timer_overflow(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, _, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, x, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.hit_enabled(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def HB.set_hit_enabled(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, _, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, x, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.trigger_flag(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def HB.set_trigger_flag(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, _, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, x, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.event_flag(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def HB.set_event_flag(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, _, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, x, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.trigger_source_0(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def HB.set_trigger_source_0(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, _, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, x, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.trigger_source_1(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _}:
      x

def HB.set_trigger_source_1(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, _, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, x, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.msb_counter(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _}:
      x

def HB.set_msb_counter(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, _, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, x, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.lsb1_counter(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _}:
      x

def HB.set_lsb1_counter(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, _, a15, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, x, a15, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.lsb2_counter(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _}:
      x

def HB.set_lsb2_counter(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, _, a16, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, x, a16, a17, a18, a19, a20, a21, a22, a23}

def HB.rise_time_counter(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _}:
      x

def HB.set_rise_time_counter(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, _, a17, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, x, a17, a18, a19, a20, a21, a22, a23}

def HB.sim_self_test(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _}:
      x

def HB.set_sim_self_test(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, _, a18, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, x, a18, a19, a20, a21, a22, a23}

def HB.self_test_pulse(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _}:
      x

def HB.set_self_test_pulse(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, _, a19, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, x, a19, a20, a21, a22, a23}

def HB.event_rand_index(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _}:
      x

def HB.set_event_rand_index(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, _, a20, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, x, a20, a21, a22, a23}

def HB.v_down_errors(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _}:
      x

def HB.set_v_down_errors(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, _, a21, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, x, a21, a22, a23}

def HB.checks(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _}:
      x

def HB.set_checks(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, _, a22, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, x, a22, a23}

def HB.check_errors(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _}:
      x

def HB.set_check_errors(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, _, a23}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, x, a23}

def HB.test_round(r: HB) -> U32:
  match r:
    case HB{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x}:
      x

def HB.set_test_round(r: HB, x: U32) -> HB:
  match r:
    case HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, _}:
      HB{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, x}

def T.TC_state(r: T) -> U32:
  match r:
    case T{x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def T.set_TC_state(r: T, x: U32) -> T:
  match r:
    case T{_, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      T{x, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def T.set_prev_TC_word(r: T, x: U32) -> T:
  match r:
    case T{a0, _, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      T{a0, x, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def T.prev_TC_address(r: T) -> U32:
  match r:
    case T{_, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def T.set_prev_TC_address(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, _, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      T{a0, a1, x, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def T.set_prev_TC_code(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, _, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      T{a0, a1, a2, x, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def T.TC_timeout(r: T) -> U32:
  match r:
    case T{_, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def T.set_TC_timeout(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, _, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      T{a0, a1, a2, a3, x, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def T.memory_type(r: T) -> U32:
  match r:
    case T{_, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def T.set_memory_type(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, _, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      T{a0, a1, a2, a3, a4, x, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def T.address_MSB(r: T) -> U32:
  match r:
    case T{_, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def T.set_address_MSB(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, a5, _, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      T{a0, a1, a2, a3, a4, a5, x, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def T.address_LSB(r: T) -> U32:
  match r:
    case T{_, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def T.set_address_LSB(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, a5, a6, _, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      T{a0, a1, a2, a3, a4, a5, a6, x, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def T.memory_buffer_index(r: T) -> U32:
  match r:
    case T{_, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def T.set_memory_buffer_index(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, a5, a6, a7, _, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      T{a0, a1, a2, a3, a4, a5, a6, a7, x, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def T.write_checksum(r: T) -> U32:
  match r:
    case T{_, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _}:
      x

def T.set_write_checksum(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, a5, a6, a7, a8, _, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      T{a0, a1, a2, a3, a4, a5, a6, a7, a8, x, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def T.set_rc_TC_word(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, _, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, x, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def T.set_rc_TC_address(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, _, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, x, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def T.set_rc_TC_code(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, _, a13, a14, a15, a16, a17, a18, a19, a20}:
      T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, x, a13, a14, a15, a16, a17, a18, a19, a20}

def T.max_events(r: T) -> U32:
  match r:
    case T{_, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _}:
      x

def T.set_max_events(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, _, a14, a15, a16, a17, a18, a19, a20}:
      T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, x, a14, a15, a16, a17, a18, a19, a20}

def T.tp_reg(r: T) -> U32:
  match r:
    case T{_, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _}:
      x

def T.set_tp_reg(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, _, a15, a16, a17, a18, a19, a20}:
      T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, x, a15, a16, a17, a18, a19, a20}

def T.tp_off(r: T) -> U32:
  match r:
    case T{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _}:
      x

def T.set_tp_off(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, _, a16, a17, a18, a19, a20}:
      T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, x, a16, a17, a18, a19, a20}

def T.set_te_reg(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, _, a17, a18, a19, a20}:
      T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, x, a17, a18, a19, a20}

def T.te_off(r: T) -> U32:
  match r:
    case T{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _}:
      x

def T.set_te_off(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, _, a18, a19, a20}:
      T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, x, a18, a19, a20}

def T.read_memory_checksum(r: T) -> U32:
  match r:
    case T{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _}:
      x

def T.set_read_memory_checksum(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, _, a19, a20}:
      T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, x, a19, a20}

def T.event_queue_length(r: T) -> U32:
  match r:
    case T{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _}:
      x

def T.set_event_queue_length(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, _, a20}:
      T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, x, a20}

def T.free_slot_index(r: T) -> U32:
  match r:
    case T{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x}:
      x

def T.set_free_slot_index(r: T, x: U32) -> T:
  match r:
    case T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, _}:
      T{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, x}

def D.self_test_SU_number(r: D) -> U32:
  match r:
    case D{x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def D.set_self_test_SU_number(r: D, x: U32) -> D:
  match r:
    case D{_, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      D{x, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def D.confirm_hit_result(r: D) -> U32:
  match r:
    case D{_, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def D.set_confirm_hit_result(r: D, x: U32) -> D:
  match r:
    case D{a0, _, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      D{a0, x, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def D.hit_budget(r: D) -> U32:
  match r:
    case D{_, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def D.hit_budget_left(r: D) -> U32:
  match r:
    case D{_, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def D.set_hit_budget_left(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, _, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      D{a0, a1, a2, x, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def D.set_trigger_unit(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, a3, _, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      D{a0, a1, a2, a3, x, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def D.temp_meas_count(r: D) -> U32:
  match r:
    case D{_, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def D.set_temp_meas_count(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, a3, a4, _, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      D{a0, a1, a2, a3, a4, x, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def D.voltage_meas_count(r: D) -> U32:
  match r:
    case D{_, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def D.set_voltage_meas_count(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, a3, a4, a5, _, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      D{a0, a1, a2, a3, a4, a5, x, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def D.checksum_count(r: D) -> U32:
  match r:
    case D{_, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def D.set_checksum_count(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, a3, a4, a5, a6, _, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      D{a0, a1, a2, a3, a4, a5, a6, x, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def D.code_checksum(r: D) -> U32:
  match r:
    case D{_, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def D.set_code_checksum(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, a3, a4, a5, a6, a7, _, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      D{a0, a1, a2, a3, a4, a5, a6, a7, x, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def D.set_self_test_flag(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, a3, a4, a5, a6, a7, a8, _, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      D{a0, a1, a2, a3, a4, a5, a6, a7, a8, x, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def D.ADC_channel_register(r: D) -> U32:
  match r:
    case D{_, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _, _}:
      x

def D.set_ADC_channel_register(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, _, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, x, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def D.internal_time(r: D) -> U32:
  match r:
    case D{_, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _, _}:
      x

def D.set_internal_time(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, _, a12, a13, a14, a15, a16, a17, a18, a19, a20}:
      D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, x, a12, a13, a14, a15, a16, a17, a18, a19, a20}

def D.health_mon_round(r: D) -> U32:
  match r:
    case D{_, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _, _}:
      x

def D.set_health_mon_round(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, _, a13, a14, a15, a16, a17, a18, a19, a20}:
      D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, x, a13, a14, a15, a16, a17, a18, a19, a20}

def D.s_w_reset(r: D) -> U32:
  match r:
    case D{_, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _, _}:
      x

def D.set_s_w_reset(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, _, a14, a15, a16, a17, a18, a19, a20}:
      D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, x, a14, a15, a16, a17, a18, a19, a20}

def D.SU_ctrl_register(r: D) -> U32:
  match r:
    case D{_, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _, _}:
      x

def D.set_SU_ctrl_register(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, _, a15, a16, a17, a18, a19, a20}:
      D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, x, a15, a16, a17, a18, a19, a20}

def D.SU_self_test_channel(r: D) -> U32:
  match r:
    case D{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _, _}:
      x

def D.set_SU_self_test_channel(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, _, a16, a17, a18, a19, a20}:
      D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, x, a16, a17, a18, a19, a20}

def D.failed_code_address(r: D) -> U32:
  match r:
    case D{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _, _}:
      x

def D.failed_data_address(r: D) -> U32:
  match r:
    case D{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _, _}:
      x

def D.memory_mode(r: D) -> U32:
  match r:
    case D{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _, _}:
      x

def D.set_memory_mode(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, _, a19, a20}:
      D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, x, a19, a20}

def D.reference_checksum(r: D) -> U32:
  match r:
    case D{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x, _}:
      x

def D.set_reference_checksum(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, _, a20}:
      D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, x, a20}

def D.code_not_patched(r: D) -> U32:
  match r:
    case D{_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x}:
      x

def D.set_code_not_patched(r: D, x: U32) -> D:
  match r:
    case D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, _}:
      D{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, x}

def M.set_ad_conv_timer(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{HA.set_ad_conv_timer(ha, x), hb, t, d, tm, sd, dm, eq, ar, tb}

def M.set_ad_conv_num(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{HA.set_ad_conv_num(ha, x), hb, t, d, tm, sd, dm, eq, ar, tb}

def M.max_adc_hits(m: M) -> M & U32:
  match m:
    case M{+ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, HA.max_adc_hits(ha))

def M.set_max_adc_hits(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{HA.set_max_adc_hits(ha, x), hb, t, d, tm, sd, dm, eq, ar, tb}

def M.total_adc_hits(m: M) -> M & U32:
  match m:
    case M{+ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, HA.total_adc_hits(ha))

def M.set_total_adc_hits(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{HA.set_total_adc_hits(ha, x), hb, t, d, tm, sd, dm, eq, ar, tb}

def M.ad_random_failures(m: M) -> M & U32:
  match m:
    case M{+ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, HA.ad_random_failures(ha))

def M.set_ad_random_failures(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{HA.set_ad_random_failures(ha, x), hb, t, d, tm, sd, dm, eq, ar, tb}

def M.set_start_conversion_count(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{HA.set_start_conversion_count(ha, x), hb, t, d, tm, sd, dm, eq, ar, tb}

def M.set_end_of_adc_count(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{HA.set_end_of_adc_count(ha, x), hb, t, d, tm, sd, dm, eq, ar, tb}

def M.check_current_errors(m: M) -> M & U32:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, HB.check_current_errors(hb))

def M.set_check_current_errors(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_check_current_errors(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.tc_msb(m: M) -> M & U32:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, HB.tc_msb(hb))

def M.set_tc_msb(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_tc_msb(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.tc_lsb(m: M) -> M & U32:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, HB.tc_lsb(hb))

def M.set_tc_lsb(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_tc_lsb(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.tc_word(m: M) -> M & U32:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, HB.tc_word(hb))

def M.set_tc_word(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_tc_word(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.set_tm_msb(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_tm_msb(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.set_tm_lsb(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_tm_lsb(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.tc_timer_overflow(m: M) -> M & U32:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, HB.tc_timer_overflow(hb))

def M.set_tc_timer_overflow(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_tc_timer_overflow(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.set_hit_enabled(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_hit_enabled(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.trigger_flag(m: M) -> M & U32:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, HB.trigger_flag(hb))

def M.set_trigger_flag(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_trigger_flag(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.event_flag(m: M) -> M & U32:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, HB.event_flag(hb))

def M.set_event_flag(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_event_flag(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.set_trigger_source_0(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_trigger_source_0(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.set_trigger_source_1(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_trigger_source_1(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.set_msb_counter(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_msb_counter(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.set_lsb1_counter(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_lsb1_counter(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.set_lsb2_counter(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_lsb2_counter(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.rise_time_counter(m: M) -> M & U32:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, HB.rise_time_counter(hb))

def M.set_rise_time_counter(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_rise_time_counter(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.set_sim_self_test(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_sim_self_test(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.set_self_test_pulse(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_self_test_pulse(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.v_down_errors(m: M) -> M & U32:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, HB.v_down_errors(hb))

def M.set_v_down_errors(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_v_down_errors(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.checks(m: M) -> M & U32:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, HB.checks(hb))

def M.set_checks(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_checks(hb, x), t, d, tm, sd, dm, eq, ar, tb}

def M.check_errors(m: M) -> M & U32:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, HB.check_errors(hb))

def M.TC_state(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, T.TC_state(t))

def M.set_TC_state(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_TC_state(t, x), d, tm, sd, dm, eq, ar, tb}

def M.set_prev_TC_word(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_prev_TC_word(t, x), d, tm, sd, dm, eq, ar, tb}

def M.prev_TC_address(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, T.prev_TC_address(t))

def M.set_prev_TC_address(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_prev_TC_address(t, x), d, tm, sd, dm, eq, ar, tb}

def M.set_prev_TC_code(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_prev_TC_code(t, x), d, tm, sd, dm, eq, ar, tb}

def M.TC_timeout(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, T.TC_timeout(t))

def M.set_TC_timeout(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_TC_timeout(t, x), d, tm, sd, dm, eq, ar, tb}

def M.memory_type(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, T.memory_type(t))

def M.set_memory_type(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_memory_type(t, x), d, tm, sd, dm, eq, ar, tb}

def M.address_MSB(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, T.address_MSB(t))

def M.set_address_MSB(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_address_MSB(t, x), d, tm, sd, dm, eq, ar, tb}

def M.address_LSB(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, T.address_LSB(t))

def M.set_address_LSB(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_address_LSB(t, x), d, tm, sd, dm, eq, ar, tb}

def M.memory_buffer_index(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, T.memory_buffer_index(t))

def M.set_memory_buffer_index(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_memory_buffer_index(t, x), d, tm, sd, dm, eq, ar, tb}

def M.write_checksum(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, T.write_checksum(t))

def M.set_write_checksum(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_write_checksum(t, x), d, tm, sd, dm, eq, ar, tb}

def M.set_rc_TC_word(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_rc_TC_word(t, x), d, tm, sd, dm, eq, ar, tb}

def M.set_rc_TC_address(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_rc_TC_address(t, x), d, tm, sd, dm, eq, ar, tb}

def M.set_rc_TC_code(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_rc_TC_code(t, x), d, tm, sd, dm, eq, ar, tb}

def M.max_events(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, T.max_events(t))

def M.set_max_events(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_max_events(t, x), d, tm, sd, dm, eq, ar, tb}

def M.tp_reg(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, T.tp_reg(t))

def M.set_tp_reg(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_tp_reg(t, x), d, tm, sd, dm, eq, ar, tb}

def M.tp_off(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, T.tp_off(t))

def M.set_tp_off(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_tp_off(t, x), d, tm, sd, dm, eq, ar, tb}

def M.set_te_reg(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_te_reg(t, x), d, tm, sd, dm, eq, ar, tb}

def M.te_off(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, T.te_off(t))

def M.set_te_off(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_te_off(t, x), d, tm, sd, dm, eq, ar, tb}

def M.read_memory_checksum(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, T.read_memory_checksum(t))

def M.set_read_memory_checksum(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_read_memory_checksum(t, x), d, tm, sd, dm, eq, ar, tb}

def M.event_queue_length(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, T.event_queue_length(t))

def M.set_event_queue_length(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_event_queue_length(t, x), d, tm, sd, dm, eq, ar, tb}

def M.free_slot_index(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, T.free_slot_index(t))

def M.set_free_slot_index(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, T.set_free_slot_index(t, x), d, tm, sd, dm, eq, ar, tb}

def M.self_test_SU_number(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.self_test_SU_number(d))

def M.set_self_test_SU_number(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_self_test_SU_number(d, x), tm, sd, dm, eq, ar, tb}

def M.confirm_hit_result(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.confirm_hit_result(d))

def M.set_confirm_hit_result(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_confirm_hit_result(d, x), tm, sd, dm, eq, ar, tb}

def M.hit_budget(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.hit_budget(d))

def M.hit_budget_left(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.hit_budget_left(d))

def M.set_hit_budget_left(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_hit_budget_left(d, x), tm, sd, dm, eq, ar, tb}

def M.set_trigger_unit(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_trigger_unit(d, x), tm, sd, dm, eq, ar, tb}

def M.temp_meas_count(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.temp_meas_count(d))

def M.set_temp_meas_count(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_temp_meas_count(d, x), tm, sd, dm, eq, ar, tb}

def M.voltage_meas_count(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.voltage_meas_count(d))

def M.set_voltage_meas_count(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_voltage_meas_count(d, x), tm, sd, dm, eq, ar, tb}

def M.checksum_count(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.checksum_count(d))

def M.set_checksum_count(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_checksum_count(d, x), tm, sd, dm, eq, ar, tb}

def M.code_checksum(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.code_checksum(d))

def M.set_code_checksum(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_code_checksum(d, x), tm, sd, dm, eq, ar, tb}

def M.set_self_test_flag(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_self_test_flag(d, x), tm, sd, dm, eq, ar, tb}

def M.ADC_channel_register(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.ADC_channel_register(d))

def M.set_ADC_channel_register(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_ADC_channel_register(d, x), tm, sd, dm, eq, ar, tb}

def M.internal_time(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.internal_time(d))

def M.set_internal_time(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_internal_time(d, x), tm, sd, dm, eq, ar, tb}

def M.health_mon_round(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.health_mon_round(d))

def M.set_health_mon_round(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_health_mon_round(d, x), tm, sd, dm, eq, ar, tb}

def M.s_w_reset(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.s_w_reset(d))

def M.set_s_w_reset(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_s_w_reset(d, x), tm, sd, dm, eq, ar, tb}

def M.SU_ctrl_register(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.SU_ctrl_register(d))

def M.set_SU_ctrl_register(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_SU_ctrl_register(d, x), tm, sd, dm, eq, ar, tb}

def M.memory_mode(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.memory_mode(d))

def M.set_memory_mode(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_memory_mode(d, x), tm, sd, dm, eq, ar, tb}

def M.reference_checksum(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.reference_checksum(d))

def M.set_reference_checksum(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_reference_checksum(d, x), tm, sd, dm, eq, ar, tb}

def M.code_not_patched(m: M) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, D.code_not_patched(d))

def M.set_code_not_patched(m: M, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_code_not_patched(d, x), tm, sd, dm, eq, ar, tb}
def M.inc_ad_conv_timer(m: M) -> M:
  match m:
    case M{+ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{HA.set_ad_conv_timer(ha, (HA.ad_conv_timer(ha) + 1 : U32)), hb, t, d, tm, sd, dm, eq, ar, tb}

def M.dec_max_adc_hits(m: M) -> M:
  match m:
    case M{+ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{HA.set_max_adc_hits(ha, (HA.max_adc_hits(ha) - 1 : U32)), hb, t, d, tm, sd, dm, eq, ar, tb}

def M.inc_total_adc_hits(m: M) -> M:
  match m:
    case M{+ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{HA.set_total_adc_hits(ha, (HA.total_adc_hits(ha) + 1 : U32)), hb, t, d, tm, sd, dm, eq, ar, tb}

def M.dec_ad_random_failures(m: M) -> M:
  match m:
    case M{+ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{HA.set_ad_random_failures(ha, (HA.ad_random_failures(ha) - 1 : U32)), hb, t, d, tm, sd, dm, eq, ar, tb}

def M.inc_mail_overflows(m: M) -> M:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_mail_overflows(hb, (HB.mail_overflows(hb) + 1 : U32)), t, d, tm, sd, dm, eq, ar, tb}

def M.inc_checks(m: M) -> M:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_checks(hb, (HB.checks(hb) + 1 : U32)), t, d, tm, sd, dm, eq, ar, tb}

def M.inc_check_errors(m: M) -> M:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_check_errors(hb, (HB.check_errors(hb) + 1 : U32)), t, d, tm, sd, dm, eq, ar, tb}

def M.inc_test_round(m: M) -> M:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, HB.set_test_round(hb, (HB.test_round(hb) + 1 : U32)), t, d, tm, sd, dm, eq, ar, tb}

def M.inc_internal_time(m: M) -> M:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_internal_time(d, (D.internal_time(d) + 1 : U32)), tm, sd, dm, eq, ar, tb}

def M.tm.k(ha: HA, hb: HB, t: T, d: D, sd: Array<U32>, dm: Array<U32>, eq: Array<Ev>, ar: Array<U32>, tb: Array<U32>, r: Array<U32> & U32) -> M & U32:
  (tm, +x) = r
  (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, x)

# tm[i]
def M.tm(m: M, +i: U32) -> M & U32:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M.tm.k(ha, hb, t, d, sd, dm, eq, ar, tb, tm[i])

# tm[i] = x
def M.set_tm(m: M, +i: U32, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, Array.set(U32, tm, i, x), sd, dm, eq, ar, tb}

# tm[i] .|.= x
def M.or_tm(m: M, +i: U32, +x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, arr.or(tm, i, x), sd, dm, eq, ar, tb}

# tm[i] .&.= x
def M.and_tm(m: M, +i: U32, +x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, arr.and(tm, i, x), sd, dm, eq, ar, tb}

def M.sd.k(ha: HA, hb: HB, t: T, d: D, tm: Array<U32>, dm: Array<U32>, eq: Array<Ev>, ar: Array<U32>, tb: Array<U32>, r: Array<U32> & U32) -> M & U32:
  (sd, +x) = r
  (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, x)

# sd[i]
def M.sd(m: M, +i: U32) -> M & U32:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M.sd.k(ha, hb, t, d, tm, dm, eq, ar, tb, sd[i])

# sd[i] = x
def M.set_sd(m: M, +i: U32, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, tm, Array.set(U32, sd, i, x), dm, eq, ar, tb}

def M.dm.k(ha: HA, hb: HB, t: T, d: D, tm: Array<U32>, sd: Array<U32>, eq: Array<Ev>, ar: Array<U32>, tb: Array<U32>, r: Array<U32> & U32) -> M & U32:
  (dm, +x) = r
  (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, x)

# dm[i]
def M.dm(m: M, +i: U32) -> M & U32:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M.dm.k(ha, hb, t, d, tm, sd, eq, ar, tb, dm[i])

# dm[i] = x
def M.set_dm(m: M, +i: U32, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, tm, sd, Array.set(U32, dm, i, x), eq, ar, tb}

def M.ar.k(ha: HA, hb: HB, t: T, d: D, tm: Array<U32>, sd: Array<U32>, dm: Array<U32>, eq: Array<Ev>, tb: Array<U32>, r: Array<U32> & U32) -> M & U32:
  (ar, +x) = r
  (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, x)

# ar[i]
def M.ar(m: M, +i: U32) -> M & U32:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M.ar.k(ha, hb, t, d, tm, sd, dm, eq, tb, ar[i])

# ar[i] = x
def M.set_ar(m: M, +i: U32, x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, tm, sd, dm, eq, Array.set(U32, ar, i, x), tb}

def M.tb.k(ha: HA, hb: HB, t: T, d: D, tm: Array<U32>, sd: Array<U32>, dm: Array<U32>, eq: Array<Ev>, ar: Array<U32>, r: Array<U32> & U32) -> M & U32:
  (tb, +x) = r
  (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, x)

# tb[i]
def M.tb(m: M, +i: U32) -> M & U32:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M.tb.k(ha, hb, t, d, tm, sd, dm, eq, ar, tb[i])

# little-endian multi-octet stores
def arr.set16(a: Array<U32>, +i: U32, +x: U32) -> Array<U32>:
  a[i] <- u8(x)
  a[(i + 1 : U32)] <- u8((x >> 8n : U32))

def arr.set32(a: Array<U32>, +i: U32, +x: U32) -> Array<U32>:
  a[i] <- u8(x)
  a[(i + 1 : U32)] <- u8((x >> 8n : U32))
  a[(i + 2 : U32)] <- u8((x >> 16n : U32))
  a[(i + 3 : U32)] <- (x >> 24n : U32)

# little-endian multi-octet loads
def arr.get16.hi(+lo: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +hi) = r
  (a, ((hi << 8n) .|. lo : U32))

def arr.get16.lo(+i: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +lo) = r
  arr.get16.hi(lo, a[(i + 1 : U32)])

def arr.get16(a: Array<U32>, +i: U32) -> Array<U32> & U32:
  arr.get16.lo(i, a[i])

def arr.get32.hi(+lo: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +hi) = r
  (a, ((hi << 16n) .|. lo : U32))

def arr.get32.lo(+i: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +lo) = r
  arr.get32.hi(lo, arr.get16(a, (i + 2 : U32)))

def arr.get32(a: Array<U32>, +i: U32) -> Array<U32> & U32:
  arr.get32.lo(i, arr.get16(a, i))

# five consecutive octets
type L5 is Data:
  L5{a: U32, b: U32, c: U32, d: U32, e: U32}

def arr.l5.e(+a0: U32, +a1: U32, +a2: U32, +a3: U32, r: Array<U32> & U32) -> Array<U32> & L5:
  (a, +x) = r
  (a, L5{a0, a1, a2, a3, x})

def arr.l5.d(+i: U32, +a0: U32, +a1: U32, +a2: U32, r: Array<U32> & U32) -> Array<U32> & L5:
  (a, +x) = r
  arr.l5.e(a0, a1, a2, x, a[(i + 4 : U32)])

def arr.l5.c(+i: U32, +a0: U32, +a1: U32, r: Array<U32> & U32) -> Array<U32> & L5:
  (a, +x) = r
  arr.l5.d(i, a0, a1, x, a[(i + 3 : U32)])

def arr.l5.b(+i: U32, +a0: U32, r: Array<U32> & U32) -> Array<U32> & L5:
  (a, +x) = r
  arr.l5.c(i, a0, x, a[(i + 2 : U32)])

def arr.l5.a(+i: U32, r: Array<U32> & U32) -> Array<U32> & L5:
  (a, +x) = r
  arr.l5.b(i, x, a[(i + 1 : U32)])

def arr.l5(a: Array<U32>, +i: U32) -> Array<U32> & L5:
  arr.l5.a(i, a[i])

# the same at the machine level
def M.tm.k16(ha: HA, hb: HB, t: T, d: D, sd: Array<U32>, dm: Array<U32>, eq: Array<Ev>, ar: Array<U32>, tb: Array<U32>, r: Array<U32> & U32) -> M & U32:
  (tm, +x) = r
  (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, x)

def M.tm16(m: M, +i: U32) -> M & U32:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M.tm.k16(ha, hb, t, d, sd, dm, eq, ar, tb, arr.get16(tm, i))

def M.tm_l5.k(ha: HA, hb: HB, t: T, d: D, sd: Array<U32>, dm: Array<U32>, eq: Array<Ev>, ar: Array<U32>, tb: Array<U32>, r: Array<U32> & L5) -> M & L5:
  (tm, +x) = r
  (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, x)

def M.tm_l5(m: M, +i: U32) -> M & L5:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M.tm_l5.k(ha, hb, t, d, sd, dm, eq, ar, tb, arr.l5(tm, i))

def M.set_tm16(m: M, +i: U32, +x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, arr.set16(tm, i, x), sd, dm, eq, ar, tb}

def M.set_tm32(m: M, +i: U32, +x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, arr.set32(tm, i, x), sd, dm, eq, ar, tb}

def M.set_sd16(m: M, +i: U32, +x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, tm, arr.set16(sd, i, x), dm, eq, ar, tb}

# ar[i] and ar[j]
def M.ar2.k2(+x: U32, r: M & U32) -> M & P2:
  match r:
    case (m, +y):
      (m, P2{x, y})

def M.ar2.k1(+j: U32, r: M & U32) -> M & P2:
  match r:
    case (m, +x):
      M.ar2.k2(x, M.ar(m, j))

def M.ar2(m: M, +i: U32, +j: U32) -> M & P2:
  M.ar2.k1(j, M.ar(m, i))

# event_queue[i]
def M.eq.k(ha: HA, hb: HB, t: T, d: D, tm: Array<U32>, sd: Array<U32>, dm: Array<U32>, ar: Array<U32>, tb: Array<U32>, r: Array<Ev> & Ev) -> M & Ev:
  (eq, +x) = r
  (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, x)

def M.eq(m: M, +i: U32) -> M & Ev:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M.eq.k(ha, hb, t, d, tm, sd, dm, ar, tb, Array.get(Ev, eq, i))

def M.set_eq(m: M, +i: U32, x: Ev) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, tm, sd, dm, Array.set(Ev, eq, i, x), ar, tb}

# a byte through a telemetry pointer: region 0 is telemetry_data, 1
# science_data, 2 data_memory
def M.ptr(m: M, +reg: U32, +off: U32) -> M & U32:
  match reg:
    case 0:
      M.tm(m, off)
    case 1:
      M.sd(m, off)
    case _:
      M.dm(m, off)

# STRUCT_ASSIGN(science_data.event[i], e): the record's 28 octets into sd
def sd.put_ev(n: Nat, +k: U32, +base: U32, +e: Ev, sd: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      sd
    case 1n+p:
      sd.put_ev(p, (k + 1 : U32), base, e, sd[(base + k : U32)] <- Ev.byte(e, k))

def M.put_ev(m: M, +i: U32, +e: Ev) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, tm, sd.put_ev(28n, 0, (44 + 28 * i : U32), e, sd), dm, eq, ar, tb}

# The harness's checks (harness.c: Check_Zero, Check_Nonzero, Check)
# -----------------------------------------------------------------

@unsafe def Check.k(c: Bool, m: M) -> M:
  match c:
    case True{}:
      m
    case False{}:
      M.inc_check_errors(m)

# Check (c): counts a check and, if c is false, a failed one
@unsafe def Check(m: M, c: Bool) -> M:
  Check.k(c, M.inc_checks(m))

# Check (x == v), on a value read from the machine
@unsafe def chk.eq(r: M & U32, +v: U32) -> M:
  match r:
    case (m, +x):
      Check(m, U32.is_eq(x, v))

# Check_Zero (x & mask)
@unsafe def chk.zero(r: M & U32, +mask: U32) -> M:
  match r:
    case (m, +x):
      Check(m, U32.is_eq((x .&. mask : U32), 0))

# Check_Nonzero (x & mask)
@unsafe def chk.nonzero(r: M & U32, +mask: U32) -> M:
  match r:
    case (m, +x):
      Check(m, U32.is_ne((x .&. mask : U32), 0))

# Check_No_Errors: telemetry_data.error_status is 0
@unsafe def Check_No_Errors(m: M) -> M:
  chk.eq(M.tm(m, 0), 0)

# The harness's simulated hardware (harness.c)
# ============================================
# The kernel, interrupt and delay operations of the harness only print a trace
# when TRACE_HARNESS is defined (it is not): they do nothing and are left out.

# Mailboxes: SendTaskMail, WaitMail, FlushMail
# --------------------------------------------

@unsafe def SendTaskMail.k(r: M & U32, +box: U32, +message: U32) -> M:
  match r:
    case (m, 0):
      M.set_ar(M.set_ar(m, box, message), (8 + box : U32), 1)
    case (m, +c):
      M.set_ar(M.inc_mail_overflows(m), (8 + box : U32), (c + 1 : U32))

@unsafe def SendTaskMail(m: M, +box: U32, +message: U32) -> M:
  SendTaskMail.k(M.ar(m, (8 + box : U32)), box, u16(message))

@unsafe def WaitMail.got(r: M & U32) -> M & P2:
  match r:
    case (m, +x):
      (m, P2{1, x})

@unsafe def WaitMail.k(r: M & U32, +box: U32) -> M & P2:
  match r:
    case (m, 0):
      (m, P2{4, 0})
    case (m, +c):
      WaitMail.got(M.ar(M.set_ar(m, (8 + box : U32), (c - 1 : U32)), box))

# WaitMail: (execution_result, message); MSG_RECEIVED is 1, TIMEOUT_OCCURRED 4
@unsafe def WaitMail(m: M, +box: U32) -> M & P2:
  WaitMail.k(M.ar(m, (8 + box : U32)), box)

def FlushMail(m: M, +box: U32) -> M:
  M.set_ar(m, (8 + box : U32), 0)

# Check_Current: the HV status of an SU, wrong while check_current_errors last
# ----------------------------------------------------------------------------

def Check_Current.val(bits: U32) -> U32:
  match bits:
    case 3:
      1
    case 12:
      4
    case 48:
      16
    case 192:
      64
    case _:
      0

@unsafe def Check_Current.k(r: M & U32, +val: U32) -> M & U32:
  match r:
    case (m, 0):
      (m, val)
    case (m, +n):
      (M.set_check_current_errors(m, (n - 1 : U32)), u8(U32.not(val)))

@unsafe def Check_Current(m: M, +bits: U32) -> M & U32:
  Check_Current.k(M.check_current_errors(m), Check_Current.val(bits))

# Reboot: a checksum reset makes reference_checksum the computed checksum
# -----------------------------------------------------------------------

@unsafe def Reboot.set(r: M & U32) -> M:
  match r:
    case (m, +x):
      M.set_reference_checksum(m, x)

@unsafe def Reboot.k(c: Bool, m: M) -> M:
  match c:
    case True{}:
      Reboot.set(M.code_checksum(m))
    case False{}:
      m

@unsafe def Reboot(m: M, +boot_type: U32) -> M:
  Reboot.k(U32.is_eq(boot_type, 5), m)

# The A/D converter
# -----------------

def next_idx(+i: U32) -> U32:
  Bool.pick(U32, U32.is_ge((i + 1 : U32), 319), 0, (i + 1 : U32))

# Next_Rand on each of the roving indexes into ad_random
def Next_Rand.ad(m: M) -> M & U32:
  match m:
    case M{+ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      +i = next_idx(HA.ad_rand_index(ha))
      M.tb(M{HA.set_ad_rand_index(ha, i), hb, t, d, tm, sd, dm, eq, ar, tb}, i)

def Next_Rand.delay(m: M) -> M & U32:
  match m:
    case M{+ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      +i = next_idx(HA.ad_delay_rand(ha))
      M.tb(M{HA.set_ad_delay_rand(ha, i), hb, t, d, tm, sd, dm, eq, ar, tb}, i)

def Next_Rand.hit(m: M) -> M & U32:
  match m:
    case M{+ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      +i = next_idx(HA.ad_hit_rand_index(ha))
      M.tb(M{HA.set_ad_hit_rand_index(ha, i), hb, t, d, tm, sd, dm, eq, ar, tb}, i)

def Next_Rand.fail(m: M) -> M & U32:
  match m:
    case M{+ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      +i = next_idx(HA.ad_fail_index(ha))
      M.tb(M{HA.set_ad_fail_index(ha, i), hb, t, d, tm, sd, dm, eq, ar, tb}, i)

def Next_Rand.event(m: M) -> M & U32:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      +i = next_idx(HB.event_rand_index(hb))
      M.tb(M{ha, HB.set_event_rand_index(hb, i), t, d, tm, sd, dm, eq, ar, tb}, i)

def Set_AD_Unlimited(m: M) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, tm, sd, dm, eq, arr.fill(40n, 80, 65535, arr.fill(40n, 40, 0, ar)), tb}

def ad.limit(a: Array<U32>, +c: U32, +lo: U32, +hi: U32) -> Array<U32>:
  a[(40 + c : U32)] <- lo
  a[(80 + c : U32)] <- hi

def Set_AD_Nominal(m: M) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      ar = ad.limit(ar, 16, 47616, 58623)
      ar = ad.limit(ar, 17, 47616, 58623)
      ar = ad.limit(ar, 20, 3328, 8959)
      ar = ad.limit(ar, 21, 3328, 8959)
      ar = ad.limit(ar, 18, 43008, 58367)
      ar = ad.limit(ar, 22, 3584, 11519)
      ar = ad.limit(ar, 19, 47616, 58623)
      ar = ad.limit(ar, 5, 0, 64255)
      ar = ad.limit(ar, 6, 0, 62719)
      ar = ad.limit(ar, 13, 0, 64255)
      ar = ad.limit(ar, 14, 0, 62719)
      ar = ad.limit(ar, 29, 0, 64255)
      ar = ad.limit(ar, 30, 0, 62719)
      ar = ad.limit(ar, 37, 0, 64255)
      ar = ad.limit(ar, 38, 0, 62719)
      M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}

def Set_AD_Delay(m: M, +delay: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, tm, sd, dm, eq, arr.fill(6n, 16, delay, ar), tb}

@unsafe def Random_AD_Delay.set(p: Nat, +i: U32, r: M & U32) -> M:
  match r:
    case (m, +x):
      Random_AD_Delay.go(p, (i + 1 : U32), M.set_ar(m, (16 + i : U32), (x % 35 : U32)))

@unsafe def Random_AD_Delay.go(n: Nat, +i: U32, m: M) -> M:
  match n:
    case 0n:
      m
    case 1n+p:
      Random_AD_Delay.set(p, i, Next_Rand.delay(m))

# ad_conv_delay[i] = Next_Rand (&ad_delay_rand) % (ADC_MAX_TRIES + 10)
@unsafe def Random_AD_Delay(m: M) -> M:
  Random_AD_Delay.go(6n, 0, m)

# ad_value, start_conversion_count, ad_conv_timer and ad_conv_num of a new
# conversion
def Start_Conversion.set(m: M, +v: U32) -> M:
  match m:
    case M{+ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      +n = (HA.ad_conv_num(ha) + 1 : U32)
      +ha = HA.set_ad_value(ha, v)
      +ha = HA.set_start_conversion_count(ha, (HA.start_conversion_count(ha) + 1 : U32))
      +ha = HA.set_ad_conv_timer(ha, 0)
      M{HA.set_ad_conv_num(ha, Bool.pick(U32, U32.is_ge(n, 6), 0, n)), hb, t, d, tm, sd, dm, eq, ar, tb}

@unsafe def Start_Conversion.f3(c: Bool, m: M) -> M:
  match c:
    case True{}:
      M.dec_ad_random_failures(M.set_ad_conv_timer(m, 4294962296))
    case False{}:
      m

@unsafe def Start_Conversion.f2(r: M & U32) -> M:
  match r:
    case (m, +x):
      Start_Conversion.f3(U32.is_gt(x, 63), m)

@unsafe def Start_Conversion.fail(r: M & U32) -> M:
  match r:
    case (m, 0):
      m
    case (m, _):
      Start_Conversion.f2(Next_Rand.fail(m))

@unsafe def Start_Conversion.lim(r: M & P2, +v: U32) -> M:
  match r:
    case (m, P2{+lo, +hi}):
      +x = Bool.pick(U32, U32.is_lt(v, lo), lo, Bool.pick(U32, U32.is_gt(v, hi), hi, v))
      Start_Conversion.fail(M.ad_random_failures(Start_Conversion.set(m, x)))

@unsafe def Start_Conversion.ch(r: M & U32, +v: U32) -> M:
  match r:
    case (m, +reg):
      +c = (reg .&. 63 : U32)
      Start_Conversion.lim(M.ar2(m, (40 + c : U32), (80 + c : U32)), v)

@unsafe def Start_Conversion.lsb(r: M & U32, +hi: U32) -> M:
  match r:
    case (m, +lo):
      Start_Conversion.ch(M.ADC_channel_register(m), u16(((hi << 8n) .|. lo : U32)))

@unsafe def Start_Conversion.msb(r: M & U32) -> M:
  match r:
    case (m, +hi):
      Start_Conversion.lsb(Next_Rand.ad(m), hi)

# Start_Conversion: picks a reading for the channel (two random octets
# clamped to the channel's limits) and perhaps makes the conversion fail
@unsafe def Start_Conversion(m: M) -> M:
  Start_Conversion.msb(Next_Rand.ad(m))

@unsafe def End_Of_ADC.e(hit: Bool, m: M) -> M & U32:
  match hit:
    case True{}:
      m = M.set_confirm_hit_result(m, 1)
      m = M.inc_total_adc_hits(m)
      (M.dec_max_adc_hits(m), 0)
    case False{}:
      (m, 1)

@unsafe def End_Of_ADC.d(r: M & U32) -> M & U32:
  match r:
    case (m, +x):
      End_Of_ADC.e(U32.is_gt(x, 127), m)

@unsafe def End_Of_ADC.c(r: M & U32) -> M & U32:
  match r:
    case (m, 0):
      (m, 1)
    case (m, _):
      End_Of_ADC.d(Next_Rand.hit(m))

@unsafe def End_Of_ADC.b(done: Bool, m: M) -> M & U32:
  match done:
    case True{}:
      (m, 0)
    case False{}:
      End_Of_ADC.c(M.max_adc_hits(m))

@unsafe def End_Of_ADC.a(r: M & U32, +timer: U32) -> M & U32:
  match r:
    case (m, +delay):
      End_Of_ADC.b(I32.is_ge(timer, delay), m)

# End_Of_ADC: 0 when the conversion is done (or a simulated hit interrupts
# it), else 1
@unsafe def End_Of_ADC(m: M) -> M & U32:
  match m:
    case M{+ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      +timer = (HA.ad_conv_timer(ha) + 1 : U32)
      +n = HA.ad_conv_num(ha)
      +ha = HA.set_end_of_adc_count(ha, (HA.end_of_adc_count(ha) + 1 : U32))
      End_Of_ADC.a(M.ar(M{HA.set_ad_conv_timer(ha, timer), hb, t, d, tm, sd, dm, eq, ar, tb}, (16 + n : U32)), timer)

# Get_Result: the MSB of ad_value, which then shifts its LSB up
def Get_Result(m: M) -> M & U32:
  match m:
    case M{+ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      +v = HA.ad_value(ha)
      (M{HA.set_ad_value(ha, u16((v << 8n : U32))), hb, t, d, tm, sd, dm, eq, ar, tb}, u8((v >> 8n : U32)))

# The event sensors
# -----------------

@unsafe def Sim_Self_Test_Trigger.st(r: M & U32, +i: U32) -> M:
  match r:
    case (m, 6):
      M.set_ar(m, (24 + i : U32), 5)
    case (m, _):
      m

@unsafe def Sim_Self_Test_Trigger.k(c: Bool, m: M, +n: U32) -> M:
  match c:
    case True{}:
      Sim_Self_Test_Trigger.st(M.ar(m, (24 + n - 1 : U32)), (n - 1 : U32))
    case False{}:
      m

# Sim_Self_Test_Trigger: moves the SU under self test from
# self_test_trigger_e to self_test_e, as the Hit Trigger ISR would
@unsafe def Sim_Self_Test_Trigger(m: M) -> M:
  match m:
    case M{ha, +hb, t, +d, tm, sd, dm, eq, ar, tb}:
      +n = D.self_test_SU_number(d)
      +c = U32.is_eq(HB.sim_self_test(hb), 1) && U32.is_eq(HB.hit_enabled(hb), 1) && U32.is_gt(HB.self_test_pulse(hb), 0) && U32.is_ne(n, 0)
      Sim_Self_Test_Trigger.k(c, M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, n)

@unsafe def Random_Event.e(r: M & U32) -> M:
  match r:
    case (m, +x):
      M.set_rise_time_counter(m, x)

@unsafe def Random_Event.d(r: M & U32) -> M:
  match r:
    case (m, +x):
      Random_Event.e(Next_Rand.event(M.set_lsb2_counter(m, x)))

@unsafe def Random_Event.c(r: M & U32) -> M:
  match r:
    case (m, +x):
      Random_Event.d(Next_Rand.event(M.set_lsb1_counter(m, x)))

@unsafe def Random_Event.b(r: M & U32) -> M:
  match r:
    case (m, +x):
      Random_Event.c(Next_Rand.event(M.set_msb_counter(m, x)))

@unsafe def Random_Event.a(r: M & U32) -> M:
  match r:
    case (m, +v):
      m = M.set_trigger_flag(m, ((v >> 7n) .&. 1 : U32))
      m = M.set_event_flag(m, ((v >> 6n) .&. 1 : U32))
      m = M.set_trigger_source_0(m, ((v >> 5n) .&. 1 : U32))
      m = M.set_trigger_source_1(m, ((v >> 4n) .&. 1 : U32))
      Random_Event.b(Next_Rand.event(m))

# Random_Event: random data in the event sensors
@unsafe def Random_Event(m: M) -> M:
  Random_Event.a(Next_Rand.event(m))

def Set_Trigger_SU(m: M, +su: U32) -> M:
  M.set_trigger_source_1(M.set_trigger_source_0(m, (su .&. 1 : U32)), ((su >> 1n) .&. 1 : U32))

@unsafe def Enable_Hit_Trigger(m: M) -> M:
  Sim_Self_Test_Trigger(M.set_hit_enabled(m, 1))

@unsafe def Disable_Hit_Trigger(m: M) -> M:
  Sim_Self_Test_Trigger(M.set_hit_enabled(m, 0))

@unsafe def Set_Test_Pulse_Level(m: M, +level: U32) -> M:
  Sim_Self_Test_Trigger(M.set_self_test_pulse(m, level))

@unsafe def V_Down.k(r: M & U32) -> M & U32:
  match r:
    case (m, 0):
      (m, 1)
    case (m, +n):
      (M.set_v_down_errors(m, (n - 1 : U32)), 0)

# V_Down: 1 (good) unless v_down_errors are pending
@unsafe def V_Down(m: M) -> M & U32:
  V_Down.k(M.v_down_errors(m))

# hw_if.c: DPU hardware interface
# ===============================
# Init_DPU, Check_RAM, CopyProgramCode, GetVoltageStatus,
# SelectStartSwitchLevel and SelectTriggerSwitchLevel are never called and are
# not ported; ResetPeakDetector and ResetDelayCounters only reach no-op harness
# operations.

@unsafe def GetResetClass(m: M) -> M & U32:
  GetResetClass.k(M.s_w_reset(m))

@unsafe def GetResetClass.k(r: M & U32) -> M & U32:
  match r:
    case (m, +x):
      (M.set_s_w_reset(m, 4), x)

# a[i] &= ~bit when c, else a[i] |= bit
def arr.clear_or_set(c: Bool, a: Array<U32>, +i: U32, +bit: U32) -> Array<U32>:
  match c:
    case True{}:
      arr.and(a, i, u8(U32.not(bit)))
    case False{}:
      arr.or(a, i, bit)

# SignalMemoryErrors: NO_RAM_FAILURE is 0xFFFF
@unsafe def SignalMemoryErrors(m: M) -> M:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      +fc = D.failed_code_address(d)
      +fd = D.failed_data_address(d)
      +okc = U32.is_eq(fc, 65535)
      +okd = U32.is_eq(fd, 65535)
      tm = arr.clear_or_set(okc, tm, 1, 32)
      tm = arr.set16(tm, 94, Bool.pick(U32, okc, 0, fc))
      tm = arr.clear_or_set(okd, tm, 1, 64)
      tm = arr.set16(tm, 96, Bool.pick(U32, okd, 0, fd))
      M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}

# the SU_ctrl_register bit of SU n (1..4), and analog_switch_bit[n - 1]
def su_bit(n: U32) -> U32:
  match n:
    case 1:
      16
    case 2:
      32
    case 3:
      64
    case 4:
      128
    case _:
      0

# Switch_SU_On: its execution_result (SU_n_ON is n, SU_NOT_ACTIVATED 0)
def Switch_SU_On(m: M, +n: U32) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      +reg = (D.SU_ctrl_register(d) .|. su_bit(n) : U32)
      dm[65488] <- reg
      tm = arr.or(tm, (12 + n - 1 : U32), 3)
      (M{ha, hb, t, D.set_SU_ctrl_register(d, reg), tm, sd, dm, eq, ar, tb}, Bool.pick(U32, U32.is_ne(su_bit(n), 0), n, 0))

# Switch_SU_Off: its execution_result (SU_n_OFF is n, SU_NOT_DEACTIVATED 0)
def Switch_SU_Off(m: M, +n: U32) -> M & U32:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      +reg = (D.SU_ctrl_register(d) .&. u8(U32.not(su_bit(n))) : U32)
      dm[65488] <- reg
      tm = arr.and(tm, (12 + n - 1 : U32), 252)
      (M{ha, hb, t, D.set_SU_ctrl_register(d, reg), tm, sd, dm, eq, ar, tb}, Bool.pick(U32, U32.is_ne(su_bit(n), 0), n, 0))

def EnableAnalogSwitch(m: M, +i: U32) -> M:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_SU_self_test_channel(d, (D.SU_self_test_channel(d) .|. su_bit((i + 1 : U32)) : U32)), tm, sd, dm, eq, ar, tb}

def DisableAnalogSwitch(m: M, +i: U32) -> M:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_SU_self_test_channel(d, (D.SU_self_test_channel(d) .&. u8(U32.not(su_bit((i + 1 : U32)))) : U32)), tm, sd, dm, eq, ar, tb}

# SelectSelfTestChannel: channel_selector_value[c] is c for the five channels
def SelectSelfTestChannel(m: M, +ch: U32) -> M:
  match m:
    case M{ha, hb, t, +d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, D.set_SU_self_test_channel(d, ((D.SU_self_test_channel(d) .&. 248) .|. ch : U32)), tm, sd, dm, eq, ar, tb}

# ReadDelayCounters: (FromPlasma1Plus, FromPlasma1Minus)
def ReadDelayCounters(m: M) -> M & P2:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      +msb = HB.msb_counter(hb)
      +p = (((msb .&. 15) << 8n) .|. HB.lsb1_counter(hb) : U32)
      +q = (((msb >> 4n) << 8n) .|. HB.lsb2_counter(hb) : U32)
      (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, P2{p, q})

# ReadRiseTimeCounter: GET_DATA_BYTE (RISE_TIME_COUNTER)
@unsafe def ReadRiseTimeCounter.k(r: M & U32) -> M & U32:
  match r:
    case (m, +x):
      M.dm(m, x)

@unsafe def ReadRiseTimeCounter(m: M) -> M & U32:
  ReadRiseTimeCounter.k(M.rise_time_counter(m))

# the trigger level register base of SU n, or 0 (SU_NOT_SELECTED)
def trigger_base(n: U32) -> U32:
  match n:
    case 1:
      65456
    case 2:
      65459
    case 3:
      65472
    case 4:
      65475
    case _:
      0

# the register of a channel past its base, or 3 (CHANNEL_NOT_SELECTED)
def trigger_reg(ch: U32) -> U32:
  match ch:
    case 0:
      0
    case 1:
      1
    case 5:
      2
    case _:
      3

@unsafe def SetTriggerLevel.k(c: Bool, m: M, +addr: U32, +level: U32) -> M:
  match c:
    case True{}:
      M.set_dm(m, addr, level)
    case False{}:
      m

# SetTriggerLevel: no caller reads its execution_result
@unsafe def SetTriggerLevel(m: M, +su: U32, +ch: U32, +level: U32) -> M:
  +ok = U32.is_ne(trigger_base(su), 0) && U32.is_ne(trigger_reg(ch), 3)
  SetTriggerLevel.k(ok, m, (trigger_base(su) + trigger_reg(ch) : U32), level)

@unsafe def SetTestPulseLevel(m: M, +level: U32) -> M:
  Set_Test_Pulse_Level(m, level)

@unsafe def PatchCode.new(p: Nat, +i: U32, +dest: U32, +old: U32, +new: U32, r: M & U32) -> M & P2:
  match r:
    case (m, +v):
      PatchCode.loop(p, (i + 1 : U32), dest, old, (new .^. v : U32), M.set_dm(m, u16((dest + i : U32)), v))

@unsafe def PatchCode.old(p: Nat, +i: U32, +dest: U32, +old: U32, +new: U32, r: M & U32) -> M & P2:
  match r:
    case (m, +o):
      PatchCode.new(p, i, dest, (old .^. o : U32), new, M.ar(m, (128 + i : U32)))

# the copy loop: (old_checksum, new_checksum)
@unsafe def PatchCode.loop(n: Nat, +i: U32, +dest: U32, +old: U32, +new: U32, m: M) -> M & P2:
  match n:
    case 0n:
      (m, P2{old, new})
    case 1n+p:
      PatchCode.old(p, i, dest, old, new, M.dm(m, u16((dest + i : U32))))

@unsafe def PatchCode.cmd(command: U32, m: M) -> M:
  match command:
    case 9:
      Reboot(m, 2)
    case 55:
      Reboot(m, 3)
    case _:
      m

@unsafe def PatchCode.sum(r: M & P2, +temp: U32, +command: U32) -> M:
  match r:
    case (m, P2{+old, +new}):
      PatchCode.ref(M.reference_checksum(m), (old .^. new : U32), temp, command)

@unsafe def PatchCode.ref(r: M & U32, +x: U32, +temp: U32, +command: U32) -> M:
  match r:
    case (m, +ref):
      PatchCode.cmd(command, M.set_memory_mode(M.set_reference_checksum(m, (ref .^. x : U32)), temp))

@unsafe def PatchCode.mode(r: M & U32, +dest: U32, +command: U32) -> M:
  match r:
    case (m, +temp):
      PatchCode.sum(PatchCode.loop(32n, 0, dest, 0, 0, M.set_memory_mode(m, 0)), temp, command)

# PatchCode: copies memory_transfer_buffer to data memory at dest (the
# simulated code memory), updates reference_checksum and runs the command
# (0x09 soft reset, 0x37 warm reset, 0x5A call the patch: a no-op here)
@unsafe def PatchCode(m: M, +dest: U32, +command: U32) -> M:
  PatchCode.mode(M.memory_mode(m), dest, command)

# Control helpers
# ---------------

# continues k with the machine and a value read from it
@unsafe def M.bind(r: M & U32, k: M -> U32 -> M) -> M:
  match r:
    case (m, x):
      k(m, x)

# if (c) k
@unsafe def M.when(c: Bool, m: M, k: M -> M) -> M:
  match c:
    case True{}:
      k(m)
    case False{}:
      m

# if (c) k1 else k2
@unsafe def M.ite(c: Bool, m: M, k1: M -> M, k2: M -> M) -> M:
  match c:
    case True{}:
      k1(m)
    case False{}:
      k2(m)

# class.c: event classification
# =============================

# RoughLogarithm: the number of the greatest non-zero bit of x, plus one
@unsafe def RoughLogarithm.go(+x: U32, +g: U32) -> U32:
  match x:
    case 0:
      g
    case _:
      RoughLogarithm.go((x >> 1n : U32), (g + 1 : U32))

def RoughLogarithm(x: U32) -> U32:
  RoughLogarithm.go(x, 0)

# GetQualityTerm: coefficient * RoughLogarithm (amplitude) / AMPLITUDE_DIVIDER
# (16.0), at most 5.0
def GetQualityTerm(+coeff: U32, amplitude: U32) -> F32:
  +q = F32.div(U32.to_f32((coeff * RoughLogarithm(amplitude) : U32)), 16.0)
  Bool.pick(F32, F32.is_gt(q, 5.0), 5.0, q)

# CalculateQualityNumber, given the coefficients
def CalculateQualityNumber(+e: Ev, c: L5) -> U32:
  match c:
    case L5{c0, c1, c2, c3, c4}:
      q = F32.mul(25.0, U32.to_f32(Ev.classification(e)))
      q = F32.add(q, GetQualityTerm(c0, Ev.plasma_1_plus(e)))
      q = F32.add(q, GetQualityTerm(c1, Ev.plasma_1_minus(e)))
      q = F32.add(q, GetQualityTerm(c2, Ev.piezo_1(e)))
      q = F32.add(q, GetQualityTerm(c3, Ev.piezo_2(e)))
      q = F32.add(q, GetQualityTerm(c4, Ev.plasma_2_plus(e)))
      u8(F32.to_u32(F32.add(q, 0.5)))

# the class_index bits of an event against its SU's classification levels
# (a: the five levels) and time limits (b)
def class_index(+e: Ev, a: L5, b: L5) -> U32:
  match a b:
    case L5{l1p, l1m, lz1, lz2, l2p} L5{maxpm, min1, max1, min2, max2}:
      +d1 = Ev.delay_1(e)
      +d2 = Ev.delay_2(e)
      +d3 = Ev.delay_3(e)
      +x = (b2u(U32.is_ge(Ev.plasma_1_plus(e), (l1p * 256 : U32))) * 128 : U32)
      +x = (x .|. b2u(U32.is_ge(Ev.plasma_1_minus(e), (l1m * 256 : U32))) * 64 : U32)
      +x = (x .|. b2u(U32.is_ge(Ev.piezo_1(e), (lz1 * 256 : U32))) * 32 : U32)
      +x = (x .|. b2u(U32.is_ge(Ev.piezo_2(e), (lz2 * 256 : U32))) * 16 : U32)
      +x = (x .|. b2u(U32.is_ge(Ev.plasma_2_plus(e), (l2p * 256 : U32))) * 8 : U32)
      +x = (x .|. b2u(U32.is_ge(d2, (min1 * 16 : U32)) && U32.is_le(d2, (max1 * 16 : U32))) * 2 : U32)
      +x = (x .|. b2u(U32.is_ge(d3, (min2 * 16 : U32)) && U32.is_le(d3, (max2 * 16 : U32))) : U32)
      (x .|. b2u(U32.is_ge(d1, 128) || U32.is_le(d1, maxpm)) * 4 : U32)

@unsafe def ClassifyEvent.q(+e: Ev, r: M & U32, +st: U32) -> M & Ev:
  match r:
    case (m, +cls):
      ClassifyEvent.st(U32.is_eq(st, 5), Ev.set_classification(e, cls), m)

@unsafe def ClassifyEvent.st(self_test: Bool, +e: Ev, m: M) -> M & Ev:
  match self_test:
    case True{}:
      (m, Ev.set_quality_number(e, 255))
    case False{}:
      ClassifyEvent.cq(e, M.tm_l5(m, 114))

@unsafe def ClassifyEvent.cq(+e: Ev, r: M & L5) -> M & Ev:
  match r:
    case (m, c):
      (m, Ev.set_quality_number(e, CalculateQualityNumber(e, c)))

@unsafe def ClassifyEvent.s(+e: Ev, +ix: U32, r: M & U32) -> M & Ev:
  match r:
    case (m, +st):
      ClassifyEvent.q(e, M.tb(m, (512 + ix : U32)), st)

@unsafe def ClassifyEvent.b(+e: Ev, a: L5, r: M & L5) -> M & Ev:
  match r:
    case (m, b):
      +ix = class_index(e, a, b)
      ClassifyEvent.s(e, ix, M.ar(m, (24 + Ev.SU_number(e) - 1 : U32)))

@unsafe def ClassifyEvent.a(+e: Ev, +base: U32, r: M & L5) -> M & Ev:
  match r:
    case (m, a):
      ClassifyEvent.b(e, a, M.tm_l5(m, (base + 10 : U32)))

# ClassifyEvent: the event's classification and quality number, from its SU's
# settings in telemetry_data (sensor_unit_n at 31 + 16 (n - 1))
@unsafe def ClassifyEvent(m: M, +e: Ev) -> M & Ev:
  +base = (31 + 16 * (Ev.SU_number(e) - 1) : U32)
  ClassifyEvent.a(e, base, M.tm_l5(m, (base + 5 : U32)))

# Init_SU_Settings for the settings at base
def Init_SU_Settings(tm: Array<U32>, +base: U32) -> Array<U32>:
  tm = arr.fill(3n, (base + 2 : U32), 13, tm)
  tm = arr.fill(5n, (base + 5 : U32), 0, tm)
  tm[(base + 10 : U32)] <- 255
  tm[(base + 11 : U32)] <- 0
  tm[(base + 12 : U32)] <- 255
  tm[(base + 13 : U32)] <- 0
  tm[(base + 14 : U32)] <- 255

def InitClassification(m: M) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      tm = arr.fill(5n, 114, 5, tm)
      tm = Init_SU_Settings(tm, 31)
      tm = Init_SU_Settings(tm, 47)
      tm = Init_SU_Settings(tm, 63)
      tm = Init_SU_Settings(tm, 79)
      M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}

# telem.c: telemetry and science data
# ===================================

# telemetry_data.time = internal_time
@unsafe def copy_time(m: M) -> M:
  M.bind(M.internal_time(m), m => +x => M.set_tm32(m, 108, x))

@unsafe def TM_ISR.lsb(r: M & U32) -> M:
  match r:
    case (m, +b):
      m = M.set_tm_lsb(m, b)
      m = M.bind(M.read_memory_checksum(m), m => x => M.set_read_memory_checksum(m, (x .^. b : U32)))
      M.bind(M.tp_off(m), m => x => M.set_tp_off(m, (x + 1 : U32)))

@unsafe def TM_ISR.msb(r: M & U32, +reg: U32, +off: U32) -> M:
  match r:
    case (m, +b):
      m = M.set_tm_msb(m, b)
      m = M.bind(M.read_memory_checksum(m), m => x => M.set_read_memory_checksum(m, (x .^. b : U32)))
      m = M.set_tp_off(m, (off + 1 : U32))
      TM_ISR.lsb(M.ptr(m, reg, (off + 1 : U32)))

@unsafe def TM_ISR.state(r: M & U32) -> M:
  match r:
    case (m, 5):
      m = M.set_tp_reg(m, 0)
      m = M.bind(M.tm(m, 0), m => x => M.set_tm_msb(m, x))
      m = M.bind(M.tm(m, 1), m => x => M.set_tm_lsb(m, x))
      M.set_tp_off(m, 2)
    case (m, 2):
      m = M.set_tm_msb(m, 0)
      m = M.bind(M.read_memory_checksum(m), m => x => M.set_tm_lsb(m, x))
      SendTaskMail(m, 0, 65535)
    case (m, _):
      SendTaskMail(m, 0, 65535)

@unsafe def TM_ISR.cmp(r: M & U32, +reg: U32, +off: U32) -> M:
  match r:
    case (m, +end):
      M.ite(U32.is_lt(off, end), m, m => TM_ISR.msb(M.ptr(m, reg, off), reg, off), m => TM_ISR.state(M.TC_state(m)))

@unsafe def TM_ISR.off(r: M & U32, +reg: U32) -> M:
  match r:
    case (m, +off):
      m = M.when(U32.is_eq(reg, 0) && U32.is_eq(off, 108), m, m => copy_time(m))
      TM_ISR.cmp(M.te_off(m), reg, off)

@unsafe def TM_ISR.reg(r: M & U32) -> M:
  match r:
    case (m, +reg):
      TM_ISR.off(M.tp_off(m), reg)

# TM_InterruptService: sends the next two octets of the telemetry, through
# telemetry_pointer (both pointers are always in the same object, so the
# comparison is of their offsets)
@unsafe def TM_InterruptService(m: M) -> M:
  TM_ISR.reg(M.tp_reg(m))

# FindMinQualityRecord: the science data record of the least quality, of
# the oldest hit time among them
@unsafe def FindMin.step(n: Nat, +i: U32, +q0: U32, +t0: U32, +loc: U32, +q: U32, +t: U32, sd: Array<U32>) -> Array<U32> & U32:
  +less = U32.is_lt(q, q0)
  +take = less || (U32.is_eq(q, q0) && U32.is_lt(t, t0))
  FindMin.go(n, (i + 1 : U32), Bool.pick(U32, less, q, q0), Bool.pick(U32, take, t, t0), Bool.pick(U32, take, i, loc), sd)

@unsafe def FindMin.t(n: Nat, +i: U32, +q0: U32, +t0: U32, +loc: U32, +q: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (sd, +t) = r
  FindMin.step(n, i, q0, t0, loc, q, t, sd)

@unsafe def FindMin.q(n: Nat, +i: U32, +q0: U32, +t0: U32, +loc: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (sd, +q) = r
  FindMin.t(n, i, q0, t0, loc, q, arr.get32(sd, (48 + 28 * i : U32)))

@unsafe def FindMin.go(n: Nat, +i: U32, +q0: U32, +t0: U32, +loc: U32, sd: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (sd, loc)
    case 1n+p:
      FindMin.q(p, i, q0, t0, loc, sd[(44 + 28 * i : U32)])

@unsafe def FindMin.t0(+n: U32, +q0: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (sd, +t0) = r
  FindMin.go(U32.to_nat((n - 1 : U32)), 1, q0, t0, 0, sd)

@unsafe def FindMin.q0(+n: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (sd, +q0) = r
  FindMin.t0(n, q0, arr.get32(sd, 48))

@unsafe def FindMinQualityRecord.k(ha: HA, hb: HB, t: T, d: D, tm: Array<U32>, dm: Array<U32>, eq: Array<Ev>, ar: Array<U32>, tb: Array<U32>, r: Array<U32> & U32) -> M & U32:
  (sd, +x) = r
  (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, x)

@unsafe def FindMinQualityRecord(m: M) -> M & U32:
  match m:
    case M{ha, hb, +t, d, tm, sd, dm, eq, ar, tb}:
      FindMinQualityRecord.k(ha, hb, t, d, tm, dm, eq, ar, tb, FindMin.q0(T.max_events(t), sd[44]))

@unsafe def IncrementCounters.ec(r: M & U32, +at: U32) -> M:
  match r:
    case (m, +c):
      M.when(U32.is_lt(c, 255), m, m => M.set_sd(M.bind(M.sd(m, 43), m => x => M.set_sd(m, 43, (x .^. c .^. (c + 1 : U32) : U32))), at, (c + 1 : U32)))

@unsafe def IncrementCounters.hits(r: M & U32, +su: U32, +cls: U32) -> M:
  match r:
    case (m, +h):
      m = M.when(U32.is_lt(h, 65535), m, m => M.set_tm16(m, (98 + 2 * su : U32), (h + 1 : U32)))
      IncrementCounters.ec(M.sd(m, (2 + 10 * su + cls : U32)), (2 + 10 * su + cls : U32))

# IncrementCounters: SU_hits and the event counter of the class, with
# counter_checksum
@unsafe def IncrementCounters(m: M, +su: U32, +cls: U32) -> M:
  IncrementCounters.hits(M.tm16(m, (98 + 2 * su : U32)), su, cls)

@unsafe def RecordEvent.put(r: M & U32, +ri: U32, +e: Ev) -> M:
  match r:
    case (m, +q):
      M.when(U32.is_ge(Ev.quality_number(e), q), m, m => M.put_ev(m, ri, e))

@unsafe def RecordEvent.e(r: M & Ev, +ri: U32) -> M:
  match r:
    case (m, +e):
      m = IncrementCounters(m, (Ev.SU_number(e) - 1 : U32), Ev.classification(e))
      RecordEvent.put(M.sd(m, (44 + 28 * ri : U32)), ri, e)

@unsafe def RecordEvent.free(r: M & U32, +ri: U32, +me: U32) -> M:
  match r:
    case (m, +fsi):
      +free = U32.is_lt(fsi, me)
      +ri = Bool.pick(U32, free, fsi, ri)
      m = M.when(free, m, m => M.set_free_slot_index(M.set_sd(m, (44 + 28 * fsi : U32), 0), (fsi + 1 : U32)))
      RecordEvent.e(M.eq(m, 0), ri)

@unsafe def RecordEvent.st(r: M & U32, +ri: U32, +me: U32) -> M:
  match r:
    case (m, 6):
      M.bind(M.event_queue_length(m), m => +n => M.when(U32.is_lt(n, 10), m, m => M.set_event_queue_length(m, (n + 1 : U32))))
    case (m, _):
      RecordEvent.free(M.free_slot_index(m), ri, me)

@unsafe def RecordEvent.min(r: M & U32, +me: U32) -> M:
  match r:
    case (m, +ri):
      RecordEvent.st(M.TC_state(m), ri, me)

@unsafe def RecordEvent.c(c: Bool, m: M, +ri: U32, +me: U32) -> M:
  match c:
    case True{}:
      RecordEvent.min(FindMinQualityRecord(m), me)
    case False{}:
      RecordEvent.st(M.TC_state(m), ri, me)

@unsafe def RecordEvent.s(r: M & U32, +ri: U32, +me: U32) -> M:
  match r:
    case (m, +st):
      RecordEvent.c(U32.is_ge(ri, me) && U32.is_ne(st, 6), m, ri, me)

@unsafe def RecordEvent.me(r: M & U32, +ri: U32) -> M:
  match r:
    case (m, +me):
      RecordEvent.s(M.TC_state(m), ri, me)

# RecordEvent: event_queue[0] into the science data, or a place in the queue
# while the science data is being sent
@unsafe def RecordEvent(m: M) -> M:
  M.bind(M.free_slot_index(m), m => +ri => RecordEvent.me(M.max_events(m), ri))

@unsafe def ClearEvents.ev(r: M & Ev, +i: U32) -> M:
  match r:
    case (m, +e):
      IncrementCounters(M.put_ev(m, i, e), (Ev.SU_number(e) - 1 : U32), Ev.classification(e))

@unsafe def ClearEvents.go(n: Nat, +i: U32, m: M) -> M:
  match n:
    case 0n:
      m
    case 1n+p:
      ClearEvents.go(p, (i + 1 : U32), ClearEvents.ev(M.eq(m, i), i))

@unsafe def ClearEvents.k(r: M & U32) -> M:
  match r:
    case (m, +n):
      m = ClearEvents.go(U32.to_nat(n), 0, m)
      m = M.set_free_slot_index(m, n)
      m = M.set_event_queue_length(m, 0)
      M.set_sd(M.set_sd(m, 43, 0), 42, 0)

def M.fill_sd(m: M, n: Nat, +i: U32, +x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, tm, arr.fill(n, i, x, sd), dm, eq, ar, tb}

def M.fill_tm(m: M, n: Nat, +i: U32, +x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, arr.fill(n, i, x, tm), sd, dm, eq, ar, tb}

def M.fill_ar(m: M, n: Nat, +i: U32, +x: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      M{ha, hb, t, d, tm, sd, dm, eq, arr.fill(n, i, x, ar), tb}

# ClearEvents: empties the science data, then records the queued events
@unsafe def ClearEvents(m: M) -> M:
  m = M.set_tm16(M.set_tm16(M.set_tm16(M.set_tm16(m, 98, 0), 100, 0), 102, 0), 104, 0)
  ClearEvents.k(M.event_queue_length(M.fill_sd(m, 40n, 2, 0)))

# measure.c: hit trigger, acquisition and SU states
# =================================================
# SU_state[i] is ar[24 + i]: off 0, start_switching 1, switching 2, on 3,
# self_test_mon 4, self_test 5, self_test_trigger 6, acquisition 7.

def su_state(m: M, +n: U32) -> M & U32:
  M.ar(m, (24 + n - 1 : U32))

def set_su_state(m: M, +n: U32, +s: U32) -> M:
  M.set_ar(m, (24 + n - 1 : U32), s)

@unsafe def Switch_SU_State.do(r: M & U32, +n: U32, +state: U32) -> M & U32:
  match r:
    case (m, +st):
      m = M.ite(U32.is_eq(state, 4), m, m => M.set_self_test_SU_number(m, n), m => M.when(U32.is_eq(n, st), m, m => M.set_self_test_SU_number(m, 0)))
      (set_su_state(m, n, state), 1)

@unsafe def Switch_SU_State.st(r: M & U32, +n: U32, +state: U32, +expected: U32) -> M & U32:
  match r:
    case (m, +now):
      Switch_SU_State.chk(U32.is_ne(now, expected), M.self_test_SU_number(m), n, state)

@unsafe def Switch_SU_State.chk(bad: Bool, r: M & U32, +n: U32, +state: U32) -> M & U32:
  match r:
    case (m, +st):
      Switch_SU_State.ok(bad || (U32.is_eq(state, 4) && U32.is_ne(st, 0)), m, n, state)

@unsafe def Switch_SU_State.ok(bad: Bool, m: M, +n: U32, +state: U32) -> M & U32:
  match bad:
    case True{}:
      (m, 0)
    case False{}:
      Switch_SU_State.do(M.self_test_SU_number(m), n, state)

# Switch_SU_State: SU n from the expected state to the given one; its
# execution_result (SU_STATE_TRANSITION_OK 1, _FAILED 0)
@unsafe def Switch_SU_State(m: M, +n: U32, +state: U32, +expected: U32) -> M & U32:
  Switch_SU_State.st(su_state(m, n), n, state, expected)

@unsafe def Switch_SU_State_(m: M, +n: U32, +state: U32, +expected: U32) -> M:
  Switch_SU_State.drop(Switch_SU_State(m, n, state, expected))

@unsafe def Switch_SU_State.drop(r: M & U32) -> M:
  match r:
    case (m, _):
      m

@unsafe def Start_SU_SwitchingOn.on(r: M & U32, +n: U32) -> M & U32:
  match r:
    case (m, +x):
      Start_SU_SwitchingOn.ok(U32.is_eq(x, n), m, n)

@unsafe def Start_SU_SwitchingOn.ok(c: Bool, m: M, +n: U32) -> M & U32:
  match c:
    case True{}:
      (set_su_state(m, n, 1), n)
    case False{}:
      (m, 0)

@unsafe def Start_SU_SwitchingOn.st(r: M & U32, +n: U32) -> M & U32:
  match r:
    case (m, 0):
      Start_SU_SwitchingOn.on(Switch_SU_On(m, n), n)
    case (m, _):
      (m, 0)

# Start_SU_SwitchingOn: SU index su; its exec_result (0 is FAILED)
@unsafe def Start_SU_SwitchingOn(m: M, +su: U32) -> M & U32:
  Start_SU_SwitchingOn.st(su_state(m, (su + 1 : U32)), (su + 1 : U32))

@unsafe def SetSensorUnitOff.st(r: M & U32, +n: U32) -> M & U32:
  match r:
    case (m, +st):
      Switch_SU_State.drop2(Switch_SU_State(m, n, 0, st))

@unsafe def Switch_SU_State.drop2(r: M & U32) -> M & U32:
  match r:
    case (m, _):
      (m, 1)

@unsafe def SetSensorUnitOff.off(r: M & U32, +n: U32) -> M & U32:
  match r:
    case (m, +x):
      SetSensorUnitOff.ok(U32.is_eq(x, n), m, n)

@unsafe def SetSensorUnitOff.ok(c: Bool, m: M, +n: U32) -> M & U32:
  match c:
    case True{}:
      SetSensorUnitOff.st(su_state(m, n), n)
    case False{}:
      (m, 0)

# SetSensorUnitOff: SU index su; its exec_result (0 is FAILED)
@unsafe def SetSensorUnitOff(m: M, +su: U32) -> M & U32:
  SetSensorUnitOff.off(Switch_SU_Off(m, (su + 1 : U32)), (su + 1 : U32))

@unsafe def SetSensorUnitOff_(m: M, +su: U32) -> M:
  Switch_SU_State.drop(SetSensorUnitOff(m, su))

@unsafe def Update_SU_State.k(r: M & U32, +i: U32) -> M:
  match r:
    case (m, 1):
      M.set_ar(m, (24 + i : U32), 2)
    case (m, 2):
      M.set_ar(m, (24 + i : U32), 3)
    case (m, _):
      m

@unsafe def Update_SU_State(m: M, +i: U32) -> M:
  Update_SU_State.k(M.ar(m, (24 + i : U32)), i)

# the conversion wait loop: while tries < max and END_OF_ADC != 0, tries++
@unsafe def adc_wait.k(r: M & U32, +tries: U32, +max: U32) -> M & U32:
  match r:
    case (m, 0):
      (m, tries)
    case (m, _):
      adc_wait(m, (tries + 1 : U32), max)

@unsafe def adc_wait(m: M, +tries: U32, +max: U32) -> M & U32:
  adc_wait.c(U32.is_lt(tries, max), m, tries, max)

@unsafe def adc_wait.c(c: Bool, m: M, +tries: U32, +max: U32) -> M & U32:
  match c:
    case True{}:
      adc_wait.k(End_Of_ADC(m), tries, max)
    case False{}:
      (m, tries)

@unsafe def adc_wait_(m: M, +max: U32) -> M:
  Switch_SU_State.drop(adc_wait(m, 0, max))

# HandleHitTrigger
# ----------------

@unsafe def Hit.lsb(r: M & U32, +i: U32, +msb: U32) -> M:
  match r:
    case (m, +lsb):
      M.set_ar(m, (32 + i : U32), ((msb << 8n) .|. lsb : U32))

@unsafe def Hit.msb(r: M & U32, +i: U32) -> M:
  match r:
    case (m, +msb):
      Hit.lsb(Get_Result(m), i, msb)

@unsafe def Hit.got(r: M & U32, +i: U32, +trigger: U32) -> M & U32:
  match r:
    case (m, +tries):
      Hit.res(U32.is_lt(tries, 25), m, i, trigger)

@unsafe def Hit.res(ok: Bool, m: M, +i: U32, +trigger: U32) -> M & U32:
  match ok:
    case True{}:
      (Hit.msb(Get_Result(m), i), trigger)
    case False{}:
      (M.set_ar(m, (32 + i : U32), 0), (trigger .|. 128 : U32))

@unsafe def Hit.reg(m: M, +v: U32) -> M:
  M.bind(M.ADC_channel_register(m), m => x => M.set_ADC_channel_register(m, ((x .&. 192) .|. v : U32)))

@unsafe def Hit.chans(n: Nat, +i: U32, +base: U32, r: M & U32) -> M & U32:
  match n:
    case 0n:
      r
    case 1n+p:
      Hit.chan(p, i, base, r)

@unsafe def Hit.chan(n: Nat, +i: U32, +base: U32, r: M & U32) -> M & U32:
  match r:
    case (m, +trigger):
      m = Hit.reg(Start_Conversion(m), (base + i + 1 : U32))
      Hit.chans(n, (i + 1 : U32), base, Hit.got(adc_wait(m, 0, 25), i, trigger))

@unsafe def Hit.send(r: M & U32) -> M:
  match r:
    case (m, +trigger):
      SendTaskMail(m, 1, trigger)

@unsafe def Hit.base(m: M, +trigger: U32) -> M:
  +base = ((((trigger - 1 : U32) .&. 2) * 12) + (((trigger - 1 : U32) .&. 1) * 8) : U32)
  Hit.send(Hit.chans(5n, 0, base, (Hit.reg(m, base), trigger)))

@unsafe def Hit.st(r: M & U32, +n: U32) -> M:
  match r:
    case (m, 5):
      Hit.base(m, (n .|. 64 : U32))
    case (m, 6):
      Hit.base(set_su_state(m, n, 5), n)
    case (m, _):
      Hit.base(m, n)

@unsafe def Hit.ts(m: M) -> M:
  match m:
    case M{ha, +hb, t, d, tm, sd, dm, eq, ar, tb}:
      +trigger = (HB.trigger_source_0(hb) + 2 * HB.trigger_source_1(hb) + 1 : U32)
      Hit.base(M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, trigger)

@unsafe def Hit.who(r: M & U32) -> M:
  match r:
    case (m, 0):
      Hit.ts(m)
    case (m, +n):
      Hit.st(su_state(m, n), n)

@unsafe def Hit.budget(r: M & U32) -> M:
  match r:
    case (m, 0):
      m = M.bind(M.tm(m, 113), m => +x => M.when(U32.is_lt(x, 255), m, m => M.set_tm(m, 113, (x + 1 : U32))))
      Disable_Hit_Trigger(m)
    case (m, +b):
      m = M.set_hit_budget_left(m, (b - 1 : U32))
      m = M.set_confirm_hit_result(m, 1)
      m = M.bind(M.ADC_channel_register(m), m => x => M.set_ADC_channel_register(m, (x .&. 191 : U32)))
      m = adc_wait_(Start_Conversion(m), 25)
      Hit.who(M.self_test_SU_number(m))

# HandleHitTrigger: the A/D conversions of a hit, mailed to the acquisition
# task with the triggering SU (or the hit budget exceeded)
@unsafe def HandleHitTrigger(m: M) -> M:
  Hit.budget(M.hit_budget_left(m))

# HandleAcquisition
# -----------------

# the event's fields from ADC_result and the delay counters
type Raw is Data:
  Raw{p1p: U32, p1m: U32, z1: U32, z2: U32, p2p: U32}

@unsafe def Acq.ev(+n: U32, +ix: U32, raw: Raw, +rise: U32, dl: P2, +time: U32, +t1: U32, +t2: U32, r: M & Ev) -> M:
  match raw dl:
    case Raw{p1p, p1m, z1, z2, p2p} P2{p, q}:
      Acq.ev2(n, ix, p1p, p1m, z1, z2, p2p, rise, p, q, time, t1, t2, r)

@unsafe def Acq.ev2(+n: U32, +ix: U32, p1p: U32, p1m: U32, z1: U32, z2: U32, p2p: U32, +rise: U32, +p: U32, +q: U32, +time: U32, +t1: U32, +t2: U32, r: M & Ev) -> M:
  match r:
    case (m, +old):
      +td = (p - q : U32)
      +d1 = Bool.pick(U32, I32.is_lt(127, td), 127, Bool.pick(U32, I32.is_lt(td, 4294967168), 128, u8(td)))
      Acq.cls(ClassifyEvent(m, Ev{Ev.quality_number(old), Ev.classification(old), n, time, t1, t2, p1p, p1m, z1, z2, p2p, rise, d1, p, q, Ev.checksum(old)}), ix)

@unsafe def Ev.xor(n: Nat, +i: U32, +e: Ev, +x: U32) -> U32:
  match n:
    case 0n:
      x
    case 1n+p:
      Ev.xor(p, (i + 1 : U32), e, (x .^. Ev.byte(e, i) : U32))

@unsafe def Acq.cls(r: M & Ev, +ix: U32) -> M:
  match r:
    case (m, +e):
      RecordEvent(M.set_eq(m, ix, Ev.set_checksum(e, Ev.xor(27n, 0, e, 0))))

@unsafe def Acq.temps(r: M & U32, +n: U32, +ix: U32, raw: Raw, +rise: U32, dl: P2, +time: U32) -> M:
  match r:
    case (m, +t1):
      Acq.temps2(M.tm(m, (16 + 2 * (n - 1) + 1 : U32)), n, ix, raw, rise, dl, time, t1)

@unsafe def Acq.temps2(r: M & U32, +n: U32, +ix: U32, raw: Raw, +rise: U32, dl: P2, +time: U32, +t1: U32) -> M:
  match r:
    case (m, +t2):
      Acq.ev(n, ix, raw, rise, dl, time, t1, t2, M.eq(m, ix))

@unsafe def Acq.time(r: M & U32, +n: U32, +ix: U32, raw: Raw, +rise: U32, dl: P2) -> M:
  match r:
    case (m, +time):
      Acq.temps(M.tm(m, (16 + 2 * (n - 1) : U32)), n, ix, raw, rise, dl, time)

@unsafe def Acq.delays(r: M & P2, +n: U32, +ix: U32, raw: Raw, +rise: U32) -> M:
  match r:
    case (m, dl):
      Acq.time(M.internal_time(m), n, ix, raw, rise, dl)

@unsafe def Acq.rise(r: M & U32, +n: U32, +ix: U32, raw: Raw) -> M:
  match r:
    case (m, +rise):
      Acq.delays(ReadDelayCounters(m), n, ix, raw, rise)

@unsafe def Acq.raw(m: M, +n: U32, +ix: U32) -> M:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      Acq.raw.k(ha, hb, t, d, tm, sd, dm, eq, tb, n, ix, arr.l5(ar, 32))

@unsafe def Acq.raw.k(ha: HA, hb: HB, t: T, d: D, tm: Array<U32>, sd: Array<U32>, dm: Array<U32>, eq: Array<Ev>, tb: Array<U32>, +n: U32, +ix: U32, r: Array<U32> & L5) -> M:
  match r:
    case (ar, L5{a, b, c, e, f}):
      Acq.rise(ReadRiseTimeCounter(M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}), n, ix, Raw{a, b, c, e, f})

@unsafe def Acq.slot(r: M & U32, +n: U32) -> M:
  match r:
    case (m, +len):
      Acq.raw(m, n, Bool.pick(U32, U32.is_lt(len, 10), len, 9))

@unsafe def Acq.accept(c: Bool, m: M, +n: U32) -> M:
  match c:
    case True{}:
      Acq.slot(M.event_queue_length(m), n)
    case False{}:
      m

@unsafe def Acq.state(r: M & U32, +n: U32) -> M:
  match r:
    case (m, +st):
      Acq.flag(M.event_flag(m), n, U32.is_eq(st, 5) || U32.is_eq(st, 7))

@unsafe def Acq.flag(r: M & U32, +n: U32, ok: Bool) -> M:
  match r:
    case (m, +f):
      Acq.accept(ok && U32.is_eq(f, 1), m, n)

@unsafe def Acq.su(c: Bool, m: M, +n: U32) -> M:
  match c:
    case True{}:
      Acq.state(su_state(m, n), n)
    case False{}:
      m

@unsafe def Acq.mail(r: M & P2) -> M:
  match r:
    case (m, P2{_, +tu}):
      m = M.set_trigger_unit(m, tu)
      m = M.when(U32.is_ne((tu .&. 128 : U32), 0), m, m => SetModeStatusError(m, 4))
      m = Acq.su(U32.is_ge(tu, 1) && U32.is_le(tu, 4), m, tu)
      M.set_trigger_unit(m, (tu .&. 7 : U32))

# HandleAcquisition: a mailed hit into an event record, classified and
# recorded
@unsafe def HandleAcquisition(m: M) -> M:
  Acq.mail(WaitMail(m, 1))

# health.c: health monitoring
# ===========================

def SetErrorStatus(m: M, +e: U32) -> M:
  M.or_tm(m, 0, (e .&. 254 : U32))

def SetModeStatusError(m: M, +e: U32) -> M:
  M.or_tm(m, 1, (e .&. 252 : U32))

def SetSoftwareError(m: M, +e: U32) -> M:
  M.or_tm(m, 112, e)

def SetMode(m: M, +mode: U32) -> M:
  M.bind(M.tm(m, 1), m => x => M.set_tm(m, 1, ((x .&. 252) .|. (mode .&. 3) : U32)))

@unsafe def GetMode(m: M) -> M & U32:
  GetMode.k(M.tm(m, 1))

def GetMode.k(r: M & U32) -> M & U32:
  match r:
    case (m, +x):
      (m, (x .&. 3 : U32))

def Set_TC_Error(m: M) -> M:
  M.or_tm(m, 0, 1)

def Set_SU_Error(m: M, +i: U32, +e: U32) -> M:
  SetErrorStatus(M.or_tm(m, (12 + i : U32), (e .&. 252 : U32)), (16 << U32.to_nat(i) : U32))

def Clear_RTX_Errors(m: M) -> M:
  m = M.set_tm(m, 11, 255)
  m = M.set_tm(m, 25, 255)
  m = M.set_tm(m, 26, 255)
  m = M.set_tm(m, 46, 255)
  m = M.set_tm(m, 62, 255)
  m = M.set_tm(m, 78, 255)
  M.set_tm(m, 29, 255)

def ExceedsLimit(+v: U32, +lo: U32, +hi: U32) -> Bool:
  U32.is_lt(v, lo) || U32.is_gt(v, hi)

# if ExceedsLimit (tm[at], lo, hi) then k
@unsafe def tm_exceeds(m: M, +at: U32, +lo: U32, +hi: U32, k: M -> M) -> M:
  M.bind(M.tm(m, at), m => +v => M.when(ExceedsLimit(v, lo, hi), m, k))

@unsafe def UpdatePeriodCounter(r: M & U32, +full: U32, set: M -> U32 -> M) -> M:
  match r:
    case (m, 0):
      set(m, full)
    case (m, +c):
      set(m, (c - 1 : U32))

# The A/D channels
# ----------------

@unsafe def Convert_AD.lsb(r: M & U32, +msb: U32) -> M & P2:
  match r:
    case (m, +lsb):
      (m, P2{1, (msb * 256 + lsb : U32)})

@unsafe def Convert_AD.msb(r: M & U32) -> M & P2:
  match r:
    case (m, +msb):
      Convert_AD.lsb(Get_Result(m), msb)

@unsafe def Convert_AD.k(r: M & U32, +max: U32) -> M & P2:
  match r:
    case (m, +count):
      Convert_AD.ok(U32.is_lt(count, max), m)

@unsafe def Convert_AD.ok(c: Bool, m: M) -> M & P2:
  match c:
    case True{}:
      Convert_AD.msb(Get_Result(m))
    case False{}:
      (m, P2{0, 0})

# Convert_AD: (AD_execution_result, unsigned_ADC)
@unsafe def Convert_AD(m: M, +max: U32) -> M & P2:
  Convert_AD.k(adc_wait(Start_Conversion(m), 0, max), max)

@unsafe def Read_AD.conv(r: M & P2, +n: U32, +ch: U32) -> M & P2:
  match r:
    case (m, P2{+res, +u}):
      Read_AD.hit(M.confirm_hit_result(m), (n - 1 : U32), ch, res, u)

@unsafe def Read_AD.hit(r: M & U32, +n: U32, +ch: U32, +res: U32, +u: U32) -> M & P2:
  match r:
    case (m, 0):
      Read_AD.end(m, 0, res, u)
    case (m, _):
      Read_AD.loop(m, n, ch, res, u)

@unsafe def Read_AD.loop(m: M, +n: U32, +ch: U32, +res: U32, +u: U32) -> M & P2:
  match n:
    case 0:
      Read_AD.end1(M.confirm_hit_result(m), res, u)
    case _:
      m = M.set_confirm_hit_result(m, 0)
      m = M.bind(M.ADC_channel_register(m), m => x => M.set_ADC_channel_register(m, ((x .&. 128) .|. ch : U32)))
      Read_AD.conv(Convert_AD(Start_Conversion(m), 255), n, ch)

@unsafe def Read_AD.end1(r: M & U32, +res: U32, +u: U32) -> M & P2:
  match r:
    case (m, +c):
      Read_AD.end(m, c, res, u)

@unsafe def Read_AD.end(m: M, +confirm: U32, +res: U32, +u: U32) -> M & P2:
  match confirm:
    case 0:
      (M.when(U32.is_eq(res, 0), m, m => SetModeStatusError(m, 4)), P2{res, u})
    case _:
      (m, P2{2, 0})

# Read_AD_Channel (with ADC_max_tries and conversion_max_tries 255):
# (AD_execution_result, unsigned_ADC)
@unsafe def Read_AD_Channel(m: M, +ch: U32) -> M & P2:
  Read_AD.loop(m, 255, ch, 0, 0)

def voltage_channel(sel: U32) -> U32:
  match sel:
    case 0:
      16
    case 1:
      17
    case 2:
      18
    case 3:
      19
    case 4:
      84
    case 5:
      85
    case _:
      86

def MeasureVoltage.set(m: M, +sel: U32, +v: U32) -> M:
  match sel:
    case 0:
      M.set_tm(M.set_tm(m, 31, v), 47, v)
    case 1:
      M.set_tm(M.set_tm(m, 63, v), 79, v)
    case 2:
      M.set_tm(m, 27, v)
    case 3:
      M.set_tm(m, 24, v)
    case 4:
      M.set_tm(M.set_tm(m, 32, v), 48, v)
    case 5:
      M.set_tm(M.set_tm(m, 64, v), 80, v)
    case _:
      M.set_tm(m, 28, v)

@unsafe def MeasureVoltage.k(r: M & P2, +sel: U32) -> M:
  match r:
    case (m, P2{1, +u}):
      MeasureVoltage.set(m, sel, (u >> 8n : U32))
    case (m, _):
      SetSoftwareError(m, 1)

@unsafe def MeasureVoltage(m: M, +sel: U32) -> M:
  MeasureVoltage.k(Read_AD_Channel(m, voltage_channel(sel)), sel)

@unsafe def TemperatureFailure(m: M, +i: U32) -> M:
  m = SetSensorUnitOff_(m, i)
  m = SetErrorStatus(m, (16 << U32.to_nat(i) : U32))
  Set_SU_Error(m, i, 32)

@unsafe def MeasureTemperature.k(r: M & P2, +i: U32, +j: U32) -> M:
  match r:
    case (m, P2{+res, +u}):
      +t = Bool.pick(U32, U32.is_ne((u .&. 32768 : U32), 0), ((u .&. 32767) >> 7n : U32), 0)
      m = M.set_tm(m, (16 + 2 * i + j : U32), t)
      m = M.when(U32.is_gt(t, Bool.pick(U32, U32.is_eq(j, 0), 250, 244)), m, m => TemperatureFailure(m, i))
      M.when(U32.is_ne(res, 1), m, m => TemperatureFailure(SetSoftwareError(m, 1), i))

@unsafe def MeasureTemperature.j(m: M, +i: U32, +j: U32) -> M:
  MeasureTemperature.k(Read_AD_Channel(m, (5 + (i .&. 1) * 8 + (i .&. 2) * 12 + j : U32)), i, j)

@unsafe def MeasureTemperature(m: M, +i: U32) -> M:
  MeasureTemperature.j(MeasureTemperature.j(m, i, 0), i, 1)

def su_current_mask(i: U32) -> U32:
  (3 << U32.to_nat((2 * i : U32)) : U32)

def su_valid_value(i: U32) -> U32:
  (1 << U32.to_nat((2 * i : U32)) : U32)

@unsafe def HighVoltageCurrent.k(r: M & U32, +i: U32) -> M:
  match r:
    case (m, +x):
      M.when(U32.is_ne(x, su_valid_value(i)), m, m => Set_SU_Error(SetErrorStatus(m, (16 << U32.to_nat(i) : U32)), i, 128))

@unsafe def HighVoltageCurrent(m: M, +i: U32) -> M:
  HighVoltageCurrent.k(Check_Current(m, su_current_mask(i)), i)

@unsafe def LowVoltageCurrent.k(r: M & U32) -> M:
  match r:
    case (m, 0):
      m = LowVoltageCurrent.su(LowVoltageCurrent.su(LowVoltageCurrent.su(LowVoltageCurrent.su(m, 0), 1), 2), 3)
      SetErrorStatus(m, 240)
    case (m, _):
      m

@unsafe def LowVoltageCurrent.su(m: M, +i: U32) -> M:
  Set_SU_Error(SetSensorUnitOff_(m, i), i, 64)

@unsafe def LowVoltageCurrent(m: M) -> M:
  LowVoltageCurrent.k(V_Down(m))

# CalculateChecksum: the code checksum over one 547-octet part of the code
# memory per call (GET_CODE_BYTE is 0 in the harness, as Get_Code_Byte)
def Get_Code_Byte(a: U32) -> U32:
  0

@unsafe def checksum.loop(+i: U32, +end: U32, +x: U32) -> U32:
  checksum.c(U32.is_gt(i, end), i, end, x)

@unsafe def checksum.c(done: Bool, +i: U32, +end: U32, +x: U32) -> U32:
  match done:
    case True{}:
      x
    case False{}:
      checksum.loop((i + 1 : U32), end, (x .^. Get_Code_Byte(i) : U32))

@unsafe def CalculateChecksum.ref(r: M & U32, +x: U32) -> M:
  match r:
    case (m, +ref):
      M.when(U32.is_ne(x, ref), m, m => M.bind(M.code_not_patched(m), m => np => M.when(U32.is_ne(np, 0), m, m => Reboot(m, 5))))

@unsafe def CalculateChecksum.k(r: M & U32, +cc: U32) -> M:
  match r:
    case (m, +x0):
      +start = (cc * 547 : U32)
      +x = checksum.loop(start, Bool.pick(U32, U32.is_eq(cc, 59), 32767, (start + 546 : U32)), x0)
      m = M.set_code_checksum(m, x)
      M.when(U32.is_eq(cc, 0), m, m => CalculateChecksum.ref(M.reference_checksum(m), x))

@unsafe def CalculateChecksum(m: M, +cc: U32) -> M:
  m = M.when(U32.is_eq(cc, 59), m, m => M.set_code_not_patched(M.set_code_checksum(m, 0), 1))
  CalculateChecksum.k(M.code_checksum(m), cc)

# Self tests
# ----------

@unsafe def Monitor_SU_Voltage(m: M, +i: U32) -> M:
  +base = Bool.pick(U32, U32.is_lt(i, 2), 31, 63)
  m = tm_exceeds(m, base, 186, 228, m => Set_SU_Error(m, i, 4))
  m = tm_exceeds(m, (base + 1 : U32), 13, 34, m => Set_SU_Error(m, i, 4))
  m = tm_exceeds(m, 27, 168, 227, m => Set_SU_Error(m, i, 8))
  tm_exceeds(m, 28, 14, 44, m => Set_SU_Error(m, i, 8))

@unsafe def Monitor_DPU_Voltage(m: M) -> M:
  m = MeasureVoltage(m, 3)
  m = MeasureVoltage(m, 0)
  m = MeasureVoltage(m, 4)
  m = tm_exceeds(m, 31, 186, 228, m => SetModeStatusError(m, 128))
  m = tm_exceeds(m, 32, 13, 34, m => SetModeStatusError(m, 128))
  tm_exceeds(m, 24, 186, 228, m => SetModeStatusError(m, 128))

@unsafe def SelfTest_SU(m: M, +i: U32) -> M:
  m = LowVoltageCurrent(m)
  m = HighVoltageCurrent(m, i)
  m = MeasureVoltage(MeasureVoltage(MeasureVoltage(MeasureVoltage(m, 0), 1), 2), 3)
  m = MeasureVoltage(MeasureVoltage(MeasureVoltage(m, 4), 5), 6)
  m = Monitor_SU_Voltage(m, i)
  MeasureTemperature(m, i)

# if SU_state[i] == self_test_trigger_e, a self test error
@unsafe def ChannelTest.fail(m: M, +i: U32) -> M:
  M.bind(M.ar(m, (24 + i : U32)), m => +s => M.when(U32.is_eq(s, 6), m, m => M.set_ar(Set_SU_Error(m, i, 16), (24 + i : U32), 5)))

@unsafe def ExecuteChannelTest(m: M, +i: U32, +ch: U32, +level: U32) -> M:
  +plasma = U32.is_eq(ch, 0) || U32.is_eq(ch, 1) || U32.is_eq(ch, 4)
  m = M.ite(plasma, m, m => ChannelTest.plasma(m, i, ch, level), m => ChannelTest.piezo(m, i, ch, level))
  ChannelTest.fail(m, i)

@unsafe def ChannelTest.plasma(m: M, +i: U32, +ch: U32, +level: U32) -> M:
  m = EnableAnalogSwitch(SelectSelfTestChannel(m, ch), i)
  m = M.set_ar(m, (24 + i : U32), 6)
  m = SetTestPulseLevel(Enable_Hit_Trigger(m), level)
  m = M.when(U32.is_eq(ch, 1), m, m => ChannelTest.fail(m, i))
  m = Disable_Hit_Trigger(SetTestPulseLevel(m, 0))
  m = M.when(U32.is_ne(ch, 4), m, m => SetTriggerLevel(m, (i + 1 : U32), ch, 255))
  DisableAnalogSwitch(m, i)

@unsafe def ChannelTest.piezo(m: M, +i: U32, +ch: U32, +level: U32) -> M:
  m = SetTestPulseLevel(SelectSelfTestChannel(m, ch), level)
  m = M.set_ar(m, (24 + i : U32), 6)
  m = EnableAnalogSwitch(Enable_Hit_Trigger(m), i)
  m = DisableAnalogSwitch(SetTestPulseLevel(Disable_Hit_Trigger(m), 0), i)
  SetTriggerLevel(m, (i + 1 : U32), 5, 255)

@unsafe def SelfTestChannel.k(r: M & U32, +i: U32) -> M:
  match r:
    case (m, +n):
      m = SetTriggerLevel(m, n, 0, 255)
      m = SetTriggerLevel(m, n, 1, 255)
      m = SetTriggerLevel(m, n, 4, 255)
      m = SetTriggerLevel(m, n, 5, 255)
      m = SetTestPulseLevel(m, 0)
      m = ExecuteChannelTest(SetTriggerLevel(m, n, 0, 171), i, 0, 90)
      m = ExecuteChannelTest(SetTriggerLevel(m, n, 1, 128), i, 1, 42)
      m = ExecuteChannelTest(m, i, 4, 80)
      m = ExecuteChannelTest(SetTriggerLevel(m, n, 5, 43), i, 2, 246)
      m = ExecuteChannelTest(SetTriggerLevel(m, n, 5, 43), i, 3, 232)
      m = ExecuteChannelTest(SetTriggerLevel(m, n, 0, 21), i, 0, 19)
      m = ExecuteChannelTest(SetTriggerLevel(m, n, 1, 21), i, 1, 8)
      m = ExecuteChannelTest(m, i, 4, 16)
      m = ExecuteChannelTest(SetTriggerLevel(m, n, 5, 13), i, 2, 54)
      m = ExecuteChannelTest(SetTriggerLevel(m, n, 5, 13), i, 3, 54)
      RestoreSettings(Enable_Hit_Trigger(m), i)

@unsafe def SelfTestChannel(m: M, +i: U32) -> M:
  SelfTestChannel.k(M.self_test_SU_number(Disable_Hit_Trigger(m)), i)

@unsafe def RestoreSettings.k(r: M & L5, +n: U32) -> M:
  match r:
    case (m, L5{_, _, a, b, c}):
      m = SetTriggerLevel(m, n, 0, a)
      m = SetTriggerLevel(m, n, 1, b)
      m = SetTriggerLevel(m, n, 5, c)
      Switch_SU_State_(m, n, 3, 5)

@unsafe def RestoreSettings.n(r: M & U32, +i: U32) -> M:
  match r:
    case (m, +n):
      RestoreSettings.k(M.tm_l5(m, (31 + 16 * i : U32)), n)

@unsafe def RestoreSettings(m: M, +i: U32) -> M:
  RestoreSettings.n(M.self_test_SU_number(m), i)

# The monitoring rounds
# ---------------------

@unsafe def Monitor.r0(m: M) -> M:
  m = HighVoltageCurrent(m, 0)
  m = UpdatePeriodCounter(M.temp_meas_count(m), 5, m => x => M.set_temp_meas_count(m, x))
  m = UpdatePeriodCounter(M.voltage_meas_count(m), 17, m => x => M.set_voltage_meas_count(m, x))
  m = M.bind(M.hit_budget(m), m => x => M.set_hit_budget_left(m, x))
  M.bind(M.trigger_flag(m), m => f => M.when(U32.is_eq(f, 0), m, m => Enable_Hit_Trigger(m)))

@unsafe def Monitor.r6(r: M & U32) -> M:
  match r:
    case (m, 0):
      m
    case (m, +n):
      M.bind(su_state(m, n), m => s => M.when(U32.is_eq(s, 5), m, m => M.set_self_test_SU_number(SelfTestChannel(m, (n - 1 : U32)), 0)))

@unsafe def Monitor.r7b(r: M & U32) -> M:
  match r:
    case (m, 0):
      m
    case (m, +n):
      set_su_state(m, n, 5)

@unsafe def Monitor.r7(r: M & U32) -> M:
  match r:
    case (m, 0):
      m
    case (m, +n):
      Monitor.r7b(M.self_test_SU_number(SelfTest_SU(M.set_self_test_flag(m, 1), (n - 1 : U32))))

@unsafe def Monitor.round(m: M, +r: U32) -> M:
  match r:
    case 0:
      Monitor.r0(m)
    case 1:
      HighVoltageCurrent(m, 1)
    case 2:
      HighVoltageCurrent(m, 2)
    case 3:
      HighVoltageCurrent(m, 3)
    case 4:
      LowVoltageCurrent(m)
    case 5:
      M.bind(M.voltage_meas_count(m), m => +c => M.when(U32.is_lt(c, 7), m, m => MeasureVoltage(m, c)))
    case 6:
      Monitor.r6(M.self_test_SU_number(m))
    case 7:
      Monitor.r7(M.self_test_SU_number(m))
    case 9:
      M.bind(M.temp_meas_count(m), m => +c => M.when(U32.is_lt(c, 4), m, m => MeasureTemperature(m, c)))
    case _:
      m

@unsafe def Monitor(m: M, +r: U32) -> M:
  m = M.bind(M.checksum_count(m), m => +c => CalculateChecksum(m, c))
  m = UpdatePeriodCounter(M.checksum_count(m), 59, m => x => M.set_checksum_count(m, x))
  Monitor.round(m, r)

@unsafe def HandleHealthMonitoring(m: M) -> M:
  m = Update_SU_State(Update_SU_State(Update_SU_State(Update_SU_State(m, 0), 1), 2), 3)
  m = M.inc_internal_time(m)
  m = M.bind(M.health_mon_round(m), m => +r => Monitor(m, r))
  UpdatePeriodCounter(M.health_mon_round(m), 9, m => x => M.set_health_mon_round(m, x))

# Boot and the initialisation of the tasks
# ----------------------------------------

@unsafe def Set_SU_TriggerLevels.k(r: M & L5, +n: U32) -> M:
  match r:
    case (m, L5{_, _, a, b, c}):
      SetTriggerLevel(SetTriggerLevel(SetTriggerLevel(m, n, 0, a), n, 1, b), n, 5, c)

@unsafe def Set_SU_TriggerLevels(m: M, +n: U32) -> M:
  Set_SU_TriggerLevels.k(M.tm_l5(m, (31 + 16 * (n - 1) : U32)), n)

@unsafe def Boot.reset(r: M & U32) -> M:
  match r:
    case (m, +rc):
      m = M.when(U32.is_ne(rc, 3), m, m => M.set_reference_checksum(m, 0))
      M.when(U32.is_eq(rc, 0), m, m => Boot.power_up(m))

@unsafe def Boot.power_up(m: M) -> M:
  m = M.set_internal_time(m, 0)
  m = M.fill_tm(m, 120n, 0, 0)
  m = M.set_event_queue_length(m, 0)
  m = ClearEvents(m)
  m = InitClassification(m)
  Clear_RTX_Errors(m)

# Boot, from the power-up reset that the harness starts with (s_w_reset is 0;
# the other kinds of reset never reach Boot here)
@unsafe def Boot(m: M) -> M:
  m = M.bind(M.SU_ctrl_register(m), m => x => M.set_SU_ctrl_register(m, (x .|. 15 : U32)))
  m = M.bind(M.SU_ctrl_register(m), m => x => M.set_dm(m, 65488, x))
  m = M.set_max_events(m, 1261)
  m = SetSensorUnitOff_(SetSensorUnitOff_(SetSensorUnitOff_(SetSensorUnitOff_(m, 0), 1), 2), 3)
  m = M.bind(M.ADC_channel_register(m), m => x => M.set_ADC_channel_register(m, (x .|. 128 : U32)))
  m = Boot.reset(GetResetClass(m))
  m = SetMode(m, 0)
  m = M.set_tm(m, 10, 24)
  m = SignalMemoryErrors(m)
  m = SetTestPulseLevel(m, 0)
  Set_SU_TriggerLevels(Set_SU_TriggerLevels(Set_SU_TriggerLevels(Set_SU_TriggerLevels(m, 1), 2), 3), 4)

# InitTC_LookUp: TC_look_up[a] is ar[256 + a]
@unsafe def tc_kind(+a: U32) -> U32:
  match a:
    case 1:
      2
    case 2:
      2
    case 3:
      2
    case 5:
      4
    case 6:
      2
    case 9:
      2
    case 10:
      2
    case 11:
      2
    case 32:
      3
    case 48:
      3
    case 64:
      3
    case 80:
      3
    case _:
      tc_kind.more(a)

def tc_kind.more(+a: U32) -> U32:
  +lo = (a .&. 15 : U32)
  +hi = (a >> 4n : U32)
  +su = U32.is_ge(hi, 2) && U32.is_le(hi, 5) && U32.is_ge(lo, 1) && U32.is_le(lo, 13)
  +time = U32.is_ge(a, 12) && U32.is_le(a, 15)
  +mem = U32.is_eq(a, 16) || U32.is_eq(a, 111) || U32.is_eq(a, 21) || U32.is_eq(a, 106) || U32.is_eq(a, 31) || U32.is_eq(a, 96)
  +coeff = U32.is_ge(a, 112) && U32.is_le(a, 116)
  b2u(su || time || mem || coeff)

@unsafe def InitTC_LookUp(n: Nat, +a: U32, m: M) -> M:
  match n:
    case 0n:
      m
    case 1n+p:
      InitTC_LookUp(p, (a + 1 : U32), M.set_ar(m, (256 + a : U32), tc_kind(a)))

@unsafe def InitTelecommandTask(m: M) -> M:
  m = InitTC_LookUp(128n, 0, m)
  m = M.set_TC_state(m, 0)
  m = M.set_prev_TC_word(m, 0)
  m = M.set_prev_TC_address(m, 0)
  M.set_prev_TC_code(m, 0)

@unsafe def InitHealthMonitoring(m: M) -> M:
  m = InitTelecommandTask(m)
  m = Enable_Hit_Trigger(m)
  m = Monitor_DPU_Voltage(m)
  SetMode(m, 1)

# tc_hand.c: telecommands
# =======================
# TC_state: TC_handling 0, read_memory 1, memory_dump 2, write_memory 3,
# memory_patch 4, register_TM 5, SC_TM 6.

# WRITE_TM_MSB (error_status); WRITE_TM_LSB (mode_status)
@unsafe def tm_status(m: M) -> M:
  m = M.bind(M.tm(m, 0), m => x => M.set_tm_msb(m, x))
  M.bind(M.tm(m, 1), m => x => M.set_tm_lsb(m, x))

# WRITE_TM_MSB (*p); WRITE_TM_LSB (*(p + 1)) for p the telemetry pointer
@unsafe def tm_first(m: M, +reg: U32, +off: U32) -> M:
  m = M.bind(M.ptr(m, reg, off), m => x => M.set_tm_msb(m, x))
  m = M.bind(M.ptr(m, reg, (off + 1 : U32)), m => x => M.set_tm_lsb(m, x))
  M.set_tp_off(M.set_tp_reg(m, reg), (off + 2 : U32))

@unsafe def TC_ISR.sci(r: M & U32) -> M:
  match r:
    case (m, +fsi):
      +end = (44 + 28 * fsi - 1 : U32)
      m = M.set_te_off(M.set_te_reg(m, 1), end)
      m = M.set_sd16(m, 0, u16(((end + 1) / 2 : U32)))
      M.set_TC_state(tm_first(m, 1, 0), 6)

@unsafe def TC_ISR.rd(r: M & U32, +code: U32) -> M:
  match r:
    case (m, +st):
      M.bind(M.address_MSB(m), m => +hi => TC_ISR.rd2(U32.is_ne(st, 1) || U32.is_gt((hi * 256 + code : U32), 65248), m, (hi * 256 + code : U32)))

@unsafe def TC_ISR.rd2(bad: Bool, m: M, +addr: U32) -> M:
  match bad:
    case True{}:
      M.set_TC_state(tm_status(Set_TC_Error(m)), 0)
    case False{}:
      m = M.set_tp_off(M.set_tp_reg(m, 2), addr)
      m = M.set_te_off(M.set_te_reg(m, 2), (addr + 32 : U32))
      m = tm_status(m)
      m = M.bind(M.tm(m, 1), m => x => M.set_read_memory_checksum(m, x))
      M.set_TC_state(m, 2)

@unsafe def TC_ISR.cmd(m: M, +a: U32, +code: U32) -> M:
  match a:
    case 5:
      m = copy_time(m)
      m = M.set_te_off(M.set_te_reg(m, 0), 117)
      m = M.set_TC_state(tm_first(m, 0, code), 5)
      M.bind(M.tp_off(m), m => p => M.when(U32.is_gt(p, 117), m, m => M.set_tp_off(m, 0)))
    case 6:
      M.bind(M.tm(m, 1), m => x => M.ite(U32.is_eq((x .&. 3 : U32), 0), m, m => tm_status(Set_TC_Error(m)), m => TC_ISR.sci(M.free_slot_index(m))))
    case 96:
      TC_ISR.rd(M.TC_state(m), code)
    case _:
      tm_status(m)

@unsafe def TC_ISR.err(m: M, +a: U32, +code: U32, +word: U32, +err: U32) -> M:
  m = M.bind(M.tm(m, 0), m => es => M.when((U32.is_ne(a, 5) || U32.is_ne(err, 0)) && U32.is_eq((es .&. 3 : U32), 0), m, m => M.bind(M.internal_time(m), m => +t => M.set_tm32(M.set_tm16(m, 2, word), 4, t))))
  M.ite(U32.is_ne(err, 0), m, m => tm_status(M.or_tm(m, 0, err)), m => TC_ISR.cmd(m, a, code))

# the check of the TC against TC_look_up: the error bits, after mailing the
# TC if it is valid
@unsafe def TC_ISR.kind(r: M & U32, +a: U32, +code: U32, +word: U32) -> M:
  match r:
    case (m, 0):
      TC_ISR.err(m, a, code, word, 1)
    case (m, 1):
      TC_ISR.valid(True{}, m, a, code, word)
    case (m, 2):
      TC_ISR.valid(U32.is_eq(a, code), m, a, code, word)
    case (m, 3):
      TC_ISR.valid(U32.is_eq(code, 85) || U32.is_eq(code, 115) || U32.is_eq(code, 153), m, a, code, word)
    case (m, 4):
      TC_ISR.valid(U32.is_eq((code .&. 1 : U32), 0) && U32.is_le(code, 116), m, a, code, word)
    case (m, _):
      TC_ISR.err(m, a, code, word, 0)

@unsafe def TC_ISR.valid(ok: Bool, m: M, +a: U32, +code: U32, +word: U32) -> M:
  match ok:
    case True{}:
      TC_ISR.err(SendTaskMail(m, 0, word), a, code, word, 0)
    case False{}:
      TC_ISR.err(m, a, code, word, 1)

def parity(+x: U32) -> U32:
  +p4 = ((x .&. 15) .^. (x >> 4n) : U32)
  +p2 = ((p4 .&. 3) .^. (p4 >> 2n) : U32)
  ((p2 .&. 1) .^. (p2 >> 1n) : U32)

@unsafe def TC_ISR.par(m: M, +addr: U32, +code: U32, +word: U32) -> M:
  +a = (addr >> 1n : U32)
  M.ite(U32.is_ne(parity((addr .^. code : U32)), 0), m, m => TC_ISR.err(m, a, code, word, 2), m => TC_ISR.kind(M.ar(m, (256 + a : U32)), a, code, word))

@unsafe def TC_ISR.st(r: M & U32, +addr: U32, +code: U32) -> M:
  match r:
    case (m, 4):
      SendTaskMail(m, 0, (addr * 256 + code : U32))
    case (m, 5):
      TC_ISR.par(M.set_TC_state(m, 0), addr, code, (addr * 256 + code : U32))
    case (m, _):
      TC_ISR.par(m, addr, code, (addr * 256 + code : U32))

@unsafe def TC_ISR.lsb(r: M & U32, +addr: U32) -> M:
  match r:
    case (m, +code):
      TC_ISR.st(M.TC_state(m), addr, code)

@unsafe def TC_ISR.msb(r: M & U32) -> M:
  match r:
    case (m, +addr):
      TC_ISR.lsb(M.tc_lsb(m), addr)

@unsafe def TC_ISR.state(r: M & U32) -> M:
  match r:
    case (m, 6):
      m
    case (m, 2):
      m
    case (m, _):
      TC_ISR.msb(M.tc_msb(M.set_tc_timer_overflow(m, 0)))

@unsafe def TC_ISR.timer(r: M & U32) -> M:
  match r:
    case (m, 0):
      M.or_tm(m, 0, 1)
    case (m, _):
      TC_ISR.state(M.TC_state(m))

# TC_InterruptService: the parity and validity checks of a TC, which is
# mailed to the TC task, and the start of register, science and memory
# dump telemetry
@unsafe def TC_InterruptService(m: M) -> M:
  TC_ISR.timer(M.tc_timer_overflow(m))

# The TC task
# -----------

# the code memory patch, if the address and the command are right
@unsafe def MemoryPatch.code(c: Bool, m: M, +addr: U32, +cmd: U32) -> M:
  match c:
    case True{}:
      PatchCode(M.set_code_not_patched(m, 0), addr, cmd)
    case False{}:
      Set_TC_Error(m)

@unsafe def MemoryPatch.data(c: Bool, m: M, +addr: U32) -> M:
  match c:
    case True{}:
      MemoryPatch.copy(32n, 0, addr, m)
    case False{}:
      Set_TC_Error(m)

# SET_DATA_BYTE (address + i, memory_transfer_buffer[i]) for the 32 octets
@unsafe def MemoryPatch.copy(n: Nat, +i: U32, +addr: U32, m: M) -> M:
  match n:
    case 0n:
      m
    case 1n+p:
      MemoryPatch.copy.k(p, i, addr, M.ar(m, (128 + i : U32)))

@unsafe def MemoryPatch.copy.k(n: Nat, +i: U32, +addr: U32, r: M & U32) -> M:
  match r:
    case (m, +x):
      MemoryPatch.copy(n, (i + 1 : U32), addr, M.set_dm(m, u16((addr + i : U32)), x))

@unsafe def MemoryPatch.type(r: M & U32, +addr: U32, +msb: U32) -> M:
  match r:
    case (m, 1):
      MemoryPatch.data(U32.is_le(addr, 65248), m, addr)
    case (m, _):
      +ok = U32.is_eq(msb, 0) || U32.is_eq(msb, 9) || U32.is_eq(msb, 55) || U32.is_eq(msb, 90)
      MemoryPatch.code(U32.is_ge(addr, 4096) && U32.is_le(addr, 32736) && ok, m, addr, msb)

@unsafe def MemoryPatch.addr(r: M & U32, +msb: U32) -> M:
  match r:
    case (m, +hi):
      M.bind(M.address_LSB(m), m => lo => MemoryPatch.type(M.memory_type(m), (hi * 256 + lo : U32), msb))

@unsafe def MemoryPatch.sum(r: M & U32, +msb: U32, +code: U32) -> M:
  match r:
    case (m, +sum):
      m = M.ite(U32.is_eq(sum, code), m, m => MemoryPatch.addr(M.address_MSB(m), msb), m => SetModeStatusError(m, 16))
      M.set_TC_state(m, 0)

@unsafe def MemoryPatch.buf(r: M & U32, +msb: U32, +code: U32) -> M:
  match r:
    case (m, +i):
      M.ite(U32.is_lt(i, 32), m, m => MemoryPatch.put(m, i, msb, code), m => MemoryPatch.sum(M.write_checksum(m), msb, code))

@unsafe def MemoryPatch.put(m: M, +i: U32, +msb: U32, +code: U32) -> M:
  m = M.bind(M.write_checksum(m), m => x => M.set_write_checksum(m, (x .^. code : U32)))
  m = M.set_ar(M.set_ar(m, (128 + i : U32), msb), (128 + i + 1 : U32), code)
  M.set_TC_timeout(M.set_memory_buffer_index(m, (i + 2 : U32)), 100)

# MemoryPatch: a TC word into memory_transfer_buffer, or at the end its
# checksum and the write of the buffer
@unsafe def MemoryPatch(m: M, +word: U32, +code: U32) -> M:
  +msb = (word >> 8n : U32)
  m = M.bind(M.write_checksum(m), m => x => M.set_write_checksum(m, (x .^. msb : U32)))
  MemoryPatch.buf(M.memory_buffer_index(m), msb, code)

@unsafe def WriteMemory.k(r: M & U32, +a: U32, +code: U32) -> M:
  match r:
    case (m, +mt):
      +ok = (U32.is_eq(a, 111) && U32.is_eq(mt, 0)) || (U32.is_eq(a, 106) && U32.is_eq(mt, 1))
      M.ite(ok, m, m => M.set_TC_timeout(M.set_memory_buffer_index(M.set_address_LSB(M.set_TC_state(m, 4), code), 0), 100), m => Set_TC_Error(M.set_TC_state(m, 0)))

@unsafe def WriteMemory(m: M, +word: U32, +a: U32, +code: U32) -> M:
  m = M.bind(M.write_checksum(m), m => x => M.set_write_checksum(m, (x .^. (word >> 8n) .^. code : U32)))
  WriteMemory.k(M.memory_type(m), a, code)

# the SU-specific telecommands 0xN1 .. 0xND (N = 2 .. 5): a threshold (also
# set in the trigger level registers) or a classification setting, at
# telemetry offset lo + 1 of the SU's settings
@unsafe def UpdateTarget.su(m: M, +n: U32, +lo: U32, +code: U32) -> M:
  UpdateTarget.trig(M.set_tm(m, (31 + 16 * (n - 1) + lo + 1 : U32), code), n, lo, code)

@unsafe def UpdateTarget.trig(m: M, +n: U32, +lo: U32, +code: U32) -> M:
  match lo:
    case 1:
      SetTriggerLevel(m, n, 0, code)
    case 2:
      SetTriggerLevel(m, n, 1, code)
    case 3:
      SetTriggerLevel(m, n, 5, code)
    case _:
      m

@unsafe def UpdateTarget.time(r: M & U32, +prev: U32, +mask: U32, +x: U32, +timeout: U32) -> M:
  match r:
    case (m, +t):
      M.ite(U32.is_eq(prev, 0), m, m => M.set_TC_timeout(M.set_internal_time(m, ((t .&. mask) .|. x : U32)), timeout), m => Set_TC_Error(m))

@unsafe def UpdateTarget.time_prev(r: M & U32, +want: U32, +mask: U32, +x: U32, +timeout: U32) -> M:
  match r:
    case (m, +prev):
      UpdateTarget.time(M.internal_time(m), (prev .^. want : U32), mask, x, timeout)

@unsafe def UpdateTarget.switch(r: M & U32, +i: U32, +code: U32) -> M:
  match r:
    case (m, 2):
      Set_TC_Error(m)
    case (m, _):
      UpdateTarget.result(UpdateTarget.switch2(m, i, code))

@unsafe def UpdateTarget.switch2(m: M, +i: U32, +code: U32) -> M & U32:
  match code:
    case 85:
      Start_SU_SwitchingOn(m, i)
    case 115:
      SetSensorUnitOff(m, i)
    case _:
      Switch_SU_State(m, (i + 1 : U32), 4, 3)

@unsafe def UpdateTarget.result(r: M & U32) -> M:
  match r:
    case (m, 0):
      Set_TC_Error(m)
    case (m, _):
      m

@unsafe def UpdateTarget(m: M, +a: U32, +code: U32) -> M:
  match a:
    case 3:
      m = M.set_tm(m, 0, 0)
      m = Clear_RTX_Errors(m)
      m = M.set_tm(m, 112, 0)
      m = M.and_tm(m, 1, 3)
      M.and_tm(M.and_tm(M.and_tm(M.and_tm(m, 12, 3), 13, 3), 14, 3), 15, 3)
    case 15:
      M.set_TC_timeout(M.set_internal_time(m, (code << 24n : U32)), 100)
    case 14:
      UpdateTarget.time_prev(M.prev_TC_address(m), 15, 4278190080, (code << 16n : U32), 100)
    case 13:
      UpdateTarget.time_prev(M.prev_TC_address(m), 14, 4294901760, (code << 8n : U32), 100)
    case 12:
      M.bind(M.TC_timeout(m), m => +t => UpdateTarget.time_prev(M.prev_TC_address(m), 13, 4294967040, code, t))
    case 10:
      M.set_tm(m, 8, 0)
    case 11:
      M.set_tm(m, 9, 0)
    case _:
      UpdateTarget.other(m, a, code)

@unsafe def UpdateTarget.other(m: M, +a: U32, +code: U32) -> M:
  +hi = (a >> 4n : U32)
  +lo = (a .&. 15 : U32)
  +su = U32.is_ge(hi, 2) && U32.is_le(hi, 5)
  M.ite(U32.is_ge(a, 112) && U32.is_le(a, 116), m, m => M.set_tm(m, (114 + (a .&. 7) : U32), code), m => M.when(su, m, m => M.ite(U32.is_eq(lo, 0), m, m => UpdateTarget.switch(GetMode(m), (hi - 2 : U32), code), m => M.when(U32.is_le(lo, 13), m, m => UpdateTarget.su(m, (hi - 1 : U32), lo, code)))))

# Switch_SU_State of the four SUs
@unsafe def Switch_all(m: M, +state: U32, +expected: U32) -> M:
  m = Switch_SU_State_(m, 1, state, expected)
  m = Switch_SU_State_(m, 2, state, expected)
  m = Switch_SU_State_(m, 3, state, expected)
  Switch_SU_State_(m, 4, state, expected)

# START_ACQUISITION: is any SU switching on?
@unsafe def any_switching(n: Nat, +i: U32, +f: Bool, m: M) -> M & Bool:
  match n:
    case 0n:
      (m, f)
    case 1n+p:
      any_switching.k(p, i, f, M.ar(m, (24 + i : U32)))

@unsafe def any_switching.k(n: Nat, +i: U32, +f: Bool, r: M & U32) -> M & Bool:
  match r:
    case (m, +s):
      any_switching(n, (i + 1 : U32), f || U32.is_eq(s, 1) || U32.is_eq(s, 2), m)

@unsafe def StartAcq.k(r: M & Bool) -> M:
  match r:
    case (m, +f):
      M.bind(GetMode(m), m => +mode => M.ite(U32.is_eq(mode, 1) && Bool.not(f), m, m => SetMode(Switch_all(m, 7, 3), 2), m => Set_TC_Error(m)))

@unsafe def ExecuteCommand(m: M, +word: U32, +a: U32, +code: U32) -> M:
  match a:
    case 6:
      m
    case 5:
      m
    case 31:
      M.set_TC_state(M.set_address_MSB(m, code), 1)
    case 16:
      ExecuteCommand.wr(m, 0, word, code)
    case 21:
      ExecuteCommand.wr(m, 1, word, code)
    case 96:
      m
    case 111:
      M.bind(M.TC_state(m), m => s => M.when(U32.is_ne(s, 3), m, m => Set_TC_Error(m)))
    case 106:
      M.bind(M.TC_state(m), m => s => M.when(U32.is_ne(s, 3), m, m => Set_TC_Error(m)))
    case 9:
      Reboot(m, 2)
    case 1:
      StartAcq.k(any_switching(4n, 0, False{}, m))
    case 2:
      M.bind(GetMode(m), m => mode => M.ite(U32.is_eq(mode, 2), m, m => SetMode(Switch_all(m, 3, 7), 1), m => Set_TC_Error(m)))
    case _:
      UpdateTarget(m, a, code)

@unsafe def ExecuteCommand.wr(m: M, +mtype: U32, +word: U32, +code: U32) -> M:
  M.bind(GetMode(m), m => mode => M.ite(U32.is_eq(mode, 1), m, m => M.set_TC_state(M.set_write_checksum(M.set_TC_timeout(M.set_memory_type(M.set_address_MSB(m, code), mtype), 100), ((word >> 8n) .^. code : U32)), 3), m => Set_TC_Error(m)))

@unsafe def HandleTC.state(r: M & U32, +word: U32, +a: U32, +code: U32) -> M:
  match r:
    case (m, 1):
      M.when(U32.is_ne(a, 96), m, m => M.set_TC_state(Set_TC_Error(m), 0))
    case (m, 3):
      WriteMemory(m, word, a, code)
    case (m, 4):
      MemoryPatch(m, word, code)
    case (m, 0):
      ExecuteCommand(m, word, a, code)
    case (m, _):
      m

@unsafe def HandleTC.tm(r: M & U32, +word: U32, +a: U32, +code: U32) -> M:
  match r:
    case (m, +st):
      M.ite((U32.is_eq(st, 6) || U32.is_eq(st, 2)) && U32.is_eq(word, 65535), m, m => M.set_TC_state(M.when(U32.is_eq(st, 6), m, m => ClearEvents(m)), 0), m => HandleTC.state((m, st), word, a, code))

@unsafe def HandleTC.mail(r: M & P2) -> M:
  match r:
    case (m, P2{4, _}):
      m = M.set_rc_TC_word(m, 0)
      m = M.set_prev_TC_code(M.set_prev_TC_address(M.set_prev_TC_word(m, 0), 0), 0)
      m = M.bind(M.TC_state(m), m => s => M.when(U32.is_ne(s, 0), m, m => Set_TC_Error(m)))
      M.set_TC_state(m, 0)
    case (m, P2{_, +word}):
      +a = (word >> 9n : U32)
      +code = (word .&. 255 : U32)
      m = M.set_rc_TC_code(M.set_rc_TC_address(M.set_rc_TC_word(m, word), a), code)
      m = HandleTC.tm(M.TC_state(m), word, a, code)
      M.set_prev_TC_code(M.set_prev_TC_address(M.set_prev_TC_word(m, word), a), code)

# HandleTelecommand: the TC task's handling of one mailed TC (or of a time-out)
@unsafe def HandleTelecommand(m: M) -> M:
  HandleTC.mail(WaitMail(M.set_TC_timeout(m, 0), 0))

# The harness's test sequence (harness.c)
# =======================================
# FOR_PROBLEM, END_PROBLEM, CASE and the trace output are only markers for the
# analysis and print nothing; they are left out.

def tc_parity_msb(+msb: U32, +lsb: U32) -> U32:
  (msb .|. parity((msb .^. lsb : U32)) : U32)

@unsafe def Send_TC(m: M, +address: U32, +code: U32) -> M:
  +msb = tc_parity_msb(u8((address << 1n : U32)), code)
  m = M.set_tc_lsb(M.set_tc_msb(m, msb), code)
  m = M.set_tc_word(m, ((msb << 8n) .|. code : U32))
  TC_InterruptService(M.set_tc_timer_overflow(m, 1))

@unsafe def Send_TC_Word(m: M, +word: U32) -> M:
  m = M.set_tc_lsb(M.set_tc_msb(m, ((word >> 8n) .&. 255 : U32)), (word .&. 255 : U32))
  m = M.set_tc_word(m, word)
  TC_InterruptService(M.set_tc_timer_overflow(m, 1))

# Check (mail_count[box] == n)
@unsafe def chk.mail(m: M, +box: U32, +n: U32) -> M:
  chk.eq(M.ar(m, (8 + box : U32)), n)

@unsafe def Handle_TC(m: M) -> M:
  chk.mail(HandleTelecommand(chk.mail(m, 0, 1)), 0, 0)

@unsafe def Exec_TC(m: M, +address: U32, +code: U32) -> M:
  Handle_TC(Send_TC(m, address, code))

# Check (TC_state == s)
@unsafe def chk.state(m: M, +s: U32) -> M:
  chk.eq(M.TC_state(m), s)

# Check (telemetry_data.error_status == TC_ERROR)
@unsafe def chk.tc_error(m: M) -> M:
  chk.eq(M.tm(m, 0), 1)

@unsafe def Clear_Errors(m: M) -> M:
  chk.state(Check_No_Errors(Exec_TC(m, 3, 3)), 0)

# sum ^= (tc_word >> 8) ^ (tc_word & 0xff)
@unsafe def tc_sum(m: M, +sum: U32) -> M & U32:
  tc_sum.k(M.tc_word(m), sum)

@unsafe def tc_sum.k(r: M & U32, +sum: U32) -> M & U32:
  match r:
    case (m, +w):
      (m, (sum .^. (w >> 8n) .^. (w .&. 255) : U32))

@unsafe def Send_Patch.words(n: Nat, +i: U32, r: M & U32) -> M & U32:
  match n:
    case 0n:
      r
    case 1n+p:
      Send_Patch.word(p, i, r)

@unsafe def Send_Patch.word(n: Nat, +i: U32, r: M & U32) -> M & U32:
  match r:
    case (m, +sum):
      Send_Patch.handle(n, i, tc_sum(Send_TC_Word(m, (i << 6n : U32)), sum))

@unsafe def Send_Patch.handle(n: Nat, +i: U32, r: M & U32) -> M & U32:
  match r:
    case (m, +sum):
      Send_Patch.words(n, (i + 1 : U32), (Handle_TC(m), sum))

@unsafe def Send_Patch.lsb(r: M & U32, +lsb_tc: U32, +address: U32) -> M & U32:
  match r:
    case (m, +sum):
      Send_Patch.lsb2(tc_sum(Exec_TC(chk.state(Check_No_Errors(m), 3), lsb_tc, (address .&. 255 : U32)), sum))

@unsafe def Send_Patch.lsb2(r: M & U32) -> M & U32:
  match r:
    case (m, +sum):
      Send_Patch.words(16n, 0, (chk.state(Check_No_Errors(m), 4), sum))

# Send_Patch_Code / Send_Patch_Data: the TCs of a 32-octet memory write; the
# checksum of their words
@unsafe def Send_Patch(m: M, +msb_tc: U32, +lsb_tc: U32, +address: U32) -> M & U32:
  Send_Patch.lsb(tc_sum(Exec_TC(m, msb_tc, ((address >> 8n) .&. 255 : U32)), 0), lsb_tc, address)

@unsafe def Patch.sum(r: M & U32, +action: U32, +flip: U32) -> M:
  match r:
    case (m, +sum):
      +chsum = (sum .^. action .^. flip : U32)
      m = chk.zero(M.tm(m, 1), 16)
      Handle_TC(Send_TC_Word(m, ((action << 8n) .|. chsum : U32)))

# the common part of the memory patch cases: the patch, then its checksum
# word (the checksum xor action, also xor flip) and its handling
@unsafe def Patch(m: M, +code: Bool, +address: U32, +action: U32, +flip: U32) -> M:
  +msb_tc = Bool.pick(U32, code, 16, 21)
  +lsb_tc = Bool.pick(U32, code, 111, 106)
  Patch.sum(Send_Patch(m, msb_tc, lsb_tc, address), action, flip)

@unsafe def TM_n(n: Nat, m: M, +state: U32) -> M:
  match n:
    case 0n:
      m
    case 1n+p:
      TM_n(p, chk.state(TM_InterruptService(m), state), state)

@unsafe def Read_Data_Memory.tm(n: Nat, m: M) -> M:
  match n:
    case 0n:
      m
    case 1n+p:
      m = M.bind(M.tp_off(m), m => +a => M.bind(M.te_off(m), m => +b => Check(m, U32.is_lt(a, b))))
      Read_Data_Memory.tm(p, chk.state(TM_InterruptService(m), 2))

@unsafe def Read_Data_Memory(m: M, +address: U32) -> M:
  m = chk.state(Check_No_Errors(Exec_TC(m, 31, ((address >> 8n) .&. 255 : U32))), 1)
  m = chk.state(Check_No_Errors(Exec_TC(m, 96, (address .&. 255 : U32))), 2)
  m = Read_Data_Memory.tm(16n, m)
  m = M.bind(M.tp_off(m), m => +a => M.bind(M.te_off(m), m => +b => Check(m, U32.is_eq(a, b))))
  m = TM_InterruptService(m)
  chk.state(Check_No_Errors(Handle_TC(m)), 0)

# TC_ISR_Tests
# ------------

@unsafe def TC_ISR_Tests(m: M) -> M:
  # TC rejected because timer overflow is not set
  m = TC_InterruptService(M.set_tc_timer_overflow(m, 0))
  # TC rejected because TC_state is SC_TM_e
  m = Send_TC(M.set_TC_state(m, 6), 0, 0)
  # TC rejected because TC_state is memory_dump_e
  m = Send_TC(M.set_TC_state(m, 2), 0, 0)
  # TC in TC_state = memory_patch_e
  m = Send_TC(M.set_TC_state(m, 4), 0, 0)
  m = FlushMail(chk.mail(m, 0, 1), 0)
  # TC with parity error
  m = M.set_tc_timer_overflow(M.set_TC_state(m, 0), 1)
  m = M.set_tc_word(M.set_tc_lsb(M.set_tc_msb(m, 0), 1), 1)
  m = chk.nonzero(M.tm(TC_InterruptService(m), 0), 2)
  # TC = ERROR_STATUS_CLEAR, ok
  m = chk.nonzero(M.tm(Send_TC(m, 3, 3), 0), 2)
  m = FlushMail(chk.mail(m, 0, 1), 0)
  m = Check_No_Errors(M.set_tm(m, 0, 0))
  # TC = SEND_STATUS_REGISTER, ok
  m = chk.state(Check_No_Errors(Send_TC(m, 5, 8)), 5)
  m = FlushMail(chk.mail(m, 0, 1), 0)
  # TC type ALL_INVALID
  m = M.set_tm(chk.mail(chk.tc_error(Send_TC(m, 4, 4)), 0, 0), 0, 0)
  # TC type ONLY_EQUAL, fail
  m = M.set_tm(chk.mail(chk.tc_error(Send_TC(m, 3, 252)), 0, 0), 0, 0)
  # TC type ON_OFF_TC, fail
  m = M.set_tm(chk.mail(chk.tc_error(Send_TC(m, 64, 63)), 0, 0), 0, 0)
  # TC type ONLY_EVEN, fail (odd)
  m = M.set_tm(chk.mail(chk.tc_error(chk.state(Send_TC(m, 5, 5), 0)), 0, 0), 0, 0)
  # TC type ONLY_EVEN, fail (too large)
  M.set_tm(chk.mail(chk.tc_error(chk.state(Send_TC(m, 5, 118), 0)), 0, 0), 0, 0)

# TC_Task_Tests
# -------------

# Exec_TC of the four SUs' TCs 0xN0 + lo, N = 2 .. 5, then Check_No_Errors
@unsafe def Exec_SU_TCs(m: M, +lo: U32, +a: U32, +b: U32, +c: U32, +d: U32) -> M:
  m = Exec_TC(m, (32 + lo : U32), a)
  m = Exec_TC(m, (48 + lo : U32), b)
  m = Exec_TC(m, (64 + lo : U32), c)
  m = Exec_TC(m, (80 + lo : U32), d)
  Check_No_Errors(m)

# TC to set DEBIE time, with a sequence error at the last TC
@unsafe def Time_Error(m: M, +last_tc: U32, +last_code: U32, +want: U32) -> M:
  m = chk.tc_error(Exec_TC(m, last_tc, last_code))
  Clear_Errors(chk.eq(M.internal_time(m), want))

@unsafe def TC_Task_Tests(m: M) -> M:
  # TC = ERROR_STATUS_CLEAR, ok
  m = chk.nonzero(M.tm(Send_TC(M.set_tm(m, 0, 2), 3, 3), 0), 2)
  m = Check_No_Errors(Handle_TC(m))
  # TC to set SU parameters
  m = Exec_SU_TCs(m, 1, 23, 26, 32, 102)
  m = Exec_SU_TCs(m, 2, 205, 123, 99, 1)
  m = Exec_SU_TCs(m, 3, 14, 54, 74, 104)
  m = Exec_SU_TCs(m, 4, 104, 204, 214, 234)
  m = Exec_SU_TCs(m, 5, 104, 88, 66, 33)
  m = Exec_SU_TCs(m, 8, 61, 21, 81, 11)
  m = Exec_SU_TCs(m, 6, 14, 24, 33, 77)
  m = Exec_SU_TCs(m, 7, 14, 14, 14, 14)
  m = Exec_SU_TCs(m, 9, 191, 171, 161, 151)
  m = Exec_SU_TCs(m, 10, 11, 22, 33, 44)
  m = Exec_SU_TCs(m, 11, 111, 122, 133, 144)
  m = Exec_SU_TCs(m, 12, 11, 10, 9, 8)
  m = Exec_SU_TCs(m, 13, 211, 210, 209, 208)
  # TC to set classification coefficients
  m = Exec_TC(Exec_TC(Exec_TC(Exec_TC(Exec_TC(m, 112, 1), 113, 2), 114, 3), 115, 4), 116, 5)
  m = Check_No_Errors(m)
  # TC to patch code memory, call patch
  m = chk.state(Check_No_Errors(chk.zero(M.tm(Patch(m, True{}, 4352, 90, 0), 1), 16)), 0)
  # TC to patch code memory, no action
  m = chk.state(Check_No_Errors(chk.zero(M.tm(Patch(m, True{}, 4864, 0, 0), 1), 16)), 0)
  # TC to patch code memory, soft reset
  m = chk.state(Check_No_Errors(chk.zero(M.tm(Patch(m, True{}, 5120, 9, 0), 1), 16)), 0)
  # TC to patch code memory, warm reset
  m = chk.state(Check_No_Errors(chk.zero(M.tm(Patch(m, True{}, 8448, 55, 0), 1), 16)), 0)
  # TC to patch code memory, invalid action
  m = Clear_Errors(chk.zero(M.tm(chk.tc_error(Patch(m, True{}, 9216, 98, 0)), 1), 16))
  # TC to patch code memory, invalid address
  m = Clear_Errors(chk.zero(M.tm(chk.tc_error(Patch(m, True{}, 4095, 0, 0)), 1), 16))
  # TC to patch code memory, checksum error
  m = Clear_Errors(chk.state(chk.nonzero(M.tm(Patch(m, True{}, 4608, 90, 255), 1), 16), 0))
  # TC to patch code, TC sequence error at first word
  m = Clear_Errors(chk.zero(M.tm(chk.tc_error(Exec_TC(m, 111, 50)), 1), 16))
  # TC to patch code, TC sequence error at second word
  m = chk.state(Check_No_Errors(Exec_TC(m, 16, 50)), 3)
  m = Clear_Errors(chk.zero(M.tm(chk.tc_error(Exec_TC(m, 10, 10)), 1), 16))
  # TC to patch data memory
  m = chk.state(Check_No_Errors(chk.zero(M.tm(Patch(m, False{}, 8704, 17, 0), 1), 16)), 0)
  # TC to patch data memory, address error
  m = Clear_Errors(chk.zero(M.tm(chk.tc_error(Patch(m, False{}, 65264, 17, 0)), 1), 16))
  # TC to patch data memory, TC sequence error at first word
  m = Clear_Errors(chk.zero(M.tm(chk.tc_error(Exec_TC(m, 106, 50)), 1), 16))
  # TC to patch data memory, TC sequence error at second word
  m = chk.state(Check_No_Errors(Exec_TC(m, 21, 50)), 3)
  m = Clear_Errors(chk.zero(M.tm(chk.tc_error(Exec_TC(m, 10, 10)), 1), 16))
  # TC to patch data memory, checksum error
  m = Clear_Errors(chk.state(chk.nonzero(M.tm(Patch(m, False{}, 8960, 17, 255), 1), 16), 0))
  # TC to patch data memory, time-out on TC word reception
  m = Patch.timeout(Send_Patch(m, 21, 106, 8704))
  # TC timeout during TC handling, normal
  m = Check_No_Errors(chk.state(HandleTelecommand(chk.mail(m, 0, 0)), 0))
  # TC to read data memory
  m = Read_Data_Memory(m, 8257)
  # TC to read data memory, address error
  m = chk.state(Check_No_Errors(Exec_TC(m, 31, 254)), 1)
  m = Clear_Errors(chk.tc_error(Exec_TC(m, 96, 240)))
  # TC to read data memory, TC sequence error at first word
  m = Clear_Errors(chk.tc_error(Exec_TC(m, 96, 254)))
  # TC to read data memory, TC sequence error at second word
  m = chk.state(Check_No_Errors(Exec_TC(m, 31, 171)), 1)
  m = Clear_Errors(chk.tc_error(Exec_TC(m, 10, 10)))
  # TC = CLEAR_WATCHDOG_FAILURES
  m = chk.zero(M.tm(Check_No_Errors(Exec_TC(M.set_tm(m, 8, 3), 10, 10)), 8), 255)
  # TC = CLEAR_CHECKSUM_FAILURES
  m = chk.zero(M.tm(Check_No_Errors(Exec_TC(M.set_tm(m, 9, 9), 11, 11)), 9), 255)
  # TC to set DEBIE time
  m = Check_No_Errors(Exec_TC(m, 15, 68))
  m = Check_No_Errors(Exec_TC(m, 14, 51))
  m = Check_No_Errors(Exec_TC(m, 13, 34))
  m = Check_No_Errors(Exec_TC(m, 12, 17))
  m = chk.eq(M.internal_time(m), 1144201745)
  # TC to set DEBIE time, sequence error at byte 2
  m = Check_No_Errors(Exec_TC(M.set_internal_time(m, 17965876), 15, 68))
  m = Time_Error(m, 13, 51, 1140850688)
  # TC to set DEBIE time, sequence error at byte 1
  m = Check_No_Errors(Exec_TC(M.set_internal_time(m, 17965876), 15, 68))
  m = Check_No_Errors(Exec_TC(m, 14, 51))
  m = Time_Error(m, 12, 34, 1144193024)
  # TC to set DEBIE time, sequence error at byte 0
  m = Check_No_Errors(Exec_TC(M.set_internal_time(m, 17965876), 15, 68))
  m = Check_No_Errors(Exec_TC(m, 14, 51))
  m = Check_No_Errors(Exec_TC(m, 13, 34))
  m = Time_Error(m, 14, 17, 1144201728)
  # TC = SOFT_RESET
  m = Check_No_Errors(Exec_TC(m, 9, 9))
  # TC = STOP_ACQUISITION in STAND_BY, fail
  m = chk.eq(GetMode(m), 1)
  m = chk.tc_error(Exec_TC(m, 2, 2))
  Clear_Errors(chk.eq(GetMode(m), 1))

@unsafe def Patch.timeout(r: M & U32) -> M:
  match r:
    case (m, _):
      m = chk.mail(chk.zero(M.tm(chk.state(m, 4), 1), 16), 0, 0)
      m = chk.tc_error(chk.state(HandleTelecommand(m), 0))
      Clear_Errors(m)

# Monitoring_Task_Tests
# ---------------------

@unsafe def Monitor_Health(m: M) -> M:
  m = M.set_end_of_adc_count(M.set_start_conversion_count(m, 0), 0)
  m = HandleHealthMonitoring(m)
  M.set_end_of_adc_count(M.set_start_conversion_count(m, 0), 0)

# Check the four period counters
@unsafe def chk.counters(m: M, +h: U32, +t: U32, +v: U32, +c: U32) -> M:
  m = chk.eq(M.health_mon_round(m), h)
  m = chk.eq(M.temp_meas_count(m), t)
  m = chk.eq(M.voltage_meas_count(m), v)
  chk.eq(M.checksum_count(m), c)

@unsafe def Monitor_n(n: Nat, m: M) -> M:
  match n:
    case 0n:
      m
    case 1n+p:
      Monitor_n(p, Monitor_Health(m))

# Monitor_Health with max_adc_hits set to hits before each
@unsafe def Monitor_hits(n: Nat, +hits: U32, m: M) -> M:
  match n:
    case 0n:
      m
    case 1n+p:
      Monitor_hits(p, hits, Monitor_Health(M.set_max_adc_hits(m, hits)))

# the 180 seconds of the last case: also ad_random_failures = 2 when
# sec > 2 * tot_errors
@unsafe def Monitor_fail(n: Nat, +sec: U32, +tot: U32, m: M) -> M:
  match n:
    case 0n:
      m
    case 1n+p:
      m = M.set_max_adc_hits(m, 20)
      m = M.when(U32.is_gt(sec, (2 * tot : U32)), m, m => M.set_ad_random_failures(m, 2))
      Monitor_fail(p, (sec + 1 : U32), tot, Monitor_Health(m))

# the do-while loops of the error cases, until 20 errors
@unsafe def Monitor_errors(+tot: U32, +any: Bool, m: M) -> M:
  m = M.when(U32.is_eq(tot, 4), m, m => M.set_check_current_errors(m, 5))
  m = M.when(U32.is_eq(tot, 19), m, m => M.set_v_down_errors(m, 1))
  m = M.ite(any, m, m => Monitor_fail(180n, 1, tot, m), m => Monitor_n(180n, m))
  Monitor_errors.k(M.tm(m, 0), tot, any)

@unsafe def Monitor_errors.k(r: M & U32, +tot: U32, +any: Bool) -> M:
  match r:
    case (m, 0):
      Monitor_errors.next(m, tot, any)
    case (m, _):
      Monitor_errors.next(Clear_Errors(m), (tot + 1 : U32), any)

@unsafe def Monitor_errors.next(m: M, +tot: U32, +any: Bool) -> M:
  M.ite(U32.is_lt(tot, 20), m, m => Monitor_errors(tot, any, m), m => m)

@unsafe def Monitor_first(n: Nat, +sec: U32, m: M) -> M:
  match n:
    case 0n:
      m
    case 1n+p:
      Monitor_first(p, (sec + 1 : U32), chk.counters(Monitor_Health(m), (9 - sec : U32), 5, 17, (59 - sec : U32)))

@unsafe def Monitoring_Task_Tests(m: M) -> M:
  m = M.set_health_mon_round(m, 9)
  m = M.set_temp_meas_count(m, 5)
  m = M.set_voltage_meas_count(m, 17)
  m = M.set_checksum_count(m, 59)
  m = Set_AD_Nominal(m)
  # Monitoring without errors or interrupting hits
  m = Set_AD_Delay(m, 2)
  m = chk.counters(m, 9, 5, 17, 59)
  m = Monitor_first(9n, 1, m)
  m = chk.counters(Monitor_Health(m), 9, 4, 16, 49)
  m = Monitor_n(170n, m)
  m = Check_No_Errors(chk.counters(m, 9, 5, 17, 59))
  # Monitoring without errors, at most one interrupting hit
  m = Monitor_hits(180n, 1, M.set_total_adc_hits(m, 0))
  m = chk.nonzero(M.total_adc_hits(m), 4294967295)
  m = Check_No_Errors(chk.counters(m, 9, 5, 17, 59))
  # Monitoring without errors, many interrupting hits
  m = Monitor_hits(180n, 20, M.set_total_adc_hits(m, 0))
  m = chk.nonzero(M.total_adc_hits(m), 4294967295)
  m = Check_No_Errors(chk.counters(m, 9, 5, 17, 59))
  # Monitoring with SU errors, no interrupting hits
  m = M.set_max_adc_hits(Set_AD_Unlimited(m), 0)
  m = Check_No_Errors(Monitor_errors(0, False{}, m))
  # Monitoring with any kind of error and interrupting hit
  m = Set_AD_Unlimited(m)
  Check_No_Errors(Monitor_errors(0, True{}, m))

# TM_Tests
# --------

# TM interrupts while no TM_READY mail is in the TC mailbox
@unsafe def TM_until_ready(m: M) -> M:
  M.bind(M.ar(m, 8), m => n => M.when(U32.is_eq(n, 0), m, m => TM_until_ready(chk.state(TM_InterruptService(m), 6))))

@unsafe def TM_Tests(m: M) -> M:
  # One whole round of register TM
  m = chk.state(Check_No_Errors(Send_TC(m, 5, 0)), 5)
  m = chk.state(Handle_TC(m), 5)
  m = TM_n(60n, m, 5)
  # Partial register TM, stop by TC
  m = chk.state(Check_No_Errors(Send_TC(m, 5, 22)), 5)
  m = chk.state(Handle_TC(m), 5)
  m = TM_n(20n, m, 5)
  m = chk.state(Send_TC(m, 3, 3), 0)
  m = Check_No_Errors(Handle_TC(m))
  # Science Data TM
  m = chk.state(Check_No_Errors(Send_TC(m, 6, 6)), 6)
  m = chk.state(Handle_TC(m), 6)
  m = TM_until_ready(m)
  chk.state(Handle_TC(m), 0)

# Hit_ISR_Tests
# -------------

@unsafe def Trigger_SU_Hit(m: M, +su: U32) -> M:
  HandleHitTrigger(chk.mail(Set_Trigger_SU(m, su), 1, 0))

# Check (mail_message[ACQUISITION_MAILBOX] == v), then FlushMail
@unsafe def chk.acq(m: M, +v: U32) -> M:
  FlushMail(chk.eq(M.ar(chk.mail(m, 1, 1), 1), v), 1)

@unsafe def Hit.any(m: M, +su: U32) -> M:
  M.bind(M.hit_budget_left(m), m => b => M.when(U32.is_gt(b, 0), m, m => Hit.any.k(m, su)))

@unsafe def Hit.any.k(m: M, +su: U32) -> M:
  m = Trigger_SU_Hit(Random_AD_Delay(m), su)
  m = chk.mail(m, 1, 1)
  m = M.bind(M.ar(m, 1), m => x => Check(m, U32.is_eq((x .&. 7 : U32), (su + 1 : U32))))
  Hit.any(FlushMail(m, 1), Bool.pick(U32, U32.is_gt(su, 0), (su - 1 : U32), 3))

@unsafe def Hit.plain(m: M, +su: U32) -> M:
  chk.acq(Trigger_SU_Hit(m, su), (su + 1 : U32))

@unsafe def Hits_4(m: M) -> M:
  Hit.plain(Hit.plain(Hit.plain(Hit.plain(m, 0), 1), 2), 3)

@unsafe def Hit.fail(m: M, +su: U32) -> M:
  chk.acq(Trigger_SU_Hit(M.set_ad_conv_num(m, su), su), ((su + 1) .|. 128 : U32))

@unsafe def Self_Test_4(m: M, +before: U32, +after: U32, +bits: U32) -> M:
  m = Hit.self_test(m, 0, before, after, bits)
  m = Hit.self_test(m, 1, before, after, bits)
  m = Hit.self_test(m, 2, before, after, bits)
  Hit.self_test(m, 3, before, after, bits)

@unsafe def Hit_ISR_Tests(m: M) -> M:
  m = M.set_tm(m, 113, 0)
  # Hit Trigger, budget exhausted
  m = chk.eq(M.tm(m, 113), 0)
  m = M.set_hit_budget_left(m, 0)
  m = chk.eq(M.tm(chk.mail(Trigger_SU_Hit(m, 0), 1, 0), 113), 1)
  m = chk.eq(M.tm(chk.mail(Trigger_SU_Hit(m, 1), 1, 0), 113), 2)
  # Hit Trigger, budget exhausted for the 255th and 256th time
  m = M.set_hit_budget_left(M.set_tm(m, 113, 254), 0)
  m = chk.eq(M.tm(chk.mail(Trigger_SU_Hit(m, 3), 1, 0), 113), 255)
  m = chk.eq(M.tm(chk.mail(Trigger_SU_Hit(m, 1), 1, 0), 113), 255)
  # Hit Trigger, budget left, no A/D errors
  m = M.set_ad_conv_num(Set_AD_Delay(M.set_hit_budget_left(m, 15), 2), 0)
  m = Hits_4(m)
  m = chk.eq(M.hit_budget_left(m), 11)
  # Hit Trigger, budget left, no A/D errors, SU self test ok
  m = Self_Test_4(m, 6, 5, 0)
  # Hit Trigger, budget left, no A/D errors, SU self test wrong
  m = Self_Test_4(m, 5, 5, 64)
  m = M.set_self_test_SU_number(m, 0)
  m = M.fill_ar(m, 4n, 24, 0)
  # Hit Trigger, budget left, all A/D delays at limit but ok
  m = M.set_ad_conv_num(Set_AD_Delay(M.set_hit_budget_left(m, 15), 25), 0)
  m = Hits_4(m)
  m = chk.eq(M.hit_budget_left(m), 11)
  # Hit Trigger, budget left, one A/D failure, others at limit
  m = M.set_ar(M.set_hit_budget_left(m, 15), 16, 26)
  m = Hit.fail(Hit.fail(Hit.fail(Hit.fail(m, 0), 1), 2), 3)
  m = chk.eq(M.hit_budget_left(m), 11)
  # Hit Trigger, budget left, any number of A/D failures
  Hit.any(M.set_hit_budget_left(m, 80), 3)

# a self-test hit of SU su + 1 from SU state before: the state after and the
# mailed trigger (su + 1 | bits)
@unsafe def Hit.self_test(m: M, +su: U32, +before: U32, +after: U32, +bits: U32) -> M:
  m = M.set_ar(M.set_self_test_SU_number(m, (su + 1 : U32)), (24 + su : U32), before)
  m = Trigger_SU_Hit(m, su)
  m = chk.mail(m, 1, 1)
  m = chk.eq(M.ar(m, 1), ((su + 1) .|. bits : U32))
  FlushMail(chk.eq(M.ar(m, (24 + su : U32)), after), 1)

# Acquisition_Tests
# -----------------

@unsafe def Acquire_Hit(m: M) -> M:
  m = HandleHitTrigger(chk.mail(m, 1, 0))
  M.bind(M.ar(m, 9), m => n => M.when(U32.is_gt(n, 0), m, m => HandleAcquisition(m)))

@unsafe def Random_Hit(m: M) -> M:
  Acquire_Hit(Random_Event(M.set_hit_budget_left(M.inc_internal_time(m), 10)))

# Hits with Science Data not full: the number of hits
@unsafe def Hits_not_full(m: M, +hits: U32) -> M & U32:
  Hits_not_full.k(M.free_slot_index(m), hits)

@unsafe def Hits_not_full.k(r: M & U32, +hits: U32) -> M & U32:
  match r:
    case (m, +fsi):
      Hits_not_full.m(M.max_events(m), fsi, hits)

@unsafe def Hits_not_full.m(r: M & U32, +fsi: U32, +hits: U32) -> M & U32:
  match r:
    case (m, +me):
      Hits_not_full.c(U32.is_lt(fsi, me), m, hits)

@unsafe def Hits_not_full.c(c: Bool, m: M, +hits: U32) -> M & U32:
  match c:
    case True{}:
      Hits_not_full(Random_Hit(m), (hits + 1 : U32))
    case False{}:
      (m, hits)

@unsafe def Hits_full(n: Nat, m: M) -> M:
  match n:
    case 0n:
      m
    case 1n+p:
      Hits_full(p, Random_Hit(m))

@unsafe def Hits.full(r: M & U32) -> M:
  match r:
    case (m, +hits):
      Hits_full(U32.to_nat(hits), m)

# the science TM with hits during it
@unsafe def SC_TM_hits(m: M, +hits: U32) -> M & U32:
  SC_TM_hits.k(M.ar(m, 8), hits)

@unsafe def SC_TM_hits.k(r: M & U32, +hits: U32) -> M & U32:
  match r:
    case (m, 0):
      m = chk.state(TM_InterruptService(m), 6)
      SC_TM_hits.c(U32.is_lt(hits, 14), m, hits)
    case (m, _):
      (m, hits)

@unsafe def SC_TM_hits.c(c: Bool, m: M, +hits: U32) -> M & U32:
  match c:
    case True{}:
      m = Acquire_Hit(M.set_event_flag(Random_Event(M.inc_internal_time(m)), 1))
      +hits = (hits + 1 : U32)
      m = chk.eq(M.event_queue_length(m), Bool.pick(U32, U32.is_le(hits, 10), hits, 10))
      SC_TM_hits(m, hits)
    case False{}:
      SC_TM_hits(m, hits)

@unsafe def SC_TM_hits.end(r: M & U32) -> M:
  match r:
    case (m, +hits):
      m = chk.zero(M.hit_budget_left(m), 4294967295)
      m = Check(m, U32.is_eq(hits, 14))
      m = chk.state(Handle_TC(m), 0)
      m = chk.zero(M.event_queue_length(m), 4294967295)
      chk.eq(M.free_slot_index(m), 10)

@unsafe def SU_on(m: M, +su: U32) -> M:
  chk.eq(M.ar(Check_No_Errors(Exec_TC(chk.eq(M.ar(m, (24 + su : U32)), 0), (32 + 16 * su : U32), 85)), (24 + su : U32)), 1)

@unsafe def SU_off(m: M, +su: U32) -> M:
  chk.eq(M.ar(Check_No_Errors(Exec_TC(m, (32 + 16 * su : U32), 115)), (24 + su : U32)), 0)

# Turn the SUs ON, then two health monitoring rounds to switching_e and on_e
@unsafe def SUs_on(m: M) -> M:
  m = SU_on(SU_on(SU_on(SU_on(m, 0), 1), 2), 3)
  m = Set_AD_Nominal(m)
  m = M.set_v_down_errors(M.set_check_current_errors(M.set_ad_random_failures(M.set_max_adc_hits(m, 0), 0), 0), 0)
  m = chk.su_states(Monitor_Health(m), 2)
  chk.su_states(Monitor_Health(m), 3)

# Check (SU_state[i] == s) for the four SUs
@unsafe def chk.su_states(m: M, +s: U32) -> M:
  chk.eq(M.ar(chk.eq(M.ar(chk.eq(M.ar(chk.eq(M.ar(m, 24), s), 25), s), 26), s), 27), s)

# Turn the SUs OFF
@unsafe def SUs_off(m: M) -> M:
  SU_off(SU_off(SU_off(SU_off(m, 0), 1), 2), 3)

@unsafe def Acquisition_Tests(m: M) -> M:
  # Turn Sensor Units ON
  m = SUs_on(m)
  # SWITCH_SU_ON when already ON, fail
  m = Clear_Errors(chk.eq(M.ar(chk.tc_error(Exec_TC(m, 48, 85)), 25), 3))
  # Start Acquisition
  m = chk.eq(GetMode(m), 1)
  m = chk.eq(GetMode(Check_No_Errors(Exec_TC(m, 1, 1))), 2)
  m = chk.su_states(m, 7)
  # TC = SWITCH_SU in ACQUISITION, fail
  m = Clear_Errors(chk.tc_error(Exec_TC(m, 32, 85)))
  # TC = START_ACQUISITION in ACQUISITION, fail
  m = Clear_Errors(chk.eq(GetMode(chk.tc_error(Exec_TC(m, 1, 1))), 2))
  # Hits with Science Data not full, then as many with Science Data full
  m = Hits.full(Hits_not_full(Set_AD_Delay(m, 2), 0))
  # Science Data TM, full Science Data, some hits during TM
  m = chk.state(Check_No_Errors(Send_TC(m, 6, 6)), 6)
  m = chk.state(Handle_TC(m), 6)
  m = M.set_hit_budget_left(m, 12)
  m = chk.zero(M.event_queue_length(m), 4294967295)
  m = SC_TM_hits.end(SC_TM_hits(m, 0))
  # Switch to Self Test in Acquisition mode, fail
  m = chk.eq(GetMode(m), 2)
  m = chk.zero(M.tm(m, 0), 1)
  m = chk.nonzero(M.tm(Exec_TC(m, 48, 153), 0), 1)
  m = chk.zero(M.tm(Exec_TC(m, 3, 3), 0), 1)
  # Stop acquisition
  m = chk.eq(GetMode(Check_No_Errors(Exec_TC(m, 2, 2))), 1)
  m = chk.su_states(m, 3)
  # Turn Sensor Units OFF
  SUs_off(m)

# SU_Self_Test_Tests
# ------------------

# health monitoring until round 7, then the self test of SU2 in two rounds
@unsafe def Self_Test_Rounds(m: M) -> M:
  m = Monitor_to_7(m)
  m = chk.eq(M.ar(chk.eq(M.self_test_SU_number(m), 2), 25), 4)
  m = Monitor_Health(m)
  m = chk.eq(M.ar(chk.eq(M.self_test_SU_number(m), 2), 25), 5)
  m = chk.eq(M.health_mon_round(m), 6)
  m = Monitor_Health(m)
  chk.eq(M.ar(chk.eq(M.self_test_SU_number(m), 0), 25), 3)

@unsafe def Monitor_to_7(m: M) -> M:
  M.bind(M.health_mon_round(m), m => r => M.when(U32.is_ne(r, 7), m, m => Monitor_to_7(Monitor_Health(m))))

# the self-test hits of the four SUs from SU state before
@unsafe def Self_Test_Hits(m: M, +before: U32, +after: U32, +bits: U32) -> M:
  m = M.set_ad_conv_num(Set_AD_Delay(M.set_hit_budget_left(m, 15), 2), 0)
  m = Self_Test_4(m, before, after, bits)
  chk.eq(M.hit_budget_left(m), 11)

@unsafe def SU_Self_Test_Tests(m: M) -> M:
  m = M.set_sim_self_test(m, 1)
  # Turn Sensor Units ON for Self Test
  m = SUs_on(m)
  # Switch SU2 to Self Test in Standby mode
  m = Check_No_Errors(chk.eq(GetMode(m), 1))
  m = Check_No_Errors(Exec_TC(m, 48, 153))
  m = chk.eq(M.ar(chk.eq(M.self_test_SU_number(m), 2), 25), 4)
  # Switch SU3 (also) to Self Test, fail
  m = chk.nonzero(M.tm(Exec_TC(m, 64, 153), 0), 1)
  m = chk.zero(M.tm(Exec_TC(m, 3, 3), 0), 1)
  m = Check_No_Errors(chk.eq(M.self_test_SU_number(m), 2))
  # Run Self Test for SU2
  m = Check_No_Errors(Self_Test_Rounds(m))
  # Run Self Test for SU2, fail
  m = Check_No_Errors(chk.eq(GetMode(m), 1))
  m = Check_No_Errors(Exec_TC(m, 48, 153))
  m = chk.eq(M.ar(chk.eq(M.self_test_SU_number(m), 2), 25), 4)
  m = Self_Test_Rounds(M.set_sim_self_test(m, 0))
  m = chk.nonzero(M.tm(m, 13), 16)
  m = Clear_Errors(chk.eq(M.tm(m, 0), 32))
  # Hit Trigger, SU Self Test, correct pulse
  m = Self_Test_Hits(m, 6, 5, 0)
  # Hit Trigger, SU Self Test, incorrect pulse
  m = Self_Test_Hits(m, 5, 5, 64)
  # Hit Trigger, SU Self Test, other pulse
  m = Check_No_Errors(Self_Test_Hits(m, 3, 3, 0))
  # Turn Sensor Units OFF after Self Tests
  SUs_off(m)

# The tables and the start
# ========================

# ad_random[319] of harness.c, two hex digits per octet
def ad_random() -> String:
  "6adeba90f21848f39e2b31dbe07ec61843d0d76ebcee939a06b23d1fc1516669bf1c9cfc9bf7f2d0f4266069c4d9dbd4e72b8aea9fab403ec3d821613b0fc149d3099a4d33527b8e7e7b6a884f84a2b483d9ba797d8fdfb28c86774f2986d48b11655574f4768388d6a6a73322a32e8806549037d5dbce7c0bd1e1c07da50bc9afe375c5f5afaae22aff6e840e0410f078dc963d2296645b7b9e8345bab8e131c70ae031ce293d01b8fc79833dd140e146fae7c5dcc41c24295aefeb9257ba06131d35efb02d692092b182008e3b12b378d718b3540fd18e885d4e2b30302d85aa2101e12c35a1eea217ed601b98ea128521de4526ef123c028cd749bd02a77de71c15f9aa4415b1aa765ef2b4fb8577b932b4c970e1db449f5b87caaacb43537e49ec1a131de11b13c334955d5ac3d03305824a2e6d39eb9c65817fa16211"

# event_class[256] of classtab.c, one digit per class
def event_class() -> String:
  "0000000000000000000000003333333300000000333333335555555588888888000000003333333313131313141414141313131314141414151515151818181800000000333333331313131311441144113311331144114411551155118811881111666611117777222222272222222922222227222222292222222722222229"

def hex(c: Char) -> U32:
  +x = Char.to_u32(c)
  Bool.pick(U32, U32.is_ge(x, 97), (x - 87 : U32), (x - 48 : U32))

def load_hex(s: String, +i: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SCon{c, SCon{d, t}}:
      load_hex(t, (i + 1 : U32), Array.set(U32, a, i, ((hex(c) * 16) + hex(d) : U32)))
    case _:
      a

def load_dec(s: String, +i: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SCon{c, t}:
      load_dec(t, (i + 1 : U32), Array.set(U32, a, i, (Char.to_u32(c) - 48 : U32)))
    case SNil{}:
      a

# the machine as the C program starts: the initialised globals
def M.init() -> M:
  ar = arr.fill(40n, 80, 65535, Array.new(U32, 9n, 0))
  tb = load_dec(event_class(), 512, load_hex(ad_random(), 0, Array.new(U32, 10n, 0)))
  M{HA{0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}, HB{0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 1, 0, 0, 134, 77, 88, 102, 0, 0, 0, 0, 0, 0, 0}, T{0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}, D{0, 0, 20, 20, 0, 5, 17, 59, 0, 0, 128, 0, 9, 0, 0, 0, 0, 0, 0, 0, 0}, Array.new(U32, 7n, 0), Array.new(U32, 16n, 0), Array.new(U32, 16n, 0), Array.new(Ev, 4n, Ev.zero()), ar, tb}

# h = h * 31 + a[i] for i = i0 .. i0 + n - 1
@unsafe def hash.arr(n: Nat, +i: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (a, h)
    case 1n+p:
      hash.arr.k(p, i, h, a[i])

def hash.arr.k(n: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  hash.arr(n, (i + 1 : U32), (h * 31 + x : U32), a)

def hash(+h: U32, +x: U32) -> U32:
  (h * 31 + x : U32)

@unsafe def hash.tm(m: M, +h: U32) -> M & U32:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      hash.tm.k(ha, hb, t, d, sd, dm, eq, ar, tb, hash.arr(120n, 0, h, tm))

@unsafe def hash.tm.k(ha: HA, hb: HB, t: T, d: D, sd: Array<U32>, dm: Array<U32>, eq: Array<Ev>, ar: Array<U32>, tb: Array<U32>, r: Array<U32> & U32) -> M & U32:
  (tm, +h) = r
  hash.sd(M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, h)

@unsafe def hash.sd(m: M, +h: U32) -> M & U32:
  match m:
    case M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}:
      hash.sd.k(ha, hb, t, d, tm, dm, eq, ar, tb, hash.arr(35352n, 0, h, sd))

@unsafe def hash.sd.k(ha: HA, hb: HB, t: T, d: D, tm: Array<U32>, dm: Array<U32>, eq: Array<Ev>, ar: Array<U32>, tb: Array<U32>, r: Array<U32> & U32) -> M & U32:
  (sd, +h) = r
  hash.dm(M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, h)

@unsafe def hash.dm(m: M, +h: U32) -> M & U32:
  match m:
    case M{ha, +hb, t, +d, tm, sd, dm, eq, ar, tb}:
      hash.dm.k(ha, hb, t, d, tm, sd, eq, ar, tb, hash.arr(65536n, 0, h, dm))

def hash.dm.k(+ha: HA, +hb: HB, t: T, +d: D, tm: Array<U32>, sd: Array<U32>, eq: Array<Ev>, ar: Array<U32>, tb: Array<U32>, r: Array<U32> & U32) -> M & U32:
  (dm, +h) = r
  +h = hash(h, HB.checks(hb))
  +h = hash(h, HB.check_errors(hb))
  +h = hash(h, D.internal_time(d))
  +h = hash(h, HA.total_adc_hits(ha))
  +h = hash(h, HB.mail_overflows(hb))
  (M{ha, hb, t, d, tm, sd, dm, eq, ar, tb}, h)

# StartSystem: the rounds of the harness's tests (TARGET_REPEAT_TEST repeats
# them), each followed by its hash: telemetry_data, science_data,
# data_memory, the round's checks and the totals of failed checks,
# internal_time, total_adc_hits and mail_overflows
@unsafe def test_round(m: M) -> M:
  m = M.inc_test_round(m)
  m = TC_ISR_Tests(m)
  m = TC_Task_Tests(m)
  m = Monitoring_Task_Tests(m)
  m = TM_Tests(m)
  m = Hit_ISR_Tests(m)
  m = Acquisition_Tests(m)
  SU_Self_Test_Tests(m)

type R is Data:
  R{checks: U32, hash: U32}

@unsafe def rounds(n: Nat, m: M, r: R) -> M & R:
  match n:
    case 0n:
      (m, r)
    case 1n+p:
      match r:
        case R{c, h}:
          rounds.k(p, hash.tm(test_round(m), h), c)

@unsafe def rounds.k(n: Nat, r: M & U32, +c: U32) -> M & R:
  match r:
    case (m, +h):
      rounds.c(n, M.checks(m), c, h)

@unsafe def rounds.c(n: Nat, r: M & U32, +c: U32, +h: U32) -> M & R:
  match r:
    case (m, +x):
      rounds(n, M.set_checks(m, 0), R{(c + x : U32), h})

@unsafe def report(+runs: U32, r: M & R) -> String:
  match r:
    case (m, R{+c, +h}):
      report.k(runs, c, h, M.check_errors(m))

@unsafe def report.k(+runs: U32, +c: U32, +h: U32, r: M & U32) -> String:
  match r:
    case (_, +e):
      "runs " ++ U32.show(runs) ++ "\nchecks " ++ U32.show(c) ++ "\nerrors " ++ U32.show(e) ++ "\nhash " ++ U32.show(h)

@unsafe def debie(n: Nat) -> M & R:
  rounds(n, InitHealthMonitoring(Boot(M.init())), R{0, 0})

@unsafe def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(20n, List.length(&1, String, args))
    IO.print(report(U32.from_nat(r), debie(r)))
