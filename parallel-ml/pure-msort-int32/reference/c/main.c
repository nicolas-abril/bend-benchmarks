// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/pure-msort/msort.sml (and pure-msort-int32), written from the SML to
// check the Bend port: the same input (mpllib's Util.hash32 for Util.hash64),
// sorted (any correct sort gives the same result). expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n] [int32]   (default 10000000; int32: as pure-msort-int32, no result line)
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

static int cmp(const void *a, const void *b) {
  uint32_t x = *(const uint32_t *)a, y = *(const uint32_t *)b;
  return x < y ? -1 : x > y;
}
int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 10000000;
  int int32 = argc > 2;
  uint32_t *a = malloc(n * 4), h = 0;
  for (long i = 0; i < n; i++) a[i] = hash32((uint32_t)i) % (uint32_t)n;
  qsort(a, n, 4, cmp);
  printf("N %ld\ngenerating %ld random integers\n", n, n);
  if (!int32) {
    printf("result [");
    for (int i = 0; i < 9; i++) printf("%u, ", a[i]);
    printf("..., %u]\n", a[n - 1]);
  }
  for (long i = 0; i < n; i++) h = h * 31 + a[i];
  printf("check %u\n", h);
  return 0;
}
