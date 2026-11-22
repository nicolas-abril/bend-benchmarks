// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/delaunay/ (main.sml, DelaunayTriangulation.sml, Split.sml), with
// mpllib @ 06b8a55d60's Topology2D, Geometry2D, Geometry3D and NearestNeighbors,
// written from the SML to check the Bend port: same points and predicates (in
// float), same rounds (every parallel loop run in index order, the reservation
// checks of a round before its rip-and-tents, as the port does), same mesh.
// expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n [initThreshold]]   (default 1000000 10000); build with
// -ffp-contract=off -lm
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

int main(int argc, char **argv) {
  n = argc > 1 ? (u32)atol(argv[1]) : 1000000;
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
  u32 thr = argc > 2 ? (u32)atol(argv[2]) : 10000;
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
  while (numDone != n) {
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
  printf("num rounds %u\n", rounds);
  u32 h = 0;
  for (u32 t = 0; t < NT; t++)
    for (u32 k = 0; k < 8; k++) if (k != 3 && k != 7) h = h * 31 + TRI[8 * t + k];
  printf("\nto see output, use -output and -resolution arguments\n"
         "for example: delaunay -n 1000 -output result.ppm -resolution 1000\n");
  printf("check %u\n", h);
  return 0;
}
