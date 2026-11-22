// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/ocaml-lu-decomp/main.sml, written from the SML to check the Bend
// port: the same hashed matrix, LU decomposition without pivoting, and L and U,
// in float. expected.txt is its output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [k]   (mat_size = k * N; default 1); build with -ffp-contract=off
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../../../common/hash32.h"

#ifndef N
#define N 2048
#endif
typedef uint32_t u32;

static u32 bits(float x) { u32 b; memcpy(&b, &x, 4); return b; }

int main(int argc, char **argv) {
  int k = argc > 1 ? atoi(argv[1]) : 1;
  u32 n = N * k;
  printf("mat_size %u\nchunk_size 16\n", n);
  float *a = malloc((size_t)n * n * 4);
  for (u32 i = 0; i < n * n; i++)
    a[i] = 1.0f + 100.0f * ((float)(hash32(i) % 1000001u) / 1000000.0f);
  // lup (on a copy, as parallel_copy makes one)
  for (u32 kk = 0; kk + 1 < n; kk++)
    for (u32 row = kk + 1; row < n; row++) {
      float factor = a[row * n + kk] / a[kk * n + kk];
      for (u32 col = kk + 1; col < n; col++)
        a[row * n + col] = a[row * n + col] - factor * a[kk * n + col];
      a[row * n + kk] = factor;
    }
  // l and u, hashed by their bits
  u32 h = 0;
  for (u32 i = 0; i < n * n; i++) {
    u32 r = i / n, c = i % n;
    float l = r > c ? a[i] : r == c ? 1.0f : 0.0f;
    h = h * 31 + bits(l);
  }
  for (u32 i = 0; i < n * n; i++) {
    u32 r = i / n, c = i % n;
    float u = r <= c ? a[i] : 0.0f;
    h = h * 31 + bits(u);
  }
  printf("check %u\n", h);
  return 0;
}
