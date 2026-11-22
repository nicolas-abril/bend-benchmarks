# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8, mpl/bench/tinykaboom/
# main.sml, TinyKaboom.sml, vec3.sml and f32.sml (Sam Westrick's port of
# ssloy's tinykaboom), with mpllib's SeqBasis.tabulate; deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# tinykaboom: renders f frames of an exploding fireball, w x h pixels each,
# w = h = 100 and f = 10 times the number of command-line words at 1 frame per
# second (the harness's -width 100 -height 100 -frames 10 -fps 1). A pixel's
# ray is sphere-traced (up to 64 steps) through a signed distance field: a
# sphere displaced by fractal Brownian motion (four octaves of value noise);
# a hit is lit by the field's normal and coloured by palette_fire. The frames
# are tabulated in parallel (SeqBasis.tabulate 1), and each frame's pixels in
# parallel (SeqBasis.tabulate 10). Prints what main.sml prints (minus
# timings), then a hash of every frame's pixels.
#
# The frames live in one pixel array, shared between the sides of every fork
# with Base's @unsafe Array.fork and Array.join; each side writes only its
# own pixels.

import Base

def depth(+n: U32) -> Nat:
  1n+U32.log2((U32.max(n, 2) - 1 : U32))

# vec3
# ----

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

def dot(a: V3, b: V3) -> F32:
  match a b:
    case V3{x1, y1, z1} V3{x2, y2, z2}:
      (((x1 * x2 : F32) + (y1 * y2 : F32) : F32) + (z1 * z2 : F32) : F32)

def scale(+s: F32, v: V3) -> V3:
  match v:
    case V3{x, y, z}:
      V3{(s * x : F32), (s * y : F32), (s * z : F32)}

def norm(+a: V3) -> F32:
  F32.sqrt(dot(a, a))

def normalise(+v: V3) -> V3:
  scale((1.0 / norm(v) : F32), v)

# TinyKaboom
# ----------

def hash(+n: F32) -> F32:
  +x = (F32.sin(n) * 43758.5453 : F32)
  (x - F32.floor(x) : F32)

def lerp(+v0: F32, +v1: F32, +t: F32) -> F32:
  (v0 + ((v1 - v0 : F32) * F32.max(0.0, F32.min(1.0, t)) : F32) : F32)

def vlerp(a: V3, b: V3, +t: F32) -> V3:
  match a b:
    case V3{x1, y1, z1} V3{x2, y2, z2}:
      V3{lerp(x1, x2, t), lerp(y1, y2, t), lerp(z1, z2, t)}

def noise.f(+n: F32, f: V3) -> F32:
  match f:
    case V3{+fx, +fy, fz}:
      lerp(lerp(lerp(hash((n + 0.0 : F32)), hash((n + 1.0 : F32)), fx), lerp(hash((n + 57.0 : F32)), hash((n + 58.0 : F32)), fx), fy), lerp(lerp(hash((n + 113.0 : F32)), hash((n + 114.0 : F32)), fx), lerp(hash((n + 170.0 : F32)), hash((n + 171.0 : F32)), fx), fy), fz)

def noise.p(+p: V3, +f: V3) -> F32:
  noise.f(dot(p, V3{1.0, 57.0, 113.0}), scale(dot(f, v.sub(V3{3.0, 3.0, 3.0}, scale(2.0, f))), f))

def noise(x: V3) -> F32:
  match x:
    case V3{+a, +b, +c}:
      +px = F32.floor(a)
      +py = F32.floor(b)
      +pz = F32.floor(c)
      noise.p(V3{px, py, pz}, V3{(a - px : F32), (b - py : F32), (c - pz : F32)})

def rotate(+v: V3) -> V3:
  V3{dot(V3{0.0, 0.8, 0.6}, v), dot(V3{F32.neg(0.8), 0.36, F32.neg(0.48)}, v), dot(V3{F32.neg(0.6), F32.neg(0.48), 0.64}, v)}

def fractal_brownian_motion(+x: V3) -> F32:
  +p0 = rotate(x)
  +f1 = (0.0 + (0.5 * noise(p0) : F32) : F32)
  +p1 = scale(2.32, p0)
  +f2 = (f1 + (0.25 * noise(p1) : F32) : F32)
  +p2 = scale(3.03, p1)
  +f3 = (f2 + (0.125 * noise(p2) : F32) : F32)
  +p3 = scale(2.61, p2)
  +f4 = (f3 + (0.0625 * noise(p3) : F32) : F32)
  (f4 / 0.9375 : F32)

def pf.at(lt1: Bool, lt2: Bool, lt3: Bool, +x: F32) -> V3:
  match lt1 lt2 lt3:
    case True{} _ _:
      vlerp(V3{0.4, 0.4, 0.4}, V3{0.2, 0.2, 0.2}, (x * 4.0 : F32))
    case False{} True{} _:
      vlerp(V3{0.2, 0.2, 0.2}, V3{1.0, 0.0, 0.0}, ((x * 4.0 : F32) - 1.0 : F32))
    case False{} False{} True{}:
      vlerp(V3{1.0, 0.0, 0.0}, V3{1.0, 0.6, 0.0}, ((x * 4.0 : F32) - 2.0 : F32))
    case False{} False{} False{}:
      vlerp(V3{1.0, 0.6, 0.0}, V3{1.7, 1.3, 1.0}, ((x * 4.0 : F32) - 3.0 : F32))

# palette_fire: gray, darkgray, red, orange, yellow
def palette_fire(+d: F32) -> V3:
  +x = F32.max(0.0, F32.min(1.0, d))
  pf.at((x < 0.25 : F32), (x < 0.5 : F32), (x < 0.75 : F32), x)

# signed_distance t p (sphere_radius 1.5, noise_amplitude 1.0)
def signed_distance(+t: F32, +p: V3) -> F32:
  +displacement = (F32.neg(fractal_brownian_motion(scale(3.4, p))) * 1.0 : F32)
  (norm(p) - ((1.5 * F32.sin((t * 0.25 : F32)) : F32) + displacement : F32) : F32)

def sq(+x: F32) -> F32:
  (x * x : F32)

type Tr is Data:
  Hit{pos: V3}
  Out{}

# loop (i, pos) while i < 64; n = 64 - i
@unsafe
def tr.step(lt: Bool, +n: Nat, +d: F32, +t: F32, +pos: V3, +dir: V3) -> Tr:
  match lt:
    case True{}:
      Hit{pos}
    case False{}:
      tr.loop(n, t, v.add(pos, scale(F32.max((d * 0.1 : F32), 0.1), dir)), dir)

@unsafe
def tr.loop(+n: Nat, +t: F32, +pos: V3, +dir: V3) -> Tr:
  match n:
    case 0n:
      Out{}
    case 1n+p:
      +d = signed_distance(t, pos)
      tr.step((d < 0.0 : F32), p, d, t, pos, dir)

@unsafe
def tr.at(miss: Bool, +t: F32, +orig: V3, +dir: V3) -> Tr:
  match miss:
    case True{}:
      Out{}
    case False{}:
      tr.loop(64n, t, orig, dir)

# sphere_trace t (orig, dir): Hit pos when the loop ended at i = 1337
@unsafe
def sphere_trace(+t: F32, +orig: V3, +dir: V3) -> Tr:
  tr.at((((dot(orig, orig) - sq(dot(orig, dir)) : F32)) > sq(1.5) : F32), t, orig, dir)

def distance_field_normal(+t: F32, +pos: V3) -> V3:
  +d = signed_distance(t, pos)
  +nx = (signed_distance(t, v.add(pos, V3{0.1, 0.0, 0.0})) - d : F32)
  +ny = (signed_distance(t, v.add(pos, V3{0.0, 0.1, 0.0})) - d : F32)
  +nz = (signed_distance(t, v.add(pos, V3{0.0, 0.0, 0.1})) - d : F32)
  normalise(V3{nx, ny, nz})

# Real32.round: to nearest, ties to even
def rnd.at(+d: F32, +u: U32) -> U32:
  (u + Bool.to_u32((d > 0.5 : F32) || (F32.is_eq(d, 0.5) && Bool.not(U32.is_even(u)))) : U32)

def rnd(+y: F32) -> U32:
  +f = F32.floor(y)
  rnd.at((y - f : F32), F32.to_u32(f))

# ch x = Word8.fromInt (f32.round (clamp x * 255.0))
def ch(+x: F32) -> U32:
  rnd((F32.min(1.0, F32.max(0.0, x)) * 255.0 : F32))

# rgb r g b, packed as r + 256 g + 65536 b
def rgb(c: V3) -> U32:
  match c:
    case V3{r, g, b}:
      ((ch(r) + (ch(g) << 8n) : U32) + (ch(b) << 16n) : U32)

def lit(+t: F32, +hit: V3) -> U32:
  +noise_level = ((1.5 - norm(hit) : F32) / 1.0 : F32)
  +light_dir = normalise(v.sub(V3{10.0, 10.0, 10.0}, hit))
  +light_intensity = F32.max(0.4, dot(light_dir, distance_field_normal(t, hit)))
  rgb(scale(light_intensity, palette_fire(((noise_level - 0.2 : F32) * 2.0 : F32))))

def shade(+t: F32, r: Tr) -> U32:
  match r:
    case Hit{+pos}:
      lit(t, pos)
    case Out{}:
      rgb(V3{0.2, 0.7, 0.8})

# f j i, in frame t
@unsafe
def pixel(+t: F32, +w: U32, +h: U32, +j: U32, +i: U32) -> U32:
  +fov = (F32.pi() / 3.0 : F32)
  +dir_x = ((U32.to_f32(i) + 0.5 : F32) - (U32.to_f32(w) / 2.0 : F32) : F32)
  +dir_y = (F32.neg((U32.to_f32(j) + 0.5 : F32)) + (U32.to_f32(h) / 2.0 : F32) : F32)
  +dir_z = (F32.neg(U32.to_f32(h)) / (2.0 * F32.tan((fov / 2.0 : F32)) : F32) : F32)
  shade(t, sphere_trace(t, V3{0.0, 0.0, 3.0}, normalise(V3{dir_x, dir_y, dir_z})))

# Tabulating
# ----------

@unsafe
def px.leaf(+n: Nat, +k: U32, +o: U32, +t: F32, +w: U32, +h: U32, a: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      a
    case 1n+p:
      px.leaf(p, (k + 1 : U32), o, t, w, h, a[(o + k : U32)] <- pixel(t, w, h, (k / w : U32), (k % w : U32)))

# SeqBasis.tabulate 10 (lo, lo + n) of the pixels of the frame at o
@unsafe
def pxs(+lo: U32, +n: U32, +o: U32, +t: F32, +w: U32, +h: U32, a: Array<U32>) -> Array<U32>:
  pxs.at(U32.is_le(n, 10), lo, n, o, t, w, h, a)

@unsafe
def pxs.at(small: Bool, +lo: U32, +n: U32, +o: U32, +t: F32, +w: U32, +h: U32, a: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      px.leaf(U32.to_nat(n), lo, o, t, w, h, a)
    case False{}:
      pxs.fork(lo, U32.shr(n), n, o, t, w, h, Array.fork(U32, a))

@unsafe
def pxs.fork(+lo: U32, +hf: U32, +n: U32, +o: U32, +t: F32, +w: U32, +h: U32, f: Array<U32> & Array<U32>) -> Array<U32>:
  (a0, a1) = f
  x y = pxs(lo, hf, o, t, w, h, a0) pxs((lo + hf : U32), (n - hf : U32), o, t, w, h, a1)
  Array.join(U32, x, y)

# TinyKaboom.frame (real frame / real fps) width height
@unsafe
def frame(+fr: U32, +fps: U32, +w: U32, +h: U32, a: Array<U32>) -> Array<U32>:
  pxs(0, (w * h : U32), (fr * w * h : U32), (U32.to_f32(fr) / U32.to_f32(fps) : F32), w, h, a)

# SeqBasis.tabulate 1 (lo, lo + n) frame
@unsafe
def frames(+lo: U32, +n: U32, +fps: U32, +w: U32, +h: U32, a: Array<U32>) -> Array<U32>:
  frames.at(U32.is_le(n, 1), lo, n, fps, w, h, a)

@unsafe
def frames.at(small: Bool, +lo: U32, +n: U32, +fps: U32, +w: U32, +h: U32, a: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      frames.one(U32.is_zero(n), lo, fps, w, h, a)
    case False{}:
      frames.fork(lo, U32.shr(n), n, fps, w, h, Array.fork(U32, a))

@unsafe
def frames.one(none: Bool, +lo: U32, +fps: U32, +w: U32, +h: U32, a: Array<U32>) -> Array<U32>:
  match none:
    case True{}:
      a
    case False{}:
      frame(lo, fps, w, h, a)

@unsafe
def frames.fork(+lo: U32, +hf: U32, +n: U32, +fps: U32, +w: U32, +h: U32, f: Array<U32> & Array<U32>) -> Array<U32>:
  (a0, a1) = f
  x y = frames(lo, hf, fps, w, h, a0) frames((lo + hf : U32), (n - hf : U32), fps, w, h, a1)
  Array.join(U32, x, y)

# Output
# ------

def byte3(+c: U32, +p: U32) -> U32:
  (((c * 31 + (p .&. 255 : U32) : U32) * 31 + ((p >> 8n) .&. 255 : U32) : U32) * 31 + (p >> 16n) : U32)

@unsafe
def check.go(+k: Nat, +i: U32, +c: U32, a: Array<U32>) -> U32:
  match k:
    case 0n:
      c
    case 1n+p:
      check.put(p, i, c, a[i])

def check.put(+k: Nat, +i: U32, +c: U32, r: Array<U32> & U32) -> U32:
  (a, +x) = r
  check.go(k, (i + 1 : U32), byte3(c, x), a)

def run(+s: U32) -> String:
  +fps = {1 : U32}
  +w = {100 : U32}
  +h = {100 : U32}
  +nf = (10 * s : U32)
  +n = (nf * w * h : U32)
  a = frames(0, nf, fps, w, h, Array.new(U32, depth(n), 0))
  "width " ++ U32.show(w) ++ "\nheight " ++ U32.show(h) ++ "\nfps " ++ U32.show(fps) ++ "\nframes " ++ U32.show(nf) ++ "\n(" ++ U32.show(nf) ++ ".00 seconds)\ngenerating frames...\nno output file specified; use -outfile XXX.gif to see result\ncheck " ++ U32.show(check.go(U32.to_nat(n), 0, 0, a))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(U32.from_nat(List.length(&1, String, args))))
