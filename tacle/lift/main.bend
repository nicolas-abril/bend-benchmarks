# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's lift (tacle/tacle-bench @ c6a0d73e47,
# bench/app/lift/lift.c, liftlibcontrol.c, liftlibio.c: Martin Schoeberl's
# lift controller, ported to C by Benedikt Huber); deviations in
# tacle/README.md.
# Licence: GPL-3.0-or-later, as lift is (LICENSES/GPL-3.0); this program is
# free software: you can redistribute it and/or modify it under the terms of
# the GNU General Public License, version 3 or (at your option) any later
# version, and comes with no warranty.
#
# lift: the controller of a factory lift (14 levels, a load position), run
# for 1001 ticks of 10 ms, RUNS times. Each tick reads the 10 digital inputs
# through a 3-sample majority vote, runs one controller step (take a new
# command from the buttons, or count the motor's impulses and drive or stop
# the motor towards the target count; then find the level from the count and
# light its LED) and folds the motor outputs and LEDs into a checksum. The
# I/O words and the level table are Array<U32>s, as the C's arrays; the
# controller's 14 int globals are a record, Ctl. TACLeBench feeds a zero
# stimulus (the lift never moves); run k feeds a stimulus made from k and the
# tick: an impulse square wave and, every 8 ticks, buttons and the
# top/bottom/load sensors drawn from a hash. Every run starts from the
# program's initial state. Prints the run count and a hash, h = h * 31 + x,
# of every run's lift_checksum and final position count. RUNS is 40,000
# times the number of command-line words (1 with no arguments).

import Base

# C int comparisons (two's complement in a U32)
def I32.flip(+a: U32) -> U32:
  U32.xor(a, 2147483648)

def I32.is_lt(+a: U32, +b: U32) -> Bool:
  U32.is_lt(I32.flip(a), I32.flip(b))

def I32.is_gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(I32.flip(a), I32.flip(b))

def I32.is_ge(+a: U32, +b: U32) -> Bool:
  U32.is_ge(I32.flip(a), I32.flip(b))

# State
# -----

# liftlibcontrol's int globals: the controller
type Ctl is Data:
  Ctl{one_level: U32, cnt_valid: U32, cnt: U32, level: U32, load_level: U32, load_pending: U32, load_sensor: U32, cmd: U32, tim_motor: U32, tim_imp: U32, direction_up: U32, last_imp: U32, dbg_cnt: U32, end_cnt: U32}

def Ctl.one_level(c: Ctl) -> U32:
  match c:
    case Ctl{x, _, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Ctl.cnt_valid(c: Ctl) -> U32:
  match c:
    case Ctl{_, x, _, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Ctl.cnt(c: Ctl) -> U32:
  match c:
    case Ctl{_, _, x, _, _, _, _, _, _, _, _, _, _, _}:
      x

def Ctl.level(c: Ctl) -> U32:
  match c:
    case Ctl{_, _, _, x, _, _, _, _, _, _, _, _, _, _}:
      x

def Ctl.load_level(c: Ctl) -> U32:
  match c:
    case Ctl{_, _, _, _, x, _, _, _, _, _, _, _, _, _}:
      x

def Ctl.load_pending(c: Ctl) -> U32:
  match c:
    case Ctl{_, _, _, _, _, x, _, _, _, _, _, _, _, _}:
      x

def Ctl.load_sensor(c: Ctl) -> U32:
  match c:
    case Ctl{_, _, _, _, _, _, x, _, _, _, _, _, _, _}:
      x

def Ctl.cmd(c: Ctl) -> U32:
  match c:
    case Ctl{_, _, _, _, _, _, _, x, _, _, _, _, _, _}:
      x

def Ctl.tim_motor(c: Ctl) -> U32:
  match c:
    case Ctl{_, _, _, _, _, _, _, _, x, _, _, _, _, _}:
      x

def Ctl.tim_imp(c: Ctl) -> U32:
  match c:
    case Ctl{_, _, _, _, _, _, _, _, _, x, _, _, _, _}:
      x

def Ctl.direction_up(c: Ctl) -> U32:
  match c:
    case Ctl{_, _, _, _, _, _, _, _, _, _, x, _, _, _}:
      x

def Ctl.last_imp(c: Ctl) -> U32:
  match c:
    case Ctl{_, _, _, _, _, _, _, _, _, _, _, x, _, _}:
      x

def Ctl.dbg_cnt(c: Ctl) -> U32:
  match c:
    case Ctl{_, _, _, _, _, _, _, _, _, _, _, _, x, _}:
      x

def Ctl.end_cnt(c: Ctl) -> U32:
  match c:
    case Ctl{_, _, _, _, _, _, _, _, _, _, _, _, _, x}:
      x

def Ctl.set_one_level(c: Ctl, v: U32) -> Ctl:
  match c:
    case Ctl{_, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13}:
      Ctl{v, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13}

def Ctl.set_cnt_valid(c: Ctl, v: U32) -> Ctl:
  match c:
    case Ctl{a0, _, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13}:
      Ctl{a0, v, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13}

def Ctl.set_cnt(c: Ctl, v: U32) -> Ctl:
  match c:
    case Ctl{a0, a1, _, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13}:
      Ctl{a0, a1, v, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13}

def Ctl.set_level(c: Ctl, v: U32) -> Ctl:
  match c:
    case Ctl{a0, a1, a2, _, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13}:
      Ctl{a0, a1, a2, v, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13}

def Ctl.set_load_level(c: Ctl, v: U32) -> Ctl:
  match c:
    case Ctl{a0, a1, a2, a3, _, a5, a6, a7, a8, a9, a10, a11, a12, a13}:
      Ctl{a0, a1, a2, a3, v, a5, a6, a7, a8, a9, a10, a11, a12, a13}

def Ctl.set_load_pending(c: Ctl, v: U32) -> Ctl:
  match c:
    case Ctl{a0, a1, a2, a3, a4, _, a6, a7, a8, a9, a10, a11, a12, a13}:
      Ctl{a0, a1, a2, a3, a4, v, a6, a7, a8, a9, a10, a11, a12, a13}

def Ctl.set_load_sensor(c: Ctl, v: U32) -> Ctl:
  match c:
    case Ctl{a0, a1, a2, a3, a4, a5, _, a7, a8, a9, a10, a11, a12, a13}:
      Ctl{a0, a1, a2, a3, a4, a5, v, a7, a8, a9, a10, a11, a12, a13}

def Ctl.set_cmd(c: Ctl, v: U32) -> Ctl:
  match c:
    case Ctl{a0, a1, a2, a3, a4, a5, a6, _, a8, a9, a10, a11, a12, a13}:
      Ctl{a0, a1, a2, a3, a4, a5, a6, v, a8, a9, a10, a11, a12, a13}

def Ctl.set_tim_motor(c: Ctl, v: U32) -> Ctl:
  match c:
    case Ctl{a0, a1, a2, a3, a4, a5, a6, a7, _, a9, a10, a11, a12, a13}:
      Ctl{a0, a1, a2, a3, a4, a5, a6, a7, v, a9, a10, a11, a12, a13}

def Ctl.set_tim_imp(c: Ctl, v: U32) -> Ctl:
  match c:
    case Ctl{a0, a1, a2, a3, a4, a5, a6, a7, a8, _, a10, a11, a12, a13}:
      Ctl{a0, a1, a2, a3, a4, a5, a6, a7, a8, v, a10, a11, a12, a13}

def Ctl.set_direction_up(c: Ctl, v: U32) -> Ctl:
  match c:
    case Ctl{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, _, a11, a12, a13}:
      Ctl{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, v, a11, a12, a13}

def Ctl.set_last_imp(c: Ctl, v: U32) -> Ctl:
  match c:
    case Ctl{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, _, a12, a13}:
      Ctl{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, v, a12, a13}

def Ctl.set_dbg_cnt(c: Ctl, v: U32) -> Ctl:
  match c:
    case Ctl{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, _, a13}:
      Ctl{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, v, a13}

def Ctl.set_end_cnt(c: Ctl, v: U32) -> Ctl:
  match c:
    case Ctl{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, _}:
      Ctl{a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, v}


# lift_cmd = v when b
def Ctl.set_cmd_if(b: Bool, c: Ctl, +v: U32) -> Ctl:
  match b:
    case True{}:
      Ctl.set_cmd(c, v)
    case False{}:
      c

# the arrays: liftlibio's inputs, outputs, analog inputs, LEDs and delayed
# input words, and liftlibcontrol's level positions
type Io is Type:
  Io{inp: Array<U32>, out: Array<U32>, analog: Array<U32>, led: Array<U32>, dly1: U32, dly2: U32, pos: Array<U32>}

# the whole program state
type S is Type:
  S{c: Ctl, io: Io}

# reads: the record handed back beside the value
def Io.inp.at(out: Array<U32>, analog: Array<U32>, led: Array<U32>, +d1: U32, +d2: U32, pos: Array<U32>, r: Array<U32> & U32) -> Io & U32:
  (inp, x) = r
  (Io{inp, out, analog, led, d1, d2, pos}, x)

def Io.inp(io: Io, +i: U32) -> Io & U32:
  Io{inp, out, analog, led, +d1, +d2, pos} = io
  Io.inp.at(out, analog, led, d1, d2, pos, inp[i])

def Io.out.at(inp: Array<U32>, analog: Array<U32>, led: Array<U32>, +d1: U32, +d2: U32, pos: Array<U32>, r: Array<U32> & U32) -> Io & U32:
  (out, x) = r
  (Io{inp, out, analog, led, d1, d2, pos}, x)

def Io.out(io: Io, +i: U32) -> Io & U32:
  Io{inp, out, analog, led, +d1, +d2, pos} = io
  Io.out.at(inp, analog, led, d1, d2, pos, out[i])

def Io.pos.at(inp: Array<U32>, out: Array<U32>, analog: Array<U32>, led: Array<U32>, +d1: U32, +d2: U32, r: Array<U32> & U32) -> Io & U32:
  (pos, x) = r
  (Io{inp, out, analog, led, d1, d2, pos}, x)

def Io.pos(io: Io, +i: U32) -> Io & U32:
  Io{inp, out, analog, led, +d1, +d2, pos} = io
  Io.pos.at(inp, out, analog, led, d1, d2, pos[i])

def Io.set_out(io: Io, +i: U32, +v: U32) -> Io:
  Io{inp, out, analog, led, +d1, +d2, pos} = io
  Io{inp, out[i] <- v, analog, led, d1, d2, pos}

def Io.set_led(io: Io, +i: U32, +v: U32) -> Io:
  Io{inp, out, analog, led, +d1, +d2, pos} = io
  Io{inp, out, analog, led[i] <- v, d1, d2, pos}

# liftlibio: lift_ctrl_get_vals, lift_ctrl_set_vals
# --------------------------------------------------

# majority voting for input values, delays input value change by one period
def vote(c: Nat, +i: U32, +in0: U32, +in1: U32, +in2: U32, inp: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      inp
    case 1n+p:
      +v = Bool.to_u32(U32.is_gt(((in0 .&. 1) + (in1 .&. 1) + (in2 .&. 1) : U32), 1))
      vote(p, (i + 1 : U32), (in0 >> 1n : U32), (in1 >> 1n : U32), (in2 >> 1n : U32), inp[i] <- v)

# in0 = simio_in, in1 = dly1, in2 = dly2 as unsigned shorts; the analog
# inputs are the simulated ADCs, 0
def get_vals(+sin: U32, io: Io) -> Io:
  Io{inp, out, analog, led, +d1, +d2, pos} = io
  +in0 = (sin .&. 65535 : U32)
  analog[0] <- 0
  analog[1] <- 0
  analog[2] <- 0
  Io{vote(10n, 0, in0, (d1 .&. 65535 : U32), (d2 .&. 65535 : U32), inp), out, analog, led, in0, d1, pos}

# val = val << 1 | (a[i] ? 1 : 0) for i = i .. 0
@unsafe def pack(c: Nat, +i: U32, +val: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, val)
    case 1n+p:
      pack.at(p, i, val, a[i])

@unsafe def pack.at(c: Nat, +i: U32, +val: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  pack(c, (i - 1 : U32), ((val << 1n) .|. Bool.to_u32(U32.is_ne(x, 0)) : U32), a)

# the outputs then the LEDs, as one word (simio_led), which goes to the checksum
@unsafe def set_vals.led(inp: Array<U32>, analog: Array<U32>, led: Array<U32>, +d1: U32, +d2: U32, pos: Array<U32>, r: Array<U32> & U32) -> Io & U32:
  (out, +val) = r
  set_vals.end(inp, out, analog, d1, d2, pos, pack(14n, 13, val, led))

@unsafe def set_vals.end(inp: Array<U32>, out: Array<U32>, analog: Array<U32>, +d1: U32, +d2: U32, pos: Array<U32>, r: Array<U32> & U32) -> Io & U32:
  (led, +val) = r
  (Io{inp, out, analog, led, d1, d2, pos}, val)

@unsafe def set_vals(io: Io) -> Io & U32:
  Io{inp, out, analog, led, +d1, +d2, pos} = io
  set_vals.led(inp, analog, led, d1, d2, pos, pack(4n, 3, 0, out))

# lift_check_cmd: a new command from the buttons
# ----------------------------------------------

# if (!in[SENS_BOTTOM]) cmd = CMD_BOTTOM
def cc.bottom.go(+c: Ctl, r: Io & U32) -> S:
  (io, v) = r
  match v:
    case 0:
      S{Ctl.set_cmd(c, 2), io}
    case _:
      S{c, io}

# else if (in[GO_BOTTOM])
def cc.bottom(+c: Ctl, r: Io & U32) -> S:
  (io, v) = r
  match v:
    case 0:
      S{c, io}
    case _:
      cc.bottom.go(c, Io.inp(io, 2))

# if (!in[SENS_TOP]) cmd = CMD_TOP
def cc.top.go(+c: Ctl, r: Io & U32) -> S:
  (io, v) = r
  match v:
    case 0:
      S{Ctl.set_cmd(c, 1), io}
    case _:
      S{c, io}

# else if (in[GO_TOP])
def cc.top(+c: Ctl, r: Io & U32) -> S:
  (io, v) = r
  match v:
    case 0:
      cc.bottom(c, Io.inp(io, 7))
    case _:
      cc.top.go(c, Io.inp(io, 1))

# cmd = loadLevel != 0 && level < loadLevel ? CMD_TOP : CMD_BOTTOM; loadPending = 1; loadSensor = 0
def cc.load.go(+c: Ctl) -> Ctl:
  +up = U32.is_ne(Ctl.load_level(c), 0) && I32.is_lt(Ctl.level(c), Ctl.load_level(c))
  Ctl.set_load_sensor(Ctl.set_load_pending(Ctl.set_cmd(c, Bool.pick(U32, up, 1, 2)), 1), 0)

# else if (in[GO_LOAD])
def cc.load(+c: Ctl, r: Io & U32) -> S:
  (io, v) = r
  match v:
    case 0:
      cc.top(c, Io.inp(io, 6))
    case _:
      S{cc.load.go(c), io}

# if (!in[SENS_BOTTOM] && level != 1) cmd = CMD_DOWN
def cc.down.go(+c: Ctl, r: Io & U32) -> S:
  (io, v) = r
  match v:
    case 0:
      S{Ctl.set_cmd_if(U32.is_ne(Ctl.level(c), 1), c, 4), io}
    case _:
      S{c, io}

# else if (in[GO_DOWN])
def cc.down(+c: Ctl, r: Io & U32) -> S:
  (io, v) = r
  match v:
    case 0:
      cc.load(c, Io.inp(io, 8))
    case _:
      cc.down.go(c, Io.inp(io, 2))

# if (!in[SENS_TOP] && level != 14) cmd = CMD_UP
def cc.up.go(+c: Ctl, r: Io & U32) -> S:
  (io, v) = r
  match v:
    case 0:
      S{Ctl.set_cmd_if(U32.is_ne(Ctl.level(c), 14), c, 3), io}
    case _:
      S{c, io}

# else if (in[GO_UP])
def cc.up(+c: Ctl, r: Io & U32) -> S:
  (io, v) = r
  match v:
    case 0:
      cc.down(c, Io.inp(io, 5))
    case _:
      cc.up.go(c, Io.inp(io, 1))

# if (in[SENS_BOTTOM]) cmd = CMD_TOP
def cc.pending.go(+c: Ctl, r: Io & U32) -> S:
  (io, v) = r
  match v:
    case 0:
      S{c, io}
    case _:
      S{Ctl.set_cmd(c, 1), io}

# if (loadPending) .. else if (in[GO_UP]) ..
def cc.pending(+lp: U32, +c: Ctl, io: Io) -> S:
  match lp:
    case 0:
      cc.up(c, Io.inp(io, 4))
    case _:
      cc.pending.go(c, Io.inp(io, 2))

# if (cmd != CMD_NONE) timMotor = 50
def cc.end.go(+cmd: U32, +c: Ctl, io: Io) -> S:
  match cmd:
    case 0:
      S{c, io}
    case _:
      S{Ctl.set_tim_motor(c, 50), io}

def cc.end(s: S) -> S:
  S{+c, io} = s
  cc.end.go(Ctl.cmd(c), c, io)

def check_cmd(+c: Ctl, io: Io) -> S:
  cc.end(cc.pending(Ctl.load_pending(c), c, io))

# lift_do_impulse(val, motor, reset): count the motor's impulses
# --------------------------------------------------------------

# if (directionUp) ++cnt; else --cnt;
def imp.count(go: Bool, +c: Ctl) -> Ctl:
  match go:
    case False{}:
      c
    case True{}:
      +cnt = Ctl.cnt(c)
      Ctl.set_cnt(c, Bool.pick(U32, U32.is_ne(Ctl.direction_up(c), 0), (cnt + 1 : U32), (cnt - 1 : U32)))

# if (val && !lastImp) { if (motor || timImp > 0) .. }
def imp.edge(go: Bool, +motor: U32, +c: Ctl) -> Ctl:
  match go:
    case False{}:
      c
    case True{}:
      imp.count(U32.is_ne(motor, 0) || I32.is_gt(Ctl.tim_imp(c), 0), c)

# if (reset) { cnt = 0; cntValid = 1; }
def imp.reset(+reset: U32, +c: Ctl) -> Ctl:
  match reset:
    case 0:
      c
    case _:
      Ctl.set_cnt_valid(Ctl.set_cnt(c, 0), 1)

# --timImp; if (timImp == 0 && cmd != CMD_NONE) cmd = CMD_NONE
def imp.tim.dec(+c: Ctl) -> Ctl:
  Ctl.set_cmd_if(U32.is_eq(Ctl.tim_imp(c), 0) && U32.is_ne(Ctl.cmd(c), 0), c, 0)

# if (timImp > 0) ..
def imp.tim(go: Bool, +c: Ctl) -> Ctl:
  match go:
    case False{}:
      c
    case True{}:
      imp.tim.dec(Ctl.set_tim_imp(c, (Ctl.tim_imp(c) - 1 : U32)))

def imp.last(+val: U32, +c: Ctl) -> Ctl:
  +c = Ctl.set_last_imp(c, val)
  imp.tim(I32.is_gt(Ctl.tim_imp(c), 0), c)

def do_impulse(+val: U32, +motor: U32, +reset: U32, +c: Ctl) -> Ctl:
  imp.last(val, imp.reset(reset, imp.edge(U32.is_ne(val, 0) && U32.is_eq(Ctl.last_imp(c), 0), motor, c)))

# the arguments in[SENS_IMPULS], out[MOTOR_ON], in[SENS_BOTTOM]
def impulse.reset(+val: U32, +motor: U32, +c: Ctl, r: Io & U32) -> S:
  (io, +reset) = r
  S{do_impulse(val, motor, reset, c), io}

def impulse.motor(+val: U32, +c: Ctl, r: Io & U32) -> S:
  (io, +motor) = r
  impulse.reset(val, motor, c, Io.inp(io, 2))

def impulse.val(+c: Ctl, r: Io & U32) -> S:
  (io, +val) = r
  impulse.motor(val, c, Io.out(io, 0))

def impulse(+c: Ctl, io: Io) -> S:
  impulse.val(c, Io.inp(io, 0))

# lift_wait_for_motor_start
# -------------------------

def wait.pos.at(+c: Ctl, r: Io & U32) -> S:
  (io, +p) = r
  S{Ctl.set_end_cnt(c, p), io}

# if (newLevel >= 0 && newLevel < 14) endCnt = levelPos[newLevel]
def wait.pos(go: Bool, +n: U32, +c: Ctl, io: Io) -> S:
  match go:
    case False{}:
      S{c, io}
    case True{}:
      wait.pos.at(c, Io.pos(io, n))

def wait.level(+n: U32, +c: Ctl, io: Io) -> S:
  wait.pos(I32.is_ge(n, 0) && I32.is_lt(n, 14), n, c, io)

# newLevel = -99; if (cmd == CMD_UP) newLevel = level + 1; else if (cmd ==
# CMD_DOWN) newLevel = level - 1; --newLevel (lift_level is one based)
def new_level(+c: Ctl) -> U32:
  +cmd = Ctl.cmd(c)
  +level = Ctl.level(c)
  (Bool.pick(U32, U32.is_eq(cmd, 3), (level + 1 : U32), Bool.pick(U32, U32.is_eq(cmd, 4), (level - 1 : U32), (0 - 99 : U32))) - 1 : U32)

# if (!cntValid) { cnt = 0; endCnt = cmd == CMD_UP ? one_level : -one_level; }
# else { endCnt = cnt; .. }
def wait.valid(+valid: U32, +c: Ctl, io: Io) -> S:
  match valid:
    case 0:
      +one = Ctl.one_level(c)
      S{Ctl.set_end_cnt(Ctl.set_cnt(c, 0), Bool.pick(U32, U32.is_eq(Ctl.cmd(c), 3), one, (0 - one : U32))), io}
    case _:
      wait.level(new_level(c), Ctl.set_end_cnt(c, Ctl.cnt(c)), io)

def wait_for_motor_start(+c: Ctl, io: Io) -> S:
  +cmd = Ctl.cmd(c)
  +up = Bool.to_u32(U32.is_eq(cmd, 3) || U32.is_eq(cmd, 1))
  +c = Ctl.set_direction_up(Ctl.set_tim_motor(c, (Ctl.tim_motor(c) - 1 : U32)), up)
  wait.valid(Ctl.cnt_valid(c), c, Io.set_out(io, 1, up))

# lift_check_run: whether the motor runs on
# -----------------------------------------

# return !in[x]
def cr.not(+c: Ctl, r: Io & U32) -> S & U32:
  (io, v) = r
  match v:
    case 0:
      (S{c, io}, 1)
    case _:
      (S{c, io}, 0)

def cr.cond(go: Bool, +c: Ctl, +x: U32, io: Io) -> S & U32:
  match go:
    case True{}:
      cr.not(c, Io.inp(io, x))
    case False{}:
      (S{c, io}, 0)

# CMD_BOTTOM: if (!in[SENS_BOTTOM]) return 1
def cr.bottom.end(+c: Ctl, io: Io) -> S & U32:
  cr.not(c, Io.inp(io, 2))

# loadSensor = in[SENS_LOAD]
def cr.bottom.sense(+c: Ctl, r: Io & U32) -> S & U32:
  (io, +v) = r
  cr.bottom.end(Ctl.set_load_sensor(c, v), io)

# if (!in[SENS_LOAD]) { loadSensor = 0; loadPending = 0; loadLevel = level; return 0; }
def cr.bottom.load(+c: Ctl, r: Io & U32) -> S & U32:
  (io, v) = r
  match v:
    case 0:
      (S{Ctl.set_load_level(Ctl.set_load_pending(Ctl.set_load_sensor(c, 0), 0), Ctl.level(c)), io}, 0)
    case _:
      cr.bottom.sense(c, Io.inp(io, 3))

# if (loadSensor) ..
def cr.bottom.sensor(+ls: U32, +c: Ctl, io: Io) -> S & U32:
  match ls:
    case 0:
      cr.bottom.sense(c, Io.inp(io, 3))
    case _:
      cr.bottom.load(c, Io.inp(io, 3))

# if (loadPending) ..
def cr.bottom(+lp: U32, +c: Ctl, io: Io) -> S & U32:
  match lp:
    case 0:
      cr.bottom.end(c, io)
    case _:
      cr.bottom.sensor(Ctl.load_sensor(c), c, io)

# CMD_TOP: if (!in[SENS_TOP]) return 1; loadPending = 0 (safe fallback)
def cr.top.end(+c: Ctl, r: Io & U32) -> S & U32:
  (io, v) = r
  match v:
    case 0:
      (S{c, io}, 1)
    case _:
      (S{Ctl.set_load_pending(c, 0), io}, 0)

# if (loadPending && in[SENS_LOAD]) { loadLevel = level; loadPending = 0; return 0; }
def cr.top.load(+c: Ctl, r: Io & U32) -> S & U32:
  (io, v) = r
  match v:
    case 0:
      cr.top.end(c, Io.inp(io, 1))
    case _:
      (S{Ctl.set_load_pending(Ctl.set_load_level(c, Ctl.level(c)), 0), io}, 0)

def cr.top(+lp: U32, +c: Ctl, io: Io) -> S & U32:
  match lp:
    case 0:
      cr.top.end(c, Io.inp(io, 1))
    case _:
      cr.top.load(c, Io.inp(io, 3))

def cr.cmd(+cmd: U32, +c: Ctl, io: Io) -> S & U32:
  match cmd:
    case 3:
      cr.cond(I32.is_lt(Ctl.cnt(c), (Ctl.end_cnt(c) - 1 : U32)), c, 1, io)
    case 4:
      cr.cond(I32.is_gt(Ctl.cnt(c), (Ctl.end_cnt(c) + 1 : U32)), c, 2, io)
    case 1:
      cr.top(Ctl.load_pending(c), c, io)
    case 2:
      cr.bottom(Ctl.load_pending(c), c, io)
    case _:
      (S{c, io}, 0)

def check_run(+c: Ctl, io: Io) -> S & U32:
  cr.cmd(Ctl.cmd(c), c, io)

# lift_do_cmd
# -----------

# if (out[MOTOR_ON] && !run) { cmd = 99; timImp = 50; } out[MOTOR_ON] = run;
def dc.stop(+run: U32, +c: Ctl, io: Io) -> S:
  match run:
    case 0:
      S{Ctl.set_tim_imp(Ctl.set_cmd(c, 99), 50), Io.set_out(io, 0, run)}
    case _:
      S{c, Io.set_out(io, 0, run)}

def dc.motor(+run: U32, +c: Ctl, r: Io & U32) -> S:
  (io, m) = r
  match m:
    case 0:
      S{c, Io.set_out(io, 0, run)}
    case _:
      dc.stop(run, c, io)

def dc.run(r: S & U32) -> S:
  (s, +run) = r
  S{+c, io} = s
  dc.motor(run, c, Io.out(io, 0))

# if (timMotor > 0) wait_for_motor_start(); else { run = check_run(); .. }
def dc(go: Bool, +c: Ctl, io: Io) -> S:
  match go:
    case True{}:
      wait_for_motor_start(c, io)
    case False{}:
      dc.run(check_run(c, io))

def do_cmd(s: S) -> S:
  S{+c, io} = s
  dc(I32.is_gt(Ctl.tim_motor(c), 0), c, io)

# lift_check_level
# ----------------

# the first level from 1 with cnt < levelPos[level] - middle, or 14
@unsafe def cl.scan(n: Nat, +lv: U32, +cnt: U32, +mid: U32, io: Io) -> Io & U32:
  match n:
    case 0n:
      (io, lv)
    case 1n+p:
      cl.scan.at(p, lv, cnt, mid, Io.pos(io, lv))

@unsafe def cl.scan.at(n: Nat, +lv: U32, +cnt: U32, +mid: U32, r: Io & U32) -> Io & U32:
  (io, +x) = r
  cl.scan.go(I32.is_lt(cnt, (x - mid : U32)), n, lv, cnt, mid, io)

@unsafe def cl.scan.go(stop: Bool, n: Nat, +lv: U32, +cnt: U32, +mid: U32, io: Io) -> Io & U32:
  match stop:
    case True{}:
      (io, lv)
    case False{}:
      cl.scan(n, (lv + 1 : U32), cnt, mid, io)

# led[i] = (i == level - 1)
def cl.leds(n: Nat, +i: U32, +l1: U32, io: Io) -> Io:
  match n:
    case 0n:
      io
    case 1n+p:
      cl.leds(p, (i + 1 : U32), l1, Io.set_led(io, i, Bool.to_u32(U32.is_eq(i, l1))))

@unsafe def cl.level(+c: Ctl, r: Io & U32) -> S:
  (io, +level) = r
  S{Ctl.set_level(c, level), cl.leds(14n, 0, (level - 1 : U32), io)}

# middle = one_level >> 2 (one_level > 0)
@unsafe def cl.valid(+valid: U32, +c: Ctl, io: Io) -> S:
  match valid:
    case 0:
      cl.level(c, (io, 0))
    case _:
      cl.level(c, cl.scan(13n, 1, Ctl.cnt(c), (Ctl.one_level(c) >> 2n : U32), io))

@unsafe def check_level(s: S) -> S:
  S{+c, io} = s
  cl.valid(Ctl.cnt_valid(c), c, io)

# lift_ctrl_loop, lift_controller
# -------------------------------

# led[13] = (dbgCnt & 0x80) != 0; ++dbgCnt
def loop.dbg(s: S) -> S:
  S{+c, io} = s
  +d = Ctl.dbg_cnt(c)
  S{Ctl.set_dbg_cnt(c, (d + 1 : U32)), Io.set_led(io, 13, Bool.to_u32(U32.is_ne((d .&. 128 : U32), 0)))}

def loop.cmd(+cmd: U32, +c: Ctl, io: Io) -> S:
  match cmd:
    case 0:
      check_cmd(c, io)
    case _:
      do_cmd(impulse(c, io))

@unsafe def ctrl_loop(s: S) -> S:
  S{+c, io} = s
  loop.dbg(check_level(loop.cmd(Ctl.cmd(c), c, io)))

# lift_controller: get the inputs, a controller step, set the outputs:
# lift_checksum += the output word
@unsafe def controller.end(+sum: U32, c: Ctl, r: Io & U32) -> S & U32:
  (io, +val) = r
  (S{c, io}, (sum + val : U32))

@unsafe def controller.set(+sum: U32, s: S) -> S & U32:
  S{c, io} = s
  controller.end(sum, c, set_vals(io))

@unsafe def controller(+sin: U32, +sum: U32, s: S) -> S & U32:
  S{c, io} = s
  controller.set(sum, ctrl_loop(S{c, get_vals(sin, io)}))

# lift_main: 1001 ticks, tick i of run k on the stimulus stim(k, i)
# -----------------------------------------------------------------

# the sensor word: the impulse sensor (bit 0) is a square wave of period 4;
# every 8 ticks a hash g of (k, i / 8) presses one of the 5 buttons (bits
# 4 .. 8) with probability 1/4 and sets the load, top and bottom sensors
# (bits 3, 1, 2) with probability 1/8, 1/64, 1/32
def stim(+k: U32, +i: U32) -> U32:
  +g0 = ((k * 1000003 + (i >> 3n)) * 2654435761 : U32)
  +g = U32.xor(g0, (g0 >> 15n : U32))
  +b = Bool.pick(U32, U32.is_lt((g .&. 7 : U32), 2), U32.shln(16, U32.to_nat(((g >> 3n) % 5 : U32))), 0)
  +l = Bool.pick(U32, U32.is_eq(((g >> 12n) .&. 7 : U32), 0), 8, 0)
  +t = Bool.pick(U32, U32.is_eq(((g >> 16n) .&. 63 : U32), 0), 2, 0)
  +d = Bool.pick(U32, U32.is_eq(((g >> 22n) .&. 31 : U32), 0), 4, 0)
  (((i >> 1n) .&. 1) .|. b .|. l .|. t .|. d : U32)

@unsafe def ticks(n: Nat, +k: U32, +i: U32, r: S & U32) -> S & U32:
  match n:
    case 0n:
      r
    case 1n+p:
      (s, +sum) = r
      ticks(p, k, (i + 1 : U32), controller(stim(k, i), sum, s))

# Initialisation: every global back to 0, then lift_init
# ------------------------------------------------------

def zero(n: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      zero(p, (i + 1 : U32), a[i] <- 0)

def level_pos(pos: Array<U32>) -> Array<U32>:
  pos[0] <- 0
  pos[1] <- 58
  pos[2] <- 115
  pos[3] <- 173
  pos[4] <- 230
  pos[5] <- 288
  pos[6] <- 346
  pos[7] <- 403
  pos[8] <- 461
  pos[9] <- 518
  pos[10] <- 576
  pos[11] <- 634
  pos[12] <- 691
  pos[13] <- 749
  pos[14] <- 806
  pos[15] <- 864

# lift_ctrl_init: one_level = levelPos[1]; directionUp = 1, the rest 0
def init.one(r: Io & U32) -> S:
  (io, +one) = r
  S{Ctl{one, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0}, io}

def init(io: Io) -> S:
  Io{inp, out, analog, led, _, _, pos} = io
  init.one(Io.pos(Io{zero(10n, 0, inp), zero(4n, 0, out), zero(4n, 0, analog), zero(16n, 0, led), 0, 0, level_pos(zero(16n, 0, pos))}, 1))

# Runs
# ----

@unsafe def runs(n: Nat, +k: U32, +h: U32, io: Io) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, h, ticks(1001n, k, 0, (init(io), 0)))

@unsafe def runs.at(n: Nat, +k: U32, +h: U32, r: S & U32) -> U32:
  (s, +sum) = r
  S{+c, io} = s
  runs(n, (k + 1 : U32), ((h * 31 + sum) * 31 + Ctl.cnt(c) : U32), io)

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, Io{[0 : U32*16n], [0 : U32*4n], [0 : U32*4n], [0 : U32*16n], 0, 0, [0 : U32*16n]}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(40000n, List.length(&1, String, args))))
