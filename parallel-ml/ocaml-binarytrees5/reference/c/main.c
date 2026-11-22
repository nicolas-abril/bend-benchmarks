// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/ocaml-binarytrees5/main.sml, written from the SML to check the Bend
// port: the same trees, built and checked, the domains' loops run one after
// the other, with num_domains = 10. expected.txt is its output. Licence: MIT
// (LICENSES/this-repo-MIT).
// usage: main [k]   (max_depth = MAXD + k - 1; default 1)
#include <stdio.h>
#include <stdlib.h>

#ifndef MAXD
#define MAXD 21
#endif
#define ND 10

typedef struct tree { struct tree *l, *r; } tree;
static tree *make(int d) {
  tree *t = malloc(sizeof(tree));
  if (d == 0) { t->l = t->r = NULL; return t; }
  t->l = make(d - 1); t->r = make(d - 1);
  return t;
}
// check frees as it goes (the Bend port's trees are freed by their match)
static long check(tree *t) {
  if (t == NULL) return 0;
  long c = 1 + check(t->l) + check(t->r);
  free(t);
  return c;
}

int main(int argc, char **argv) {
  int k = argc > 1 ? atoi(argv[1]) : 1;
  int max_depth = MAXD + k - 1, min_depth = 4;
  printf("max_depth %d\n", max_depth);
  if (max_depth < min_depth + 2) max_depth = min_depth + 2;
  long stretch = check(make(max_depth + 1));
  tree *long_lived = make(max_depth);
  long values[ND] = {0};
  for (int i = 0; i <= (max_depth - min_depth) / 2; i++) {
    int d = min_depth + i * 2;
    long niter = 1L << (max_depth - d + min_depth);
    for (int j = 0; j < ND; j++) {
      long st = j * niter / ND, en = (j + 1) * niter / ND - 1, c = 0;
      for (long x = st; x < en + 1; x++) c += check(make(d));
      values[j] = c;
    }
  }
  printf("stretch %ld\n", stretch);
  printf("result %ld\nvalues [", check(long_lived));
  for (int j = 0; j < ND; j++) printf(j ? ", %ld" : "%ld", values[j]);
  printf("]\n");
  return 0;
}
