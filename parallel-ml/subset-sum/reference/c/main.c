// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/subset-sum/main.sml with SubsetSumTiled.sml, written from the SML
// to check the Bend port: the same bag, the same
// table, the same tiles (every par run in order) and the same path.
// expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [big]   (default 10000000; the goal is big + 10021)
#include <stdio.h>
#include <stdlib.h>

static long n = 30, w;
static long bag[30] = {1, 5, 1, 3, 3, 10, 1, 5, 1, 3, 9, 1, 100, 5, 2, 3, 10, 1, 8, 8, 8, 8, 1, 3, 2, 1, 5, 10, 0, 10000};
static unsigned char *t;

static void node(long i, long j) {
  unsigned char *c = &t[i * w + j], *b = &t[(i + 1) * w + j];
  if (j == 0) *c = 1;
  else if (i >= n) *c = 0;
  else if (bag[i] > j) *c = *b;
  else *c = *b || b[-bag[i]];
}
static void tile(long il, long ih, long jl, long jh) {
  long is = ih - il, js = jh - jl;
  if (is * js <= 1000) { for (long i = ih - 1; i >= il; i--) for (long j = jl; j < jh; j++) node(i, j); }
  else if (is == 1) { for (long j = jl; j < jh; j++) node(il, j); }
  else if (js == 1) { for (long i = ih - 1; i >= il; i--) node(i, jl); }
  else {
    long im = il + is / 2, jm = jl + js / 2;
    tile(im, ih, jl, jm);
    tile(il, im, jl, jm);
    tile(im, ih, jm, jh);
    tile(il, im, jm, jh);
  }
}
int main(int argc, char **argv) {
  long big = argc > 1 ? atol(argv[1]) : 10000000;
  long goal = big + 10021;
  bag[28] = big;
  w = goal + 1;
  t = calloc((n + 1) * w, 1);
  printf("bag  ");
  for (long i = 0; i < n; i++) printf(i ? ",%ld" : "%ld", bag[i]);
  printf("\ngoal %ld\nunsafe_skip_table_set? no\nimpl tiled\n", goal);
  tile(0, n + 1, 0, w);
  if (!t[goal]) { printf("result NONE\n"); return 0; }
  long path[30], k = 0, i = 0, j = goal;
  while (j != 0) {
    long x = bag[i];
    if (t[(i + 1) * w + j]) i++;
    else { path[k++] = x; i++; j -= x; }
  }
  printf("result SOME <");
  for (long q = 0; q < k; q++) printf(q ? ",%ld" : "%ld", path[q]);
  printf(">\n");
  return 0;
}
