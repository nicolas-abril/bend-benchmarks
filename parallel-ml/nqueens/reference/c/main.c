// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/nqueens/nqueens.sml (with mpllib @ 06b8a55d60's FuncSequence.reduce),
// written from the SML to check the Bend port: the board is a linked list of
// (row, column) pairs, the reduce halves its range as FuncSequence.reduce does,
// each ForkJoin.par run in order. expected.txt is its output.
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
static long tryCol(long i, const Q *b, long j) {
  if (threatened(i, j, b)) return 0;
  Q q = {i, j, b};
  return search(i + 1, &q);
}
static long reduce(long i, const Q *b, long lo, long k) {
  if (k == 0) return 0;
  if (k == 1) return tryCol(i, b, lo);
  long h = k / 2;
  long l = reduce(i, b, lo, h);
  return l + reduce(i, b, lo + h, k - h);
}
static long search(long i, const Q *b) {
  if (i >= n) return 1;
  if (i >= 3) {
    long acc = 0;
    for (long j = 0; j < n; j++) acc += tryCol(i, b, j);
    return acc;
  }
  return reduce(i, b, 0, n);
}
int main(int argc, char **argv) {
  n = argc > 1 ? atol(argv[1]) : 13;
  printf("N %ld\n", n);
  printf("result %ld\n", search(0, NULL));
  return 0;
}
