// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/primes-blocked/primes-blocked.sml (with mpllib @ 06b8a55d60's SeqBasis.filter), written
// from the SML to check the Bend port: the same recursive blocked sieve, every parallel
// loop run in order, sqrt in float. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 200000000)
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <math.h>

typedef struct { uint32_t *a; long len; } Res;

static Res primes(long n) {
  if (n < 2) return (Res){NULL, 0};
  long sqrtN = (long)floorf(sqrtf((float)n));
  Res sp = primes(sqrtN);
  uint8_t *flags = malloc(n + 1);
  for (long i = 0; i <= n; i++) flags[i] = 0;               // mark
  long bs = sqrtN > 1000 ? sqrtN : 1000, nb = (n + 1 + bs - 1) / bs;
  for (long b = 0; b < nb; b++) {                           // each block unmarks its multiples
    long lo = b * bs, hi = lo + bs < n + 1 ? lo + bs : n + 1;
    for (long i = 0; i < sp.len && 2 * (long)sp.a[i] < hi; i++) {
      long p = sp.a[i], lom = (lo + p - 1) / p, him = (hi + p - 1) / p;
      if (lom < 2) lom = 2;
      for (long m = lom; m < him; m++) flags[m * p] = 1;
    }
  }
  long count = 0;                                           // SeqBasis.filter 4096 (2, n+1)
  for (long i = 2; i <= n; i++) count += flags[i] == 0;
  uint32_t *r = malloc((count ? count : 1) * sizeof(uint32_t));
  long c = 0;
  for (long i = 2; i <= n; i++) if (flags[i] == 0) r[c++] = (uint32_t)i;
  free(flags); free(sp.a);
  return (Res){r, count};
}
int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 200000000;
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
