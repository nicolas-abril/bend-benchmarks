# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of smarr/are-we-fast-yet @ f35aed0a61, benchmarks/JavaScript/nbody.js
# (Are We Fast Yet, NBody, from the Computer Language Benchmarks Game);
# deviations in awfy/README.md.
# Licence: BSD-3-Clause (LICENSES/awfy-clbg-BSD-3-Clause, for the program it ports).
#
# NBody: the Sun and the four giant planets, integrated with a fixed step of
# 0.01 for 250,000 steps (each step: every pair's velocity change, then every
# position); the benchmark answers the system's energy. The bodies are a list
# of Body records, rebuilt by each step: the pair loop takes body i against
# the bodies after it, handing both back updated, as the reference's nested
# loop updates them in place, in the same order. All arithmetic is F32, where
# the reference's is double, so the energy is -0.16909051, not AWFY's
# -0.1690859889909308 (which F32 cannot represent, let alone reach): it is
# what a Math.fround copy of the reference computes; see awfy/README.md. The
# harness loop runs the benchmark 30 x length(IO.args) times and prints the
# last energy (F32.show: the shortest decimal that reads back as that F32).

import Base

type Body is Data:
  Body{x: F32, y: F32, z: F32, vx: F32, vy: F32, vz: F32, mass: F32}

def PI() -> F32:
  3.141592653589793

def SOLAR_MASS() -> F32:
  F32.mul(F32.mul(4.0, PI()), PI())

def DAYS_PER_YER() -> F32:
  365.24

def body(x: F32, y: F32, z: F32, vx: F32, vy: F32, vz: F32, mass: F32) -> Body:
  Body{x, y, z, F32.mul(vx, DAYS_PER_YER()), F32.mul(vy, DAYS_PER_YER()), F32.mul(vz, DAYS_PER_YER()),
       F32.mul(mass, SOLAR_MASS())}

def jupiter() -> Body:
  body(4.84143144246472090e+00, F32.neg(1.16032004402742839e+00), F32.neg(1.03622044471123109e-01),
       1.66007664274403694e-03, 7.69901118419740425e-03, F32.neg(6.90460016972063023e-05),
       9.54791938424326609e-04)

def saturn() -> Body:
  body(8.34336671824457987e+00, 4.12479856412430479e+00, F32.neg(4.03523417114321381e-01),
       F32.neg(2.76742510726862411e-03), 4.99852801234917238e-03, 2.30417297573763929e-05,
       2.85885980666130812e-04)

def uranus() -> Body:
  body(1.28943695621391310e+01, F32.neg(1.51111514016986312e+01), F32.neg(2.23307578892655734e-01),
       2.96460137564761618e-03, 2.37847173959480950e-03, F32.neg(2.96589568540237556e-05),
       4.36624404335156298e-05)

def neptune() -> Body:
  body(1.53796971148509165e+01, F32.neg(2.59193146099879641e+01), 1.79258772950371181e-01,
       2.68067772490389322e-03, 1.62824170038242295e-03, F32.neg(9.51592254519715870e-05),
       5.15138902046611451e-05)

def sun() -> Body:
  body(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0)

# the total momentum (px, py, pz), summed in list order
def momentum(bs: List<&2, Body>, p: F32 & F32 & F32) -> F32 & F32 & F32:
  match bs:
    case []:
      p
    case Body{x, y, z, +vx, +vy, +vz, +m} <> t:
      (px, py, pz) = p
      momentum(t, (F32.add(px, F32.mul(vx, m)), F32.add(py, F32.mul(vy, m)), F32.add(pz, F32.mul(vz, m))))

# offsetMomentum, on the first body
def offset(bs: List<&2, Body>, p: F32 & F32 & F32) -> List<&2, Body>:
  match bs:
    case []:
      []
    case Body{x, y, z, vx, vy, vz, m} <> t:
      (px, py, pz) = p
      Body{x, y, z, F32.sub(0.0, F32.div(px, SOLAR_MASS())), F32.sub(0.0, F32.div(py, SOLAR_MASS())),
           F32.sub(0.0, F32.div(pz, SOLAR_MASS())), m} <> t

def create_bodies() -> List<&2, Body>:
  +bs = {[sun(), jupiter(), saturn(), uranus(), neptune()] : List<&2, Body>}
  offset(bs, momentum(bs, (0.0, 0.0, 0.0)))

# one pair (i, j) of advance: both velocities change
def pair(+dt: F32, bi: Body, bj: Body) -> Body & Body:
  match bi bj:
    case Body{+xi, +yi, +zi, vxi, vyi, vzi, +mi} Body{+xj, +yj, +zj, vxj, vyj, vzj, +mj}:
      +dx = F32.sub(xi, xj)
      +dy = F32.sub(yi, yj)
      +dz = F32.sub(zi, zj)
      +d2 = F32.add(F32.add(F32.mul(dx, dx), F32.mul(dy, dy)), F32.mul(dz, dz))
      +mag = F32.div(dt, F32.mul(d2, F32.sqrt(d2)))
      (Body{xi, yi, zi,
            F32.sub(vxi, F32.mul(F32.mul(dx, mj), mag)),
            F32.sub(vyi, F32.mul(F32.mul(dy, mj), mag)),
            F32.sub(vzi, F32.mul(F32.mul(dz, mj), mag)), mi},
       Body{xj, yj, zj,
            F32.add(vxj, F32.mul(F32.mul(dx, mi), mag)),
            F32.add(vyj, F32.mul(F32.mul(dy, mi), mag)),
            F32.add(vzj, F32.mul(F32.mul(dz, mi), mag)), mj})

def cons_rest(+pj: Body, r: Body & List<&2, Body>) -> Body & List<&2, Body>:
  (bi, t) = r
  (bi, pj <> t)

# body i against the bodies after it, in order: r holds body i and the
# previous body j, both updated by their pair
def against.go(rest: List<&2, Body>, +dt: F32, r: Body & Body) -> Body & List<&2, Body>:
  match rest:
    case []:
      (bi, pj) = r
      (bi, [pj])
    case bj <> t:
      (bi, pj) = r
      cons_rest(pj, against.go(t, dt, pair(dt, bi, bj)))

def against(rest: List<&2, Body>, +dt: F32, bi: Body) -> Body & List<&2, Body>:
  match rest:
    case []:
      (bi, [])
    case bj <> t:
      against.go(t, dt, pair(dt, bi, bj))

# the pair loop of advance: r holds body i, done against the bodies after
# it, and those bodies; n bounds the bodies left
def pairs(n: Nat, +dt: F32, r: Body & List<&2, Body>) -> List<&2, Body>:
  match n:
    case 0n:
      (b, t) = r
      b <> t
    case 1n+p:
      match r:
        case (b, []):
          [b]
        case (b, bj <> t):
          b <> pairs(p, dt, against(t, dt, bj))

def move(+dt: F32, bs: List<&2, Body>) -> List<&2, Body>:
  match bs:
    case []:
      []
    case Body{x, y, z, +vx, +vy, +vz, m} <> t:
      Body{F32.add(x, F32.mul(dt, vx)), F32.add(y, F32.mul(dt, vy)), F32.add(z, F32.mul(dt, vz)),
           vx, vy, vz, m} <> move(dt, t)

def advance(+dt: F32, bs: List<&2, Body>) -> List<&2, Body>:
  match bs:
    case []:
      []
    case b <> t:
      move(dt, pairs(5n, dt, against(t, dt, b)))

def advance.n(n: Nat, +dt: F32, bs: List<&2, Body>) -> List<&2, Body>:
  match n:
    case 0n:
      bs
    case 1n+p:
      advance.n(p, dt, advance(dt, bs))

# the potential terms of body i against the bodies after it
def potential(+bi: Body, bs: List<&2, Body>, +e: F32) -> F32:
  match bi bs:
    case _ Nil{}:
      e
    case Body{+xi, +yi, +zi, vxi, vyi, vzi, +mi} Body{xj, yj, zj, vxj, vyj, vzj, mj} <> t:
      +dx = F32.sub(xi, xj)
      +dy = F32.sub(yi, yj)
      +dz = F32.sub(zi, zj)
      +d = F32.sqrt(F32.add(F32.add(F32.mul(dx, dx), F32.mul(dy, dy)), F32.mul(dz, dz)))
      potential(Body{xi, yi, zi, vxi, vyi, vzi, mi}, t, F32.sub(e, F32.div(F32.mul(mi, mj), d)))

def kinetic(b: Body, +e: F32) -> F32:
  match b:
    case Body{x, y, z, +vx, +vy, +vz, m}:
      F32.add(e, F32.mul(F32.mul(0.5, m),
        F32.add(F32.add(F32.mul(vx, vx), F32.mul(vy, vy)), F32.mul(vz, vz))))

def energy(bs: List<&2, Body>, +e: F32) -> F32:
  match bs:
    case []:
      e
    case +b <> +t:
      energy(t, potential(b, t, kinetic(b, e)))

# NBody.innerBenchmarkLoop: a new system, n steps of 0.01, its energy
def benchmark(+steps: Nat) -> F32:
  energy(advance.n(steps, 0.01, create_bodies()), 0.0)

def run(n: Nat, +steps: Nat, last: F32) -> F32:
  match n:
    case 0n:
      last
    case 1n+p:
      run(p, steps, benchmark(steps))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(30n, List.length(&1, String, args))
    IO.print(F32.show(run(n, 250000n, 0.0)))
