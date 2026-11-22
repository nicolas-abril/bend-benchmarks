# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/raytracer/
# main.sml (Troels Henriksen's ray tracer, the rgbbox scene); deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# raytracer: renders the rgbbox scene (400 coloured, reflective spheres in
# four walls) at w x h pixels, w = h = 1000 times the number of command-line
# words (the harness's -n 1000 -m 1000), one ray per pixel, up to 50
# reflections. The bounding volume hierarchy is mk_bvh's: at depth d the
# spheres are merge-sorted (a list merge sort) by axis d mod 3 of their box's
# "centre" and split in halves, built in parallel when there are at least 100;
# it is a Bend datatype shared by every lane of the render. The render is a
# parallel loop over the pixels (grain 256). Prints the scene line main.sml
# prints, then the size and a hash of the bytes main.sml writes with -f and
# -ppm6 (a P6 image), since it writes the image only to a file.
#
# The pixel array is shared between the sides of every fork with Base's
# @unsafe Array.fork and Array.join; each side writes only its own pixels.

import Base

def depth(+n: U32) -> Nat:
  1n+U32.log2((U32.max(n, 2) - 1 : U32))

# Vectors
# -------

type V3 is Data:
  V3{x: F32, y: F32, z: F32}

def v.add(a: V3, b: V3) -> V3:
  match a b:
    case V3{x1, y1, z1} V3{x2, y2, z2}:
      V3{(x1 + x2 : F32), (y1 + y2 : F32), (z1 + z2 : F32)}

def v.sub(a: V3, b: V3) -> V3:
  match a b:
    case V3{x1, y1, z1} V3{x2, y2, z2}:
      V3{(x1 - x2 : F32), (y1 - y2 : F32), (z1 - z2 : F32)}

def v.mul(a: V3, b: V3) -> V3:
  match a b:
    case V3{x1, y1, z1} V3{x2, y2, z2}:
      V3{(x1 * x2 : F32), (y1 * y2 : F32), (z1 * z2 : F32)}

def v.min(a: V3, b: V3) -> V3:
  match a b:
    case V3{x1, y1, z1} V3{x2, y2, z2}:
      V3{F32.min(x1, x2), F32.min(y1, y2), F32.min(z1, z2)}

def v.max(a: V3, b: V3) -> V3:
  match a b:
    case V3{x1, y1, z1} V3{x2, y2, z2}:
      V3{F32.max(x1, x2), F32.max(y1, y2), F32.max(z1, z2)}

def scale(+s: F32, v: V3) -> V3:
  match v:
    case V3{x, y, z}:
      V3{(s * x : F32), (s * y : F32), (s * z : F32)}

def v.sum(v: V3) -> F32:
  match v:
    case V3{x, y, z}:
      ((x + y : F32) + z : F32)

# dot v1 v2: the components of vec_mul v1 v2, summed
def dot(a: V3, b: V3) -> F32:
  v.sum(v.mul(a, b))

def norm(+v: V3) -> F32:
  F32.sqrt(dot(v, v))

def normalise(+v: V3) -> V3:
  scale((1.0 / norm(v) : F32), v)

def cross(a: V3, b: V3) -> V3:
  match a b:
    case V3{+x1, +y1, +z1} V3{+x2, +y2, +z2}:
      V3{((y1 * z2 : F32) - (z1 * y2 : F32) : F32), ((z1 * x2 : F32) - (x1 * z2 : F32) : F32), ((x1 * y2 : F32) - (y1 * x2 : F32) : F32)}

def v.y(v: V3) -> F32:
  match v:
    case V3{x, y, z}:
      y

def axis(+a: U32, v: V3) -> F32:
  match v:
    case V3{x, y, z}:
      Bool.pick(F32, U32.is_eq(a, 0), x, Bool.pick(F32, U32.is_eq(a, 1), y, z))

# Boxes, spheres and the BVH
# --------------------------

type Box is Data:
  Box{lo: V3, hi: V3}

type Sph is Data:
  Sph{pos: V3, col: V3, r: F32}

type Bvh is Data:
  Leaf{box: Box, s: Sph}
  Split{box: Box, l: Bvh, r: Bvh}

def enclosing(a: Box, b: Box) -> Box:
  match a b:
    case Box{lo1, hi1} Box{lo2, hi2}:
      Box{v.min(lo1, lo2), v.max(hi1, hi2)}

# centre: lo + (hi - lo), per component, as main.sml has it
def centre(b: Box) -> V3:
  match b:
    case Box{+lo, hi}:
      v.add(lo, v.sub(hi, lo))

def sphere_aabb(s: Sph) -> Box:
  match s:
    case Sph{+pos, col, +r}:
      Box{v.sub(pos, V3{r, r, r}), v.add(pos, V3{r, r, r})}

def bvh_aabb(t: Bvh) -> Box:
  match t:
    case Leaf{b, s}:
      b
    case Split{b, l, r}:
      b

def key(+a: U32, +s: Sph) -> F32:
  axis(a, centre(sphere_aabb(s)))

# merge cmp: y first only when cmp (x, y) is GREATER
@unsafe
def merge(+a: U32, xs: +List<Sph>, ys: +List<Sph>) -> +List<Sph>:
  match xs:
    case Nil{}:
      ys
    case +x <> xt:
      merge.y(a, x, xt, ys)

@unsafe
def merge.y(+a: U32, +x: Sph, xt: +List<Sph>, ys: +List<Sph>) -> +List<Sph>:
  match ys:
    case Nil{}:
      x <> xt
    case +y <> yt:
      merge.c((key(a, x) > key(a, y) : F32), a, x, xt, y, yt)

@unsafe
def merge.c(gt: Bool, +a: U32, +x: Sph, xt: +List<Sph>, +y: Sph, yt: +List<Sph>) -> +List<Sph>:
  match gt:
    case True{}:
      y <> merge(a, x <> xt, yt)
    case False{}:
      x <> merge(a, xt, y <> yt)

# sort cmp: halves of length xs div 2
@unsafe
def sort(+a: U32, +xs: +List<Sph>) -> +List<Sph>:
  sort.n(List.length(&2, Sph, xs), a, xs)

@unsafe
def sort.n(+n: Nat, +a: U32, +xs: +List<Sph>) -> +List<Sph>:
  match n:
    case 0n:
      Nil{}
    case 1n:
      xs
    case 2n+p:
      +h = Nat.div(n, 2n)
      merge(a, sort(a, List.take(&2, Sph, xs, h)), sort(a, List.drop(&2, Sph, xs, h)))

def mk.one(xs: +List<Sph>) -> Bvh:
  match xs:
    case Nil{}:
      Leaf{Box{V3{0.0, 0.0, 0.0}, V3{0.0, 0.0, 0.0}}, Sph{V3{0.0, 0.0, 0.0}, V3{0.0, 0.0, 0.0}, 0.0}}
    case +x <> t:
      Leaf{sphere_aabb(x), x}

def mk.node(+l: Bvh, +r: Bvh) -> Bvh:
  Split{enclosing(bvh_aabb(l), bvh_aabb(r)), l, r}

# mk d n xs (n = length xs)
@unsafe
def mk(+d: U32, +n: Nat, xs: +List<Sph>) -> Bvh:
  match n:
    case 0n:
      mk.one(xs)
    case 1n:
      mk.one(xs)
    case 2n+p:
      mk.split(Nat.is_lt(n, 100n), d, n, Nat.div(n, 2n), sort((d % 3 : U32), xs))

@unsafe
def mk.split(small: Bool, +d: U32, +n: Nat, +h: Nat, +s: +List<Sph>) -> Bvh:
  match small:
    case True{}:
      +l = mk((d + 1 : U32), h, List.take(&2, Sph, s, h))
      +r = mk((d + 1 : U32), Nat.sub(n, h), List.drop(&2, Sph, s, h))
      mk.node(l, r)
    case False{}:
      l r = mk((d + 1 : U32), h, List.take(&2, Sph, s, h)) mk((d + 1 : U32), Nat.sub(n, h), List.drop(&2, Sph, s, h))
      mk.node(l, r)

# Hits
# ----

type Hit is Data:
  Miss{}
  Got{t: F32, p: V3, n: V3, c: V3}

def point_at(+o: V3, +d: V3, +t: F32) -> V3:
  v.add(o, scale(t, d))

def sh.at(ok: Bool, +t: F32, +o: V3, +d: V3, +pos: V3, +col: V3, +rad: F32) -> Hit:
  match ok:
    case True{}:
      Got{t, point_at(o, d, t), scale((1.0 / rad : F32), v.sub(point_at(o, d, t), pos)), col}
    case False{}:
      Miss{}

# try temp
def sh.try(+t: F32, +o: V3, +d: V3, +pos: V3, +col: V3, +rad: F32, +tmin: F32, +tmax: F32) -> Hit:
  sh.at((t < tmax : F32) && (t > tmin : F32), t, o, d, pos, col, rad)

def sh.first(h: Hit, +o: V3, +d: V3, +pos: V3, +col: V3, +rad: F32, +a: F32, +b: F32, +c: F32, +tmin: F32, +tmax: F32) -> Hit:
  match h:
    case Got{t, p, n, cl}:
      Got{t, p, n, cl}
    case Miss{}:
      sh.try(((F32.neg(b) + F32.sqrt(((b * b : F32) - (a * c : F32) : F32)) : F32) / a : F32), o, d, pos, col, rad, tmin, tmax)

def sh.disc(none: Bool, +o: V3, +d: V3, +pos: V3, +col: V3, +rad: F32, +a: F32, +b: F32, +c: F32, +tmin: F32, +tmax: F32) -> Hit:
  match none:
    case True{}:
      Miss{}
    case False{}:
      sh.first(sh.try(((F32.neg(b) - F32.sqrt(((b * b : F32) - (a * c : F32) : F32)) : F32) / a : F32), o, d, pos, col, rad, tmin, tmax), o, d, pos, col, rad, a, b, c, tmin, tmax)

def sphere_hit(s: Sph, +o: V3, +d: V3, +tmin: F32, +tmax: F32) -> Hit:
  match s:
    case Sph{+pos, +col, +rad}:
      +oc = v.sub(o, pos)
      +a = dot(d, d)
      +b = dot(oc, d)
      +c = (dot(oc, oc) - (rad * rad : F32) : F32)
      sh.disc((((b * b : F32) - (a * c : F32) : F32) <= 0.0 : F32), o, d, pos, col, rad, a, b, c, tmin, tmax)

type TT is Data:
  TT{tmin: F32, tmax: F32}

def iter.sw(neg: Bool, +t0: F32, +t1: F32, +tmin: F32, +tmax: F32) -> TT:
  match neg:
    case True{}:
      TT{F32.max(t1, tmin), F32.min(t0, tmax)}
    case False{}:
      TT{F32.max(t0, tmin), F32.min(t1, tmax)}

def iter(+mn: F32, +mx: F32, +o: F32, +d: F32, +tmin: F32, +tmax: F32) -> TT:
  +inv = (1.0 / d : F32)
  iter.sw((inv < 0.0 : F32), ((mn - o : F32) * inv : F32), ((mx - o : F32) * inv : F32), tmin, tmax)

def ah.z(r: TT) -> Bool:
  match r:
    case TT{+a, +b}:
      Bool.not((b <= a : F32))

def ah.y2(out: Bool, +a: F32, +b: F32, +lz: F32, +hz: F32, +oz: F32, +dz: F32) -> Bool:
  match out:
    case True{}:
      False{}
    case False{}:
      ah.z(iter(lz, hz, oz, dz, a, b))

def ah.y(r: TT, +lz: F32, +hz: F32, +oz: F32, +dz: F32) -> Bool:
  match r:
    case TT{+a, +b}:
      ah.y2((b <= a : F32), a, b, lz, hz, oz, dz)

def ah.x2(out: Bool, +a: F32, +b: F32, +ly: F32, +hy: F32, +oy: F32, +dy: F32, +lz: F32, +hz: F32, +oz: F32, +dz: F32) -> Bool:
  match out:
    case True{}:
      False{}
    case False{}:
      ah.y(iter(ly, hy, oy, dy, a, b), lz, hz, oz, dz)

def ah.x(r: TT, +ly: F32, +hy: F32, +oy: F32, +dy: F32, +lz: F32, +hz: F32, +oz: F32, +dz: F32) -> Bool:
  match r:
    case TT{+a, +b}:
      ah.x2((b <= a : F32), a, b, ly, hy, oy, dy, lz, hz, oz, dz)

def aabb_hit(b: Box, o: V3, d: V3, +tmin: F32, +tmax: F32) -> Bool:
  match b o d:
    case Box{V3{lx, ly, lz}, V3{hx, hy, hz}} V3{ox, oy, oz} V3{dx, dy, dz}:
      ah.x(iter(lx, hx, ox, dx, tmin, tmax), ly, hy, oy, dy, lz, hz, oz, dz)

def oh.right(h2: Hit, h: Hit) -> Hit:
  match h2:
    case Miss{}:
      h
    case Got{t, p, n, c}:
      Got{t, p, n, c}

@unsafe
def oh.left(h: Hit, +r: Bvh, +o: V3, +d: V3, +tmin: F32, +tmax: F32) -> Hit:
  match h:
    case Got{+t, p, n, c}:
      oh.right(objs_hit(r, o, d, tmin, t), Got{t, p, n, c})
    case Miss{}:
      objs_hit(r, o, d, tmin, tmax)

@unsafe
def oh.box(hit: Bool, +l: Bvh, +r: Bvh, +o: V3, +d: V3, +tmin: F32, +tmax: F32) -> Hit:
  match hit:
    case False{}:
      Miss{}
    case True{}:
      oh.left(objs_hit(l, o, d, tmin, tmax), r, o, d, tmin, tmax)

@unsafe
def objs_hit(+t: Bvh, +o: V3, +d: V3, +tmin: F32, +tmax: F32) -> Hit:
  match t:
    case Leaf{b, s}:
      sphere_hit(s, o, d, tmin, tmax)
    case Split{b, l, r}:
      oh.box(aabb_hit(b, o, d, tmin, tmax), l, r, o, d, tmin, tmax)

# Rays
# ----

def black() -> V3:
  V3{0.0, 0.0, 0.0}

def white() -> V3:
  V3{1.0, 1.0, 1.0}

def reflect(+v: V3, +n: V3) -> V3:
  v.sub(v, scale((2.0 * dot(v, n) : F32), n))

@unsafe
def rc.deep(deep: Bool, +objs: Bvh, +p: V3, +refl: V3, +c: V3, +depth: U32) -> V3:
  match deep:
    case True{}:
      v.mul(c, ray_colour(objs, p, refl, (depth + 1 : U32)))
    case False{}:
      black()

# scatter: the reflected ray, when it leaves the surface
@unsafe
def rc.sc(out: Bool, +objs: Bvh, +p: V3, +refl: V3, +c: V3, +depth: U32) -> V3:
  match out:
    case True{}:
      rc.deep((depth < 50 : U32), objs, p, refl, c, depth)
    case False{}:
      black()

def bg(+t: F32) -> V3:
  v.add(scale((1.0 - t : F32), white()), scale(t, V3{0.5, 0.7, 1.0}))

@unsafe
def rc.hit(h: Hit, +objs: Bvh, +d: V3, +depth: U32) -> V3:
  match h:
    case Got{t, +p, +n, +c}:
      +refl = reflect(normalise(d), n)
      rc.sc((dot(refl, n) > 0.0 : F32), objs, p, refl, c, depth)
    case Miss{}:
      bg((0.5 * (v.y(normalise(d)) + 1.0 : F32) : F32))

@unsafe
def ray_colour(+objs: Bvh, +o: V3, +d: V3, +depth: U32) -> V3:
  rc.hit(objs_hit(objs, o, d, 0.001, 1000000000.0), objs, d, depth)

# The camera
# ----------

type Cam is Data:
  Cam{o: V3, llc: V3, hor: V3, ver: V3}

def cam.uvw(+from: V3, +hw: F32, +hh: F32, +w: V3, +u: V3) -> Cam:
  +v = cross(w, u)
  Cam{from, v.sub(v.sub(v.sub(from, scale(hw, u)), scale(hh, v)), w), scale((2.0 * hw : F32), u), scale((2.0 * hh : F32), v)}

def cam.w(+from: V3, +vup: V3, +hw: F32, +hh: F32, +w: V3) -> Cam:
  cam.uvw(from, hw, hh, w, normalise(cross(vup, w)))

def cam.hh(+from: V3, +at: V3, +vup: V3, +aspect: F32, +hh: F32) -> Cam:
  cam.w(from, vup, (aspect * hh : F32), hh, normalise(v.sub(from, at)))

# camera lookfrom lookat vup vfov aspect
def camera(+from: V3, +at: V3, +vup: V3, +vfov: F32, +aspect: F32) -> Cam:
  cam.hh(from, at, vup, aspect, F32.tan((((vfov * F32.pi() : F32) / 180.0 : F32) / 2.0 : F32)))

def get_ray.dir(c: Cam, +s: F32, +t: F32) -> V3:
  match c:
    case Cam{+o, llc, hor, ver}:
      v.sub(v.add(v.add(llc, scale(s, hor)), scale(t, ver)), o)

def cam.o(c: Cam) -> V3:
  match c:
    case Cam{o, llc, hor, ver}:
      o

# The scene
# ---------

# rgbbox: n = 10, k = 60; the four walls, each tabulate_2d n n
def wall.at(q0: Bool, q1: Bool, q2: Bool, +m: F32, +a: F32, +b: F32, +r: F32) -> Sph:
  match q0 q1 q2:
    case True{} _ _:
      Sph{V3{m, a, b}, V3{1.0, 0.0, 0.0}, r}
    case False{} True{} _:
      Sph{V3{a, b, m}, V3{1.0, 1.0, 0.0}, r}
    case False{} False{} True{}:
      Sph{V3{F32.neg(m), a, b}, V3{0.0, 0.0, 1.0}, r}
    case False{} False{} False{}:
      Sph{V3{a, m, b}, V3{1.0, 1.0, 1.0}, r}

def wall(+q: U32, +a: F32, +b: F32) -> Sph:
  +m = (0.0 - (60.0 / 2.0 : F32) : F32)
  +r = (60.0 / (10.0 * 2.0 : F32) : F32)
  wall.at(U32.is_eq(q, 0), U32.is_eq(q, 1), U32.is_eq(q, 2), m, a, b, r)

# ~k/2 + (k / real n) * real i
def coord(+i: U32) -> F32:
  ((F32.neg(60.0) / 2.0 : F32) + ((60.0 / 10.0 : F32) * U32.to_f32(i) : F32) : F32)

def spheres(+n: Nat, +k: U32) -> +List<Sph>:
  match n:
    case 0n:
      Nil{}
    case 1n+p:
      wall((k / 100 : U32), coord(((k / 10 : U32) % 10 : U32)), coord((k % 10 : U32))) <> spheres(p, (k + 1 : U32))

# Rendering
# ---------

def to_byte(+c: F32) -> U32:
  F32.to_u32((255.99 * c : F32))

# colour_to_pixel, packed as r + 256 g + 65536 b
def pixel(c: V3) -> U32:
  match c:
    case V3{r, g, b}:
      ((to_byte(r) + (to_byte(g) << 8n) : U32) + (to_byte(b) << 16n) : U32)

# trace_ray objs width height cam j i, for pixel l
def trace(+objs: Bvh, +cam: Cam, +w: U32, +h: U32, +l: U32) -> U32:
  +i = (l % w : U32)
  +j = (h - (l / w : U32) : U32)
  pixel(ray_colour(objs, cam.o(cam), get_ray.dir(cam, (U32.to_f32(i) / U32.to_f32(w) : F32), (U32.to_f32(j) / U32.to_f32(h) : F32)), 0))

def render.leaf(+n: Nat, +l: U32, +objs: Bvh, +cam: Cam, +w: U32, +h: U32, px: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      px
    case 1n+p:
      render.leaf(p, (l + 1 : U32), objs, cam, w, h, px[l] <- trace(objs, cam, w, h, l))

# ForkJoin.parfor 256 (lo, lo + k)
@unsafe
def render(+lo: U32, +k: U32, +objs: Bvh, +cam: Cam, +w: U32, +h: U32, px: Array<U32>) -> Array<U32>:
  render.at(U32.is_le(k, 256), lo, k, objs, cam, w, h, px)

@unsafe
def render.at(small: Bool, +lo: U32, +k: U32, +objs: Bvh, +cam: Cam, +w: U32, +h: U32, px: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      render.leaf(U32.to_nat(k), lo, objs, cam, w, h, px)
    case False{}:
      render.fork(lo, U32.shr(k), k, objs, cam, w, h, Array.fork(U32, px))

@unsafe
def render.fork(+lo: U32, +hf: U32, +k: U32, +objs: Bvh, +cam: Cam, +w: U32, +h: U32, f: Array<U32> & Array<U32>) -> Array<U32>:
  (a0, a1) = f
  x y = render(lo, hf, objs, cam, w, h, a0) render((lo + hf : U32), (k - hf : U32), objs, cam, w, h, a1)
  Array.join(U32, x, y)

# The output
# ----------

def str.hash(s: String, +c: U32) -> U32:
  match s:
    case SNil{}:
      c
    case SCon{Chr{x}, t}:
      str.hash(t, (c * 31 + x : U32))

def byte3(+c: U32, +p: U32) -> U32:
  (((c * 31 + (p .&. 255 : U32) : U32) * 31 + ((p >> 8n) .&. 255 : U32) : U32) * 31 + (p >> 16n) : U32)

@unsafe
def px.hash(+k: Nat, +i: U32, +c: U32, a: Array<U32>) -> U32:
  match k:
    case 0n:
      c
    case 1n+p:
      px.put(p, i, c, a[i])

def px.put(+k: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> U32:
  (a, +x) = r
  px.hash(k, (i + 1 : U32), byte3(c, x), a)

def run(+s: U32) -> String:
  +w = (1000 * s : U32)
  +h = (1000 * s : U32)
  +objs = mk(0, 400n, spheres(400n, 0))
  +cam = camera(V3{0.0, 30.0, 30.0}, V3{0.0, F32.neg(1.0), F32.neg(1.0)}, V3{0.0, 1.0, 0.0}, 75.0, (U32.to_f32(w) / U32.to_f32(h) : F32))
  +hdr = "P6\n" ++ U32.show(w) ++ " " ++ U32.show(h) ++ "\n255\n"
  px = render(0, (w * h : U32), objs, cam, w, h, Array.new(U32, depth((w * h : U32)), 0))
  "Using scene 'rgbbox' (-s to switch)\nimage " ++ U32.show(w) ++ " x " ++ U32.show(h) ++ "\nppm6 " ++ U32.show(px.hash(U32.to_nat((w * h : U32)), 0, str.hash(hdr, 0), px))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(List.length(&1, String, args))))
