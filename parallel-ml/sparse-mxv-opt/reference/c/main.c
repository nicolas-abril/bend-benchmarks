// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/sparse-mxv-opt (main.sml, SparseMxV.sml), written from the SML to check the
// Bend port: the same matrix (mpllib's 32-bit hash), each row's sum folded in
// order in float, then main.sml's -check. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 200000000); build with -ffp-contract=off
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include "../../../common/hash32.h"

int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 200000000;
  long rows = n / 100;
  float *vec = malloc(rows * sizeof(float)), *res = malloc(rows * sizeof(float));
  uint32_t *col = malloc(rows * 100 * sizeof(uint32_t));
  float *val = malloc(rows * 100 * sizeof(float));
  for (long i = 0; i < rows; i++) vec[i] = 1.0f;
  for (long k = 0; k < rows * 100; k++) { col[k] = hash32((uint32_t)k) % (uint32_t)rows; val[k] = 1.0f; }
  for (long i = 0; i < rows; i++) {
    float s = 0.0f;
    for (long k = 100 * i; k < 100 * i + 100; k++) s = s + vec[col[k]] * val[k];
    res[i] = s;
  }
  int ok = 1;
  for (long i = 0; i < rows; i++) ok = ok && fabsf(res[i] - 100.0f) < 0.000001f;
  printf("correct? %s\n", ok ? "yes" : "no");
  return 0;
}
