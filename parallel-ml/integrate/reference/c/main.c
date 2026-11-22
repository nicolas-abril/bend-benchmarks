// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/integrate (main.sml, MkIntegrate.sml with mpllib @ 06b8a55d60's
// DelayedSeq, whose reduce of a tabulate is SeqBasis.reduce), written from the SML to check the Bend port: the same sum in
// the same reduction tree, in float. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 1000000000); build with -ffp-contract=off
#include <math.h>
#include "../../../common/f32show.h"

static long N; static float S, D;
static float g(long i) { return (float)sqrt((double)(1.0f / (S + (float)(unsigned)i * D))); }
static float fold(long lo, long hi) { float acc = 0.0f; for (long i = lo; i < hi; i++) acc = acc + g(i); return acc; }
static float red(long i, long j) {
  if (j - i == 1) return fold(i * 5000, (i + 1) * 5000 < N ? (i + 1) * 5000 : N);
  long mid = i + (j - i) / 2;
  float x = red(i, mid);
  return x + red(mid, j);
}
int main(int argc, char **argv) {
  N = argc > 1 ? atol(argv[1]) : 1000000000;
  D = (1000.0f - 1.0f) / (float)(unsigned)N;
  S = 1.0f + D / 2.0f;
  printf("n      %ld\nimpl   delayed-seq\ncheck? no\n", N);
  float r = (N <= 5000 ? fold(0, N) : red(0, 1 + (N - 1) / 5000)) * D;
  float err = fabsf(r - 61.245553203367586f);
  printf("result %s\n", f32_show(r));
  if (err <= 0.000001f) printf("correct? yes\n");
  else printf("correct? no (error = %s)\n", f32_show(err));
  return 0;
}
