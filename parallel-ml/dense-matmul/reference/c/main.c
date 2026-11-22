// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/dense-matmul/main.sml with mpllib @ 06b8a55d60's TreeMatrix, written
// from the SML to check the Bend port: the same quadtree of 64 x 64 leaves, the
// same products in the same order (every par4 run in order), in float, then
// main.sml's --check. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 1024, a power of two); build with -ffp-contract=off
#include <stdio.h>
#include <stdlib.h>
#include <math.h>

typedef struct Mat { long n; float *a; struct Mat *q[4]; } Mat;

static Mat *tab(long n, float v) {
  Mat *m = calloc(1, sizeof(Mat)); m->n = n;
  if (n <= 64) { m->a = malloc(n * n * sizeof(float)); for (long i = 0; i < n * n; i++) m->a[i] = v; }
  else for (int k = 0; k < 4; k++) m->q[k] = tab(n / 2, v);
  return m;
}
static void flatmul(long n, const float *s, const float *t, float *o) {
  for (long i = 0; i < n * n; i++) {
    long r = (i / n) * n, stop = r + n, c = i % n;
    float acc = 0.0f;
    for (; r != stop; r++, c += n) acc = acc + s[r] * t[c];
    o[i] = acc + o[i];
  }
}
static void mul(Mat *a, Mat *b, Mat *c) {
  if (a->a) { flatmul(a->n, a->a, b->a, c->a); return; }
  Mat **A = a->q, **B = b->q, **C = c->q;
  mul(A[0], B[0], C[0]); mul(A[1], B[2], C[0]);
  mul(A[0], B[1], C[1]); mul(A[1], B[3], C[1]);
  mul(A[2], B[0], C[2]); mul(A[3], B[2], C[2]);
  mul(A[2], B[1], C[3]); mul(A[3], B[3], C[3]);
}
static void wf(float *r, long st, long rs, Mat *m) {
  long n = m->n;
  if (m->a) { for (long i = 0; i < n * n; i++) r[st + (i / n) * rs + i % n] = m->a[i]; return; }
  wf(r, st, rs, m->q[0]); wf(r, st + n / 2, rs, m->q[1]);
  wf(r, st + (n / 2) * rs, rs, m->q[2]); wf(r, st + (n / 2) * (rs + 1), rs, m->q[3]);
}
int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 1024;
  printf("generating matrices of sidelength %ld\n", n);
  Mat *a = tab(n, 1.0f), *b = tab(n, 1.0f), *c = tab(n, 0.0f);
  mul(a, b, c);
  float *r = calloc(n * n, sizeof(float));
  wf(r, 0, n, c);
  int ok = 1;
  for (long i = 0; i < n * n; i++) ok = ok && fabsf(r[i] - (float)n) <= 0.000001f;
  printf("correct? %s\n", ok ? "yes" : "no");
  return 0;
}
