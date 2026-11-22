// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/linearrec-opt (main.sml, LinearRec.sml's scanMap with mpllib @
// 06b8a55d60's SeqBasis.scan), written from the SML to check the Bend port: the
// same block sums, scans and prefixes, in float, every parallel loop run in
// order. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 100000000); build with -ffp-contract=off
#include <string.h>
#include "../../../common/f32show.h"

typedef struct { float x, y; } P;
static P comb(P a, P b) { return (P){a.x * b.x, a.y * b.x + b.y}; }
static const P ID = {1.0f, 0.0f};
static P fold(const P *a, long lo, long hi) { P acc = ID; for (long i = lo; i < hi; i++) acc = comb(acc, a[i]); return acc; }
// SeqBasis.scan 5000 combine id (0, m) (nth s): m + 1 exclusive prefixes
static P *scan(const P *s, long m) {
  P *r = malloc((m + 1) * sizeof(P));
  if (m <= 5000) { P acc = ID; for (long j = 0; j < m; j++) { r[j] = acc; acc = comb(acc, s[j]); } r[m] = acc; return r; }
  long m2 = 1 + (m - 1) / 5000;
  P *s2 = malloc(m2 * sizeof(P));
  for (long b = 0; b < m2; b++) s2[b] = fold(s, b * 5000, (b + 1) * 5000 < m ? (b + 1) * 5000 : m);
  P *p2 = scan(s2, m2);
  for (long b = 0; b < m2; b++) {
    P acc = p2[b];
    for (long j = b * 5000; j < ((b + 1) * 5000 < m ? (b + 1) * 5000 : m); j++) { r[j] = acc; acc = comb(acc, s[j]); }
  }
  r[m] = p2[m2];
  return r;
}
int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 100000000;
  printf("n %ld\n", n);
  P *in = malloc(n * sizeof(P));
  for (long i = 0; i < n; i++) in[i] = (P){1.0f, 1.0f};
  long m = 1 + (n - 1) / 5000;                         // scanMap 5000 ... #2
  P *sums = malloc(m * sizeof(P));
  for (long b = 0; b < m; b++) sums[b] = fold(in, b * 5000, (b + 1) * 5000 < n ? (b + 1) * 5000 : n);
  P *ps = scan(sums, m);
  float *res = malloc((n + 1) * sizeof(float));
  for (long b = 0; b < m; b++) {
    P acc = ps[b];
    for (long j = b * 5000; j < ((b + 1) * 5000 < n ? (b + 1) * 5000 : n); j++) { res[j] = acc.y; acc = comb(acc, in[j]); }
  }
  res[n] = ps[m].y;
  float *out = res + 1;                                 // Seq.drop 1
  uint32_t h = 0;
  for (long i = 0; i < n; i++) { uint32_t u; memcpy(&u, &out[i], 4); h = h * 31 + u; }
  printf("result %s\n", f32_show(out[n - 1]));
  printf("check %u\n", h);
  return 0;
}
