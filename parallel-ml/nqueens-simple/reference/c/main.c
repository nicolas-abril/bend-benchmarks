// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/nqueens-simple/main.sml (version 1, no granularity control), written
// from the SML to check the Bend port: the board is a linked list of (row,
// column) pairs, sum splits its range at the middle, each ForkJoin.par run in
// order. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 13)
#include <stdio.h>
#include <stdlib.h>

typedef struct Q { long x, y; const struct Q *next; } Q;
static long n;
static int threatened(long i, long j, const Q *b) {
  for (; b; b = b->next)
    if (i == b->x || j == b->y || i - j == b->x - b->y || i + j == b->x + b->y) return 1;
  return 0;
}
static long search(long i, const Q *b);
static long do_column(long i, const Q *b, long j) {
  if (threatened(i, j, b)) return 0;
  Q q = {i, j, b};
  return search(i + 1, &q);
}
static long sum(long lo, long hi, long i, const Q *b) {
  if (lo >= hi) return 0;
  if (lo + 1 == hi) return do_column(i, b, lo);
  long mid = lo + (hi - lo) / 2;
  long l = sum(lo, mid, i, b);
  return l + sum(mid, hi, i, b);
}
static long search(long i, const Q *b) {
  if (i >= n) return 1;
  return sum(0, n, i, b);
}
int main(int argc, char **argv) {
  n = argc > 1 ? atol(argv[1]) : 13;
  printf("N %ld\n", n);
  printf("do-gran-control? no\n");
  printf("result %ld\n", search(0, NULL));
  return 0;
}
