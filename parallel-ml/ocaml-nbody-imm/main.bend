# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8,
# mpl/bench/ocaml-nbody-imm/main.sml (ocaml-nbody with immutable planet
# records), with mpllib's PureSeq.tabulateG and SeqBasis.reduce; deviations
# in parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# ocaml-nbody-imm: n = 1024 bodies under gravity for s = 500 steps (times the
# number of command-line words) of dt = 0.01. The bodies are an array of
# immutable records. A step tabulates every body's new velocity from all the
# others in parallel (PureSeq.tabulateG 20), then replaces every body by a
# moved record, sequentially. The energy before and after is a parallel
# reduce over the bodies (SeqBasis.reduce 1). Prints the two energies.
#
# The body and velocity arrays are shared between the sides of every fork
# with Base's @unsafe Array.fork and Array.join; each side writes only its
# own velocities and only reads the bodies.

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

# randFloat seed bound (the generator in main.sml's comment)
def rand(+seed: U32, +bound: F32) -> F32:
  (bound * (U32.to_f32((hash(seed) % 1000000000 : U32)) / 1000000000.0 : F32) : F32)

# planet
type P is Data:
  P{x: F32, y: F32, z: F32, vx: F32, vy: F32, vz: F32, m: F32}

type V is Data:
  V{x: F32, y: F32, z: F32}

def join2(~T: Type, ~U: Type, l: Array<T> & Array<U>, r: Array<T> & Array<U>) -> Array<T> & Array<U>:
  (la, lb) = l
  (ra, rb) = r
  (Array.join(T, la, ra), Array.join(U, lb, rb))

# advance
# -------

def vj.d(+dt: F32, +dx: F32, +dy: F32, +dz: F32, +mj: F32, a: V) -> V:
  match a:
    case V{ax, ay, az}:
      +d2 = (((dx * dx : F32) + (dy * dy : F32) : F32) + (dz * dz : F32) : F32)
      +mag = (dt / (d2 * F32.sqrt(d2) : F32) : F32)
      V{(ax - ((dx * mj : F32) * mag : F32) : F32), (ay - ((dy * mj : F32) * mag : F32) : F32), (az - ((dz * mj : F32) * mag : F32) : F32)}

def vj.b(+dt: F32, b: P, b2: P, a: V) -> V:
  match b b2:
    case P{x, y, z, vx, vy, vz, m} P{x2, y2, z2, vx2, vy2, vz2, m2}:
      vj.d(dt, (x - x2 : F32), (y - y2 : F32), (z - z2 : F32), m2, a)

def vj.at(same: Bool, +dt: F32, +b: P, +b2: P, a: V) -> V:
  match same:
    case True{}:
      a
    case False{}:
      vj.b(dt, b, b2, a)

@unsafe
def vj.r(+k: Nat, +j: U32, +i: U32, +dt: F32, +b: P, a: V, r: Array<P> & P) -> Array<P> & V:
  (bs, +b2) = r
  vj(k, (j + 1 : U32), i, dt, b, vj.at(U32.is_eq(i, j), dt, b, b2, a), bs)

# Util.loop (j, n) (vx, vy, vz): body i's velocity
@unsafe
def vj(+k: Nat, +j: U32, +i: U32, +dt: F32, +b: P, a: V, bs: Array<P>) -> Array<P> & V:
  match k:
    case 0n:
      (bs, a)
    case 1n+p:
      vj.r(p, j, i, dt, b, a, Array.get(P, bs, j))

def vel0(b: P) -> V:
  match b:
    case P{x, y, z, vx, vy, vz, m}:
      V{vx, vy, vz}

@unsafe
def velocity.b(+i: U32, +n: U32, +dt: F32, r: Array<P> & P) -> Array<P> & V:
  (bs, +b) = r
  vj(U32.to_nat(n), 0, i, dt, b, vel0(b), bs)

# velocity i
@unsafe
def velocity(+i: U32, +n: U32, +dt: F32, bs: Array<P>) -> Array<P> & V:
  velocity.b(i, n, dt, Array.get(P, bs, i))

@unsafe
def vs.put(+k: Nat, +i: U32, +n: U32, +dt: F32, vs: Array<V>, r: Array<P> & V) -> Array<P> & Array<V>:
  (bs, +v) = r
  vs.leaf(k, (i + 1 : U32), n, dt, bs, Array.set(V, vs, i, v))

@unsafe
def vs.leaf(+k: Nat, +i: U32, +n: U32, +dt: F32, bs: Array<P>, vs: Array<V>) -> Array<P> & Array<V>:
  match k:
    case 0n:
      (bs, vs)
    case 1n+p:
      vs.put(p, i, n, dt, vs, velocity(i, n, dt, bs))

# PureSeq.tabulateG 20 velocity, over (lo, lo + k)
@unsafe
def vss(+lo: U32, +k: U32, +n: U32, +dt: F32, bs: Array<P>, vs: Array<V>) -> Array<P> & Array<V>:
  vss.at(U32.is_le(k, 20), lo, k, n, dt, bs, vs)

@unsafe
def vss.at(small: Bool, +lo: U32, +k: U32, +n: U32, +dt: F32, bs: Array<P>, vs: Array<V>) -> Array<P> & Array<V>:
  match small:
    case True{}:
      vs.leaf(U32.to_nat(k), lo, n, dt, bs, vs)
    case False{}:
      vss.fork(lo, U32.shr(k), k, n, dt, Array.fork(P, bs), Array.fork(V, vs))

@unsafe
def vss.fork(+lo: U32, +hf: U32, +k: U32, +n: U32, +dt: F32, fb: Array<P> & Array<P>, fv: Array<V> & Array<V>) -> Array<P> & Array<V>:
  (b0, b1) = fb
  (v0, v1) = fv
  x y = vss(lo, hf, n, dt, b0, v0) vss((lo + hf : U32), (k - hf : U32), n, dt, b1, v1)
  join2(~P, ~V, x, y)

def mv.new(+dt: F32, b: P, v: V) -> P:
  match b v:
    case P{x, y, z, vx0, vy0, vz0, m} V{+vx, +vy, +vz}:
      P{(x + (dt * vx : F32) : F32), (y + (dt * vy : F32) : F32), (z + (dt * vz : F32) : F32), vx, vy, vz, m}

def mv.v(+i: U32, +dt: F32, +b: P, bs: Array<P>, r: Array<V> & V) -> Array<P> & Array<V>:
  (vs, +v) = r
  (Array.set(P, bs, i, mv.new(dt, b, v)), vs)

def mv.b(+i: U32, +dt: F32, vs: Array<V>, r: Array<P> & P) -> Array<P> & Array<V>:
  (bs, +b) = r
  mv.v(i, dt, b, bs, Array.get(V, vs, i))

@unsafe
def mv.next(+k: Nat, +i: U32, +dt: F32, r: Array<P> & Array<V>) -> Array<P> & Array<V>:
  (bs, vs) = r
  mv(k, (i + 1 : U32), dt, bs, vs)

# Util.for (0, n): body i moved by its new velocity
@unsafe
def mv(+k: Nat, +i: U32, +dt: F32, bs: Array<P>, vs: Array<V>) -> Array<P> & Array<V>:
  match k:
    case 0n:
      (bs, vs)
    case 1n+p:
      mv.next(p, i, dt, mv.b(i, dt, vs, Array.get(P, bs, i)))

@unsafe
def advance(+n: U32, +dt: F32, bs: Array<P>, vs: Array<V>) -> Array<P> & Array<V>:
  advance.v(n, dt, vss(0, n, n, dt, bs, vs))

@unsafe
def advance.v(+n: U32, +dt: F32, r: Array<P> & Array<V>) -> Array<P> & Array<V>:
  (bs, vs) = r
  mv(U32.to_nat(n), 0, dt, bs, vs)

# energy
# ------

def ej.b(+e: F32, b: P, b2: P) -> F32:
  match b b2:
    case P{x, y, z, vx, vy, vz, m} P{x2, y2, z2, vx2, vy2, vz2, m2}:
      +dx = (x - x2 : F32)
      +dy = (y - y2 : F32)
      +dz = (z - z2 : F32)
      (e - ((m * m2 : F32) / F32.sqrt((((dx * dx : F32) + (dy * dy : F32) : F32) + (dz * dz : F32) : F32)) : F32) : F32)

@unsafe
def ej.r(+k: Nat, +j: U32, +b: P, +e: F32, r: Array<P> & P) -> Array<P> & F32:
  (bs, +b2) = r
  ej(k, (j + 1 : U32), b, ej.b(e, b, b2), bs)

# Util.for (j, n): minus the potential to every later body
@unsafe
def ej(+k: Nat, +j: U32, +b: P, +e: F32, bs: Array<P>) -> Array<P> & F32:
  match k:
    case 0n:
      (bs, e)
    case 1n+p:
      ej.r(p, j, b, e, Array.get(P, bs, j))

def kinetic(b: P) -> F32:
  match b:
    case P{x, y, z, +vx, +vy, +vz, m}:
      (0.0 + ((0.5 * m : F32) * (((vx * vx : F32) + (vy * vy : F32) : F32) + (vz * vz : F32) : F32) : F32) : F32)

@unsafe
def ei.b(+i: U32, +n: U32, r: Array<P> & P) -> Array<P> & F32:
  (bs, +b) = r
  ej(U32.to_nat((n - i - 1 : U32)), (i + 1 : U32), b, kinetic(b), bs)

def e.zero(r: Array<P> & F32) -> Array<P> & F32:
  (bs, +e) = r
  (bs, (0.0 + e : F32))

def e.add(a: Array<P> & F32, b: Array<P> & F32) -> Array<P> & F32:
  (b0, +e0) = a
  (b1, +e1) = b
  (Array.join(P, b0, b1), (e0 + e1 : F32))

# SeqBasis.reduce 1 op+ 0.0 (lo, lo + k): blocks of one, combined by halves
@unsafe
def energy(+lo: U32, +k: U32, +n: U32, bs: Array<P>) -> Array<P> & F32:
  energy.at(U32.is_zero(k), U32.is_eq(k, 1), lo, k, n, bs)

@unsafe
def energy.at(zero: Bool, one: Bool, +lo: U32, +k: U32, +n: U32, bs: Array<P>) -> Array<P> & F32:
  match zero one:
    case True{} _:
      (bs, 0.0)
    case False{} True{}:
      e.zero(ei.b(lo, n, Array.get(P, bs, lo)))
    case False{} False{}:
      energy.fork(lo, U32.shr(k), k, n, Array.fork(P, bs))

@unsafe
def energy.fork(+lo: U32, +hf: U32, +k: U32, +n: U32, f: Array<P> & Array<P>) -> Array<P> & F32:
  (b0, b1) = f
  x y = energy(lo, hf, n, b0) energy((lo + hf : U32), (k - hf : U32), n, b1)
  e.add(x, y)

# Setup
# -----

def body(+i: U32) -> P:
  +seed = (7 * i : U32)
  P{rand(seed, 10.0), rand((seed + 1 : U32), 10.0), rand((seed + 2 : U32), 10.0), (rand((seed + 3 : U32), 5.0) * days_per_year() : F32), (rand((seed + 4 : U32), 4.0) * days_per_year() : F32), (rand((seed + 5 : U32), 5.0) * days_per_year() : F32), (rand((seed + 6 : U32), 10.0) * solar_mass() : F32)}

# Array.tabulate (num_bodies, ...)
def init(+k: Nat, +i: U32, bs: Array<P>) -> Array<P>:
  match k:
    case 0n:
      bs
    case 1n+p:
      init(p, (i + 1 : U32), Array.set(P, bs, i, body(i)))

def om.set(+px: F32, +py: F32, +pz: F32, bs: Array<P>, b0: P) -> Array<P>:
  match b0:
    case P{x, y, z, vx, vy, vz, m}:
      Array.set(P, bs, 0, P{x, y, z, (F32.neg(px) / solar_mass() : F32), (F32.neg(py) / solar_mass() : F32), (F32.neg(pz) / solar_mass() : F32), m})

def om.b0(+px: F32, +py: F32, +pz: F32, r: Array<P> & P) -> Array<P>:
  (bs, b0) = r
  om.set(px, py, pz, bs, b0)

def om.add(+px: F32, +py: F32, +pz: F32, b: P) -> V:
  match b:
    case P{x, y, z, +vx, +vy, +vz, +m}:
      V{(px + (vx * m : F32) : F32), (py + (vy * m : F32) : F32), (pz + (vz * m : F32) : F32)}

@unsafe
def om.r(+k: Nat, +i: U32, p: V, r: Array<P> & P) -> Array<P>:
  match p:
    case V{px, py, pz}:
      (bs, +b) = r
      om(k, (i + 1 : U32), om.add(px, py, pz, b), bs)

# offset_momentum
@unsafe
def om(+k: Nat, +i: U32, p: V, bs: Array<P>) -> Array<P>:
  match k:
    case 0n:
      match p:
        case V{px, py, pz}:
          om.b0(px, py, pz, Array.get(P, bs, 0))
    case 1n+p2:
      om.r(p2, i, p, Array.get(P, bs, i))

@unsafe
def steps(+k: Nat, +n: U32, bs: Array<P>, vs: Array<V>) -> Array<P>:
  match k:
    case 0n:
      bs
    case 1n+p:
      steps.next(p, n, advance(n, 0.01, bs, vs))

@unsafe
def steps.next(+k: Nat, +n: U32, r: Array<P> & Array<V>) -> Array<P>:
  (bs, vs) = r
  steps(k, n, bs, vs)

def final(+e0: F32, r: Array<P> & F32) -> String:
  (bs, +e) = r
  "initial energy: " ++ F32.show(e0) ++ "\nfinal energy: " ++ F32.show(e)

@unsafe
def simulate(+st: Nat, +n: U32, r: Array<P> & F32) -> String:
  (bs, +e) = r
  final(e, energy(0, n, n, steps(st, n, bs, Array.new(V, depth(n), V{0.0, 0.0, 0.0}))))

@unsafe
def run(+st: Nat) -> String:
  +n = {1024 : U32}
  simulate(st, n, energy(0, n, n, om(U32.to_nat(n), 0, V{0.0, 0.0, 0.0}, init(U32.to_nat(n), 0, Array.new(P, depth(n), P{0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0})))))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(500n, List.length(&1, String, args))))
