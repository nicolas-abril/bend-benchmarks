# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of benchmarksgame-team/benchmarksgame @ 40296663ed,
# public/download/benchmarksgame-sourcecode.zip, nbody/nbody.gcc (Christoph
# Bauer's C program); deviations in clbg/README.md.
# Licence: BSD-3-Clause (LICENSES/benchmarksgame-BSD-3-Clause, for the program it ports).
#
# n-body: the Jovian planets and the sun under gravity, advanced N steps of
# 0.01 years by symplectic Euler over every pair; prints the total energy
# before and after, in F32, with four decimals. N = 5,000,000 times the
# length of IO.args (the Benchmarks Game runs 50,000,000).

import Base

type Body is Data:
  Body{x: F32, y: F32, z: F32, vx: F32, vy: F32, vz: F32, m: F32}

type Bodies is Data:
  BNil{}
  BCon{b: Body, t: Bodies}

# the reference's initial state, each value computed in double and rounded
# to F32 once
def SOLAR() -> F32:
  39.4784164

def init() -> Bodies:
  BCon{Body{0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 39.4784164},
  BCon{Body{4.84143162, F32.neg(1.16032004), F32.neg(0.103622042), 0.606326401, 2.81198692,
    F32.neg(0.025218362), 0.0376936756},
  BCon{Body{8.34336662, 4.12479877, F32.neg(0.403523415), F32.neg(1.01077437), 1.82566237,
    0.0084157614, 0.0112863258},
  BCon{Body{12.8943691, F32.neg(15.1111517), F32.neg(0.22330758), 1.08279097, 0.868713021,
    F32.neg(0.0108326375), 0.00172372407},
  BCon{Body{15.3796968, F32.neg(25.9193153), 0.179258779, 0.97909075, 0.594699025,
    F32.neg(0.0347559564), 0.00203368696}, BNil{}}}}}}

# one pair (b, b2): both velocities change
type Two is Data:
  Two{b: Body, b2: Body}

def pair(b: Body, c: Body) -> Two:
  Body{+x, +y, +z, vx, vy, vz, +m} = b
  Body{+x2, +y2, +z2, vx2, vy2, vz2, +m2} = c
  +dx = F32.sub(x, x2)
  +dy = F32.sub(y, y2)
  +dz = F32.sub(z, z2)
  +d = F32.sqrt(F32.add(F32.add(F32.mul(dx, dx), F32.mul(dy, dy)), F32.mul(dz, dz)))
  +mag = F32.div(0.01, F32.mul(F32.mul(d, d), d))
  Two{Body{x, y, z,
      F32.sub(vx, F32.mul(F32.mul(dx, m2), mag)),
      F32.sub(vy, F32.mul(F32.mul(dy, m2), mag)),
      F32.sub(vz, F32.mul(F32.mul(dz, m2), mag)), m},
    Body{x2, y2, z2,
      F32.add(vx2, F32.mul(F32.mul(dx, m), mag)),
      F32.add(vy2, F32.mul(F32.mul(dy, m), mag)),
      F32.add(vz2, F32.mul(F32.mul(dz, m), mag)), m2}}

# a body and the bodies after it
type St is Data:
  St{b: Body, rest: Bodies}

def rev(bs: Bodies, acc: Bodies) -> Bodies:
  match bs:
    case BNil{}:
      acc
    case BCon{b, t}:
      rev(t, BCon{b, acc})

def step.fin(acc: Bodies, p: Two) -> St:
  Two{b, b2} = p
  St{b, BCon{b2, acc}}

def step(b2: Body, st: St) -> St:
  St{b, acc} = st
  step.fin(acc, pair(b, b2))

# body i against every j > i, in order; the updated j's are collected
# last first
def inter(rest: Bodies, st: St) -> St:
  match rest:
    case BNil{}:
      st
    case BCon{b2, t}:
      inter(t, step(b2, st))

def inter.order(st: St) -> St:
  St{b, acc} = st
  St{b, rev(acc, BNil{})}

# body b against the bodies t after it: b final for this step, t updated
def inter.all(b: Body, t: Bodies) -> St:
  inter.order(inter(t, St{b, BNil{}}))

# the pair loop of advance, i outer and j inner: st is body i, done with,
# and the bodies after it; done holds the bodies before it, last first;
# the fuel (5) is the number of bodies
def adv(fuel: Nat, st: St, done: Bodies) -> Bodies:
  match fuel st:
    case _ St{b, BNil{}}:
      rev(BCon{b, done}, BNil{})
    case 0n St{b, rest}:
      rev(BCon{b, done}, rest)
    case 1n+p St{b, BCon{b2, t}}:
      adv(p, inter.all(b2, t), BCon{b, done})

def adv.start(bs: Bodies) -> Bodies:
  match bs:
    case BNil{}:
      BNil{}
    case BCon{b, t}:
      adv(5n, inter.all(b, t), BNil{})

def move(bs: Bodies) -> Bodies:
  match bs:
    case BNil{}:
      BNil{}
    case BCon{Body{x, y, z, +vx, +vy, +vz, m}, t}:
      BCon{Body{F32.add(x, F32.mul(0.01, vx)), F32.add(y, F32.mul(0.01, vy)),
        F32.add(z, F32.mul(0.01, vz)), vx, vy, vz, m}, move(t)}

def advance(n: Nat, bs: Bodies) -> Bodies:
  match n:
    case 0n:
      bs
    case 1n+p:
      advance(p, move(adv.start(bs)))

# energy: e -= m m2 / distance for every j > i
def potential(rest: Bodies, b: Body, +e: F32) -> F32:
  match rest:
    case BNil{}:
      e
    case BCon{Body{+x2, +y2, +z2, vx2, vy2, vz2, +m2}, t}:
      Body{+x, +y, +z, vx, vy, vz, +m} = b
      +dx = F32.sub(x, x2)
      +dy = F32.sub(y, y2)
      +dz = F32.sub(z, z2)
      +d = F32.sqrt(F32.add(F32.add(F32.mul(dx, dx), F32.mul(dy, dy)), F32.mul(dz, dz)))
      potential(t, Body{x, y, z, vx, vy, vz, m}, F32.sub(e, F32.div(F32.mul(m, m2), d)))

def energy(bs: Bodies, +e: F32) -> F32:
  match bs:
    case BNil{}:
      e
    case BCon{Body{x, y, z, +vx, +vy, +vz, +m}, +t}:
      +k = F32.mul(F32.mul(0.5, m), F32.add(F32.add(F32.mul(vx, vx), F32.mul(vy, vy)),
        F32.mul(vz, vz)))
      energy(t, potential(t, Body{x, y, z, vx, vy, vz, m}, F32.add(e, k)))

# offset_momentum: p = sum of v m; the sun's velocity is -p / solar mass
type P is Data:
  P{px: F32, py: F32, pz: F32}

def momentum(bs: Bodies, p: P) -> P:
  match bs:
    case BNil{}:
      p
    case BCon{Body{x, y, z, +vx, +vy, +vz, +m}, t}:
      P{+px, +py, +pz} = p
      momentum(t, P{F32.add(px, F32.mul(vx, m)), F32.add(py, F32.mul(vy, m)),
        F32.add(pz, F32.mul(vz, m))})

def offset.at(bs: Bodies, p: P) -> Bodies:
  match bs:
    case BNil{}:
      BNil{}
    case BCon{Body{x, y, z, vx, vy, vz, m}, t}:
      P{px, py, pz} = p
      BCon{Body{x, y, z, F32.div(F32.neg(px), SOLAR()), F32.div(F32.neg(py), SOLAR()),
        F32.div(F32.neg(pz), SOLAR()), m}, t}

def offset(+bs: Bodies) -> Bodies:
  offset.at(bs, momentum(bs, P{0.0, 0.0, 0.0}))

def digits(n: Nat, +x: U32, acc: String) -> String:
  match n:
    case 0n:
      acc
    case 1n+p:
      digits(p, U32.div(x, 10), SCon{Chr{U32.add(48, U32.mod(x, 10))}, acc})

# |x| with four decimals, rounded half up from its F32 value
def show.abs(+x: F32) -> String:
  +t = F32.to_u32(F32.floor(F32.add(F32.mul(x, 10000.0), 0.5)))
  U32.show(U32.div(t, 10000)) ++ "." ++ digits(4n, U32.mod(t, 10000), "")

def show.at(+x: F32, neg: Bool) -> String:
  match neg:
    case True{}:
      "-" ++ show.abs(F32.neg(x))
    case False{}:
      show.abs(x)

def show(+x: F32) -> String:
  show.at(x, F32.is_lt(x, 0.0))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(5000000n, List.length(&1, String, args))
    +bs : Bodies = offset(init())
    IO.print(show(energy(bs, 0.0)))
    IO.print(show(energy(advance(n, bs), 0.0)))
