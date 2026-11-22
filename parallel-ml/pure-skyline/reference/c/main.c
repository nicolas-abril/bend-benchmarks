// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/pure-skyline/main.sml, Skyline.sml and CityGen.sml (skyline over
// mpllib's PureSeq; the same skyline as skyline's), written from the SML to
// check the Bend port: the same city (FastHashRand with mpllib's
// Util.hash32 for its 64-bit hash), the same divide and conquer (merge by x,
// inclusive scan of the last left and right heights, max of the two), and the
// final filter of repeated heights. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [size]   (default 2000000)
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

#define NONE 0xffffffffu
static uint32_t *bl, *bh, *br;
static uint32_t bounded(uint32_t a, uint32_t b, uint32_t r) { return a + (r >> 1) % (b - a); }
static uint32_t log2u(uint32_t n) { uint32_t l = 0; while (n) { l++; n >>= 1; } return l; }

typedef struct { uint32_t *x, *y; long n; } Sky;
static Sky combine(Sky a, Sky b) {
  long n = a.n + b.n, i = 0, j = 0, k = 0;
  Sky s = { malloc(4 * n), malloc(4 * n), n };
  uint32_t l = NONE, r = NONE;
  while (k < n) {
    if (j == b.n || (i < a.n && a.x[i] < b.x[j])) { s.x[k] = a.x[i]; l = a.y[i]; i++; }
    else { s.x[k] = b.x[j]; r = b.y[j]; j++; }
    uint32_t yl = l == NONE ? 0 : l, yr = r == NONE ? 0 : r;
    s.y[k++] = yl > yr ? yl : yr;
  }
  free(a.x); free(a.y); free(b.x); free(b.y);
  return s;
}
static Sky sky(long lo, long hi) {
  if (hi - lo == 1) {
    Sky s = { malloc(8), malloc(8), 2 };
    s.x[0] = bl[lo]; s.y[0] = bh[lo]; s.x[1] = br[lo]; s.y[1] = 0;
    return s;
  }
  long h = (hi - lo) / 2;
  Sky a = sky(lo, lo + h);
  Sky b = sky(lo + h, hi);
  return combine(a, b);
}
int main(int argc, char **argv) {
  uint32_t n = argc > 1 ? (uint32_t)atol(argv[1]) : 2000000u, seed = 15210;
  uint32_t m = 2 * n, *xs = malloc(4 * (size_t)m), r = hash32(seed);
  for (uint32_t i = 0; i < m; i++) xs[i] = i;
  for (uint32_t i = 0; i < m; i++) {
    uint32_t j = bounded(i, m, r), t = xs[i]; xs[i] = xs[j]; xs[j] = t;
    r = hash32(r);
  }
  bl = malloc(4 * (size_t)n); bh = malloc(4 * (size_t)n); br = malloc(4 * (size_t)n);
  for (uint32_t i = 0; i < n; i++) {
    uint32_t a = xs[2 * i], b = xs[2 * i + 1], lo = a < b ? a : b, hi = a < b ? b : a;
    uint32_t mh = 2 * n / (hi - lo); if (mh < 1) mh = 1;
    uint32_t lg = log2u(mh);
    mh = mh >= n ? 1 + lg * lg : mh + lg * lg;
    uint32_t sub = n / 100, ra = mh > sub + 1 ? mh - sub : 1;
    bl[i] = lo; br[i] = hi; bh[i] = bounded(ra, mh + 1, hash32(r + i + 1));
  }
  Sky s = sky(0, n);
  long c = 0;
  uint32_t h = 0;
  for (long i = 0; i < s.n; i++)
    if (i == 0 || s.y[i] != s.y[i - 1]) { c++; h = h * 31 + s.x[i]; h = h * 31 + s.y[i]; }
  printf("size %u\nseed %u\ngrain 1000\nresult-len %ld\ncheck %u\n", n, seed, c, h);
  return 0;
}
