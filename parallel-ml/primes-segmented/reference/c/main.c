// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/primes-segmented (main.sml, SegmentedPrimes.sml, TreeSeq.sml), written
// from the SML to check the Bend port: the same recursive segmented sieve
// (block-size-factor 16), the blocks run in order and their primes appended,
// sqrt in float. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 300000000)
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <math.h>

typedef struct { uint32_t *a; long len; } Res;

static Res primes(long n) {
  if (n < 2) return (Res){NULL, 0};
  long sqrt_n = (long)floorf(sqrtf((float)n));
  Res sp = primes(sqrt_n);
  long bs = (long)ceilf((float)sqrt_n * 16.0f);
  if (bs < 1000) bs = 1000;
  long nb = ((n + 1) - 2 + bs - 1) / bs;
  uint32_t *r = malloc((n + 1) * sizeof(uint32_t));
  uint8_t *flags = malloc(bs);
  long c = 0;
  for (long b = 0; b < nb; b++) {
    long lo = 2 + b * bs, hi = lo + bs < n + 1 ? lo + bs : n + 1;
    for (long i = 0; i < hi - lo; i++) flags[i] = 1;
    for (long i = 0; i < sp.len && 2 * (long)sp.a[i] < hi; i++) {
      long p = sp.a[i], lom = (lo + p - 1) / p, him = (hi + p - 1) / p;
      if (lom < 2) lom = 2;
      for (long m = lom; m < him; m++) flags[m * p - lo] = 0;
    }
    for (long i = lo; i < hi; i++) if (flags[i - lo]) r[c++] = (uint32_t)i;
  }
  free(flags); free(sp.a);
  return (Res){r, c};
}
int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 300000000;
  printf("N %ld\nblock-size-factor 16.0\nbits 64\nreport-times? no\n", n);
  Res r = primes(n);
  printf("number of primes %ld\n", r.len);
  printf("result [");                                       // Util.summarizeArraySlice 8
  if (r.len <= 8) for (long i = 0; i < r.len; i++) printf(i ? ", %u" : "%u", r.a[i]);
  else { for (long i = 0; i < 7; i++) printf(i ? ", %u" : "%u", r.a[i]); printf(", ..., %u", r.a[r.len - 1]); }
  printf("]\n");
  uint32_t h = 0;                                           // the added check
  for (long i = 0; i < r.len; i++) h = h * 31 + r.a[i];
  printf("check %u\n", h);
  return 0;
}
