# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8,
# mpl/bench/ocaml-nbody-packed/main.sml (ocaml-nbody with the bodies packed
# into one array of reals), with mpllib's SeqBasis.reduce; deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# ocaml-nbody-packed: n = 1024 bodies under gravity for s = 500 steps (times
# the number of command-line words) of dt = 0.01. The bodies are one array of
# 7n floats (x, y, z, vx, vy, vz and mass of body i at 7i to 7i + 6). A step
# computes every body's new velocity from all the others in parallel
# (ForkJoin.parfor 1), writing it into the array, then moves every body
# sequentially. The energy before and after is a parallel reduce over the
# bodies (SeqBasis.reduce 1). Prints what main.sml prints.
#
# The array is shared between the sides of every fork with Base's @unsafe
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

type R4 is Type:
  R4{s: Array<F32>, a: F32, b: F32, c: F32, d: F32}

def g4.d(+p: F32, +q: F32, +r: F32, g: Array<F32> & F32) -> R4:
  (a, +t) = g
  R4{a, p, q, r, t}

def g4.c(+i3: U32, +p: F32, +q: F32, g: Array<F32> & F32) -> R4:
  (a, +r) = g
  g4.d(p, q, r, Array.get(F32, a, i3))

def g4.b(+i2: U32, +i3: U32, +p: F32, g: Array<F32> & F32) -> R4:
  (a, +q) = g
  g4.c(i3, p, q, Array.get(F32, a, i2))

def g4.a(+i1: U32, +i2: U32, +i3: U32, g: Array<F32> & F32) -> R4:
  (a, +p) = g
  g4.b(i2, i3, p, Array.get(F32, a, i1))

def get4(a: Array<F32>, +i0: U32, +i1: U32, +i2: U32, +i3: U32) -> R4:
  g4.a(i1, i2, i3, Array.get(F32, a, i0))

# get_x, get_y, get_z and get_mass of body i
def pos(a: Array<F32>, +i: U32) -> R4:
  get4(a, (7 * i : U32), (7 * i + 1 : U32), (7 * i + 2 : U32), (7 * i + 6 : U32))

# get_vx, get_vy, get_vz and get_mass of body i
def vel(a: Array<F32>, +i: U32) -> R4:
  get4(a, (7 * i + 3 : U32), (7 * i + 4 : U32), (7 * i + 5 : U32), (7 * i + 6 : U32))

# set_vx, set_vy, set_vz
def set.vel(a: Array<F32>, +i: U32, +x: F32, +y: F32, +z: F32) -> Array<F32>:
  Array.set(F32, Array.set(F32, Array.set(F32, a, (7 * i + 3 : U32), x), (7 * i + 4 : U32), y), (7 * i + 5 : U32), z)

# set_x, set_y, set_z
def set.pos(a: Array<F32>, +i: U32, +x: F32, +y: F32, +z: F32) -> Array<F32>:
  Array.set(F32, Array.set(F32, Array.set(F32, a, (7 * i : U32), x), (7 * i + 1 : U32), y), (7 * i + 2 : U32), z)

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
def vj.at(same: Bool, +k: Nat, +j: U32, +i: U32, +dt: F32, +xi: F32, +yi: F32, +zi: F32, +ax: F32, +ay: F32, +az: F32, s: Array<F32>) -> R4:
  match same:
    case True{}:
      vj(k, (j + 1 : U32), i, dt, xi, yi, zi, ax, ay, az, s)
    case False{}:
      vj.r(k, j, i, dt, xi, yi, zi, ax, ay, az, pos(s, j))

# Util.for (j, n): the velocity of body i, from (ax, ay, az)
@unsafe
def vj(+k: Nat, +j: U32, +i: U32, +dt: F32, +xi: F32, +yi: F32, +zi: F32, +ax: F32, +ay: F32, +az: F32, s: Array<F32>) -> R4:
  match k:
    case 0n:
      R4{s, ax, ay, az, 0.0}
    case 1n+p:
      vj.at(U32.is_eq(i, j), p, j, i, dt, xi, yi, zi, ax, ay, az, s)

def vi.done(+i: U32, r: R4) -> Array<F32>:
  match r:
    case R4{s, +a, +b, +c, d}:
      set.vel(s, i, a, b, c)

@unsafe
def vi.v(+i: U32, +n: U32, +dt: F32, +xi: F32, +yi: F32, +zi: F32, r: R4) -> Array<F32>:
  match r:
    case R4{s, +a, +b, +c, d}:
      vi.done(i, vj(U32.to_nat(n), 0, i, dt, xi, yi, zi, a, b, c, s))

@unsafe
def vi.p(+i: U32, +n: U32, +dt: F32, r: R4) -> Array<F32>:
  match r:
    case R4{s, +xi, +yi, +zi, m}:
      vi.v(i, n, dt, xi, yi, zi, vel(s, i))

@unsafe
def vi.leaf(+k: Nat, +i: U32, +n: U32, +dt: F32, s: Array<F32>) -> Array<F32>:
  match k:
    case 0n:
      s
    case 1n+p:
      vi.leaf(p, (i + 1 : U32), n, dt, vi.p(i, n, dt, pos(s, i)))

# ForkJoin.parfor 1 (lo, lo + k): every body's new velocity
@unsafe
def vis(+lo: U32, +k: U32, +n: U32, +dt: F32, s: Array<F32>) -> Array<F32>:
  vis.at(U32.is_le(k, 1), lo, k, n, dt, s)

@unsafe
def vis.at(small: Bool, +lo: U32, +k: U32, +n: U32, +dt: F32, s: Array<F32>) -> Array<F32>:
  match small:
    case True{}:
      vi.leaf(U32.to_nat(k), lo, n, dt, s)
    case False{}:
      vis.fork(lo, U32.shr(k), k, n, dt, Array.fork(F32, s))

@unsafe
def vis.fork(+lo: U32, +hf: U32, +k: U32, +n: U32, +dt: F32, f: Array<F32> & Array<F32>) -> Array<F32>:
  (s0, s1) = f
  a b = vis(lo, hf, n, dt, s0) vis((lo + hf : U32), (k - hf : U32), n, dt, s1)
  Array.join(F32, a, b)

def mv.v(+i: U32, +dt: F32, +x: F32, +y: F32, +z: F32, r: R4) -> Array<F32>:
  match r:
    case R4{s, +vx, +vy, +vz, m}:
      set.pos(s, i, (x + (dt * vx : F32) : F32), (y + (dt * vy : F32) : F32), (z + (dt * vz : F32) : F32))

def mv.p(+i: U32, +dt: F32, r: R4) -> Array<F32>:
  match r:
    case R4{s, +x, +y, +z, m}:
      mv.v(i, dt, x, y, z, vel(s, i))

def mv(+k: Nat, +i: U32, +dt: F32, s: Array<F32>) -> Array<F32>:
  match k:
    case 0n:
      s
    case 1n+p:
      mv(p, (i + 1 : U32), dt, mv.p(i, dt, pos(s, i)))

@unsafe
def advance(+n: U32, +dt: F32, s: Array<F32>) -> Array<F32>:
  mv(U32.to_nat(n), 0, dt, vis(0, n, n, dt, s))

# energy
# ------

type E is Type:
  E{s: Array<F32>, e: F32}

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
def ej(+k: Nat, +j: U32, +x: F32, +y: F32, +z: F32, +m: F32, +e: F32, s: Array<F32>) -> E:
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
      E{Array.join(F32, s0, s1), (e0 + e1 : F32)}

def e.zero(r: E) -> E:
  match r:
    case E{s, e}:
      E{s, (0.0 + e : F32)}

# SeqBasis.reduce 1 op+ 0.0 (lo, lo + k): blocks of one, combined by halves
@unsafe
def energy(+lo: U32, +k: U32, +n: U32, s: Array<F32>) -> E:
  energy.at(U32.is_zero(k), U32.is_eq(k, 1), lo, k, n, s)

@unsafe
def energy.at(zero: Bool, one: Bool, +lo: U32, +k: U32, +n: U32, s: Array<F32>) -> E:
  match zero one:
    case True{} _:
      E{s, 0.0}
    case False{} True{}:
      e.zero(ei.p(lo, n, pos(s, lo)))
    case False{} False{}:
      energy.fork(lo, U32.shr(k), k, n, Array.fork(F32, s))

@unsafe
def energy.fork(+lo: U32, +hf: U32, +k: U32, +n: U32, f: Array<F32> & Array<F32>) -> E:
  (s0, s1) = f
  a b = energy(lo, hf, n, s0) energy((lo + hf : U32), (k - hf : U32), n, s1)
  e.add(a, b)

# Setup
# -----

# set_mass
def init.m(+i: U32, +v: F32, a: Array<F32>) -> Array<F32>:
  Array.set(F32, a, (7 * i + 6 : U32), v)

# randFloat for every field of every body, in main.sml's order
def init(+k: Nat, +i: U32, s: Array<F32>) -> Array<F32>:
  match k:
    case 0n:
      s
    case 1n+p:
      +seed = (7 * i : U32)
      b = set.vel(set.pos(s, i, rand(seed, 10.0), rand((seed + 1 : U32), 10.0), rand((seed + 2 : U32), 10.0)), i, (rand((seed + 3 : U32), 5.0) * days_per_year() : F32), (rand((seed + 4 : U32), 4.0) * days_per_year() : F32), (rand((seed + 5 : U32), 5.0) * days_per_year() : F32))
      init(p, (i + 1 : U32), init.m(i, (rand((seed + 6 : U32), 10.0) * solar_mass() : F32), b))

def om.done(+px: F32, +py: F32, +pz: F32, s: Array<F32>) -> Array<F32>:
  set.vel(s, 0, (F32.neg(px) / solar_mass() : F32), (F32.neg(py) / solar_mass() : F32), (F32.neg(pz) / solar_mass() : F32))

@unsafe
def om.v(+k: Nat, +i: U32, +px: F32, +py: F32, +pz: F32, r: R4) -> Array<F32>:
  match r:
    case R4{s, +vx, +vy, +vz, +m}:
      om(k, (i + 1 : U32), (px + (vx * m : F32) : F32), (py + (vy * m : F32) : F32), (pz + (vz * m : F32) : F32), s)

# offset_momentum
@unsafe
def om(+k: Nat, +i: U32, +px: F32, +py: F32, +pz: F32, s: Array<F32>) -> Array<F32>:
  match k:
    case 0n:
      om.done(px, py, pz, s)
    case 1n+p:
      om.v(p, i, px, py, pz, vel(s, i))

@unsafe
def steps(+k: Nat, +n: U32, s: Array<F32>) -> Array<F32>:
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
  "hello\ninitializing bodies...\noffset momentum...\ncalculating initial energy...\n" ++ simulate(st, n, energy(0, n, n, om(U32.to_nat(n), 0, 0.0, 0.0, 0.0, init(U32.to_nat(n), 0, Array.new(F32, depth((7 * n : U32)), 0.0)))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(500n, List.length(&1, String, args))))
