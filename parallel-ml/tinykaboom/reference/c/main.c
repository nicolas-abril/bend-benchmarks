// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/tinykaboom (main.sml, TinyKaboom.sml, vec3.sml, f32.sml), written
// from the SML to check the Bend port: every frame of the fireball, in float,
// with each Real32.Math function computed as (float)f((double)x), as Bend's
// F32 functions are. expected.txt is its output. Licence: MIT
// (LICENSES/this-repo-MIT).
// usage: main [k]   (W x H pixels, k * F frames; default 1); build with
// -ffp-contract=off -lm
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#ifndef W
#define W 100
#endif
#ifndef H
#define H 100
#endif
#ifndef F
#define F 10
#endif

typedef uint32_t u32;
typedef struct { float x, y, z; } v3;
static v3 V(float x, float y, float z) { v3 r = {x, y, z}; return r; }
static v3 add(v3 a, v3 b) { return V(a.x + b.x, a.y + b.y, a.z + b.z); }
static v3 sub(v3 a, v3 b) { return V(a.x - b.x, a.y - b.y, a.z - b.z); }
static float dot(v3 a, v3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static v3 scale(float s, v3 v) { return V(s * v.x, s * v.y, s * v.z); }
static float norm(v3 a) { return (float)sqrt((double)dot(a, a)); }
static v3 normalise(v3 v) { return scale(1.0f / norm(v), v); }
static float fmax_(float a, float b) { return a < b ? b : a; }  // Real32.max (no NaNs here)
static float fmin_(float a, float b) { return a < b ? a : b; }
static float ffloor(float x) { return (float)floor((double)x); }
static float fsin(float x) { return (float)sin((double)x); }

static float hash(float n) { float x = fsin(n) * 43758.5453f; return x - ffloor(x); }
static float lerp(float v0, float v1, float t) { return v0 + (v1 - v0) * fmax_(0.0f, fmin_(1.0f, t)); }
static v3 vlerp(v3 a, v3 b, float t) { return V(lerp(a.x, b.x, t), lerp(a.y, b.y, t), lerp(a.z, b.z, t)); }

static float noise(v3 x) {
  v3 p = V(ffloor(x.x), ffloor(x.y), ffloor(x.z));
  v3 f = V(x.x - p.x, x.y - p.y, x.z - p.z);
  f = scale(dot(f, sub(V(3, 3, 3), scale(2.0f, f))), f);
  float n = dot(p, V(1, 57, 113));
  return lerp(lerp(lerp(hash(n + 0.0f), hash(n + 1.0f), f.x), lerp(hash(n + 57.0f), hash(n + 58.0f), f.x), f.y),
              lerp(lerp(hash(n + 113.0f), hash(n + 114.0f), f.x), lerp(hash(n + 170.0f), hash(n + 171.0f), f.x), f.y), f.z);
}
static v3 rotate(v3 v) {
  return V(dot(V(0.00f, 0.80f, 0.60f), v), dot(V(-0.80f, 0.36f, -0.48f), v), dot(V(-0.60f, -0.48f, 0.64f), v));
}
static float fbm(v3 x) {
  v3 p = rotate(x);
  float f = 0.0f;
  f = f + 0.5000f * noise(p); p = scale(2.32f, p);
  f = f + 0.2500f * noise(p); p = scale(3.03f, p);
  f = f + 0.1250f * noise(p); p = scale(2.61f, p);
  f = f + 0.0625f * noise(p);
  return f / 0.9375f;
}
static v3 palette_fire(float d) {
  v3 yellow = V(1.7f, 1.3f, 1.0f), orange = V(1.0f, 0.6f, 0.0f), red = V(1, 0, 0),
     darkgray = V(0.2f, 0.2f, 0.2f), gray = V(0.4f, 0.4f, 0.4f);
  float x = fmax_(0.0f, fmin_(1.0f, d));
  if (x < 0.25f) return vlerp(gray, darkgray, x * 4.0f);
  if (x < 0.5f) return vlerp(darkgray, red, x * 4.0f - 1.0f);
  if (x < 0.75f) return vlerp(red, orange, x * 4.0f - 2.0f);
  return vlerp(orange, yellow, x * 4.0f - 3.0f);
}
static float sd(float t, v3 p) {
  float disp = -(fbm(scale(3.4f, p))) * 1.0f;
  return norm(p) - (1.5f * fsin(t * 0.25f) + disp);
}
static float sq(float x) { return x * x; }
static int trace(float t, v3 orig, v3 dir, v3 *hit) {
  if (dot(orig, orig) - sq(dot(orig, dir)) > sq(1.5f)) { *hit = orig; return 0; }
  int i = 0; v3 pos = orig;
  while (i < 64) {
    float d = sd(t, pos);
    if (d < 0.0f) { i = 1337; break; }
    i = i + 1; pos = add(pos, scale(fmax_(d * 0.1f, 0.1f), dir));
  }
  *hit = pos;
  return i == 1337;
}
static v3 dfn(float t, v3 pos) {
  float eps = 0.1f, d = sd(t, pos);
  float nx = sd(t, add(pos, V(eps, 0, 0))) - d, ny = sd(t, add(pos, V(0, eps, 0))) - d, nz = sd(t, add(pos, V(0, 0, eps))) - d;
  return normalise(V(nx, ny, nz));
}
// Word8.fromInt (Real32.round (clamp x * 255.0)): round to nearest, ties to even
static u32 ch(float x) { return (u32)rintf(fmin_(1.0f, fmax_(0.0f, x)) * 255.0f); }

int main(int argc, char **argv) {
  int k = argc > 1 ? atoi(argv[1]) : 1;
  int width = W, height = H, fps = 1, frames = F * k;
  printf("width %d\nheight %d\nfps %d\nframes %d\n(%.2f seconds)\ngenerating frames...\n", width, height, fps, frames,
         (double)frames / fps);
  u32 h = 0;
  float fov = 3.14159265f / 3.0f;
  for (int fr = 0; fr < frames; fr++) {
    float t = (float)fr / (float)fps;
    for (int kk = 0; kk < width * height; kk++) {
      int j = kk / width, i = kk % width;
      float dx = ((float)i + 0.5f) - (float)width / 2.0f;
      float dy = -((float)j + 0.5f) + (float)height / 2.0f;
      float dz = -((float)height) / (2.0f * (float)tan((double)(fov / 2.0f)));
      v3 hit; u32 r, g, b;
      if (trace(t, V(0, 0, 3), normalise(V(dx, dy, dz)), &hit)) {
        float nl = (1.5f - norm(hit)) / 1.0f;
        v3 ld = normalise(sub(V(10, 10, 10), hit));
        float li = fmax_(0.4f, dot(ld, dfn(t, hit)));
        v3 c = scale(li, palette_fire((nl - 0.2f) * 2.0f));
        r = ch(c.x); g = ch(c.y); b = ch(c.z);
      } else { r = ch(0.2f); g = ch(0.7f); b = ch(0.8f); }
      h = ((h * 31 + r) * 31 + g) * 31 + b;
    }
  }
  printf("no output file specified; use -outfile XXX.gif to see result\ncheck %u\n", h);
  return 0;
}
