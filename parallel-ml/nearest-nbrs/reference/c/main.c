// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/nearest-nbrs/main.sml (mpllib @ 06b8a55d60's NearestNeighbors,
// CountingSort and Geometry2D), written from the SML to check the Bend port: same
// points (in float), same quadtree (leaves of at most 50, a stable sort by
// quadrant), same search. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 2000000); build with -ffp-contract=off -lm
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

typedef uint32_t u32;
static float *X, *Y;

typedef struct T { float ax, ay, w; u32 n; u32 *vs; struct T *k[4]; } T;

static float fmin_(float a, float b) { return a < b ? a : b; }
static float fmax_(float a, float b) { return a > b ? a : b; }
static int quadrant(float cx, float cy, float x, float y) {
  return y < cy ? (x < cx ? 2 : 3) : (x < cx ? 1 : 0);
}

// makeTreeBounded over idx[0, n)
static T *build(u32 *idx, u32 n, float ax, float ay, float w) {
  T *t = calloc(1, sizeof(T));
  t->ax = ax; t->ay = ay; t->w = w; t->n = n;
  if (n <= 50) { t->vs = idx; return t; }
  float qw = w / 2.0f, cx = ax + qw, cy = ay + qw;
  u32 *out = malloc(n * 4), c[4] = {0, 0, 0, 0}, o[4];
  for (u32 i = 0; i < n; i++) c[quadrant(cx, cy, X[idx[i]], Y[idx[i]])]++;
  o[0] = 0; o[1] = c[0]; o[2] = o[1] + c[1]; o[3] = o[2] + c[2];
  u32 s[4] = {o[0], o[1], o[2], o[3]};
  for (u32 i = 0; i < n; i++) out[s[quadrant(cx, cy, X[idx[i]], Y[idx[i]])]++] = idx[i];
  t->k[0] = build(out + o[0], c[0], ax + qw, ay + qw, qw);
  t->k[1] = build(out + o[1], c[1], ax, ay + qw, qw);
  t->k[2] = build(out + o[2], c[2], ax, ay, qw);
  t->k[3] = build(out + o[3], c[3], ax + qw, ay, qw);
  return t;
}

static u32 *flat_; static u32 nflat;
static void flatten(T *t) {
  if (!t->k[0]) { for (u32 i = 0; i < t->n; i++) flat_[nflat++] = t->vs[i]; return; }
  for (int q = 0; q < 4; q++) flatten(t->k[q]);
}

static float distance(float x1, float y1, float x2, float y2) {
  float dx = x2 - x1, dy = y2 - y1;
  float a = dx * dx, b = dy * dy;
  return (float)sqrt((double)(a + b));
}
static float constrain(float x, float lo, float hi) { return x < lo ? lo : x > hi ? hi : x; }

static u32 bi; static float bd;
static void search(u32 pi, float x, float y, T *t) {
  if (distance(x, y, constrain(x, t->ax, t->ax + t->w), constrain(y, t->ay, t->ay + t->w)) > bd) return;
  if (!t->k[0]) {
    for (u32 i = 0; i < t->n; i++) {
      u32 qi = t->vs[i];
      if (qi == pi) continue;
      float qd = distance(x, y, X[qi], Y[qi]);
      if (qd < bd) { bi = qi; bd = qd; }
    }
    return;
  }
  float qw = t->w / 2.0f;
  static const int order[4][4] = {{0, 1, 2, 3}, {1, 0, 2, 3}, {2, 1, 3, 0}, {3, 0, 2, 1}};
  int q = quadrant(t->ax + qw, t->ay + qw, x, y);
  for (int i = 0; i < 4; i++) search(pi, x, y, t->k[order[q][i]]);
}

int main(int argc, char **argv) {
  u32 n = argc > 1 ? (u32)atol(argv[1]) : 2000000;
  X = malloc(n * 4); Y = malloc(n * 4);
  for (u32 i = 0; i < n; i++) {
    X[i] = (float)(hash32(15210u + 2 * i) % 1000000u) / 1000000.0f;
    Y[i] = (float)(hash32(15210u + 2 * i + 1) % 1000000u) / 1000000.0f;
  }
  float xl = INFINITY, yb = INFINITY, xr = -INFINITY, yt = -INFINITY;
  for (u32 i = 0; i < n; i++) {
    xl = fmin_(xl, X[i]); yb = fmin_(yb, Y[i]); xr = fmax_(xr, X[i]); yt = fmax_(yt, Y[i]);
  }
  u32 *idx = malloc(n * 4);
  for (u32 i = 0; i < n; i++) idx[i] = i;
  T *t = build(idx, n, xl, yb, fmax_(xr - xl, yt - yb));
  flat_ = malloc(n * 4); flatten(t);
  u32 *nn = malloc(n * 4);
  for (u32 i = 0; i < n; i++) {
    u32 j = flat_[i];
    bi = 0xffffffffu; bd = INFINITY;
    search(j, X[j], Y[j], t);
    nn[j] = bi;
  }
  printf("result [");
  for (int i = 0; i < 11; i++) printf("%u, ", nn[i]);
  printf("..., %u]\n", nn[n - 1]);
  u32 h = 0;
  for (u32 i = 0; i < n; i++) h = h * 31 + nn[i];
  printf("check %u\n", h);
  return 0;
}
