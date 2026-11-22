// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/parens (main.sml, MkParens.sml; mpllib @ 06b8a55d60's
// SeqBasis.reduce), written from the SML to check the Bend port: same input,
// same reduction tree. expected.txt is its output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 100000000)
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

typedef struct { uint32_t l, r; } LR;
static LR combine(LR a, LR b) {
  return a.r > b.l ? (LR){a.l, a.r + b.r - b.l} : (LR){a.l + b.l - a.r, b.r};
}
static uint8_t *A; static long N;
static LR red(long i, long j) {
  if (j - i == 1) {
    long lo = i * 5000, hi = lo + 5000 < N ? lo + 5000 : N;
    LR acc = {0, 0};
    for (long k = lo; k < hi; k++) acc = combine(acc, A[k] ? (LR){1, 0} : (LR){0, 1});
    return acc;
  }
  long mid = i + (j - i) / 2;
  LR x = red(i, mid);
  return combine(x, red(mid, j));
}
int main(int argc, char **argv) {
  N = argc > 1 ? atol(argv[1]) : 100000000;
  A = malloc(N);
  for (long i = 0; i < N; i++) A[i] = i % 2;  // Left when i is even
  LR s = red(0, 1 + (N - 1) / 5000);
  int ok = s.l == 0 && s.r == 0, even = N % 2 == 0;
  printf("result %s (%u, %u)\ncorrect? %s\n", ok ? "true" : "false", s.l, s.r,
         (even && ok) || (!even && !ok) ? "yes" : "no");
  return 0;
}
