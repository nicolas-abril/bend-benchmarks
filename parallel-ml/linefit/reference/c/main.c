// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/linefit (main.sml, MkLineFit.sml with mpllib @ 06b8a55d60's
// OldDelayedSeq, whose reduce of a mapped array is SeqBasis.reduce 5000), written
// from the SML to check the Bend port: the same sums in the same reduction tree,
// in float, then the -check line. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 250000000); build with -ffp-contract=off
#include <math.h>
#include "../../../common/f32show.h"

typedef struct { float x, y; } P;
static float *X, *Y, XA; static long N; static int SECOND;
static P f(float x, float y) {
  if (!SECOND) return (P){x, y};
  float d = x - XA;
  return (P){d * d, d * y};
}
static P add(P a, P b) { return (P){a.x + b.x, a.y + b.y}; }
static P fold(long lo, long hi) { P acc = {0.0f, 0.0f}; for (long i = lo; i < hi; i++) acc = add(acc, f(X[i], Y[i])); return acc; }
static P red(long i, long j) {
  if (j - i == 1) return fold(i * 5000, (i + 1) * 5000 < N ? (i + 1) * 5000 : N);
  long mid = i + (j - i) / 2;
  P a = red(i, mid);
  return add(a, red(mid, j));
}
static P sum(void) { return N <= 5000 ? fold(0, N) : red(0, 1 + (N - 1) / 5000); }
int main(int argc, char **argv) {
  N = argc > 1 ? atol(argv[1]) : 250000000;
  X = malloc(N * sizeof(float)); Y = malloc(N * sizeof(float));
  for (long i = 0; i < N; i++) X[i] = Y[i] = (float)(unsigned)i;
  float n = (float)(unsigned)N;
  P s = sum();
  float xa = s.x / n, ya = s.y / n;
  XA = xa; SECOND = 1;
  P t = sum();
  float b = t.y / t.x, a = ya - xa * b;
  printf("result %s", f32_show(a));
  printf(" %s\n", f32_show(b));
  printf("correct? %s\n", fabsf(a) < 0.000001f && fabsf(b - 1.0f) < 0.000001f ? "yes" : "no");
  return 0;
}
