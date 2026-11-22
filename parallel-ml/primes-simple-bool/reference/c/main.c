// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/primes-simple-bool/primes.sml (with mpllib @ 06b8a55d60's SeqBasis.filter), written
// from the SML to check the Bend port: the same recursive sieve, every parallel
// loop run in order, sqrt in float. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 100000000)
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <math.h>

typedef struct { uint32_t *a; long len; } Res;

static Res primes(long n) {
  if (n < 2) return (Res){NULL, 0};
  Res sp = primes((long)floorf(sqrtf((float)n)));
  _Bool *flags = malloc(n + 1);
  for (long i = 0; i <= n; i++) flags[i] = 1;               // mark
  for (long i = 0; i < sp.len; i++) {                       // unmark the multiples
    long p = sp.a[i], k = n / p - 1;
    for (long j = 0; j < k; j++) flags[(j + 2) * p] = 0;
  }
  long count = 0;                                           // SeqBasis.filter 4096 (2, n+1)
  for (long i = 2; i <= n; i++) count += flags[i];
  uint32_t *r = malloc((count ? count : 1) * sizeof(uint32_t));
  long c = 0;
  for (long i = 2; i <= n; i++) if (flags[i]) r[c++] = (uint32_t)i;
  free(flags); free(sp.a);
  return (Res){r, count};
}
int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 100000000;
  Res r = primes(n);
  printf("number of primes %ld\n", r.len);
  printf("result [");                                       // Util.summarizeArray 8
  if (r.len <= 8) for (long i = 0; i < r.len; i++) printf(i ? ", %u" : "%u", r.a[i]);
  else { for (long i = 0; i < 7; i++) printf(i ? ", %u" : "%u", r.a[i]); printf(", ..., %u", r.a[r.len - 1]); }
  printf("]\n");
  uint32_t h = 0;                                           // the added check
  for (long i = 0; i < r.len; i++) h = h * 31 + r.a[i];
  printf("check %u\n", h);
  return 0;
}
