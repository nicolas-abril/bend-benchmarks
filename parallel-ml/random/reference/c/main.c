// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/random/random.sml, written from the SML to check the Bend port, with
// mpllib's Util.hash32 for Util.hash64. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 200000000)
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 200000000;
  uint32_t *a = malloc(n * 4), seed = hash32(0), h = 0;
  for (long i = 0; i < n; i++) a[i] = hash32((uint32_t)i ^ seed);
  for (long i = 0; i < n; i++) h = h * 31 + a[i];
  printf("tabulate %ld pseudo-random 32-bit words\nseed 0\nresult [%X, %X, ..., %X]\ncheck %u\n", n, a[0], a[1], a[n - 1], h);
  return 0;
}
