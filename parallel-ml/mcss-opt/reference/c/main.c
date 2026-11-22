// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/mcss-opt (main.sml, MCSS.sml; mpllib @ 06b8a55d60's
// SeqBasis.reduce), written from the SML to check the Bend port: same input,
// same reduction tree, in float, then the input's summary. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 100000000); build with -ffp-contract=off
#include "../../../common/f32show.h"
#include "../../../common/hash32.h"

typedef struct { float l, r, b, t; } Sum;
static float fmax_(float a, float b) { return a < b ? b : a; }  // Real.max
static Sum combine(Sum x, Sum y) {
  return (Sum){fmax_(x.l, x.t + y.l), fmax_(y.r, x.r + y.t), fmax_(x.r + y.l, fmax_(x.b, y.b)), x.t + y.t};
}
static Sum singleton(float v) { float vp = fmax_(v, 0.0f); return (Sum){vp, vp, vp, v}; }
static float *A; static long N;
static Sum red(long i, long j) {
  if (j - i == 1) {
    long lo = i * 5000, hi = lo + 5000 < N ? lo + 5000 : N;
    Sum acc = {0, 0, 0, 0};
    for (long k = lo; k < hi; k++) acc = combine(acc, singleton(A[k]));
    return acc;
  }
  long mid = i + (j - i) / 2;
  Sum x = red(i, mid);
  return combine(x, red(mid, j));
}
int main(int argc, char **argv) {
  N = argc > 1 ? atol(argv[1]) : 100000000;
  A = malloc(N * sizeof(float));
  for (long i = 0; i < N; i++) A[i] = ((float)(hash32((uint32_t)i) % 1000) - 500.0f) / 500.0f;
  Sum r;
  if (N <= 5000) { r = (Sum){0, 0, 0, 0}; for (long k = 0; k < N; k++) r = combine(r, singleton(A[k])); }
  else r = red(0, 1 + (N - 1) / 5000);
  printf("result %s\n", f32_show(r.b));
  printf("input [");                                         // Util.summarizeArraySlice 12
  if (N <= 12) for (long i = 0; i < N; i++) printf(i ? ", %s" : "%s", f32_show(A[i]));
  else { for (long i = 0; i < 11; i++) printf(i ? ", %s" : "%s", f32_show(A[i])); printf(", ..., %s", f32_show(A[N - 1])); }
  printf("]\n");
  return 0;
}
