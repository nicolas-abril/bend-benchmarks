// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/delaunay-animation/ (main.sml, DelaunayTriangulation.sml,
// Split.sml), with mpllib @ 06b8a55d60's Topology2D, Geometry2D, Geometry3D,
// NearestNeighbors, MeshToImage, Color and GIF, written from the SML to check the
// Bend port: delaunay's check (same points and predicates in float, same rounds,
// every parallel loop run in index order), plus a copy of the mesh every round,
// the winners' cavities, the frames (MeshToImage in float), the GIF palette, the
// LZW-compressed frames and the bytes of the file GIF.writeMany would write,
// hashed. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n [resolution [initThreshold [out.gif]]]]   (default 20000 500
// 10000; with out.gif it also writes the file); build with -ffp-contract=off -lm
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../../../common/hash32.h"

typedef uint32_t u32;
#define NONE 0xFFFFFFFFu

static u32 n, NV, NT;
static float *X, *Y;          // vdata: the input points, then the boundary
static u32 *TRI;              // triangle t: TRI[8t..8t+2] vertices, TRI[8t+4..8t+6] neighbours
static u32 *TOV;              // triangleOfVertex
static u32 *RES;              // reserved: id + 1, 0 for ~1

static float rnd(u32 s) { return (float)(hash32(15210u + s) % 1000000u) / 1000000.0f; }
static u32 mod3(u32 i) { return i > 2 ? i - 3 : i; }

// Geometry2D
static int ccw(float ax, float ay, float bx, float by, float cx, float cy) {
  float ux = bx - ax, uy = by - ay, vx = cx - ax, vy = cy - ay;
  return ux * vy - uy * vx > 0.0f;
}
static int incircle(u32 a, u32 b, u32 c, float dx, float dy) {
  float a1 = X[a] - dx, a2 = Y[a] - dy, a3 = a1 * a1 + a2 * a2;
  float b1 = X[b] - dx, b2 = Y[b] - dy, b3 = b1 * b1 + b2 * b2;
  float c1 = X[c] - dx, c2 = Y[c] - dy, c3 = c1 * c1 + c2 * c2;
  float x = a2 * b3 - a3 * b2, y = a3 * b1 - a1 * b3, z = a1 * b2 - a2 * b1;
  return x * c1 + y * c2 + z * c3 > 0.0f;
}

// Topology2D
static u32 locate(u32 tp, u32 t) {
  u32 *q = TRI + 8 * tp + 4;
  return q[0] == t ? 0 : q[1] == t ? 1 : q[2] == t ? 2 : NONE;
}
// across (t, i): t' or NONE, with *ip = i'
static u32 across(u32 t, u32 i, u32 *ip) {
  u32 tp = TRI[8 * t + 4 + i];
  if (tp == NONE) return NONE;
  u32 j = locate(tp, t);
  if (j == NONE) return NONE;
  *ip = j;
  return tp;
}
static int point_outside(u32 t, u32 i, float x, float y) {
  u32 v1 = TRI[8 * t + mod3(i + 2)], v3 = TRI[8 * t + i];
  return ccw(X[v1], Y[v1], x, y, X[v3], Y[v3]);
}
static int in_circle(u32 t, float x, float y) {
  return incircle(TRI[8 * t], TRI[8 * t + 1], TRI[8 * t + 2], x, y);
}
static u32 find_point(u32 t, u32 i, float x, float y) {
  for (;;) {
    int k;
    for (k = 0; k < 3; k++) {
      if (point_outside(t, i, x, y)) {
        u32 tp = TRI[8 * t + 4 + i];
        u32 *q = TRI + 8 * tp + 4;
        i = q[0] == t ? 0 : q[1] == t ? 1 : 2;
        t = tp;
        break;
      }
      i = mod3(i + 1);
    }
    if (k == 3) return t;
  }
}

// loopPerimeter with f = writeMax reserved v id (mode 0) or the check (mode 1)
static int lp_f(int mode, int b, u32 v, u32 id) {
  if (mode == 0) { if (RES[v] < id + 1) RES[v] = id + 1; return b; }
  if (RES[v] == id + 1) { RES[v] = 0; return b; }
  return 0;
}
static int lp_loop(int mode, int b, u32 t, u32 i, float x, float y, u32 id);
static int lp_across(int mode, int b, u32 t, u32 i, float x, float y, u32 id) {
  u32 ip, tp = across(t, i, &ip);
  return tp == NONE ? b : lp_loop(mode, b, tp, ip, x, y, id);
}
static int lp_loop(int mode, int b, u32 t, u32 i, float x, float y, u32 id) {
  if (!in_circle(t, x, y)) return b;
  i = mod3(i + 1);
  b = lp_across(mode, b, t, i, x, y, id);
  b = lp_f(mode, b, TRI[8 * t + i], id);
  i = mod3(i + 1);
  return lp_across(mode, b, t, i, x, y, id);
}
static int loop_perimeter(int mode, u32 c, float x, float y, u32 id, int b) {
  for (u32 i = 0; i < 3; i++) {
    b = lp_f(mode, b, TRI[8 * c + i], id);
    b = lp_across(mode, b, c, i, x, y, id);
  }
  return b;
}

static void replace_neighbor(u32 t, u32 old, u32 nw) {
  if (t == NONE) return;
  u32 *q = TRI + 8 * t + 4;
  if (q[0] == old) q[0] = nw;
  else if (q[1] == old) q[1] = nw;
  else if (q[2] == old) q[2] = nw;
  else { fprintf(stderr, "FailedReplaceNeighbor\n"); exit(1); }
}
static void set_tri(u32 t, u32 a, u32 b, u32 c, u32 d, u32 e, u32 f) {
  u32 *q = TRI + 8 * t;
  q[0] = a; q[1] = b; q[2] = c; q[4] = d; q[5] = e; q[6] = f;
}
static void do_split(u32 t, u32 v, u32 ta0, u32 ta1) {
  u32 *q = TRI + 8 * t;
  u32 v1 = q[0], v2 = q[1], v3 = q[2], t1 = q[4], t2 = q[5], t3 = q[6];
  TOV[v] = t;
  if (TOV[v2] == t) TOV[v2] = ta0;
  set_tri(t, v1, v, v3, t1, ta0, ta1);
  set_tri(ta0, v2, v, v1, t2, ta1, t);
  set_tri(ta1, v3, v, v2, t3, t, ta0);
  replace_neighbor(t2, t, ta0);
  replace_neighbor(t3, t, ta1);
}
static void oriented(u32 t, u32 i, u32 *v, u32 *nb) {
  u32 *q = TRI + 8 * t;
  for (u32 k = 0; k < 3; k++) { v[k] = q[mod3(i + k)]; nb[k] = q[4 + mod3(i + k)]; }
}
static void do_flip(u32 tt, u32 i) {
  u32 va[3], na[3], vb[3], nb[3];
  oriented(tt, i, va, na);
  u32 tp = TRI[8 * tt + 4 + i];
  u32 *q = TRI + 8 * tp + 4;
  u32 ip = q[0] == tt ? 0 : q[1] == tt ? 1 : 2;
  oriented(tp, ip, vb, nb);
  u32 v1 = va[0], v2 = va[1], v3 = va[2], t1 = na[0], t2 = na[1], t3 = na[2];
  u32 v4 = vb[1], t = nb[0], t4 = nb[1], t5 = nb[2];
  set_tri(t, v2, v3, v4, t1, t3, t4);
  set_tri(t1, v1, v2, v4, t5, t2, t);
  if (TOV[v1] == t) TOV[v1] = t1;
  if (TOV[v3] == t1) TOV[v3] = t;
  replace_neighbor(t2, t, t1);
  replace_neighbor(t4, t1, t);
}
static void rt_loop(u32 t, u32 i, float x, float y) {
  if (!in_circle(t, x, y)) return;
  u32 i1, i2;
  u32 a = across(t, mod3(i + 1), &i1);
  u32 b = across(t, mod3(i + 2), &i2);
  do_flip(t, i);
  if (a != NONE) rt_loop(a, i1, x, y);
  if (b != NONE) rt_loop(b, i2, x, y);
}
static void rip_and_tent(u32 c, u32 v, u32 ta0, u32 ta1) {
  float x = X[v], y = Y[v];
  u32 i1, i2, i3;
  u32 a = across(c, 0, &i1), b = across(c, 1, &i2), d = across(c, 2, &i3);
  do_split(c, v, ta0, ta1);
  if (a != NONE) rt_loop(a, i1, x, y);
  if (b != NONE) rt_loop(b, i2, x, y);
  if (d != NONE) rt_loop(d, i3, x, y);
}

// NearestNeighbors: makeTree 16 over (NX, NY)[0, k), nearestNeighbor
typedef struct T { float ax, ay, w; u32 n; u32 *vs; struct T *k[4]; } T;
static float *NX, *NY;
static int quadrant(float cx, float cy, float x, float y) {
  return y < cy ? (x < cx ? 2 : 3) : (x < cx ? 1 : 0);
}
static T *build(u32 *idx, u32 cnt, float ax, float ay, float w) {
  T *t = calloc(1, sizeof(T));
  t->ax = ax; t->ay = ay; t->w = w; t->n = cnt;
  if (cnt <= 16) { t->vs = idx; return t; }
  float qw = w / 2.0f, cx = ax + qw, cy = ay + qw;
  u32 *out = malloc(cnt * 4), c[4] = {0, 0, 0, 0}, o[4];
  for (u32 i = 0; i < cnt; i++) c[quadrant(cx, cy, NX[idx[i]], NY[idx[i]])]++;
  o[0] = 0; o[1] = c[0]; o[2] = o[1] + c[1]; o[3] = o[2] + c[2];
  u32 s[4] = {o[0], o[1], o[2], o[3]};
  for (u32 i = 0; i < cnt; i++) out[s[quadrant(cx, cy, NX[idx[i]], NY[idx[i]])]++] = idx[i];
  t->k[0] = build(out + o[0], c[0], ax + qw, ay + qw, qw);
  t->k[1] = build(out + o[1], c[1], ax, ay + qw, qw);
  t->k[2] = build(out + o[2], c[2], ax, ay, qw);
  t->k[3] = build(out + o[3], c[3], ax + qw, ay, qw);
  return t;
}
static float dist(float x1, float y1, float x2, float y2) {
  float dx = x2 - x1, dy = y2 - y1;
  return (float)sqrt((double)(dx * dx + dy * dy));
}
static float cons(float x, float lo, float hi) { return x < lo ? lo : x > hi ? hi : x; }
static u32 bi; static float bd;
static void search(T *t, float x, float y) {
  if (dist(x, y, cons(x, t->ax, t->ax + t->w), cons(y, t->ay, t->ay + t->w)) > bd) return;
  if (t->vs) {
    for (u32 j = 0; j < t->n; j++) {
      u32 q = t->vs[j];
      float d = dist(x, y, NX[q], NY[q]);
      if (d < bd) { bi = q; bd = d; }
    }
    return;
  }
  float qw = t->w / 2.0f;
  static const int ord[4][4] = {{0, 1, 2, 3}, {1, 0, 2, 3}, {2, 1, 3, 0}, {3, 0, 2, 1}};
  int qd = quadrant(t->ax + qw, t->ay + qw, x, y);
  for (int k = 0; k < 4; k++) search(t->k[ord[qd][k]], x, y);
}
static T *TREE; static u32 *DONE; static u32 *TIDX;
static void build_nn(u32 *done, u32 k) {
  DONE = done;
  for (u32 i = 0; i < k; i++) { NX[i] = X[done[i]]; NY[i] = Y[done[i]]; }
  float xl = INFINITY, yb = INFINITY, xr = -INFINITY, yt = -INFINITY;
  for (u32 i = 0; i < k; i++) {
    xl = NX[i] < xl ? NX[i] : xl; yb = NY[i] < yb ? NY[i] : yb;
    xr = NX[i] > xr ? NX[i] : xr; yt = NY[i] > yt ? NY[i] : yt;
  }
  for (u32 i = 0; i < k; i++) TIDX[i] = i;
  float w = (xr - xl) > (yt - yb) ? (xr - xl) : (yt - yb);
  TREE = build(TIDX, k, xl, yb, w);  // trees are leaked: a few, small
}
static u32 nn(float x, float y) {
  bi = NONE; bd = INFINITY;
  search(TREE, x, y);
  return DONE[bi];
}

// Real.round: to nearest, ties to even (x >= 0)
static long rround(float x) {
  float f = floorf(x), d = x - f;
  long r = (long)f;
  if (d > 0.5f || (d == 0.5f && (r & 1))) r++;
  return r;
}


static u32 THR = 10000;

// ---------------------------------------------------------------------------
// The rounds' record (DelaunayTriangulation's steps)
typedef struct {
  u32 *tri, *tov;              // T.copy of the mesh at the round's start
  u32 ncav;                    // the winners' cavities (findCavity), in order
  u32 *cid, *cc, *coff;        // the winner, its center, its simplices' offset
  u32 *st, *si;                // the simplices (t, i)
} Step;

// findCavity mesh center pt: the simplices, in List.rev order (discovery order)
static u32 *FS_T, *FS_I, FS_N;
static void fc_loop(u32 t, u32 i, float x, float y);
static void fc_across(u32 t, u32 i, float x, float y) {
  u32 ip, tp = across(t, i, &ip);
  if (tp != NONE) fc_loop(tp, ip, x, y);
}
static void fc_loop(u32 t, u32 i, float x, float y) {
  if (!in_circle(t, x, y)) return;
  FS_T[FS_N] = t; FS_I[FS_N] = i; FS_N++;
  fc_across(t, mod3(i + 1), x, y);
  fc_across(t, mod3(i + 2), x, y);
}

// ---------------------------------------------------------------------------
// MeshToImage.toImage, in float: 4 floats a pixel (red, green, blue, alpha)
static long RN;     // resolution
static float RF;    // Real.fromInt resolution
static float *CI;   // the frame's colors
static u32 *DTRI, *DTOV;  // the mesh drawn

typedef struct { float r, g, b, a; } Col;

static Col over(Col fg, Col bg) {
  float alpha = 1.0f - (1.0f - fg.a) * (1.0f - bg.a);
  Col o;
  if (alpha < 1e-6f) { o.r = 0.0f; o.g = 0.0f; o.b = 0.0f; o.a = alpha; return o; }
  o.r = fg.r * fg.a / alpha + bg.r * bg.a * (1.0f - fg.a) / alpha;
  o.g = fg.g * fg.a / alpha + bg.g * bg.a * (1.0f - fg.a) / alpha;
  o.b = fg.b * fg.a / alpha + bg.b * bg.a * (1.0f - fg.a) / alpha;
  o.a = alpha;
  return o;
}
static void overlay(long x, long y, Col c) {   // overlay (x, y) c: modifyxy
  long i = RN - y - 1, j = x;
  if (0 <= i && i < RN && 0 <= j && j < RN) {
    float *p = CI + 4 * (i * RN + j);
    Col bg = {p[0], p[1], p[2], p[3]};
    Col o = over(c, bg);
    p[0] = o.r; p[1] = o.g; p[2] = o.b; p[3] = o.a;
  }
}
static void setxy(long x, long y, Col c) {
  long i = RN - y - 1, j = x;
  if (0 <= i && i < RN && 0 <= j && j < RN) {
    float *p = CI + 4 * (i * RN + j);
    p[0] = c.r; p[1] = c.g; p[2] = c.b; p[3] = c.a;
  }
}
static float fpart(float x) { return x - floorf(x); }
static float rfpart(float x) { return 1.0f - fpart(x); }
static void plot(int red, float x, float y, float c) {
  Col k = red ? (Col){1.0f, 0.0f, 0.0f, c} : (Col){0.5f, 0.5f, 0.5f, c};
  overlay((long)x, (long)y, k);
}
static void aaline(int red, float x0, float y0, float x1, float y1) {
  if (x1 < x0) { aaline(red, x1, y1, x0, y0); return; }
  x0 = RF * x0 + 0.5f; y0 = RF * y0 + 0.5f; x1 = RF * x1 + 0.5f; y1 = RF * y1 + 0.5f;
  float dx = x1 - x0, dy = y1 - y0, yx = dy / dx, xy = dx / dy;
  float x = x0, y = y0;
  if (fabsf(dx) > fabsf(dy)) {
    while (!(x > x1)) {
      plot(red, floorf(x), floorf(y), rfpart(y));
      plot(red, floorf(x), floorf(y) + 1.0f, fpart(y));
      x = x + 1.0f; y = y + yx;
    }
  } else if (y1 > y0) {
    while (!(y > y1)) {
      plot(red, floorf(x), floorf(y), rfpart(x));
      plot(red, floorf(x) + 1.0f, floorf(y), fpart(x));
      x = x + xy; y = y + 1.0f;
    }
  } else {
    while (!(y < y1)) {
      plot(red, floorf(x), floorf(y), rfpart(x));
      plot(red, floorf(x) + 1.0f, floorf(y), fpart(x));
      x = x - xy; y = y - 1.0f;
    }
  }
}
// xIntercept, NONE as +inf (rocmp orders NONE after every SOME, as < does +inf)
static float xint(float x0, float y0, float x1, float y1, float y) {
  float lo = y0 < y1 ? y0 : y1, hi = y0 > y1 ? y0 : y1;
  if (!(lo <= y && y <= hi) || y0 == y1) return INFINITY;
  float x = x0 + (y - y0) * ((x1 - x0) / (y1 - y0));
  float xl = x0 < x1 ? x0 : x1, xh = x0 > x1 ? x0 : x1;
  return (xl <= x && x <= xh) ? x : INFINITY;
}
static Col NICE_BLUE;
static void fill_triangle(float ax, float ay, float bx, float by, float cx, float cy) {
  ax = RF * ax + 0.5f; ay = RF * ay + 0.5f;
  bx = RF * bx + 0.5f; by = RF * by + 0.5f;
  cx = RF * cx + 0.5f; cy = RF * cy + 0.5f;
  // List.foldl G.Point.minCoords p0 [p1, p2]: min (p2, min (p1, p0))
  float ylo1 = by < ay ? by : ay, ylo = cy < ylo1 ? cy : ylo1;
  float yhi1 = by > ay ? by : ay, yhi = cy > yhi1 ? cy : yhi1;
  for (float y = ceilf(ylo); !(y >= yhi); y = y + 1.0f) {
    float a = xint(ax, ay, bx, by, y), b = xint(bx, by, cx, cy, y), c = xint(ax, ay, cx, cy, y), t;
    if (!(a < b)) { t = a; a = b; b = t; }
    if (!(a < c)) { t = a; a = c; c = t; }
    if (!(b < c)) { t = b; b = c; c = t; }
    if (a != INFINITY && b != INFINITY && c == INFINITY) {
      long yy = (long)floorf(y);
      for (long xx = (long)floorf(a); xx < (long)floorf(b) + 1; xx++) overlay(xx, yy, NICE_BLUE);
    }
  }
}
static u32 to256(float c) { return (u32)(long)ceilf(c * 255.0f) & 255u; }
static u32 color_to_pixel(Col c) {
  Col w = {1.0f, 1.0f, 1.0f, 1.0f};
  Col o = over(c, w);
  return (to256(o.r) << 16) | (to256(o.g) << 8) | to256(o.b);
}
static Col BG;
// toImage {mesh, resolution, cavities, background}; the pixels to out
static void to_image(Step *s, u32 *out) {
  long P = RN * RN;
  for (long k = 0; k < P; k++) { CI[4 * k] = BG.r; CI[4 * k + 1] = BG.g; CI[4 * k + 2] = BG.b; CI[4 * k + 3] = BG.a; }
  for (u32 i = 0; i < NT; i++) {
    u32 *q = DTRI + 8 * i;
    u32 u = q[0], v = q[1], w = q[2], a = q[4], b = q[5], c = q[6];
    if (u == NONE || v == NONE || w == NONE) continue;
    if (a == NONE || i > a) aaline(0, X[w], Y[w], X[u], Y[u]);
    if (b == NONE || i > b) aaline(0, X[u], Y[u], X[v], Y[v]);
    if (c == NONE || i > c) aaline(0, X[v], Y[v], X[w], Y[w]);
  }
  if (s) {
    for (u32 k = 0; k < s->ncav; k++) {
      u32 id = s->cid[k], cen = s->cc[k];
      float px = X[id], py = Y[id];
      u32 *q = DTRI + 8 * cen;
      fill_triangle(X[q[0]], Y[q[0]], X[q[1]], Y[q[1]], X[q[2]], Y[q[2]]);
      for (u32 j = s->coff[k]; j < s->coff[k + 1]; j++) {
        u32 *r = DTRI + 8 * s->st[j];
        fill_triangle(X[r[0]], Y[r[0]], X[r[1]], Y[r[1]], X[r[2]], Y[r[2]]);
      }
      for (u32 e = 0; e < 3; e++) aaline(1, px, py, X[q[e]], Y[q[e]]);
      for (u32 j = s->coff[k]; j < s->coff[k + 1]; j++) {
        u32 v = DTRI[8 * s->st[j] + mod3(s->si[j] + 1)];
        aaline(1, px, py, X[v], Y[v]);
      }
    }
  }
  Col black = {0.0f, 0.0f, 0.0f, 1.0f};
  for (u32 i = 0; i < NV; i++) {
    if (DTOV[i] == NONE) continue;
    long x = (long)floorf(X[i] * RF + 0.5f), y = (long)floorf(Y[i] * RF + 0.5f);
    setxy(x - 1, y, black); setxy(x, y - 1, black); setxy(x, y, black);
    setxy(x, y + 1, black); setxy(x + 1, y, black);
  }
  for (long k = 0; k < P; k++) {
    Col c = {CI[4 * k], CI[4 * k + 1], CI[4 * k + 2], CI[4 * k + 3]};
    out[k] = color_to_pixel(c);
  }
}

// ---------------------------------------------------------------------------
// GIF.Palette.summarizeBySampling and its remap
static u32 PHEAD[512], PCOL[256], PNXT[256], PSZ;   // the buckets' lists, in arrays
static u32 PAL[256], POFF[513];
static u32 chi(u32 c) { return (c & 255) >> 5; }
static u32 pk(u32 r, u32 g, u32 b) { return 64 * r + 8 * g + b; }
static u32 bucket(u32 px) { return pk(chi(px >> 16), chi(px >> 8), chi(px)); }
static long sqd(u32 p, u32 q) {
  long dr = (long)((q >> 16) & 255) - (long)((p >> 16) & 255);
  long dg = (long)((q >> 8) & 255) - (long)((p >> 8) & 255);
  long db = (long)(q & 255) - (long)(p & 255);
  return dr * dr + dg * dg + db * db;
}
static void pinsert(u32 c) {
  u32 b = bucket(c);
  PCOL[PSZ] = c; PNXT[PSZ] = PHEAD[b]; PHEAD[b] = PSZ + 1; PSZ++;
}
static long min_dist(u32 c) {
  long md = 0x7fffffffffffffffL;
  u32 r = chi(c >> 16), g = chi(c >> 8), b = chi(c);
  for (u32 r2 = r ? r - 1 : 0; r2 < (r + 2 < 8 ? r + 2 : 8); r2++)
    for (u32 g2 = g ? g - 1 : 0; g2 < (g + 2 < 8 ? g + 2 : 8); g2++)
      for (u32 b2 = b ? b - 1 : 0; b2 < (b + 2 < 8 ? b + 2 : 8); b2++)
        for (u32 e = PHEAD[pk(r2, g2, b2)]; e; e = PNXT[e - 1]) {
          long d = sqd(PCOL[e - 1], c);
          if (d < md) md = d;
        }
  return md;
}
static u32 *IMG; static u32 NIMG; static long PIX;
static u32 sample(u32 i) {
  u32 j1 = hash32(2 * i) % NIMG;
  u32 j2 = hash32(2 * i + 1) % (u32)PIX;
  return IMG[(long)j1 * PIX + j2];
}
static void summarize(u32 bgpx) {
  pinsert(bgpx); pinsert(0); pinsert(0xFF0000u);
  for (u32 i = 0; PSZ != 256; i += 20) {
    u32 bc = 0; long bd = -1;
    for (u32 j = 0; j < 20; j++) {
      u32 c = sample(i + j); long d = min_dist(c);
      if (!(bd > d)) { bc = c; bd = d; }
    }
    pinsert(bc);
  }
  u32 o = 0;
  for (u32 b = 0; b < 512; b++) {
    POFF[b] = o;
    for (u32 e = PHEAD[b]; e; e = PNXT[e - 1]) PAL[o++] = PCOL[e - 1];
  }
  POFF[512] = o;
}
static u32 remap_one(u32 c) {
  long bi = -1, md = 0x7fffffffffffffffL;
  u32 r = chi(c >> 16), g = chi(c >> 8), b = chi(c);
  for (u32 r2 = r ? r - 1 : 0; r2 < (r + 2 < 8 ? r + 2 : 8); r2++)
    for (u32 g2 = g ? g - 1 : 0; g2 < (g + 2 < 8 ? g + 2 : 8); g2++)
      for (u32 b2 = b ? b - 1 : 0; b2 < (b + 2 < 8 ? b + 2 : 8); b2++) {
        u32 k = pk(r2, g2, b2);
        for (u32 i = POFF[k]; i < POFF[k + 1]; i++) {
          long d = sqd(c, PAL[i]);
          if (!(md <= d)) { bi = i; md = d; }
        }
      }
  return bi < 0 ? 0 : (u32)bi;
}

// ---------------------------------------------------------------------------
// GIF.LZW.codeStream 256 and packCodeStream 256
static u32 LHEAD[4096], LIDX[4096], LNXT[4096];
static u32 code_stream(u32 *idx, long n, u32 *out) {
  u32 clear = 256, eoi = 257, next = 258, k = 0;
  memset(LHEAD, 0, sizeof LHEAD);
  out[k++] = clear;
  u32 cur = idx[0];
  for (long i = 1; i < n; i++) {
    u32 x = idx[i], e;
    for (e = LHEAD[cur]; e; e = LNXT[e]) if (LIDX[e] == x) break;
    if (e) { cur = e; continue; }
    if (next == 4095) {
      memset(LHEAD, 0, sizeof LHEAD); next = 258;
      out[k++] = cur; out[k++] = clear;
    } else {
      LIDX[next] = x; LNXT[next] = LHEAD[cur]; LHEAD[cur] = next; next++;
      out[k++] = cur;
    }
    cur = x;
  }
  out[k++] = cur; out[k++] = eoi;
  return k;
}
static u32 *WID;
static unsigned char *PACKED;
static u32 pack_code_stream(u32 *codes, u32 n, unsigned char *out) {
  u32 clear = 256, eoi = 257;
  WID[0] = 9;
  for (u32 i0 = 0; i0 < n; i0++) {
    if (codes[i0] != clear) continue;
    u32 i = i0 + 1, j = i;
    while (j < n && codes[j] != clear) j++;
    if (j < n) j++;   // up to and including the next clear
    u32 w = 9, p = 512;
    for (u32 k = i; k < j; k++) {
      WID[k] = w;
      if (k + 1 - i + eoi == p) { w++; p *= 2; }
    }
  }
  u32 total = 0;
  for (u32 k = 0; k < n; k++) total += WID[k];
  u32 psize = 1 + (total - 1) / 8, oi = 0, buf = 0, used = 0;
  for (u32 k = 0; k < n; k++) {
    buf |= codes[k] << used; used += WID[k];
    while (used >= 8) { PACKED[oi++] = (unsigned char)buf; buf >>= 8; used -= 8; }
  }
  if (oi < psize) {
    if (oi == psize - 1) PACKED[oi] = (unsigned char)buf;
    else { fprintf(stderr, "cannot fill rest of packed region\n"); exit(1); }
  }
  u32 nb = 1 + (psize - 1) / 255;
  for (u32 i = 0; i < nb; i++) {
    u32 size = i < nb - 1 ? 255 : psize - 255 * i;
    out[256 * i] = (unsigned char)size;
    memcpy(out + 256 * i + 1, PACKED + 255 * i, size);
  }
  out[psize + nb] = 0;
  return psize + nb + 1;
}

// the file's bytes, hashed (h = h * 31 + byte) and counted
static u32 FH; static unsigned long FN;
static FILE *DUMP;
static void w8(u32 b) { FH = FH * 31u + (b & 255u); FN++; if (DUMP) fputc((int)(b & 255u), DUMP); }
static void w16l(u32 w) { w8(w & 255); w8((w >> 8) & 255); }

static void delaunay(Step *steps, u32 *nsteps);

int main(int argc, char **argv) {
  n = argc > 1 ? (u32)atol(argv[1]) : 20000;
  RN = argc > 2 ? atol(argv[2]) : 500;
  RF = (float)RN;
  THR = argc > 3 ? (u32)atol(argv[3]) : 10000;
  DUMP = argc > 4 ? fopen(argv[4], "wb") : NULL;
  Step *steps = malloc(sizeof(Step) * 100000);
  u32 rounds;
  delaunay(steps, &rounds);
  printf("num rounds %u\n", rounds);
  // niceBackground: 0xFD / 255 in each channel
  float cb = 253.0f / 255.0f;
  BG = (Col){cb, cb, cb, 1.0f};
  // niceBlue = Color.hsva {h = 240.0, s = 0.55, v = 0.95, a = 0.55}
  {
    float C = 0.95f * 0.55f, m = 0.95f - C;
    NICE_BLUE = (Col){0.0f + m, 0.0f + m, C + m, 0.55f};
  }
  NIMG = rounds + 1; PIX = RN * RN;
  IMG = malloc(sizeof(u32) * NIMG * PIX);
  CI = malloc(sizeof(float) * 4 * PIX);
  for (u32 f = 0; f < NIMG; f++) {
    Step *s = f < rounds ? &steps[f] : NULL;
    DTRI = s ? s->tri : TRI; DTOV = s ? s->tov : TOV;
    to_image(s, IMG + (long)f * PIX);
  }
  summarize(color_to_pixel(BG));
  // GIF.writeMany
  u32 *idx = malloc(sizeof(u32) * PIX), *codes = malloc(sizeof(u32) * (2 * PIX + 8));
  WID = malloc(sizeof(u32) * (2 * PIX + 8)); PACKED = malloc(4 * PIX + 64);
  unsigned char **data = malloc(sizeof(void *) * NIMG); u32 *dlen = malloc(4 * NIMG);
  for (u32 f = 0; f < NIMG; f++) {
    for (long k = 0; k < PIX; k++) idx[k] = remap_one(IMG[(long)f * PIX + k]);
    u32 nc = code_stream(idx, PIX, codes);
    data[f] = malloc(4 * PIX + 64);
    dlen[f] = pack_code_stream(codes, nc, data[f]);
  }
  // msBetween = Real.round ((1.0 / fps) * 100.0), fps = 10.0
  float ms = (1.0f / 10.0f) * 100.0f;
  u32 delay = (u32)rround(ms);
  const u32 hdr[6] = {0x47, 0x49, 0x46, 0x38, 0x39, 0x61};
  for (int i = 0; i < 6; i++) w8(hdr[i]);
  w16l((u32)RN); w16l((u32)RN);
  w8((1u << 7) | ((1u & 7) << 4) | (0u << 3) | ((8u - 1) & 7));
  w8(0); w8(0);
  for (u32 i = 0; i < 256; i++) { w8(PAL[i] >> 16); w8(PAL[i] >> 8); w8(PAL[i]); }
  if (NIMG != 1) {
    const u32 app[19] = {0x21, 0xFF, 0x0B, 0x4E, 0x45, 0x54, 0x53, 0x43, 0x41, 0x50,
                         0x45, 0x32, 0x2E, 0x30, 0x03, 0x01, 0x00, 0x00, 0x00};
    for (int i = 0; i < 19; i++) w8(app[i]);
  }
  for (u32 f = 0; f < NIMG; f++) {
    if (NIMG != 1) { w8(0x21); w8(0xF9); w8(0x04); w8(0x04); w16l(delay); w8(0); w8(0); }
    w8(0x2C); w16l(0); w16l(0); w16l((u32)RN); w16l((u32)RN); w8(0);
    w8(8);
    for (u32 i = 0; i < dlen[f]; i++) w8(data[f][i]);
  }
  w8(0x3B);
  if (DUMP) fclose(DUMP);
  printf("gif %lu bytes, hash %u\n", FN, FH);
  return 0;
}

static void delaunay(Step *steps, u32 *nsteps) {
  NV = n + 10; NT = 2 * n + 8;
  X = malloc(NV * 4); Y = malloc(NV * 4);
  for (u32 i = 0; i < n; i++) { X[i] = rnd(2 * i); Y[i] = rnd(2 * i + 1); }
  // generateBoundary
  float mnx = X[0], mny = Y[0], mxx = X[0], mxy = Y[0];
  for (u32 i = 0; i < n; i++) {
    mnx = mnx < X[i] ? mnx : X[i]; mny = mny < Y[i] ? mny : Y[i];
    mxx = mxx > X[i] ? mxx : X[i]; mxy = mxy > Y[i] ? mxy : Y[i];
  }
  float dgx = mxx - mnx, dgy = mxy - mny;
  float size = (float)sqrt((double)(dgx * dgx + dgy * dgy));
  float radius = 10.0f * size;
  float cx = mnx + 0.5f * dgx, cy = mny + 0.5f * dgy;
  float pi = 3.14159265f, nb = 10.0f;
  for (u32 k = 0; k < 10; k++) {
    float a = 2.0f * pi * ((float)k / nb);
    X[n + k] = cx + radius * (float)cos((double)a);
    Y[n + k] = cy + radius * (float)sin((double)a);
  }
  TRI = malloc((size_t)NT * 32); TOV = malloc(NV * 4); RES = malloc(NV * 4);
  for (u32 t = 0; t < NT; t++) {
    if (t < 2 * n) set_tri(t, NONE, NONE, NONE, NONE, NONE, NONE);
    else {
      u32 j = t - 2 * n + n;
      set_tri(t, j + 1, j + 2, n, t == 2 * n ? NONE : t - 1, NONE, t == NT - 1 ? NONE : t + 1);
    }
    TRI[8 * t + 3] = 0; TRI[8 * t + 7] = 0;
  }
  for (u32 v = 0; v < NV; v++) {
    if (v < n) TOV[v] = NONE;
    else { u32 k = v - n; TOV[v] = k < 2 ? 2 * n : 2 * n + k - 2; }
    RES[v] = 0;
  }
  NX = malloc(n * 4); NY = malloc(n * 4); TIDX = malloc(n * 4);
  u32 maxBatch = 1 + (n - 1) / 10;
  u32 *done = malloc(n * 4), *dtmp = malloc(n * 4);
  // the first point, from (2n, 0)
  rip_and_tent(find_point(2 * n, 0, X[0], Y[0]), 0, 0, 1);
  u32 numDone = 1;
  done[0] = 0;
  build_nn(done, 1);
  u32 next = 10;
  u32 lim = (u32)floorf((float)n / 10.0f);
#define REBUILD() (numDone >= next && numDone <= lim)
  // smallLoop
  u32 thr = THR;
  while (numDone < thr && numDone < n) {
    u32 id = numDone;
    rip_and_tent(find_point(TOV[nn(X[id], Y[id])], 0, X[id], Y[id]), id, 2 * id, 2 * id + 1);
    numDone++;
    if (REBUILD()) {
      for (u32 i = 0; i < numDone; i++) done[i] = i;
      build_nn(done, numDone);
      next = (u32)ceilf((float)next * 10.0f);
    }
  }
  // done is a list of runs, newest first: runs[r] = (start in dbuf, length)
  u32 *dbuf = malloc(n * 4), nruns = 0, dlen = 0;
  u32 *rs = malloc(n * 4), *rl = malloc(n * 4);
  for (u32 i = 0; i < numDone; i++) dbuf[i] = i;
  rs[0] = 0; rl[0] = numDone; nruns = 1; dlen = numDone;
  u32 *losers = malloc(n * 4), nl = 0, *verts = malloc(n * 4), *cen = malloc(n * 4);
  u32 *win = malloc(n * 4), *los = malloc(n * 4);
  unsigned char *flag = malloc(n);
  u32 rem = numDone;  // remaining = allVertices[rem, n)
  u32 rounds = 0;
  FS_T = malloc(NT * 4); FS_I = malloc(NT * 4);
  while (numDone != n) {
    // startMesh = T.copy mesh
    Step *st = &steps[rounds];
    st->tri = malloc((size_t)NT * 32); memcpy(st->tri, TRI, (size_t)NT * 32);
    st->tov = malloc(NV * 4); memcpy(st->tov, TOV, NV * 4);
    u32 numRetry = nl, totalRemaining = nl + (n - rem);
    u32 desired = 1 + (u32)rround((float)numDone * 0.035f);
    if (totalRemaining < desired) desired = totalRemaining;
    if (maxBatch < desired) desired = maxBatch;
    long add = (long)desired - (long)numRetry;
    if (add > (long)(n - rem)) add = n - rem;
    if (add < 0) add = 0;
    u32 m = numRetry + (u32)add;
    for (u32 i = 0; i < m; i++) verts[i] = i < nl ? losers[i] : rem + (i - nl);
    rem += (u32)add;
    // reserve
    for (u32 i = 0; i < m; i++) {
      u32 id = verts[i];
      float x = X[id], y = Y[id];
      u32 c = find_point(TOV[nn(x, y)], 0, x, y);
      cen[i] = c;
      loop_perimeter(0, c, x, y, id, 1);
    }
    // check, then rip-and-tent the winners
    for (u32 i = 0; i < m; i++) {
      u32 id = verts[i];
      flag[i] = (unsigned char)loop_perimeter(1, cen[i], X[id], Y[id], id, 1);
    }
    // winnerCavities: findCavity mesh center pt of each winner, in order
    {
      u32 nw0 = 0, ns = 0;
      for (u32 i = 0; i < m; i++) nw0 += flag[i];
      st->ncav = nw0; st->cid = malloc(4 * nw0 + 4); st->cc = malloc(4 * nw0 + 4);
      st->coff = malloc(4 * nw0 + 4);
      u32 *bt = NULL, *bi = NULL, cap = 0, k = 0;
      for (u32 i = 0; i < m; i++) {
        if (!flag[i]) continue;
        u32 id = verts[i];
        FS_N = 0;
        for (u32 e = 0; e < 3; e++) fc_across(cen[i], e, X[id], Y[id]);
        if (ns + FS_N > cap) { cap = 2 * (ns + FS_N) + 64; bt = realloc(bt, 4 * cap); bi = realloc(bi, 4 * cap); }
        st->cid[k] = id; st->cc[k] = cen[i]; st->coff[k] = ns;
        memcpy(bt + ns, FS_T, 4 * FS_N); memcpy(bi + ns, FS_I, 4 * FS_N); ns += FS_N; k++;
      }
      st->coff[k] = ns; st->st = bt; st->si = bi;
    }
    for (u32 i = 0; i < m; i++)
      if (flag[i]) { u32 id = verts[i]; rip_and_tent(cen[i], id, 2 * id, 2 * id + 1); }
    // Split.split
    u32 nw = 0, nlo = 0;
    for (u32 i = 0; i < m; i++) { if (flag[i]) win[nw++] = verts[i]; else los[nlo++] = verts[i]; }
    memcpy(losers, los, nlo * 4); nl = nlo;
    numDone += m - nl;
    // done = winners :: done
    memcpy(dbuf + dlen, win, nw * 4);
    rs[nruns] = dlen; rl[nruns] = nw; nruns++; dlen += nw;
    if (REBUILD()) {
      u32 k = 0;
      for (u32 r = nruns; r-- > 0;) { memcpy(dtmp + k, dbuf + rs[r], rl[r] * 4); k += rl[r]; }
      memcpy(dbuf, dtmp, k * 4);
      rs[0] = 0; rl[0] = k; nruns = 1; dlen = k;
      memcpy(done, dbuf, k * 4);
      build_nn(done, k);
      next = (u32)ceilf((float)next * 10.0f);
    }
    rounds++;
  }
  *nsteps = rounds;
}
