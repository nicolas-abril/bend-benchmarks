// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/raytracer/main.sml, written from the SML to check the Bend port:
// the rgbbox scene, the same BVH (stable sort by the axis of each box's
// "centre", halves of n div 2) and the same rays, in float. expected.txt is its
// output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [k]   (a k*1000 x k*1000 image; default 1); build with
// -ffp-contract=off -lm
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef uint32_t u32;
typedef struct { float x, y, z; } v3;
static v3 V(float x, float y, float z) { v3 r = {x, y, z}; return r; }
static v3 add(v3 a, v3 b) { return V(a.x + b.x, a.y + b.y, a.z + b.z); }
static v3 sub(v3 a, v3 b) { return V(a.x - b.x, a.y - b.y, a.z - b.z); }
static v3 mul(v3 a, v3 b) { return V(a.x * b.x, a.y * b.y, a.z * b.z); }
static v3 scale(float s, v3 v) { return V(s * v.x, s * v.y, s * v.z); }
static float dot(v3 a, v3 b) { v3 c = mul(a, b); return c.x + c.y + c.z; }
static float fsqrt(float x) { return (float)sqrt((double)x); }
static float norm(v3 v) { return fsqrt(dot(v, v)); }
static v3 normalise(v3 v) { return scale(1.0f / norm(v), v); }
static v3 cross(v3 a, v3 b) {
  return V(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);
}
static float mn(float x, float y) { return x < y ? x : y; }
static float mx(float x, float y) { return x < y ? y : x; }

typedef struct { v3 lo, hi; } aabb;
typedef struct { v3 pos, col; float r; } sphere;
typedef struct node { aabb box; int leaf; sphere s; struct node *l, *r; } node;

static aabb enclosing(aabb a, aabb b) {
  aabb r = {V(mn(a.lo.x, b.lo.x), mn(a.lo.y, b.lo.y), mn(a.lo.z, b.lo.z)),
            V(mx(a.hi.x, b.hi.x), mx(a.hi.y, b.hi.y), mx(a.hi.z, b.hi.z))};
  return r;
}
static v3 centre(aabb a) {
  return V(a.lo.x + (a.hi.x - a.lo.x), a.lo.y + (a.hi.y - a.lo.y), a.lo.z + (a.hi.z - a.lo.z));
}
static aabb sphere_aabb(sphere s) {
  aabb r = {sub(s.pos, V(s.r, s.r, s.r)), add(s.pos, V(s.r, s.r, s.r))};
  return r;
}
static float axis(int d, v3 v) { return d == 0 ? v.x : d == 1 ? v.y : v.z; }

// mk d n xs: a stable sort by the axis (the SML's merge sort is stable)
static node *mk(int d, int n, sphere *xs) {
  node *t = calloc(1, sizeof(node));
  if (n == 1) { t->leaf = 1; t->s = xs[0]; t->box = sphere_aabb(xs[0]); return t; }
  int a = d % 3;
  for (int i = 1; i < n; i++) {
    sphere s = xs[i];
    float k = axis(a, centre(sphere_aabb(s)));
    int j = i;
    while (j > 0 && axis(a, centre(sphere_aabb(xs[j - 1]))) > k) { xs[j] = xs[j - 1]; j--; }
    xs[j] = s;
  }
  t->l = mk(d + 1, n / 2, xs);
  t->r = mk(d + 1, n - n / 2, xs + n / 2);
  t->box = enclosing(t->l->box, t->r->box);
  return t;
}

typedef struct { v3 o, d; } ray;
typedef struct { float t; v3 p, n, c; } hit;
static v3 at(ray r, float t) { return add(r.o, scale(t, r.d)); }

static int sphere_hit(sphere s, ray r, float tmin, float tmax, hit *h) {
  v3 oc = sub(r.o, s.pos);
  float a = dot(r.d, r.d), b = dot(oc, r.d), c = dot(oc, oc) - s.r * s.r;
  float disc = b * b - a * c;
  if (disc <= 0.0f) return 0;
  for (int k = 0; k < 2; k++) {
    float temp = k == 0 ? (-b - fsqrt(b * b - a * c)) / a : (-b + fsqrt(b * b - a * c)) / a;
    if (temp < tmax && temp > tmin) {
      h->t = temp; h->p = at(r, temp);
      h->n = scale(1.0f / s.r, sub(at(r, temp), s.pos)); h->c = s.col;
      return 1;
    }
  }
  return 0;
}

static void iter(float lo, float hi, float o, float d, float *tmin, float *tmax) {
  float invD = 1.0f / d, t0 = (lo - o) * invD, t1 = (hi - o) * invD;
  if (invD < 0.0f) { float t = t0; t0 = t1; t1 = t; }
  *tmin = mx(t0, *tmin);
  *tmax = mn(t1, *tmax);
}
static int aabb_hit(aabb b, ray r, float tmin, float tmax) {
  iter(b.lo.x, b.hi.x, r.o.x, r.d.x, &tmin, &tmax);
  if (tmax <= tmin) return 0;
  iter(b.lo.y, b.hi.y, r.o.y, r.d.y, &tmin, &tmax);
  if (tmax <= tmin) return 0;
  iter(b.lo.z, b.hi.z, r.o.z, r.d.z, &tmin, &tmax);
  return !(tmax <= tmin);
}
static int objs_hit(node *t, ray r, float tmin, float tmax, hit *h) {
  if (t->leaf) return sphere_hit(t->s, r, tmin, tmax, h);
  if (!aabb_hit(t->box, r, tmin, tmax)) return 0;
  if (objs_hit(t->l, r, tmin, tmax, h)) {
    hit h2;
    if (objs_hit(t->r, r, tmin, h->t, &h2)) *h = h2;
    return 1;
  }
  return objs_hit(t->r, r, tmin, tmax, h);
}

typedef struct { v3 o, llc, hor, ver; } camera;
static v3 ray_colour(node *objs, ray r, int depth) {
  hit h;
  if (objs_hit(objs, r, 0.001f, 1000000000.0f, &h)) {
    v3 n = normalise(r.d);
    v3 refl = sub(n, scale(2.0f * dot(n, h.n), h.n));
    if (dot(refl, h.n) > 0.0f) {
      ray s = {h.p, refl};
      if (depth < 50) return mul(h.c, ray_colour(objs, s, depth + 1));
      return V(0, 0, 0);
    }
    return V(0, 0, 0);
  }
  v3 u = normalise(r.d);
  float t = 0.5f * (u.y + 1.0f);
  return add(scale(1.0f - t, V(1, 1, 1)), scale(t, V(0.5f, 0.7f, 1.0f)));
}

int main(int argc, char **argv) {
  int k = argc > 1 ? atoi(argv[1]) : 1;
  int width = 1000 * k, height = 1000 * k;
  // rgbbox
  sphere sp[400]; int ns = 0;
  float K = 60.0f, n = 10.0f;
  for (int wall = 0; wall < 4; wall++)
    for (int a = 0; a < 10; a++)
      for (int b = 0; b < 10; b++) {
        float A = -K / 2.0f + (K / n) * (float)a, B = -K / 2.0f + (K / n) * (float)b;
        sphere s; s.r = K / (n * 2.0f);
        if (wall == 0) { s.pos = V(-K / 2.0f, A, B); s.col = V(1, 0, 0); }
        if (wall == 1) { s.pos = V(A, B, -K / 2.0f); s.col = V(1, 1, 0); }
        if (wall == 2) { s.pos = V(K / 2.0f, A, B); s.col = V(0, 0, 1); }
        if (wall == 3) { s.pos = V(A, -K / 2.0f, B); s.col = V(1, 1, 1); }
        sp[ns++] = s;
      }
  node *objs = mk(0, ns, sp);
  // camera (0,30,30) (0,-1,-1) (0,1,0) 75 (width/height)
  v3 from = V(0, 30, 30), to = V(0, -1, -1), vup = V(0, 1, 0);
  float aspect = (float)width / (float)height;
  float theta = 75.0f * 3.14159265f / 180.0f;
  float hh = (float)tan((double)(theta / 2.0f)), hw = aspect * hh;
  v3 w = normalise(sub(from, to)), u = normalise(cross(vup, w)), v = cross(w, u);
  camera cam = {from, sub(sub(sub(from, scale(hw, u)), scale(hh, v)), w),
                scale(2.0f * hw, u), scale(2.0f * hh, v)};
  unsigned char *px = malloc((size_t)width * height * 3);
  for (long l = 0; l < (long)width * height; l++) {
    int i = l % width, j = height - l / width;
    float uu = (float)i / (float)width, vv = (float)j / (float)height;
    ray r = {cam.o, sub(add(add(cam.llc, scale(uu, cam.hor)), scale(vv, cam.ver)), cam.o)};
    v3 c = ray_colour(objs, r, 0);
    px[3 * l] = (u32)(255.99f * c.x); px[3 * l + 1] = (u32)(255.99f * c.y); px[3 * l + 2] = (u32)(255.99f * c.z);
  }
  // the bytes image2ppm6 writes: header, then r g b per pixel
  char hdr[64];
  int hl = sprintf(hdr, "P6\n%d %d\n255\n", width, height);
  u32 h = 0;
  for (int i = 0; i < hl; i++) h = h * 31 + (unsigned char)hdr[i];
  for (long i = 0; i < 3L * width * height; i++) h = h * 31 + px[i];
  printf("Using scene 'rgbbox' (-s to switch)\n");
  printf("image %d x %d\nppm6 %u\n", width, height, h);
  return 0;
}
