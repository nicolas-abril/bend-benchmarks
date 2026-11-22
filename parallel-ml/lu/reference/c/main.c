// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/lu/main.sml with Lu_kji.sml and Mult.sml, written from the SML to
// check the Bend port: the same column-major matrix, the same kji steps, the
// same L U product (each cell a left fold from 0.0 over k) and the same max
// of input - L U, in float. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 1024); build with -ffp-contract=off
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include "../../../common/hash32.h"
#include "../../../common/f32show.h"

int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 1024;
  float *in = malloc(n * n * sizeof(float)), *a = malloc(n * n * sizeof(float));
  float *l = malloc(n * n * sizeof(float)), *u = malloc(n * n * sizeof(float)), *t = malloc(n * n * sizeof(float));
  for (long i = 0; i < n * n; i++) in[i] = (float)(hash32((uint32_t)i) % 1000000u) / 1000000.0f;
  for (long i = 0; i < n * n; i++) a[i] = in[i];
  for (long k = 0; k < n; k++) {
    float p = a[k * n + k];
    for (long i = k + 1; i < n; i++) a[k * n + i] = a[k * n + i] / p;
    for (long j = k + 1; j < n; j++) {
      float ab = a[j * n + k];
      for (long i = k + 1; i < n; i++) a[j * n + i] = a[j * n + i] - a[k * n + i] * ab;
    }
  }
  for (long c = 0; c < n; c++)
    for (long r = 0; r < n; r++) {
      long i = c * n + r;
      l[i] = r == c ? 1.0f : c > r ? 0.0f : a[i];
      u[i] = c < r ? 0.0f : a[i];
    }
  for (long c = 0; c < n; c++)
    for (long r = 0; r < n; r++) {
      float acc = 0.0f;
      for (long k = 0; k < n; k++) acc = acc + l[k * n + r] * u[c * n + k];
      t[c * n + r] = acc;
    }
  float m = -INFINITY;
  for (long i = 0; i < n * n; i++) { float d = in[i] - t[i]; m = m < d ? d : m; }
  printf("max delta %s\n", f32_show(m));
  return 0;
}
