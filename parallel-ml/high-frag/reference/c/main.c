// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/high-frag/main.sml, written from the SML to check the Bend port:
// the same trees (mpllib's Util.hash32 for Util.hash), all kept, then reduced.
// expected.txt is its output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [num-trees]   (default 100)
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

typedef struct T { struct T *a, *b; uint32_t x; } T;
static T *go(uint32_t i, uint32_t j) {
  T *t = malloc(sizeof(T));
  if (j - i == 1) { t->a = t->b = 0; t->x = hash32(i); return t; }
  uint32_t mid = i + (j - i) / 2;
  t->a = go(i, mid); t->b = go(mid, j); return t;
}
static uint32_t reduce(T *t) {
  if (!t->a) return t->x;
  uint32_t x = reduce(t->a), y = reduce(t->b);
  return x > y ? x : y;
}
int main(int argc, char **argv) {
  long nt = argc > 1 ? atol(argv[1]) : 100;
  uint32_t nodes = 1000000, foo = 4294967295u;
  T **ts = malloc(nt * sizeof(T *));
  for (long i = 0; i < nt; i++) ts[i] = go(i * nodes, (i + 1) * nodes);
  for (long i = 0; i < nt; i++) { uint32_t m = reduce(ts[i]); if (m < foo) foo = m; }
  printf("nodes-per-tree %u\nnum-trees %ld\nfoo %u\n", nodes, nt, foo);
  return 0;
}
