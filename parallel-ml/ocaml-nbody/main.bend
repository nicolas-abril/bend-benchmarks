# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8,
# mpl/bench/ocaml-nbody/main.sml (a MaPLe version of an OCaml n-body,
# ocaml-source.ml), with mpllib's SeqBasis.reduce; deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# ocaml-nbody: n = 1024 bodies under gravity for s = 500 steps (times the
# number of command-line words) of dt = 0.01. A step computes every body's new
# velocity from all the others in parallel (ForkJoin.parfor 20), storing it in
# the body, then moves every body sequentially. The energy before and after
# is a parallel reduce over the bodies (SeqBasis.reduce 1) of the kinetic
# energy minus the potential to every later body. Prints the two energies.
#
# The bodies are seven arrays, one per mutable field of main.sml's planet
# record, shared between the sides of every fork with Base's @unsafe
# Array.fork and Array.join; each side writes only its own bodies'
# velocities, and reads positions and masses, which no side writes.

import Base

def depth(+n: U32) -> Nat:
  1n+U32.log2((U32.max(n, 2) - 1 : U32))

# mpllib's Util.hash32 (Util.hash on 32-bit ints).
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

def solar_mass() -> F32:
  ((4.0 * 3.141592653589793 : F32) * 3.141592653589793 : F32)

def days_per_year() -> F32:
  365.24

# randFloat seed bound
def rand(+seed: U32, +bound: F32) -> F32:
  (bound * (U32.to_f32((hash(seed) % 1000000000 : U32)) / 1000000000.0 : F32) : F32)

# The bodies
# ----------

type Bs is Type:
  Bs{x: Array<F32>, y: Array<F32>, z: Array<F32>, vx: Array<F32>, vy: Array<F32>, vz: Array<F32>, m: Array<F32>}

def bs.split(fx: Array<F32> & Array<F32>, fy: Array<F32> & Array<F32>, fz: Array<F32> & Array<F32>, fvx: Array<F32> & Array<F32>, fvy: Array<F32> & Array<F32>, fvz: Array<F32> & Array<F32>, fm: Array<F32> & Array<F32>) -> Bs & Bs:
  (x0, x1) = fx
  (y0, y1) = fy
  (z0, z1) = fz
  (vx0, vx1) = fvx
  (vy0, vy1) = fvy
  (vz0, vz1) = fvz
  (m0, m1) = fm
  (Bs{x0, y0, z0, vx0, vy0, vz0, m0}, Bs{x1, y1, z1, vx1, vy1, vz1, m1})

def bs.fork(s: Bs) -> Bs & Bs:
  match s:
    case Bs{x, y, z, vx, vy, vz, m}:
      bs.split(Array.fork(F32, x), Array.fork(F32, y), Array.fork(F32, z), Array.fork(F32, vx), Array.fork(F32, vy), Array.fork(F32, vz), Array.fork(F32, m))

def bs.join(a: Bs, b: Bs) -> Bs:
  match a b:
    case Bs{x0, y0, z0, vx0, vy0, vz0, m0} Bs{x1, y1, z1, vx1, vy1, vz1, m1}:
      Bs{Array.join(F32, x0, x1), Array.join(F32, y0, y1), Array.join(F32, z0, z1), Array.join(F32, vx0, vx1), Array.join(F32, vy0, vy1), Array.join(F32, vz0, vz1), Array.join(F32, m0, m1)}

# four fields of one body, beside the bodies
type R4 is Type:
  R4{s: Bs, a: F32, b: F32, c: F32, d: F32}

def pos.m(x: Array<F32>, y: Array<F32>, z: Array<F32>, vx: Array<F32>, vy: Array<F32>, vz: Array<F32>, +a: F32, +b: F32, +c: F32, r: Array<F32> & F32) -> R4:
  (m, +d) = r
  R4{Bs{x, y, z, vx, vy, vz, m}, a, b, c, d}

def pos.z(x: Array<F32>, y: Array<F32>, vx: Array<F32>, vy: Array<F32>, vz: Array<F32>, m: Array<F32>, +a: F32, +b: F32, +i: U32, r: Array<F32> & F32) -> R4:
  (z, +c) = r
  pos.m(x, y, z, vx, vy, vz, a, b, c, Array.get(F32, m, i))

def pos.y(x: Array<F32>, z: Array<F32>, vx: Array<F32>, vy: Array<F32>, vz: Array<F32>, m: Array<F32>, +a: F32, +i: U32, r: Array<F32> & F32) -> R4:
  (y, +b) = r
  pos.z(x, y, vx, vy, vz, m, a, b, i, Array.get(F32, z, i))

def pos.x(y: Array<F32>, z: Array<F32>, vx: Array<F32>, vy: Array<F32>, vz: Array<F32>, m: Array<F32>, +i: U32, r: Array<F32> & F32) -> R4:
  (x, +a) = r
  pos.y(x, z, vx, vy, vz, m, a, i, Array.get(F32, y, i))

# x, y, z and mass of body i
def pos(s: Bs, +i: U32) -> R4:
  match s:
    case Bs{x, y, z, vx, vy, vz, m}:
      pos.x(y, z, vx, vy, vz, m, i, Array.get(F32, x, i))

def vel.m(x: Array<F32>, y: Array<F32>, z: Array<F32>, vx: Array<F32>, vy: Array<F32>, vz: Array<F32>, +a: F32, +b: F32, +c: F32, r: Array<F32> & F32) -> R4:
  (m, +d) = r
  R4{Bs{x, y, z, vx, vy, vz, m}, a, b, c, d}

def vel.z(x: Array<F32>, y: Array<F32>, z: Array<F32>, vx: Array<F32>, vy: Array<F32>, m: Array<F32>, +a: F32, +b: F32, +i: U32, r: Array<F32> & F32) -> R4:
  (vz, +c) = r
  vel.m(x, y, z, vx, vy, vz, a, b, c, Array.get(F32, m, i))

def vel.y(x: Array<F32>, y: Array<F32>, z: Array<F32>, vx: Array<F32>, vz: Array<F32>, m: Array<F32>, +a: F32, +i: U32, r: Array<F32> & F32) -> R4:
  (vy, +b) = r
  vel.z(x, y, z, vx, vy, m, a, b, i, Array.get(F32, vz, i))

def vel.x(x: Array<F32>, y: Array<F32>, z: Array<F32>, vy: Array<F32>, vz: Array<F32>, m: Array<F32>, +i: U32, r: Array<F32> & F32) -> R4:
  (vx, +a) = r
  vel.y(x, y, z, vx, vz, m, a, i, Array.get(F32, vy, i))

# vx, vy, vz and mass of body i
def vel(s: Bs, +i: U32) -> R4:
  match s:
    case Bs{x, y, z, vx, vy, vz, m}:
      vel.x(x, y, z, vy, vz, m, i, Array.get(F32, vx, i))

def set.vel(s: Bs, +i: U32, +a: F32, +b: F32, +c: F32) -> Bs:
  match s:
    case Bs{x, y, z, vx, vy, vz, m}:
      Bs{x, y, z, Array.set(F32, vx, i, a), Array.set(F32, vy, i, b), Array.set(F32, vz, i, c), m}

def set.pos(s: Bs, +i: U32, +a: F32, +b: F32, +c: F32) -> Bs:
  match s:
    case Bs{x, y, z, vx, vy, vz, m}:
      Bs{Array.set(F32, x, i, a), Array.set(F32, y, i, b), Array.set(F32, z, i, c), vx, vy, vz, m}

# advance
# -------

@unsafe
def vj.r(+k: Nat, +j: U32, +i: U32, +dt: F32, +xi: F32, +yi: F32, +zi: F32, +ax: F32, +ay: F32, +az: F32, r: R4) -> R4:
  match r:
    case R4{s, +xj, +yj, +zj, +mj}:
      +dx = (xi - xj : F32)
      +dy = (yi - yj : F32)
      +dz = (zi - zj : F32)
      +d2 = (((dx * dx : F32) + (dy * dy : F32) : F32) + (dz * dz : F32) : F32)
      +mag = (dt / (d2 * F32.sqrt(d2) : F32) : F32)
      vj(k, (j + 1 : U32), i, dt, xi, yi, zi, (ax - ((dx * mj : F32) * mag : F32) : F32), (ay - ((dy * mj : F32) * mag : F32) : F32), (az - ((dz * mj : F32) * mag : F32) : F32), s)

@unsafe
def vj.at(same: Bool, +k: Nat, +j: U32, +i: U32, +dt: F32, +xi: F32, +yi: F32, +zi: F32, +ax: F32, +ay: F32, +az: F32, s: Bs) -> R4:
  match same:
    case True{}:
      vj(k, (j + 1 : U32), i, dt, xi, yi, zi, ax, ay, az, s)
    case False{}:
      vj.r(k, j, i, dt, xi, yi, zi, ax, ay, az, pos(s, j))

# Util.for (j, n): the velocity of body i, from (ax, ay, az)
@unsafe
def vj(+k: Nat, +j: U32, +i: U32, +dt: F32, +xi: F32, +yi: F32, +zi: F32, +ax: F32, +ay: F32, +az: F32, s: Bs) -> R4:
  match k:
    case 0n:
      R4{s, ax, ay, az, 0.0}
    case 1n+p:
      vj.at(U32.is_eq(i, j), p, j, i, dt, xi, yi, zi, ax, ay, az, s)

def vi.done(+i: U32, r: R4) -> Bs:
  match r:
    case R4{s, +a, +b, +c, d}:
      set.vel(s, i, a, b, c)

@unsafe
def vi.v(+i: U32, +n: U32, +dt: F32, +xi: F32, +yi: F32, +zi: F32, r: R4) -> Bs:
  match r:
    case R4{s, +a, +b, +c, d}:
      vi.done(i, vj(U32.to_nat(n), 0, i, dt, xi, yi, zi, a, b, c, s))

@unsafe
def vi.p(+i: U32, +n: U32, +dt: F32, r: R4) -> Bs:
  match r:
    case R4{s, +xi, +yi, +zi, m}:
      vi.v(i, n, dt, xi, yi, zi, vel(s, i))

@unsafe
def vi.leaf(+k: Nat, +i: U32, +n: U32, +dt: F32, s: Bs) -> Bs:
  match k:
    case 0n:
      s
    case 1n+p:
      vi.leaf(p, (i + 1 : U32), n, dt, vi.p(i, n, dt, pos(s, i)))

# ForkJoin.parfor 20 (lo, lo + k): every body's new velocity
@unsafe
def vis(+lo: U32, +k: U32, +n: U32, +dt: F32, s: Bs) -> Bs:
  vis.at(U32.is_le(k, 20), lo, k, n, dt, s)

@unsafe
def vis.at(small: Bool, +lo: U32, +k: U32, +n: U32, +dt: F32, s: Bs) -> Bs:
  match small:
    case True{}:
      vi.leaf(U32.to_nat(k), lo, n, dt, s)
    case False{}:
      vis.fork(lo, U32.shr(k), k, n, dt, bs.fork(s))

@unsafe
def vis.fork(+lo: U32, +hf: U32, +k: U32, +n: U32, +dt: F32, f: Bs & Bs) -> Bs:
  (s0, s1) = f
  a b = vis(lo, hf, n, dt, s0) vis((lo + hf : U32), (k - hf : U32), n, dt, s1)
  bs.join(a, b)

def mv.v(+i: U32, +dt: F32, +x: F32, +y: F32, +z: F32, r: R4) -> Bs:
  match r:
    case R4{s, +vx, +vy, +vz, m}:
      set.pos(s, i, (x + (dt * vx : F32) : F32), (y + (dt * vy : F32) : F32), (z + (dt * vz : F32) : F32))

def mv.p(+i: U32, +dt: F32, r: R4) -> Bs:
  match r:
    case R4{s, +x, +y, +z, m}:
      mv.v(i, dt, x, y, z, vel(s, i))

def mv(+k: Nat, +i: U32, +dt: F32, s: Bs) -> Bs:
  match k:
    case 0n:
      s
    case 1n+p:
      mv(p, (i + 1 : U32), dt, mv.p(i, dt, pos(s, i)))

@unsafe
def advance(+n: U32, +dt: F32, s: Bs) -> Bs:
  mv(U32.to_nat(n), 0, dt, vis(0, n, n, dt, s))

# energy
# ------

type E is Type:
  E{s: Bs, e: F32}

@unsafe
def ej.r(+k: Nat, +j: U32, +x: F32, +y: F32, +z: F32, +m: F32, +e: F32, r: R4) -> E:
  match r:
    case R4{s, +xj, +yj, +zj, +mj}:
      +dx = (x - xj : F32)
      +dy = (y - yj : F32)
      +dz = (z - zj : F32)
      +d = F32.sqrt((((dx * dx : F32) + (dy * dy : F32) : F32) + (dz * dz : F32) : F32))
      ej(k, (j + 1 : U32), x, y, z, m, (e - ((m * mj : F32) / d : F32) : F32), s)

# Util.for (j, n): minus the potential to every later body
@unsafe
def ej(+k: Nat, +j: U32, +x: F32, +y: F32, +z: F32, +m: F32, +e: F32, s: Bs) -> E:
  match k:
    case 0n:
      E{s, e}
    case 1n+p:
      ej.r(p, j, x, y, z, m, e, pos(s, j))

@unsafe
def ei.v(+i: U32, +n: U32, +x: F32, +y: F32, +z: F32, r: R4) -> E:
  match r:
    case R4{s, +vx, +vy, +vz, +m}:
      +e = (0.0 + ((0.5 * m : F32) * (((vx * vx : F32) + (vy * vy : F32) : F32) + (vz * vz : F32) : F32) : F32) : F32)
      ej(U32.to_nat((n - i - 1 : U32)), (i + 1 : U32), x, y, z, m, e, s)

@unsafe
def ei.p(+i: U32, +n: U32, r: R4) -> E:
  match r:
    case R4{s, +x, +y, +z, m}:
      ei.v(i, n, x, y, z, vel(s, i))

def e.add(a: E, b: E) -> E:
  match a b:
    case E{s0, e0} E{s1, e1}:
      E{bs.join(s0, s1), (e0 + e1 : F32)}

def e.zero(r: E) -> E:
  match r:
    case E{s, e}:
      E{s, (0.0 + e : F32)}

# SeqBasis.reduce 1 op+ 0.0 (lo, lo + k): blocks of one, combined by halves
@unsafe
def energy(+lo: U32, +k: U32, +n: U32, s: Bs) -> E:
  energy.at(U32.is_zero(k), U32.is_eq(k, 1), lo, k, n, s)

@unsafe
def energy.at(zero: Bool, one: Bool, +lo: U32, +k: U32, +n: U32, s: Bs) -> E:
  match zero one:
    case True{} _:
      E{s, 0.0}
    case False{} True{}:
      e.zero(ei.p(lo, n, pos(s, lo)))
    case False{} False{}:
      energy.fork(lo, U32.shr(k), k, n, bs.fork(s))

@unsafe
def energy.fork(+lo: U32, +hf: U32, +k: U32, +n: U32, f: Bs & Bs) -> E:
  (s0, s1) = f
  a b = energy(lo, hf, n, s0) energy((lo + hf : U32), (k - hf : U32), n, s1)
  e.add(a, b)

# Setup
# -----

def init.m(+i: U32, +v: F32, s: Bs) -> Bs:
  match s:
    case Bs{x, y, z, vx, vy, vz, m}:
      Bs{x, y, z, vx, vy, vz, Array.set(F32, m, i, v)}

def init(+k: Nat, +i: U32, s: Bs) -> Bs:
  match k:
    case 0n:
      s
    case 1n+p:
      +seed = (7 * i : U32)
      b = set.vel(set.pos(s, i, rand(seed, 10.0), rand((seed + 1 : U32), 10.0), rand((seed + 2 : U32), 10.0)), i, (rand((seed + 3 : U32), 5.0) * days_per_year() : F32), (rand((seed + 4 : U32), 4.0) * days_per_year() : F32), (rand((seed + 5 : U32), 5.0) * days_per_year() : F32))
      init(p, (i + 1 : U32), init.m(i, (rand((seed + 6 : U32), 10.0) * solar_mass() : F32), b))

def om.done(+px: F32, +py: F32, +pz: F32, s: Bs) -> Bs:
  set.vel(s, 0, (F32.neg(px) / solar_mass() : F32), (F32.neg(py) / solar_mass() : F32), (F32.neg(pz) / solar_mass() : F32))

@unsafe
def om.v(+k: Nat, +i: U32, +px: F32, +py: F32, +pz: F32, r: R4) -> Bs:
  match r:
    case R4{s, +vx, +vy, +vz, +m}:
      om(k, (i + 1 : U32), (px + (vx * m : F32) : F32), (py + (vy * m : F32) : F32), (pz + (vz * m : F32) : F32), s)

# offset_momentum
@unsafe
def om(+k: Nat, +i: U32, +px: F32, +py: F32, +pz: F32, s: Bs) -> Bs:
  match k:
    case 0n:
      om.done(px, py, pz, s)
    case 1n+p:
      om.v(p, i, px, py, pz, vel(s, i))

@unsafe
def steps(+k: Nat, +n: U32, s: Bs) -> Bs:
  match k:
    case 0n:
      s
    case 1n+p:
      steps(p, n, advance(n, 0.01, s))

def final(+e0: F32, r: E) -> String:
  match r:
    case E{s, e}:
      "initial energy: " ++ F32.show(e0) ++ "\nfinal energy: " ++ F32.show(e)

@unsafe
def simulate(+st: Nat, +n: U32, r: E) -> String:
  match r:
    case E{s, e}:
      final(e, energy(0, n, n, steps(st, n, s)))

@unsafe
def run(+st: Nat) -> String:
  +n = {1024 : U32}
  +d = depth(n)
  simulate(st, n, energy(0, n, n, om(U32.to_nat(n), 0, 0.0, 0.0, 0.0, init(U32.to_nat(n), 0, Bs{Array.new(F32, d, 0.0), Array.new(F32, d, 0.0), Array.new(F32, d, 0.0), Array.new(F32, d, 0.0), Array.new(F32, d, 0.0), Array.new(F32, d, 0.0), Array.new(F32, d, 0.0)}))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(500n, List.length(&1, String, args))))
