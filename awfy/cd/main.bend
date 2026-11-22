# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of smarr/are-we-fast-yet @ f35aed0a61, benchmarks/JavaScript/cd.js
# (Are We Fast Yet, CD: Titzer and Vitek's collision detector, from CD_x by
# way of WebKit's JetStream); deviations in awfy/README.md.
# Licence: BSD-3-Clause (LICENSES/awfy-cd-BSD-3-Clause, for the program it ports).
#
# CD: 250 aircraft fly 200 frames (two per pair, on a sine and a cosine); each
# frame the detector records every aircraft's motion since the last frame in a
# red-black tree keyed by callsign, draws each motion onto a voxel map (a
# red-black tree keyed by the 2-unit voxel, holding the motions that cross it),
# and tests every pair of motions sharing a voxel for a 3-d approach closer than
# 1 unit. cd(250) answers the total number of collisions, which AWFY verifies
# as 10830. All arithmetic is F32 (the reference's is double); the counts are
# the same at every size AWFY verifies (see awfy/README.md). The trees are
# functional red-black trees with Okasaki's insertion; every tree is threaded
# through the computation, the detector's state from frame to frame. The
# harness loop runs cd(250) 15 x length(IO.args) times.

import Base

# Values
# ------

type Color is Data:
  Red{}
  Black{}

type V3 is Data:
  V3{x: F32, y: F32, z: F32}

# a Motion: the aircraft's callsign, its old and new positions
type Motion is Data:
  Motion{cs: U32, p1: V3, p2: V3}

# a som.Vector of motions, in append order
type Motions is Data:
  MNil{}
  MCons{h: Motion, t: Motions}

type Aircraft is Data:
  Aircraft{cs: U32, p: V3}

type Collision is Data:
  Collision{a: U32, b: U32, p: V3}

# a tree key: a CallSign or a voxel (a Vector2D), each with its compareTo
type Key is Data:
  CallSign{v: U32}
  Voxel{x: F32, y: F32}

# a tree value; VNull is the reference's null
type Val is Data:
  VNull{}
  VTrue{}
  VPos{p: V3}
  VMotions{ms: Motions}

type Entry is Data:
  Entry{k: Key, v: Val}

type RB is Data:
  Leaf{}
  Node{c: Color, l: RB, k: Key, v: Val, r: RB}

# Vector3D
# --------

def V3.plus(a: V3, b: V3) -> V3:
  match a b:
    case V3{ax, ay, az} V3{bx, by, bz}:
      V3{F32.add(ax, bx), F32.add(ay, by), F32.add(az, bz)}

def V3.minus(a: V3, b: V3) -> V3:
  match a b:
    case V3{ax, ay, az} V3{bx, by, bz}:
      V3{F32.sub(ax, bx), F32.sub(ay, by), F32.sub(az, bz)}

def V3.dot(a: V3, b: V3) -> F32:
  match a b:
    case V3{ax, ay, az} V3{bx, by, bz}:
      F32.add(F32.add(F32.mul(ax, bx), F32.mul(ay, by)), F32.mul(az, bz))

def V3.squared_magnitude(a: V3) -> F32:
  match a:
    case V3{+x, +y, +z}:
      V3.dot(V3{x, y, z}, V3{x, y, z})

def V3.times(a: V3, +s: F32) -> V3:
  match a:
    case V3{x, y, z}:
      V3{F32.mul(x, s), F32.mul(y, s), F32.mul(z, s)}

# compareNumbers, for numbers that are never NaN here
def cmp_num.go(eq: Bool, lt: Bool) -> Cmp:
  match eq lt:
    case True{} _:
      EQ{}
    case False{} True{}:
      LT{}
    case False{} False{}:
      GT{}

def cmp_num(+a: F32, +b: F32) -> Cmp:
  cmp_num.go(F32.is_eq(a, b), F32.is_lt(a, b))

def cmp_y(o: Cmp, +ay: F32, +by: F32) -> Cmp:
  match o:
    case EQ{}:
      cmp_num(ay, by)
    case o:
      o

# CallSign.compareTo and Vector2D.compareTo
def Key.cmp(a: Key, b: Key) -> Cmp:
  match a b:
    case CallSign{x} CallSign{y}:
      U32.cmp(x, y)
    case Voxel{ax, ay} Voxel{bx, by}:
      cmp_y(cmp_num(ax, bx), ay, by)
    case _ _:
      EQ{}

# RedBlackTree
# ------------
# A functional red-black tree: insertion is Okasaki's, a red node inserted at
# a leaf and the red-red violations it causes rotated away by `balance` at
# each black node on the way back up, then the root painted black. `o` is the
# comparison of the key with the root's key; a call peeks one level down to
# compute it for the child it descends into.

def balance_left(l: RB, k: Key, v: Val, r: RB) -> RB:
  match l:
    case Node{Red{}, Node{Red{}, a, xk, xv, b}, yk, yv, c}:
      Node{Red{}, Node{Black{}, a, xk, xv, b}, yk, yv, Node{Black{}, c, k, v, r}}
    case Node{Red{}, a, xk, xv, Node{Red{}, b, yk, yv, c}}:
      Node{Red{}, Node{Black{}, a, xk, xv, b}, yk, yv, Node{Black{}, c, k, v, r}}
    case l:
      Node{Black{}, l, k, v, r}

def balance_right(l: RB, k: Key, v: Val, r: RB) -> RB:
  match r:
    case Node{Red{}, Node{Red{}, b, yk, yv, c}, zk, zv, d}:
      Node{Red{}, Node{Black{}, l, k, v, b}, yk, yv, Node{Black{}, c, zk, zv, d}}
    case Node{Red{}, b, yk, yv, Node{Red{}, c, zk, zv, d}}:
      Node{Red{}, Node{Black{}, l, k, v, b}, yk, yv, Node{Black{}, c, zk, zv, d}}
    case r:
      Node{Black{}, l, k, v, r}

def bal_l(c: Color, lo: RB & Val, k: Key, v: Val, r: RB) -> RB & Val:
  match c:
    case Red{}:
      (l, old) = lo
      (Node{Red{}, l, k, v, r}, old)
    case Black{}:
      (l, old) = lo
      (balance_left(l, k, v, r), old)

def bal_r(c: Color, l: RB, k: Key, v: Val, ro: RB & Val) -> RB & Val:
  match c:
    case Red{}:
      (r, old) = ro
      (Node{Red{}, l, k, v, r}, old)
    case Black{}:
      (r, old) = ro
      (balance_right(l, k, v, r), old)

# treeInsert and put's fixup: answers the new tree and the old value (VNull
# for a new entry); `f(old, new)` is the value stored under an existing key
def ins(~f: Val -> Val -> Val, t: RB, o: Cmp, +k: Key, v: Val) -> RB & Val:
  match t o:
    case Leaf{} _:
      (Node{Red{}, Leaf{}, k, v, Leaf{}}, VNull{})
    case Node{c, l, kx, +vx, r} EQ{}:
      (Node{c, l, kx, f(vx, v), r}, vx)
    case Node{c, Leaf{}, kx, vx, r} LT{}:
      (Node{c, Node{Red{}, Leaf{}, k, v, Leaf{}}, kx, vx, r}, VNull{})
    case Node{c, Node{lc, ll, +lk, lv, lr}, kx, vx, r} LT{}:
      bal_l(c, ins(~f, Node{lc, ll, lk, lv, lr}, Key.cmp(k, lk), k, v), kx, vx, r)
    case Node{c, l, kx, vx, Leaf{}} GT{}:
      (Node{c, l, kx, vx, Node{Red{}, Leaf{}, k, v, Leaf{}}}, VNull{})
    case Node{c, l, kx, vx, Node{rc, rl, +rk, rv, rr}} GT{}:
      bal_r(c, l, kx, vx, ins(~f, Node{rc, rl, rk, rv, rr}, Key.cmp(k, rk), k, v))

def blacken(r: RB & Val) -> RB & Val:
  match r:
    case (Node{_, l, k, v, rt}, old):
      (Node{Black{}, l, k, v, rt}, old)
    case (Leaf{}, old):
      (Leaf{}, old)

def insert(~f: Val -> Val -> Val, t: RB, +k: Key, v: Val) -> RB & Val:
  match t:
    case Leaf{}:
      (Node{Black{}, Leaf{}, k, v, Leaf{}}, VNull{})
    case Node{c, l, +kx, vx, r}:
      blacken(ins(~f, Node{c, l, kx, vx, r}, Key.cmp(k, kx), k, v))

def replace(old: Val, new: Val) -> Val:
  new

# RedBlackTree.put: answers the tree and the old value, VNull if none
def put(t: RB, +k: Key, v: Val) -> RB & Val:
  insert(~replace, t, k, v)

# RedBlackTree.get, handing the tree back beside the value
def get.l(c: Color, k: Key, v: Val, r: RB, lo: RB & Val) -> RB & Val:
  (l, x) = lo
  (Node{c, l, k, v, r}, x)

def get.r(c: Color, l: RB, k: Key, v: Val, ro: RB & Val) -> RB & Val:
  (r, x) = ro
  (Node{c, l, k, v, r}, x)

def get.go(t: RB, o: Cmp, +k: Key) -> RB & Val:
  match t o:
    case Leaf{} _:
      (Leaf{}, VNull{})
    case Node{c, l, kx, +vx, r} EQ{}:
      (Node{c, l, kx, vx, r}, vx)
    case Node{c, Leaf{}, kx, vx, r} LT{}:
      (Node{c, Leaf{}, kx, vx, r}, VNull{})
    case Node{c, Node{lc, ll, +lk, lv, lr}, kx, vx, r} LT{}:
      get.l(c, kx, vx, r, get.go(Node{lc, ll, lk, lv, lr}, Key.cmp(k, lk), k))
    case Node{c, l, kx, vx, Leaf{}} GT{}:
      (Node{c, l, kx, vx, Leaf{}}, VNull{})
    case Node{c, l, kx, vx, Node{rc, rl, +rk, rv, rr}} GT{}:
      get.r(c, l, kx, vx, get.go(Node{rc, rl, rk, rv, rr}, Key.cmp(k, rk), k))

def get(t: RB, +k: Key) -> RB & Val:
  match t:
    case Leaf{}:
      (Leaf{}, VNull{})
    case Node{c, l, +kx, vx, r}:
      get.go(Node{c, l, kx, vx, r}, Key.cmp(k, kx), k)

# Collision detection
# -------------------

def is_neg(+x: F32) -> Bool:
  F32.is_lt(x, 0.0)

def swap_lo(+lo: F32, +hi: F32, neg: Bool) -> F32:
  Bool.pick(F32, neg, hi, lo)

def swap_hi(+lo: F32, +hi: F32, neg: Bool) -> F32:
  Bool.pick(F32, neg, lo, hi)

def in_range(+lo: F32, +hi: F32) -> Bool:
  (F32.is_le(lo, 1.0) && F32.is_le(1.0, hi)) || (F32.is_le(lo, 0.0) && F32.is_le(0.0, hi)) ||
    (F32.is_le(0.0, lo) && F32.is_le(hi, 1.0))

def is_in_voxel.go(+vx: F32, +vy: F32, +x0: F32, +y0: F32, +xv: F32, +yv: F32) -> Bool:
  +lx = F32.div(F32.sub(F32.sub(vx, 0.5), x0), xv)
  +hx = F32.div(F32.sub(F32.add(F32.add(vx, 2.0), 0.5), x0), xv)
  +low_x = swap_lo(lx, hx, is_neg(xv))
  +high_x = swap_hi(lx, hx, is_neg(xv))
  +ly = F32.div(F32.sub(F32.sub(vy, 0.5), y0), yv)
  +hy = F32.div(F32.sub(F32.add(F32.add(vy, 2.0), 0.5), y0), yv)
  +low_y = swap_lo(ly, hy, is_neg(yv))
  +high_y = swap_hi(ly, hy, is_neg(yv))
  ((F32.is_eq(xv, 0.0) && F32.is_le(vx, F32.add(x0, 0.5)) && F32.is_le(F32.sub(x0, 0.5), F32.add(vx, 2.0)))
    || in_range(low_x, high_x))
  && ((F32.is_eq(yv, 0.0) && F32.is_le(vy, F32.add(y0, 0.5)) && F32.is_le(F32.sub(y0, 0.5), F32.add(vy, 2.0)))
    || in_range(low_y, high_y))
  && (F32.is_eq(xv, 0.0) || F32.is_eq(yv, 0.0)
    || (F32.is_le(low_y, high_x) && F32.is_le(high_x, high_y))
    || (F32.is_le(low_y, low_x) && F32.is_le(low_x, high_y))
    || (F32.is_le(low_x, low_y) && F32.is_le(high_y, high_x)))

def is_in_voxel.at(+vx: F32, +vy: F32, m: Motion, outside: Bool) -> Bool:
  match m outside:
    case _ True{}:
      False{}
    case Motion{_, V3{+x0, +y0, _}, V3{x1, y1, _}} False{}:
      is_in_voxel.go(vx, vy, x0, y0, F32.sub(x1, x0), F32.sub(y1, y0))

# isInVoxel: the voxel is the square of side 2 at (vx, vy)
def is_in_voxel(+vx: F32, +vy: F32, m: Motion) -> Bool:
  is_in_voxel.at(vx, vy, m,
    F32.is_gt(vx, 1000.0) || F32.is_lt(vx, 0.0) || F32.is_gt(vy, 1000.0) || F32.is_lt(vy, 0.0))

def append(ms: Motions, m: Motion) -> Motions:
  match ms:
    case MNil{}:
      MCons{m, MNil{}}
    case MCons{h, t}:
      MCons{h, append(t, m)}

def merge(old: Val, new: Val) -> Val:
  match old new:
    case VMotions{ms} VMotions{MCons{m, _}}:
      VMotions{append(ms, m)}
    case old _:
      old

# putIntoMap: append the motion to the voxel's vector, making one if absent
def put_into_map.fin(r: RB & Val) -> RB:
  (t, old) = r
  t

def put_into_map(vm: RB, +vx: F32, +vy: F32, m: Motion) -> RB:
  put_into_map.fin(insert(~merge, vm, Voxel{vx, vy}, VMotions{MCons{m, MNil{}}}))

# recurse: the reference's recursion over the voxels the motion crosses,
# threading the voxel map and this motion's `seen` tree
@unsafe def recurse(vm: RB, seen: RB, +vx: F32, +vy: F32, +m: Motion) -> RB & RB:
  recurse.in(vm, seen, vx, vy, m, is_in_voxel(vx, vy, m))

@unsafe def recurse.in(vm: RB, seen: RB, +vx: F32, +vy: F32, +m: Motion, inside: Bool) -> RB & RB:
  match inside:
    case False{}:
      (vm, seen)
    case True{}:
      recurse.seen(vm, vx, vy, m, put(seen, Voxel{vx, vy}, VTrue{}))

@unsafe def recurse.seen(vm: RB, +vx: F32, +vy: F32, +m: Motion, r: RB & Val) -> RB & RB:
  match r:
    case (seen, VNull{}):
      recurse.all(put_into_map(vm, vx, vy, m), seen, vx, vy, m)
    case (seen, _):
      (vm, seen)

@unsafe def recurse.p(r: RB & RB, +vx: F32, +vy: F32, +m: Motion) -> RB & RB:
  (vm, seen) = r
  recurse(vm, seen, vx, vy, m)

@unsafe def recurse.all(vm: RB, seen: RB, +vx: F32, +vy: F32, +m: Motion) -> RB & RB:
  +xl = F32.sub(vx, 2.0)
  +xh = F32.add(vx, 2.0)
  +yl = F32.sub(vy, 2.0)
  +yh = F32.add(vy, 2.0)
  recurse.p(recurse.p(recurse.p(recurse.p(recurse.p(recurse.p(recurse.p(recurse(vm, seen, xl, vy, m),
    xh, vy, m), vx, yl, m), vx, yh, m), xl, yl, m), xl, yh, m), xh, yl, m), xh, yh, m)

# voxelHash: the voxel a position lies in
def voxel_hash.c(+x: F32) -> F32:
  +r = F32.mul(2.0, F32.trunc(F32.div(x, 2.0)))
  Bool.pick(F32, F32.is_lt(x, 0.0), F32.sub(r, 2.0), r)

def draw.fin(r: RB & RB) -> RB:
  (vm, seen) = r
  vm

# drawMotionOnVoxelMap
def draw(vm: RB, m: Motion) -> RB:
  match m:
    case Motion{c, V3{+x, +y, z}, p2}:
      draw.fin(recurse(vm, Leaf{}, voxel_hash.c(x), voxel_hash.c(y), Motion{c, V3{x, y, z}, p2}))

def draw_all(ms: Motions, vm: RB) -> RB:
  match ms:
    case MNil{}:
      vm
    case MCons{m, t}:
      draw_all(t, draw(vm, m))

# the voxel map's vectors of more than one motion, in key order
def reduced.keep(ms: Motions, acc: List<Motions>) -> List<Motions>:
  match ms:
    case MCons{a, MCons{b, t}}:
      MCons{a, MCons{b, t}} <> acc
    case ms:
      acc

def reduced(t: RB, acc: List<Motions>) -> List<Motions>:
  match t:
    case Leaf{}:
      acc
    case Node{_, l, _, VMotions{ms}, r}:
      reduced(l, reduced.keep(ms, reduced(r, acc)))
    case Node{_, l, _, _, r}:
      reduced(l, reduced(r, acc))

# reduceCollisionSet
def reduce_collision_set(ms: Motions) -> List<Motions>:
  reduced(draw_all(ms, Leaf{}), [])

def find.ok(r: V3, ok: Bool) -> Maybe<V3>:
  match ok:
    case True{}:
      Some{r}
    case False{}:
      None{}

def find.check(r: V3) -> Maybe<V3>:
  match r:
    case V3{+x, +y, +z}:
      find.ok(V3{x, y, z}, F32.is_ge(x, 0.0) && F32.is_le(x, 1000.0) && F32.is_ge(y, 0.0) &&
        F32.is_le(y, 1000.0) && F32.is_ge(z, 0.0) && F32.is_le(z, 10.0))

# Motion.findIntersection
def find.at(+v: F32, i1: V3, i2: V3, d1: V3, d2: V3) -> Maybe<V3>:
  find.check(V3.times(V3.plus(V3.plus(i1, V3.times(d1, v)), V3.plus(i2, V3.times(d2, v))), 0.5))

def find.roots(+v1: F32, +v2: F32, i1: V3, i2: V3, d1: V3, d2: V3, hit: Bool) -> Maybe<V3>:
  match hit:
    case True{}:
      find.at(Bool.pick(F32, F32.is_le(v1, 0.0), 0.0, v1), i1, i2, d1, d2)
    case False{}:
      None{}

def find.discr(+a: F32, +b: F32, +discr: F32, i1: V3, i2: V3, d1: V3, d2: V3, neg: Bool) -> Maybe<V3>:
  match neg:
    case True{}:
      None{}
    case False{}:
      +v1 = F32.div(F32.sub(F32.neg(b), F32.sqrt(discr)), F32.mul(2.0, a))
      +v2 = F32.div(F32.add(F32.neg(b), F32.sqrt(discr)), F32.mul(2.0, a))
      find.roots(v1, v2, i1, i2, d1, d2, F32.is_le(v1, v2) && in_range(v1, v2))

def find.dist(i1: V3, i2: V3, near: Bool) -> Maybe<V3>:
  match near:
    case True{}:
      Some{V3.times(V3.plus(i1, i2), 0.5)}
    case False{}:
      None{}

def find.go(+a: F32, +i1: V3, +i2: V3, +d1: V3, +d2: V3, moving: Bool) -> Maybe<V3>:
  match moving:
    case True{}:
      +b = F32.mul(2.0, V3.dot(V3.minus(i1, i2), V3.minus(d1, d2)))
      +c = F32.add(F32.neg(1.0), V3.squared_magnitude(V3.minus(i2, i1)))
      +discr = F32.sub(F32.mul(b, b), F32.mul(F32.mul(4.0, a), c))
      find.discr(a, b, discr, i1, i2, d1, d2, F32.is_lt(discr, 0.0))
    case False{}:
      find.dist(i1, i2, F32.is_le(F32.sqrt(V3.squared_magnitude(V3.minus(i2, i1))), 1.0))

def find_intersection(a: Motion, b: Motion) -> Maybe<V3>:
  match a b:
    case Motion{_, +i1, p1} Motion{_, +i2, p2}:
      +d1 = V3.minus(p1, i1)
      +d2 = V3.minus(p2, i2)
      +sq = V3.squared_magnitude(V3.minus(d2, d1))
      find.go(sq, i1, i2, d1, d2, Bool.not(F32.is_eq(sq, 0.0)))

def add_collision(+a: U32, +b: U32, r: Maybe<V3>, acc: List<Collision>) -> List<Collision>:
  match r:
    case Some{p}:
      Collision{a, b, p} <> acc
    case None{}:
      acc

def motion_cs(m: Motion) -> U32:
  match m:
    case Motion{c, _, _}:
      c

# for one motion, every later one in its vector
def pairs.inner(+m1: Motion, ms: Motions, acc: List<Collision>) -> List<Collision>:
  match ms:
    case MNil{}:
      acc
    case MCons{+m2, t}:
      pairs.inner(m1, t, add_collision(motion_cs(m1), motion_cs(m2), find_intersection(m1, m2), acc))

def pairs(ms: Motions, acc: List<Collision>) -> List<Collision>:
  match ms:
    case MNil{}:
      acc
    case MCons{+m1, +t}:
      pairs(t, pairs.inner(m1, t, acc))

def all_pairs(rs: List<Motions>, acc: List<Collision>) -> List<Collision>:
  match rs:
    case []:
      acc
    case ms <> t:
      all_pairs(t, pairs(ms, acc))

# CollisionDetector.handleNewFrame, the frame loop: put each aircraft in the
# state and in `seen`, and make its motion (a new aircraft is stationary)
def old_or(+p: V3, old: Val) -> V3:
  match old:
    case VPos{q}:
      q
    case _:
      p

def frame.seen.t(r: RB & Val) -> RB:
  (t, _) = r
  t

def frame.step(+cs: U32, +p: V3, seen: RB, ms: Motions, r: RB & Val) -> RB & RB & Motions:
  (state, old) = r
  (state, frame.seen.t(put(seen, CallSign{cs}, VTrue{})), MCons{Motion{cs, old_or(p, old), p}, ms})

def frame.go(fr: List<Aircraft>, acc: RB & RB & Motions) -> RB & RB & Motions:
  match fr:
    case []:
      acc
    case Aircraft{+cs, +p} <> t:
      (state, seen, ms) = acc
      frame.go(t, frame.step(cs, p, seen, ms, put(state, CallSign{cs}, VPos{p})))

def rev(ms: Motions, acc: Motions) -> Motions:
  match ms:
    case MNil{}:
      acc
    case MCons{h, t}:
      rev(t, MCons{h, acc})

# the state's keys that are not in `seen`, in key order, from a walk over a
# copy of the state; `seen` is handed back by each get
def to_remove.at(+k: Key, ks: List<Key>, r: RB & Val) -> RB & List<Key>:
  match r:
    case (seen, VNull{}):
      (seen, k <> ks)
    case (seen, _):
      (seen, ks)

def to_remove.mid(+k: Key, r: RB & List<Key>) -> RB & List<Key>:
  (seen, ks) = r
  to_remove.at(k, ks, get(seen, k))

def to_remove(t: RB, r: RB & List<Key>) -> RB & List<Key>:
  match t:
    case Leaf{}:
      r
    case Node{_, l, k, _, rt}:
      to_remove(l, to_remove.mid(k, to_remove(rt, r)))

# RedBlackTree.remove is never reached in this benchmark (every aircraft is in
# every frame); a removal here rebuilds the tree from its other entries
def entries(t: RB, acc: List<Entry>) -> List<Entry>:
  match t:
    case Leaf{}:
      acc
    case Node{_, l, k, v, r}:
      entries(l, Entry{k, v} <> entries(r, acc))

def rebuild.put(r: RB & Val) -> RB:
  (t, _) = r
  t

def rebuild.keep(t: RB, +ek: Key, ev: Val, drop: Bool) -> RB:
  match drop:
    case True{}:
      t
    case False{}:
      rebuild.put(put(t, ek, ev))

def rebuild(es: List<Entry>, +k: Key, t: RB) -> RB:
  match es:
    case []:
      t
    case Entry{+ek, ev} <> rest:
      rebuild(rest, k, rebuild.keep(t, ek, ev, Cmp.is_eq(Key.cmp(ek, k))))

def remove_all(ks: List<Key>, t: RB) -> RB:
  match ks:
    case []:
      t
    case k <> rest:
      remove_all(rest, rebuild(entries(t, []), k, Leaf{}))

def frame.collide(ms: Motions, state: RB, r: RB & List<Key>) -> RB & List<Collision>:
  (seen, ks) = r
  (remove_all(ks, state), all_pairs(reduce_collision_set(ms), []))

def frame.fin(r: RB & RB & Motions) -> RB & List<Collision>:
  (+state, seen, ms) = r
  frame.collide(rev(ms, MNil{}), state, to_remove(state, (seen, [])))

def handle_new_frame(state: RB, fr: List<Aircraft>) -> RB & List<Collision>:
  frame.fin(frame.go(fr, (state, Leaf{}, MNil{})))

# Simulator.simulate: aircraft i and i + 1 on a sine and a cosine, at x = time
def simulate(n: Nat, +i: U32, +time: F32) -> List<Aircraft>:
  match n:
    case 0n:
      []
    case 1n+p:
      +y = F32.mul(U32.to_f32(i), 3.0)
      Aircraft{i, V3{time, F32.add(F32.mul(F32.cos(time), 2.0), y), 10.0}} <>
        Aircraft{U32.inc(i), V3{time, F32.add(F32.mul(F32.sin(time), 2.0), y), 10.0}} <>
        simulate(p, U32.add(i, 2), time)

def cd.count(+acc: U32, r: RB & List<Collision>) -> RB & U32:
  (state, cs) = r
  (state, U32.add(acc, U32.from_nat(List.length(&1, Collision, cs))))

# CD.cd: 200 frames, at times 0, 0.1, .. 19.9; the detector's state rides
# beside the running total of collisions
def cd.go(n: Nat, +pairs: Nat, +i: U32, r: RB & U32) -> U32:
  match n:
    case 0n:
      (_, acc) = r
      acc
    case 1n+p:
      (state, +acc) = r
      cd.go(p, pairs, U32.inc(i), cd.count(acc, handle_new_frame(state, simulate(pairs, 0, F32.div(U32.to_f32(i), 10.0)))))

def cd(+aircraft: Nat) -> U32:
  cd.go(200n, Nat.div(aircraft, 2n), 0, (Leaf{}, 0))

# CD.verifyResult: the collision count for each size it knows, else 0
def expected(+n: Nat) -> U32:
  Bool.pick(U32, Nat.is_eq(n, 1000n), 14484, Bool.pick(U32, Nat.is_eq(n, 500n), 14484,
  Bool.pick(U32, Nat.is_eq(n, 250n), 10830, Bool.pick(U32, Nat.is_eq(n, 200n), 8655,
  Bool.pick(U32, Nat.is_eq(n, 100n), 4305, Bool.pick(U32, Nat.is_eq(n, 10n), 390,
  Bool.pick(U32, Nat.is_eq(n, 2n), 42, 0)))))))

def run(n: Nat, +aircraft: Nat, r: U32 & Bool) -> U32 & Bool:
  match n:
    case 0n:
      r
    case 1n+p:
      (last, ok) = r
      +x = cd(aircraft)
      run(p, aircraft, (x, ok && U32.is_eq(x, expected(aircraft))))

def report(r: U32 & Bool) -> String:
  (+x, ok) = r
  Bool.pick(String, ok, U32.show(x), "incorrect result: " ++ U32.show(x))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(15n, List.length(&1, String, args))
    IO.print(report(run(n, 250n, (0, True{}))))
