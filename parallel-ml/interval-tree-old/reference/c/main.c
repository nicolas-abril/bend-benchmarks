// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/interval-tree-old/new-main.sml and IntervalTree.sml, written from
// the SML to check the Bend port: the same intervals and queries (mpllib's
// Util.hash32 for Util.hash64); a query's count, the size of report_all (the
// intervals with start <= x and end > x), is #{k <= x} - #{v <= x} (k <= v),
// here from the sorted starts and ends rather than a tree (no query point
// equals a start here, so the tree's handling of equal starts does not show).
// expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n [q]]   (default 1000000 100)
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

#define MAX 1000000000u
static uint32_t rand_range(uint32_t i, uint32_t j, uint32_t seed) { return i + hash32(seed) % (j - i); }
static int cmp(const void *a, const void *b) {
  uint32_t x = *(const uint32_t *)a, y = *(const uint32_t *)b;
  return x < y ? -1 : x > y;
}
static long upto(uint32_t *a, long n, uint32_t x) {  // #{a[i] <= x}
  long lo = 0, hi = n;
  while (lo < hi) { long m = (lo + hi) / 2; if (a[m] <= x) lo = m + 1; else hi = m; }
  return lo;
}
int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 1000000, q = argc > 2 ? atol(argv[2]) : 100;
  uint32_t *ks = malloc(4 * n), *vs = malloc(4 * n);
  for (long i = 0; i < n; i++) {
    uint32_t seed = 2 * (uint32_t)i, p = rand_range(1, MAX, seed);
    uint32_t hi = p + 1 + (MAX - p) / 100;
    ks[i] = p; vs[i] = rand_range(p, hi, seed + 1);
  }
  qsort(ks, n, 4, cmp); qsort(vs, n, 4, cmp);
  uint32_t hits = 0, mn = 0xffffffffu, mx = 0;
  for (long i = 0; i < q; i++) {
    uint32_t x = rand_range(1, MAX, 2 * (uint32_t)n + (uint32_t)i);
    uint32_t c = (uint32_t)(upto(ks, n, x) - upto(vs, n, x));
    hits += c; if (c < mn) mn = c; if (c > mx) mx = c;
  }
  uint32_t d = hits / q, r = hits % q;  // Real.round (hits / q): to nearest, ties to even
  uint32_t avg = 2 * r > q ? d + 1 : 2 * r == q ? d + (d & 1) : d;
  printf("n %ld\nq %ld\nhits %u\nmin %u\navg %u\nmax %u\n", n, q, hits, mn, avg, mx);
  return 0;
}
